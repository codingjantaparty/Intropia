extends Node
# Host-authoritative Voice & Party Group service attached under Room.
# Voice starts OFF by default for every player until they explicitly opt in.
# Proximity routing is the default; party members hear each other map-wide.
signal state_changed
signal groups_changed
signal invite_received(invite)
signal hint(line)

const CODE_CHARS="ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const INVITE_MS=15000
const LiveKit=preload("res://net/voice_livekit.gd")

var room
var adapter
var near_m=6.0
var far_m=28.0

# Local player preferences (never persisted across sessions, always off by default).
var enabled=false
var push_to_talk=true
var self_muted=false
var ptt_active=false
var speaking_local=false
var peer_muted={}
var peer_volume={}

# Replicated state mirrored on every peer.
# groups[group_id] = {"id", "name", "code", "owner", "members": [ids], "muted": {id: true}}
var groups={}
var member_group={} # peer_id -> group_id
var peer_states={}  # peer_id -> {"opted": bool, "muted": bool, "speaking": bool}
var pending_invite={} # local incoming invite {"group_id", "name", "from", "expires"}
var host_invites={}   # host-side: target_id -> invite dict
var next_group_id=1
var rng=RandomNumberGenerator.new()
var last_sent_state=""
var next_sync_ms=0

func _ready():
	rng.randomize()
	room=get_parent()
	adapter=LiveKit.new()
	adapter.name="LiveKit"
	add_child(adapter)
	near_m=float(adapter.config.get("proximity_near_m",6.0))
	far_m=float(adapter.config.get("proximity_far_m",28.0))
	push_to_talk=bool(adapter.config.get("default_push_to_talk",true))
	adapter.state_changed.connect(func(_s):state_changed.emit())
	adapter.peer_speaking.connect(_on_livekit_speaker)

func _on_livekit_speaker(identity,is_speaking):
	var id=int(identity)
	if id>0 and id!=room.me and peer_states.has(id):
		peer_states[id].speaking=is_speaking
		state_changed.emit()

func reset():
	if adapter:adapter.disconnect_channel()
	enabled=false
	self_muted=false
	ptt_active=false
	speaking_local=false
	peer_muted.clear()
	peer_volume.clear()
	groups.clear()
	member_group.clear()
	peer_states.clear()
	pending_invite.clear()
	host_invites.clear()
	last_sent_state=""
	state_changed.emit()
	groups_changed.emit()

func sync(id):
	if id!=1:sync_all.rpc_id(id,groups,member_group,peer_states)

@rpc("authority","call_remote","reliable")
func sync_all(g_map:Dictionary,m_map:Dictionary,p_map:Dictionary):
	if room.hosting or (not room.peer and not room.online):return
	groups=g_map
	member_group=m_map
	peer_states=p_map
	_refresh_channel()
	groups_changed.emit()
	state_changed.emit()

func invite_link(code:String):
	return "intropia://party/"+code

func my_group():
	var gid=member_group.get(room.me,0)
	return groups.get(gid,{}) if gid else {}

func in_same_group(a:int,b:int):
	var ga=member_group.get(a,0)
	return ga!=0 and ga==member_group.get(b,0)

func is_host_muted(id:int):
	var gid=member_group.get(id,0)
	if not gid or not groups.has(gid):return false
	return bool(groups[gid].muted.get(id,false))

func is_peer_muted(id:int):
	return bool(peer_muted.get(id,false))

func get_peer_volume(id:int):
	return clampf(float(peer_volume.get(id,1.0)),0.0,2.0)

func set_peer_muted(id:int,muted:bool):
	peer_muted[id]=muted
	_apply_peer_gain(id)
	state_changed.emit()

func mute_all_local(muted:bool):
	for id in room.members:
		if id!=room.me:
			peer_muted[id]=muted or (room.safety and room.safety.is_blocked(id))
			_apply_peer_gain(id)
	state_changed.emit()

func all_peers_muted():
	var any_other=false
	for id in room.members:
		if id==room.me:continue
		any_other=true
		if not is_peer_muted(id):return false
	return any_other

func set_peer_volume(id:int,vol:float):
	peer_volume[id]=clampf(vol,0.0,2.0)
	_apply_peer_gain(id)
	state_changed.emit()

func proximity_gain(distance_m:float):
	if distance_m<=near_m:return 1.0
	if distance_m>=far_m:return 0.0
	return clampf(1.0-(distance_m-near_m)/(far_m-near_m),0.0,1.0)

func effective_gain(target_id:int,distance_m:float=-1.0):
	if not enabled or target_id==room.me:return 0.0
	if is_peer_muted(target_id) or (room.safety and room.safety.is_blocked(target_id)):return 0.0
	var ps=peer_states.get(target_id,{})
	if not ps.get("opted",false) or ps.get("muted",false) or is_host_muted(target_id):return 0.0
	var vol=get_peer_volume(target_id)
	if in_same_group(room.me,target_id):return vol
	if distance_m<0.0 and room.samples.has(room.me) and room.samples.has(target_id):
		var a=room.samples[room.me]
		var b=room.samples[target_id]
		distance_m=Vector2(a[2],a[4]).distance_to(Vector2(b[2],b[4]))
	return vol*proximity_gain(maxf(0.0,distance_m))

func _apply_peer_gain(id:int):
	if adapter:adapter.set_peer_volume(str(id),effective_gain(id))

func set_enabled(on:bool):
	if enabled==on:return
	enabled=on
	if not enabled:
		ptt_active=false
		speaking_local=false
		if adapter:adapter.disconnect_channel()
	else:
		_refresh_channel()
	_push_local_state(true)
	state_changed.emit()

func set_push_to_talk(ptt:bool):
	push_to_talk=ptt
	if push_to_talk:ptt_active=false
	_push_local_state(true)
	state_changed.emit()

func set_self_muted(muted:bool):
	self_muted=muted
	_push_local_state(true)
	state_changed.emit()

func set_ptt_held(held:bool):
	if ptt_active==held:return
	ptt_active=held
	_push_local_state(true)
	state_changed.emit()

func is_transmitting():
	if not enabled or self_muted or is_host_muted(room.me):return false
	return ptt_active if push_to_talk else true

func _refresh_channel():
	if not enabled or not room.running or not adapter:return
	var g=my_group()
	var channel=("party_"+str(g.code)) if g else ("prox_"+room.clean(room.title,16).to_lower().replace(" ","_"))
	var nick=room.members.get(room.me,{}).get("nick","Player")
	adapter.connect_channel(channel,str(room.me),nick)
	adapter.set_mic_published(is_transmitting())

func _push_local_state(force:bool=false):
	var muted=self_muted or is_host_muted(room.me)
	speaking_local=is_transmitting()
	if adapter:adapter.set_mic_published(speaking_local)
	var key="%d:%d:%d"%[int(enabled),int(muted),int(speaking_local)]
	if not force and key==last_sent_state:return
	last_sent_state=key
	if room.online:
		room.ws_send_json({"type":"voice_state","opted":enabled,"muted":muted,"speaking":speaking_local})
		return
	if room.hosting:apply_peer_state(1,enabled,muted,speaking_local)
	elif room.peer and room.running:report_state.rpc_id(1,enabled,muted,speaking_local)

func tick(now_ms:int):
	if room.hosting:
		for tid in host_invites.keys():
			if now_ms>=host_invites[tid].expires:
				host_invites.erase(tid)
				notify(tid,"Party invite expired")
	if pending_invite and now_ms>=pending_invite.expires:
		pending_invite.clear()
		state_changed.emit()
	if now_ms>=next_sync_ms:
		next_sync_ms=now_ms+150
		_push_local_state(false)
		if enabled and adapter and adapter.livekit_room:
			for id in room.members:
				if id!=room.me:_apply_peer_gain(id)

@rpc("any_peer","call_remote","unreliable",2)
func report_state(opted:bool,muted:bool,speaking:bool):
	if not room.hosting:return
	apply_peer_state(multiplayer.get_remote_sender_id(),opted,muted,speaking)

func apply_peer_state(id:int,opted:bool,muted:bool,speaking:bool):
	if not room.members.has(id):return
	var forced_mute=is_host_muted(id)
	var final_mute=muted or forced_mute
	var final_speak=opted and speaking and not final_mute
	peer_states[id]={"opted":opted,"muted":final_mute,"speaking":final_speak}
	for peer in room.members:
		if peer!=1:receive_peer_state.rpc_id(peer,id,opted,final_mute,final_speak)
	state_changed.emit()

@rpc("authority","call_remote","unreliable",2)
func receive_peer_state(id:int,opted:bool,muted:bool,speaking:bool):
	if not room.running or not room.members.has(id):return
	peer_states[id]={"opted":opted,"muted":muted,"speaking":speaking}
	state_changed.emit()

# --- Party / Group commands (reliable, host-authoritative) ---
func send_cmd(cmd:String,arg:String="",target:int=0):
	if not room.running:return
	if room.online:
		room.ws_send_json({"type":"voice_cmd","cmd":cmd,"arg":arg,"target":target})
		return
	if room.hosting:handle_cmd(1,cmd,arg,target)
	else:group_cmd.rpc_id(1,cmd,arg,target)

@rpc("any_peer","call_remote","reliable")
func group_cmd(cmd:String,arg:String,target:int):
	if room.hosting:handle_cmd(multiplayer.get_remote_sender_id(),cmd,arg,target)

func notify(id:int,line:String):
	if id==1:hint.emit(line)
	elif room.members.has(id):voice_hint.rpc_id(id,line)

@rpc("authority","call_remote","reliable")
func voice_hint(line:String):
	hint.emit(line)

func make_code():
	var used={}
	for g in groups.values():used[g.code]=true
	for _try in 40:
		var code=""
		for _i in 6:code+=CODE_CHARS[rng.randi_range(0,CODE_CHARS.length()-1)]
		if not used.has(code):return code
	return "P%05d"%(next_group_id%100000)

func find_group_by_code(raw:String):
	var code=raw.strip_edges().to_upper().replace("INTROPIA://PARTY/","")
	if code.is_empty():return 0
	for gid in groups:
		if groups[gid].code==code:return gid
	return 0

func broadcast_groups():
	for peer in room.members:
		if peer!=1:sync_groups.rpc_id(peer,groups,member_group)
	_refresh_channel()
	groups_changed.emit()
	state_changed.emit()

@rpc("authority","call_remote","reliable")
func sync_groups(g_map:Dictionary,m_map:Dictionary):
	if room.hosting or (not room.peer and not room.online):return
	groups=g_map
	member_group=m_map
	_refresh_channel()
	groups_changed.emit()
	state_changed.emit()

func handle_cmd(id:int,cmd:String,arg:String,target:int):
	if not room.running or not room.members.has(id) or room.shutting:return
	match cmd:
		"create":
			_leave_internal(id,false)
			var title=room.clean(arg,24)
			if title.is_empty():title=room.members[id].nick+"'s Party"
			var gid=next_group_id
			next_group_id+=1
			var code=make_code()
			groups[gid]={"id":gid,"name":title,"code":code,"owner":id,"members":[id],"muted":{}}
			member_group[id]=gid
			broadcast_groups()
			notify(id,"Created "+title+"  ·  Code "+code)
		"join":
			var gid=find_group_by_code(arg)
			if not gid:return notify(id,"No party found for that code")
			_add_to_group(id,gid)
		"rename":
			var gid=member_group.get(id,0)
			if not gid or groups[gid].owner!=id:return notify(id,"Only the party host can rename")
			var title=room.clean(arg,24)
			if title.is_empty():return notify(id,"Enter a group name")
			groups[gid].name=title
			broadcast_groups()
		"regen":
			var gid=member_group.get(id,0)
			if not gid or groups[gid].owner!=id:return notify(id,"Only the party host can change the code")
			groups[gid].code=make_code()
			broadcast_groups()
			notify(id,"New invite code: "+groups[gid].code)
		"invite":
			var gid=member_group.get(id,0)
			if not gid or not room.members.has(target) or target==id:return
			if member_group.get(target,0)==gid:return notify(id,"Already in your party")
			var info={"group_id":gid,"name":groups[gid].name,"from":room.members[id].nick,"expires":room.host_time()+INVITE_MS}
			host_invites[target]=info
			if target==1:
				pending_invite=info
				invite_received.emit(info)
			else:receive_invite.rpc_id(target,info)
			notify(id,"Invited "+room.members[target].nick)
		"accept":
			if not host_invites.has(id):return
			var info=host_invites[id]
			host_invites.erase(id)
			if info.group_id!=int(arg) or not groups.has(info.group_id):return notify(id,"That party no longer exists")
			_add_to_group(id,info.group_id)
		"decline":
			host_invites.erase(id)
		"mute":
			var gid=member_group.get(id,0)
			if not gid or groups[gid].owner!=id:return notify(id,"Only the party host can mute members")
			if target==id or target not in groups[gid].members:return
			var muted=arg=="1"
			if muted:groups[gid].muted[target]=true
			else:groups[gid].muted.erase(target)
			var ps=peer_states.get(target,{"opted":false,"muted":false,"speaking":false})
			apply_peer_state(target,ps.opted,muted or ps.muted,false if muted else ps.speaking)
			broadcast_groups()
			notify(target,"Muted by party host" if muted else "Unmuted by party host")
		"mute_all":
			var gid=member_group.get(id,0)
			if not gid or groups[gid].owner!=id:return notify(id,"Only the party host can mute all")
			var muted=arg=="1"
			for mid in groups[gid].members:
				if mid==id:continue
				if muted:groups[gid].muted[mid]=true
				else:groups[gid].muted.erase(mid)
				var ps=peer_states.get(mid,{"opted":false,"muted":false,"speaking":false})
				apply_peer_state(mid,ps.opted,muted or ps.muted,false if muted else ps.speaking)
			broadcast_groups()
			notify(id,"Muted all party members" if muted else "Unmuted all party members")
		"kick":
			var gid=member_group.get(id,0)
			if not gid or groups[gid].owner!=id:return notify(id,"Only the party host can kick members")
			if target==id or target not in groups[gid].members:return
			_leave_internal(target,true)
			notify(target,"Removed from "+groups.get(gid,{}).get("name","party"))
		"leave":
			_leave_internal(id,true)

@rpc("authority","call_remote","reliable")
func receive_invite(info:Dictionary):
	var from_nick=info.get("from","")
	if room.safety:
		for id in room.members:
			if room.members[id].nick==from_nick and room.safety.is_blocked(id):return
	pending_invite=info
	invite_received.emit(info)
	state_changed.emit()

func _add_to_group(id:int,gid:int):
	if member_group.get(id,0)==gid:return
	_leave_internal(id,false)
	groups[gid].members.append(id)
	member_group[id]=gid
	broadcast_groups()
	notify(id,"Joined "+groups[gid].name)

func _leave_internal(id:int,broadcast:bool):
	var gid=member_group.get(id,0)
	if not gid:return
	member_group.erase(id)
	if groups.has(gid):
		var g=groups[gid]
		g.members.erase(id)
		g.muted.erase(id)
		if g.members.is_empty():
			groups.erase(gid)
		elif g.owner==id:
			g.owner=g.members[0]
			notify(g.owner,"You are now the host of "+g.name)
	if broadcast:broadcast_groups()

func remove(id:int):
	peer_states.erase(id)
	peer_muted.erase(id)
	peer_volume.erase(id)
	host_invites.erase(id)
	_leave_internal(id,true)

extends Node
# One ENet listen server per room. Only the host assigns identities and slots.
signal roster_changed
signal launched
signal closed(message)
signal rejected_motion
const LIMIT=20
const MAX_ONLINE_LIMIT=150
const LAN_VERSION=8
const ONLINE_VERSION=7
const INTERVAL_MS=50
const IDLE_INTERVAL_MS=250
const State=preload("res://net/player_state.gd")
var social=preload("res://net/social.gd").new()
var voice=preload("res://net/voice.gd").new()
var safety=preload("res://net/safety.gd").new()
var peer:ENetMultiplayerPeer
var ws:WebSocketPeer
var online=false
var ws_joined=false
var ws_url=""
var ws_room="Dublin"
var ws_ping_at=0
var ws_ping_sent=0
var max_players=LIMIT
var _tx_buf=PackedByteArray()
var _last_tx_key=""
var _last_tx_at=0
var host_id=1
var members={}
var samples={}
var guards={}
var pending={}
var me=0
var running=false
var hosting=false
var title=""
var port=0
var profile={}
var deadline=0
var serial=0
var tick_at=0
var by_key={}
var shutting=false
var sequence=0
var world
var rejected=0
var pings={}
var probes={}
var next_probe=0
var offset_ms=0
var synced=false

func host_time():
	return Time.get_ticks_msec()+offset_ms

func latency(id):
	return "%d ms"%pings[id] if pings.has(id) else "..."

# Probe from the host so reported RTT never depends on a client-supplied value.
func measure(id,now):
	probes[id]=now
	pulse.rpc_id(id,now,pings)

@rpc("authority","call_remote","unreliable",2)
func pulse(sent:int,values:Dictionary):
	if not peer or hosting:return
	echo_time.rpc_id(1,sent)
	pings=values
	var error_ms=sent+int(values.get(me,0)*.5)-host_time()
	offset_ms+=error_ms if not synced or absi(error_ms)>250 else roundi(error_ms*.2)
	synced=true

@rpc("any_peer","call_remote","unreliable",2)
func echo_time(sent:int):
	var id=multiplayer.get_remote_sender_id()
	if not hosting or not probes.has(id) or probes[id]!=sent:return
	probes.erase(id)
	var ms=Time.get_ticks_msec()-sent
	pings[id]=roundi(lerpf(pings.get(id,ms),ms,.33))


func _ready():
	social.name="Social"
	add_child(social)
	voice.name="Voice"
	add_child(voice)
	safety.name="Safety"
	add_child(safety)
	_tx_buf.resize(State.WIDTH*4+4)
	roster_changed.connect(index_members)
	multiplayer.server_relay=false
	multiplayer.connected_to_server.connect(_connected)
	multiplayer.peer_connected.connect(_incoming)
	multiplayer.peer_disconnected.connect(_gone)
	multiplayer.connection_failed.connect(_failed)
	multiplayer.server_disconnected.connect(_lost)

static func clean(value:String,limit:int):
	var out=""
	for i in mini(value.length(),limit*3):
		var u=value.unicode_at(i)
		if u>=32 and u!=127 and not (u>=0x200b and u<=0x206f) and u!=0xfeff:
			out+=value[i]
		if out.length()==limit:break
	return out.strip_edges()

func join_online(url:String,room_name:String,person:Dictionary):
	if peer or online:return ERR_ALREADY_IN_USE
	if not State.valid_look(person.look,person.get("character",0)):return ERR_INVALID_PARAMETER
	var socket=WebSocketPeer.new()
	socket.inbound_buffer_size=262144
	socket.outbound_buffer_size=262144
	var err=socket.connect_to_url(url)
	if err!=OK:return err
	ws=socket
	ws_url=url
	ws_room=safety.sanitize_privacy(clean(room_name,26))
	if ws_room.is_empty() or ws_room=="[hidden]":ws_room="Dublin"
	profile=person
	online=true
	ws_joined=false
	hosting=false
	deadline=Time.get_ticks_msec()+12000
	ws_ping_at=0
	ws_ping_sent=0
	return OK

func ws_send_json(obj:Dictionary):
	if online and ws and ws.get_ready_state()==WebSocketPeer.STATE_OPEN:
		ws.send_text(JSON.stringify(obj))

func _poll_ws(now:int):
	ws.poll()
	var st=ws.get_ready_state()
	if st==WebSocketPeer.STATE_OPEN:
		if not ws_joined:
			ws_joined=true
			# Older online clients only understand three color indices.
			var character=int(profile.get("character",0))
			var entry={
				"type":"join","version":ONLINE_VERSION,"room":ws_room,
				"nick":profile.nick,"look":[profile.look.x,profile.look.y if character==1 else 0,profile.look.z],
				"character":character,
			}
			if character==0:entry.hairstyle=profile.look.y
			ws_send_json(entry)
		while ws.get_available_packet_count()>0:
			var pkt=ws.get_packet()
			if ws.was_string_packet():
				_handle_ws_json(pkt.get_string_from_utf8())
			else:
				_handle_ws_binary(pkt)
		if running and now>=ws_ping_at:
			ws_ping_at=now+1500
			ws_ping_sent=now
			ws_send_json({"type":"ping","t":now,"last_rtt":pings.get(me,0)})
	elif st==WebSocketPeer.STATE_CLOSED:
		var reason=ws.get_close_reason()
		finish(reason if not reason.is_empty() else "Disconnected from online server.")

func _parse_members(raw:Dictionary):
	var out={}
	for k in raw:
		var id=int(k)
		var m=raw[k]
		var l=m.look
		var character=int(m.get("character",0))
		var hair=int(m.get("hairstyle",0)) if character==0 else int(l[1])
		out[id]={
			"nick":str(m.nick),"slot":int(m.slot),
			"look":Vector3i(int(l[0]),hair,int(l[2])),
			"character":character,
			"key":int(m.key),
		}
	return out

func _parse_vec3(v):
	if v is Array and v.size()==3:return Vector3(float(v[0]),float(v[1]),float(v[2]))
	return Vector3.ZERO

func _parse_action(a:Dictionary):
	if a.is_empty():return {}
	var out=a.duplicate()
	if out.has("pos"):out["pos"]=_parse_vec3(out["pos"])
	if out.has("exit"):out["exit"]=_parse_vec3(out["exit"])
	for key in ["index","partner","driver","start","end","lie"]:
		if out.has(key):out[key]=int(out[key])
	if out.has("yaw"):out["yaw"]=float(out["yaw"])
	return out

func _parse_groups(raw_g:Dictionary,raw_m:Dictionary):
	var g_out={}
	for k in raw_g:
		var g=raw_g[k]
		var mems=[]
		for mid in g.members:mems.append(int(mid))
		var muted={}
		for mk in g.muted:muted[int(mk)]=bool(g.muted[mk])
		g_out[int(k)]={"id":int(g.id),"name":str(g.name),"code":str(g.code),"owner":int(g.owner),"members":mems,"muted":muted}
	var m_out={}
	for k in raw_m:m_out[int(k)]=int(raw_m[k])
	return [g_out,m_out]

func _handle_ws_json(text:String):
	var msg=JSON.parse_string(text)
	if not (msg is Dictionary):return
	var t=str(msg.get("type",""))
	match t:
		"welcome":
			deadline=0
			me=int(msg.me)
			host_id=int(msg.host_id)
			title=str(msg.title)
			max_players=maxi(LIMIT,int(msg.get("max_players",50)))
			members=_parse_members(msg.members)
			samples.clear()
			for id in members:samples[id]=State.initial(members[id])
			index_members()
			offset_ms=int(msg.get("now",Time.get_ticks_msec()))-Time.get_ticks_msec()
			synced=true
			var acts={}
			for k in msg.get("actions",{}):acts[int(k)]=_parse_action(msg.actions[k])
			social.actions=acts
			var revs={}
			for k in msg.get("revisions",{}):revisions_set(int(k),int(msg.revisions[k]))
			var gp=_parse_groups(msg.get("groups",{}),msg.get("member_group",{}))
			voice.groups=gp[0]
			voice.member_group=gp[1]
			var pstates={}
			for k in msg.get("peer_states",{}):
				var ps=msg.peer_states[k]
				pstates[int(k)]={"opted":bool(ps.opted),"muted":bool(ps.muted),"speaking":bool(ps.speaking)}
			voice.peer_states=pstates
			running=true
			roster_changed.emit()
			launched.emit()
		"denied":
			finish(str(msg.get("reason","Connection denied.")))
		"roster":
			host_id=int(msg.get("host_id",host_id))
			title=str(msg.get("title",title))
			members=_parse_members(msg.get("members",{}))
			for id in samples.keys():
				if not members.has(id):
					social.revisions.erase(id)
					social.actions.erase(id)
					voice.peer_states.erase(id)
					safety.remove(id)
				elif samples[id][0]!=members[id].key:samples.erase(id)
			for id in members:
				if not samples.has(id):samples[id]=State.initial(members[id])
			roster_changed.emit()
		"pong":
			var sent=int(msg.get("t",0))
			if sent>0:
				var rtt=Time.get_ticks_msec()-sent
				pings[me]=roundi(lerpf(pings.get(me,rtt),rtt,.33))
			var pm=msg.get("pings",{})
			for k in pm:
				var id=int(k)
				if id!=me:pings[id]=int(pm[k])
			if msg.has("now"):
				var err_ms=int(msg.now)+int(pings.get(me,0)*.5)-host_time()
				offset_ms+=roundi(err_ms*.2) if absf(err_ms)<250 else err_ms
		"chat":
			var cid=int(msg.get("id",0))
			if members.has(cid):social.message.emit(cid,str(msg.get("text","")))
		"social_change":
			var sid=int(msg.get("id",0))
			if not members.has(sid):return
			var rev=int(msg.get("revision",0))
			var a=_parse_action(msg.get("action",{}))
			var pos=_parse_vec3(msg.get("pos",[0,0,0]))
			var yaw=float(msg.get("yaw",0.0))
			social.apply_change(sid,a,pos,yaw,rev)
		"social_prompt":
			var info=msg.get("info",{})
			if not info.is_empty():
				for key in ["sender","target","index","expires","ticket"]:
					if info.has(key):info[key]=int(info[key])
			social.pending=info
		"social_hint":
			social.hint.emit(str(msg.get("text","")))
		"voice_groups":
			var gp=_parse_groups(msg.get("groups",{}),msg.get("member_group",{}))
			voice.sync_groups(gp[0],gp[1])
		"voice_state":
			voice.receive_peer_state(int(msg.id),bool(msg.opted),bool(msg.muted),bool(msg.speaking))
		"voice_invite":
			var vi=msg.get("info",{})
			if not vi.is_empty():
				vi["group_id"]=int(vi.get("group_id",0))
				vi["expires"]=int(vi.get("expires",0))
				voice.receive_invite(vi)
		"voice_hint":
			voice.hint.emit(str(msg.get("text","")))
		"safety_hint":
			safety.hint.emit(str(msg.get("text","")))

func revisions_set(id:int,rev:int):
	social.revisions[id]=rev

func _handle_ws_binary(pkt:PackedByteArray):
	var n=pkt.size()
	if not running or n==0 or n%(State.WIDTH*4)!=0:return
	var floats=pkt.to_float32_array()
	_apply_snapshot(floats,MAX_ONLINE_LIMIT)

func host(number:int,label:String,person:Dictionary):
	if peer:return ERR_ALREADY_IN_USE
	if number<1024 or number>65535 or not State.valid_look(person.look,person.get("character",0)):return ERR_INVALID_PARAMETER
	var link=ENetMultiplayerPeer.new()
	# A small admission queue lets the 21st player receive a clear refusal.
	var err=link.create_server(number,LIMIT+3)
	if err!=OK:return err
	peer=link
	port=number
	rejected=0
	multiplayer.multiplayer_peer=peer
	hosting=true
	pings[1]=0
	me=1
	title=safety.sanitize_privacy(clean(label,26))
	if title.is_empty() or title=="[hidden]":title="Dublin"
	admit(1,person.nick,person.look,int(person.get("character",0)))
	return OK

func join(address:String,number:int,person:Dictionary):
	if peer:return ERR_ALREADY_IN_USE
	if number<1024 or number>65535 or not State.valid_look(person.look,person.get("character",0)):return ERR_INVALID_PARAMETER
	var link=ENetMultiplayerPeer.new()
	var err=link.create_client(address,number)
	if err!=OK:return err
	peer=link
	port=number
	profile=person
	deadline=Time.get_ticks_msec()+10000
	multiplayer.multiplayer_peer=peer
	return OK

func _connected():
	if not peer or hosting:return
	me=multiplayer.get_unique_id()
	request_entry.rpc_id(1,LAN_VERSION,profile.nick,profile.look,int(profile.get("character",0)))

func _incoming(id):
	if not peer or shutting:return
	if hosting and id!=1:pending[id]=Time.get_ticks_msec()+10000
	if peer:
		var remote=peer.get_peer(id)
		if remote:remote.set_timeout(16,3500,12000)

func _failed():
	if peer and not hosting:finish("Could not reach the host. Check the address and port.")

func _lost():
	if peer and not hosting:finish("The host disconnected. You can join another room.")

func _gone(id):
	pending.erase(id)
	if hosting and not shutting and members.has(id):
		members.erase(id)
		social.remove(id)
		voice.remove(id)
		safety.remove(id)
		social.revisions.erase(id)
		pings.erase(id)
		probes.erase(id)
		samples.erase(id)
		guards.erase(id)
		broadcast_roster()

@rpc("any_peer","call_remote","reliable")
func request_entry(version:int,nick:String,look:Vector3i,character:int=0):
	var id=multiplayer.get_remote_sender_id()
	if not hosting or shutting or not pending.has(id) or members.has(id):return
	var error=""
	if version!=LAN_VERSION:error="Different game version. Use the same build as the host."
	elif members.size()>=LIMIT:error="Room full. All 20 places are taken."
	elif clean(nick,16).is_empty() or nick.length()>32 or not State.valid_look(look,character):error="Invalid player profile."
	elif safety.contains_private_info(nick):error="Display name cannot contain phone, email, or IP."
	if not error.is_empty():
		denied.rpc_id(id,error)
		pending[id]=Time.get_ticks_msec()+1200
		return
	admit(id,nick,look,character)

func admit(id,nick,look,character):
	pending.erase(id)
	var taken={}
	var names={}
	for p in members.values():
		taken[p.slot]=true
		names[p.nick.to_lower()]=true
	var slot=0
	while taken.has(slot):slot+=1
	var label=clean(nick,16)
	if label.is_empty() or safety.contains_private_info(label):label="Player"
	var base=label.left(12)
	var suffix=2
	while names.has(label.to_lower()):
		label=base+" #"+str(suffix)
		suffix+=1
	members[id]={"nick":label,"slot":slot,"look":look,"character":character}
	renew(id)
	broadcast_roster()
	social.sync(id)
	voice.sync(id)
	if id!=1:measure(id,Time.get_ticks_msec())

func renew(id):
	serial+=1
	members[id].key=serial*LIMIT+members[id].slot
	samples[id]=State.initial(members[id])
	guards[id]=State.new(samples[id])

func broadcast_roster():
	for id in members:
		if id!=1:receive_roster.rpc_id(id,title,members,running)
	roster_changed.emit()

@rpc("authority","call_remote","reliable")
func receive_roster(label:String,list:Dictionary,started:bool):
	if not peer or hosting or shutting or not list.has(me):return
	deadline=0
	members=list
	title=label
	for id in samples.keys():
		if not members.has(id):
			social.revisions.erase(id)
			social.actions.erase(id)
		if not members.has(id) or samples[id][0]!=members[id].key:samples.erase(id)
	for id in members:
		if not samples.has(id):samples[id]=State.initial(members[id])
	var begin=started and not running
	running=started
	roster_changed.emit()
	if begin:launched.emit()

func launch():
	if not hosting or running:return
	running=true
	broadcast_roster()
	launched.emit()

func request_spawn():
	if online:ws_send_json({"type":"spawn"})
	elif hosting:respawn(me)
	else:spawn_again.rpc_id(1)

@rpc("any_peer","call_remote","reliable")
func spawn_again():
	if hosting:respawn(multiplayer.get_remote_sender_id())

func respawn(id):
	if not running or not members.has(id):return
	if Time.get_ticks_msec()-guards[id].born<800:return
	social.remove(id)
	renew(id)
	broadcast_roster()

func accept_sample(id,frame,revision=0):
	if not running or not guards.has(id) or shutting:return
	if revision!=social.revisions.get(id,0):return
	social.constrain(id,frame)
	var was_driving=samples[id][11]
	var check=guards[id].validate(frame,social.actions.has(id))
	if check==State.VALID:
		samples[id]=frame
		if was_driving and not frame[11]:social.unload(id)
	elif check==State.INVALID:
		rejected+=1
		if guards[id].needs_correction():
			if id==me:rejected_motion.emit()
			else:correct.rpc_id(id,samples[id])

@rpc("authority","call_remote","reliable")
func correct(frame:PackedFloat32Array):
	if running and frame.size()==State.WIDTH and frame[0]==members[me].key:
		samples[me]=frame
		rejected_motion.emit()

@rpc("any_peer","call_remote","unreliable",1)
func submit(frame:PackedFloat32Array,revision:int=0):
	if hosting:accept_sample(multiplayer.get_remote_sender_id(),frame,revision)

@rpc("authority","call_remote","unreliable",1)
func snapshot(batch:PackedFloat32Array):
	_apply_snapshot(batch,LIMIT)

func _apply_snapshot(batch:PackedFloat32Array,max_count:int):
	if not running or batch.size()%State.WIDTH!=0 or batch.size()>State.WIDTH*max_count:return
	for offset in range(0,batch.size(),State.WIDTH):
		var key=int(batch[offset])
		var id=by_key.get(key,0)
		if id==0 or id==me or not samples.has(id):continue
		if batch[offset+1]>samples[id][1]:samples[id]=batch.slice(offset,offset+State.WIDTH)

func index_members():
	by_key.clear()
	for id in members:by_key[members[id].key]=id

func _physics_process(_dt):
	if shutting:return
	var now=Time.get_ticks_msec()
	if online:
		if deadline>0 and now>deadline:
			finish("Could not reach the online server. Try again.")
			return
		if ws:_poll_ws(now)
		if not running:return
		if now<tick_at:return
		tick_at=now+INTERVAL_MS
		voice.tick(now)
		if world and is_instance_valid(world) and world.is_node_ready() and members.has(me):
			var rev=social.revisions.get(me,0)
			var frame=State.capture(world,members[me].key,sequence+1)
			var tx_key="%.2f,%.2f,%.2f,%.2f,%.2f,%d,%.2f,%.2f,%.2f,%.2f,%.2f,%d"%[
				frame[2],frame[3],frame[4],frame[5],frame[6],int(frame[11]),frame[12],frame[13],frame[14],frame[15],frame[16],rev]
			if tx_key==_last_tx_key and frame[8]<0 and now-_last_tx_at<IDLE_INTERVAL_MS:return
			_last_tx_key=tx_key
			_last_tx_at=now
			sequence+=1
			frame[1]=sequence
			for i in State.WIDTH:_tx_buf.encode_float(i*4,frame[i])
			_tx_buf.encode_s32(State.WIDTH*4,rev)
			if ws and ws.get_ready_state()==WebSocketPeer.STATE_OPEN:
				ws.send(_tx_buf,WebSocketPeer.WRITE_MODE_BINARY)
		return
	if not peer:return
	if deadline>0 and now>deadline:
		finish("Connection timed out. Check the host address and UDP port.")
		return
	if hosting and now>=next_probe:
		next_probe=now+1200
		for id in members:
			if id!=1:measure(id,now)
	if now<tick_at:return
	tick_at=now+INTERVAL_MS
	for id in pending.keys():
		if now>pending[id]:
			pending.erase(id)
			peer.disconnect_peer(id)
	if not running:return
	if hosting:
		social.tick(now)
	if running:
		voice.tick(now)
	if world and is_instance_valid(world) and world.is_node_ready():
		sequence+=1
		var frame=State.capture(world,members[me].key,sequence)
		var revision=social.revisions.get(me,0)
		if hosting:accept_sample(me,frame,revision)
		else:submit.rpc_id(1,frame,revision)
	if hosting and members.size()>1:
		# Bound packet size even with 20 active cars. Only admitted peers receive it.
		var batch=PackedFloat32Array()
		for id in samples:
			batch.append_array(samples[id])
			if batch.size()>=State.WIDTH*12:
				send_batch(batch)
				batch=PackedFloat32Array()
		if batch.size():send_batch(batch)

func send_batch(batch):
	for id in members:
		if id!=1:snapshot.rpc_id(id,batch)

@rpc("authority","call_remote","reliable")
func denied(reason:String):
	if not hosting:finish(reason)

func leave():
	if online:
		if shutting:return
		ws_send_json({"type":"leave"})
		finish("")
		return
	if not peer or shutting:return
	if hosting:
		for id in members:
			if id!=1:denied.rpc_id(id,"The host closed the room.")
	elif me and members.has(me):
		depart.rpc_id(1)
	if peer.host:peer.host.flush()
	finish("")

@rpc("any_peer","call_remote","reliable")
func depart():
	if not hosting:return
	var id=multiplayer.get_remote_sender_id()
	_gone(id)
	peer.disconnect_peer(id)

func finish(message):
	if shutting or (not peer and not online):return
	shutting=true
	_close.call_deferred(message)

func _close(message):
	world=null
	social.reset()
	voice.reset()
	safety.reset()
	hosting=false
	online=false
	ws_joined=false
	host_id=1
	max_players=LIMIT
	_last_tx_key=""
	_last_tx_at=0
	if ws:
		ws.close()
		ws=null
	if peer:peer.close()
	multiplayer.multiplayer_peer=OfflineMultiplayerPeer.new()
	peer=null
	members.clear()
	samples.clear()
	guards.clear()
	pending.clear()
	by_key.clear()
	pings.clear()
	probes.clear()
	offset_ms=0
	synced=false
	next_probe=0
	running=false
	deadline=0
	me=0
	sequence=0
	shutting=false
	closed.emit(message)

func _exit_tree():
	if ws:ws.close()
	if peer:peer.close()

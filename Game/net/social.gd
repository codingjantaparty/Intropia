extends Node
# Only the host commits social state. Reliable changes carry a revision so old
# motion packets in flight can never move someone back into a previous seat.
signal changed(id,action,point,facing)
signal message(id,line)
signal hint(line)
const Rest=preload("res://rest.gd")
const Contact=preload("res://sandbox/solid_contact.gd")
const EMOTES=["Wave","Namaste","Dance","Clap","Laugh","Sit"]
const DURATIONS=[2550,2800,7100,3250,2600,0]
const CAR_SEATS=[Vector3(.36,.801,.199),Vector3(-.36,.801,.199),Vector3(.36,.80,1.01),Vector3(-.36,.80,1.01)]
const BOARD_SPEED=1.0
const PAIRS=["Handshake","Hug","High-five","Fist bump"]
const SPACING=[.94,.43,.82,1.07]
const PAIR_TIME=[2350,2900,1780,1600]
const REACH=3.2
var invitations={}
var pending={}
var last_invite={}
var ticket=0
var places=preload("res://net/hangouts.gd").new()
var room
var actions={}
var revisions={}
var last_chat={}
var last_command={}

func _ready():
	room=get_parent()

func reset():
	invitations.clear()
	pending={}
	last_invite.clear()
	actions.clear()
	revisions.clear()
	last_chat.clear()
	last_command.clear()

func now():
	return room.host_time()

func pos(f):
	return Vector3(f[2],f[3],f[4])

func car(f):
	return Vector3(f[12],0,f[13])

func sync(id):
	if id!=1:init_actions.rpc_id(id,actions,revisions,now())

@rpc("authority","call_remote","reliable")
func init_actions(list:Dictionary,versions:Dictionary,sent:int):
	if room.hosting or (not room.peer and not room.online):return
	actions=list
	revisions=versions
	if not room.synced:room.offset_ms=sent-Time.get_ticks_msec()

func send(cmd:String,index:int=0,target:int=0):
	if not room.running:return
	if room.online:
		var msg={"type":"social","cmd":cmd,"index":index,"target":target}
		if cmd=="seat" and places.get_seat(index):
			var s=places.seats[index]
			msg["pos"]=[s.pos.x,s.pos.y,s.pos.z]
			msg["yaw"]=s.yaw
		room.ws_send_json(msg)
		if cmd=="rise":
			# Older servers only understand stop. Do not strand a seated
			# player if the server never acknowledges the stand-up phase.
			var revision=revisions.get(room.me,0)
			await get_tree().create_timer(1.).timeout
			if room.online and revisions.get(room.me,0)==revision and Rest.active(actions.get(room.me,{})):
				send("stop")
		return
	if room.hosting:handle(1,cmd,index,target)
	else:request.rpc_id(1,cmd,index,room.members[room.me].key,target)

@rpc("any_peer","call_remote","reliable")
func request(cmd:String,index:int,key:int,target:int):
	var id=multiplayer.get_remote_sender_id()
	if room.hosting and room.members.has(id) and key==room.members[id].key:
		handle(id,cmd,index,target)

func notify(id,line):
	if id==1:hint.emit(line)
	else:feedback.rpc_id(id,line)

@rpc("authority","call_remote","reliable")
func feedback(line:String):
	hint.emit(line)

func say(line:String):
	if room.online:
		room.ws_send_json({"type":"chat","text":line})
		return
	if room.hosting:chat(1,line)
	elif room.running:write_chat.rpc_id(1,line)

@rpc("any_peer","call_remote","reliable")
func write_chat(line:String):
	if room.hosting:chat(multiplayer.get_remote_sender_id(),line)

func chat(id,line):
	if not room.running or not room.members.has(id) or line.length()>160:return
	var clean=room.clean(line,96)
	if room.safety:clean=room.safety.sanitize_privacy(clean)
	if clean.is_empty() or now()-last_chat.get(id,-1000)<550:return
	last_chat[id]=now()
	for peer in room.members:
		if peer!=1:receive_chat.rpc_id(peer,id,clean)
	message.emit(id,clean)

@rpc("authority","call_remote","reliable")
func receive_chat(id:int,line:String):
	if room.running and room.members.has(id):message.emit(id,line)

func taken(kind,index,driver=0):
	for a in actions.values():
		if a.kind==kind and a.index==index and a.get("driver",0)==driver:return true
	return false

func vacancy(driver):
	for i in range(1,CAR_SEATS.size()):
		if not taken("ride",i,driver):return i
	return 0

func available(id):
	return room.samples.has(id) and not actions.has(id) and not room.samples[id][11] and room.samples[id][8]<0

func handle(id,cmd,index,target=0):
	if not room.running or not room.members.has(id) or room.shutting:return
	if cmd in ["yes","no"]:
		respond(id,index,cmd=="yes")
		return
	if cmd in ["lie","rise"]:
		var current=actions.get(id,{})
		if not Rest.active(current) or current.end:return
		var next=current.duplicate()
		if cmd=="lie":
			if current.kind!="emote" or current.has("lie"):return
			Rest.recline(next,now())
		else:Rest.rise(next,now())
		commit(id,next,next.pos,next.yaw)
		return
	if now()-last_command.get(id,-1000)<85 and cmd!="stop":return
	last_command[id]=now()
	if cmd=="stop":
		if actions.has(id):release(id)
		return
	if not available(id):return
	if cmd=="pair":
		invite(id,target,index)
		return
	var f=room.samples[id]
	var p=pos(f)
	var a={"kind":cmd,"index":index,"start":now(),"end":0,"pos":p,"yaw":f[5]}
	match cmd:
		"emote":
			if index<0 or index>=EMOTES.size():return
			if DURATIONS[index]:a.end=a.start+DURATIONS[index]
		"seat":
			var seat=places.get_seat(index)
			if not seat:return
			if p.distance_to(seat.pos)>2.15:return notify(id,"Move closer to the seat")
			if taken(cmd,index):return notify(id,"That seat is taken")
			a.exit=p
			a.from_yaw=f[5]
			a.pos=seat.pos
			a.yaw=seat.yaw
		"ride":
			if not room.samples.has(index) or index==id:return
			var v=room.samples[index]
			if not v[11] or absf(v[15])>BOARD_SPEED:return notify(id,"Wait for the driver to stop")
			if p.distance_to(car(v))>3.6:return notify(id,"Move closer to the car")
			a.driver=index
			a.index=vacancy(index)
			if not a.index:return notify(id,"All four seats are taken")
			a.pos=car(v)
			a.yaw=v[14]
		_:return
	cancel(id,"Request cancelled")
	commit(id,a,a.pos,a.yaw)

func pin(f,p,yaw):
	f[2]=p.x
	f[3]=p.y
	f[4]=p.z
	f[5]=yaw
	f[6]=0
	f[8]=-1
	f[10]=0
	f[11]=0

func constrain(id,f):
	if not actions.has(id) or f.size()!=room.State.WIDTH:return
	var a=actions[id]
	if a.kind=="ride":
		var driver=room.samples[a.driver]
		pin(f,car(driver),driver[14])
	else:pin(f,a.pos,a.yaw)

func commit(id,a,p,yaw):
	var f=room.samples[id].duplicate()
	pin(f,p,yaw)
	room.samples[id]=f
	room.guards[id].last=f
	room.guards[id].walk_credit=1.5
	var revision=revisions.get(id,0)+1
	for peer in room.members:
		if peer!=1:apply_change.rpc_id(peer,id,a,p,yaw,revision)
	apply_change(id,a,p,yaw,revision)

@rpc("authority","call_remote","reliable")
func apply_change(id:int,a:Dictionary,p:Vector3,yaw:float,revision:int):
	if not room.running or not room.samples.has(id):return
	revisions[id]=revision
	if a.is_empty():actions.erase(id)
	else:actions[id]=a
	pin(room.samples[id],p,yaw)
	changed.emit(id,a,p,yaw)

func safe_exit(id,a):
	var v=room.samples[a.driver]
	var sign_x=signf(CAR_SEATS[a.index].x)
	var row=.95 if a.index>1 else -.23
	for distance in [1.65,2.23,2.85,3.4]:
		for side in [sign_x,-sign_x]:
			for z in [row,-1.32,1.72,0.]:
				var p=car(v)+Vector3(side*distance,0,z).rotated(Vector3.UP,v[14])
				if Contact.normal(p,.36)!=Vector3.ZERO:continue
				var free=true
				for peer in room.samples:
					var other=room.samples[peer]
					var local=(p-car(other)).rotated(Vector3.UP,-other[14])
					if (bool(other[11]) and absf(local.x)<1.3 and absf(local.z)<2.53) or (peer!=id and pos(other).distance_to(p)<.64):
						free=false
						break
				if free:return p
	return pos(room.State.initial(room.members[id]))

func release(id,forced=false):
	var a=actions[id]
	if a.kind=="pair":
		var other=actions[a.partner]
		commit(a.partner,{},other.pos,other.yaw)
	var p=a.get("exit",a.pos)
	if a.kind=="ride":
		var v=room.samples[a.driver]
		if not forced and absf(v[15])>BOARD_SPEED:return notify(id,"Wait for the car to stop")
		p=safe_exit(id,a)
		a.yaw=v[14]
	commit(id,{},p,a.get("from_yaw",a.yaw))

func unload(driver):
	for id in actions.keys():
		if actions[id].get("driver",0)==driver:release(id,true)

func remove(id):
	cancel(id,"Request cancelled")
	last_invite.erase(id)
	unload(id)
	if actions.has(id):release(id,true)
	last_command.erase(id)
	last_chat.erase(id)

func tick(time):
	for id in invitations.keys():
		if not invitations.has(id):continue
		var info=invitations[id]
		if time>=info.expires:cancel(id,"Request expired")
		elif not in_range(info.sender,info.target):cancel(id,"Both players must stay nearby on foot")
	for id in actions.keys():
		if actions.has(id) and actions[id].end and time>=actions[id].end:release(id)


func in_range(id,target):
	return id!=target and available(id) and available(target) and pos(room.samples[id]).distance_to(pos(room.samples[target]))<=REACH

func invite(id,target,index):
	if index<0 or index>=PAIRS.size() or not in_range(id,target):return notify(id,"Move closer to a player on foot")
	if invitations.has(id) or invitations.has(target):return notify(id,"A request is already pending")
	if now()-last_invite.get(id,-3000)<1800:return notify(id,"Wait a moment before asking again")
	last_invite[id]=now()
	ticket+=1
	var info={"sender":id,"target":target,"index":index,"expires":now()+10000,"ticket":ticket}
	for peer in [id,target]:
		invitations[peer]=info
		if peer==1:prompt(info)
		else:prompt.rpc_id(peer,info)

@rpc("authority","call_remote","reliable")
func prompt(info:Dictionary):
	pending=info

func cancel(id,reason):
	if not invitations.has(id):return
	var info=invitations[id]
	for peer in [info.sender,info.target]:
		invitations.erase(peer)
		if not room.members.has(peer):continue
		if peer==1:prompt({})
		else:prompt.rpc_id(peer,{})
		if reason:notify(peer,reason)

func clear_space(p,id,target):
	if Contact.normal(p,.34,false,false,true)!=Vector3.ZERO:return false
	for peer in room.samples:
		var f=room.samples[peer]
		var local=(p-car(f)).rotated(Vector3.UP,-f[14])
		if bool(f[11]) and absf(local.x)<1.28 and absf(local.z)<2.48:return false
		if peer not in [id,target] and pos(f).distance_to(p)<.56:return false
	return true

func respond(id,token,accept):
	var info=invitations.get(id,{})
	if not info or token!=info.ticket:return
	if not accept:return cancel(id,"Request declined" if id==info.target else "Request cancelled")
	if id!=info.target:return
	var sender=info.sender
	if now()>=info.expires or not in_range(sender,id):return cancel(id,"Request expired or out of range")
	var first=pos(room.samples[sender])
	var second=pos(room.samples[id])
	var center=(first+second)*.5
	var dir=(second-first).slide(Vector3.UP).normalized()
	if dir.is_zero_approx():dir=Vector3.FORWARD
	var offset=dir*SPACING[info.index]*.5
	for point in [first.lerp(center,.5),center-offset,center,center+offset,second.lerp(center,.5)]:
		if not clear_space(point,sender,id):return cancel(id,"Move into open space and try again")
	cancel(id,"")
	var start=now()+160
	for peer in [sender,id]:
		var facing=dir if peer==sender else -dir
		var yaw=atan2(-facing.x,-facing.z)
		var p=center-offset if peer==sender else center+offset
		var a={"kind":"pair","index":info.index,"partner":id if peer==sender else sender,
			"start":start,"end":start+PAIR_TIME[info.index],"pos":p,"yaw":yaw,"lead":peer==sender}
		commit(peer,a,p,yaw)

extends Node
const Service=preload("res://net/room.gd")
const State=preload("res://net/player_state.gd")
var server
var clients=[]
var port=31971
var reasons=[]
var failures=0

func _ready():
	run.call_deferred()

func check(ok,label):
	if not ok:
		failures+=1
		push_error("FAIL "+label)
	else:print("PASS ",label)
	return ok

func service():
	var scope=Node.new()
	add_child(scope)
	get_tree().set_multiplayer(SceneMultiplayer.new(),scope.get_path())
	var r=Service.new()
	r.name="Room"
	scope.add_child(r)
	r.closed.connect(func(reason):reasons.append(reason))
	return r

func client(character=0):
	var r=service()
	clients.append(r)
	var err=r.join("127.0.0.1",port,{"nick":"Amar","character":character,"look":Vector3i(2,5 if character==0 else 2,4)})
	assert(err==OK)
	return r

func until(condition,limit=3500):
	var stop=Time.get_ticks_msec()+limit
	while Time.get_ticks_msec()<stop:
		if condition.call():return true
		await get_tree().process_frame
	return false

func run():
	server=service()
	var person={"nick":"Nisha","look":Vector3i.ZERO}
	while server.host(port,"Bazaar",person)!=OK:
		port+=1
		if port>=31980:
			push_error("Could not bind room")
			get_tree().quit(1)
			return
	var probe=State.initial(server.members[1])
	var invalid=probe.duplicate()
	invalid[1]=1
	invalid[3]=NAN
	check(State.new(probe).validate(invalid)==State.INVALID,"non-finite coordinates rejected")
	invalid=probe.duplicate()
	invalid[1]=2
	invalid[11]=1
	invalid[15]=55
	check(State.new(probe).validate(invalid)==State.INVALID,"invalid driving speed rejected")
	check(not State.valid_look(Vector3i(4,0,1)) and not State.valid_look(Vector3i(1,-1,2)),"invalid avatar indices rejected")
	check(not State.valid_look(Vector3i(0,6,0)) and not State.valid_look(Vector3i(0,3,0),1),"character-specific hair limits")
	var a=client()
	var b=client(2)
	if not check(await until(func():return a.members.size()==3 and b.members.size()==3),"3 peers in lobby"):
		get_tree().quit(1)
		return
	check(a.members[a.me].nick!=b.members[b.me].nick and b.members[a.me].look==Vector3i(2,5,4),"duplicate names and bald Max on another client")
	check(a.members[b.me].character==2 and a.members[b.me].look==Vector3i(2,2,4),"Zoya and her appearance replicated")
	check(not State.valid_look(Vector3i(0,3,0),2) and not State.valid_look(Vector3i.ZERO,3),"invalid hair colour and unknown model rejected")
	server.launch()
	check(await until(func():return a.running and b.running),"host starts all clients")
	var f=State.initial(a.members[a.me])
	f[1]=1
	f[2]-=.65
	f[3]=.72
	f[6]=4.1
	f[8]=.45
	a.submit.rpc_id(1,f)
	check(await until(func():return b.samples[a.me][1]==1 and b.samples[a.me][3]>.7),"walk and jump delivered to another client")
	await get_tree().create_timer(.05).timeout
	# Put a shared car next to the test player, then claim it as in gameplay.
	server.vehicles[0].x=f[12]
	server.vehicles[0].z=f[13]
	a.request_car_claim(0)
	check(await until(func():return b.vehicle_driver(0)==a.me),"vehicle claimed on all peers")
	f[1]=2
	f[2]=f[12]
	f[3]=0
	f[4]=f[13]
	f[11]=1
	f[15]=14
	f[8]=-1
	a.submit.rpc_id(1,f)
	check(await until(func():return b.samples[a.me][11]==1),"owner enters vehicle")
	await get_tree().create_timer(.05).timeout
	f[1]=3
	f[4]-=1.5
	f[13]=f[4]
	a.submit.rpc_id(1,f)
	check(await until(func():return b.samples[a.me][13]==f[13]),"vehicle moves on third peer")
	await get_tree().create_timer(.05).timeout
	f[1]=4
	f[4]=0
	f[13]=0
	a.submit.rpc_id(1,f)
	check(await until(func():return server.rejected>0) and server.samples[a.me][1]==3,"teleport denied by host")
	for i in 17:client()
	check(await until(func():return clients.all(func(c):return c.members.size()==20 and c.running),8000),"20 admitted including host and mid-game joins")
	var late=clients.back()
	check(await until(func():return late.samples[a.me][1]==3),"late join receives moving car")
	await get_tree().create_timer(.1).timeout
	for peer in clients:
		var update=State.initial(peer.members[peer.me])
		update[1]=8
		update[2]+=.12
		update[6]=1.45
		peer.submit.rpc_id(1,update)
	check(await until(func():return clients.all(func(c):return c.me==a.me or c.samples[a.me][1]==8) and clients.all(func(c):return c.me==late.me or c.samples[late.me][1]==8)),"both snapshot batches reach the full room")
	var extra=client()
	check(await until(func():return not extra.peer) and reasons.back().contains("full") and server.members.size()==20,"21st participant denied cleanly")
	var id=a.me
	var slot=a.members[id].slot
	var key=a.members[id].key
	a.leave()
	check(await until(func():return not server.members.has(id) and not b.samples.has(id) and not a.peer),"leave cleans registry and snapshots")
	var next=client()
	check(await until(func():return next.running) and next.members[next.me].slot==slot and next.members[next.me].key!=key,"reused slot has a fresh generation")
	await get_tree().create_timer(.85).timeout
	var old_key=next.members[next.me].key
	next.request_spawn()
	check(await until(func():return next.members[next.me].key!=old_key and b.members[next.me].key!=old_key),"client respawn updates generation for everyone")
	var lost=b.me
	b.peer.close()
	check(await until(func():return not server.members.has(lost),15000),"transport loss removes player")
	server.leave()
	check(await until(func():return not server.peer and not next.peer and not next.running and next.members.is_empty()),"host departure releases room")
	check(server.host(port,"Again",person)==OK,"rehost on same UDP port")
	server.leave()
	await get_tree().process_frame
	print("Room verification failures ",failures)
	get_tree().quit(int(failures>0))

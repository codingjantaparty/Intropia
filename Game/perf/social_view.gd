extends "res://perf/room_view.gd"

func tap(k):
	var e=InputEventKey.new()
	e.keycode=k
	e.pressed=true
	game._input(e)

func delay(ms=180):
	var deadline=Time.get_ticks_msec()+ms
	while Time.get_ticks_msec()<deadline:await get_tree().process_frame

func position_at(p):
	game.pos=Vector3(p.x,0,p.z)
	game.ground=game.combat.floor_y(game.pos)
	game.player.position=p
	game.camera_update(0)
	var f=room.samples[1]
	room.social.pin(f,p,0)
	room.guards[1].last=f

func run():
	lobby.input_port.text="31992"
	lobby.connect_room()
	var scope=Node.new()
	add_child(scope)
	get_tree().set_multiplayer(SceneMultiplayer.new(),scope.get_path())
	guest=preload("res://net/room.gd").new()
	guest.name="Room"
	var shell=Node.new()
	shell.name="MCV"
	scope.add_child(shell)
	shell.add_child(guest)
	assert(guest.join("127.0.0.1",31992,{"nick":"Aryan","look":Vector3i(2,2,3)})==OK)
	await wait_for(func():return guest.members.size()==2)
	await capture(10)
	room.launch()
	await wait_for(func():return game!=null and guest.running)
	view=game.get_node("Replicas")
	await wait_for(func():return view.replicas.has(guest.me))
	game.paused=false
	var net=room.social
	var id=guest.me
	var other=view.replicas[id]
	game.orbit=PI
	tap(KEY_B)
	await capture(11)
	tap(KEY_2)
	assert(net.taken("emote",1))
	await delay(540)
	await capture(12)
	tap(KEY_E)
	await delay()
	position_at(net.places.TEA+Vector3.BACK*1.4)
	room.social.pin(room.samples[id],net.places.TEA+Vector3.FORWARD*1.45,0)
	game.orbit=.74
	tap(KEY_E)
	guest.social.send("seat",7)
	await wait_for(func():return net.actions.size()==2)
	assert(net.taken("seat",6))
	tap(KEY_Y)
	assert(game.social.field.visible)
	game.social.submit("Chai for two?")
	await capture(13)
	tap(KEY_E)
	guest.social.send("stop")
	await wait_for(func():return net.actions.is_empty())
	await delay()
	position_at(net.places.DHABA+Vector3(-.48,0,1.9))
	room.social.pin(room.samples[id],net.places.DHABA+Vector3(.48,0,-1.9),0)
	game.orbit=-1.14
	tap(KEY_E)
	guest.social.send("seat",11)
	await wait_for(func():return net.actions.size()==2)
	await capture(14)
	tap(KEY_E)
	guest.social.send("stop")
	await wait_for(func():return net.actions.is_empty())
	await delay()
	game.orbit=0
	var car=room.samples[id]
	car[11]=1
	car[2]=car[12]
	car[4]=car[13]
	position_at(net.car(car)+Vector3.LEFT*1.74)
	await wait_for(func():return other.driving)
	tap(KEY_E)
	await wait_for(func():return game.social.riding())
	game.orbit=2.6
	game.zoom=.65
	var friends=[]
	for i in 2:
		var rider=extra_player(["Nisha","Ali"][i],i)
		friends.append(rider)
		await wait_for(func():return rider.running and view.replicas.has(rider.me))
		net.pin(room.samples[rider.me],net.car(car)+Vector3.RIGHT*1.8,0)
		rider.social.send("ride",id)
		await wait_for(func():return net.actions.has(rider.me))
	game.orbit=1.98
	game.pitch=.022
	await capture(15)
	assert(net.actions.size()==3)
	for i in 2:
		var relative=other.vehicle.to_local(view.replicas[friends[i].me].rig.global_position)
		assert(absf(relative.x-net.CAR_SEATS[2+i].x)<.02 and absf(relative.z-1.01)<.02)
	print("PASS all three passenger sockets on one car")
	for rider in friends:
		rider.leave()
		await wait_for(func():return not rider.peer)
	await wait_for(func():return net.actions.size()==1)
	game.pitch=.095
	var seat=other.vehicle.to_local(game.player.global_position)
	assert(absf(seat.x+.36)<.02)
	tap(KEY_E)
	assert(not game.social.busy() and game.player.scale.is_equal_approx(Vector3.ONE))
	print("PASS in-world emotes, seating, chat field, passenger placement and exit")
	car[11]=0
	for index in 4:
		await delay(180)
		net.last_invite.clear()
		game.zoom=.75
		game.orbit=.18
		position_at(Vector3(-.69,0,30.3))
		net.pin(room.samples[id],Vector3(.69,0,30.3),0)
		await wait_for(func():return not other.driving and other.rig.position.x<1)
		guest.social.send("pair",index,1)
		await wait_for(func():return not net.pending.is_empty())
		if index==0:await capture(16)
		tap(KEY_Y)
		assert(net.actions.size()==2)
		await delay(812 if index==2 else 925)
		await capture(index+17)
		assert(net.actions.size()==2)
		if index!=1:
			var separation=game.player.fist_socket(false).distance_to(other.rig.fist_socket(false))
			print("Contact ",index," gap ",separation)
			assert(separation<.14)
		tap(KEY_E)
		await wait_for(func():return guest.social.actions.is_empty())
	print("PASS four paired poses and matched arm reach")
	guest.leave()
	await wait_for(func():return room.members.size()==1)
	exit_city()
	await wait_for(func():return game==null)
	for i in 8:await get_tree().process_frame
	get_tree().quit()


func extra_player(nick,i):
	var scope=Node.new()
	add_child(scope)
	get_tree().set_multiplayer(SceneMultiplayer.new(),scope.get_path())
	var shell=Node.new()
	shell.name="MCV"
	scope.add_child(shell)
	var rider=preload("res://net/room.gd").new()
	rider.name="Room"
	shell.add_child(rider)
	assert(rider.join("127.0.0.1",31992,{"nick":nick,"look":Vector3i(i+2,i,i)})==OK)
	return rider

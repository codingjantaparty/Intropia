extends "res://perf/duo_check.gd"
# Two separate running game instances. Everything is driven by player inputs.
func tap(code):
	await key(code)
	await key(code,false)

func check_session():
	if not host_side:
		lobby.tab(true)
		lobby.input_target.text="127.0.0.1"
	lobby.input_port.text="31993"
	lobby.input_name.text="Host" if host_side else "Guest"
	lobby.connect_room()
	await until(func():return room.members.size()==2)
	if host_side:room.launch()
	await until(func():return game!=null)
	var others=room.members.keys()
	others.erase(room.me)
	var other=others[0]
	var view=game.get_node("Replicas")
	await until(func():return view.replicas.has(other))
	game.paused=false
	var net=room.social
	var replica=view.replicas[other]
	if host_side:
		await until(func():return net.pending and net.pending.sender==other)
		await tap(KEY_Y)
		await until(func():return net.actions.size()==2)
		await until(func():return not net.actions)
		await until(func():return game.social.history.size()==1)
		assert(game.social.history[0].text=="wasd")
		print("PASS received pair invite, accepted, finished and received guest chat")
		await key(KEY_A)
		await until(func():return game.pos.x< -2.42)
		await key(KEY_A,false)
		await tap(KEY_E)
		print("Driver input ",game.pos," ",game.driving," ",game.notice)
		await until(func():return game.driving)
		await until(func():return net.taken("ride",1,1))
		await key(KEY_W)
		await until(func():return game.pos.z<23)
		await key(KEY_W,false)
		await key(KEY_SPACE)
		await until(func():return absf(game.speed)<.05)
		await key(KEY_SPACE,false)
		await until(func():return not net.actions)
		assert(room.rejected==0)
		print("PASS drove with passenger and zero rejected moves")
		await until(func():return room.members.size()==1)
	else:
		await get_tree().create_timer(.5).timeout
		await key(KEY_A)
		await until(func():return game.pos.x<.1)
		await key(KEY_A,false)
		await get_tree().create_timer(.35).timeout
		await tap(KEY_B)
		await tap(KEY_7)
		await until(func():return net.actions.size()==2)
		await until(func():return not net.actions)
		await tap(KEY_Y)
		assert(game.social.field.has_focus())
		var before=game.pos
		for c in "wasd":
			var event=InputEventKey.new()
			event.keycode=c.to_upper().unicode_at(0)
			event.unicode=c.unicode_at(0)
			event.pressed=true
			Input.parse_input_event(event)
			await key(event.keycode,false)
		await tap(KEY_ENTER)
		assert(before.distance_to(game.pos)<.03 and not game.social.field.visible)
		await until(func():return replica.driving)
		await key(KEY_A)
		await until(func():return game.pos.x< -2.)
		await key(KEY_A,false)
		await get_tree().create_timer(.22).timeout
		print("Passenger input ",game.pos," ",game.social.nearest())
		await tap(KEY_E)
		await until(func():return game.social.riding())
		var start=game.pos
		var worst=0.
		while game.pos.z>23.5:
			await get_tree().process_frame
			worst=maxf(worst,game.pos.distance_to(replica.vehicle.position))
		assert(start.distance_to(game.pos)>5 and worst<.001)
		print("PASS passenger camera and vehicle stayed together, max deviation (m) ",worst)
		await until(func():return absf(room.samples[1][15])<.1)
		await tap(KEY_E)
		await until(func():return not game.social.busy())
		assert(game.pos.distance_to(replica.vehicle.position)<3.)
		await key(KEY_W)
		await get_tree().create_timer(.45).timeout
		await key(KEY_W,false)
		print("PASS released control and walked after ride")
	exit_city()
	await until(func():return game==null and not room.peer)
	for i in 24:await get_tree().process_frame
	print("PASS lobby return")
	get_tree().quit()


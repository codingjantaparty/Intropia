extends "res://net/start.gd"
# Run one process with -- host-test and another with -- guest-test.
var host_side=false
var passed=false

func _ready():
	await super._ready()
	host_side=OS.get_cmdline_user_args().has("host-test")
	check_session.call_deferred()
	get_tree().create_timer(38).timeout.connect(func():get_tree().quit(1))

func until(predicate):
	for i in 700:
		if predicate.call():return
		await get_tree().process_frame
	push_error("Timed out in two-instance test")
	get_tree().quit(1)

func key(code,on=true):
	var event=InputEventKey.new()
	event.keycode=code
	event.physical_keycode=code
	event.pressed=on
	Input.parse_input_event(event)
	await get_tree().physics_frame
	await get_tree().physics_frame

func check_session():
	if not host_side:
		lobby.tab(true)
		lobby.input_target.text="127.0.0.1"
		lobby.cycle(0,3)
		lobby.cycle(1,2)
		lobby.cycle(2,2)
	lobby.input_port.text="31989"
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
	var r=view.replicas[other]
	game.paused=false
	if host_side:
		assert(room.members[other].look==Vector3i(3,2,2) and r.label.text=="Guest")
		var start=r.rig.position
		await until(func():return r.rig.position.distance_to(start)>.18)
		await until(func():return r.rig.position.y>.22)
		print("PASS guest movement, avatar and jump in host process")
		await until(func():return r.driving)
		var z=r.vehicle.position.z
		await until(func():return r.vehicle.position.z<z-2)
		await until(func():return not r.driving)
		assert(room.rejected==0)
		print("PASS guest drive with no rejected movement")
		await until(func():return view.replicas.is_empty())
		assert(room.members.size()==1)
		exit_city()
	else:
		await get_tree().create_timer(.85).timeout
		await key(KEY_W)
		await get_tree().create_timer(.32).timeout
		await key(KEY_W,false)
		await key(KEY_SPACE)
		await key(KEY_SPACE,false)
		await until(func():return game.motion.jump_time<0)
		await key(KEY_E)
		await key(KEY_E,false)
		assert(game.driving)
		await key(KEY_W)
		await get_tree().create_timer(1.15).timeout
		await key(KEY_W,false)
		await key(KEY_SPACE)
		await until(func():return absf(game.speed)<.05)
		await key(KEY_SPACE,false)
		await key(KEY_E)
		await key(KEY_E,false)
		assert(not game.driving)
		await get_tree().create_timer(.38).timeout
		await key(KEY_ESCAPE)
		await key(KEY_ESCAPE,false)
		await key(KEY_Q)
		await key(KEY_Q,false)
	await until(func():return game==null and lobby.visible and not room.peer)
	print("PASS escaped cleanly to lobby")
	get_tree().quit()

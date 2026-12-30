extends "res://net/start.gd"

var guest
var view
var rendered=true

func _ready():
	await super._ready()
	rendered=DisplayServer.get_name()!="headless"
	run.call_deferred()

func capture(index):
	for i in 8:await get_tree().process_frame
	if rendered:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../Temp/room%d.png"%index))

func wait_for(condition):
	for i in 240:
		if condition.call():return
		await get_tree().process_frame
	push_error("Timed out")

func run():
	await capture(1)
	lobby.cycle(0,1)
	lobby.cycle(1,1)
	lobby.cycle(2,1)
	lobby.input_port.text="31985"
	lobby.connect_room()
	assert(room.hosting)
	var scope=Node.new()
	add_child(scope)
	get_tree().set_multiplayer(SceneMultiplayer.new(),scope.get_path())
	guest=preload("res://net/room.gd").new()
	guest.name="Room"
	var shell=Node.new()
	shell.name="MCV"
	scope.add_child(shell)
	shell.add_child(guest)
	assert(guest.join("127.0.0.1",31985,{"nick":"Aryan","look":Vector3i(2,2,3)})==OK)
	await wait_for(func():return guest.members.size()==2)
	await capture(2)
	room.launch()
	await wait_for(func():return game!=null and guest.running)
	await capture(3)
	view=game.get_node("Replicas")
	assert(view.replicas.size()==1)
	var replica=view.replicas[guest.me]
	var f=guest.State.initial(guest.members[guest.me])
	game.paused=false
	var has_override=false
	for item in game.player.base_materials:
		if item[0].get_surface_override_material(item[1]):has_override=true
	assert(has_override)
	assert(replica.label.text=="Aryan" and view.own_tag.text==room.members[1].nick)
	assert(game.nearest_vehicle()==game.fleet[0])
	print("PASS lobby controls, selected outfits, real game, both nametags and assigned parking")
	var p=game.pos
	game.motion.request_jump()
	game.move_person(.02,1,0,false)
	await wait_for(func():return guest.samples[1][3]>.1)
	await wait_for(func():return game.motion.jump_time<0)
	print("PASS local jump replicated through live controller")
	f[1]=1
	f[2]=f[12]
	f[4]=f[13]
	f[11]=1
	f[15]=8
	guest.submit.rpc_id(1,f)
	await wait_for(func():return replica.driving)
	game.toggle_vehicle()
	assert(game.driving)
	game.move_car(.12,1,0,false)
	await wait_for(func():return guest.samples[1][11]==1)
	assert(replica.vehicle.is_ancestor_of(replica.rig))
	await capture(4)
	game.toggle_vehicle()
	f[1]=2
	f[2]-=1.75
	f[11]=0
	f[15]=0
	guest.submit.rpc_id(1,f)
	await wait_for(func():return not replica.driving and guest.samples[1][11]==0)
	assert(not replica.vehicle.is_ancestor_of(replica.rig))
	assert(game.pos.distance_to(p)>0)
	print("PASS human and remote drivers, car entry and exit")
	guest.leave()
	await wait_for(func():return view.replicas.is_empty())
	exit_city()
	await wait_for(func():return game==null)
	await get_tree().process_frame
	assert(lobby.visible and not room.peer)
	lobby.tab(true)
	await capture(5)
	lobby.play_solo()
	await wait_for(func():return game!=null)
	assert(not game.room and game.traffic.size()==8)
	for i in 24:await get_tree().process_frame
	exit_city()
	await get_tree().process_frame
	await get_tree().process_frame
	for i in 20:await get_tree().process_frame
	print("PASS peer removal, lobby return and solo fallback")
	get_tree().quit()

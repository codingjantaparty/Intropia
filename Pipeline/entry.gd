extends SceneTree
func _initialize():run.call_deferred()
func run():
	var game=load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	assert(game.combat.partner==null and game.combat.targets.size()==13)
	assert(game.free_walk(Vector3(-2.42,0,26.6)))
	var key=InputEventKey.new()
	key.keycode=KEY_E
	key.pressed=true
	var auto=game.traffic[3]
	game.pos=auto.position+Vector3.RIGHT*1.33
	game.player.position=game.pos
	game._input(key)
	assert(game.driving and auto==game.car and not auto.get_node("Driver").visible)
	game.hud.hide()
	game.cam.position=auto.to_global(Vector3(-.45,1.46,-3.45))
	game.cam.look_at(auto.to_global(Vector3(0,1,-.25)))
	game.cam.fov=38
	for i in 15:await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../Play/auto-entry.png"))
	game._input(key)
	assert(not game.driving and game.free_walk(game.pos))
	print("PASS: cleared spawn road and auto seat swap in normal mode")
	quit()

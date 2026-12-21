extends SceneTree
var game
func _initialize():run.call_deferred()
func run():
	game=load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	game.hud.hide()
	game.cycle.hours=15
	game.cycle.apply()
	game.cam.fov=31
	game.toggle_vehicle()
	await shot(game.car,"front",Vector3(3.3,1.45,-6.2))
	await shot(game.car,"back",Vector3(-2.6,1.28,6.05))
	await shot(game.car,"side",Vector3(5.63,.47,0))
	await shot(game.car,"driver",Vector3(.64,.23,-2.86),Vector3(.24,1.27,-.15))
	await shot(game.traffic[6],"suit",Vector3(.45,.1,-3.0),Vector3(.24,1.27,-.15))
	await shot(game.traffic[7],"traffic",Vector3(.27,.09,-3.1),Vector3(.24,1.27,-.15))
	game.cycle.hours=21
	game.cycle.apply()
	await shot(game.car,"night",Vector3(-3.1,1.3,-6.05))
	quit()
func shot(v,title,offset,focus=Vector3(0,.88,0)):
	game.cam.position=v.to_global(focus+offset)
	game.cam.look_at(v.to_global(focus))
	for j in 7:await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../Temp/k-"+title+".png"))

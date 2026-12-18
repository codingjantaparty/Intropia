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
	game.cam.fov=34
	for i in [6,7,3]:
		var vehicle=game.traffic[i]
		await shot(vehicle,["suit-driver","office-driver","auto-driver"][[6,7,3].find(i)],i==3)
	game.toggle_vehicle()
	await shot(game.car,"player-driver",false)
	quit()
func shot(vehicle,title,auto):
	var focus=Vector3(.05,1.14,-.41) if auto else Vector3(.28,1.08,-.16)
	game.cam.position=vehicle.to_global(focus+Vector3(.39,.28,-2.7))
	game.cam.look_at(vehicle.to_global(focus))
	for j in 6:await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../Play/"+title+".png"))

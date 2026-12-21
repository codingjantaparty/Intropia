extends "res://perf/vehicle_impact_verification.gd"

func checks():
	debug_combat=true
	stage()
	cycle.hours=12
	cycle.apply()
	hit(65,npc)
	simulate(.5)
	player.hide()
	cam.position=v.position+Vector3(-2.75,2.45,-5.8)
	cam.look_at(v.position+Vector3.UP*.86)
	await capture(1)
	hud.hide()
	stage()
	player.hide()
	hit(110,npc)
	simulate(.9)
	cam.position=v.position+Vector3(2.3,2.4,-4.5)
	cam.look_at(v.position+Vector3.UP*.86)
	await capture(2)
	get_tree().quit()

func capture(index):
	for i in 15:await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../Temp/impact%d.png"%index))

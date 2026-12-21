extends "res://perf/solid_check.gd"

func checks():
	for actor in combat.targets:actor.hide()
	for vehicle in fleet:vehicle.hide()
	hud.hide()
	player.hide()
	cycle.hours=13
	cycle.apply()
	var patrol=city.population.patrol
	patrol.ensure_loaded()
	for i in 4:
		var vehicle=[car,traffic[0],patrol,car][i]
		vehicle.show()
		vehicle.position=Vector3(0,0,24)
		vehicle.rotation=Vector3.ZERO
		var d=city.damage[vehicle]
		fresh(d)
		hit(d,0,[61,55,81,114][i])
		hit(d,2,[40,75,61,95][i])
		cam.position=vehicle.position+Vector3(-3.6,2.26,-5.02)*(.72 if i==1 else 1.0)
		cam.look_at(vehicle.position+Vector3.UP*.88)
		for j in 18:
			d.tick(1./60.)
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../Temp/solid%d.png"%(i+1)))
		fresh(d)
		vehicle.hide()
	get_tree().quit()

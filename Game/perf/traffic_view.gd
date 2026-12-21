extends "res://perf/traffic_check.gd"
func check():
	var t=scenario(6,player,14)
	hud.hide()
	player.rotation.y=PI
	shadow.position=player.position
	cycle.hours=16.8
	cycle.apply()
	cam.fov=52
	cam.position=player.position+Vector3(7.4,9.6,6)
	cam.look_at(player.position+Vector3.UP*.5)
	var out=ProjectSettings.globalize_path("res://../Temp/traffic-view/")
	DirAccess.make_dir_recursive_absolute(out)
	for i in 360:
		for j in 2:
			t.tick(1.0/48.0)
			city.barks.tick(1.0/48.0)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(out+"%04d.jpg"%i,.91)
	get_tree().quit()


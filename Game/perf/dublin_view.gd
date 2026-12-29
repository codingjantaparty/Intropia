extends "res://main.gd"
func _ready():
	super._ready()
	test=true
	call_deferred("tour")

func frame(label,from,to):
	district.update_at(to,true)
	cam.position=from
	cam.look_at(to)
	for i in 7:await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../Temp/dublin-"+label+".png"))

func tour():
	cycle.hours=12
	cycle.apply()
	for i in 14:await get_tree().process_frame
	await frame("start",cam.position,pos+Vector3(0,1.31,-1))
	hud.hide()
	await frame("bridge",Vector3(-49,5.1,189),Vector3(3,2.8,149))
	await frame("street",Vector3(5,3.8,-36),Vector3(-6,5.4,-98))
	await frame("sky",Vector3(-51,85,246),Vector3(0,0,111))
	cycle.hours=21
	cycle.apply()
	await frame("night",Vector3(4,3.1,119),Vector3(-5,4.2,47))
	get_tree().quit()


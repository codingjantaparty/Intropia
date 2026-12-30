extends "res://perf/npc_fixture.gd"
func _ready():
	super._ready()
	test=true
	hud.hide()
	player.hide()
	car.hide()
	cycle.hours=17.25
	cycle.apply()
	var patrol=city.population.patrol
	patrol.ensure_loaded()
	patrol.show()
	patrol.position=Vector3(0,0,23)
	patrol.rotation=Vector3.ZERO
	patrol.active=true
	var cop=Actors.human(self,Actors.OFFICER)
	cop.position=patrol.position+Vector3(2.48,0,.4)
	cop.rotation.y=-.3
	cam.fov=37
	for back in [false,true]:
		cam.position=patrol.position+(Vector3(-3,1.6,5.8) if back else Vector3(4.5,1.8,-6.1))
		cam.look_at(patrol.position+Vector3(.65,.85,0))
		patrol.clock=.14 if back else 0
		patrol.flash()
		for i in 10:await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../Temp/police"+("back" if back else "front")+".png"))
	get_tree().quit()


extends "res://perf/npc_fixture.gd"

func _ready():
	super._ready()
	test=true
	debug_combat=true
	var witness=people[0]
	witness.position=pos+Vector3(.0,0,-3.6)
	city.population.tick(.1)
	city.heat.report({"point":pos,"type":"ASSAULT"})
	car.position.x+=1.3
	city.damage[car].hit(city.damage[car].max_hp,car.position)
	for frame in 60:
		city.damage[car].tick(.016)
		city.heat.tick(.016)
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../Temp/city.png"))
	get_tree().quit()

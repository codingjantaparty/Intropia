extends SceneTree
const Actors=preload("res://actors.gd")
var stage=Node3D.new()
var cam=Camera3D.new()
func _initialize():run.call_deferred()
func run():
	root.add_child(stage)
	stage.add_child(cam)
	var sun=DirectionalLight3D.new()
	stage.add_child(sun)
	sun.rotation_degrees=Vector3(-42,-152,0)
	sun.light_energy=.88
	cam.environment=Environment.new()
	cam.environment.background_mode=Environment.BG_COLOR
	cam.environment.background_color=Color("7e90a5")
	cam.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	cam.environment.ambient_light_energy=.67
	cam.projection=Camera3D.PROJECTION_ORTHOGONAL
	cam.size=2.65
	for i in 5:
		var n=Actors.human(stage,i)
		n.position.x=(2-i)*.88
		Actors.walk(n,i*.73,.25)
	await shot("people",Vector3(0,1,-6),Vector3(0,.96,0))
	var car=Actors.car(stage)
	car.position.x=10
	Actors.driver(car,1)
	var auto=Actors.auto(stage)
	auto.position.x=20
	cam.size=2.15
	for i in [10,20]:
		var focus=Vector3(i,.93,-.18)
		await shot("seat"+str(i),focus+Vector3(3,.35,-2),focus)
		await shot("glass"+str(i),focus+Vector3(0,.46,-5),focus)
	quit()
func shot(title,eye,focus):
	cam.position=eye
	cam.look_at(focus)
	for j in 4:await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../Temp/"+title+".png"))

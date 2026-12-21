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
	cam.size=1.85
	for i in 3:
		var n=Actors.human(stage,Actors.OLD_WOMAN)
		n.position.x=(1-i)*.94
		n.rotation.y=[0,PI*.5,PI][i]
		Actors.walk(n,1.2,0 if i==0 else .36)
	await shot("elder_view",Vector3(0,.9,-6),Vector3(0,.79,0))
	quit()
func shot(title,eye,focus):
	cam.position=eye
	cam.look_at(focus)
	for j in 4:await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../Temp/"+title+".png"))

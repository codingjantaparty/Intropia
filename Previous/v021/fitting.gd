extends Node3D
const Hero=preload("res://hero.gd")
var models=[]
var camera=Camera3D.new()
var angle=0.0
var phase=0.0
var mode=0
var label=Label.new()
var focus=0.92

func _ready():
	position.y=2400
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=2.16
	camera.far=15
	camera.environment=Environment.new()
	camera.environment.background_mode=Environment.BG_COLOR
	camera.environment.background_color=Color("253346")
	camera.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	camera.environment.ambient_light_color=Color("e9eeff")
	camera.environment.ambient_light_energy=0.56
	add_child(camera)
	camera.current=true
	var fill=OmniLight3D.new()
	fill.position=Vector3(-1.7,2.4,2.1)
	fill.light_color=Color("ffdfc2")
	fill.light_energy=0.72
	fill.omni_range=5
	add_child(fill)
	for i in [-1,0,1]:
		var body=Hero.new()
		add_child(body)
		body.position.x=i*1.01
		models.append(body)
		var shadow=get_parent().shade(self,0.31,0.085)
		shadow.position=Vector3(i*1.01,0,0)
	add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	label.offset_top=-39
	label.add_theme_font_size_override("font_size",15)
	label.add_theme_color_override("font_color",Color("d4e5ed"))
	update_pose(0)

func handle(e):
	if e is InputEventMouseMotion:
		angle-=e.relative.x*0.006
		focus=clampf(focus+e.relative.y*0.002,0.17,1.67)
	if e is InputEventMouseButton and e.pressed:
		if e.button_index==MOUSE_BUTTON_WHEEL_UP:camera.size=maxf(0.44,camera.size-0.16)
		if e.button_index==MOUSE_BUTTON_WHEEL_DOWN:camera.size=minf(2.6,camera.size+0.16)
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode==KEY_SPACE:mode=(mode+1)%4
		if e.keycode==KEY_R:
			angle=0
			focus=0.92
			camera.size=2.16

func update_pose(dt):
	phase+=dt*[0.0,8.0,14.0,0.0][mode]
	camera.position=Vector3(0,focus+0.39,4)
	camera.look_at(global_position+Vector3.UP*focus)
	for i in 3:
		var body=models[i]
		body.rotation.y=angle+[PI+0.24,PI*0.5,0.0][i]
		body.pose(phase,[0.0,0.42,0.78,0.0][mode],mode==3,dt)
	label.text=["IDLE","WALK","SPRINT","JUMP"][mode]+"     /     Mouse   Rotate & pan      Wheel   Zoom      Space   Pose      R   Reset      F3   Return"

func _process(dt):
	update_pose(dt)


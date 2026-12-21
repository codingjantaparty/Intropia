extends Node3D
const Hero=preload("res://hero.gd")
var models=[]
var camera=Camera3D.new()
var angle=0.0
var phase=0.0
var mode=0
var label=Label.new()
var focus=0.92
var portrait=false
var old_energy=1.0

func face_view(enable):
	portrait=enable
	angle=0
	focus=1.665 if enable else 0.92
	camera.size=0.416 if enable else 2.16
	for i in 3:
		models[i].visible=not enable or i==1
	update_pose(0)

func _ready():
	position.y=2400
	old_energy=get_parent().sun.light_energy
	get_parent().sun.light_energy=0.39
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
	fill.light_energy=0.46
	fill.omni_range=5
	add_child(fill)
	var rim=OmniLight3D.new()
	rim.position=Vector3(0.66,2.1,-0.59)
	rim.light_color=Color("a7cdf5")
	rim.light_energy=1.12
	rim.omni_range=2.5
	add_child(rim)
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
	label.add_theme_color_override("font_outline_color",Color("151d2b"))
	label.add_theme_constant_override("outline_size",6)
	label.add_theme_font_size_override("font_size",15)
	label.add_theme_color_override("font_color",Color("d4e5ed"))
	update_pose(0)

func handle(e):
	if e is InputEventMouseMotion:
		angle-=e.relative.x*0.006
		focus=clampf(focus+e.relative.y*0.002,0.17,1.82)
	if e is InputEventMouseButton and e.pressed:
		if e.button_index==MOUSE_BUTTON_WHEEL_UP:camera.size=maxf(0.24,camera.size*0.87)
		if e.button_index==MOUSE_BUTTON_WHEEL_DOWN:camera.size=minf(2.6,camera.size/0.87)
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode==KEY_F:face_view(not portrait)
		if e.keycode==KEY_SPACE:mode=(mode+1)%4
		if e.keycode==KEY_R:
			angle=0
			face_view(portrait)

func update_pose(dt):
	phase+=dt*[0.0,8.0,14.0,0.0][mode]
	camera.position=Vector3(0,focus+(0.11 if portrait else 0.39),4)
	camera.look_at(global_position+Vector3.UP*focus)
	for i in 3:
		var body=models[i]
		body.rotation.y=angle+(PI+0.26 if portrait else [PI+0.24,PI*0.5,0.0][i])
		body.pose(phase,[0.0,0.42,0.78,0.0][mode],mode==3,dt)
	label.text=["IDLE","WALK","SPRINT","JUMP"][mode]+"     /     F   Face / body     Mouse   Rotate & pan      Wheel   Zoom      Space   Pose      R   Reset      F3   Return"

func _process(dt):
	update_pose(dt)





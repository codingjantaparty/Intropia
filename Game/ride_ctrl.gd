extends RefCounted
# Ridable Roller Coaster and Ferris Wheel controller.
# Attaches the player visually to the live coaster lead cart or the lowest Ferris gondola,
# keeping full orthonormal world transforms and restoring the player safely on exit.
const Actors=preload("res://actors.gd")

const COASTER_SEAT_LOCAL=Vector3(-0.22,-0.22,0.88)
const COASTER_EXIT_POS=Vector3(159.88,0.0,-190.8)
const COASTER_EXIT_GROUND=6.39
const COASTER_EXIT_YAW=0.0
const FERRIS_SEAT_Y=-1.92
const FERRIS_EYE_Y=-1.24
const FERRIS_EXIT_POS=Vector3(214.0,0.0,-153.5)
const FERRIS_EXIT_GROUND=0.0
const FERRIS_EXIT_YAW=PI*0.5

var active:=false
var kind:=""
var target:Node3D=null
var pov:=true
var exit_pos:=Vector3.ZERO
var exit_ground:=0.0
var exit_yaw:=0.0
var cam_yaw:=0.0
var cam_pitch:=0.0
var ride_zoom:=1.0
var _saved_pos:=Vector3.ZERO
var _saved_yaw:=0.0
var _saved_fov:=65.0

func start(g,which:String)->bool:
	if active or not g:return false
	var island=g.find_child("SocialIsland",true,false)
	if not island:return false
	var node:Node3D=null
	if which=="coaster":
		if island.has_method("coaster_lead_cart"):node=island.coaster_lead_cart()
		exit_pos=COASTER_EXIT_POS
		exit_ground=COASTER_EXIT_GROUND
		exit_yaw=COASTER_EXIT_YAW
		cam_yaw=0.0
		cam_pitch=0.04
	elif which=="ferris":
		if island.has_method("lowest_ferris_cabin"):node=island.lowest_ferris_cabin()
		exit_pos=FERRIS_EXIT_POS
		exit_ground=FERRIS_EXIT_GROUND
		exit_yaw=FERRIS_EXIT_YAW
		cam_yaw=0.0
		cam_pitch=-0.04
	else:
		return false
	if not is_instance_valid(node):return false
	active=true
	kind=which
	target=node
	pov=true
	ride_zoom=1.0
	_saved_pos=g.pos
	_saved_yaw=g.yaw
	_saved_fov=g.cam.fov if g.cam else 65.0
	if g.has_method("stop_solo_emote"):g.stop_solo_emote()
	g.solo_menu=false
	if g.combat:g.combat.aiming=false
	g.player.visible=false
	g.shadow.visible=false
	var sp:Node3D=g.seated_player
	if sp.get_parent()!=g:sp.reparent(g,false)
	sp.scale=Vector3.ONE*0.92
	sp.visible=true
	Actors.ride_seat_pose(sp,which=="coaster")
	update(g,0.0)
	var label="Roller Coaster" if which=="coaster" else "Ferris Wheel"
	g.tell("Riding %s • V Camera • E Exit" % label)
	return true

func toggle_camera(g):
	if not active:return
	pov=not pov
	if kind=="ferris" and is_instance_valid(target):
		target.visible=not pov
	g.tell("First-person view" if pov else "Third-person view")

func handle_input(e)->bool:
	if not active:return false
	if e is InputEventMouseMotion:
		var lim_yaw=1.45 if (kind=="coaster" and pov) else PI
		cam_yaw=clampf(cam_yaw-e.relative.x*0.003,-lim_yaw,lim_yaw) if lim_yaw<PI else wrapf(cam_yaw-e.relative.x*0.003,-PI,PI)
		cam_pitch=clampf(cam_pitch-e.relative.y*0.0025,-0.85,0.75)
		return true
	if e is InputEventMouseButton and e.pressed:
		if e.button_index==MOUSE_BUTTON_WHEEL_DOWN:
			ride_zoom=minf(1.85,ride_zoom+0.12)
			return true
		if e.button_index==MOUSE_BUTTON_WHEEL_UP:
			ride_zoom=maxf(0.55,ride_zoom-0.12)
			return true
	return false

func _coaster_seat_xf()->Transform3D:
	var gx:Transform3D=target.global_transform
	var f_axis:Vector3=(-gx.basis.x).normalized()
	var u_axis:Vector3=(gx.basis.z).normalized()
	if f_axis.is_zero_approx() or u_axis.is_zero_approx():return Transform3D(Basis.IDENTITY,gx.origin)
	var r_axis:Vector3=f_axis.cross(u_axis).normalized()
	u_axis=r_axis.cross(f_axis).normalized()
	var b:=Basis(r_axis,u_axis,-f_axis).orthonormalized()
	var origin:Vector3=gx*COASTER_SEAT_LOCAL
	return Transform3D(b,origin)

func update(g,_dt:float):
	if not active:return
	if not is_instance_valid(target):
		stop(g,true)
		return
	var sp:Node3D=g.seated_player
	var cam:Camera3D=g.cam
	if kind=="coaster":
		var seat_xf=_coaster_seat_xf()
		sp.global_transform=Transform3D(seat_xf.basis.scaled(Vector3.ONE*0.92),seat_xf.origin-seat_xf.basis.y*0.54)
		sp.visible=not pov
		g.pos=seat_xf.origin
		var flat_f=Vector3(seat_xf.basis.z.x,0,seat_xf.basis.z.z)
		if flat_f.length_squared()>0.001:g.yaw=atan2(flat_f.x,flat_f.z)
		if cam:
			if pov:
				var eye:Vector3=seat_xf.origin+seat_xf.basis.y*1.12-seat_xf.basis.z*0.22
				cam.global_position=eye
				cam.global_basis=(seat_xf.basis*Basis(Vector3.UP,cam_yaw)*Basis(Vector3.RIGHT,cam_pitch)).orthonormalized()
				cam.fov=76.0
			else:
				var orbit_b=seat_xf.basis*Basis(Vector3.UP,cam_yaw)*Basis(Vector3.RIGHT,clampf(cam_pitch-0.24,-0.75,0.20))
				var focus:Vector3=seat_xf.origin+seat_xf.basis.y*0.95
				cam.global_position=focus+orbit_b.z*(5.6*ride_zoom)
				cam.look_at(focus,seat_xf.basis.y)
				cam.fov=70.0
	else:
		# Ferris wheel cabin stays upright facing West toward the park and sunset.
		# Hide the boarded cabin mesh in 1st-person POV so its opaque glass never blocks the view.
		target.visible=not pov
		var pin:Vector3=target.global_position
		var cabin_b:=Basis(Vector3.UP,PI*0.5)
		var seat_origin:Vector3=pin+Vector3(0.0,FERRIS_SEAT_Y,0.0)
		sp.global_transform=Transform3D(cabin_b.scaled(Vector3.ONE*0.90),seat_origin-Vector3.UP*0.72)
		sp.visible=not pov
		g.pos=seat_origin
		g.yaw=wrapf(PI*0.5+cam_yaw,-PI,PI)
		if cam:
			var eye:Vector3=pin+Vector3(0.0,FERRIS_EYE_Y,0.0)
			if pov:
				cam.global_position=eye
				cam.global_basis=(cabin_b*Basis(Vector3.UP,cam_yaw)*Basis(Vector3.RIGHT,cam_pitch)).orthonormalized()
				cam.fov=72.0
			else:
				var orbit_b=cabin_b*Basis(Vector3.UP,cam_yaw)*Basis(Vector3.RIGHT,clampf(cam_pitch-0.16,-0.80,0.45))
				cam.global_position=eye+orbit_b.z*(10.0*ride_zoom)+Vector3.UP*0.8
				cam.look_at(eye,Vector3.UP)
				cam.fov=65.0

func stop(g,silent:bool=false):
	if not active:return
	var was_kind=kind
	if is_instance_valid(target):
		target.visible=true
	active=false
	kind=""
	target=null
	var sp:Node3D=g.seated_player
	var seat_parent:Node3D=g.chassis if g.chassis else g.car
	if is_instance_valid(sp) and is_instance_valid(seat_parent):
		if sp.get_parent()!=seat_parent:sp.reparent(seat_parent,false)
		Actors.seat_pose(sp,g.car==g.city.population.patrol,g.car.get_meta("taxi",false))
		sp.visible=false
	g.pos=exit_pos
	g.yaw=exit_yaw
	g.ground=exit_ground
	g.orbit=0.0
	g.pitch=0.22
	g.player.position=Vector3(exit_pos.x,exit_ground,exit_pos.z)
	g.player.rotation.y=exit_yaw
	g.player.visible=true
	g.shadow.visible=true
	if g.cam:g.cam.fov=_saved_fov
	if not silent:
		g.tell("Exited Roller Coaster" if was_kind=="coaster" else "Exited Ferris Wheel")

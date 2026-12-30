extends RefCounted
const Kit=preload("res://kit.gd")
const OFFICER=4
const CIVILIANS=[0,1,2,3]

static func civilian_kind(index):
	return CIVILIANS[index%CIVILIANS.size()]

const MODELS=[
	"res://crowd/suit.glb","res://crowd/office.glb",
	"res://crowd/boy.glb","res://crowd/girl.glb"]
const DRIVER_SEAT=Vector3(.36,.801,.199)
const TAXI_SEAT=Vector3(.337,.72,-.02)
const PATROL_SEAT=Vector3(.344,.527,.155)
const KAMRAZ_RADIUS=.378
const TAXI_RADIUS=.354

static func human(parent,kind):
	var person=Node3D.new()
	parent.add_child(person)
	var scene=load("res://crowd/officer.glb" if kind==OFFICER else MODELS[kind])
	var model=scene.instantiate()
	person.add_child(model)
	model.rotation.y=PI
	var rig=model.get_node("Skeleton3D")
	person.set_meta("rig",rig)
	person.set_meta("kind",kind)
	person.set_meta("height",[1.8,1.68,1.66,1.54,1.86][kind])
	person.set_meta("movement_radius",.26)
	for mesh in rig.get_children():
		if mesh is MeshInstance3D:
			mesh.visibility_range_end=42
			mesh.extra_cull_margin=.65
			mesh.lod_bias=.45
	walk(person,0,0)
	return person

static func walk(person,phase,weight):
	var rig=person.get_meta("rig")
	for side in [1,-1]:
		var hip=1 if side==1 else 5
		var stride=side*sin(phase)*weight
		var knee=maxf(0,side*cos(phase))*weight*1.25
		rig.set_bone_pose_rotation(hip,Quaternion(Vector3.RIGHT,-stride-.42*knee))
		rig.set_bone_pose_rotation(hip+1,Quaternion(Vector3.RIGHT,knee))
		rig.set_bone_pose_rotation(hip+2,Quaternion(Vector3.RIGHT,stride*.7))
		rig.set_bone_pose_rotation(hip+3,Quaternion(Vector3.RIGHT,-.11-.22*weight))
	person.get_child(0).position.y=absf(sin(phase))*weight*.038

static func driver(parent,kind):
	var is_taxi=parent.get_meta("taxi",false)
	var person=human(parent,kind)
	person.name="Driver"
	for mesh in person.find_children("*","MeshInstance3D",true,false):
		mesh.visibility_range_end=18
		mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rig=person.get_meta("rig")
	var factor=.91 if kind in [0,OFFICER] else (.92 if is_taxi else 1.0)
	person.scale=Vector3.ONE*factor
	var seat=TAXI_SEAT if is_taxi else (PATROL_SEAT if kind==OFFICER else DRIVER_SEAT)
	person.position=seat-Vector3.UP*rig.get_bone_global_rest(1).origin.y*factor
	if kind==1:person.position.y+=.044
	for hip in [1,5]:
		rig.set_bone_pose_rotation(hip,Quaternion(Vector3.RIGHT,-1.61))
		rig.set_bone_pose_rotation(hip+1,Quaternion(Vector3.RIGHT,.48))
		var compact=parent.get_meta("compact",false)
		var shoulder=(-.975 if kind==0 else -.908) if compact else -.76
		rig.set_bone_pose_rotation(hip+2,Quaternion(Vector3.RIGHT,shoulder))
		var turn=(.32 if kind==0 else .27)*(-1 if hip==1 else 1)
		if compact:turn=(.205 if kind==0 else .09)*(-1 if hip==1 else 1)
		rig.set_bone_pose_rotation(hip+3,Quaternion(Vector3.UP,turn)*Quaternion(Vector3.RIGHT,-.50 if compact else -1.31))
	return person

static func cabin(body):
	for i in body.mesh.get_surface_count():
		var mat=body.mesh.surface_get_material(i)
		if mat.resource_name=="Windows":
			var glass=mat.duplicate()
			glass.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
			glass.albedo_color=Color(.27,.44,.55,.21)
			glass.cull_mode=BaseMaterial3D.CULL_BACK
			body.set_surface_override_material(i,glass)

static func _wrap_rigid(model:Node3D,parent:Node3D,body_name:String,source_path:String)->RigidBody3D:
	var body=RigidBody3D.new()
	body.set_script(preload("res://sandbox/physics_vehicle.gd"))
	body.name=body_name
	body.set_meta("source_scene",source_path)
	var children=model.get_children()
	for child in children:
		child.owner=null
		model.remove_child(child)
		body.add_child(child)
	model.free()
	parent.add_child(body)
	return body

static func car(parent,physical=true):
	var model=preload("res://vehicles/kamraz.glb").instantiate()
	var vehicle:Node3D=_wrap_rigid(model,parent,"Kamraz","res://vehicles/kamraz.glb") if physical else model
	if not physical:
		vehicle.name="Kamraz"
		parent.add_child(vehicle)
	vehicle.set_meta("compact",true)
	for mesh in vehicle.find_children("*","MeshInstance3D",true,false):
		mesh.lod_bias=.35
		mesh.visibility_range_end=52
	# Per-end trim follows the damaged bumper instead of hanging in midair.
	for side in [-1,1]:
		var trim=Kit.new(vehicle.get_node("Body"))
		trim.node.name="RearTrim" if side>0 else "FrontTrim"
		trim.put(0,1.156 if side>0 else .98,2.137 if side>0 else -2.088,.44,.106,.026,"171d25")
		trim.sign_at(0,1.156 if side>0 else .98,2.153 if side>0 else -2.104,"K A M R A Z",.061 if side>0 else .054,"f5f1df",0.0 if side>0 else PI)
		var z=2.145 if side==1 else -2.17
		var h=.717 if side==1 else .634
		trim.put(0,h,z,0.535,0.136,0.025,"191a25")
		trim.put(0,h,z+side*0.014,0.518,0.119,0.009,"f5f1df","lit")
		trim.put(-side*0.241,h,z+side*0.02,0.035,0.115,0.005,"31568e")
		trim.sign_at(0.017*side,h,z+side*0.024,"GP 04  2718",0.081,"17202c",0.0 if side==1 else PI)
		trim.finish()
	cabin(vehicle.get_node("Body"))
	return vehicle

static func taxi(parent,physical=true):
	var model=preload("res://vehicles/taxi.glb").instantiate()
	var vehicle:Node3D=_wrap_rigid(model,parent,"Taxi","res://vehicles/taxi.glb") if physical else model
	if not physical:
		vehicle.name="Taxi"
		parent.add_child(vehicle)
	vehicle.set_meta("taxi",true)
	for mesh in vehicle.find_children("*","MeshInstance3D",true,false):
		mesh.lod_bias=.35
		mesh.visibility_range_end=52
	cabin(vehicle.get_node("Body"))
	return vehicle

static func size_of(vehicle):
	return Vector2(.92,2.34) if vehicle.get_meta("taxi",false) else Vector2(1.0,2.22)

static func player_driver(body,character=0):
	var driver_model=preload("res://hero.gd").new(character)
	body.add_child(driver_model)
	driver_model.name="SeatedPlayer"
	seat_pose(driver_model)
	driver_model.hide()
	return driver_model

static func seat_pose(driver_model):
	configure_seat(driver_model)
	for i in 2:
		driver_model.hips[i].rotation.x=1.61
		driver_model.knees[i].rotation.x=-.48
		driver_model.shoulders[i].rotation.x=.76
		driver_model.elbows[i].rotation=Vector3(1.32,(-.21 if i==0 else .21),0)
	driver_model.grip(true)

static func configure_seat(model,patrol=false,is_taxi=false):
	var factor=.89
	model.scale=Vector3.ONE*factor
	var seat=TAXI_SEAT if is_taxi else (PATROL_SEAT if patrol else DRIVER_SEAT)
	model.position=seat-Vector3.UP*(.888*factor)
	for knee in model.knees:knee.rotation.x=-.48

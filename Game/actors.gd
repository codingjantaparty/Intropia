extends RefCounted
const Kit=preload("res://kit.gd")
const OFFICER=5
const OLD_WOMAN=6
const CIVILIANS=[OLD_WOMAN,1,2,3,4,0]

static func civilian_kind(index):
	return CIVILIANS[index%CIVILIANS.size()]

const MODELS=[
	preload("res://crowd/suit.glb"),preload("res://crowd/office.glb"),
	preload("res://crowd/boy.glb"),preload("res://crowd/girl.glb"),
	preload("res://crowd/elder.glb"),null,preload("res://crowd/old_woman.glb")]
const DRIVER_SEAT=Vector3(.36,.801,.199)
const PATROL_SEAT=Vector3(.344,.527,.155)
const KAMRAZ_RADIUS=.378
const AUTO_SEAT=Vector3(0,.715,-.42)

static func human(parent,kind):
	var person=Node3D.new()
	parent.add_child(person)
	var scene=load("res://crowd/officer.glb") if kind==OFFICER else MODELS[kind]
	var model=scene.instantiate()
	person.add_child(model)
	model.rotation.y=PI
	var rig=model.get_node("Skeleton3D")
	person.set_meta("rig",rig)
	person.set_meta("kind",kind)
	person.set_meta("height",[1.8,1.68,1.66,1.54,1.72,1.86,1.55][kind])
	person.set_meta("movement_radius",.26)
	for mesh in rig.get_children():
		if mesh is MeshInstance3D:
			mesh.visibility_range_end=46
			mesh.extra_cull_margin=.65
			mesh.lod_bias=.48
	walk(person,0,0)
	return person

static func walk(person,phase,weight):
	if person.get_meta("kind")==OLD_WOMAN:weight=minf(weight*.76,.37)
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
	var auto_driver=kind==4
	var person=human(parent,kind)
	person.name="Driver"
	for mesh in person.find_children("*","MeshInstance3D",true,false):
		mesh.visibility_range_end=21
		mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rig=person.get_meta("rig")
	var factor=.92 if auto_driver else (.91 if kind in [0,OFFICER] else 1.0)
	person.scale=Vector3.ONE*factor
	person.position=(AUTO_SEAT if auto_driver else (PATROL_SEAT if kind==OFFICER else DRIVER_SEAT))-Vector3.UP*rig.get_bone_global_rest(1).origin.y*factor
	if kind==1:person.position.y+=.044
	for hip in [1,5]:
		rig.set_bone_pose_rotation(hip,Quaternion(Vector3.RIGHT,-1.61))
		rig.set_bone_pose_rotation(hip+1,Quaternion(Vector3.RIGHT,1.18 if auto_driver else .48))
		var compact=parent.get_meta("compact",false)
		var shoulder=(-.975 if kind==0 else -.908) if compact else -.76
		rig.set_bone_pose_rotation(hip+2,Quaternion(Vector3.RIGHT,shoulder))
		var turn=(.18 if auto_driver else (.32 if kind==0 else .27))*(-1 if hip==1 else 1)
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

static func car(parent):
	var vehicle=preload("res://vehicles/kamraz.glb").instantiate()
	vehicle.name="Kamraz"
	vehicle.set_meta("compact",true)
	for mesh in vehicle.find_children("*","MeshInstance3D",true,false):
		mesh.lod_bias=.48
		mesh.visibility_range_end=56
	parent.add_child(vehicle)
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

static func auto(parent):
	# Keep the source FBX-to-glTF correction under the traffic heading.
	var vehicle=Node3D.new()
	parent.add_child(vehicle)
	var rickshaw=preload("res://vehicles/auto.glb").instantiate()
	vehicle.add_child(rickshaw)
	rickshaw.scale*=1.09
	rickshaw.position.y-=0.009
	var bars=Kit.new(vehicle)
	bars.bar(Vector3(0,.69,-.97),Vector3(0,1.025,-.9),.038,"302e32")
	bars.bar(Vector3(-.32,1.025,-.9),Vector3(.32,1.025,-.9),.032,"23202a")
	bars.finish()
	driver(vehicle,4)
	return vehicle

static func size_of(vehicle):
	return Vector2(1.0,2.22) if vehicle.has_node("Body") else Vector2(.73,1.4)

static func player_driver(body):
	var driver_model=preload("res://hero.gd").new()
	body.add_child(driver_model)
	driver_model.name="SeatedPlayer"
	configure_seat(driver_model,false)
	for i in 2:
		driver_model.hips[i].rotation.x=1.61
		driver_model.knees[i].rotation.x=-.48
		driver_model.shoulders[i].rotation.x=.76
		driver_model.elbows[i].rotation=Vector3(1.32,(-.21 if i==0 else .21),0)
	driver_model.grip(true)
	driver_model.hide()
	return driver_model

static func configure_seat(model,rickshaw,patrol=false):
	var factor=.92 if rickshaw else .89
	model.scale=Vector3.ONE*factor
	model.position=(AUTO_SEAT if rickshaw else (PATROL_SEAT if patrol else DRIVER_SEAT))-Vector3.UP*(.888*factor)
	for knee in model.knees:knee.rotation.x=-1.18 if rickshaw else -.48

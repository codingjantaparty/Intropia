extends RefCounted
const Kit=preload("res://kit.gd")
const OFFICER=4
const CIVILIANS=[0,1,2,3]

static func civilian_kind(index):
	return CIVILIANS[index%CIVILIANS.size()]

const MODELS=[
	"res://crowd/suit.glb","res://crowd/office.glb",
	"res://crowd/boy.glb","res://crowd/girl.glb"]
const DRIVER_SEAT=Vector3(.36,.801,.16)
const TAXI_SEAT=Vector3(.337,.72,-.18)
const PATROL_SEAT=Vector3(.344,.527,-.02)
const KAMRAZ_WHEEL=Vector3(.359,1.152,-.296)
const TAXI_WHEEL=Vector3(.337,1.00,-.64)
const PATROL_WHEEL=Vector3(.344,.89,-.56)
const KAMRAZ_RADIUS=.378
const TAXI_RADIUS=.354
static var _kamraz_ext:ArrayMesh
static var _kamraz_int:ArrayMesh
static var _kamraz_shadow:ArrayMesh

static func _init_kamraz_meshes(src:ArrayMesh)->void:
	if _kamraz_ext!=null:return
	var ext:=ImporterMesh.new()
	var intr:=ImporterMesh.new()
	for i in src.get_surface_count():
		var mat=src.surface_get_material(i)
		var arr:Array=src.surface_get_arrays(i)
		var is_int:bool=mat!=null and mat.resource_name=="Interior"
		var target:ImporterMesh=intr if is_int else ext
		target.add_surface(src.surface_get_primitive_type(i),arr,[],{},mat,mat.resource_name if mat else "")
	ext.generate_lods(60.0,25.0,[])
	intr.generate_lods(60.0,25.0,[])
	_kamraz_ext=ext.get_mesh()
	_kamraz_int=intr.get_mesh()
	# Compact 2-tier hull + cabin shadow proxy (24 tris vs 170,793 tris).
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for box_def in [
		[Vector3(0.0,0.75,-0.01),Vector3(1.84,0.76,4.24)],
		[Vector3(0.0,1.38,0.22),Vector3(1.54,0.58,2.32)],
	]:
		var bm:=BoxMesh.new()
		bm.size=box_def[1]
		var xf:=Transform3D(Basis.IDENTITY,box_def[0])
		st.append_from(bm,0,xf)
	_kamraz_shadow=st.commit()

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
	var body_mesh:MeshInstance3D=vehicle.get_node("Body")
	if body_mesh.mesh is ArrayMesh:
		_init_kamraz_meshes(body_mesh.mesh)
		body_mesh.mesh=_kamraz_ext
		var cabin_int:=MeshInstance3D.new()
		cabin_int.name="Interior"
		cabin_int.mesh=_kamraz_int
		cabin_int.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cabin_int.lod_bias=.35
		cabin_int.visibility_range_end=18.0
		body_mesh.add_child(cabin_int)
		var sh_proxy:=MeshInstance3D.new()
		sh_proxy.name="ShadowProxy"
		sh_proxy.mesh=_kamraz_shadow
		sh_proxy.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		sh_proxy.visibility_range_end=52.0
		body_mesh.add_child(sh_proxy)
	for mesh in vehicle.find_children("*","MeshInstance3D",true,false):
		if mesh.name=="ShadowProxy":continue
		mesh.lod_bias=.35
		if mesh.name=="Interior":
			mesh.visibility_range_end=18.0
		else:
			mesh.visibility_range_end=52
			if mesh.name in ["Body","DriverDoor","FrontLeft","FrontRight","RearLeft","RearRight"]:
				mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
	if vehicle.has_node("Body/DriverDoor"):cabin(vehicle.get_node("Body/DriverDoor"))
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
	if vehicle.has_node("Body/DriverDoor"):cabin(vehicle.get_node("Body/DriverDoor"))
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

# Minimum-twist 2-bone arm IK: shortest-arc swing quaternions from Vector3.DOWN avoid
# axial shoulder/sleeve corkscrewing on skinned Mixamo/Blender rigs.
static func aim_arm_ik(h,idx:int,target_w:Vector3,blend:float,pole_local:Vector3=Vector3.ZERO):
	if blend<=0.001:return
	var side=1.0 if idx==1 else -1.0
	var sh_node:Node3D=h.shoulders[idx]
	var el_node:Node3D=h.elbows[idx]
	var upper_len:float=h.arm_lengths[idx].x if h.arm_lengths.size()>idx and h.arm_lengths[idx].x>0.05 else 0.19
	var fore_len:float=h.arm_lengths[idx].y if h.arm_lengths.size()>idx and h.arm_lengths[idx].y>0.05 else 0.27
	var torso_xf:Transform3D=h.torso.global_transform
	var sh_local:Vector3=sh_node.position
	var tgt_t:Vector3=torso_xf.affine_inverse()*target_w
	var delta:Vector3=tgt_t-sh_local
	if delta.length_squared()<0.0001:return
	var max_reach=(upper_len+fore_len)*0.95
	var min_reach=maxf(0.08,absf(upper_len-fore_len)+0.04)
	var dist=clampf(delta.length(),min_reach,max_reach)
	var dir=delta.normalized()
	var cos_a=clampf((upper_len*upper_len+dist*dist-fore_len*fore_len)/(2.0*upper_len*dist),-1.0,1.0)
	var sin_a=sqrt(maxf(0.0,1.0-cos_a*cos_a))
	var pole=pole_local if pole_local.length_squared()>0.0001 else Vector3(side*0.42,-0.88,0.22)
	var perp=pole-dir*pole.dot(dir)
	if perp.length_squared()<0.0001:
		perp=Vector3(side*0.4,-1.0,0.2)
		perp=perp-dir*perp.dot(dir)
	perp=perp.normalized()
	var upper_dir=(dir*cos_a+perp*sin_a).normalized()
	# Keep shoulder elevation comfortable so deltoid/coat sleeve never pinches into neck.
	if upper_dir.y>0.18:
		upper_dir.y=0.18
		upper_dir=upper_dir.normalized()
	var elbow_pos=sh_local+upper_dir*upper_len
	var wrist_pos=sh_local+dir*dist
	var fore_dir=(wrist_pos-elbow_pos).normalized()
	var sh_q=Quaternion(Vector3.DOWN,upper_dir).normalized()
	var sh_target_b=Basis(sh_q)
	sh_node.basis=sh_node.basis.slerp(sh_target_b,clampf(blend,0.0,1.0)).orthonormalized()
	var fore_in_sh=(sh_node.basis.inverse()*fore_dir).normalized()
	var el_q=Quaternion(Vector3.DOWN,fore_in_sh).normalized()
	var el_target_b=Basis(el_q)
	el_node.basis=el_node.basis.slerp(el_target_b,clampf(blend,0.0,1.0)).orthonormalized()

static func seat_pose(driver_model,patrol=false,is_taxi=false):
	configure_seat(driver_model,patrol,is_taxi)
	# Always reset EVERY proxy joint so prior IK poses never leak between vehicles.
	driver_model.pelvis.position=Vector3.ZERO
	driver_model.pelvis.rotation=Vector3.ZERO
	driver_model.torso.position=Vector3(0,0.99,0)
	driver_model.torso.rotation=Vector3(-0.08,0,0)
	driver_model.head.rotation=Vector3(0.06,0,0)
	driver_model.wrists[0]=Basis.IDENTITY
	driver_model.wrists[1]=Basis.IDENTITY
	for i in 2:
		driver_model.hips[i].rotation=Vector3(1.52,0,0)
		driver_model.knees[i].rotation=Vector3(-0.56,0,0)
		driver_model.ankles[i].rotation=Vector3(-0.12,0,0)
		driver_model.shoulders[i].rotation=Vector3.ZERO
		driver_model.elbows[i].rotation=Vector3.ZERO
	# Compute 9-and-3 steering wheel targets in driver-model local space (avoids needing global tree).
	var factor=0.89
	var seat=TAXI_SEAT if is_taxi else (PATROL_SEAT if patrol else DRIVER_SEAT)
	var wheel=TAXI_WHEEL if is_taxi else (PATROL_WHEEL if patrol else KAMRAZ_WHEEL)
	var model_origin=seat-Vector3.UP*(0.888*factor)
	var rim_r=0.18 if not is_taxi else 0.19
	var wheel_local=(wheel-model_origin)/factor
	var torso_b=driver_model.torso.basis
	var torso_p=driver_model.torso.position
	for i in 2:
		var side=1.0 if i==1 else -1.0
		# Place palms slightly behind the horizontal midline of the wheel rim (natural 9 & 3 grip).
		var grip_m=wheel_local+Vector3(side*rim_r,-0.02,0.06)
		var sh_p:Vector3=driver_model.shoulders[i].position
		var tgt_t=torso_b.inverse()*(grip_m-torso_p)
		var delta=tgt_t-sh_p
		var upper_len=driver_model.arm_lengths[i].x if driver_model.arm_lengths.size()>i and driver_model.arm_lengths[i].x>0.05 else 0.19
		var fore_len=driver_model.arm_lengths[i].y if driver_model.arm_lengths.size()>i and driver_model.arm_lengths[i].y>0.05 else 0.27
		var dist=clampf(delta.length(),maxf(0.08,absf(upper_len-fore_len)+0.04),(upper_len+fore_len)*0.96)
		var dir=delta.normalized()
		var cos_a=clampf((upper_len*upper_len+dist*dist-fore_len*fore_len)/(2.0*upper_len*dist),-1.0,1.0)
		var sin_a=sqrt(maxf(0.0,1.0-cos_a*cos_a))
		var pole=Vector3(side*0.46,-0.82,0.34)
		var perp=(pole-dir*pole.dot(dir)).normalized()
		var upper_dir=(dir*cos_a+perp*sin_a).normalized()
		var fore_dir=((sh_p+dir*dist)-(sh_p+upper_dir*upper_len)).normalized()
		var sh_b=Basis(Quaternion(Vector3.DOWN,upper_dir).normalized())
		driver_model.shoulders[i].basis=sh_b
		driver_model.elbows[i].basis=Basis(Quaternion(Vector3.DOWN,(sh_b.inverse()*fore_dir).normalized()).normalized())
		driver_model.wrists[i]=Basis(Vector3.UP,-side*0.20)
	driver_model.grip(true)
	driver_model.set_running_grip(0.84)
	driver_model.sync_rig()

static func ride_seat_pose(driver_model,lap_bar:bool=true):
	driver_model.pelvis.position=Vector3.ZERO
	driver_model.pelvis.rotation=Vector3.ZERO
	driver_model.torso.position=Vector3(0,0.99,0)
	driver_model.torso.rotation=Vector3(-0.06 if lap_bar else -0.02,0,0)
	driver_model.head.rotation=Vector3(0.02,0,0)
	driver_model.wrists[0]=Basis.IDENTITY
	driver_model.wrists[1]=Basis.IDENTITY
	for i in 2:
		var side=1.0 if i==1 else -1.0
		driver_model.hips[i].rotation=Vector3(1.50,0,0)
		driver_model.knees[i].rotation=Vector3(-1.32,0,0)
		driver_model.ankles[i].rotation=Vector3(-0.08,0,0)
		var sh_dir=Vector3(side*0.18,-0.80,-0.57).normalized() if lap_bar else Vector3(side*0.20,-0.90,-0.38).normalized()
		var sh_b=Basis(Quaternion(Vector3.DOWN,sh_dir).normalized())
		driver_model.shoulders[i].basis=sh_b
		var fore_dir=Vector3(-side*0.10,-0.18,-0.98).normalized() if lap_bar else Vector3(-side*0.12,-0.52,-0.84).normalized()
		driver_model.elbows[i].basis=Basis(Quaternion(Vector3.DOWN,(sh_b.inverse()*fore_dir).normalized()).normalized())
		driver_model.wrists[i]=Basis(Vector3.UP,-side*0.16)
	driver_model.grip(lap_bar)
	driver_model.set_running_grip(0.75 if lap_bar else 0.15)
	driver_model.sync_rig()

static func configure_seat(model,patrol=false,is_taxi=false):
	var factor=.89
	model.scale=Vector3.ONE*factor
	var seat=TAXI_SEAT if is_taxi else (PATROL_SEAT if patrol else DRIVER_SEAT)
	model.position=seat-Vector3.UP*(.888*factor)
	for knee in model.knees:knee.rotation.x=-.56

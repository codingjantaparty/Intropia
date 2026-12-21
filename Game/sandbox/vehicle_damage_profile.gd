extends Resource
class_name VehicleDamageProfile

enum HitZone { FRONT, BACK, LEFT, RIGHT }
@export var forward_sign:float=-1.0
@export var half_extents=Vector3(1,.88,2.22)
@export_range(1,5) var max_damage_tier:int=5
@export var engine_location:HitZone=HitZone.FRONT
@export var has_left_mirror=true
@export var has_right_mirror=true
@export var has_side_doors=true
@export var has_side_windows=true
@export var has_front_bumper=true
@export var has_rear_bumper=true
@export var has_hood=true
@export var has_trunk=true
@export var has_rear_windshield=true
@export var occupant_exposure_mult=1.0
# Node paths are resolved only on the particular instance being bound.
@export var wheel_map:Array[Dictionary]=[
	{"path":"FrontLeft","zone_side":HitZone.LEFT,"axle":HitZone.FRONT},
	{"path":"FrontRight","zone_side":HitZone.RIGHT,"axle":HitZone.FRONT},
	{"path":"RearLeft","zone_side":HitZone.LEFT,"axle":HitZone.BACK},
	{"path":"RearRight","zone_side":HitZone.RIGHT,"axle":HitZone.BACK}]
var headlight_nodes=[]
var taillight_nodes=[]
var light_effects=[[],[]]
var lenses=[[],[]]

func bind(vehicle,cycle):
	# Non-exported arrays and all wheel states belong to this single vehicle.
	for w in wheel_map:
		var node=vehicle.get_node_or_null(w.path)
		if not node and w.has("anchor"):
			node=Marker3D.new()
			node.name=w.path
			vehicle.add_child(node)
			node.position=w.anchor
		w.node=node
		w.is_center_wheel=w.get("is_center_wheel",false)
		w.blowout_state=false
		w.locked=false
		w.rest=node.transform if node else Transform3D.IDENTITY
	for beam in cycle.headlights:
		if vehicle.is_ancestor_of(beam):headlight_nodes.append(beam)
	for sprite in cycle.glows:
		if not vehicle.is_ancestor_of(sprite):continue
		if vehicle.to_local(sprite.global_position).z*forward_sign<0:
			taillight_nodes.append(sprite)
		else:light_effects[HitZone.FRONT].append(sprite)
	for mesh in vehicle.find_children("*","MeshInstance3D",true,false):
		if mesh.material_override==cycle.pool_material:light_effects[HitZone.FRONT].append(mesh)
		if not mesh.mesh:continue
		for i in mesh.mesh.get_surface_count():
			var mat=mesh.get_surface_override_material(i)
			if not mat or mat not in cycle.car_lenses:continue
			var source=mesh.mesh.surface_get_material(i)
			lenses[HitZone.FRONT if source.resource_name=="DRLs" else HitZone.BACK].append(mat)

func classify(vehicle,world_point):
	var local=vehicle.global_basis.inverse()*(world_point-vehicle.global_position)
	var nx=local.x/half_extents.x
	var nz=local.z*forward_sign/half_extents.z
	if absf(nx)>absf(nz):return HitZone.LEFT if nx<0 else HitZone.RIGHT
	return HitZone.FRONT if nz>=0 else HitZone.BACK

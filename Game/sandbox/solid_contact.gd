extends RefCounted
# Normals point away from the blocker. The same footprint serves walkers,
# cameras and each sample of the kinematic chassis.
const Map=preload("res://island/map.gd")
const STALL=Map.STALL

static func box_normal(dx,dz,rx,rz):
	if absf(dx)>=rx or absf(dz)>=rz:return Vector3.ZERO
	if rx-absf(dx)<rz-absf(dz):return Vector3.RIGHT if dx>0 else Vector3.LEFT
	return Vector3.BACK if dz>0 else Vector3.FORWARD

static func normal(p,r,_traffic=false,_vehicle=false,use_height=false):
	return Map.normal(p,r,use_height)

static func chassis(point,r,traffic):
	var n=normal(point,r+.02,traffic,true)
	if n==Vector3.ZERO:return {}
	return {"other":null,"normal":n,"point":point-n*r+Vector3.UP*.58}

# A prop centre is projected onto the closest face of the moving chassis.
# Use the unexpanded half dimensions for local zone classification.
static func prop_contact(vehicle,center,half,radius,velocity):
	var p=vehicle.to_local(center)
	var dx=absf(p.x)-half.x
	var dz=absf(p.z)-half.y
	if maxf(dx,dz)>radius:return {}
	var n=vehicle.basis.x*-signf(p.x) if dx>dz else vehicle.basis.z*-signf(p.z)
	if velocity.dot(n)>=-.01:return {}
	p.x=clampf(p.x,-half.x,half.x)
	p.z=clampf(p.z,-half.y,half.y)
	p.y=.58
	return {"normal":n,"point":vehicle.to_global(p)}

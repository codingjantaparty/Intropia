extends RefCounted
# Normals point away from the blocker. The same footprint serves walkers,
# cameras and each sample of the kinematic chassis.
const CARTS=[Vector2(-8.19,22.5),Vector2(8.19,-31.6),Vector2(43.8,18)]
const STALL=Vector2(-8.49,4.9)
const COLUMNS=[-55,-31,-10,10,31,55]

static func box_normal(dx,dz,rx,rz):
	if absf(dx)>=rx or absf(dz)>=rz:return Vector3.ZERO
	if rx-absf(dx)<rz-absf(dz):return Vector3.RIGHT if dx>0 else Vector3.LEFT
	return Vector3.BACK if dz>0 else Vector3.FORWARD

static func normal(p,r,traffic=false,vehicle=false):
	if not traffic and maxf(absf(p.x),absf(p.z))>59.6-r:
		if absf(p.x)>absf(p.z):return Vector3.LEFT*signf(p.x)
		return Vector3.FORWARD*signf(p.z)
	var x=p.x-roundf(p.x/52)*52
	var z=p.z-roundf(p.z/52)*52
	if minf(absf(x),absf(z))>10.21-r:
		if absf(x)<absf(z):return Vector3.LEFT*signf(x)
		return Vector3.FORWARD*signf(z)
	var n=box_normal(p.x-STALL.x,p.z-STALL.y,.77+r,2.04+r)
	if n!=Vector3.ZERO:return n
	for cart in CARTS:
		n=box_normal(p.x-cart.x,p.z-cart.y,.71+r,1.21+r)
		if n!=Vector3.ZERO:return n
	# The clock tower is an 8 m square rotated 45 degrees. Keep the
	# older walking/camera exclusion radius out of the traffic lane.
	var diagonal=(4.0+r)*sqrt(2.0) if vehicle else 11.45+r
	if absf(p.x+16)+absf(p.z+16)<diagonal:
		return Vector3(signf(p.x+16),0,signf(p.z+16)).normalized()
	return Vector3.ZERO

static func chassis(point,r,traffic):
	var n=normal(point,r+.02,traffic,true)
	if n==Vector3.ZERO and point.z<-56:
		for x in COLUMNS:
			n=box_normal(point.x-x,point.z+59,.605+r,.69+r)
			if n!=Vector3.ZERO:break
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

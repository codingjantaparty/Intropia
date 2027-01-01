extends RefCounted
# Fixed-width snapshots: slot generation, sequence, player xyz, yaw, gait,
# phase, jump clock, lead foot, launch speed, driving, car xz, yaw, m/s, steer.
const LIMIT=preload("res://island/map.gd").LIMIT
const Nova=preload("res://island/club_nova/blockout.gd")
const WIDTH=17
const VALID=1
const IGNORE=0
const INVALID=-1
var last:PackedFloat32Array
var born=Time.get_ticks_msec()
var measured=born
var corrected=-1000
var walk_credit=4.0
var wheels=6.0
var last_packet=-100

static func valid_look(look,character=0):
	if character not in [0,1,2]:return false
	var avatar=preload("res://net/avatar.gd")
	for i in 3:
		if look[i]<0 or look[i]>=avatar.options(character,i).size():return false
	return true

static func initial(person):
	var slot=int(person.slot)
	var ang=wrapf(slot*TAU/20.0+PI*0.5,-PI,PI)
	var px=cos(ang)*32.5
	var pz=sin(ang)*32.5
	var yaw=wrapf(atan2(px,pz),-PI,PI)
	return PackedFloat32Array([person.key,0,px,0,pz,yaw,0,.22,-1,1,0,0,px,pz,yaw,0,0])

static func capture(g,key,seq):
	var drv=bool(g.driving and is_instance_valid(g.car))
	var at=g.car.position if drv else g.player.position
	var py=0.0 if drv else at.y
	var yaw=wrapf(g.car.rotation.y if drv else g.player.rotation.y,-PI,PI)
	var m=g.motion
	var steer=0.0
	var spd=0.0
	if drv:
		var body=g.car
		steer=body.steer_angle if body is RigidBody3D else (g.wheels[0].rotation.y if g.wheels.size() else 0.0)
		spd=body.forward_speed() if body is RigidBody3D else g.speed
	return PackedFloat32Array([key,seq,at.x,py,at.z,yaw,
		m.pace,m.phase,m.jump_time,m.lead,m.launch_speed,int(drv),at.x,at.z,
		yaw,spd,steer])

func _init(spawn):
	last=spawn

func needs_correction():
	var now=Time.get_ticks_msec()
	if now-corrected<500:return false
	corrected=now
	return true

func validate(f:PackedFloat32Array,host_anchored=false):
	var now=Time.get_ticks_msec()
	if now-last_packet<20:return IGNORE
	last_packet=now
	if f.size()!=WIDTH:return INVALID
	for value in f:
		if not is_finite(value):return INVALID
	if f[0]!=last[0] or f[1]<=last[1]:return IGNORE
	if f[1]>16777215 or f[1]!=floorf(f[1]):return INVALID
	if maxf(absf(f[2]),absf(f[4]))>LIMIT or maxf(absf(f[12]),absf(f[13]))>LIMIT:return INVALID
	# Allow a jump above the 6.94 m gallery only in the building and terraces.
	var max_y=8.0 if Nova.UPPER_BOUNDS.has_point(Vector2(f[2],f[4])) else 5.0
	if f[3]<-.3 or f[3]>max_y or absf(f[5])>3.15 or absf(f[14])>3.15 or absf(f[16])>3.15:return INVALID
	if f[6]<0 or f[6]>8 or f[7]<0 or f[7]>1 or f[8]<-1 or f[8]>1.04:return INVALID
	if absf(f[9])!=1 or f[10]<0 or f[10]>8 or f[11] not in [0.0,1.0] or absf(f[15])>50:return INVALID
	var dt=minf(1.0,(now-measured)*.001)
	var car=Vector2(f[12],f[13])
	var foot=Vector2(f[2],f[4])
	var car_travel=0.0 if (not f[11] and not last[11]) else car.distance_to(Vector2(last[12],last[13]))
	var walk=0. if host_anchored else foot.distance_to(Vector2(last[2],last[4]))
	var mounting=last[11]!=f[11]
	if f[11] and (foot.distance_to(car)>.1 or absf(f[3])>.1):return INVALID
	if mounting and walk>6.5+dt*35:return INVALID
	# Budgets accumulate during packet loss and drain with actual distance.
	# A repeated per-packet margin would allow very fast movement at high rates.
	var car_budget=minf(54,wheels+dt*52)
	var foot_budget=minf(11,walk_credit+dt*8)
	if f[11] and not mounting and car_travel>car_budget:return INVALID
	if not f[11] and not mounting and walk>foot_budget:return INVALID
	wheels=car_budget if (not f[11] or mounting) else car_budget-car_travel
	walk_credit=foot_budget if f[11] or mounting else foot_budget-walk
	last=f
	measured=now
	return VALID

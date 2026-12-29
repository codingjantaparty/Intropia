extends RefCounted
class_name TrafficVehicleAI

var bus
var v
var g
var c
var lane
var speed
var personality
var blocked=0.0
var panic=0.0
var fleeing=false
var next_horn=0.0
var state="CRUISE"
var horn
var sleep_time=0.0
var horns=0
var offset=0.0
var sign_z
var half
var axle
var wheels=[]
var roll=0.0
var steer=0.0
var waiting_for
var gap=INF
var retry=0.0
var start_z=0.0
var progress=0.0
var merge_at=0.0
var obstacles=[]
var bounds:Array[Vector4]=[]

func _init(city,vehicle):
	bus=city
	g=bus.g
	c=bus.cfg
	v=vehicle
	sign_z=signf(-v.basis.z.z)
	half=g.Actors.size_of(v)
	axle=half.y*.56
	if v.has_node("Body"):
		for key in ["FrontLeft","FrontRight","RearLeft","RearRight"]:wheels.append(v.get_node(key))
	v.set_meta("lane",v.position.x)
	reset_lane(v.position.x)
	personality=city.personality()
	horn=AudioStreamPlayer3D.new()
	v.add_child(horn)
	horn.stream=g.horn.stream
	horn.max_distance=c.voiceRange

func reset_lane(x):
	lane=x
	v.rotation=Vector3(0,PI if sign_z>0 else 0,0)
	speed=c.trafficSpeed
	panic=0
	fleeing=false
	sleep_time=0
	offset=0
	progress=0
	steer=0
	roll=0
	for wheel in wheels:wheel.basis=Basis.IDENTITY
	clear_wait()
	state="CRUISE"

func clear_wait():
	waiting_for=null
	blocked=0
	retry=0
	next_horn=0

func honk():
	horns+=1
	if DisplayServer.get_name()!="headless":horn.play()

# Snapshot nearby ground footprints once per tick. Keep vehicle extents
# conservative for arbitrary headings, including the player's parked car.
func scan():
	obstacles.clear()
	bounds.clear()
	if bus._scan_active:
		var src_a=bus._scan_actors
		var src_b=bus._scan_bounds
		for i in src_a.size():
			var act=src_a[i]
			if act==v:continue
			var b=src_b[i]
			var lim=10.0 if b.z>.5 else 9.0
			if absf(b.x-lane)>lim:continue
			obstacles.append(act)
			bounds.append(b)
		return
	if not g.driving and g.player.visible:add_person(g.player)
	for n in g.combat.targets:
		if n.visible and g.combat.world.hurtboxes.has(n.get_instance_id()):add_person(n)
	for other in g.fleet:
		if other==v or not other.visible:continue
		var p=other.position
		if absf(p.x-lane)>10:continue
		var size=g.Actors.size_of(other)
		var x=other.basis.x.abs()*size.x+other.basis.z.abs()*size.y
		obstacles.append(other)
		bounds.append(Vector4(p.x,p.z,x.x,x.z))

func add_person(n):
	var p=n.position
	if absf(p.x-lane)>9:return
	var radius=maxf(.33,n.get_meta("movement_radius",.33))
	obstacles.append(n)
	bounds.append(Vector4(p.x,p.z,radius,radius))

func sensor():
	var found=-1
	gap=INF
	for i in bounds.size():
		var b=bounds[i]
		var ahead=(b.y-v.position.z)*sign_z
		if ahead<=0 or absf(b.x-lane)>half.x+b.z+.18:continue
		var distance=ahead-half.y-b.w
		var limit=c.sensor+speed*speed/(2*c.trafficComfortBrake)
		if not g.fleet.has(obstacles[i]) or g.parked.has(obstacles[i]) or obstacles[i]==g.car:
			limit=maxf(limit,c.passLength+.6)
		elif obstacles[i]==waiting_for:limit=maxf(limit,c.sensor+.75)
		if distance<=limit and distance<gap:
			found=i
			gap=distance
	return found

# The rear axle follows a quintic lane change with zero slope and curvature
# at both ends. The body follows its tangent instead of translating sideways.
func pose_at(s):
	# Negative progress counts down the remaining straight reverse distance.
	if s<0:return Transform3D(Basis(Vector3.UP,PI if sign_z>0 else 0),Vector3(lane,0,start_z-sign_z*s))
	var returning=s>=merge_at
	var t=clampf((s-merge_at if returning else s)/c.passLength,0,1)
	var blend=t*t*t*(10+t*(-15+6*t))
	var slope=offset*30*t*t*(1-t)*(1-t)/c.passLength
	if returning:
		blend=1-blend
		slope=-slope
	var forward=Vector3(slope,0,sign_z).normalized()
	var rear=Vector3(lane+offset*blend,0,start_z+sign_z*(s-axle))
	return Transform3D(Basis(Vector3.UP,atan2(-forward.x,-forward.z)),rear+forward*axle)

func fits(pose,margin):
	var p=pose.origin
	var ext=pose.basis.x.abs()*half.x+pose.basis.z.abs()*half.y
	if absf(p.x)+ext.x>11 or not g.clear_at(p,half.x+margin):return false
	for b in bounds:
		if absf(p.x-b.x)>=ext.x+b.z+margin or absf(p.z-b.y)>=ext.z+b.w+margin:continue
		if b.z>.5:return false
		var local=Vector3(b.x-p.x,0,b.y-p.z)*pose.basis
		var outside=(Vector2(absf(local.x),absf(local.z))-half).max(Vector2.ZERO)
		if outside.length()<b.z+margin:return false
	return true

func plan(index):
	var b=bounds[index]
	var distance=(b.y-v.position.z)*sign_z
	var backup=maxf(0,c.passLength-half.y-distance+b.w+.75)
	start_z=v.position.z-sign_z*backup
	progress=-backup
	merge_at=maxf(c.passLength,distance+backup+b.w+half.y+.9)
	if maxf(absf(start_z),absf(start_z+sign_z*(merge_at+c.passLength)))>c.roadEnd:return
	var inward=-signf(lane)
	if inward==0:inward=1
	for side in [inward,-inward]:
		offset=side*maxf(c.swerving,side*(b.x-lane)+half.x+b.z+c.passMargin)
		var safe=true
		var sample=progress
		while sample<=merge_at+c.passLength:
			if not fits(pose_at(sample),.14):
				safe=false
				break
			sample+=.25
		if safe and fits(pose_at(merge_at+c.passLength),.14):
			state="BACK_UP" if backup>0 else "PASS"
			return
		offset=0

func wait_for(index,dt):
	var other=obstacles[index]
	var person=not g.fleet.has(other)
	if waiting_for!=other:
		clear_wait()
		waiting_for=other
		bus.VehicleBlocked.emit({"vehicle":v,"obstacle":other})
		next_horn=0 if person else c.honkPeriod
		if person:bus.barks.say(v,"traffic_honk_warn")
	state="BLOCKED"
	blocked+=dt
	if blocked>=next_horn or (blocked>=c.honkEscalation and blocked-dt<c.honkEscalation):
		honk()
		next_horn=blocked+(c.doubleHonk if blocked>=c.honkEscalation else c.honkPeriod)
	retry-=dt
	if blocked<c.rageDelay or speed>.01 or retry>0:return
	if other==g.player and personality=="AGGRESSIVE":
		bus.hijack.eject(v,true)
		return
	# A queue follows its leader. Only pass stationary people or parked vehicles.
	if person or g.parked.has(other) or (other==g.car and absf(g.speed)<.1):
		retry=.5
		plan(index)

func move_to(pose,travel,dt):
	var yaw_delta=angle_difference(v.rotation.y,pose.basis.get_euler().y)
	var angle=atan(2*axle*yaw_delta/travel) if absf(travel)>.0001 else 0.0
	steer=move_toward(steer,clampf(angle,-.65,.65),dt*2.8)
	roll=wrapf(roll-travel/g.Actors.KAMRAZ_RADIUS,-PI,PI)
	v.transform=pose
	for i in wheels.size():
		wheels[i].basis=Basis(Vector3.UP,steer if i<2 else 0.0)*Basis(Vector3.RIGHT,roll)

func follow(dt):
	var reversing=progress<0
	var end=merge_at+c.passLength
	if reversing and sensor()<0:
		speed=0
		offset=0
		clear_wait()
		state="CRUISE"
		return
	var target=minf(c.passSpeed,bus.impacts.top_speed()*bus.damage[v].speed_factor)
	if reversing:target=-minf(c.reverseSpeed,sqrt(maxf(0,-2*c.trafficComfortBrake*progress)))
	
	# Recheck the braking corridor so a second pedestrian can interrupt a pass.
	var stop=speed*speed/(2*c.trafficComfortBrake)+.45
	var probe=.15
	while probe<=stop:
		var s=minf(0,progress+probe) if reversing else minf(end,progress+probe)
		if not fits(pose_at(s),.12):
			target=0
			break
		probe+=.15
	speed=move_toward(speed,target,dt*(c.brake if target==0 else c.trafficAcceleration))
	var travel=speed*dt
	var next=progress+absf(travel)*absf(v.basis.z.z)
	next=minf(next,0 if reversing else end)
	var pose=pose_at(next)
	if not fits(pose,.055):
		speed=0
		return
	move_to(pose,signf(travel)*(next-progress)/maxf(.5,absf(v.basis.z.z)),dt)
	progress=next
	if reversing and progress>=0:
		speed=0
		state="PASS"
	elif progress>=end:
		offset=0
		clear_wait()
		state="CRUISE"
	elif progress>=merge_at:state="MERGE"

func tick(dt):
	if g.parked.has(v) or not v.visible or bus.damage[v].hp<=0:return
	var damage=bus.damage[v]
	if not damage.drive_enabled():
		speed=0
		return
	scan()
	while dt>.000001:
		var step=minf(dt,.033)
		if not bus.impacts.braking(v,self,step):
			var before=v.transform
			advance(step)
			if not v.visible:return
			if before.origin!=v.position:
				var hit=g.vehicle_contact(v,v.position,v.rotation.y,true)
				if hit:
					var velocity=(v.position-before.origin)/step
					v.transform=before
					if velocity.dot(hit.normal)<0:bus.crash(v,velocity,hit)
					speed=0
					return
				bus.impacts.sweep(v,before,step)
		dt-=step
		if g.parked.has(v) or not v.visible:return
	if v.position.distance_squared_to(g.pos)<=bus.district_range_squared():bus.dodge(v,speed)

func advance(dt):
	panic=maxf(0,panic-dt)
	if panic<=0:fleeing=false
	if offset!=0:
		state="BACK_UP" if progress<0 else ("PASS" if progress<merge_at else "MERGE")
		follow(dt)
		return
	if v==bus.impacts.test_vehicle:
		bus.impacts.test_remaining-=dt
		if bus.impacts.test_remaining<=0:bus.impacts.test_vehicle=null
		var next=v.transform
		next.origin.z+=sign_z*speed*dt
		if g.vehicle_contact(v,next.origin,v.rotation.y) or absf(next.origin.z)>c.roadEnd:
			bus.impacts.test_vehicle=null
			speed=0
			return
		move_to(next,speed*dt,dt)
		return
	var index=sensor()
	var target=c.trafficSpeed
	if index>=0:
		wait_for(index,dt)
		if g.parked.has(v) or offset!=0:return
		target=0
	else:
		clear_wait()
		state="PANIC_DRIVE" if panic>0 else "CRUISE"
		if fleeing:
			state="PANIC_FLEE"
			target*=3
		elif panic>0:target*=2
		target=minf(target,bus.impacts.top_speed()*bus.damage[v].speed_factor)
	var decel=c.trafficComfortBrake
	if index>=0:decel=clampf(speed*speed/(2*maxf(.01,gap-.35)),decel,c.brake)
	speed=move_toward(speed,target,dt*(decel if target<speed else c.trafficAcceleration))
	var travel=speed*dt
	# A driver cannot stop faster than the emergency brake when someone steps out.
	var unavoidable=index>=0 and not g.fleet.has(obstacles[index]) and speed*speed>2*c.brake*maxf(0,gap)
	if index>=0 and not unavoidable and travel>maxf(0,gap-.1):
		travel=maxf(0,gap-.1)
		speed=0
	var pose=v.transform
	pose.origin.z+=sign_z*travel
	if pose.origin.z>260 or pose.origin.z< -270:
		v.hide()
		speed=0
		return
	move_to(pose,travel,dt)


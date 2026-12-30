extends Node
# The vehicle controllers commit their own transforms. Sweep each committed move,
# excluding spawn/recycle, while the population still refers to the same actors.
var bus
var game
var cfg=JSON.parse_string(FileAccess.get_file_as_string("res://config/vehicle_collision_tiers.json"))
var reactions=preload("res://sandbox/character_impact_controller.gd").new()
var effects=preload("res://sandbox/vehicle_impact_effects.gd").new()
var recent_hits={}
var positions={}
var frame_dt=0.0
var stops={}
var last={}
var test_vehicle
var preset=0
var test_remaining=0.0
var rng=RandomNumberGenerator.new()

func setup(city):
	bus=city
	game=city.g
	reactions.setup(self)
	effects.setup(self)

func reset():
	reactions.reset()
	effects.reset()
	recent_hits.clear()
	positions.clear()
	stops.clear()
	last={}
	test_vehicle=null

func reset_vehicle(v):
	recent_hits.erase(v)
	stops.erase(v)
	effects.repair(v)
	if test_vehicle==v:test_vehicle=null

func forget(n):
	positions.erase(n)
	reactions.cancel(n)
	for hits in recent_hits.values():hits.erase(n.get_instance_id())

func begin_frame(dt):
	frame_dt=dt
	positions[game.player]=game.player.position
	effects.tick(dt)
	reactions.tick(dt)

func snapshot():
	for n in game.combat.targets:
		if n.visible:positions[n]=n.position

func tier_for(kmh):
	if kmh<cfg.minKmh:return 0
	for i in range(cfg.tiers.size()-1,-1,-1):
		if kmh>=cfg.tiers[i].kmh:return i+1
	return 0

func top_speed():
	return cfg.maxKmh/3.6

# Transform both ends of the relative sweep into chassis space. Use entry
# time, not the final position, for zone classification on fast passes.
func contact(before,after,from,to,half,radius):
	var a=(from-before.origin)*before.basis
	var b=(to-after.origin)*after.basis
	var d=b-a
	var bounds=Vector3(half.x+radius,0,half.y+radius)
	var first=0.0
	var end=1.0
	for axis in [0,2]:
		if absf(d[axis])<.000001:
			if absf(a[axis])>bounds[axis]:return null
			continue
		var t1=(-bounds[axis]-a[axis])/d[axis]
		var t2=(bounds[axis]-a[axis])/d[axis]
		first=maxf(first,minf(t1,t2))
		end=minf(end,maxf(t1,t2))
		if first>end:return null
	var local=a+d*first
	if local.y>(1.4 if half.y>2 else 1.78) or local.y<-.65:return null
	# Never strike a character while backing away from an existing overlap.
	if first==0 and local.slide(Vector3.UP).dot(d)>0:return null
	return local.slide(Vector3.UP)

func sweep(v,before,dt):
	if dt<=0 or not v.visible:return
	var step=v.position-before.origin
	if step.length_squared()<.00000001:return
	var velocity=step/dt
	var half=game.Actors.size_of(v)
	var reach=half.length()+step.length()+2.0
	if not recent_hits.has(v):recent_hits[v]={}
	var hits=recent_hits[v]
	for n in [game.player]+game.combat.targets:
		var player=n==game.player
		if not n.visible or (player and (game.driving or game.health<=0)):continue
		var id=n.get_instance_id()
		if n.position.distance_squared_to(v.position)>reach*reach:continue
		if not game.combat.world.hurtboxes.has(id):continue
		var from=positions.get(n,n.position)
		if from.distance_squared_to(n.position)>2.25:from=n.position
		var radius=n.get_meta("movement_radius",.32)+cfg.padding
		var local=contact(before,v.transform,from,n.position,half,radius)
		if local==null:continue
		if game.elapsed-hits.get(id,-INF)<cfg.cooldown:continue
		if player and bus.body.down:continue
		var victim_velocity=game.motion.velocity if player else (n.position-from)/maxf(dt,frame_dt)
		var relative=velocity-victim_velocity
		var kmh=snappedf(relative.slide(Vector3.UP).length()*3.6,.001)
		var tier=tier_for(kmh)
		if tier==0:continue
		var reverse=velocity.dot(v.basis.z)>0
		var frontal=local.normalized().z*(1 if reverse else -1)>cfg.frontDot
		var zone="FRONT" if frontal else ("SIDE_R" if local.x>=0 else "SIDE_L")
		hits[id]=game.elapsed
		strike(v,n,kmh,tier,zone,reverse,velocity)

func strike(v,n,kmh,tier,zone,reverse,velocity):
	var manual=game.driving and v==game.car
	var driver=bus.traffic.get(v) if not manual and not game.parked.has(v) else null
	var police=v==bus.population.patrol and v.occupied
	var params=cfg.tiers[tier-1]
	var profile=params.front if zone=="FRONT" else params.side
	var side=0 if zone=="FRONT" else (1 if zone=="SIDE_R" else -1)
	var direction=(velocity.normalized()*(1.0 if side==0 else .58)+v.basis.x*side).normalized()
	var damage=rng.randi_range(profile.hp[0],profile.hp[1])
	var event={"vehicle":v,"actor":n,"kmh":kmh,"zone":zone,"tier":tier,"reverse":reverse,
		"point":n.position,"dir":direction,"manual":manual,"side":side,"profile":profile,
		"damage":damage,"auto_brake":false,"lethal":false,"wall_damage":0}
	var drag=rng.randf_range(params.drag[0],params.drag[1])
	if manual:
		# Keep steering, throttle and brake input live, including during pose hitstop.
		if v is RigidBody3D:
			v.linear_velocity*=1.0-drag
			v.angular_velocity+=Vector3.UP*(side*params.jolt*0.31)
		else:
			game.speed*=1-drag
			game.yaw+=side*params.jolt*.31
			game.spring+=params.jolt*5
	elif driver or police:
		var flee=driver and driver.personality=="AGGRESSIVE" and kmh>=cfg.panicKmh and rng.randf()<cfg.fleeChance
		var controller=driver if driver else v
		controller.speed*=1-drag
		if flee:
			stops.erase(v)
			driver.fleeing=true
			driver.panic=bus.cfg.panicSeconds
			driver.state="PANIC_FLEE"
		else:
			event.auto_brake=true
			var length=rng.randf_range(profile.skid[0],profile.skid[1])
			if length==0:controller.speed=0
			stops[v]={"decel":controller.speed*controller.speed/(2*maxf(.01,length)),"hold":cfg.pauseSeconds,"skid":length}
			if driver:
				driver.fleeing=false
				driver.state="IMPACT_BRAKE"
				driver.clear_wait()
		bus.barks.say(v,"collision_light" if tier==1 else ("collision_anger" if tier==2 else "collision_panic"))
	if v==test_vehicle:test_vehicle=null
	reactions.start(event)
	effects.impact(event,params)
	last=event
	bus.VehicleStruckCharacter.emit(v,n,kmh,zone,tier,damage,event.lethal)
	if tier>=3 or event.lethal:alert(event)

func alert(event):
	if event.get("alerted",false):return
	event.alerted=true
	var data={"point":event.point,"type":"VEHICLE_IMPACT","victim":event.actor.get_instance_id(),
		"player_caused":event.manual,"source":event.vehicle}
	bus.CrimeCommittedEvent.emit(data)
	bus.LoudChaosEvent.emit(data)

# Integrate braking with v^2=2as, including the fractional final step.
func braking(v,controller,dt):
	if not stops.has(v):return false
	var state=stops[v]
	if absf(controller.speed)<.001:
		controller.speed=0
		state.hold-=dt
		if state.hold<=0:stops.erase(v)
		return true
	var old=controller.speed
	var t=minf(dt,absf(old)/maxf(.01,state.decel))
	controller.speed=move_toward(old,0,state.decel*t)
	var dist=(old+controller.speed)*.5*t
	var before=v.transform
	var pose=before
	pose.origin-=pose.basis.z*dist
	var contact_info=game.vehicle_contact(v,pose.origin,v.rotation.y)
	if contact_info:
		bus.crash(v,-v.basis.z*old,contact_info)
		controller.speed=0
		return true
	if controller==v:
		v.transform=pose
		v.officer.position=v.position
	else:
		if controller.offset!=0:
			controller.progress=minf(controller.merge_at+bus.cfg.passLength,controller.progress+absf(dist)*absf(v.basis.z.z))
			pose=controller.pose_at(controller.progress)
		controller.move_to(pose,dist,t)
	effects.skid(v,before)
	sweep(v,before,t)
	return true

func launch_test():
	if not bus.simulate_npcs or not OS.is_debug_build() or game.driving or bus.body.down or test_vehicle:return
	var speed=cfg.presets[preset]/3.6
	for v in game.traffic:
		if not v.has_node("Body") or game.parked.has(v):continue
		var ai=bus.traffic[v]
		var point=game.pos-Vector3.BACK*ai.sign_z*9
		point.y=0
		var free=true
		for i in 8:
			var at=point+Vector3.BACK*ai.sign_z*i
			if game.vehicle_contact(v,at,PI if ai.sign_z>0 else 0):
				free=false
				break
		if not free:continue
		bus.damage[v].reset()
		v.show()
		v.position=point
		ai.reset_lane(point.x)
		test_vehicle=v
		test_remaining=12/speed
		ai.speed=speed
		game.tell("Impact test  %d km/h"%cfg.presets[preset])
		return
	game.tell("Move to an open stretch of road")


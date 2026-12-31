extends "res://main.gd"
const Zone=preload("res://sandbox/vehicle_damage_profile.gd").HitZone
var transitions=[]
var tires=[]
var fires=[]
var scrapes=[]
var engines=[]
var events=[]

func _ready():
	super._ready()
	test=true
	call_deferred("checks")

func observe(d):
	d.rng.seed=923
	d.impact_processed.connect(func(z,i,t,k,p,a):events.append([z,i,t,k,p,a]))
	d.zone_visual_tier_changed.connect(func(z,o,n):transitions.append([z,o,n]))
	d.wheel_blown_out.connect(func(w,z):tires.append([w,z]))
	d.engine_state_changed.connect(func(e,h):engines.append([e,h]))
	d.vehicle_fire_started.connect(func(z,p):fires.append([z,p]))
	d.scrape_updated.connect(func(a,z,k,p):scrapes.append([a,z,k,p]))

func fresh(d):
	d.repair_vehicle()
	for log in [transitions,tires,fires,scrapes,engines,events]:log.clear()

func hit(d,z,k,prop=false):
	var axis=[Vector3.FORWARD,Vector3.BACK,Vector3.LEFT,Vector3.RIGHT][z]
	var p=d.v.to_global(axis*d.profile.half_extents+Vector3.UP*.67)
	var dir=d.v.global_basis*axis
	return d.process_solid(dir*k/3.6,-dir,p,prop)

func checks():
	city.population.patrol.ensure_loaded()
	for actor in combat.targets:actor.hide()
	for vehicle in fleet:vehicle.hide()
	var d=city.damage[car]
	var taxi=city.damage[traffic[0]]
	var patrol=city.damage[city.population.patrol]
	car.show()
	car.rotation.y=1.17
	car.position=Vector3(0,0,22)
	for item in [d,taxi,patrol]:observe(item)
	assert(d.profile.wheel_map[0].node==car.get_node("FrontLeft"))
	assert(d.profile.headlight_nodes.size()==2 and d.profile.taillight_nodes.size()==2)
	assert(d.profile.classify(car,car.to_global(Vector3(-.99,.55,-2.08)))==Zone.LEFT)
	assert(hit(d,0,2.99)==0 and d.zone_hp[0]==100)
	for i in 5:
		fresh(d)
		var speed_k=[3,30,51,71,91][i]
		assert(hit(d,0,speed_k)==i+1)
		assert(d.zone_hp[0]==[92,80,62,40,5][i])
		assert(d.engine_hp==[100,90,75,45,0][i])
		assert(d.visual_tier[0]==i+1 and transitions.size()==i+1)
		assert(events.size()==1 and is_equal_approx(events[0][3],float(speed_k)))
		assert(events[0][5]>=[0,3,10,25,50][i] and events[0][5]<=[2,8,20,45,85][i])
		if i==2:assert(d.radiator_leak and is_equal_approx(d.speed_factor,.88))
		if i==3:
			assert(not d.drive_enabled() and d.stall_seconds==2.5)
			d.tick(2.51)
			assert(d.drive_enabled() and d.engine_hp<45 and engines.back()[0]==&"ok")
		if i==4:
			assert(d.engine_dead and d.steering_lock and fires.size()==1 and d.fire_countdown>0)
			assert(not d.visuals.fire.emitting)
			d.tick(6.1)
			assert(d.visuals.fire.emitting and not d.wreck and fires.size()==1)
	print("PASS normal speeds 3/30/51/71/91, rotation, fender, trauma, stall, leak and delayed fire")
	fresh(d)
	assert(hit(d,0,22)==1 and hit(d,0,22)==0 and hit(d,2,22)==1)
	assert(d.zone_hp==[92.0,100.0,92.0,100.0])
	cycle.hours=23
	cycle.apply()
	d.tick(.1)
	assert(d.profile.headlight_nodes[0].visible)
	fresh(d)
	for i in 15:
		assert(hit(d,0,19)==1)
		var expected=1 if i<3 else (2 if i<7 else (3 if i<10 else 4))
		assert(d.visual_tier[0]==expected and transitions.size()==expected)
		d.tick(.33)
	assert(d.zone_hp[0]==0 and d.visuals.fragments.size()==1)
	cycle.apply()
	d.tick(.02)
	assert(not d.profile.headlight_nodes[0].visible and d.profile.taillight_nodes[0].visible)
	fresh(d)
	assert(d.profile.headlight_nodes[0].visible and d.visuals.fragments.is_empty())
	assert(hit(d,1,119)==5 and d.fuel_tank_leak and fires.size()==1 and not d.engine_dead)
	assert(not d.profile.taillight_nodes[0].visible and d.profile.headlight_nodes[0].visible)
	d.tick(6.05)
	assert(d.engine_dead and fires.size()==1 and d.visuals.fire.emitting)
	fresh(d)
	var chance=d.tuning.tireBlowoutChance
	d.tuning.tireBlowoutChance=1.0
	var wheel_point=car.to_global(Vector3(.99,.5,1.57))
	d.process_solid(car.basis.x*22,-car.basis.x,wheel_point)
	assert(tires.size()==1 and tires[0][0]==car.get_node("RearRight") and d.pull>0)
	d.tuning.tireBlowoutChance=chance
	fresh(d)
	assert(hit(d,2,105)==5 and tires.size()==2 and d.exit_delay[2] and d.spin<0)
	assert(not d.profile.wheel_map[1].blowout_state)
	d.tick(.4)
	hit(d,2,55)
	assert(tires.size()==2 and d.visual_tier[2]==5 and d.visuals.fragments.size()==2)
	fresh(d)
	hit(d,0,75)
	d.tick(.4)
	hit(d,0,58)
	d.tick(.4)
	assert(d.engine_fire_risk and not d.engine_dead)
	print("PASS independent cooldown, taps 4/8/11, one-shot debris, lights, risk, locks, side collapse, repair")
	fresh(d)
	var pt=car.to_global(Vector3(-1,.6,-1.2))
	for i in 480:
		d.process_solid(-car.basis.z*30-car.basis.x*1.2,car.basis.x,pt)
		d.tick(1.0/60)
	assert(d.zone_hp[2]>62 and d.zone_hp[2]<66 and d.visual_tier[2]==2 and events.is_empty())
	d.tick(.016)
	d.tick(.016)
	assert(scrapes.size()==481 and not scrapes.back()[0] and d.scrape_zone==-1)
	for hz in [30,60,120]:
		fresh(d)
		for i in hz:
			for sample in 2:
				d.process_solid(-car.basis.z*30,car.basis.x,pt)
			d.tick(1.0/hz)
		assert(is_equal_approx(d.zone_hp[2],95.36))
		assert(d.process_solid(-car.basis.z*30-car.basis.x*(12./3.6),car.basis.x,pt)==1)
		assert(scrapes.back()[0]==false)
	fresh(d)
	assert(hit(d,0,150,true)==2 and d.zone_hp[0]==80 and is_equal_approx(events[0][3],63.0))
	assert(hit(d,1,121)==5)
	print("PASS 108 km/h parallel scrape, one stop signal, gradual promotion, prop multiplier and cap")
	traffic[0].show()
	traffic[0].rotation.y=-.7
	assert(taxi.profile.wheel_map.size()==4 and taxi.profile.headlight_nodes.size()==2)
	assert(taxi.profile.has_side_windows and taxi.profile.has_left_mirror and taxi.profile.has_side_doors)
	for z in [2,3,0,1]:
		fresh(taxi)
		assert(hit(taxi,z,110)==5 and taxi.visual_tier[z]==5)
		assert(taxi.engine_dead==(z==0))
		if z==0:
			assert(taxi.visuals.smoke.position.z<0 and fires.size()==1)
	fresh(taxi)
	taxi.profile.max_damage_tier=3
	assert(hit(taxi,0,80)==4 and taxi.visual_tier[0]==3 and not taxi.steering_lock)
	assert(taxi.engine_hp==45 and taxi.engine_state==&"stalled")
	assert(d.profile.max_damage_tier==5 and city.damage[traffic[1]].profile.max_damage_tier==5)
	taxi.profile.max_damage_tier=5
	fresh(taxi)
	assert(hit(taxi,0,72)==4 and taxi.engine_state==&"stalled" and taxi.engine_hp==45)
	assert(hit(patrol,2,110)==5 and patrol.profile.wheel_map.size()==4 and tires.size()==2)
	print("PASS all taxi zones, 4 wheels, front engine, doors, independent caps and patrol")
	reset()
	for actor in combat.targets:actor.hide()
	for vehicle in traffic:vehicle.hide()
	pos=car.position+car.basis.x*-2.2
	pos.y=0.0
	toggle_vehicle()
	assert(driving)
	fresh(d)
	health=100
	# Jolt angled right-side scrape along Club Nova’s west glazing, between the piers.
	var wall_yaw=-0.04
	car.teleport(Transform3D(Basis(Vector3.UP,wall_yaw),Vector3(148.92,0,24)),Basis(Vector3.UP,wall_yaw)*(Vector3.FORWARD*25))
	for _i in 24:
		move_car(1.0/60,1,0,false)
		await get_tree().physics_frame
		d.tick(1.0/60)
	assert(car.position.z<16 and car.forward_speed()>18 and d.zone_hp[3]<100 and events.is_empty())
	fresh(d)
	health=100
	car.teleport(Transform3D(Basis.IDENTITY,Vector3(0,0,12.5)),Vector3.FORWARD*30)
	for _i in 20:
		move_car(1.0/60,1,0,false)
		await get_tree().physics_frame
		d.tick(1.0/60)
		if events.size()>0:break
	assert(events.size()==1 and events[0][0]==0 and d.engine_dead and is_equal_approx(health,100-events[0][5]))
	var stop_z=car.position.z
	for _i in 10:
		move_car(1.0/60,1,0,false)
		await get_tree().physics_frame
	assert(absf(car.forward_speed())<1.5 or car.position.z>=stop_z-0.2)
	fresh(d)
	var prop=city.props.back()
	pos=prop.node.position+Vector3.BACK*2.2
	car.teleport(Transform3D(Basis.IDENTITY,pos),Vector3.FORWARD*33)
	city.body.tick(.016)
	assert(not prop.node.visible and d.visual_tier[0]==2)
	print("PASS manual wall slide, lethal speed, exact occupant HP, no throttle, breakaway prop and lamp streaming/reset")
	get_tree().quit()

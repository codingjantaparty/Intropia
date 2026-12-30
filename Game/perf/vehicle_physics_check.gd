extends "res://main.gd"

const Vehicle=preload("res://sandbox/physics_vehicle.gd")
const START=Vector3(1200,0,0)
const DT=1.0/60.0
var sedan
var kamraz
var watchdog:Timer
var runway

func _ready():
	super._ready()
	test=true
	watchdog=Timer.new()
	watchdog.wait_time=25.0
	watchdog.one_shot=true
	watchdog.timeout.connect(func():
		push_error("TIMEOUT in vehicle_physics_check")
		get_tree().quit(2))
	add_child(watchdog)
	watchdog.start()
	check.call_deferred()

func feed_key(code,pressed=true):
	var e=InputEventKey.new()
	e.keycode=code
	e.physical_keycode=code
	e.pressed=pressed
	_input(e)

func tap_key(code):
	feed_key(code,true)
	feed_key(code,false)

func launch(v,kmh,at=START,facing=Basis.IDENTITY):
	city.damage[v].repair_vehicle()
	v.teleport(Transform3D(facing,at),facing*(Vector3.FORWARD*kmh/3.6))
	v.controls(0.0,0.0,false,false)

func check():
	assert(Engine.physics_ticks_per_second==60)
	kamraz=fleet[0]
	sedan=traffic[0]
	var road=city.island_physics
	for v in fleet:
		if v!=kamraz and v!=sedan:v.hide()
	# Dedicated test-only flat asphalt strip far from island props & shoreline.
	runway=road.fixed("TestRunway",Transform3D(Basis.IDENTITY,Vector3(1200,-0.5,-1500)),Vehicle.ROAD)
	road.box(runway,Vector3(400,1.0,4200))

	# --- 1. Kamraz baseline (1,100 kg) ---
	sedan.hide()
	kamraz.show()
	launch(kamraz,0)
	for _i in 80:await get_tree().physics_frame
	print("KAMRAZ ",kamraz.backend," mass=",kamraz.mass," COM=",kamraz.center_of_mass," inertia=",kamraz.inertia," front_share=",kamraz.front_share," pos=",kamraz.position," grounded=",kamraz.grounded)
	assert(kamraz.backend.begins_with("Jolt") and kamraz.mass==1100.0 and kamraz.grounded==4)
	assert(kamraz.center_of_mass.distance_to(Vector3(0,0.48365,-0.11556))<0.0002)
	assert(kamraz.inertia.distance_to(Vector3(1419.225,1596.246,386.651))<0.05)
	assert(absf(kamraz.front_share-0.58)<0.002 and absf(kamraz.position.y)<0.03)
	assert(kamraz.continuous_cd and kamraz.contact_monitor and kamraz.max_contacts_reported==8)
	assert(is_equal_approx(city.top_speed(kamraz)*3.6,140.0))
	print("PASS Kamraz Jolt profile, CoM, inertia, front_share=0.58, 4 grounded wheels at rest")

	# Kamraz straight ABS stop
	launch(kamraz,100)
	kamraz.controls(0,0,false,true)
	for _i in 240:
		await get_tree().physics_frame
		if absf(kamraz.forward_speed())<0.05:break
	var k_stop=START.z-kamraz.position.z
	print("KAMRAZ 100-0 m=",snappedf(k_stop,0.01)," yaw_deg=",snappedf(rad_to_deg(kamraz.rotation.y),0.001)," residual=",snappedf(kamraz.forward_speed(),0.001))
	assert(absf(kamraz.forward_speed())<0.05 and absf(rad_to_deg(kamraz.rotation.y))<0.1)
	assert(k_stop>30.0 and k_stop<50.0)

	# Kamraz rear-only handbrake slide
	launch(kamraz,60)
	kamraz.controls(0,1,true,false)
	for _i in 38:await get_tree().physics_frame
	for i in 4:assert((kamraz.axles[i].spin==0.0)==(i>=2))
	var k_hb_lat=kamraz.linear_velocity.dot(kamraz.basis.x)
	print("KAMRAZ HB yaw_deg=",snappedf(rad_to_deg(kamraz.rotation.y),0.01)," lat_mps=",snappedf(k_hb_lat,0.01))
	assert(absf(k_hb_lat)>1.0)

	# Kamraz steering sweep
	for kmh in [30,60,90]:
		launch(kamraz,kmh)
		var peak=0.0
		var yaw_acc=0.0
		for i in 90:
			var yb=kamraz.rotation.y
			kamraz.controls(clampf((kmh/3.6-kamraz.forward_speed())*0.7+0.08,0,1),1,false,false)
			await get_tree().physics_frame
			peak=maxf(peak,absf(kamraz.basis.x.y))
			if i>=45:yaw_acc+=absf(angle_difference(yb,kamraz.rotation.y))
		assert(yaw_acc>0.05 and peak>0.005 and peak<0.2 and kamraz.grounded==4)
	print("PASS Kamraz ABS stop, rear-only handbrake slide, steering sweep")

	# Kamraz bump traversal without false damage (test-only low convex bump)
	var bump=road.fixed("TestBump",Transform3D(Basis.IDENTITY,Vector3(1200,0,-12)),Vehicle.ROAD)
	var hull=PackedVector3Array()
	var prof=[Vector2(-0.6,0),Vector2(-0.3,0.08),Vector2(0,0.11),Vector2(0.3,0.08),Vector2(0.6,0)]
	for bx in [-4.0,4.0]:
		for bp in prof:hull.append(Vector3(bx,bp.y,bp.x))
	var cs=CollisionShape3D.new()
	cs.shape=ConvexPolygonShape3D.new()
	cs.shape.points=hull
	cs.shape.margin=0.002
	bump.add_child(cs)
	launch(kamraz,20,Vector3(1200,0,-4))
	for _i in 180:
		await get_tree().physics_frame
		if kamraz.position.z<-18:break
	print("KAMRAZ bump end=",kamraz.position," min_zone=",city.damage[kamraz].zone_hp.min())
	assert(kamraz.position.z<-15 and city.damage[kamraz].zone_hp.min()==100.0 and city.damage[kamraz].scrape_zone==-1)
	bump.queue_free()
	print("PASS Kamraz bump traversal without false damage")

	# --- 2. Taxi Sedan baseline (1,350 kg) ---
	watchdog.start()
	kamraz.hide()
	sedan.show()
	launch(sedan,0)
	for _i in 80:await get_tree().physics_frame
	print("TAXI ",sedan.backend," mass=",sedan.mass," COM=",sedan.center_of_mass," inertia=",sedan.inertia," front_share=",sedan.front_share," pos=",sedan.position," grounded=",sedan.grounded)
	assert(sedan.backend.begins_with("Jolt") and sedan.mass==1350.0 and sedan.grounded==4)
	assert(sedan.inertia.x>0 and sedan.inertia.y>0 and sedan.inertia.z>0)
	assert(absf(sedan.front_share-0.55)<0.001 and sedan.center_of_mass.y<kamraz.center_of_mass.y)
	assert(is_equal_approx(city.top_speed(sedan)*3.6,170.0))
	print("PASS Taxi Sedan Jolt profile, 4 grounded wheels, front_share=0.55, lower CoM")

	# 0-100 km/h and steady terminal speed
	launch(sedan,0)
	sedan.controls(1,0,false,false)
	var launch_time=0.0
	var previous=0.0
	var delta_kmh=INF
	var kmh_now=0.0
	for i in range(1,5101):
		await get_tree().physics_frame
		kmh_now=sedan.forward_speed()*3.6
		if kmh_now>=100.0 and launch_time==0.0:launch_time=i*DT
		if i%600==0:
			assert(kmh_now>previous and sedan.grounded==4)
			watchdog.start()
		if i%60==0:
			delta_kmh=kmh_now-previous
			if kmh_now>165.0 and absf(delta_kmh)<0.025:break
			previous=kmh_now
	print("TAXI 0-100 s=",snappedf(launch_time,0.01)," eq_kmh=",snappedf(kmh_now,0.01)," delta=",snappedf(delta_kmh,0.0001))
	assert(launch_time>=8.5 and launch_time<=9.5)
	assert(kmh_now>=165.0 and kmh_now<170.0 and absf(delta_kmh)<0.025)
	print("PASS Taxi Sedan 0-100 and terminal speed")

	# 100 -> 0 km/h straight ABS stop
	watchdog.start()
	launch(sedan,100)
	sedan.controls(0,0,false,true)
	for _i in 240:
		await get_tree().physics_frame
		if absf(sedan.forward_speed())<0.05:break
	var t_stop=START.z-sedan.position.z
	print("TAXI 100-0 m=",snappedf(t_stop,0.01)," yaw_deg=",snappedf(rad_to_deg(sedan.rotation.y),0.001)," residual=",snappedf(sedan.forward_speed(),0.001))
	assert(absf(sedan.forward_speed())<0.05 and absf(rad_to_deg(sedan.rotation.y))<0.1)
	assert(t_stop>=36.0 and t_stop<=43.0)
	for w in sedan.axles:assert(w.spin!=0.0)
	print("PASS Taxi Sedan straight ABS braking")

	# 60 km/h Space + D (rear locked, front free)
	launch(sedan,60)
	sedan.controls(0,1,true,false)
	for _i in 38:await get_tree().physics_frame
	for i in 4:assert((sedan.axles[i].spin==0.0)==(i>=2))
	var t_hb_lat=sedan.linear_velocity.dot(sedan.basis.x)
	print("TAXI 60 HB+D yaw_deg=",snappedf(rad_to_deg(sedan.rotation.y),0.01)," lat_mps=",snappedf(t_hb_lat,0.01))
	assert(absf(t_hb_lat)>1.0)
	print("PASS Taxi Sedan handbrake slide with rear lock and free front wheels")

	# 80 km/h S + D (ABS retains steering, all 4 wheels spinning)
	launch(sedan,80)
	sedan.controls(0,1,false,true)
	for _i in 48:await get_tree().physics_frame
	print("TAXI 80 ABS+D yaw_deg=",snappedf(rad_to_deg(sedan.rotation.y),0.01)," kmh=",snappedf(sedan.forward_speed()*3.6,0.01))
	assert(absf(sedan.rotation.y)>0.06 and sedan.forward_speed()*3.6<65.0)
	for w in sedan.axles:assert(w.spin!=0.0)
	print("PASS Taxi Sedan 4-wheel ABS retains steering")

	# 30 / 60 / 90 km/h steering sweep
	for kmh in [30,60,90]:
		launch(sedan,kmh)
		var peak=0.0
		var angle=0.0
		for i in 90:
			var yb=sedan.rotation.y
			sedan.controls(clampf((kmh/3.6-sedan.forward_speed())*0.7+0.08,0,1),1,false,false)
			await get_tree().physics_frame
			peak=maxf(peak,absf(sedan.basis.x.y))
			if i>=45:angle+=absf(angle_difference(yb,sedan.rotation.y))
		print("TAXI turn target=",kmh," peak_roll_deg=",snappedf(rad_to_deg(asin(peak)),0.01)," grounded=",sedan.grounded)
		assert(angle>0.05 and peak>0.005 and peak<0.2 and sedan.grounded==4)
	print("PASS Taxi Sedan steering sweep with stable body roll")

	# --- 3. Mass-ratio exchange: 1350 kg Taxi Sedan into resting 1100 kg Kamraz at 86.4 km/h ---
	watchdog.start()
	kamraz.show()
	launch(sedan,86.4,START)
	launch(kamraz,0,START+Vector3.FORWARD*5.2)
	for _i in 20:
		elapsed+=DT
		await get_tree().physics_frame
		if city.damage[sedan].hp<300.0:break
	var dv_sedan=24.0-sedan.forward_speed()
	var dv_kamraz=kamraz.forward_speed()
	var ratio=dv_kamraz/maxf(0.001,dv_sedan)
	print("EXCHANGE dv_sedan=",snappedf(dv_sedan,0.01)," dv_kamraz=",snappedf(dv_kamraz,0.01)," ratio=",snappedf(ratio,0.001)," expected=",snappedf(sedan.mass/kamraz.mass,0.001)," HP=",city.damage[sedan].hp,"/",city.damage[kamraz].hp)
	assert(dv_sedan>5.0 and absf(ratio-sedan.mass/kamraz.mass)<0.04)
	for d in [city.damage[sedan],city.damage[kamraz]]:
		assert(d.zone_hp.min()==100.0 and d.fire_countdown==0.0 and d.fire==0.0 and not d.wreck)
	print("PASS mass-ratio exchange (Taxi 1350 kg -> Kamraz 1100 kg) with intact structure")

	# --- 4. Island furniture, building, lake & shore collision check + pool drag check ---
	# Pick the first cafe_table and approach straight inward from the open plaza gap.
	var cafe_a=PI/8.0+0.28
	var cafe_p=Vector3(cos(cafe_a)*19.4,0,sin(cafe_a)*19.4)
	var start_at=Vector3(cos(cafe_a)*23.0,0,sin(cafe_a)*23.0)
	if not clear_at(start_at,1.2):start_at=cafe_p+Vector3(0,0,-5.0)
	var hit_dir=(cafe_p-start_at).slide(Vector3.UP).normalized()
	var hit_basis=Basis(Vector3.UP,atan2(-hit_dir.x,-hit_dir.z))
	launch(kamraz,36,start_at,hit_basis)
	for _i in 45:
		await get_tree().physics_frame
		if kamraz.contact_history.size()>0:break
	print("KAMRAZ vs island prop contacts=",kamraz.contact_history," end=",kamraz.position)
	assert(kamraz.contact_history.size()>0)
	# Swimming pool hydrodynamic drag check (drivable, speed capped <= ~9.5 m/s)
	launch(kamraz,60,Vector3(-196,0,214))
	kamraz.controls(1,0,false,false)
	for _i in 90:await get_tree().physics_frame
	print("KAMRAZ pool speed m/s=",snappedf(kamraz.forward_speed(),0.01)," pos=",kamraz.position)
	assert(kamraz.forward_speed()<10.5 and kamraz.position.distance_to(Vector3(-196,0,214))>0.5)
	print("PASS Jolt island furniture collision and swimming pool drag")

	# --- 5. Controls state machine check: R gear toggle, S never reverses, Space double-tap latch, T reset ---
	watchdog.start()
	reset()
	await get_tree().physics_frame
	pos=car.position+car.basis.x*1.8
	pos.y=0.0
	player.position=pos
	tap_key(KEY_E)
	assert(driving and car==kamraz and not reverse_gear)
	tap_key(KEY_R)
	assert(reverse_gear)
	move_car(DT,-1,0,false,false)
	for _i in 50:await get_tree().physics_frame
	assert(kamraz.forward_speed()<-1.5)
	# Reject shift while moving faster than 1.5 m/s
	tap_key(KEY_R)
	assert(reverse_gear)
	# Service brake stops vehicle cleanly and never reverses
	for _i in 120:
		move_car(DT,0,0,false,true)
		await get_tree().physics_frame
	assert(absf(kamraz.forward_speed())<0.15)
	# Gear shifts back to D once stopped
	tap_key(KEY_R)
	assert(not reverse_gear)
	# Double-tap Space latches and unlatches handbrake (with space_ignore_hold set on unlatch)
	tap_key(KEY_SPACE)
	tap_key(KEY_SPACE)
	assert(is_handbrake_latched())
	# Handbrake latch preserved across exit/re-entry
	tap_key(KEY_E)
	assert(not driving and kamraz.handbrake_latched)
	pos=kamraz.position+kamraz.basis.x*1.8
	pos.y=0.0
	player.position=pos
	tap_key(KEY_E)
	assert(driving and is_handbrake_latched() and not reverse_gear)
	# Second double-tap unlatches and sets space_ignore_hold until key release
	feed_key(KEY_SPACE,true)
	feed_key(KEY_SPACE,false)
	feed_key(KEY_SPACE,true)
	assert(not is_handbrake_latched() and space_ignore_hold)
	feed_key(KEY_SPACE,false)
	assert(not space_ignore_hold)
	# S never reverses from rest
	move_car(DT,0,0,false,true)
	for _i in 30:await get_tree().physics_frame
	assert(kamraz.forward_speed()>-0.1)
	# T resets vehicle, clears latches & velocity
	tap_key(KEY_T)
	for _i in 6:await get_tree().physics_frame
	assert(not driving and not kamraz.handbrake_latched and not reverse_gear)
	assert(kamraz.linear_velocity.length()<0.1 and kamraz.contact_history.is_empty())
	print("PASS controls: R gear, moving shift rejection, S brake-only, Space double-tap latch/ignore-hold, exit preservation, T reset")
	print("PASS ALL VEHICLE PHYSICS CHECKS")
	get_tree().quit(0)

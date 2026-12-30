extends RigidBody3D
# Unified Jolt Physics vehicle controller. Front is local -Z.
# Distances are metres, masses are kilograms, forces are newtons.
const IslandLayout=preload("res://island/layout.gd")
const ROAD=2
const SOLID=4
const SUV=8
const PROP=16
const FLEET=32
const WHEELS=["FrontLeft","FrontRight","RearLeft","RearRight"]

var spec
var suspension
var tires
var drive
var axles=[]
var front_share=0.0
var wheelbase=2.5
var bus
var gas=0.0
var steering=0.0
var handbrake=false
var handbrake_latched=false
var service_braking=false
var steer_angle=0.0
var prev_linear_velocity=Vector3.ZERO
var backend=""
var contact_history=[]
var run_id=0
var grounded=0
var parked_brake=true
var rest_time=0.0

static func vec(a):
	return Vector3(a[0],a[1],a[2])

# Each cuboid contributes its own inertia plus m * squared perpendicular
# distance from each axis through the adjusted centre of mass.
static func mass_properties(data):
	var total=0.0
	var com=Vector3.ZERO
	for zone in data.zones.values():
		total+=zone.weight
		com+=vec(zone.center)*zone.weight
	assert(is_equal_approx(total,1.0) and data.mass_kg>0.0)
	com.y*=data.com_height_scale
	var tensor=Vector3.ZERO
	for zone in data.zones.values():
		var size=vec(zone.size)
		var offset=vec(zone.center)-com
		var q=size*size/12.0+offset*offset
		tensor+=(Vector3.ONE*(q.x+q.y+q.z)-q)*data.mass_kg*zone.weight
	assert(tensor.x>0.0 and tensor.y>0.0 and tensor.z>0.0)
	return [com,tensor]

func configure(data):
	spec=data
	suspension=spec.suspension
	tires=spec.tires
	drive=spec.drive
	mass=spec.mass_kg
	var properties=mass_properties(spec)
	center_of_mass_mode=CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass=properties[0]
	inertia=properties[1]
	linear_damp_mode=DAMP_MODE_REPLACE
	angular_damp_mode=DAMP_MODE_REPLACE
	linear_damp=0.0
	angular_damp=0.12
	physics_material_override=PhysicsMaterial.new()
	physics_material_override.friction=0.48
	contact_monitor=true
	max_contacts_reported=8
	continuous_cd=true
	can_sleep=false
	collision_layer=SUV
	collision_mask=ROAD|SOLID|SUV|PROP|FLEET
	for key in spec.hull:
		var box=CollisionShape3D.new()
		box.name=key
		box.shape=BoxShape3D.new()
		box.shape.size=vec(spec.hull[key].size)
		box.position=vec(spec.hull[key].center)
		add_child(box)
	var wheel_defs=spec.get("wheels",[])
	assert(not wheel_defs.is_empty())
	var front_z=0.0
	var rear_z=0.0
	var front_count=0
	var rear_count=0
	var driven_front=0
	var driven_rear=0
	var hb_count=0
	for wd in wheel_defs:
		var node=get_node(wd.path)
		if wd.axle=="front":
			front_z+=node.position.z
			front_count+=1
			if wd.driven:driven_front+=1
		else:
			rear_z+=node.position.z
			rear_count+=1
			if wd.driven:driven_rear+=1
		if wd.handbrake:hb_count+=1
	assert(front_count>0 and rear_count>0)
	front_z/=front_count
	rear_z/=rear_count
	wheelbase=rear_z-front_z
	front_share=clampf((rear_z-center_of_mass.z)/wheelbase,0.0,1.0)
	var gravity=float(ProjectSettings.get_setting("physics/3d/default_gravity"))
	for i in wheel_defs.size():
		var wd=wheel_defs[i]
		var mesh=get_node(wd.path)
		var has_mesh=not (mesh is Marker3D)
		var is_front=wd.axle=="front"
		var sensor=ShapeCast3D.new()
		sensor.name=wd.path+"Sweep"
		sensor.shape=SphereShape3D.new()
		sensor.shape.radius=suspension.radius_m
		sensor.collision_mask=ROAD
		sensor.enabled=false # Updated explicitly at the physics pose.
		sensor.max_results=4
		sensor.add_exception_rid(get_rid())
		sensor.target_position=Vector3.DOWN*suspension.rest_m
		var load_fraction=(front_share/front_count) if is_front else ((1.0-front_share)/rear_count)
		var preload_m=mass*gravity*load_fraction/suspension.spring_n_m
		sensor.position=mesh.position+Vector3.UP*(suspension.rest_m-preload_m)
		var mount=sensor.position
		sensor.top_level=true
		add_child(sensor)
		var drive_share=0.0
		if wd.driven:
			if driven_front>0 and driven_rear>0:
				drive_share=(tires.front_drive_fraction/driven_front) if is_front else ((1.0-tires.front_drive_fraction)/driven_rear)
			else:
				drive_share=1.0/(driven_front if is_front else driven_rear)
		var brake_share=(drive.brake_front_bias/front_count) if is_front else ((1.0-drive.brake_front_bias)/rear_count)
		var hb_share=(1.0/hb_count) if (wd.handbrake and hb_count>0) else 0.0
		var partner_idx=-1
		if wd.side in ["left","right"]:
			var want="right" if wd.side=="left" else "left"
			for j in wheel_defs.size():
				if wheel_defs[j].axle==wd.axle and wheel_defs[j].side==want:
					partner_idx=j
					break
		axles.append({"mesh":mesh,"has_mesh":has_mesh,"rest":mesh.transform,"cast":sensor,"mount":mount,
			"axle":wd.axle,"side":wd.side,"steerable":wd.steerable,"driven":wd.driven,"handbrake":wd.handbrake,
			"drive_share":drive_share,"brake_share":brake_share,"hb_share":hb_share,"partner":partner_idx,
			"compression":preload_m,"static_sag":preload_m,"spin":0.0,"grounded":false,"load":0.0,
			"point":Vector3.ZERO,"normal":Vector3.UP,"velocity":Vector3.ZERO})
	visibility_changed.connect(sync_pool)

func sync_pool():
	# Hiding a pooled instance must also remove it from the physics world.
	teleport(transform)

func teleport(pose,velocity=Vector3.ZERO):
	run_id+=1
	if bus and bus.island_physics:bus.island_physics.incoming.erase(self)
	freeze=true
	linear_velocity=Vector3.ZERO
	angular_velocity=Vector3.ZERO
	prev_linear_velocity=Vector3.ZERO
	contact_history.clear()
	steer_angle=0.0
	handbrake_latched=false
	service_braking=false
	grounded=0
	controls(0.0,0.0,false,false)
	parked_brake=true
	transform=pose
	# Flush idle-frame resets before the next Jolt state sync.
	if is_inside_tree():force_update_transform()
	for w in axles:
		if w.has_mesh:w.mesh.transform=w.rest
		w.spin=0.0
		w.compression=w.static_sag
		w.load=0.0
		w.grounded=false
	var active=is_visible_in_tree()
	collision_layer=SUV if active else 0
	collision_mask=ROAD|SOLID|SUV|PROP|FLEET if active else 0
	if active:
		freeze=false
		linear_velocity=velocity
		prev_linear_velocity=velocity
		sleeping=false

func controls(throttle,turn,brake,is_braking=false):
	rest_time=0.0
	if can_sleep:
		can_sleep=false
		sleeping=false
	parked_brake=false
	gas=clampf(throttle,-1.0,1.0)
	steering=clampf(turn,-1.0,1.0)
	handbrake=brake
	service_braking=is_braking

func park():
	controls(0.0,0.0,handbrake_latched,false)
	parked_brake=true
	can_sleep=true

func forward_speed():
	return -linear_velocity.dot(basis.z)

func _integrate_forces(state):
	if not bus or not bus.damage.has(self) or freeze:return
	if backend.is_empty():backend=state.get_class()
	var dmg=bus.damage[self]
	var dt=state.step
	var pose=state.transform
	var velocity=state.linear_velocity
	var speed=-velocity.dot(pose.basis.z)
	read_contacts(state,dmg)
	prev_linear_velocity=velocity
	# Applying suspension forces every tick keeps Jolt awake. Once the
	# parking brake has settled all tires, allow contact or input to wake it.
	if parked_brake and can_sleep and grounded==axles.size() and velocity.length()<0.025 and state.angular_velocity.length()<0.025:
		rest_time+=dt
		if rest_time>0.5:
			state.sleeping=true
			return
	else:rest_time=0.0
	var limit=drive.top_kmh/3.6*dmg.speed_factor
	var steer_limit=drive.steer_rad/(1.0+drive.steer_fade*speed*speed)
	var turn=clampf(dmg.steering(steering+dmg.tire),-1.0,1.0)
	var target_steer=-turn*steer_limit
	var s_rate=drive.steer_return_rate if absf(target_steer)<absf(steer_angle) or target_steer*steer_angle<0.0 else drive.steer_rate
	steer_angle=move_toward(steer_angle,target_steer,s_rate*dt)
	var throttle=0.0 if service_braking else (gas if dmg.drive_enabled() and dmg.hp>0 and not dmg.stalled else 0.0)
	var stopping=service_braking or throttle*speed<-0.25
	var target_limit=limit if throttle>=0.0 else drive.reverse_mps*dmg.speed_factor
	var base_force=drive.force_n if throttle>=0.0 else drive.reverse_force_n
	var power=throttle*dmg.speed_factor*minf(base_force,drive.power_w/maxf(absf(speed),0.5))
	power*=clampf((target_limit-absf(speed))/0.5,0.0,1.0)
	if handbrake or stopping:power=0.0
	var auto_hold=throttle==0.0 and not service_braking and not handbrake and not parked_brake and absf(speed)<drive.auto_hold_mps
	var coast_brake=drive.engine_brake_n+drive.engine_brake_per_mps*absf(speed) if throttle==0.0 and not service_braking and not handbrake and not parked_brake and not auto_hold else 0.0
	var brake=1.0 if parked_brake or service_braking else (absf(throttle) if stopping else (drive.auto_hold_brake if auto_hold else 0.0))
	var overspeed=maxf(0.0,absf(speed)-target_limit) if throttle!=0.0 else 0.0
	brake=maxf(brake,clampf(overspeed*0.4,0.0,1.0))
	grounded=0
	for i in axles.size():
		sample_wheel(axles[i],dmg.profile.wheel_map[i],state)
	for i in axles.size():
		var wheel=axles[i]
		var flags=dmg.profile.wheel_map[i]
		var angle=steer_angle if wheel.steerable else 0.0
		if wheel.grounded:
			if wheel.partner>=0:
				var partner=axles[wheel.partner]
				var transfer=(wheel.compression-partner.compression)*suspension.anti_roll_n_m
				wheel.load=maxf(0.0,wheel.load+transfer)
			tire_force(state,wheel,flags,angle,power,brake,coast_brake,dmg.grip)
		visual_wheel(wheel,flags,angle,dt)
	state.apply_central_force(-velocity*velocity.length()*drive.drag)
	# Soft hydrodynamic drag inside the swimming pool (shore & lake have solid perimeter walls).
	var p2=Vector2(pose.origin.x,pose.origin.z)
	if IslandLayout.in_pool(p2):
		var wdepth=IslandLayout.water_depth(p2)
		if wdepth>0.2:
			var hvel=Vector3(velocity.x,0.0,velocity.z)
			var hspd=hvel.length()
			var wcap=6.0 if wdepth>0.7 else 9.0
			if hspd>wcap:
				state.apply_central_force(-hvel.normalized()*(hspd-wcap)*mass*3.5)
			elif hspd>0.5:
				state.apply_central_force(-hvel*wdepth*mass*0.8)
	if dmg.spin!=0.0 and grounded:
		state.apply_torque(pose.basis.y*(dmg.spin-state.angular_velocity.dot(pose.basis.y))*inertia.y*4.0)
	if pose.basis.y.y<0.35 and state.get_contact_count()>0:
		state.apply_torque(pose.basis.z*steering*drive.rock_nm)

func sample_wheel(w,flags,state):
	var cast=w.cast
	var radius=suspension.radius_m*(tires.flat_radius if flags.blowout_state else 1.0)
	if not is_equal_approx(cast.shape.radius,radius):cast.shape.radius=radius
	var pose=state.transform
	cast.global_transform=pose*Transform3D(Basis.IDENTITY,w.mount)
	cast.force_shapecast_update()
	w.grounded=false
	w.load=0.0
	var compression=0.0
	if cast.is_colliding():
		var n=cast.get_collision_normal(0)
		var vertical=n.dot(pose.basis.y)
		if vertical>0.2:
			var pt=cast.get_collision_point(0)
			var velocity=state.linear_velocity+state.angular_velocity.cross(pt-pose*center_of_mass)
			var travel=suspension.rest_m*(1.0-cast.get_closest_collision_unsafe_fraction())
			compression=clampf(travel,0.0,suspension.max_compression_m)
			# Surface-normal velocity includes climb rate; hydraulic relief clamps curb spikes.
			var rate=minf(-velocity.dot(n)/vertical,suspension.damper_relief_mps)
			var damping=suspension.bump_ns_m+suspension.bump_n_s2_m2*rate if rate>0.0 else suspension.rebound_ns_m
			var stop=maxf(0.0,travel-suspension.stop_start_m)
			w.load=maxf(0.0,suspension.spring_n_m*compression+damping*rate+suspension.stop_n_m2*stop*stop)
			w.point=pt
			w.normal=n
			w.velocity=velocity
			w.grounded=true
			grounded+=1
	w.compression=compression

func tire_force(state,w,flags,angle,power,brake,coast_brake,grip):
	var basis_world=state.transform.basis
	var forward=(-basis_world.z).rotated(basis_world.y,angle).slide(w.normal).normalized()
	var right=forward.cross(w.normal)
	var lateral=w.velocity.dot(right)
	var speed=w.velocity.dot(forward)
	var normal_load=w.load
	var traction=tires.mu*normal_load
	# Tick-rate-independent slip floor for consistent low-speed turn-in.
	var slip=lateral/maxf(tires.slip_floor_mps,absf(speed))
	var side_grip=grip*(tires.flat_grip if flags.blowout_state else 1.0)
	if w.axle=="rear":
		side_grip*=tires.handbrake_rear_grip if (handbrake and w.handbrake) else tires.rear_grip_mult
	var lat=-traction*side_grip*tanh(tires.cornering_rate*slip)/(1.0+tires.slip_falloff*absf(slip))
	var resistance=normal_load*tires.rolling*(8.0 if flags.blowout_state else 1.0)
	var wheel_hb=handbrake and w.handbrake
	var wheel_locked=flags.locked or wheel_hb
	var wheel_brake=0.0
	var use_abs=false
	if handbrake:
		wheel_brake=drive.handbrake_n*w.hb_share if wheel_hb else 0.0
	else:
		wheel_brake=drive.brake_n*w.brake_share*brake
		use_abs=brake>0.0 and not flags.locked and not parked_brake
	var slowing=resistance+wheel_brake+coast_brake*w.drive_share
	if flags.locked:slowing+=drive.brake_n
	# Quasi-static longitudinal slip. ABS caps service braking below peak grip
	# so tires retain lateral reserve for steering.
	var longitudinal=power*w.drive_share if not wheel_locked else 0.0
	if slowing>0.0:
		var brake_force=slowing*tanh(speed*mass*0.23/(slowing*state.step))
		if use_abs:
			var abs_cap=traction*tires.abs_brake_limit
			brake_force=clampf(brake_force,-abs_cap,abs_cap)
		longitudinal-=brake_force
	var knee=traction*tires.slip_knee
	if absf(longitudinal)>knee:
		var span=maxf(0.01,traction-knee)
		longitudinal=signf(longitudinal)*(knee+span*tanh((absf(longitudinal)-knee)/span))
	var force=(forward*longitudinal+right*lat).limit_length(traction)
	state.apply_force(w.normal*normal_load+force,w.point-state.transform.origin)
	if not wheel_locked:w.spin=wrapf(w.spin-speed*state.step/w.cast.shape.radius,-PI,PI)

func visual_wheel(w,flags,angle,dt):
	if not w.has_mesh:return
	var target=w.rest.origin.y+w.compression-w.static_sag
	w.mesh.position.y=target if w.grounded else move_toward(w.mesh.position.y,target,dt*2.8)
	w.mesh.basis=Basis(Vector3.UP,angle)*Basis(Vector3.RIGHT,w.spin)
	if flags.blowout_state or flags.locked:
		var camber=signf(w.rest.origin.x)*(0.35 if flags.locked else 0.14)
		w.mesh.basis=Basis(Vector3.FORWARD,camber)*w.mesh.basis
		if flags.blowout_state:w.mesh.basis=Basis.from_scale(Vector3(1.0,tires.flat_radius,1.0))*w.mesh.basis

# Jolt reports impulses per manifold point in world space. Accumulate normal
# momentum once per opposing body and damaged zone before applying cooldowns.
func read_contacts(state,dmg):
	var groups={}
	for i in state.get_contact_count():
		var other=state.get_contact_collider_object(i)
		if not is_instance_valid(other):continue
		var normal=state.get_contact_local_normal(i).normalized()
		var point=state.get_contact_local_position(i)
		var peer=other.get_meta("traffic_owner",other)
		var relative=prev_linear_velocity
		if other is RigidBody3D:
			relative-=bus.island_physics.incoming.get(peer,state.get_contact_collider_velocity_at_position(i))
		if normal.y>0.70 and state.transform.basis.y.y>0.65 and -relative.y<drive.slam_mps:continue
		var zone=dmg.profile.classify(self,point)
		var key=[other.get_instance_id(),zone]
		if not groups.has(key):
			groups[key]={"other":other,"peer":peer,"zone":zone,"sum":0.0,"peak":-1.0,"count":0,
				"normal":Vector3.ZERO,"point":point,"relative":relative}
		var entry=groups[key]
		var j=absf(state.get_contact_impulse(i).dot(normal))
		entry.normal+=normal
		entry.count+=1
		entry.sum+=j
		if j>entry.peak:
			entry.peak=j
			entry.point=point
			entry.relative=relative
	for hit in groups.values():
		hit.normal=hit.normal.normalized()
		if hit.normal.is_zero_approx():continue
		if bus.damage.has(hit.peer):
			if hit.peer is RigidBody3D:hit.peer_run=hit.peer.run_id
			hit.vehicle_speed=bus.island_physics.previous_velocity(self)
			hit.peer_speed=bus.island_physics.previous_velocity(hit.peer)
			if (hit.vehicle_speed-hit.peer_speed).dot(hit.normal)<0.0:
				dispatch_contact.call_deferred(hit,run_id)
		else:
			hit.dv=hit.sum/mass
			if hit.dv>0.001 or hit.relative.slide(hit.normal).length()>5.0:
				dispatch_contact.call_deferred(hit,run_id)

func dispatch_contact(hit,generation):
	if generation!=run_id or not is_inside_tree() or not is_instance_valid(hit.other):return
	var n=hit.normal
	if bus.damage.has(hit.peer):
		if hit.peer is RigidBody3D and hit.peer_run!=hit.peer.run_id:return
		bus.crash(self,hit.vehicle_speed,{"other":hit.peer,"point":hit.point,"normal":n,"other_velocity":hit.peer_speed})
		return
	var breakable=hit.other.get_meta("breakable",false)
	var effective=n*hit.dv+hit.relative.slide(n)
	var tier=bus.damage[self].process_solid(effective,n,hit.point,breakable)
	if hit.dv>0.05:
		if contact_history.size()>=12:contact_history.pop_front()
		contact_history.append({"body":hit.other.name,"zone":hit.zone,"dv_kmh":hit.dv*3.6,
			"impulse":hit.sum,"count":hit.count,"tier":tier})

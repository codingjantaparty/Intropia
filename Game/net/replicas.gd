extends Node
# Purely visual peers stay outside the local NPC, combat and traffic pools.
const Avatar=preload("res://net/avatar.gd")
const Hero=preload("res://hero.gd")
const Motion=preload("res://motion.gd")
const Actors=preload("res://actors.gd")
var g
var room
var replicas={}
var own_tag
var own_key
var known={}
var joining={}

func setup(city,service):
	g=city
	room=service
	g.social=preload("res://net/social_view.gd").new(self)
	g.voice=preload("res://net/voice_view.gd").new(self)
	own_key=room.members[room.me].key
	own_tag=Avatar.tag(g,room.members[room.me].nick,true)
	room.roster_changed.connect(sync_roster)
	room.rejected_motion.connect(correct)
	sync_roster()

func sync_roster():
	if not room.running or g.is_queued_for_deletion():return
	for id in known:
		if not room.members.has(id):
			joining.erase(id)
			g.tell(known[id].nick+" left the room")
			if replicas.has(id):
				replicas[id].root.queue_free()
				replicas.erase(id)
	for id in room.members:
		if known.size() and not known.has(id):joining[id]=Time.get_ticks_msec()+2600
	known=room.members.duplicate(true)
	if own_key!=room.members[room.me].key:
		own_key=room.members[room.me].key
		g.social.reset()
		g.reset()
		g.camera_update(0)

func correct():
	if not room.running or g.is_queued_for_deletion():return
	var f=room.samples[room.me]
	g.driving=bool(f[11])
	if g.driving and is_instance_valid(g.car):
		var restored=Transform3D(Basis(Vector3.UP,f[14]),Vector3(f[12],0,f[13]))
		if g.car is RigidBody3D:g.car.teleport(restored)
		else:
			g.car.position=restored.origin
			g.car.rotation.y=f[14]
		g.city.damage[g.car].coast=Vector3.ZERO
	g.speed=0
	g.pos=Vector3(f[2],0,f[4])
	g.ground=0. if g.driving else g.combat.floor_y(Vector3(f[2],f[3],f[4]))
	g.player.position=g.pos+Vector3.UP*g.ground
	g.seated_player.visible=g.driving
	g.player.visible=not g.driving
	g.yaw=f[5]
	g.player.rotation.y=g.yaw
	if not g.driving:g.engine.stop()
	g.motion=Motion.new()
	g.city.body.reset()
	g.camera_update(0)

func _ensure_fallback_vehicle(r):
	if is_instance_valid(r.vehicle):return r.vehicle
	var vehicle=Actors.car(r.root,false)
	var body=vehicle.get_node("Body")
	var body_meshes=[]
	for mesh in vehicle.find_children("*","MeshInstance3D",true,false):
		body_meshes.append(mesh)
	g.shade(vehicle,1.22,2.25)
	var wheels=[]
	for path in ["FrontLeft","FrontRight","RearLeft","RearRight"]:
		wheels.append(vehicle.get_node(path))
	r.vehicle=vehicle
	r.body=body
	r.body_meshes=body_meshes
	r.wheels=wheels
	return vehicle

func active_vehicle(id):
	var cid=room.driver_car_id(id)
	if cid>=0 and cid<g.shared_cars.size() and is_instance_valid(g.shared_cars[cid]):
		return g.shared_cars[cid]
	if replicas.has(id) and is_instance_valid(replicas[id].vehicle):
		return replicas[id].vehicle
	return null

func active_body(id):
	var v=active_vehicle(id)
	return v.get_node_or_null("Body") if is_instance_valid(v) else null

func spawn(id):
	var root=Node3D.new()
	g.add_child(root)
	var human=Hero.new(room.members[id].character)
	root.add_child(human)
	Avatar.apply(human,room.members[id].look)
	var tag=Avatar.tag(root,room.members[id].nick)
	replicas[id]={"root":root,"rig":human,"vehicle":null,"body":null,"body_meshes":[],
		"label":tag,"m":Motion.new(),"key":-1,"sample":-1,"age":0.,"driving":false,"shared_id":-1,"wheels":[],
		"roll":0.,"last_steer":99.0,"shadow_on":true,"idle_at":0.0,
		"shadow":g.shade(root,.49,.33)}

func _process(dt):
	if not room.running or g.is_queued_for_deletion():return
	if joining:
		for id in joining.keys():
			if room.pings.has(id) or Time.get_ticks_msec()>joining[id]:
				g.tell(known[id].nick+" joined    "+room.latency(id))
				joining.erase(id)
	own_tag.visible=g.studio==null and g.city.respawn.mode==""
	own_tag.pixel_size=.005 if g.driving else .0039
	own_tag.position=(g.car.position if g.driving else g.player.position)+Vector3.UP*(2.32 if g.driving else 2.04)
	var created=false
	for id in room.members:
		if id==room.me:continue
		if not replicas.has(id):
			if created:continue
			spawn(id)
			created=true
		render(id,replicas[id],room.samples[id],dt,room.social.actions.has(id))
	g.social.update(dt)
	g.voice.update(dt)

func _drive_shared_car(car:Node3D,target:Vector3,yaw:float,spd:float,steer:float,snap:bool,r,dt:float):
	if car is RigidBody3D:
		car.freeze=true
		car.collision_layer=32 # Vehicle.FLEET
		car.collision_mask=0
		car.linear_velocity=Vector3.ZERO
		car.angular_velocity=Vector3.ZERO
	var k_car=1.0 if snap or car.position.distance_squared_to(target)>100 else 1.-exp(-dt*18)
	car.position=car.position.lerp(target,k_car)
	car.rotation.y=lerp_angle(car.rotation.y,yaw,k_car)
	if absf(spd)>.01 or absf(steer-r.last_steer)>.005 or snap:
		r.roll=wrapf(r.roll-spd*dt/Actors.KAMRAZ_RADIUS,-PI,PI)
		r.last_steer=steer
		var roll_b=Basis(Vector3.RIGHT,r.roll)
		var steer_b=Basis(Vector3.UP,steer)*roll_b
		for wn in [["FrontLeft",steer_b],["FrontRight",steer_b],["RearLeft",roll_b],["RearRight",roll_b]]:
			var node=car.get_node_or_null(wn[0])
			if node:node.basis=wn[1]

func render(id,r,f,dt,anchored):
	var human=r.rig
	var feet=Vector3(f[2],f[3],f[4])
	var target=Vector3(f[12],0,f[13])
	var snap=r.key!=f[0]
	r.key=f[0]
	var car_range_sq=[1444.0,2304.0,3600.0][g.quality]
	var human_range_sq=[900.0,1600.0,2500.0][g.quality]
	if snap or r.sample!=f[1]:
		r.sample=f[1]
		r.age=0.
	else:r.age=minf(.065,r.age+dt)
	var is_driving=bool(f[11]) and not anchored
	if is_driving and absf(f[15])>.1:
		target+=Vector3.FORWARD.rotated(Vector3.UP,f[14])*f[15]*r.age
	var shared_cid=room.driver_car_id(id)
	var car:Node3D=null
	var body:Node3D=null
	if is_driving and shared_cid>=0 and shared_cid<g.shared_cars.size():
		car=g.shared_cars[shared_cid]
		body=car.get_node_or_null("Body")
		if is_instance_valid(r.vehicle):r.vehicle.hide()
		_drive_shared_car(car,target,f[14],f[15],f[16],snap or r.shared_id!=shared_cid,r,dt)
	elif is_driving:
		car=_ensure_fallback_vehicle(r)
		body=r.body
		var car_d2=target.distance_squared_to(g.pos)
		car.visible=car_d2<car_range_sq
		if car.visible:
			var k_car=1.0 if snap or car.position.distance_squared_to(target)>100 else 1.-exp(-dt*18)
			car.position=car.position.lerp(target,k_car)
			car.rotation.y=lerp_angle(car.rotation.y,f[14],k_car)
			var want_shadow=g.quality>0 and car_d2<(484.0 if g.quality==1 else 900.0)
			if r.shadow_on!=want_shadow:
				r.shadow_on=want_shadow
				var mode=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if want_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				for bm in r.body_meshes:bm.cast_shadow=mode
			if absf(f[15])>.01 or absf(f[16]-r.last_steer)>.005 or snap:
				r.roll=wrapf(r.roll-f[15]*dt/Actors.KAMRAZ_RADIUS,-PI,PI)
				r.last_steer=f[16]
				var roll_b=Basis(Vector3.RIGHT,r.roll)
				var steer_b=Basis(Vector3.UP,f[16])*roll_b
				r.wheels[0].basis=steer_b
				r.wheels[1].basis=steer_b
				r.wheels[2].basis=roll_b
				r.wheels[3].basis=roll_b
		else:
			car.position=target
			car.rotation.y=f[14]
	else:
		if is_instance_valid(r.vehicle):r.vehicle.hide()
	var seat_id=shared_cid if (is_driving and shared_cid>=0) else -1
	if r.driving!=is_driving or r.shared_id!=seat_id:
		snap=true
		r.driving=is_driving
		r.shared_id=seat_id
		if r.driving and is_instance_valid(body):
			human.reparent(body,false)
			human.pose(Motion.new(),0)
			Actors.seat_pose(human)
		else:
			human.reparent(r.root,false)
			human.transform=Transform3D.IDENTITY
			human.grip(false)
	if r.driving and is_instance_valid(car):
		var shown=car.visible and target.distance_squared_to(g.pos)<car_range_sq
		human.visible=shown
		r.label.visible=shown
		if shown:
			r.label.position=car.position+Vector3.UP*2.32
			r.label.pixel_size=clampf(car.position.distance_to(g.cam.global_position)*.00069,.0012,.018)
		r.shadow.hide()
		return
	var human_d2=feet.distance_squared_to(g.pos)
	human.visible=human_d2<human_range_sq
	r.label.visible=human.visible
	r.shadow.visible=human.visible
	if anchored:return
	if not human.visible:
		human.position=feet
		human.rotation.y=f[5]
		return
	var k=1.0 if snap or human.position.distance_squared_to(feet)>36 else 1.-exp(-dt*18)
	human.position=human.position.lerp(feet,k)
	human.rotation.y=lerp_angle(human.rotation.y,f[5],k)
	r.label.position=human.position+Vector3.UP*2.04
	r.label.pixel_size=clampf(feet.distance_to(g.cam.global_position)*.00069,.0012,.018)
	r.shadow.position=Vector3(human.position.x,g.combat.floor_y(human.position)+.032,human.position.z)
	var m=r.m
	m.pace=lerpf(m.pace,f[6],k)
	m.phase=fposmod(lerp_angle(m.phase*TAU,f[7]*TAU,k)/TAU,1.)
	m.lead=f[9]
	m.launch_speed=f[10]
	m.jump_time=f[8]
	m.air=0.
	m.jump_blend=0.
	m.tuck=0.
	m.compress=0.
	if m.jump_time>=0:m.advance_jump(0)
	# Idle remote avatars breathe at ~8 Hz instead of retargeting 18 bones every frame.
	if m.pace<0.02 and f[6]<0.02 and m.jump_time<0 and not snap:
		r.idle_at+=dt
		if r.idle_at<0.125:return
		human.pose(m,r.idle_at)
		r.idle_at=0.0
	else:
		r.idle_at=0.0
		human.pose(m,dt)

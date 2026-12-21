extends Node3D
const Actors=preload("res://actors.gd")
var district=preload("res://stream/district.gd").new()
const Hud=preload("res://hud.gd")
var cam=Camera3D.new()
var sun=DirectionalLight3D.new()
var hud=Hud.new()
var car:Node3D
var chassis:Node3D
var wheels=[]
var wheel_roll=0.0
var player:Node3D
var traffic=[]
var fleet=[]
var parked={}
var seated_player:Node3D
var people=[]
var pos=Vector3.ZERO
var yaw=0.0
var orbit=0.0
var pitch=0.095
var zoom=1.0
var speed=0.0
const Motion=preload("res://motion.gd")
var motion=Motion.new()
var ground=0.0
var driving=false
var paused=false
var quality=2
var cycle=preload("res://day_cycle.gd").new()
var health=100.0
var recovery_delay=0.0
var cash=0
var notice=""
var notice_time=0.0
var elapsed=0.0
var sound=true
var shoes=AudioStreamPlayer.new()
var engine=AudioStreamPlayer.new()
var horn=AudioStreamPlayer.new()
var roll=0.0
var lean=0.0
var bounce=0.0
var spring=0.0
var look_time=0.0
var reel=false
var screenshot=false
var day_reel=false
var shadow:Node3D
var test=false
var debug_combat=false
var frames=0

var studio:Node3D
var city=preload("res://sandbox/world_event_bus.gd").new()
var combat=preload("res://combat.gd").new()

func _ready():
	seed(56)
	var args=OS.get_cmdline_user_args()
	reel=args.has("motion-demo")
	screenshot=reel or args.has("preview") or args.has("character")
	test=args.has("verify")
	var env=Environment.new()
	env.background_mode=Environment.BG_SKY
	env.sky=Sky.new()
	var sh=ShaderMaterial.new()
	sh.shader=preload("res://sky.gdshader")
	env.sky.sky_material=sh
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("fff1f7")
	env.ambient_light_energy=0.59
	env.fog_enabled=true
	env.fog_light_color=Color("ffbd9d")
	env.fog_density=0.0045
	env.fog_sky_affect=0.0
	cam.environment=env
	add_child(cam)
	cam.fov=65
	cam.near=0.075
	add_child(sun)
	sun.rotation_degrees=Vector3(-33,-39,0)
	sun.light_color=Color("ffdeac")
	sun.light_energy=0.78
	sun.directional_shadow_max_distance=40
	sun.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.shadow_opacity=0.76
	set_quality(2)
	add_child(district)
	district.setup(self)
	player=preload("res://hero.gd").new()
	add_child(player)
	car=Actors.car(self)
	chassis=car.get_node("Body")
	seated_player=Actors.player_driver(chassis)
	shadow=shade(self,0.49,0.33)
	shade(car,1.22,2.25)
	var vendor=Actors.human(self,4)
	vendor.position=Vector3(-9.43,0.17,4.9)
	vendor.rotation.y=-PI/2
	for i in 6:
		traffic.append(Actors.auto(self))
		shade(traffic.back(),0.94,1.62)
	for kind in [0,1]:
		var taxi=Actors.car(self)
		Actors.driver(taxi,kind)
		traffic.append(taxi)
		shade(taxi,1.22,2.25)
	for i in 12:
		people.append(Actors.human(self,Actors.civilian_kind(i)))
		shade(people.back(),.32,.22)
	fleet=[car]+traffic
	street_life(0)
	cycle.setup(self)
	add_child(combat)
	combat.setup(self,vendor)
	add_child(city)
	hud.game=self
	add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(engine)
	add_child(horn)
	add_child(shoes)
	shoes.stream=footfall()
	engine.stream=tone(false)
	horn.stream=tone(true)
	if not has_node("Walkways"):
		var region=NavigationRegion3D.new()
		region.name="Walkways"
		region.navigation_mesh=preload("res://navigation/walkways.res")
		add_child(region)
	city.setup(self)
	engine.volume_db=-32
	
	reset()
	if OS.get_cmdline_user_args().has("noon"):cycle.hours=12
	if args.has("night"):cycle.hours=21
	if args.has("dawn"):cycle.hours=6.2
	if args.has("dusk"):cycle.hours=18.05
	cycle.apply()
	if args.has("bat-preview"):
		combat.choose(0)
		combat.aiming=args.has("aim")
		screenshot=true
	day_reel=args.has("day-reel")
	if args.has("drive-preview") or day_reel:
		toggle_vehicle()
		screenshot=true
	camera_update(0.0)
	if not (test or screenshot):Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
	if reel:
		toggle_studio()
		studio.mode=1
	if args.has("character"):
		toggle_studio()
		if args.has("face"):
			studio.face_view(true)
			if args.has("side"):studio.angle=1.13
			if args.has("back"):studio.angle=PI-0.26
		if args.has("sprint"):studio.mode=2
		if args.has("walk"):studio.mode=1
		if args.has("jump"):studio.mode=3
	if test:verify()

func shade(parent,w,d):
	var blob=MeshInstance3D.new()
	var mesh=CylinderMesh.new()
	mesh.height=0.003
	mesh.top_radius=1
	mesh.bottom_radius=1
	var m=StandardMaterial3D.new()
	m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color=Color(0.09,0.047,0.14,0.45)
	mesh.material=m
	blob.mesh=mesh
	blob.scale=Vector3(w,1,d)
	blob.position.y=0.032
	blob.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(blob)
	return blob

# A low heel impact and short filtered scuff share one small mono sample.
func footfall():
	var clip=AudioStreamWAV.new()
	clip.format=AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate=22050
	var bytes=PackedByteArray()
	bytes.resize(8192)
	var noise=RandomNumberGenerator.new()
	noise.seed=827
	var filtered=0.0
	for i in 4096:
		var t=i/22050.0
		filtered=lerpf(filtered,noise.randf_range(-1.0,1.0),0.27)
		var thud=sin(TAU*t*(106-152*t))*exp(-33*t)
		var scuff=filtered*(exp(-62*t)+0.51*exp(-45*absf(t-0.042)))
		bytes.encode_s16(i*2,int(14000*(0.66*thud+scuff)*minf(1,t*320)))
	clip.data=bytes
	return clip

func tone(beep):
	var clip=AudioStreamWAV.new()
	clip.format=AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate=22050
	var buf=PackedByteArray()
	buf.resize(44100)
	for i in 22050:
		var t=i/22050.0
		var value=(sin(TAU*410*t)+sin(TAU*520*t))*maxf(0,1.0-t*2.65) if beep else sin(TAU*55*t)+0.5*sin(TAU*110*t)+0.3*sin(TAU*165*t)
		buf.encode_s16(i*2,int(value*10500))
	clip.data=buf
	if not beep:
		clip.loop_mode=AudioStreamWAV.LOOP_FORWARD
		clip.loop_end=22050
	return clip

func reset():
	combat.reset_player()
	city.reset()
	engine.stop()
	shoes.stop()
	driving=false
	parked.clear()
	for vehicle in traffic:
		vehicle.get_node("Driver").show()
		if vehicle.has_meta("init"):vehicle.remove_meta("init")
		if vehicle.has_node("Body"):vehicle.get_node("Body").transform=Transform3D.IDENTITY
	street_life(0)
	select_vehicle(fleet[0])
	seated_player.hide()
	pos=Vector3(-3,0,31)
	district.update_at(pos,true)
	car.position=Vector3(-0.63,0,29.12)
	car.rotation=Vector3.ZERO
	wheel_roll=0
	chassis.transform=Transform3D.IDENTITY
	for wheel in wheels:wheel.basis=Basis.IDENTITY
	player.position=pos
	player.visible=true
	player.rotation=Vector3.ZERO
	yaw=0
	orbit=0
	pitch=0.095
	zoom=1
	speed=0
	motion=Motion.new()
	ground=0
	player.pose(motion,0)
	lean=0
	roll=0
	bounce=0
	spring=0

func crash(impact):
	if impact<=8 or recovery_delay>5.25:return
	health=maxf(0,health-roundf((impact-8)*2.5))
	recovery_delay=6.0

func recover(dt):
	if health<=0:
		city.respawn.begin("WASTED")
	elif recovery_delay>0:
		recovery_delay=maxf(0,recovery_delay-dt)
	else:
		health=minf(100,health+5*dt)

func tell(msg):
	notice=msg
	notice_time=2.25

func set_quality(q):
	quality=q
	district.quality(q)
	sun.shadow_enabled=q>0
	get_viewport().msaa_3d=Viewport.MSAA_2X if q==2 else Viewport.MSAA_DISABLED
	get_viewport().mesh_lod_threshold=[3.2,2.0,1.35][q]
	get_viewport().scaling_3d_scale=[0.67,0.86,1.0][q]

func pause_game(flag):
	paused=flag
	combat.aiming=false
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE if flag else Input.MOUSE_MODE_CAPTURED
	engine.stream_paused=paused

func _notification(what):
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready() and not test and not screenshot:
		if studio:toggle_studio()
		pause_game(true)

func toggle_studio():
	combat.aiming=false
	if studio:
		cam.current=true
		cycle.apply()
		studio.queue_free()
		studio=null
		hud.show()
		engine.stream_paused=false
	else:
		sun.rotation_degrees=Vector3(-33,-39,0)
		sun.light_color=Color("ffdeac")
		studio=preload("res://fitting.gd").new()
		add_child(studio)
		hud.hide()
		engine.stream_paused=true

func _input(e):
	if city.respawn and city.respawn.mode!="":return
	if e is InputEventKey and e.pressed and not e.echo and not paused:
		if OS.is_debug_build() and debug_combat and city.debug_key(e.keycode):return
		if e.keycode==KEY_F8 and OS.is_debug_build():
			debug_combat=not debug_combat
			return
		if e.keycode==KEY_F3 or (studio and e.keycode==KEY_ESCAPE):
			toggle_studio()
			return
	if studio:
		studio.handle(e)
		return
	if not paused and not driving and not city.body.down:combat.handle(e)
	if e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_ESCAPE:pause_game(not paused)
			KEY_Q:
				if paused:get_tree().quit()
			KEY_M:
				sound=not sound
				AudioServer.set_bus_mute(0,not sound)
			KEY_F6:
				if not paused:cycle.advance(city.cfg.clockSeconds)
			KEY_F2:set_quality((quality+1)%3)
			KEY_F11:
				get_window().mode=Window.MODE_FULLSCREEN if get_window().mode==Window.MODE_WINDOWED else Window.MODE_WINDOWED
			KEY_R:
				reset()
				tell("Back at Station Road")
			KEY_E:
				if not paused and not city.body.down and not city.stall.interact(city):toggle_vehicle()
			KEY_H:
				if driving and not paused:horn.play()
			KEY_SPACE:
				if not driving and not paused and not city.body.down:motion.request_jump()
	if paused:return
	if e is InputEventMouseMotion:
		orbit=wrapf(orbit-e.relative.x*0.003,-PI,PI)
		pitch=clampf(pitch+e.relative.y*0.0025,-0.06,0.86)
		look_time=1.28
	if e is InputEventMouseButton and e.pressed:
		if e.button_index==MOUSE_BUTTON_WHEEL_DOWN:zoom=minf(1.55,zoom+0.11)
		if e.button_index==MOUSE_BUTTON_WHEEL_UP:zoom=maxf(0.63,zoom-0.11)

func nearest_vehicle():
	var best=null
	var distance=1.65
	for vehicle in fleet:
		if not vehicle.visible:continue
		var local=vehicle.to_local(pos)
		var gap=Vector2(absf(local.x),absf(local.z))-Actors.size_of(vehicle)
		var d=gap.max(Vector2.ZERO).length()
		if d<distance:
			distance=d
			best=vehicle
	return best

func select_vehicle(vehicle):
	car=vehicle
	chassis=car.get_node_or_null("Body")
	wheels.clear()
	if chassis and car.has_node("FrontLeft"):
		for wheel_name in ["FrontLeft","FrontRight","RearLeft","RearRight"]:
			wheels.append(car.get_node(wheel_name))
	var seat=chassis if chassis else car
	if seated_player.get_parent()!=seat:seated_player.reparent(seat,false)
	Actors.configure_seat(seated_player,chassis==null,vehicle==city.population.patrol)
	wheel_roll=0
	lean=0
	roll=0
	spring=0
	bounce=0

func toggle_vehicle():
	if combat.action!="":return
	if driving:
		for side in [-1,1]:
			var p=pos+car.basis.x*(Actors.size_of(car).x+.74)*side
			if clear_at(p,0.35) and free_walk(p):
				pos=p
				player.position=p
				player.rotation.y=yaw
				player.pose(motion,0)
				player.visible=true
				seated_player.hide()
				if chassis:chassis.transform=Transform3D.IDENTITY
				engine.stop()
				driving=false
				city.body.leave(side)
				speed=0
				return
		tell("Park a little farther from the wall")
	elif motion.jump_time<0:
		var vehicle=nearest_vehicle()
		if vehicle==null:
			tell("Move closer to a vehicle and press E")
			return
		if city.damage[vehicle].hp<=0 or city.damage[vehicle].engine_dead:return
		city.hijack.eject(vehicle)
		city.damage[vehicle].coast=Vector3.ZERO
		city.impacts.stops.erase(vehicle)
		if city.impacts.test_vehicle==vehicle:city.impacts.test_vehicle=null
		select_vehicle(vehicle)
		parked[car]=true
		if car.has_node("Driver"):car.get_node("Driver").hide()
		seated_player.show()
		speed=0
		pos=car.position
		yaw=car.rotation.y
		driving=true
		combat.cancel()
		if not test:engine.play()
		orbit=0
		player.visible=false
		motion=Motion.new()
		ground=0
	else:tell("Land before entering a vehicle")

const SolidContact=preload("res://sandbox/solid_contact.gd")

func clear_at(p,r):
	return SolidContact.normal(p,r)==Vector3.ZERO

func free_walk(p):
	for npc in combat.targets:
		if not combat.world.hurtboxes.has(npc.get_instance_id()):continue
		var offset=(p-npc.position).slide(Vector3.UP)
		if offset.length()<npc.get_meta("movement_radius")+.2 and offset.length_squared()<(pos-npc.position).slide(Vector3.UP).length_squared():
			if city.pedestrians.has(npc) and not driving and not city.pedestrians[npc].touching:
				city.pedestrians[npc].touching=true
				city.PlayerBumpedNpc.emit({"actor":npc,"impactSpeed":city.contact_speed})
			return false
	for vehicle in fleet:
		if not vehicle.visible:continue
		var local=vehicle.to_local(p)
		var half=Actors.size_of(vehicle)+Vector2(.28,.28)
		if absf(local.x)<half.x and absf(local.z)<half.y:return false
	return clear_at(p,.34)

func car_clear(p,a):
	return vehicle_contact(car,p,a).is_empty()

# Return the actual blocker and the face hit by the swept chassis sample.
func vehicle_contact(vehicle,p,a,traffic_only=false,margin=0.0):
	var dir=Vector3.FORWARD.rotated(Vector3.UP,a)
	var size=Actors.size_of(vehicle)
	var reach=size.y-size.x
	for off in [-reach,0,reach]:
		var point=p+dir*off
		var solid=SolidContact.chassis(point,size.x+margin,traffic_only and city.traffic.has(vehicle))
		if solid:return solid
		if traffic_only or margin>0:continue
		for r in fleet:
			if r==vehicle or not r.visible:continue
			var local=r.to_local(point)
			var bounds=Actors.size_of(r)+Vector2.ONE*(size.x-.06)
			var depth=bounds-Vector2(absf(local.x),absf(local.z))
			if depth.x<=0 or depth.y<=0:continue
			var normal=r.basis.x*signf(local.x) if depth.x<depth.y else r.basis.z*signf(local.z)
			return {"other":r,"point":point-normal*size.x+Vector3.UP*.45,"normal":normal}
	return {}

func move_car(dt,gas,turn,brake):
	var before=car.transform
	var old=speed
	var condition=city.damage[car]
	turn=condition.steering(turn+condition.tire)
	if condition.hp<=0 or not condition.drive_enabled():gas=0
	var limit=city.impacts.top_speed()*condition.speed_factor
	if brake:speed=move_toward(speed,0,23*dt)
	elif gas!=0:speed=move_toward(speed,limit if gas>0 else -minf(9,limit),(16 if gas*speed<0 else 9)*dt)
	else:speed=move_toward(speed,0,(15 if condition.axle_lock else 4.5)*dt)
	var turn_rate=turn*(1.93-absf(speed)*.024)+condition.spin
	var new_yaw=yaw-turn_rate*dt*clampf(speed/4,-1,1)
	var velocity=Vector3.FORWARD.rotated(Vector3.UP,new_yaw)*speed
	var dest=pos+velocity*dt
	var contact=vehicle_contact(car,dest,new_yaw)
	if not contact:
		pos=dest
		yaw=new_yaw
		# A narrow contact band sustains an exactly parallel slide without
		# pushing the chassis into the wall or bouncing on every frame.
		if absf(speed)*3.6>condition.tuning.scrapeTangentKmh:
			var near=vehicle_contact(car,dest,new_yaw,false,.028)
			if near and absf(velocity.dot(near.normal))<.04:
				condition.process_solid(velocity,near.normal,near.point)
	elif contact.other:
		city.crash(car,velocity,contact)
		speed*=-.27
		spring=.52
		crash(absf(old))
		if absf(old)>5:tell("Easy on the paintwork!")
	else:
		var n=contact.normal
		var closing=-velocity.dot(n)
		var tangent=velocity.slide(n)
		if closing>=0:city.crash(car,velocity,contact)
		if tangent.length()>maxf(1.0,absf(closing)*1.35):
			# Cancel the normal component. Gently align the chassis while
			# keeping the outside corner close enough for continuous contact.
			var heading=tangent*signf(speed)
			var aligned=rotate_toward(yaw,atan2(-heading.x,-heading.z),2.2*dt)
			var along=pos+tangent*dt
			if not vehicle_contact(car,along,aligned):
				var inward=minf(maxf(0,closing)*dt,.08)
				if inward>.001:
					var lo=0.0
					var hi=inward
					for j in 4:
						var mid=(lo+hi)*.5
						if vehicle_contact(car,along-n*mid,aligned):hi=mid
						else:lo=mid
					along-=n*lo
				pos=along
				yaw=aligned
				speed=signf(speed)*move_toward(tangent.length(),0,1.4*dt)
			else:speed=0
		else:
			speed*=-.19
			spring=clampf(closing*.044,0,.64)
	car.position=pos
	car.rotation.y=yaw
	if before.origin!=pos:city.impacts.sweep(car,before,dt)
	roll=lerpf(roll,turn*speed*0.004,dt*6)
	lean=lerpf(lean,clampf((speed-old)*0.19,-0.13,0.07),dt*9)
	# Damped chassis spring over the raised pedestrian crossings.
	var lane=absf(pos.z-roundf(pos.z/52)*52) if absf(cos(yaw))>0.7 else absf(pos.x-roundf(pos.x/52)*52)
	var rise=0.073 if absf(lane-9.4)<0.98 else 0.0
	spring+=((rise-bounce)*170-16*spring)*dt
	bounce+=spring*dt
	if chassis:
		chassis.position.y=bounce
		chassis.rotation=Vector3(lean,0,roll)
	wheel_roll=wrapf(wheel_roll-speed*dt/(Actors.KAMRAZ_RADIUS if wheels.size()==4 and car!=city.population.patrol else .322),-PI,PI)
	for i in wheels.size():
		var steer=-turn*0.34 if i<2 else 0.0
		wheels[i].basis=Basis(Vector3.UP,steer)*Basis(Vector3.RIGHT,wheel_roll)

func move_person(dt,gas,turn,sprint):
	var direction=Vector3(turn,0,-gas).normalized().rotated(Vector3.UP,yaw+orbit)
	var step=motion.accelerate(dt,direction,sprint)
	var before=pos
	city.contact_speed=motion.velocity.length()
	if free_walk(pos+Vector3(step.x,0,0)):pos.x+=step.x
	else:motion.velocity.x=0
	if free_walk(pos+Vector3(0,0,step.z)):pos.z+=step.z
	else:motion.velocity.z=0
	var delta=pos-before
	var turn_amount=0.0
	if delta.length_squared()>0.0000001:
		var desired=atan2(-delta.x,-delta.z)
		var error=angle_difference(player.rotation.y,desired)
		var max_turn=5.5 if motion.airborne() else 12.0
		turn_amount=clampf(error*(1-exp(-dt*20)),-max_turn*dt,max_turn*dt)
		player.rotation.y+=turn_amount
	motion.travel(dt,delta.length()/dt,turn_amount/dt)
	if not test and DisplayServer.get_name()!="headless" and (motion.landed or motion.step_event):
		shoes.volume_db=-8 if motion.landed else -23+motion.step_strength*9
		shoes.pitch_scale=0.78 if motion.landed else (0.97 if motion.phase<0.5 else 1.06)
		shoes.play()
	pos.y=motion.height
	# Pavements are raised 15 cm in the four market blocks.
	var curb=minf(26-absf(absf(pos.x)-26),26-absf(absf(pos.z)-26))
	ground=move_toward(ground,0.155*smoothstep(7.0,7.6,curb),dt*2.2)
	player.pose(motion,dt)
	player.position=pos+Vector3.UP*ground

func camera_update(dt):
	look_time-=dt
	if driving and look_time<0 and abs(speed)>1:orbit=lerp_angle(orbit,0,1-exp(-dt*4))
	var focus=pos+Vector3.UP*(1.24 if driving else 1.02+ground-pos.y*0.35)
	if not driving:
		var offset=Vector3.RIGHT.rotated(Vector3.UP,yaw+orbit)*0.58
		if clear_at(focus+offset,0.21):focus+=offset
		focus.y+=0.32
	var ray=Vector3(0,sin(pitch),cos(pitch)).rotated(Vector3.UP,yaw+orbit)
	var length=(7.5 if driving else (3.17 if combat.aiming else 5.05))*zoom
	var distance=0.36
	while distance<length:
		if not clear_at(focus+ray*distance,0.14):break
		distance+=0.14
	cam.position=focus+ray*maxf(0.32,distance-0.16)
	cam.look_at(focus)
	cam.fov=lerpf(cam.fov,65+absf(speed)*0.28,dt*4)

func street_life(dt):
	for i in traffic.size():
		var r=traffic[i]
		if parked.has(r):continue
		var side=1 if i%2 else -1
		var is_car=i>=6
		var x=side*4.36
		if not is_car:x+=(floori(i/2.0)-1)*52
		if not r.has_meta("init"):
			r.position=Vector3(x,0,[-32,14,-18,3,28,-32,16,-32][i])
			r.rotation.y=PI if side>0 else 0
			r.set_meta("init",true)
		if dt<=0:continue
		if not r.visible:continue
		var brain=city.traffic[r]
		if r.position.distance_squared_to(pos)>46*46 and brain.panic<=0 and brain.state=="CRUISE":
			brain.sleep_time+=dt
			if brain.sleep_time<.1:continue
			brain.tick(brain.sleep_time)
		else:brain.tick(dt+brain.sleep_time)
		brain.sleep_time=0
	# Spawn once. The pedestrian tree owns movement during play.
	if dt>0:return
	for i in people.size():
		var npc=people[i]
		var t=elapsed*0.079+i*1.63
		var patrol=Vector3((-1 if i%2 else 1)*(8.58+i%3*0.36),0.16,(26 if i%4<2 else -26)+sin(t)*12.5)
		if not clear_at(patrol,.3):patrol.x=signf(patrol.x)*7.25
		npc.position=patrol
		npc.rotation.y=PI if cos(t)>0 else 0
		Actors.walk(npc,t*58,0.37*abs(cos(t)))

func _physics_process(dt):
	if paused or test or studio:return
	if city.respawn.mode!="":
		if city.respawn.mode=="WASTED" and city.impacts.reactions.active.has(player):
			city.impacts.begin_frame(dt)
			camera_update(dt)
		city.respawn.tick(dt)
		return
	if reel:
		street_life(dt)
		if frames==272 or frames==369:motion.request_jump()
		move_person(dt,1 if frames<346 else 0,0,frames>=243 and frames<339)
		var center=Vector3(pos.x,1.04+pos.y*0.37,pos.z)
		var a=lerpf(-1.08,0.33,smoothstep(169.0,389.0,frames))
		cam.position=center+Vector3(0,0.58,3.34).rotated(Vector3.UP,a)
		cam.look_at(center)
		return
	recover(dt)
	if city.respawn.mode!="":return
	district.update_at(pos)
	elapsed+=dt
	city.impacts.begin_frame(dt)
	notice_time-=dt
	street_life(dt)
	if city.respawn.mode!="":return
	var turn=int(Input.is_key_pressed(KEY_D))-int(Input.is_key_pressed(KEY_A))
	var gas=int(Input.is_key_pressed(KEY_W))-int(Input.is_key_pressed(KEY_S))
	if driving:move_car(dt,gas,turn,Input.is_key_pressed(KEY_SPACE))
	elif not city.body.before_move(dt) and combat.melee.freeze<=0:move_person(dt,gas,turn,Input.is_key_pressed(KEY_SHIFT) and not city.body.exhausted)
	engine.volume_db=-28+abs(speed)*0.48 if driving and city.damage[car].hp>0 else -80
	engine.pitch_scale=0.8+absf(speed)*0.079
	camera_update(dt)
	combat.tick(dt)
	city.tick(dt)
	city.impacts.snapshot()

func _process(_dt):
	if day_reel:
		cycle.hours=fposmod(12.0+frames/15.0,24.0)
		cycle.apply()
	else:
		cycle.tick(not paused and studio==null and not test)
	seated_player.visible=driving
	shadow.visible=not driving
	shadow.position=Vector3(pos.x,0.032+ground,pos.z)
	shadow.scale=Vector3(0.49,1,0.33)*(1.0-pos.y*0.32)
	hud.queue_redraw()
	frames+=1
	if reel:
		if frames==65:studio.mode=2
		if frames==126:studio.mode=3
		if frames==172:
			toggle_studio()
			hud.hide()
			pos=Vector3(-2,0,24)
			car.position=Vector3(2,0,31)
		if frames==411:get_tree().quit()
		return
	if day_reel:
		if frames==360:get_tree().quit()
		return
	if screenshot and frames==140:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(OS.get_executable_path().get_base_dir()+("/face.png" if studio and studio.portrait else ("/character.png" if studio else ("/driving.png" if driving else "/preview.png"))))
		get_tree().quit()

func verify():
	verify_vehicle_entry()
	verify_cycle()
	assert(car.name=="Kamraz" and wheels.size()==4 and traffic.size()==8)
	for compact in [car,traffic[6],traffic[7]]:
		assert(compact.get_meta("compact") and compact.get_node("Body").mesh==car.get_node("Body").mesh)
		for wheel in ["FrontLeft","FrontRight","RearLeft","RearRight"]:
			var node=compact.get_node(wheel)
			assert(absf(node.position.y-Actors.KAMRAZ_RADIUS)<.002)
			assert((node.position.z<0)==wheel.begins_with("Front"))
			assert((node.position.x<0)==wheel.ends_with("Left"))
	for i in traffic.size():
		var vehicle=traffic[i]
		var driver=vehicle.get_node("Driver")
		assert(driver.get_meta("kind")== (4 if i<6 else i-6))
		assert(driver.get_meta("rig").get_bone_pose_rotation(1).x<-.6)
		if i<6:assert(vehicle.get_child(0).scene_file_path=="res://vehicles/auto.glb")
	for i in people.size():
		assert(people[i].get_meta("kind")==Actors.civilian_kind(i) and people[i].get_meta("rig").get_bone_count()==9)
	var start=traffic[6].position
	street_life(.1)
	assert(traffic[6].position.z<start.z and traffic[7].position.z>-32)
	assert(not free_walk(traffic[6].position) and not car_clear(traffic[7].position,0))
	var walker=people[0]
	Actors.walk(walker,PI/2,.32)
	assert(walker.get_meta("rig").get_bone_pose_rotation(1).x<-.1)
	print("PASS: six pedestrian rigs, six elder auto drivers and both car drivers")
	move_car(1.0/60,1,1,false)
	assert(wheels[0].basis!=wheels[2].basis and wheels[2].basis!=Basis.IDENTITY)
	reset()
	print("PASS: Kamraz, front steering, wheel rotation, six rickshaw instances, two traffic cars")
	verify_combat()
	verify_movement()
	street_life(0)
	toggle_vehicle()
	assert(driving)
	for i in 65:move_car(1.0/60,1,0,false)
	assert(speed>8 and pos.z<27)
	assert(driving)
	for i in 45:move_car(1.0/60,0,0,true)
	toggle_vehicle()
	assert(not driving)
	reset()
	motion.request_jump()
	for i in 27:move_person(1.0/60,0,0,false)
	assert(pos.y>0.65)
	for i in 260:move_person(1.0/60,1,0,true)
	assert(pos.y==0 and pos.z<7)
	reset()
	toggle_vehicle()
	assert(driving and pos==car.position)
	assert(not car_clear(Vector3(18,0,23),0))
	toggle_studio()
	studio.face_view(true)
	assert(studio.portrait and studio.models[1].visible and not studio.models[0].visible)
	studio.face_view(false)
	assert(studio.models[0].visible and studio.models[2].visible)
	for mode in 4:
		studio.mode=mode
		for step in 60:
			studio.update_pose(1.0/60)
			assert(studio.models[0].knees[0].global_transform.is_finite())
	assert(studio.camera.current)
	toggle_studio()
	assert(cam.current and hud.visible and driving and sun.light_energy>0.0 and cycle.hours==cycle.START)
	print("PASS: drive, brake, exit, jump, sprint, free roam, collision, portrait mode, four studio poses, camera restore")
	get_tree().quit()














func verify_movement():
	var dt=1.0/60
	reset()
	move_person(dt,1,0,false)
	assert(motion.pace>0 and motion.pace<Motion.WALK)
	for i in 60:move_person(dt,1,0,false)
	assert(absf(motion.pace-Motion.WALK)<0.01)
	for i in 60:move_person(dt,1,0,true)
	assert(absf(motion.pace-Motion.RUN)<0.01)
	motion.request_jump()
	for i in 9:move_person(dt,1,0,true)
	assert(motion.airborne())
	var launch=pos
	motion.request_jump()
	for i in 22:move_person(dt,0,0,false)
	assert(pos.y>0.67 and launch.z-pos.z>2.0)
	for i in 20:move_person(dt,0,0,false)
	assert(pos.y==0 and motion.compress>0)
	for i in 40:move_person(dt,0,0,false)
	assert(pos.y==0 and motion.jump_time<0 and motion.pace==0)
	reset()
	# The parked car blocks travel. No cycling in place against its side.
	for i in 100:move_person(dt,0,1,true)
	var fixed=motion.phase
	for i in 10:move_person(dt,0,1,true)
	assert(motion.phase==fixed and motion.pace==0)
	reset()
	for rate in [30,60,120]:
		var m=Motion.new()
		m.request_jump()
		var peak=0.0
		var landings=0
		for i in rate*2:
			m.accelerate(1.0/rate,Vector3.ZERO,false)
			peak=maxf(peak,m.height)
			if m.landed:landings+=1
		assert(absf(peak-0.69)<0.01 and landings==1)
	print("PASS: acceleration, braking, obstacle stop, launch momentum, landing, double-jump prevention and 30/60/120 Hz jump arc")




func combat_frames(n):
	for i in n:
		var dt=1.0/60
		elapsed+=dt
		street_life(dt)
		if combat.melee.freeze<=0:move_person(dt,0,0,false)
		camera_update(dt)
		combat.tick(dt)
		if combat.equipped():
			var socket=player.bat_hand
			assert(socket.visible and not player.knuckles[1].visible)
			assert(socket.global_position.distance_to(combat.bat.to_global(Vector3.DOWN*combat.Bat.GRIP))<.0001)
			assert(socket.to_global(combat.WRIST).distance_to(player.elbows[1].to_global(Vector3.DOWN*.25))<.0001)
			assert(socket.global_basis.y.dot(combat.bat.global_basis.y)>.9999)
		else:assert(not player.bat_hand.visible)

func verify_combat():
	var c=combat
	if c.bat.has_meta("baseball"):
		assert(c.bat.get_child_count()>0)
	elif not c.bat.has_meta("custom"):
		assert(c.bat.has_meta("bundled"))
		var grip=c.bat.find_child("Handel_Material_0",true,false)
		var blade=c.bat.find_child("Bat_Material_002_0",true,false)
		assert(grip and blade)
		assert(grip.get_active_material(0).albedo_texture and blade.get_active_material(0).albedo_texture)
		var local=c.bat.global_transform.affine_inverse()*grip.global_transform
		var box=local*grip.mesh.get_aabb()
		assert(box.has_point(Vector3.DOWN*c.Bat.GRIP))
		print("PASS: bundled blade, textured handle, hand alignment")
	var npc=c.partner
	var state=c.brain(npc)
	assert(c.slots.size()==6 and c.selected==-1 and c.slots.count("")==5)
	combat_frames(1)
	assert(c.aim_actor==npc)
	c.choose(0)
	c.aiming=true
	combat_frames(1)
	assert(not c.arc_points.is_empty())
	c.choose(-1)
	c.begin("jab")
	combat_frames(36)
	assert(c.hits==0)
	for trial in [["jab",0.79],["swing",1.38],["throw",5.9]]:
		reset()
		state.home.origin=Vector3(-2.42,0,31-trial[1])
		state.reset()
		if trial[0]=="swing":c.choose(0)
		combat_frames(3)
		var initial=c.hits
		c.begin(trial[0])
		combat_frames(60)
		print(trial[0]," hits: ",c.hits-initial)
		assert(c.hits==initial+1)
	combat_frames(240)
	assert(not c.airborne and not c.carrying() and c.selected==-1)
	pos=Vector3(c.bat.position.x,0,c.bat.position.z)
	var key=InputEventKey.new()
	key.keycode=KEY_F
	key.pressed=true
	c.handle(key)
	assert(c.equipped())
	# A car between the release and the target must intercept the bat.
	reset()
	car.position=Vector3(-2.68,0,27.7)
	state.home.origin=Vector3(-2.42,0,24)
	state.reset()
	combat_frames(3)
	var old_hits=c.hits
	c.begin("throw")
	combat_frames(250)
	assert(c.hits==old_hits and not c.airborne and c.bat.position.z>car.position.z)
	reset()
	c.handle(key)
	assert(c.equipped())
	key.keycode=KEY_G
	c.handle(key)
	combat_frames(150)
	assert(c.pickup_range() and not c.equipped())
	key.keycode=KEY_F
	c.handle(key)
	c.choose(3)
	assert(not c.equipped() and c.carrying())
	reset()
	state.home.origin=Vector3(-2.42,0,26.6)
	state.reset()
	print("PASS: empty slots, miss, fist, swing, aim preview, throw, car interception, drop, pickup, fists fallback")







func verify_cycle():
	cycle.hours=23.5
	cycle.advance(180.0)
	assert(cycle.clock_text()=="00:30" and cycle.period()=="NIGHT")
	assert(cycle.light_level==1 and cycle.fixtures.size()>0 and cycle.fixtures.size()<48 and cycle.headlights.size()==12)
	assert(cycle.headlights[0].visible and cycle.fixtures[0].visible)
	cycle.advance(4320)
	assert(cycle.clock_text()=="00:30")
	cycle.hours=12
	cycle.apply()
	assert(not cycle.headlights[0].visible and not cycle.fixtures[0].visible)
	cycle.advance(1080)
	assert(is_equal_approx(cycle.light_level,0.5))
	cycle.hours=cycle.START
	cycle.apply()
	crash(18)
	assert(health==75)
	recover(6.0)
	recover(5.0)
	assert(health==100)
	print("PASS: 3 min/hour, midnight, full day, twilight, lamp switch, health recovery")

func verify_vehicle_entry():
	var key=InputEventKey.new()
	key.keycode=KEY_E
	key.pressed=true
	for vehicle in fleet:
		if not vehicle.visible:continue
		pos=vehicle.position+vehicle.basis.x*(Actors.size_of(vehicle).x+.55)
		player.position=pos
		_input(key)
		assert(driving and car==vehicle and seated_player.visible and not player.visible)
		if vehicle!=fleet[0]:assert(not vehicle.get_node("Driver").visible)
		var start=pos
		move_car(.05,1,0,false)
		assert(pos.distance_to(start)>.001)
		_input(key)
		assert(not driving and not seated_player.visible and player.visible)
		var stop=vehicle.position
		street_life(.1)
		assert(vehicle.position==stop)
	reset()
	assert(parked.is_empty() and car==fleet[0])
	for vehicle in traffic:assert(vehicle.get_node("Driver").visible)
	print("PASS: E enters, drives, exits and parks all nine vehicles and reset restores traffic")

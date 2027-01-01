extends Node3D
signal return_to_lobby
var room
var social
var voice
var look=Vector3i.ZERO
var character=0
const Avatar=preload("res://net/avatar.gd")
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
var traffic=[] # Extra solo vehicles (6 taxis), parked unless driven by the player.
var fleet=[]
var shared_cars=[] # 20 Kamraz cars distributed across the island for any player.
var active_car_id=-1
var _pending_enter_vehicle:Node3D
var _pending_enter_at=0
var parked={}
var seated_player:Node3D
var people=[]
var pos=Vector3.ZERO
var yaw=0.0
var orbit=0.0
var pitch=0.095
var zoom=1.0
var speed=0.0
const DOUBLE_TAP_SEC=0.32
var reverse_gear=false
var reverse_hold=0.0
const REVERSE_HOLD_SEC=0.25
const REVERSE_STOP_MPS=0.14
var kinematic_handbrake_latched=false
var space_tap_time=-10.0
var space_ignore_hold=false
var _prev_car_xform=Transform3D.IDENTITY
var _paused_vels={}
const Motion=preload("res://motion.gd")
var motion=Motion.new()
const RideCtrl=preload("res://ride_ctrl.gd")
var ride=RideCtrl.new()
var ground=0.0
var driving=false
func riding()->bool:return ride.active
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
var jump_fx=AudioStreamPlayer.new()
var walk_pool:AudioStreamRandomizer
var run_pool:AudioStreamRandomizer
var jump_pool:AudioStreamRandomizer
var land_pool:AudioStreamRandomizer
var grass_walk_pool:AudioStreamRandomizer
var grass_run_pool:AudioStreamRandomizer
var grass_jump_pool:AudioStreamRandomizer
var grass_land_pool:AudioStreamRandomizer
var water_walk_pool:AudioStreamRandomizer
var water_run_pool:AudioStreamRandomizer
var water_jump_pool:AudioStreamRandomizer
var water_land_pool:AudioStreamRandomizer
var _ground_img:Image
var engine=AudioStreamPlayer.new()
var engine_start_fx=AudioStreamPlayer.new()
var door_fx=AudioStreamPlayer.new()
var horn=AudioStreamPlayer.new()
var car_enter_stream:AudioStream
var car_exit_stream:AudioStream
var car_latch_stream:AudioStream
var car_slam_stream:AudioStream
var engine_start_stream:AudioStream
var engine_ramp=1.0
var engine_pitch_cur=0.8
const CarEntry=preload("res://car_entry.gd")
var car_entry=CarEntry.new()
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
const IslandLayout=preload("res://island/layout.gd")
const IslandTerrain=preload("res://island/terrain.gd")
var water_depth=0.0
var water_bob=0.0
var ripple_timer=0.0
var ripple_pool=[]
const Rest=preload("res://rest.gd")
const Gestures=preload("res://net/gestures.gd")
const EMOTE_NAMES=["Wave","Namaste","Dance","Clap","Laugh","Sit"]
const EMOTE_MS=[2550,2800,7100,3250,2600,0]
var solo_action={}
var default_table_posture=1
var default_bench_posture=1
var default_seat_posture=1
const SETTINGS_PATH="user://settings.cfg"
var rest_focus=0.0
var solo_menu=false
var solo_idle=Motion.new()

var studio:Node3D
var hangouts=preload("res://net/hangouts.gd").new()
var city=preload("res://sandbox/world_event_bus.gd").new()
var combat=preload("res://combat.gd").new()
var world_manager

func cafe_staff():
	if district and district.builder and district.builder.cafe:
		return district.builder.cafe.staff_mgr
	return null

# Standalone scenes and capture tools keep synchronous setup. Interactive
# sessions enter the tree with processing disabled until setup completes.
var staged=false

func _ready():
	if not staged:setup()

func setup(loading=null):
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
	cam.near=0.15
	cam.far=2400.0
	add_child(sun)
	sun.rotation_degrees=Vector3(-33,-39,0)
	sun.light_color=Color("ffdeac")
	sun.light_energy=0.78
	sun.directional_shadow_max_distance=28
	sun.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.shadow_opacity=0.76
	set_quality(1)
	add_child(district)
	if loading:await loading.stage(3.,"Preparing the coastline")
	await district.setup(self,loading)
	if loading:await loading.stage(75.,"Preparing your character")
	player=preload("res://hero.gd").new(character)
	add_child(player)
	car=Actors.car(self)
	car.set_meta("car_id",0)
	chassis=car.get_node("Body")
	seated_player=Actors.player_driver(chassis,character)
	if look!=Vector3i.ZERO:
		Avatar.apply(player,look)
		Avatar.apply(seated_player,look)
	shadow=shade(self,0.49,0.33)
	shade(car,1.22,2.25)
	if loading:await loading.stage(81.,"Preparing vehicles")
	setup_fleet()
	if room:
		if not room.car_claim_result.is_connected(_on_car_claim_result):
			room.car_claim_result.connect(_on_car_claim_result)
		if not room.car_state_changed.is_connected(_on_car_state_changed):
			room.car_state_changed.connect(_on_car_state_changed)
	if loading:await loading.stage(84.,"Preparing island lighting")
	cycle.setup(self)
	add_child(combat)
	combat.setup(self)
	add_child(city)
	add_child(engine)
	add_child(engine_start_fx)
	add_child(door_fx)
	add_child(horn)
	add_child(shoes)
	add_child(jump_fx)
	if loading:await loading.stage(86.,"Preparing sound")
	var g_tex:Texture2D=preload("res://island/terrain_weights.png")
	_ground_img=g_tex.get_image()
	if _ground_img and _ground_img.is_compressed():_ground_img.decompress()
	if _ground_img and _ground_img.get_width()>512:_ground_img.resize(512,512,Image.INTERPOLATE_NEAREST)
	walk_pool=load_foley_pool("walk",8,1.035,0.8)
	load_table_posture()
	run_pool=load_foley_pool("run",6,1.04,0.9)
	jump_pool=load_foley_pool("jump",2,1.04,0.5)
	land_pool=load_foley_pool("land",3,1.04,0.6)
	grass_walk_pool=load_foley_pool("grass_walk",8,1.04,0.8)
	grass_run_pool=load_foley_pool("grass_run",6,1.045,0.9)
	grass_jump_pool=load_foley_pool("grass_jump",2,1.04,0.5)
	grass_land_pool=load_foley_pool("grass_land",3,1.04,0.6)
	water_walk_pool=load_foley_pool("water_walk",8,1.05,0.9)
	water_run_pool=load_foley_pool("water_run",6,1.05,0.9)
	water_jump_pool=load_foley_pool("water_jump",2,1.05,0.6)
	water_land_pool=load_foley_pool("water_land",3,1.04,0.6)
	shoes.stream=walk_pool if walk_pool.streams_count>0 else footfall()
	if ResourceLoader.exists("res://audio/vehicle/engine_loop.wav"):
		var eng_s=load("res://audio/vehicle/engine_loop.wav")
		if eng_s is AudioStreamWAV:
			eng_s=eng_s.duplicate()
			eng_s.loop_mode=AudioStreamWAV.LOOP_FORWARD
			eng_s.loop_begin=0
			if eng_s.loop_end<=0 and eng_s.mix_rate>0:
				eng_s.loop_end=int(round(eng_s.get_length()*eng_s.mix_rate))
		engine.stream=eng_s if eng_s else tone(false)
	else:
		engine.stream=tone(false)
	if ResourceLoader.exists("res://audio/vehicle/car_start.wav"):
		engine_start_stream=load("res://audio/vehicle/car_start.wav")
	if ResourceLoader.exists("res://audio/vehicle/car_enter.wav"):
		car_enter_stream=load("res://audio/vehicle/car_enter.wav")
	if ResourceLoader.exists("res://audio/vehicle/car_exit.wav"):
		car_exit_stream=load("res://audio/vehicle/car_exit.wav")
	if ResourceLoader.exists("res://audio/vehicle/car_latch.wav"):
		car_latch_stream=load("res://audio/vehicle/car_latch.wav")
	if ResourceLoader.exists("res://audio/vehicle/car_slam.wav"):
		car_slam_stream=load("res://audio/vehicle/car_slam.wav")
	if ResourceLoader.exists("res://audio/vehicle/car_horn.wav"):
		horn.stream=load("res://audio/vehicle/car_horn.wav")
		horn.volume_db=-5.5
	else:
		horn.stream=tone(true)
	if not has_node("Walkways"):
		var region=NavigationRegion3D.new()
		region.name="Walkways"
		region.navigation_mesh=preload("res://navigation/walkways.res")
		add_child(region)
	if loading:await loading.stage(89.,"Setting up physics")
	city.setup(self)
	district.setup_manager(self)
	world_manager=district.world_manager
	hud.game=self
	add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	engine.volume_db=-32
	if loading:
		await loading.stage(97.,"Finding your starting point")
		if room and not room.running:return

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
	if loading and DisplayServer.get_name()!="headless" and not test and not screenshot:
		await loading.stage(98.,"Warming up graphics")
		await _prewarm_shaders()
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
	if test:verify.call_deferred()

var _shade_mesh:CylinderMesh

func _prewarm_shaders():
	var saved_pos=cam.global_position
	var saved_basis=cam.global_basis
	var saved_fov=cam.fov
	cam.fov=75.0
	for shot in [
		[Vector3(-130,6,-145),Vector3(-165,1,-185)],
		[Vector3(120,8,-120),Vector3(145,6,-175)],
		[Vector3(128,6,36),Vector3(172,4,36)],
	]:
		cam.global_position=shot[0]
		cam.look_at(shot[1],Vector3.UP)
		await get_tree().process_frame
	cam.global_position=saved_pos
	cam.global_basis=saved_basis
	cam.fov=saved_fov

func shade(parent,w,d):
	if _shade_mesh==null:
		_shade_mesh=CylinderMesh.new()
		_shade_mesh.height=0.003
		_shade_mesh.top_radius=1
		_shade_mesh.bottom_radius=1
		var m=StandardMaterial3D.new()
		m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color=Color(0.09,0.047,0.14,0.45)
		_shade_mesh.material=m
	var blob=MeshInstance3D.new()
	blob.mesh=_shade_mesh
	blob.scale=Vector3(w,1,d)
	blob.position.y=0.032
	blob.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(blob)
	return blob

func load_foley_pool(prefix:String,count:int,pitch_var:float,vol_var:float)->AudioStreamRandomizer:
	var pool=AudioStreamRandomizer.new()
	pool.playback_mode=AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
	pool.random_pitch=pitch_var
	pool.random_volume_offset_db=vol_var
	for i in range(1,count+1):
		var path="res://audio/character/%s_%02d.wav"%[prefix,i]
		if ResourceLoader.exists(path):
			var stream=load(path)
			if stream:pool.add_stream(-1,stream)
	return pool

func _road_union_sdf(p:Vector2)->float:
	var pr=p.length()
	var r_mid=(IslandLayout.RING_IN+IslandLayout.RING_OUT)*0.5
	var r_hw=(IslandLayout.RING_OUT-IslandLayout.RING_IN)*0.5
	var d_ring=absf(pr-r_mid)-r_hw
	var d_segs=999.0
	for r in IslandLayout.ROADS:
		var ab:Vector2=r[1]-r[0]
		var t=clampf((p-r[0]).dot(ab)/ab.length_squared(),0.0,1.0)
		var dr=p.distance_to(r[0]+ab*t)-r[2]
		if dr<d_segs:d_segs=dr
	var h=clampf(0.5+0.5*(d_segs-d_ring)/1.5,0.0,1.0)
	return lerpf(d_segs,d_ring,h)-1.5*h*(1.0-h)

func is_grass_at(p:Vector3)->bool:
	if water_depth>0.08 or _ground_img==null:return false
	if ground>preload("res://island/terrain.gd").height(Vector2(p.x,p.z))+.1:return false
	var p2=Vector2(p.x,p.z)
	if IslandLayout.island_sdf(p2)>-14.0 or IslandLayout.water_depth(p2)>0.08:return false
	if _road_union_sdf(p2)<3.4:return false
	var w=_ground_img.get_width()
	var h=_ground_img.get_height()
	var px=clampi(int((p.x/IslandLayout.MAP_SPAN+0.5)*w),0,w-1)
	var py=clampi(int((p.z/IslandLayout.MAP_SPAN+0.5)*h),0,h-1)
	var c=_ground_img.get_pixel(px,py)
	return c.r>.5

# Fallback synthesized footstep if character WAV assets are absent.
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
	solo_action={}
	solo_menu=false
	rest_focus=0.0
	combat.reset_player()
	engine.stop()
	engine_start_fx.stop()
	door_fx.stop()
	shoes.stop()
	jump_fx.stop()
	car_entry.cancel(self)
	engine_ramp=1.0
	engine_pitch_cur=0.8
	driving=false
	reverse_gear=false
	reverse_hold=0.0
	kinematic_handbrake_latched=false
	space_tap_time=-10.0
	space_ignore_hold=false
	_paused_vels.clear()
	_pending_enter_vehicle=null
	_pending_enter_at=0
	if room and active_car_id>=0:
		var prev_v=shared_cars[active_car_id] if active_car_id<shared_cars.size() else car
		if is_instance_valid(prev_v):room.release_car(active_car_id,prev_v.position,prev_v.rotation.y)
	active_car_id=-1
	parked.clear()
	reset_fleet()
	select_vehicle(fleet[0])
	seated_player.hide()
	pos=IslandLayout.Nova.START if IslandLayout.Nova.start_here and not room else Vector3(0,0,22.0)
	if IslandLayout.Cafe.start_here and not room:pos=IslandLayout.Cafe.START
	ground=0.0
	if room:
		var spawn=room.State.initial(room.members[room.me])
		pos=Vector3(spawn[2],0,spawn[4])
		room.apply_all_vehicles()
	_prev_car_xform=car.transform
	city.reset()
	if world_manager:world_manager.on_reset()
	district.update_at(pos,true)
	wheel_roll=0
	player.position=pos
	player.visible=true
	player.rotation=Vector3.ZERO
	yaw=0 if not room else atan2(pos.x,pos.z)
	if IslandLayout.Nova.start_here and not room:
		yaw=-PI/2.
		player.rotation.y=yaw
	if IslandLayout.Cafe.start_here and not room:
		yaw=IslandLayout.Cafe.YAW
		player.rotation.y=yaw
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
	sun.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if q==2 else DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance=[18.0,28.0,34.0][q]
	get_viewport().msaa_3d=Viewport.MSAA_2X if q==2 else Viewport.MSAA_DISABLED
	get_viewport().mesh_lod_threshold=[4.0,2.6,2.0][q]
	get_viewport().scaling_3d_scale=[0.67,0.85,1.0][q]
	cycle.apply_quality(q)

func pause_game(flag):
	if paused==flag:return
	paused=flag
	if flag:
		_paused_vels.clear()
		for vehicle in fleet:
			if vehicle is RigidBody3D:
				_paused_vels[vehicle]=[vehicle.linear_velocity,vehicle.angular_velocity]
				vehicle.freeze=true
	else:
		for vehicle in fleet:
			if vehicle is RigidBody3D and vehicle.is_visible_in_tree():
				var cid=int(vehicle.get_meta("car_id",-1))
				if room and cid>=0 and room.vehicle_busy(cid):continue
				vehicle.freeze=false
				if _paused_vels.has(vehicle):
					vehicle.linear_velocity=_paused_vels[vehicle][0]
					vehicle.angular_velocity=_paused_vels[vehicle][1]
		_paused_vels.clear()
	if flag and voice:voice.toggle(false)
	if flag and social:
		social.menu=false
		social.submit("")
	combat.aiming=false
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE if flag else Input.MOUSE_MODE_CAPTURED
	engine.stream_paused=paused
	engine_start_fx.stream_paused=paused
	door_fx.stream_paused=paused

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
		engine_start_fx.stream_paused=false
		door_fx.stream_paused=false
	else:
		car_entry.cancel(self)
		sun.rotation_degrees=Vector3(-33,-39,0)
		sun.light_color=Color("ffdeac")
		studio=preload("res://fitting.gd").new()
		add_child(studio)
		if look!=Vector3i.ZERO:
			for model in studio.models:Avatar.apply(model,look)
		hud.hide()
		engine.stream_paused=true
		engine_start_fx.stream_paused=true
		door_fx.stream_paused=true

func _input(e):
	if e is InputEventKey and e.pressed and not e.echo and e.keycode==KEY_F1 and not studio and not paused and not (social and social.field.visible):
		hud.toggle_guide()
		return
	if voice and not studio and not paused and city.respawn.mode=="" and voice.handle(e):return
	if social and not studio and not paused and city.respawn.mode=="" and social.handle(e):return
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
	if not paused and not driving and not riding() and not city.body.down and not solo_menu and not solo_action and not (social and social.busy()):combat.handle(e)
	if e is InputEventKey and not e.pressed and (e.keycode==KEY_SPACE or e.physical_keycode==KEY_SPACE):
		space_ignore_hold=false
	if e is InputEventKey and e.pressed and not e.echo:
		if not paused and Rest.active(solo_action):
			var seat=hangouts.get_seat(solo_action.index) if solo_action.kind=="seat" else null
			var plist=Rest.postures_for(seat)
			if not plist.is_empty() and not solo_action.end:
				if e.keycode==KEY_P:
					var next_p=(int(solo_action.get("posture",0))+1)%plist.size()
					Rest.set_posture(solo_action,next_p,Time.get_ticks_msec(),seat)
					tell("Posture: "+plist[next_p])
					return
				if e.keycode in [KEY_1,KEY_2,KEY_3,KEY_4]:
					var pick_p=e.keycode-KEY_1
					if pick_p<plist.size() and Rest.set_posture(solo_action,pick_p,Time.get_ticks_msec(),seat):
						tell("Posture: "+plist[pick_p])
					return
				if e.keycode==KEY_F:
					var cur_p=int(solo_action.get("posture",0))
					save_seat_posture(seat,cur_p)
					tell("Default posture saved: "+plist[clampi(cur_p,0,plist.size()-1)])
					return
				if e.keycode==KEY_O and seat and seat.get("cafe",false):
					var cs=cafe_staff()
					if cs:cs.request_table_service(self,solo_action.index)
					return
			if e.keycode in [KEY_E,KEY_C,KEY_L,KEY_SPACE,KEY_Z,KEY_B,KEY_W,KEY_A,KEY_S,KEY_D]:
				if e.keycode==KEY_L and solo_action.kind=="emote" and not solo_action.has("lie") and not solo_action.end:
					if ground_clear(true):Rest.recline(solo_action,Time.get_ticks_msec())
				else:Rest.rise(solo_action,Time.get_ticks_msec())
				return
		match e.keycode:
			KEY_ESCAPE:pause_game(not paused)
			KEY_Q:
				if paused:
					if return_to_lobby.get_connections().size():return_to_lobby.emit()
					else:get_tree().quit()
			KEY_M:
				sound=not sound
				AudioServer.set_bus_mute(0,not sound)
			KEY_F6:
				if not paused:cycle.advance(city.cfg.clockSeconds)
			KEY_F2:set_quality((quality+1)%3)
			KEY_F7:
				if world_manager:world_manager.debug_visible=not world_manager.debug_visible
			KEY_F11:
				get_window().mode=Window.MODE_FULLSCREEN if get_window().mode==Window.MODE_WINDOWED else Window.MODE_WINDOWED
			KEY_T:
				if paused:return
				if riding():ride.stop(self,true)
				stop_solo_emote()
				if room:
					room.request_spawn()
					return
				reset()
				tell("Back at Spawn Plaza")
			KEY_V:
				if not paused and riding():ride.toggle_camera(self)
			KEY_E:
				if riding():ride.stop(self)
				elif solo_action:
					stop_solo_emote()
				elif not paused and not city.body.down and not city.stall.interact(city) and not (cafe_staff() and cafe_staff().interact_counter(self)):toggle_vehicle()
			KEY_Z:
				if not social and not paused and not driving and not riding() and not city.body.down:
					if solo_action.get("kind","")=="emote" and solo_action.get("index",-1)==2:stop_solo_emote()
					else:start_solo_emote("emote",2)
			KEY_C,KEY_L:
				if not social and not paused and not driving and not riding() and not city.body.down:
					if e.keycode==KEY_L:start_solo_emote("emote",5)
					else:try_solo_sit()
			KEY_P:
				if not social and not paused and not driving and not riding() and not solo_action and not city.body.down:
					var near_seat=hangouts.get_seat(hangouts.nearest(player.position))
					var plist=Rest.postures_for(near_seat)
					if not plist.is_empty():
						var cur_def=default_posture_for(near_seat)
						var nxt=(cur_def+1)%plist.size()
						save_seat_posture(near_seat,nxt)
						tell("Default posture: "+plist[nxt])
			KEY_B:
				if not social and not paused and not driving and not riding() and not city.body.down:
					solo_menu=not solo_menu
			KEY_1,KEY_2,KEY_3,KEY_4,KEY_5,KEY_6:
				if solo_menu and not social and not paused and not driving and not riding():
					solo_menu=false
					start_solo_emote("emote",e.keycode-KEY_1)
			KEY_H:
				if driving and not paused:horn.play()
			KEY_SPACE:
				if riding():return
				if solo_action:stop_solo_emote()
				if driving and not paused:
					var now=Time.get_ticks_usec()/1000000.0
					if space_tap_time>=0.0 and now-space_tap_time<=DOUBLE_TAP_SEC:
						var next_latched=not is_handbrake_latched()
						set_handbrake_latched(next_latched)
						space_ignore_hold=not next_latched
						space_tap_time=-10.0
						tell("Handbrake pulled" if next_latched else "Handbrake released")
					else:
						space_tap_time=now
				elif not driving and not paused and not city.body.down:motion.request_jump()
	if paused:return
	if ride.handle_input(e):return
	if e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT and solo_menu and not social:
		var mx=hud.size.x*.5-208
		for i in EMOTE_NAMES.size():
			var r=Rect2(mx+20+(i%2)*192,176+floori(i*.5)*48,181,40)
			if r.has_point(e.position):
				solo_menu=false
				start_solo_emote("emote",i)
				return
		solo_menu=false
		return
	if e is InputEventMouseMotion:
		orbit=wrapf(orbit-e.relative.x*0.003,-PI,PI)
		pitch=clampf(pitch+e.relative.y*0.0025,-0.06,0.86)
		look_time=1.28
	if e is InputEventMouseButton and e.pressed:
		if e.button_index==MOUSE_BUTTON_WHEEL_DOWN:zoom=minf(1.55,zoom+0.11)
		if e.button_index==MOUSE_BUTTON_WHEEL_UP:zoom=maxf(0.63,zoom-0.11)

func nearest_vehicle(include_busy=false):
	var best=null
	var distance=2.4
	for vehicle in fleet:
		if not vehicle.visible:continue
		if not include_busy and room and room.vehicle_busy(int(vehicle.get_meta("car_id",-1))):continue
		var local=vehicle.to_local(pos)
		var gap=Vector2(absf(local.x),absf(local.z))-Actors.size_of(vehicle)
		var d=gap.max(Vector2.ZERO).length()
		if d<distance:
			distance=d
			best=vehicle
	return best

func _on_car_claim_result(car_id:int,ok:bool,reason:String):
	var vehicle=_pending_enter_vehicle
	_pending_enter_vehicle=null
	_pending_enter_at=0
	if not ok:
		tell(reason if not reason.is_empty() else "Someone is already driving this Kamraz")
		return
	if vehicle==null or not is_instance_valid(vehicle) or int(vehicle.get_meta("car_id",-1))!=car_id:
		if room:room.release_car(car_id,Vector3.ZERO,0.0)
		return
	if driving or car_entry.active or combat.action!="" or paused or city.body.down or motion.jump_time>=0:
		if room:room.release_car(car_id,vehicle.position,vehicle.rotation.y)
		return
	_begin_enter_vehicle(vehicle)

func _on_car_state_changed(car_id:int,state:Dictionary):
	if car_id<0 or car_id>=shared_cars.size():return
	var v=shared_cars[car_id]
	if not is_instance_valid(v):return
	if int(state.driver)==0:
		if active_car_id==car_id and (driving or car_entry.active):return
		var pose=Transform3D(Basis(Vector3.UP,float(state.yaw)),Vector3(float(state.x),0.0,float(state.z)))
		if v is RigidBody3D:
			v.teleport(pose)
			v.park()
		else:
			v.transform=pose
		parked[v]=true
	elif room and int(state.driver)!=room.me:
		parked.erase(v)

func on_vehicle_exited(v:Node3D):
	if not is_instance_valid(v):return
	parked[v]=true
	var cid=int(v.get_meta("car_id",-1))
	if room and cid>=0:
		room.release_car(cid,v.position,v.rotation.y)
	if active_car_id==cid:active_car_id=-1

func _exit_tree():
	if room:
		if room.car_claim_result.is_connected(_on_car_claim_result):
			room.car_claim_result.disconnect(_on_car_claim_result)
		if room.car_state_changed.is_connected(_on_car_state_changed):
			room.car_state_changed.disconnect(_on_car_state_changed)

func _begin_enter_vehicle(vehicle:Node3D):
	var cid=int(vehicle.get_meta("car_id",-1))
	if not test and DisplayServer.get_name()!="headless" and CarEntry.find_door(vehicle)!=null:
		if car_entry.start_enter(self,vehicle):
			active_car_id=cid
		elif room and cid>=0:
			room.release_car(cid,vehicle.position,vehicle.rotation.y)
		return
	city.hijack.eject(vehicle)
	city.damage[vehicle].coast=Vector3.ZERO
	city.impacts.stops.erase(vehicle)
	if city.impacts.test_vehicle==vehicle:city.impacts.test_vehicle=null
	select_vehicle(vehicle)
	active_car_id=cid
	parked[car]=true
	if car.has_node("Driver"):car.get_node("Driver").hide()
	seated_player.show()
	reverse_gear=false
	reverse_hold=0.0
	space_ignore_hold=false
	space_tap_time=-10.0
	if car is RigidBody3D:
		car.controls(0.0,0.0,car.handbrake_latched,false)
		speed=car.forward_speed()
	else:
		kinematic_handbrake_latched=false
		speed=0
	_prev_car_xform=car.transform
	pos=car.position
	yaw=car.rotation.y
	driving=true
	combat.cancel()
	engine_ramp=0.0
	engine_pitch_cur=0.76
	if not test and DisplayServer.get_name()!="headless":
		if car_enter_stream:
			door_fx.stream=car_enter_stream
			door_fx.volume_db=-8.5
			door_fx.pitch_scale=randf_range(0.97,1.03)
			door_fx.play()
		start_engine_audio()
	elif not test:engine.play()
	orbit=0
	player.visible=false
	motion=Motion.new()
	ground=0

func select_vehicle(vehicle):
	if world_manager:world_manager.wake_entity(vehicle)
	car=vehicle
	chassis=car.get_node_or_null("Body")
	wheels.clear()
	if chassis and car.has_node("FrontLeft"):
		for wheel_name in ["FrontLeft","FrontRight","RearLeft","RearRight"]:
			wheels.append(car.get_node(wheel_name))
	var seat=chassis if chassis else car
	if seated_player.get_parent()!=seat:seated_player.reparent(seat,false)
	Actors.seat_pose(seated_player,vehicle==city.population.patrol,vehicle.get_meta("taxi",false))
	wheel_roll=0
	lean=0
	roll=0
	spring=0
	bounce=0

func is_handbrake_latched():
	if car and car is RigidBody3D:return car.handbrake_latched
	return kinematic_handbrake_latched

func set_handbrake_latched(value):
	if car and car is RigidBody3D:car.handbrake_latched=value
	else:kinematic_handbrake_latched=value

func play_door_sfx(kind:String):
	if test or DisplayServer.get_name()=="headless":return
	var stream:AudioStream=car_latch_stream if kind=="latch" else car_slam_stream
	if stream==null:return
	door_fx.stream=stream
	door_fx.volume_db=-7.5 if kind=="slam" else -9.0
	door_fx.pitch_scale=randf_range(0.97,1.03)
	door_fx.play()

func start_engine_audio():
	engine_ramp=0.0
	engine_pitch_cur=0.76
	if not test and DisplayServer.get_name()!="headless" and engine_start_stream:
		engine_start_fx.stream=engine_start_stream
		engine_start_fx.volume_db=-10.5
		engine_start_fx.pitch_scale=randf_range(0.98,1.02)
		engine_start_fx.play()
	if not test:engine.play()

func play_footstep(m):
	if test or DisplayServer.get_name()=="headless":return
	var in_water=water_depth>0.08
	var on_grass=not in_water and is_grass_at(pos)
	var jp=water_jump_pool if in_water and water_jump_pool and water_jump_pool.streams_count>0 else (grass_jump_pool if on_grass and grass_jump_pool and grass_jump_pool.streams_count>0 else jump_pool)
	var lp=water_land_pool if in_water and water_land_pool and water_land_pool.streams_count>0 else (grass_land_pool if on_grass and grass_land_pool and grass_land_pool.streams_count>0 else land_pool)
	var wp=water_walk_pool if in_water and water_walk_pool and water_walk_pool.streams_count>0 else (grass_walk_pool if on_grass and grass_walk_pool and grass_walk_pool.streams_count>0 else walk_pool)
	var rp=water_run_pool if in_water and water_run_pool and water_run_pool.streams_count>0 else (grass_run_pool if on_grass and grass_run_pool and grass_run_pool.streams_count>0 else run_pool)
	if m.jumped and jp and jp.streams_count>0:
		jump_fx.stream=jp
		jump_fx.volume_db=-10.5
		jump_fx.pitch_scale=lerpf(0.98,1.06,clampf(m.launch_speed/Motion.RUN,0.0,1.0))
		jump_fx.play()
	elif m.landed:
		var use_land=lp and lp.streams_count>0
		var spd_t=clampf(m.launch_speed/Motion.RUN,0.0,1.0)
		if use_land:
			jump_fx.stream=lp
			jump_fx.volume_db=lerpf(-7.5,-4.5,spd_t)
			jump_fx.pitch_scale=1.0
			jump_fx.play()
		else:
			shoes.volume_db=-8
			shoes.pitch_scale=0.78
			shoes.play()
	elif m.step_event:
		var run_t=m.run_blend()
		var use_run=run_t>=0.45 and rp and rp.streams_count>0
		var use_walk=wp and wp.streams_count>0
		if use_run:
			shoes.stream=rp
			shoes.volume_db=lerpf(-11.0,-7.5,run_t)
			shoes.pitch_scale=0.98 if m.phase<0.5 else 1.04
		elif use_walk:
			shoes.stream=wp
			shoes.volume_db=lerpf(-13.5,-10.0,m.step_strength)
			shoes.pitch_scale=0.97 if m.phase<0.5 else 1.03
		else:
			shoes.volume_db=-23+m.step_strength*9
			shoes.pitch_scale=0.97 if m.phase<0.5 else 1.06
		shoes.play()

func toggle_vehicle():
	if combat.action!="":return
	if car_entry.active:
		if car_entry.phase=="walk":
			car_entry.cancel(self)
		return
	if driving:
		if not test and DisplayServer.get_name()!="headless" and CarEntry.find_door(car)!=null:
			if car_entry.start_exit(self):return
		for side in [-1,1]:
			var p=pos+car.basis.x*(Actors.size_of(car).x+.74)*side
			p.y=0.0
			if clear_at(p,0.35) and free_walk(p):
				pos=p
				ground=combat.floor_y(p)
				player.position=p+Vector3.UP*ground
				player.rotation.y=yaw
				player.pose(motion,0)
				player.visible=true
				seated_player.hide()
				reverse_gear=false
				space_ignore_hold=false
				space_tap_time=-10.0
				if car is RigidBody3D:
					car.park()
				elif chassis:
					chassis.transform=Transform3D.IDENTITY
				engine.stop()
				engine_start_fx.stop()
				if not test and DisplayServer.get_name()!="headless" and car_exit_stream:
					door_fx.stream=car_exit_stream
					door_fx.volume_db=-8.5
					door_fx.pitch_scale=randf_range(0.97,1.03)
					door_fx.play()
				driving=false
				city.body.leave(side)
				on_vehicle_exited(car)
				speed=0
				return
		tell("Park a little farther from the wall")
	elif motion.jump_time<0:
		if _pending_enter_vehicle!=null and Time.get_ticks_msec()-_pending_enter_at<1500:return
		var vehicle=nearest_vehicle()
		if vehicle==null:
			var busy_v=nearest_vehicle(true)
			if busy_v!=null and room and room.vehicle_busy(int(busy_v.get_meta("car_id",-1))):
				tell("Someone is already driving this Kamraz")
			else:
				tell("Move closer to a Kamraz and press E" if room else "Move closer to a vehicle and press E")
			return
		if city.damage[vehicle].hp<=0 or city.damage[vehicle].engine_dead:return
		var cid=int(vehicle.get_meta("car_id",-1))
		if room and cid>=0:
			_pending_enter_vehicle=vehicle
			_pending_enter_at=Time.get_ticks_msec()
			room.request_car_claim(cid)
			return
		_begin_enter_vehicle(vehicle)
	else:tell("Land before entering a vehicle")

const SolidContact=preload("res://sandbox/solid_contact.gd")

func clear_at(p,r,use_height=false):
	return SolidContact.normal(p,r,false,false,use_height)==Vector3.ZERO

func free_walk(p):
	var from_y=combat.floor_y(pos) if driving else ground
	var next_y=combat.floor_y(Vector3(p.x,from_y,p.z))
	if absf(next_y-from_y)>0.90:return false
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
	var cs=cafe_staff()
	if cs and cs.blocks_player(Vector3(p.x,next_y,p.z),.34):return false
	return clear_at(Vector3(p.x,next_y,p.z),.34,next_y>0.25)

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

func step_drive_input(dt:float,w_down:bool,s_down:bool,handbrake_active:bool)->Array:
	var cur_spd=car.forward_speed() if car is RigidBody3D else speed
	if handbrake_active:
		reverse_hold=0.0
		if cur_spd>=-REVERSE_STOP_MPS:reverse_gear=false
		return [0,s_down]
	if w_down:
		reverse_hold=0.0
		reverse_gear=false
		return [1,false]
	if s_down:
		if cur_spd>REVERSE_STOP_MPS:
			reverse_hold=0.0
			reverse_gear=false
			return [0,true]
		if reverse_gear:
			return [-1,false]
		reverse_hold+=dt
		if reverse_hold>=REVERSE_HOLD_SEC-0.0001:
			reverse_gear=true
			return [-1,false]
		return [0,true]
	reverse_hold=0.0
	if cur_spd>=-REVERSE_STOP_MPS:reverse_gear=false
	return [0,false]

func move_car(dt,gas,turn,brake,service_brake=false):
	if car is RigidBody3D:
		car.controls(gas,turn,brake,service_brake)
		pos=car.position
		yaw=car.rotation.y
		speed=car.forward_speed()
		var p2=Vector2(pos.x,pos.z)
		if IslandLayout.in_pool(p2) and absf(speed)>0.8:
			ripple_timer-=dt
			if ripple_timer<=0.0 and not test and DisplayServer.get_name()!="headless":
				ripple_timer=0.22
				spawn_water_ripple(Vector3(pos.x,0.12,pos.z),1.6)
		update_water_ripples(dt)
		return
	var before=car.transform
	var old=speed
	var condition=city.damage[car]
	var car_wdepth=IslandLayout.water_depth(Vector2(pos.x,pos.z))
	turn=condition.steering(turn+condition.tire)
	if car_wdepth>0.2:turn*=0.72 # heavier steering in water
	if condition.hp<=0 or not condition.drive_enabled():gas=0
	var limit=city.impacts.top_speed()*condition.speed_factor
	if car_wdepth>0.2:limit=minf(limit,6.0 if car_wdepth>0.7 else 9.0) # hydrodynamic drag limit
	if brake:speed=move_toward(speed,0,23*dt)
	elif gas!=0:speed=move_toward(speed,limit if gas>0 else -minf(9,limit),(16 if gas*speed<0 else 9)*dt)
	else:speed=move_toward(speed,0,(15 if condition.axle_lock else (11.5 if car_wdepth>0.2 else 4.5))*dt)
	if car_wdepth>0.25 and absf(speed)>0.8:
		speed=move_toward(speed,0,car_wdepth*3.2*dt)
		ripple_timer-=dt
		if ripple_timer<=0.0 and not test and DisplayServer.get_name()!="headless":
			ripple_timer=0.22
			spawn_water_ripple(Vector3(pos.x,0.12,pos.z),1.6)
	update_water_ripples(dt)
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
			var near=vehicle_contact(car,dest,new_yaw,false,.045)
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
	pos.y=combat.floor_y(Vector3(pos.x,0.,pos.z))
	car.position=pos
	car.rotation.y=yaw
	if before.origin!=pos:city.impacts.sweep(car,before,dt)
	roll=lerpf(roll,turn*speed*0.004,dt*6)
	lean=lerpf(lean,clampf((speed-old)*0.19,-0.13,0.07),dt*9)
	# Damped chassis spring over the raised pedestrian crossings & water buoyancy bob.
	var rise=.044 if absf(pos.x)<11. and (absf(pos.z-21)<1.5 or absf(pos.z-47)<1.5) else 0.
	if car_wdepth>0.25:
		rise=-minf(car_wdepth*0.32,0.34)+sin(elapsed*3.2)*0.045
	spring+=((rise-bounce)*170-16*spring)*dt
	bounce+=spring*dt
	if chassis:
		chassis.position.y=bounce
		chassis.rotation=Vector3(lean,0,roll)
	var radius=Actors.TAXI_RADIUS if car.get_meta("taxi",false) else (Actors.KAMRAZ_RADIUS if wheels.size()==4 and car!=city.population.patrol else .322)
	wheel_roll=wrapf(wheel_roll-speed*dt/radius,-PI,PI)
	for i in wheels.size():
		var steer=-turn*0.34 if i<2 else 0.0
		wheels[i].basis=Basis(Vector3.UP,steer)*Basis(Vector3.RIGHT,wheel_roll)

func spawn_water_ripple(at:Vector3,scale_mult=1.0):
	var ring=MeshInstance3D.new()
	var tm=TorusMesh.new(); tm.inner_radius=0.35; tm.outer_radius=0.45
	tm.rings=16; tm.ring_segments=6
	var rm=StandardMaterial3D.new()
	rm.albedo_color=Color(0.88,0.97,1.0,0.75)
	rm.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	tm.material=rm; ring.mesh=tm
	ring.position=at
	ring.scale=Vector3(0.4,0.18,0.4)*scale_mult
	ring.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	ripple_pool.append({"node":ring,"mat":rm,"age":0.0,"scale":scale_mult})

func update_water_ripples(dt):
	for i in range(ripple_pool.size()-1,-1,-1):
		var r=ripple_pool[i]
		r.age+=dt
		if r.age>=1.1:
			if is_instance_valid(r.node):r.node.queue_free()
			ripple_pool.remove_at(i)
		else:
			var t=r.age/1.1
			var s=(0.4+t*1.85)*r.scale
			r.node.scale=Vector3(s,0.18,s)
			r.mat.albedo_color.a=(1.0-t)*0.72

func ground_clear(lying=false):
	# Test the space the hands, heels and head will occupy.
	var offsets=[Vector3.ZERO,Vector3(0,0,-.42),Vector3(0,0,-.81),Vector3(-.23,0,.38),Vector3(.23,0,.38)]
	if lying:offsets.append_array([Vector3(.4,0,0),Vector3(.77,0,0),Vector3(-.43,0,-.32),Vector3(-.82,0,-.16),Vector3(-.67,0,-.6)])
	for offset in offsets:
		var p=pos+offset.rotated(Vector3.UP,player.rotation.y)
		if IslandLayout.water_depth(Vector2(p.x,p.z))>.02 or not free_walk(p):
			tell("Find open, dry ground to rest")
			return false
	return true

func start_solo_emote(kind:String,index:int,seat_pos=null,seat_yaw=null):
	if driving or motion.jump_time>=0 or combat.action!="" or city.body.down:
		tell("Stand still on foot to emote")
		return
	if kind=="emote" and index==5 and not ground_clear():return
	solo_menu=false
	var now=Time.get_ticks_msec()
	var dur=EMOTE_MS[index] if kind=="emote" and index>=0 and index<EMOTE_MS.size() else 0
	var p=seat_pos if seat_pos!=null else Vector3(pos.x,ground,pos.z)
	var fy=seat_yaw if seat_yaw!=null else player.rotation.y
	solo_action={"kind":kind,"index":index,"start":now,"end":now+dur if dur>0 else 0,"pos":p,"yaw":fy}

	if Rest.active(solo_action):
		combat.cancel()
		motion=Motion.new()
		solo_action.exit=Vector3(pos.x,ground,pos.z)
		solo_action.from_yaw=player.rotation.y

func load_table_posture():
	var cfg=ConfigFile.new()
	if cfg.load(SETTINGS_PATH)==OK:
		default_table_posture=clampi(int(cfg.get_value("sitting","table_posture",default_table_posture)),0,Rest.TABLE_POSTURES.size()-1)
		default_bench_posture=clampi(int(cfg.get_value("sitting","bench_posture",default_bench_posture)),0,Rest.BENCH_POSTURES.size()-1)
		default_seat_posture=clampi(int(cfg.get_value("sitting","seat_posture",default_seat_posture)),0,Rest.SEAT_POSTURES.size()-1)

func default_posture_for(seat)->int:
	if Rest.table_seat(seat):return default_table_posture
	if Rest.bench_seat(seat):return default_bench_posture
	return default_seat_posture

func save_seat_posture(seat,index:int):
	var key="table_posture" if Rest.table_seat(seat) else ("bench_posture" if Rest.bench_seat(seat) else "seat_posture")
	var plist=Rest.postures_for(seat)
	if plist.is_empty():return
	var val=clampi(index,0,plist.size()-1)
	if Rest.table_seat(seat):default_table_posture=val
	elif Rest.bench_seat(seat):default_bench_posture=val
	else:default_seat_posture=val
	if test:return
	var cfg=ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("sitting",key,val)
	cfg.save(SETTINGS_PATH)

func try_solo_sit():
	var idx=hangouts.nearest(player.position)
	if idx<0:
		tell("Move closer to a seat   /   L   Sit on ground")
		return
	var seat=hangouts.seats[idx]
	start_solo_emote("seat",idx,seat.pos,seat.yaw)
	if not Rest.postures_for(seat).is_empty():
		var def_p=default_posture_for(seat)
		solo_action.posture=def_p
		solo_action.posture_from=def_p
		solo_action.posture_at=solo_action.start

func stop_solo_emote():
	if Rest.active(solo_action):
		if solo_action.kind=="seat":
			Rest.reset_chair(hangouts.get_seat(solo_action.index))
		pos=solo_action.exit-Vector3.UP*ground
		player.transform=Transform3D(Basis(Vector3.UP,solo_action.from_yaw),solo_action.exit)
	solo_action={}
	solo_menu=false
	if is_instance_valid(player):player.pose(solo_idle,0)

func update_solo_emote(dt):
	if not solo_action:return
	var now=Time.get_ticks_msec()
	if solo_action.end>0 and now>=solo_action.end:
		stop_solo_emote()
		return
	player.transform=Transform3D(Basis(Vector3.UP,solo_action.yaw),solo_action.pos)
	player.pose(solo_idle,dt)
	Gestures.animate(player,solo_action,now,hangouts)
	if solo_action.kind=="seat":pos=player.position-Vector3.UP*ground

static func water_speed_drag(d:float,sprinting:bool)->float:
	if d<=0.08:return 1.0
	if sprinting:
		if d<=0.25:return lerpf(1.0,0.80,clampf((d-0.08)/0.17,0.0,1.0))
		if d<=0.50:return lerpf(0.80,0.65,clampf((d-0.25)/0.25,0.0,1.0))
		return lerpf(0.65,0.43,clampf((d-0.50)/0.35,0.0,1.0))
	if d<=0.25:return lerpf(1.0,0.88,clampf((d-0.08)/0.17,0.0,1.0))
	if d<=0.50:return lerpf(0.88,0.75,clampf((d-0.25)/0.25,0.0,1.0))
	return lerpf(0.75,0.58,clampf((d-0.50)/0.35,0.0,1.0))

func move_person(dt,gas,turn,sprint):
	var direction=Vector3(turn,0,-gas).normalized().rotated(Vector3.UP,yaw+orbit)
	var step=motion.accelerate(dt,direction,sprint)
	var cur_d=IslandLayout.water_depth(Vector2(pos.x,pos.z))
	water_depth=move_toward(water_depth,cur_d,dt*5.5)
	# Depth-scaled water drag: heavier on sprinting than walking at waist depth.
	if water_depth>0.08:
		var drag=water_speed_drag(water_depth,sprint)
		step.x*=drag
		step.z*=drag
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
	# Animated expanding ripples when wading or swimming in pool/shore water!
	update_water_ripples(dt)
	if water_depth>0.15:
		ripple_timer-=dt
		var moving=delta.length_squared()>0.0001
		if ripple_timer<=0.0 and not test and DisplayServer.get_name()!="headless":
			ripple_timer=0.28 if moving else 0.72
			spawn_water_ripple(Vector3(pos.x,0.12,pos.z),1.0 if moving else 0.78)
	if not test and DisplayServer.get_name()!="headless":
		play_footstep(motion)
	# Smooth buoyancy sink & wave bobbing — head/shoulders always float cleanly above water!
	var sink=0.0
	if water_depth>0.08:
		water_bob=sin(elapsed*2.9)*0.045*clampf(water_depth/0.7,0.0,1.0)
		sink=minf(water_depth*0.72,0.88)-water_bob
	pos.y=motion.height-sink
	ground=combat.floor_y(Vector3(pos.x,ground,pos.z))
	player.pose(motion,dt,not combat.equipped() and combat.action=="")
	player.position=pos+Vector3.UP*ground

func rest_view_clear(focus,ray):
	for d in [.36,.78,1.2,1.62,2.04,2.46]:
		if not clear_at(focus+ray*d,.14,true):return false
	return true

func camera_update(dt):
	look_time-=dt
	var in_car=driving or (social and social.riding())
	if driving and look_time<0 and abs(speed)>1:orbit=lerp_angle(orbit,0,1-exp(-dt*4))
	var focus=pos+Vector3.UP*(1.24 if in_car else 1.02+ground-pos.y*0.35)
	if car_entry.active and is_instance_valid(car_entry.vehicle):
		focus=car_entry.vehicle.position.lerp(player.position,0.55)+Vector3.UP*1.12
	var resting=Rest.active(social.net.actions.get(room.me,{}) if social else solo_action)
	rest_focus=move_toward(rest_focus,1.0 if resting else 0.0,dt*2.8)
	if not in_car and not car_entry.active:
		if rest_focus>0.:
			var head_y=player.skel.get_bone_global_pose(player.bone_ids.Head).origin.y*player.skel_scale
			focus=focus.lerp(player.position+Vector3.UP*maxf(.54,head_y*.83),rest_focus)
		var offset=Vector3.RIGHT.rotated(Vector3.UP,yaw+orbit)*0.58*(1.-rest_focus)
		if clear_at(focus+offset,0.21,true):focus+=offset
		focus.y+=0.32*(1.-rest_focus)
	var ray=Vector3(0,sin(pitch),cos(pitch)).rotated(Vector3.UP,yaw+orbit)
	var length=(7.5 if in_car else (5.6 if car_entry.active else (3.17 if combat.aiming else 5.05)))*zoom
	# Seated players cannot back away from a counter or booth. When the
	# view is pinned, orbit to the closest clear angle at the same pitch.
	if resting and not rest_view_clear(focus,ray):
		for step in range(1,17):
			var turned=false
			for side in [-1,1]:
				var angle=side*step*PI/16.
				var candidate=ray.rotated(Vector3.UP,angle)
				if rest_view_clear(focus,candidate):
					orbit=wrapf(orbit+angle,-PI,PI)
					ray=candidate
					turned=true
					break
			if turned:break
	var distance=0.36
	var hit_at=-1.0
	while distance<length:
		if not clear_at(focus+ray*distance,0.14,true):
			hit_at=distance
			break
		distance+=0.42
	if hit_at>0.0:
		var refine=maxf(0.36,hit_at-0.28)
		distance=hit_at
		while refine<hit_at:
			if not clear_at(focus+ray*refine,0.14,true):
				distance=refine
				break
			refine+=0.14
	else:
		distance=length
	cam.position=focus+ray*maxf(0.32,distance-0.16)
	cam.position.y=maxf(cam.position.y,IslandTerrain.height(Vector2(cam.position.x,cam.position.z))+.22)
	cam.look_at(focus)
	cam.fov=lerpf(cam.fov,65+absf(speed)*0.28,dt*4)

# 20 shared Kamraz cars across the map (any player can drive any free car)
# plus 6 parked taxis in solo mode only.
func setup_fleet():
	shared_cars=[car]
	for i in range(1,IslandLayout.KAMRAZ_SPAWNS.size()):
		var k=Actors.car(self)
		k.set_meta("car_id",i)
		shade(k,1.22,2.25)
		shared_cars.append(k)
	if not room:
		for i in IslandLayout.TAXI_SPAWNS.size():
			var vehicle=Actors.taxi(self)
			traffic.append(vehicle)
			shade(vehicle,1.16,2.38)
	fleet=shared_cars+traffic

func _park_at(vehicle:Node3D,vpos:Vector3,vyaw:float):
	if vehicle is RigidBody3D:
		vehicle.teleport(Transform3D(Basis(Vector3.UP,vyaw),vpos))
		vehicle.park()
	else:
		vehicle.position=vpos
		vehicle.rotation=Vector3(0,vyaw,0)
		vehicle.get_node("Body").transform=Transform3D.IDENTITY
		for wheel in ["FrontLeft","FrontRight","RearLeft","RearRight"]:
			vehicle.get_node(wheel).basis=Basis.IDENTITY
	parked[vehicle]=true

func reset_fleet():
	for i in shared_cars.size():
		var sp=IslandLayout.KAMRAZ_SPAWNS[i]
		_park_at(shared_cars[i],Vector3(float(sp[0]),0.0,float(sp[1])),float(sp[2]))
	for i in traffic.size():
		var sp=IslandLayout.TAXI_SPAWNS[i]
		_park_at(traffic[i],Vector3(float(sp[0]),0.0,float(sp[1])),float(sp[2]))

func _physics_process(dt):
	if paused or test or studio:return
	if city.respawn.mode!="":
		if city.respawn.mode=="WASTED" and city.impacts.reactions.active.has(player):
			city.impacts.begin_frame(dt)
			camera_update(dt)
		city.respawn.tick(dt)
		return
	if reel:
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
	var turn=int(Input.is_key_pressed(KEY_D))-int(Input.is_key_pressed(KEY_A))
	var gas=int(Input.is_key_pressed(KEY_W))-int(Input.is_key_pressed(KEY_S))
	var typing=social and social.field.visible
	if typing:
		gas=0
		turn=0
	if riding():
		ride.update(self,dt)
		engine.volume_db=-80
		city.tick(dt)
		var cs_r=cafe_staff()
		if cs_r:cs_r.tick(dt,self)
		city.impacts.snapshot()
		return
	if car_entry.active:
		stop_solo_emote()
		if car_entry.phase=="walk" and not typing and (gas!=0 or turn!=0):
			car_entry.cancel(self)
			move_person(dt,gas,turn,Input.is_key_pressed(KEY_SHIFT))
		else:
			car_entry.update(self,dt)
	elif driving:
		stop_solo_emote()
		if car is RigidBody3D:
			if _prev_car_xform.origin!=car.position:
				city.impacts.sweep(car,_prev_car_xform,dt)
			_prev_car_xform=car.transform
		var space_down=not typing and (Input.is_physical_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_SPACE))
		var handbrake_active=is_handbrake_latched() or (space_down and not space_ignore_hold)
		var drive_cmd=step_drive_input(dt,not typing and Input.is_key_pressed(KEY_W),not typing and Input.is_key_pressed(KEY_S),handbrake_active)
		var accel=drive_cmd[0]
		var service_brake=drive_cmd[1]
		move_car(dt,accel,turn,handbrake_active,service_brake)
	elif social and social.busy():pass
	elif solo_action:
		if city.body.down:stop_solo_emote()
		elif Rest.active(solo_action):
			update_solo_emote(dt)
		elif gas!=0 or turn!=0:
			stop_solo_emote()
			move_person(dt,gas,turn,Input.is_key_pressed(KEY_SHIFT))
		else:
			update_solo_emote(dt)
	elif not city.body.before_move(dt) and combat.melee.freeze<=0:move_person(dt,gas,turn,Input.is_key_pressed(KEY_SHIFT))
	if driving and city.damage[car].hp>0 and not city.damage[car].engine_dead:
		engine_ramp=minf(1.0,engine_ramp+dt*1.65)
		var spd_t=clampf(absf(speed)/36.0,0.0,1.0)
		var gas_on=not typing and (Input.is_key_pressed(KEY_W) or (reverse_gear and Input.is_key_pressed(KEY_S)))
		var target_vol=-20.0+spd_t*9.5+(2.0 if gas_on else 0.0)
		engine.volume_db=lerpf(-46.0,target_vol,engine_ramp)
		var target_pitch=0.76+spd_t*1.12+(0.09 if gas_on else 0.0)
		engine_pitch_cur=lerpf(engine_pitch_cur,target_pitch,1.0-exp(-dt*8.0))
		engine.pitch_scale=engine_pitch_cur
	else:
		engine.volume_db=-80
	camera_update(dt)
	combat.tick(dt)
	city.tick(dt)
	var cs=cafe_staff()
	if cs:cs.tick(dt,self)
	city.impacts.snapshot()

func _process(_dt):
	if day_reel:
		cycle.hours=fposmod(12.0+frames/15.0,24.0)
		cycle.apply()
	else:
		cycle.tick(not paused and studio==null and not test)
	if riding():
		shadow.visible=false
	elif not car_entry.active:
		seated_player.visible=driving
		shadow.visible=not driving
	else:
		shadow.visible=player.visible
	shadow.position=Vector3(player.position.x,0.032+ground,player.position.z)
	var contact=Vector2(player.position.x,player.position.z)
	var up=Vector3.UP if IslandLayout.DOCK_RECT.has_point(contact) else preload("res://island/terrain.gd").normal(contact)
	shadow.basis=Basis(Quaternion(Vector3.UP,up))*Basis.from_scale(Vector3(.49,1,.33)*(1.-pos.y*.32))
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

func verify_empty_streets():
	var starts=[]
	for vehicle in traffic:starts.append(vehicle.transform)
	for hour in [8.0,18.0,23.0]:
		cycle.hours=hour
		city.heat.increase()
		city.CrimeCommittedEvent.emit({"type":"EXPLOSION","point":pos})
		for i in 5:
			city.tick(1.0)
			city.population.tick(1.0)
		var non_staff_skels=0
		for sk in find_children("*","Skeleton3D",true,false):
			var cur:Node=sk
			var is_staff=false
			while cur:
				if cur.get_meta("cafe_staff",false):
					is_staff=true
					break
				cur=cur.get_parent()
			if not is_staff:non_staff_skels+=1
		assert(non_staff_skels==2) # Player and seated player (cafe staff excluded)
		assert(people.is_empty() and combat.targets.is_empty() and combat.router.brains.is_empty())
		assert(city.pedestrians.is_empty() and city.traffic.is_empty() and city.hijack.drivers.is_empty())
		assert(city.population.units.is_empty() and not city.population.patrol.seat and city.heat.level==0)
		for i in traffic.size():assert(traffic[i].transform==starts[i])
	cycle.hours=cycle.START
	print("PASS: no NPCs, traffic movement or police spawns across time changes and resets")

func verify():
	for _i in 4:await get_tree().physics_frame
	await verify_vehicle_entry()
	verify_cycle()
	assert(car.name=="Kamraz" and car is RigidBody3D and wheels.size()==4 and shared_cars.size()==20 and traffic.size()==6)
	for compact in shared_cars:
		assert(compact is RigidBody3D and compact.get_meta("compact") and compact.get_node("Body").mesh==car.get_node("Body").mesh)
		assert(absf(compact.position.y)<0.03)
		for wi in ["FrontLeft","FrontRight","RearLeft","RearRight"].size():
			var wheel=["FrontLeft","FrontRight","RearLeft","RearRight"][wi]
			var node=compact.get_node(wheel)
			assert(absf(compact.axles[wi].rest.origin.y-Actors.KAMRAZ_RADIUS)<.002)
			assert((node.position.z<0)==wheel.begins_with("Front"))
			assert((node.position.x<0)==wheel.ends_with("Left"))
	for i in traffic.size():
		var vehicle=traffic[i]
		assert(vehicle is RigidBody3D and not vehicle.has_node("Driver") and parked.has(vehicle))
		assert(vehicle.get_meta("source_scene",vehicle.scene_file_path)=="res://vehicles/taxi.glb")
		assert(vehicle.get_meta("taxi",false))
		assert(absf(vehicle.position.y)<0.03)
		for wi in ["FrontLeft","FrontRight","RearLeft","RearRight"].size():
			var wheel=["FrontLeft","FrontRight","RearLeft","RearRight"][wi]
			var node=vehicle.get_node(wheel)
			assert(absf(vehicle.axles[wi].rest.origin.y-Actors.TAXI_RADIUS)<.002)
			assert((node.position.z<0)==wheel.begins_with("Front"))
			assert((node.position.x<0)==wheel.ends_with("Left"))
	verify_empty_streets()
	assert(not free_walk(shared_cars[1].position))
	if world_manager:world_manager.wake_entity(shared_cars[2])
	assert(not car_clear(shared_cars[2].position,0))
	select_vehicle(shared_cars[2])
	move_car(1.0/60,1,1,false)
	for _i in 12:await get_tree().physics_frame
	assert(wheels[0].basis!=wheels[2].basis and wheels[2].basis!=Basis.IDENTITY)
	reset()
	await get_tree().physics_frame
	print("PASS: 20 Kamraz, front steering, wheel rotation, six empty taxis")
	verify_combat()
	verify_movement()
	reset()
	await get_tree().physics_frame
	select_vehicle(shared_cars[2])
	pos=car.position+car.basis.x*-2.2
	toggle_vehicle()
	assert(driving)
	for _i in 140:
		move_car(1.0/60,1,0,false)
		await get_tree().physics_frame
	assert(speed>8)
	assert(driving)
	for _i in 90:
		move_car(1.0/60,0,0,false,true)
		await get_tree().physics_frame
	toggle_vehicle()
	assert(not driving)
	reset()
	pos=Vector3(0,0,160)
	motion.request_jump()
	for i in 27:move_person(1.0/60,0,0,false)
	assert(pos.y>0.65)
	for i in 260:move_person(1.0/60,1,0,true)
	assert(pos.y==0 and pos.z<145)
	reset()
	await get_tree().physics_frame
	pos=car.position+car.basis.x*-2.2
	toggle_vehicle()
	assert(driving and pos.distance_to(car.position)<0.05)
	assert(not car_clear(Vector3(0,0,0),0))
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
	pos=Vector3(0,0,160)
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
	# Drive player right into the central fountain edge (0,0,7.5) to confirm obstacle stop.
	pos=Vector3(0,0,8.2)
	motion=Motion.new()
	for i in 40:move_person(dt,1,0,true)
	var fixed=motion.phase
	for i in 10:move_person(dt,1,0,true)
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
	assert(c.slots.size()==6 and c.selected==-1 and c.slots.count("")==5)
	combat_frames(1)
	assert(c.aim_actor==null)
	c.choose(0)
	c.aiming=true
	combat_frames(1)
	assert(not c.arc_points.is_empty())
	c.choose(-1)
	c.begin("jab")
	combat_frames(36)
	assert(c.hits==0)
	c.choose(0)
	c.begin("swing")
	combat_frames(60)
	assert(c.hits==0)
	c.begin("throw")
	combat_frames(60)
	combat_frames(240)
	assert(not c.airborne and not c.carrying() and c.selected==-1)
	pos=Vector3(c.bat.position.x,0,c.bat.position.z)
	var key=InputEventKey.new()
	key.keycode=KEY_F
	key.pressed=true
	c.handle(key)
	assert(c.equipped())
	# A car in the throw path must intercept the bat.
	reset()
	car.position=Vector3(0.0,0,18.9)
	car.rotation=Vector3.ZERO
	combat_frames(3)
	var old_hits=c.hits
	c.begin("throw")
	combat_frames(250)
	assert(c.hits==old_hits and not c.airborne and c.bat.position.z>car.position.z)
	reset()
	pos=Vector3(c.bat.position.x,0,c.bat.position.z)
	player.position=pos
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
	print("PASS: empty slots, miss, fist, swing, aim preview, throw, car interception, drop, pickup, fists fallback")







func verify_cycle():
	cycle.hours=23.5
	cycle.advance(180.0)
	assert(cycle.clock_text()=="00:30" and cycle.period()=="NIGHT")
	assert(cycle.light_level==1 and cycle.fixtures.size()>0 and cycle.fixtures.size()<48 and cycle.headlights.size()==fleet.size()*2)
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
		pos.y=0.0
		player.position=pos
		_input(key)
		assert(driving and car==vehicle and seated_player.visible and not player.visible)
		assert(not vehicle.has_node("Driver") and city.hijack.drivers.is_empty())
		var start=vehicle.position
		for _i in 10:
			move_car(1.0/60,1,0,false)
			await get_tree().physics_frame
		assert(vehicle.position.distance_to(start)>.05)
		_input(key)
		assert(not driving and not seated_player.visible and player.visible)
		var stop=vehicle.position
		city.tick(.1)
		assert(vehicle.position==stop)
	reset()
	await get_tree().physics_frame
	assert(parked.size()==fleet.size() and car==fleet[0])
	print("PASS: E enters, drives, exits and parks all %d vehicles and reset restores parking"%fleet.size())

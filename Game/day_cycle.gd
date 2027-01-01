extends RefCounted
const Kit=preload("res://kit.gd")

const START=17.5
var hours=START
var lamps=[]
var fixtures=[]
var headlights=[]
var glows=[]
var car_lenses=[]
var game
var light_level=0.0
var last_light_level=-1.0
var spot_quality=1
var last_update=-1.0
var last_tick=0
var glow_texture:ImageTexture
var pool_material=StandardMaterial3D.new()
var _pool_mesh:PlaneMesh

func setup(host):
	game=host
	var image=Image.create(64,64,false,Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var r=Vector2(x-31.5,y-31.5).length()/32.0
			var opacity=pow(maxf(0.0,1-r),3)*0.63+0.37*exp(-r*20.0)
			image.set_pixel(x,y,Color(1,1,1,opacity))
	glow_texture=ImageTexture.create_from_image(image)
	_pool_mesh=PlaneMesh.new()
	_pool_mesh.size=Vector2.ONE
	pool_material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	pool_material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	pool_material.blend_mode=BaseMaterial3D.BLEND_MODE_ADD
	pool_material.albedo_texture=glow_texture
	pool_material.albedo_color=Color("ffc26e")
	for key in ["lamp","window","light"]:
		var mat=Kit.meshes[key].material
		mat.emission_enabled=true
		mat.emission=Color("ffb562" if key=="window" else "ffda96")
	for vehicle in game.fleet:
		car_lights(vehicle)
	apply()
	last_tick=Time.get_ticks_usec()

# The single city-wide road mesh can exceed the mobile renderer's per-mesh light limit.
func road_pool(parent,x,z,width,length_m):
	var pool=MeshInstance3D.new()
	pool.mesh=_pool_mesh
	pool.scale=Vector3(width,1.0,length_m)
	pool.material_override=pool_material
	pool.position=Vector3(x,0.035,z)
	pool.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pool.visibility_range_end=46
	parent.add_child(pool)

func beam(parent,at,reach,angle,yaw):
	var light=SpotLight3D.new()
	parent.add_child(light)
	light.position=at+Vector3.FORWARD*0.15
	light.rotation=Vector3(-0.123,-yaw,0)
	light.light_color=Color("ffefc3")
	light.spot_angle=angle
	light.spot_range=reach
	light.spot_attenuation=0.72
	light.distance_fade_enabled=true
	light.distance_fade_begin=22
	light.distance_fade_length=12
	headlights.append(light)

func glow(parent,at,col,size):
	var sprite=Sprite3D.new()
	parent.add_child(sprite)
	sprite.texture=glow_texture
	sprite.position=at
	sprite.pixel_size=size/64.0
	sprite.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	sprite.modulate=Color(col)
	sprite.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sprite.visibility_range_end=48
	glows.append(sprite)

func advance(seconds):
	hours=fposmod(hours+seconds/game.city.cfg.clockSeconds,24.0)
	if absf(hours-last_update)>=0.001:apply()

func tick(active):
	var now=Time.get_ticks_usec()
	if active:advance((now-last_tick)/1000000.0)
	last_tick=now

func clock_text():
	var minutes=int(floor(hours*60+0.000001))%1440
	return "%02d:%02d" % [minutes/60,minutes%60]

func period():
	if hours<5.0 or hours>=19.5:return "NIGHT"
	if hours<7.25:return "DAWN"
	if hours<16.75:return "DAY"
	return "EVENING"

func apply():
	last_update=hours
	var env=game.cam.environment
	var sky=env.sky.sky_material
	var angle=(hours-6.0)*TAU/24
	var solar=Vector3(0.19,sin(angle),cos(angle)).normalized()
	var day=smoothstep(0.18,0.49,solar.y)
	var night=1.0-smoothstep(-0.34,0.08,solar.y)
	var dusk=1-day-night
	if game.district.builder:game.district.builder.cafe.set_day(day,dusk,night)
	light_level=1.0-smoothstep(-0.105,0.105,solar.y)
	var facades=preload("res://island/map.gd").facade
	if facades:facades.set_shader_parameter("evening",light_level)
	pool_material.albedo_color.a=0.53*light_level
	sky.set_shader_parameter("solar",solar)
	sky.set_shader_parameter("daylight",day)
	sky.set_shader_parameter("twilight",dusk)
	sky.set_shader_parameter("darkness",night)
	var sun=game.sun
	var source=Vector3(solar.x,maxf(solar.y,0.115),solar.z).normalized()
	if solar.y<0:source=source.lerp(Vector3(-0.26,0.5,-0.86),smoothstep(0.0,0.42,-solar.y)).normalized()
	sun.look_at(-source,Vector3.UP)
	sun.light_energy=0.94*day+0.66*dusk+0.21*night
	sun.light_color=Color("fff2d9")*day+Color("ffb479")*dusk+Color("8baeff")*night
	sun.shadow_opacity=0.73-0.34*night
	env.ambient_light_color=Color("eef6ff")*day+Color("ffdfe4")*dusk+Color("97b2ff")*night
	env.ambient_light_energy=0.61*day+0.56*dusk+0.34*night
	env.fog_light_color=Color("cce1fa")*day+Color("ffad89")*dusk+Color("353658")*night
	env.fog_density=0.0038+night*0.005
	var spots_on=light_level>0.001 and spot_quality>0
	if absf(light_level-last_light_level)>0.002:
		last_light_level=light_level
		for lamp in fixtures:
			lamp.visible=spots_on
			lamp.light_energy=light_level*3.6
		for light in headlights:
			var veh=light.get_parent().get_parent() if light.get_parent() else null
			var keep=spot_quality==2 or (veh!=null and (veh==game.car or not game.parked.get(veh,true)))
			light.visible=spots_on and keep
			light.light_energy=light_level*(2.1 if light.spot_range>15 else 1.65)
		for sprite in glows:
			sprite.visible=light_level>0.001
			sprite.modulate.a=light_level
		for mat in car_lenses:mat.emission_energy_multiplier=light_level*2.15
		Kit.meshes["lamp"].material.emission_energy_multiplier=light_level*1.9
		Kit.meshes["window"].material.emission_energy_multiplier=light_level*0.77
		Kit.meshes["light"].material.emission_energy_multiplier=light_level*1.4

func apply_quality(q):
	spot_quality=q
	var fade_b=[0.0,14.0,18.0][q]
	var fade_l=[0.0,6.0,9.0][q]
	var spots_on=light_level>0.001 and spot_quality>0
	for lamp in fixtures:
		lamp.visible=spots_on
		lamp.distance_fade_begin=fade_b
		lamp.distance_fade_length=fade_l
	for light in headlights:
		var veh=light.get_parent().get_parent() if light.get_parent() else null
		var keep=spot_quality==2 or (veh!=null and (veh==game.car or not game.parked.get(veh,true)))
		light.visible=spots_on and keep
		light.distance_fade_begin=fade_b+4.0
		light.distance_fade_length=fade_l+2.0
	last_light_level=light_level

func car_lights(vehicle):
	var chassis=vehicle.get_node("Body")
	for i in chassis.mesh.get_surface_count():
		var mat=chassis.mesh.surface_get_material(i)
		if mat.resource_name in ["DRLs","RedMain","Reflectors"]:
			var copy=mat.duplicate()
			copy.emission_enabled=true
			copy.emission=Color("fff5cd" if mat.resource_name=="DRLs" else "ff1a08")
			chassis.set_surface_override_material(i,copy)
			car_lenses.append(copy)
	var is_taxi=vehicle.get_meta("taxi",false)
	for s in [-1,1]:
		var lens=Vector3(.60*s,.84,-1.94) if is_taxi else Vector3(.746*s,.86,-1.84)
		beam(chassis,lens,19,24,0.055*s)
		road_pool(vehicle,s*1.14,-7,6,14)
		glow(chassis,lens,"fff4cc",1.18)
		glow(chassis,Vector3(s*(.62 if is_taxi else .675),.96 if is_taxi else 1.19,2.10 if is_taxi else 1.96),"ff2511",1.05)

func density():
	var config=game.city.cfg
	for window in config.rush:
		if hours>=window[0] and hours<window[1]:return config.density[2]
	if hours>=config.night[0] or hours<config.night[1]:return config.density[0]
	return config.density[1]

func add_lamp(parent,at):
	var light=SpotLight3D.new()
	parent.add_child(light)
	light.position=at
	light.rotation.x=-PI/2
	light.spot_range=12.3
	light.spot_angle=55
	light.spot_attenuation=0.62
	light.light_color=Color("ffce84")
	light.distance_fade_enabled=true
	light.distance_fade_begin=18
	light.distance_fade_length=9
	fixtures.append(light)
	glow(parent,at,"ffcc76",2.65)
	road_pool(parent,at.x,at.z,15,15)
	light.visible=light_level>.001 and spot_quality>0
	light.light_energy=light_level*3.6
	light.distance_fade_begin=[0.0,14.0,18.0][spot_quality]
	light.distance_fade_length=[0.0,6.0,9.0][spot_quality]
	glows.back().visible=light_level>.001
	glows.back().modulate.a=light_level

func release_lamps(parent):
	for child in parent.get_children():
		if child.has_meta("support"):release_lamps(child)
		elif child is SpotLight3D:fixtures.erase(child)
		elif child is Sprite3D:glows.erase(child)

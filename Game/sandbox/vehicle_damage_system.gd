extends "res://sandbox/solid_damage.gd"
class_name VehicleDamageSystem
var max_hp:float
var hp:float
var contact_times={}
var stalled=false
var tier=0
var fire=0.0
var wreck=false
var tire=0.0
var lights_out=false
var glass=false
var c
var smoke
var flame
var glow
var warning
var noise=0.0
var originals={}
var fx
var coast=Vector3.ZERO
var _last_light_val=-1.0
var _last_spots_on=true

func _init(city,vehicle,kind=""):
	bus=city
	g=city.g
	c=city.cfg
	v=vehicle
	if kind=="":kind="taxi" if v.get_meta("taxi",false) else "car"
	max_hp=c.vehicleHP[kind]
	configure_structure(kind)
	hp=max_hp
	fx=g.combat.router.fx

func reset():
	repair_vehicle()

func repair_vehicle():
	bus.impacts.reset_vehicle(v)
	reset_structure()
	lights_out=false
	hp=max_hp
	contact_times.clear()
	stalled=false
	tier=0
	tire=0
	fire=0
	glass=false
	wreck=false
	coast=Vector3.ZERO
	_last_light_val=-1.0
	for mesh in originals:mesh.material_overlay=originals[mesh]
	originals.clear()
	if smoke:smoke.emitting=false
	if flame:
		flame.emitting=false
		glow.hide()
		warning.hide()

func plume(color,amount,scale):
	var emitter=CPUParticles3D.new()
	v.add_child(emitter)
	emitter.position=Vector3(0,1.22 if v.get_meta("compact",false) else .94,-g.Actors.size_of(v).y*.74)
	emitter.mesh=QuadMesh.new()
	emitter.mesh.size=Vector2.ONE*3.4
	emitter.direction=Vector3.UP
	emitter.gravity=Vector3.UP
	emitter.initial_velocity_min=1
	emitter.initial_velocity_max=2
	emitter.scale_amount_min=.28
	emitter.lifetime=1.35
	emitter.amount=amount
	emitter.scale_amount_max=scale
	var mat=StandardMaterial3D.new()
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode=BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_texture=g.cycle.glow_texture
	mat.albedo_color=color
	var fade=Gradient.new()
	fade.set_color(0,Color.WHITE)
	fade.set_color(1,Color(1,1,1,0))
	emitter.color_ramp=fade
	mat.vertex_color_use_as_albedo=true
	emitter.mesh.material=mat
	emitter.emitting=true
	if g.world_manager:g.world_manager.register_particles(emitter,28.0)
	return emitter

func paint(color):
	var mat=StandardMaterial3D.new()
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color=color
	for mesh in v.find_children("*","MeshInstance3D",true,false):
		if mesh.is_visible_in_tree() and not g.seated_player.is_ancestor_of(mesh):
			if not originals.has(mesh):originals[mesh]=mesh.material_overlay
			mesh.material_overlay=mat

func hit(amount,point,heavy=false,window=false,collision=false):
	if hp<=0:return
	hp=maxf(0,hp-amount)
	var local=v.to_local(point)
	var size=g.Actors.size_of(v)
	if heavy and local.y<.66 and absf(local.x)>size.x*.65 and absf(local.z)>size.y*.4:
		tire=c.tireBias*signf(local.x)
		fx.burst("sparks",point,Vector3.UP)
	if not glass and (window or (heavy and local.z < -size.y*.6)):
		glass=true
		fx.burst("glass_shatter",point,Vector3.UP)
		fx.sound(["glass1","glass2"],point,c.heavyImpact)
	while tier<c.damageTiers.size() and hp<=max_hp*c.damageTiers[tier]/100.0:
		tier+=1
		match tier:
			1:
				paint(Color(.22,.16,.1,.24))
				fx.mark("car_dent",{"hitPoint":point,"hitNormal":v.basis.x,"targetId":v.get_instance_id()})
			2:
				if not smoke:smoke=plume(Color(1,1,1,.32),18,.48)
				smoke.emitting=true
				smoke.mesh.material.albedo_color=Color(1,1,1,.32)
			3:
				smoke.mesh.material.albedo_color=Color(.055,.045,.05,.78)
			4:
				if collision:
					# Collision failure leaves a disabled, smoking vehicle, with no ignition timer.
					stalled=true
					coast=Vector3.ZERO
					bus.hijack.eject(v,false,true)
					return
				if not flame:
					flame=plume(Color(1,.28,.02,.84),28,.65)
					flame.mesh.material.blend_mode=BaseMaterial3D.BLEND_MODE_ADD
					flame.position.y+=.27
					flame.mesh.material.render_priority=2
					glow=OmniLight3D.new()
					v.add_child(glow)
					glow.position=flame.position+Vector3.UP*.58
					glow.light_color=Color("ff7025")
					glow.omni_range=5
					warning=Label3D.new()
					v.add_child(warning)
					warning.billboard=BaseMaterial3D.BILLBOARD_ENABLED
					warning.position.y=2.45
					warning.modulate=Color.GOLD
					warning.pixel_size=.008
					warning.visibility_range_end=c.voiceRange
				glow.show()
				warning.show()
				flame.emitting=true
				fire=c.fireExplosionDelaySec
				noise=0
				bus.hijack.eject(v,false,true)

func explode():
	wreck=true
	glow.hide()
	warning.hide()
	flame.emitting=false
	smoke.emitting=false
	paint(Color(.045,.035,.025,.97))
	var blast=plume(Color(1,.48,.08,.88),60,1.6)
	blast.explosiveness=.98
	blast.one_shot=true
	blast.finished.connect(blast.queue_free)
	fx.burst("sparks",v.position+Vector3.UP,Vector3.UP)
	fx.sound(["ko1"],v.position,20)
	bus.LoudChaosEvent.emit({"point":v.position})
	bus.CrimeCommittedEvent.emit({"point":v.position,"type":"EXPLOSION"})
	for p in bus.pedestrians.values():
		var d=p.actor.position-v.position
		if p.actor.visible and not p.ai.busy() and d.length()<c.blastRadius:
			p.flee(d)
			p.ai.stagger=g.combat.router.config.staggerSeconds
			p.ai.impulse=d.normalized()*(c.blastRadius-d.length())
	var distance=g.pos.distance_to(v.position)
	for other in g.fleet:
		if other==v or not other.visible:continue
		var delta=other.position-v.position
		if delta.length()<c.blastRadius and g.parked.has(other) and not (other==g.car and g.driving):
			bus.damage[other].coast=delta.normalized()*(c.blastRadius-delta.length())
	if distance<c.blastRadius:
		if g.driving and g.car==v:
			g.speed=0
			g.toggle_vehicle()
		var force=1-distance/c.blastRadius
		if g.driving or bus.body.down:g.combat.router.damage_player(c.blastDamage*force)
		else:bus.body.fall((g.pos-v.position).normalized()*force*c.heavyImpact,c.blastDamage*force)

func tick(dt):
	if not v.visible:
		tick_structure(dt)
		return
	var driver=bus.traffic.get(v)
	var flash=driver and driver.state=="BLOCKED" and not g.parked.has(v)
	var spots_on=g.cycle.spot_quality>0
	if flash or tier>=3 or wreck or stalled or lights_out or _last_light_val!=g.cycle.light_level or _last_spots_on!=spots_on:
		_last_light_val=g.cycle.light_level
		_last_spots_on=spots_on
		for light in profile.headlight_nodes:
			if not is_instance_valid(light):continue
			var level=g.cycle.light_level
			if flash:level=float(sin(driver.blocked*16)>0)
			if tier>=3 and randf()<.35:level=0
			if wreck or stalled or lights_out or not spots_on:level=0
			light.visible=level>0
			light.light_energy=level*(2.1 if light.spot_range>15 else 1.65)
	tick_structure(dt)
	if not tier or wreck or stalled:return
	noise-=dt
	if noise<=0:
		noise=randf_range(.4,1.1)
		if tier==4:
			if driver:driver.honk()
			elif not g.test:g.horn.play()
		else:
			fx.sound(["door2","clang2"] if tier>1 else ["door2"],v.position,3)
		if tier>=3 or tire!=0:fx.burst("sparks",v.position-v.basis.z,Vector3.UP)
	if tier==4:
		fire-=dt
		glow.light_energy=3+sin(fire*21)
		warning.text="!  %.1fs"%maxf(0,fire)
		if fire<=.00001:explode()

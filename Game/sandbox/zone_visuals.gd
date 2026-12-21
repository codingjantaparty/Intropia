extends RefCounted
# Visual adapters for consolidated vehicle meshes. No collisions on debris
# except with the ground. Damage state lives exclusively in solid_damage.gd.
const Zone=preload("res://sandbox/vehicle_damage_profile.gd").HitZone
var bus
var v
var profile
var effects
var smoke
var exhaust
var fire
var glow
var skin
var skin_mat
var skin_base
var fragments=[]
var trims=[]
var stripes=[]
var sparks_fx

func _init(city,vehicle,capabilities):
	bus=city
	v=vehicle
	profile=capabilities
	effects=bus.impacts.effects
	sparks_fx=bus.g.combat.router.fx
	for path in ["Body/FrontTrim","Body/RearTrim"]:trims.append(v.get_node_or_null(path))
	for path in ["Body/LeftStripe","Body/RightStripe"]:stripes.append(v.get_node_or_null(path))
	if not v.has_node("Body") and v.get_child_count():
		for m in v.get_child(0).find_children("*","MeshInstance3D",true,false):
			if m.mesh and m.mesh.get_surface_count():
				skin=m
				skin_base=m.get_surface_override_material(0)
				break

func lamps(zone,broken):
	var nodes=profile.headlight_nodes if zone==Zone.FRONT else profile.taillight_nodes
	var level=bus.g.cycle.light_level
	for light in nodes+profile.light_effects[zone]:
		if not is_instance_valid(light):continue
		light.visible=not broken and (level>.001 or light is MeshInstance3D)
	for mat in profile.lenses[zone]:mat.emission_energy_multiplier=0 if broken else level*2.15

func reset():
	for i in 2:
		lamps(i,false)
		if stripes[i]:stripes[i].show()
		if trims[i]:
			trims[i].transform=Transform3D.IDENTITY
			trims[i].show()
	if skin_mat:
		skin.set_surface_override_material(0,skin_base)
		skin_mat=null
	for node in [smoke,exhaust,fire,glow]:
		if node:
			node.hide()
			node.queue_free()
	smoke=null
	exhaust=null
	fire=null
	glow=null
	for item in fragments:
		if is_instance_valid(item.node):
			effects.debris.erase(item)
			item.node.queue_free()
	fragments.clear()

func at_end(zone):
	return profile.half_extents.z*profile.forward_sign*(1 if zone==Zone.FRONT else -1)

func sparks(point):
	if v.visible and point.distance_squared_to(bus.g.pos)<bus.district_range_squared():
		sparks_fx.burst("sparks",point,Vector3.UP)

func drag_sparks(tiers):
	var side=signf(tiers[Zone.RIGHT]-tiers[Zone.LEFT])
	var pos=Vector3(side*profile.half_extents.x,.08,at_end(Zone.BACK)*.75)
	if tiers[Zone.FRONT]>=4 and not side:pos.z=at_end(Zone.FRONT)*.73
	sparks(v.to_global(pos))

func wheel(w):
	if not is_instance_valid(w.node):return
	if w.node is Marker3D:
		if skin_mat:skin_mat.set_shader_parameter("blown_"+str(w.zone_side),true)
		return
	var camber=signf(w.rest.origin.x)*(.35 if w.locked else .14)
	var roll=0.0 if w.locked else w.node.rotation.x
	w.node.basis=Basis(Vector3.FORWARD,camber)*Basis(Vector3.UP,camber*.76)*Basis(Vector3.RIGHT,roll)
	if w.blowout_state:
		w.node.basis=Basis.from_scale(Vector3(1,.79,1))*w.node.basis
		w.node.position.y=w.rest.origin.y*.81

func steam(level):
	if not smoke:
		smoke=bus.damage[v].plume(Color.WHITE,22,.4)
		smoke.position.z=at_end(profile.engine_location)*.7
		smoke.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		smoke.mesh.material.vertex_color_use_as_albedo=false
	var thick=level>=4
	smoke.scale_amount_min=.23 if thick else .085
	smoke.scale_amount_max=.53 if thick else (.29 if level==2 else .44)
	smoke.mesh.material.albedo_color=Color(.07,.06,.063,.68 if level>=5 else .35) if thick else Color(.86,.92,.97,.12 if level==2 else .21)
	smoke.emitting=true

func dark_smoke():
	steam(5)

func fire_at(zone):
	fire=bus.damage[v].plume(Color(1,.24,.014,.92),24,.56)
	fire.position.z=at_end(zone)*.78
	fire.mesh.material.blend_mode=BaseMaterial3D.BLEND_MODE_ADD
	fire.mesh.material.vertex_color_use_as_albedo=false
	fire.emitting=false
	glow=OmniLight3D.new()
	v.add_child(glow)
	glow.position=fire.position+Vector3.UP*.3
	glow.light_color=Color("ff651d")
	glow.omni_range=4
	glow.light_energy=.4
	return fire.global_position

func ignite():
	if fire:fire.emitting=true

func detach(zone,part):
	var side=zone in [Zone.LEFT,Zone.RIGHT]
	var normal=Vector3(-1 if zone==Zone.LEFT else 1,0,0) if side else Vector3(0,0,signf(at_end(zone)))
	var size=Vector3(1.53,.21,.17)
	var mount=normal*absf(at_end(zone))*.91+Vector3.UP*.53
	if side:
		size=Vector3(.105,.71,1.08)
		mount=normal*profile.half_extents.x*.88+Vector3.UP*.88
	elif part!="bumper":
		size=Vector3(1.33,.084,.85)
		mount=normal*absf(at_end(zone))*.74+Vector3.UP
	var piece=RigidBody3D.new()
	piece.name=part
	piece.collision_layer=0
	piece.collision_mask=1
	# Use the same local-space cut as the parent shader. The rigid body's
	# primitive is only a contact proxy; the visible part retains its paint.
	var state=effects.cars[v]
	if not state.skin or not state.skin.mesh:
		piece.free()
		return
	var mesh=MeshInstance3D.new()
	mesh.mesh=state.skin.mesh
	mesh.position=-mount
	mesh.visibility_range_end=32
	mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var selector=Vector2(3 if side else (1 if part=="bumper" else 2),normal.x if side else normal.z)
	for i in mesh.mesh.get_surface_count():
		var src=mesh.mesh.surface_get_material(i)
		var mat=ShaderMaterial.new()
		mat.shader=preload("res://sandbox/impact_body.gdshader")
		mat.set_shader_parameter("loose",selector)
		mat.set_shader_parameter("compact",state.skin==state.body)
		if src is StandardMaterial3D:
			mat.set_shader_parameter("paint",src.albedo_color)
			mat.set_shader_parameter("hood",src.resource_name in ["Coachwork","ivory"])
		mesh.set_surface_override_material(i,mat)
	var shape=CollisionShape3D.new()
	shape.shape=BoxShape3D.new()
	shape.shape.size=size
	piece.add_child(mesh)
	piece.add_child(shape)
	bus.g.add_child(piece)
	piece.global_transform=v.global_transform*Transform3D(Basis.IDENTITY,mount)
	piece.linear_velocity=bus.vehicle_velocity(v).limit_length(5)+v.global_basis*normal*2.2+Vector3.UP*3
	piece.angular_velocity=Vector3(2.9,1.8,1.2) if part=="bumper" else Vector3(1.8,3.4,4.2)
	var item={"node":piece,"time":bus.cfg.debrisSeconds}
	effects.debris.append(item)
	fragments.append(item)

func transition(zone,step,levels,point):
	var state=effects.ensure_state(v)
	state.structure=Vector4(levels[0],levels[1],levels[2],levels[3])
	if skin:
		if not skin_mat:
			var source=skin.mesh.surface_get_material(0)
			if source is StandardMaterial3D:
				skin_mat=ShaderMaterial.new()
				skin_mat.shader=preload("res://sandbox/rickshaw_damage.gdshader")
				skin_mat.set_shader_parameter("body_tex",source.albedo_texture)
				skin_mat.set_shader_parameter("model_to_body",v.global_transform.affine_inverse()*skin.global_transform)
				skin.set_surface_override_material(0,skin_mat)
		if skin_mat:skin_mat.set_shader_parameter("structure",state.structure)
	if zone in [Zone.FRONT,Zone.BACK]:
		var front=zone==Zone.FRONT
		if step==2:lamps(zone,true)
		if trims[zone]:
			trims[zone].position.y=-.025*step
			trims[zone].rotation.z=.023*step
			trims[zone].visible=step<3
		if step==3 and (profile.has_front_bumper if front else profile.has_rear_bumper):detach(zone,"bumper")
		if step==4 and (front or profile.has_rear_windshield):sparks_fx.burst("glass_shatter",point,Vector3.UP)
		if step==5 and (profile.has_hood if front else profile.has_trunk):detach(zone,"hood" if front else "trunk")
		if not front and profile.engine_location!=zone and step==3:
			exhaust=bus.damage[v].plume(Color(.32,.29,.27,.31),10,.28)
			exhaust.position=Vector3(-.46,.29,at_end(zone)*.96)
	else:
		var left=zone==Zone.LEFT
		if step==2 and stripes[zone-2]:stripes[zone-2].hide()
		if (profile.has_left_mirror if left else profile.has_right_mirror):
			var key="left" if left else "right"
			if step==3 and state[key]<2:
				effects.mirror(v,-1 if left else 1)
				fragments.append(effects.debris.back())
			state[key]=maxi(state[key],mini(2,step-1))
		if step==3 and profile.has_side_windows:sparks_fx.burst("glass_shatter",point,Vector3.UP)
		if step==5 and profile.has_side_doors:detach(zone,"door")
	if zone==profile.engine_location and step>=2:steam(step)
	effects.distort(state)

func tick(levels,risk):
	for i in 2:
		if levels[i]>=2:lamps(i,true)
	if glow:glow.light_energy=(3.5 if fire.emitting else .85)+.38*sin(bus.g.elapsed*29)
	if smoke and risk:smoke.scale_amount_max=.61+.05*sin(bus.g.elapsed*18)
	for w in profile.wheel_map:
		if w.locked or w.blowout_state:wheel(w)
	if effects.cars.has(v):
		var state=effects.cars[v]
		for mat in state.get("lit",[]):
			mat.set_shader_parameter("light_level",0.0 if bus.damage[v].lights_out else bus.g.cycle.light_level)

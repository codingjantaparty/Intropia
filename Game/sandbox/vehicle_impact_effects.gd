extends RefCounted
var sensor
var bus
var g
var pools={}
var audio=[]
var marks=[]
var cursor=0
var cars={}
var debris=[]
var meshes={}
var rng=RandomNumberGenerator.new()
const AUDIO="res://audio/vehicle/"

func setup(service):
	sensor=service
	bus=service.bus
	g=bus.g
	var manifest=JSON.parse_string(FileAccess.get_file_as_string(AUDIO+"manifest.json"))
	for key in manifest:
		var pool=AudioStreamRandomizer.new()
		pool.random_pitch=1.06
		for path in manifest[key]:
			if ResourceLoader.exists(AUDIO+path):pool.add_stream(-1,load(AUDIO+path))
		if pool.streams_count:pools[key]=pool

func sound(key,point):
	if not pools.has(key) or DisplayServer.get_name()=="headless":return
	var node
	for player in audio:
		if not player.playing:
			node=player
			break
	if not node:
		if audio.size()>=16:return
		node=AudioStreamPlayer3D.new()
		g.add_child(node)
		node.max_distance=34
		node.unit_size=5
		audio.append(node)
	node.position=point
	node.stream=pools[key]
	node.play()

func reset():
	for v in cars.keys():repair(v)
	for node in marks:node.hide()
	for node in audio:node.stop()
	for item in debris:item.node.queue_free()
	debris.clear()
	cursor=0

func repair(v):
	if not cars.has(v):return
	var state=cars[v]
	state.body.transform=state.base
	if state.steam:state.steam.queue_free()
	for i in state.materials:state.skin.set_surface_override_material(i,state.materials[i])
	for node in state.dark:node.visible=g.cycle.light_level>.001
	if state.dark:
		g.cycle.apply()
		for other in cars:
			if other!=v:
				for light in cars[other].dark:light.hide()
	for node in marks:
		if v.is_ancestor_of(node):node.hide()
	cars.erase(v)

# Compatibility renderer uses pooled surface meshes instead of Forward+ decals.
func mark(parent,at,normal,scale_by,key,heading=Vector3.ZERO):
	var node
	if marks.size()<sensor.cfg.markLimit:
		node=MeshInstance3D.new()
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end=36
		parent.add_child(node)
		marks.append(node)
	else:
		node=marks[cursor]
		cursor=(cursor+1)%marks.size()
		if node.get_parent()!=parent:node.reparent(parent,false)
	if not meshes.has(key):
		var mesh
		if key=="drop":
			mesh=CylinderMesh.new()
			mesh.radial_segments=7
			mesh.top_radius=.5
			mesh.bottom_radius=.5
			mesh.height=.002
		else:mesh=BoxMesh.new()
		mesh.material=StandardMaterial3D.new()
		mesh.material.albedo_color=Color({"drop":"741c2b","skid":"302d33","dent":"544846","glass":"c7e3e8"}[key])
		meshes[key]=mesh
	node.mesh=meshes[key]
	var x=normal.cross(Vector3.UP if absf(normal.y)<.95 else Vector3.RIGHT).normalized()
	if heading.length_squared()>.001:x=normal.cross(heading).normalized()
	node.global_transform=Transform3D(Basis(x,normal,x.cross(normal))*Basis.from_scale(scale_by),at+normal*.009)
	node.show()

func drop(point):
	var at=point+Vector3(rng.randf_range(-.22,.22),0,rng.randf_range(-.22,.22))
	at.y=g.combat.floor_y(at)
	var size=rng.randf_range(.038,.11)
	mark(g,at,Vector3.UP,Vector3(size,1,size*.78),"drop")

func wall(hit):
	sound("crack",hit.hitPoint)
	mark(instance_from_id(hit.targetId),hit.hitPoint,hit.hitNormal,Vector3(.26,1,.19),"drop")
	g.combat.router.fx.burst("blood_burst",hit.hitPoint,hit.hitNormal)

func skid(v,before):
	var state=cars.get(v)
	if not state:return
	var step=v.position-state.skid_start
	if step.length()<.53 and absf(bus.vehicle_velocity(v).length())>.1:return
	var size=g.Actors.size_of(v)
	for side in [-1,1]:
		var at=(v.position+state.skid_start)*.5+before.basis.x*size.x*.76*side+before.basis.z*size.y*.55
		at.y=g.combat.floor_y(at)
		mark(g,at,Vector3.UP,Vector3(.15,.004,step.length()+.03),"skid",step)
	state.skid_start=v.position

func mirror(v,side):
	var node=RigidBody3D.new()
	var mesh=MeshInstance3D.new()
	mesh.mesh=BoxMesh.new()
	mesh.mesh.size=Vector3(.19,.115,.105)
	mesh.mesh.material=StandardMaterial3D.new()
	mesh.mesh.material.albedo_color=Color("282632")
	var shape=CollisionShape3D.new()
	shape.shape=BoxShape3D.new()
	shape.shape.size=mesh.mesh.size
	node.add_child(mesh)
	node.add_child(shape)
	g.add_child(node)
	var mount=Vector3(side*g.Actors.size_of(v).x,1,-.35)
	if v.get_meta("compact",false):mount=Vector3(side,1.23,-.50)
	node.position=v.to_global(mount)
	node.linear_velocity=v.basis.x*side*2+Vector3.UP*1.8-v.basis.z*3
	node.angular_velocity=Vector3(5,4,9)
	debris.append({"node":node,"time":bus.cfg.debrisSeconds})

func distort(state):
	var body=state.skin
	if not body:return
	for i in body.mesh.get_surface_count():
		var original=body.mesh.surface_get_material(i)
		if not original:continue
		var structural=state.structure!=Vector4.ZERO
		var lens=structural and original.resource_name in ["DRLs","Amber","RedMain","Reflectors","lens","red","amber"]
		if not structural and not original.resource_name in ["Coachwork","Windows","WindowsTrims","Black1","Mirrors","Roof","Amber","DRLs","ivory","window","graphite","lens","body","parts","undercar","material","lgnGascap","taxiSign","taxiSignGlass"]:continue
		var window=original.resource_name in ["Windows","window"]
		var hood=original.resource_name in ["Coachwork","ivory","body"]
		if not structural and window and state.glass==0:continue
		if not structural and not window and not hood and state.left==0 and state.right==0:continue
		if not state.materials.has(i):
			state.materials[i]=body.get_surface_override_material(i)
			var mat=ShaderMaterial.new()
			mat.shader=preload("res://sandbox/impact_glass.gdshader") if window else preload("res://sandbox/impact_body.gdshader")
			mat.set_shader_parameter("paint",original.albedo_color)
			mat.set_shader_parameter("compact",state.skin==state.body)
			if not window:
				mat.set_shader_parameter("hood",hood)
				mat.set_shader_parameter("lens",lens)
				if original.albedo_texture:
					mat.set_shader_parameter("textured",true)
					mat.set_shader_parameter("paint_tex",original.albedo_texture)
				if lens:state.lit.append(mat)
			body.set_surface_override_material(i,mat)
		var current=body.get_surface_override_material(i)
		if lens and current not in state.lit:
			current.set_shader_parameter("lens",true)
			state.lit.append(current)
		current.set_shader_parameter("structure",state.structure)
		current.set_shader_parameter("damage",Vector4(state.dent,state.glass,state.left,state.right))
		current.set_shader_parameter("side",float(state.side))

func ensure_state(v):
	var body=v.get_node("Body")
	if not cars.has(v):
		var skin=body if body is MeshInstance3D else body.get_node_or_null("Sedan")
		cars[v]={"body":body,"skin":skin,"base":Transform3D.IDENTITY,"materials":{},"dark":[],"steam":null,
			"lit":[],"structure":Vector4.ZERO,"left":0,"right":0,"glass":0,"dent":0.0,"side":0,"jolt":0.0,"remaining":0.0,"steam_time":0.0}
	return cars[v]

func impact(e,params):
	var v=e.vehicle
	var p=e.profile
	var fx=g.combat.router.fx
	var d=bus.damage[v]
	var size=g.Actors.size_of(v)
	var state=ensure_state(v)
	var body=state.body
	state.skid_start=v.position
	state.jolt=params.jolt
	state.remaining=.34
	state.side=e.side
	sound("body",e.point)
	if p.get("crack",false):
		sound("crack",e.point)
		bus.barks.say(e.actor,"collision_pain")
	if e.tier>=3:
		for i in range(e.tier-2):fx.burst("blood_burst",e.point+Vector3.UP*(.78+i*.15),e.dir)
		sound("metal",v.position)
	if e.auto_brake and e.tier>=2:sound("skid",v.position)
	if e.manual or e.actor==g.player:
		g.combat.router.shake=g.combat.router.config.shakeSeconds
		g.combat.router.intensity=params.jolt*10
	if p.has("mirror") and (d.profile.has_left_mirror if e.side<0 else d.profile.has_right_mirror):
		var key="left" if e.side<0 else "right"
		if p.mirror==2 and state[key]<2:mirror(v,e.side)
		state[key]=maxi(state[key],p.mirror)
		fx.burst("sparks",v.position+v.basis.x*e.side*size.x+Vector3.UP,v.basis.x*e.side)
	if p.has("dent"):
		state.dent=maxf(state.dent,p.dent)
		if not state.skin or e.reverse:
			var normal=v.basis.z*(1 if e.reverse else -1)
			mark(body,v.position+normal*(size.y-.02)+Vector3.UP*.56,normal,Vector3(.38,.012,.13),"dent")
	if p.has("glass"):
		d.glass=true
		state.glass=maxi(state.glass,p.glass)
		sound("glass",v.position)
		fx.burst("glass_shatter",v.position+Vector3.UP*1.18-v.basis.z*.72,Vector3.UP)
		if not state.skin:
			var at=v.to_global(Vector3(.08,1.13,-size.y*.68))
			mark(body,at,-v.basis.z,Vector3(.22,1,.15),"drop")
			for i in 5:
				var direction=v.basis.x.rotated(v.basis.z,i*TAU/5)
				mark(body,at+direction*.09,-v.basis.z,Vector3(.009,.003,.18),"glass",direction)
	if e.tier>=2:distort(state)
	if p.get("steam",false):
		if not state.steam:state.steam=d.plume(Color(1,1,1,.34),12,.4)
		state.steam.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		state.steam.mesh.material.albedo_color=Color(.83,.86,.9,.16)
		state.steam.scale_amount_min=.11
		state.steam.spread=25
		state.steam.position.y=1.24 if v.get_meta("compact",false) else 1.02
		state.steam.mesh.material.vertex_color_use_as_albedo=false
		state.steam.scale_amount_max=.22
		state.steam.emitting=true
		state.steam_time=2.2
	if p.get("lightsOut",false):
		d.lights_out=true
		for node in v.find_children("*","Node3D",true,false):
			if node is Sprite3D or node is SpotLight3D or (node is MeshInstance3D and node.material_override==g.cycle.pool_material):
				node.hide()
				state.dark.append(node)

func tick(dt):
	for item in debris.duplicate():
		item.time-=dt
		if item.time<=0:
			item.node.queue_free()
			debris.erase(item)
	for v in cars:
		var state=cars[v]
		for node in state.dark:node.hide()
		if state.steam_time>0:
			state.steam_time-=dt
			if state.steam_time<=0:state.steam.emitting=false
		if state.remaining<=0:continue
		state.remaining=maxf(0,state.remaining-dt)
		if not (g.driving and v==g.car and g.chassis):
			var kick=state.jolt*sin(state.remaining*36)*state.remaining/.34
			state.body.transform=state.base
			state.body.rotate_object_local(Vector3.RIGHT,kick*.52)
			state.body.rotate_object_local(Vector3.FORWARD,kick*state.side)
			state.body.rotate_object_local(Vector3.UP,kick*state.side*.45)


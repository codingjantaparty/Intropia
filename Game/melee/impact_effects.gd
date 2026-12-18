extends Node3D
var config
var manifest
var streams={}
var marks=[]
var bursts=[]
var played=[]
var voices=[]
var rng=RandomNumberGenerator.new()
var colors={"blood_burst":"9e1531","sparks":"ffcd51","concrete_dust":"c7b59c","paint_chips":"ffbd32","glass_shatter":"bceefa"}
var burst_count=0
var blood_count=0
var splatter_count=0

func setup(settings):
	config=settings
	manifest=JSON.parse_string(FileAccess.get_file_as_string("res://melee/audio_manifest.json"))
	for id in manifest:
		var entry=manifest[id]
		if entry.path!="" and ResourceLoader.exists(entry.path):streams[id]=load(entry.path)
		else:streams[id]=synth(entry)

func synth(entry):
	var wav=AudioStreamWAV.new()
	wav.format=AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate=16000
	var kind=entry.synth
	var voice=kind in ["shout","grunt","groan"]
	var duration=.42 if voice else (.33 if kind in ["glass","clang"] else .19)
	var bytes=PackedByteArray()
	bytes.resize(int(duration*wav.mix_rate)*2)
	var filtered=0.0
	var phase=0.0
	for i in int(bytes.size()/2):
		var t=float(i)/wav.mix_rate
		var u=t/duration
		var noise=rng.randf_range(-1,1)
		filtered=lerpf(filtered,noise,.19)
		phase+=TAU*entry.hz*(1.19-.48*u+.08*sin(21*t))/wav.mix_rate
		var sample=(.74*sin(phase)+filtered)*exp(-6*u)
		if voice:
			sample=(.42*sin(phase)+.24*sin(2*phase)+.19*sin(3*phase)+.13*sin(5*phase)+filtered*.29)*pow(sin(PI*u),.65)
		elif kind=="whoosh":sample=filtered*sin(PI*u)
		elif kind=="crack":sample=noise*(.78*exp(-125*t)+.62*exp(-174*absf(t-.034)))
		elif kind in ["clang","glass"]:
			var a=t*entry.hz*TAU
			sample=(.42*sin(a)+.28*sin(2.31*a)+.18*sin(3.86*a))*exp(-3.8*u)+noise*.19*exp(-25*u)
		elif kind=="stone":sample+=noise*.39*exp(-9*u)
		elif kind=="door":sample+=sin(phase*2.6)*.23*exp(-4*u)
		bytes.encode_s16(i*2,int(clampf(sample,-1,1)*27000))
	wav.data=bytes
	return wav

func sound(pool,point,speed):
	var id=pool[rng.randi_range(0,pool.size()-1)]
	played.append(id)
	if played.size()>96:played.pop_front()
	if DisplayServer.get_name()=="headless":return streams[id].get_length()
	var node=AudioStreamPlayer3D.new()
	add_child(node)
	node.global_position=point
	node.stream=streams[id]
	node.pitch_scale=rng.randf_range(1-config.pitchVariation,1+config.pitchVariation)
	node.unit_size=5
	node.max_distance=32
	node.volume_db=linear_to_db(clampf(.4+speed*.065,.4,1.0))
	node.finished.connect(node.queue_free)
	node.play()
	voices.append(node)
	if voices.size()>24:
		var old=voices.pop_front()
		if is_instance_valid(old):old.queue_free()
	return node.stream.get_length()/node.pitch_scale

func burst(kind,p,d):
	if kind=="none":return
	burst_count+=1
	if kind=="blood_burst":blood_count+=1
	if DisplayServer.get_name()=="headless":return
	var emitter=GPUParticles3D.new()
	emitter.emitting=false
	emitter.one_shot=true
	emitter.explosiveness=.99
	emitter.amount=18
	emitter.lifetime=.44
	var process=ParticleProcessMaterial.new()
	process.direction=d
	process.spread=34
	process.gravity=Vector3.DOWN*9.81
	process.initial_velocity_min=1.3
	process.initial_velocity_max=4.2
	process.scale_min=.35
	process.scale_max=1.16
	emitter.process_material=process
	var mesh=BoxMesh.new()
	mesh.size=Vector3(.021,.026,.018)
	if kind=="concrete_dust":mesh.size*=1.75
	mesh.material=StandardMaterial3D.new()
	mesh.material.albedo_color=Color(colors[kind])
	mesh.material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	emitter.draw_pass_1=mesh
	add_child(emitter)
	emitter.global_position=p
	emitter.finished.connect(emitter.queue_free)
	emitter.emitting=true
	bursts.append(emitter)
	if bursts.size()>16:
		var old=bursts.pop_front()
		if is_instance_valid(old):old.queue_free()

# Surface-aligned mesh decals also work with Godot's Compatibility renderer.
func mark(kind,hit):
	if kind=="none" or not hit:return
	var node=MeshInstance3D.new()
	var target=instance_from_id(hit.targetId)
	target.add_child(node)
	var normal=hit.hitNormal
	var x=normal.cross(Vector3.UP if absf(normal.y)<.95 else Vector3.RIGHT).normalized()
	node.global_transform=Transform3D(Basis(x,normal,x.cross(normal)),hit.hitPoint+normal*.006)
	var mesh=ImmediateMesh.new()
	var mat=StandardMaterial3D.new()
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	mat.roughness=1
	mat.albedo_color=Color({"blood_splatter":"701428","wall_crack":"483c38","metal_scuff":"9a9995","car_dent":"5e514b"}[kind])
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES,mat)
	mesh.surface_set_normal(Vector3.UP)
	var blood=kind=="blood_splatter"
	if blood:splatter_count+=1
	for j in (15 if blood else 5):
		var center=Vector3.ZERO
		if j and blood:center=Vector3(rng.randf_range(-.17,.17),0,rng.randf_range(-.14,.14))
		var radius=(.084 if not j else rng.randf_range(.006,.024)) if blood else .063
		var turn=rng.randf_range(-PI,PI)
		for i in 9:
			mesh.surface_add_vertex(center)
			for k in [i,i+1]:
				var a=k*TAU/9
				var v=Vector3(cos(a),0,sin(a)*(1 if blood else .09))
				mesh.surface_add_vertex(center+v.rotated(Vector3.UP,turn)*radius*rng.randf_range(.72,1.19))
	mesh.surface_end()
	node.mesh=mesh
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marks.append(node)
	if marks.size()>config.maxMarks:marks.pop_front().queue_free()



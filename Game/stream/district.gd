extends Node3D
# Only the skyline, road bed and compact collision proxies span the entire map.
const Kit=preload("res://kit.gd")
const PATH="res://stream/gulabpur.bin"
const PREFETCH=9.0
const RETAIN=6.0
const STEP=2.0
var game
var size_m
var index
var live={}
var supports={}
var pending=[]
var worker=-1
var ready_cells=[]
var last=Vector2.INF
var radius=42.0
var loads=0
var evictions=0
var visible_count=0

func setup(host):
	game=host
	var f=FileAccess.open(PATH,FileAccess.READ)
	f.seek(f.get_64())
	var meta=f.get_var()
	size_m=meta[0]
	index=meta[1]
	game.combat.world.boxes=meta[3]
	for shape in meta[3]:
		if shape.has("support"):
			var at=shape.center.slide(Vector3.UP)
			supports[shape.support]={"at":at,"shape":shape,"broken":false,"root":null}
	game.combat.world.build_grid()
	make_cell(meta[2])
	quality(game.quality)

func quality(level):
	radius=[30.0,36.0,42.0][level]
	last=Vector2.INF

func distance_to_cell(key,point):
	var delta=(point-(Vector2(key)+Vector2(.5,.5))*size_m).abs()-Vector2.ONE*size_m*.5
	return delta.max(Vector2.ZERO).length()

func make_cell(data):
	var kit=Kit.new(self)
	var root=kit.node
	for kind in data.batches:
		var buffer=data.batches[kind]
		var mm=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.use_colors=true
		mm.mesh=Kit.meshes[kind]
		mm.instance_count=buffer.size()/16
		mm.buffer=buffer
		var draw=MultiMeshInstance3D.new()
		draw.multimesh=mm
		if kind in ["lit","light","lamp","window"]:draw.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(draw)
	for sign_data in data.signs:
		var label=kit.sign_at(0,0,0,sign_data[1],sign_data[2]*64,sign_data[3])
		label.transform=sign_data[0]
	for at in data.lights:
		if supports.has(at):add_support(root,at)
		else:game.cycle.add_lamp(root,at)
	return root

# The worker owns its file handle and produces data only. All scene changes run
# on the main thread after joining it, including disposal on a teleport.
func read_cells(keys):
	var file=FileAccess.open(PATH,FileAccess.READ)
	for key in keys:
		file.seek(index[key])
		ready_cells.append([key,file.get_var()])

func join_worker():
	if worker!=-1:
		WorkerThreadPool.wait_for_task_completion(worker)
		worker=-1

func _exit_tree():
	join_worker()

func update_at(pos,force=false):
	var point=Vector2(pos.x,pos.z)
	if worker!=-1 and (force or WorkerThreadPool.is_task_completed(worker)):join_worker()
	if force:
		pending.clear()
		ready_cells.clear()
	if force or last.distance_squared_to(point)>=STEP*STEP:
		last=point
		visible_count=0
		for key in live.keys():
			var d=distance_to_cell(key,point)
			var root=live[key]
			if d>radius+PREFETCH+RETAIN:
				game.cycle.release_lamps(root)
				root.hide()
				root.queue_free()
				live.erase(key)
				evictions+=1
			else:
				root.visible=d<=radius
				if root.visible:visible_count+=1
		pending.clear()
		for key in index:
			if not live.has(key) and distance_to_cell(key,point)<=radius+PREFETCH:pending.append(key)
		pending.sort_custom(func(a,b):return distance_to_cell(a,point)<distance_to_cell(b,point))
	if worker!=-1:return
	if force and not pending.is_empty():read_cells(pending)
	var budget=ready_cells.size() if force else 2
	while budget>0 and not ready_cells.is_empty():
		var pair=ready_cells.pop_front()
		var key=pair[0]
		var d=distance_to_cell(key,point)
		if d>radius+PREFETCH+RETAIN or live.has(key):continue
		var root=make_cell(pair[1])
		live[key]=root
		root.visible=d<=radius
		if root.visible:visible_count+=1
		loads+=1
		budget-=1
	if not ready_cells.is_empty():return
	pending=pending.filter(func(key):return not live.has(key))
	if not pending.is_empty():
		worker=WorkerThreadPool.add_task(read_cells.bind(pending.duplicate()))
		pending.clear()


# The streetlight and pole share the streaming cell and one breakable state.
# Keep only the compact proxy when its graphics are unloaded.
func add_support(parent,light):
	var support=supports[light]
	var root=Node3D.new()
	parent.add_child(root)
	root.position=support.at
	root.set_meta("support",true)
	support.root=root
	var arm=(light-support.at).slide(Vector3.UP)
	var k=Kit.new(root)
	k.frame.basis=Basis(Vector3.UP,atan2(-arm.z,arm.x))
	k.put(0,3.65,0,.19,7.3,.19,"655458")
	k.put(0,6.7,0,1.65,.14,.12,"544951")
	k.bar(Vector3(0,5,0),Vector3(1.75,5.97,0),.085,"685965")
	k.put(1.8,6.04,0,.87,.11,.43,"655458")
	k.put(1.8,5.95,0,.79,.09,.35,"eee7d7","lamp")
	k.finish()
	game.cycle.add_lamp(root,light-support.at)
	root.visible=not support.broken

func break_support(support,velocity):
	if support.broken:return
	support.broken=true
	support.shape.broken=true
	var root=support.root
	if not is_instance_valid(root):return
	root.hide()
	var body=RigidBody3D.new()
	game.add_child(body)
	body.position=support.at+Vector3.UP*3.65
	body.collision_layer=0
	var collider=CollisionShape3D.new()
	collider.shape=BoxShape3D.new()
	collider.shape.size=Vector3(.19,7.3,.19)
	body.add_child(collider)
	var pole=root.get_child(0).duplicate()
	body.add_child(pole)
	pole.position=Vector3.DOWN*3.65
	body.apply_impulse(velocity.limit_length(6),Vector3.DOWN*2.9)
	game.city.impacts.effects.debris.append({"node":body,"time":game.city.cfg.debrisSeconds})

func repair_supports():
	for support in supports.values():
		if not support.broken:continue
		support.broken=false
		support.shape.broken=false
		if is_instance_valid(support.root):support.root.show()

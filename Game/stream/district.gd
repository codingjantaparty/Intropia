extends Node3D
# Builds and manages the 600 m x 600 m Ultimate Social Town island world.
const Island=preload("res://island/map.gd")
const Builder=preload("res://island/builder.gd")
const Manager=preload("res://stream/world_manager.gd")
var game
var builder:Node3D
var world_manager:Node3D
var live={}
var index={}
var supports={}
var support_grid={}
var radius=140.0
var loads=1
var evictions=0
var visible_count=1

func setup(host,loading=null):
	game=host
	Island.surface(self)
	builder=Builder.new()
	add_child(builder)
	await builder.build(host,loading)
	game.combat.world.boxes=[]
	game.combat.world.build_grid()
	quality(game.quality)

func setup_manager(host):
	world_manager=Manager.new()
	add_child(world_manager)
	world_manager.setup(host)
	world_manager.apply_quality(host.quality)
	loads=world_manager.chunk_loads

func quality(level):
	radius=[90.0,120.0,150.0][level]
	if builder and builder.has_method("apply_quality"):
		builder.apply_quality(level)
	if world_manager:
		world_manager.apply_quality(level)

func join_worker():
	if world_manager:
		world_manager.join_worker()

func update_at(p,force=false):
	if world_manager:
		world_manager.update_at(p,force)
		var cs=world_manager.chunk_summary()
		loads=cs.loads
		evictions=cs.unloads
		visible_count=cs.loaded

func break_support(_support,_velocity):
	pass

func repair_supports():
	pass

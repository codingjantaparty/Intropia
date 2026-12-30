extends Node3D
# Builds and manages the 600 m x 600 m Ultimate Social Town island world.
const Island=preload("res://island/map.gd")
const Builder=preload("res://island/builder.gd")
var game
var builder:Node3D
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

func quality(level):
	radius=[90.0,120.0,150.0][level]

func join_worker():
	pass

func update_at(_pos,_force=false):
	pass

func break_support(_support,_velocity):
	pass

func repair_supports():
	pass

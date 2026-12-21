extends Node
# Adapter between a LimboAI task, Godot pathfinding and the existing NPC rig.
var game
var actor
var brain
var nav=NavigationAgent3D.new()
var tree=BTPlayer.new()
var points=[]
var arrivals=0
var longest_path=0
var walking=false
var stride=0.0

func setup(host,n,goal,speed):
	points=[n.position,goal]
	bind_actor(host,n,speed,preload("res://navigation/patrol.tres"))
	nav.avoidance_enabled=true

func bind_actor(host,n,speed,behavior):
	game=host
	actor=n
	brain=game.combat.brain(actor)
	actor.add_child(self)
	actor.add_child(nav)
	nav.radius=.35
	nav.height=1.8
	nav.path_desired_distance=.55
	nav.target_desired_distance=.32
	nav.max_speed=speed
	nav.neighbor_distance=5
	nav.time_horizon_agents=1.1
	nav.max_neighbors=8
	nav.avoidance_priority=.7 if n.get_meta("kind")==game.Actors.OFFICER else .5
	nav.velocity_computed.connect(move_safe)
	tree.update_mode=BTPlayer.MANUAL
	tree.agent_node=NodePath("..")
	add_child(tree)
	tree.owner=host
	tree.behavior_tree=behavior

func begin_leg(index):
	walking=true
	nav.target_position=points[index]

func follow_path():
	var next=nav.get_next_path_position()
	longest_path=maxi(longest_path,nav.get_current_navigation_path().size())
	if nav.is_navigation_finished():
		if not nav.is_target_reached():return false
		arrivals+=1
		return true
	var d=(next-actor.position).slide(Vector3.UP)
	nav.velocity=d.normalized()*nav.max_speed
	return false

func stop_walking():
	walking=false
	nav.velocity=Vector3.ZERO
	game.Actors.walk(actor,0,0)

func move_safe(velocity):
	if not walking or brain.busy():return
	var before=actor.position
	var offset=velocity.slide(Vector3.UP)*get_physics_process_delta_time()
	brain.move_by(offset)
	if actor.position==before:
		# Slide along a blocked edge instead of pushing diagonally into it.
		brain.move_by(Vector3(offset.x,0,0))
		brain.move_by(Vector3(0,0,offset.z))
	var step=actor.position-before
	actor.position.y=game.combat.floor_y(actor.position)
	if step.length_squared()<.000001:return
	actor.rotation.y=lerp_angle(actor.rotation.y,atan2(-step.x,-step.z),.23)
	stride+=step.length()*5
	game.Actors.walk(actor,stride,clampf(step.length()/get_physics_process_delta_time()*.27,.25,.7))


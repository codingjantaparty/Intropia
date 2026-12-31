extends SceneTree
# godot --headless --path Game --script res://perf/club_base_check.gd
const Club=preload("res://island/club_nova/blockout.gd")
const State=preload("res://net/player_state.gd")
var game
var checks=0

func _initialize():run.call_deferred()

func follow(route:Array):
	var previous:Vector2=route[0]
	for target in route:
		var count=maxi(1,ceili(previous.distance_to(target)/.14))
		for i in range(1,count+1):
			var p=previous.lerp(target,float(i)/count)
			var point=Club.FRAME*Vector3(p.x,0,p.y)
			assert(game.free_walk(point),"Blocked at local "+str(p)+" from height "+str(game.ground))
			game.pos=point
			var h=game.combat.floor_y(Vector3(point.x,game.ground,point.z))
			assert(absf(h-game.ground)<.16,"Uneven rise at "+str(p))
			game.ground=h
			checks+=1
		previous=target

func check_height(x:float,y:float,z:float,result:int):
	var frame=State.initial({"slot":0,"key":20})
	frame[2]=x
	frame[3]=y
	frame[4]=z
	var guard=State.new(frame.duplicate())
	frame[1]=1
	assert(guard.validate(frame)==result)

func run():
	check_height(174.,7.63,56.,State.VALID)
	check_height(196.,6.94,66.,State.VALID)
	check_height(174.,8.5,56.,State.INVALID)
	check_height(0.,6.94,22.,State.INVALID)
	print("PASS local host gallery, balcony and world height limits")
	game=preload("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	await physics_frame
	await physics_frame
	assert(game.pos==(Club.START if Club.start_here else Vector3(0,0,22)))
	var builder=game.district.builder
	assert(builder.dance_rings.size()>=2)
	assert(builder.nearest_ride(Vector3(147,.64,36))=="club")
	builder.use_ride("club")
	assert(builder.club_boost>0.)
	assert(game.clear_at(Vector3(231,0,36),.4),"Removed DJ stage still blocks walking")
	assert(game.clear_at(Vector3(198,0,-4),.4),"Removed wall still blocks walking")
	assert(not game.clear_at(Vector3(150.25,.64,38.95),.3),"Entrance frame has no collision")
	var lower=0
	var upper=0
	for seat in game.hangouts.seats:
		if not seat or seat.label not in ["Booth","Bar stool"]:continue
		assert(absf(game.combat.floor_y(seat.pos)-seat.pos.y)<.01)
		if seat.pos.y>6.:upper+=1
		else:lower+=1
	assert(lower==35 and upper==28)
	print("PASS one club, working floor rings, clear former footprint, ",lower," downstairs seats and ",upper," gallery seats")
	assert(game.find_children("Club Nova","Node3D",true,false).size()==1)
	follow([Vector2(0,49.5),Vector2(0,-15.5)])
	assert(absf(game.ground-1.64)<.01)
	follow([Vector2(0,-15.5),Vector2(0,11)])
	for side in [-1,1]:
		var x=15.325*side
		var outer=20.68*side
		var stairs=[Vector2(0,11),Vector2(x,11),Vector2(x,-6.72)]
		follow(stairs)
		assert(absf(game.ground-6.94)<.01)
		var rear=[Vector2(x,-6.72),Vector2(outer,-6.72),Vector2(outer,-23.88),
				Vector2(31.14*side,-23.88),Vector2(31.14*side,-7)]
		follow(rear)
		assert(absf(game.ground-6.94)<.01)
		rear.reverse()
		follow(rear)
		var balcony=[Vector2(x,-6.72),Vector2(outer,-6.72),Vector2(outer,23.6)]
		follow(balcony)
		assert(absf(game.ground-6.94)<.01)
		assert(not game.free_walk(Club.FRAME*Vector3(outer,0,24.73)))
		follow([Vector2(outer,23.6),Vector2(outer,10.71),Vector2(0,10.71),Vector2(0,8.05)])
		assert(not game.free_walk(Club.FRAME*Vector3(0,0,7.55)))
		follow([Vector2(0,8.05),Vector2(0,10.71),Vector2(outer,10.71),Vector2(outer,-6.72),Vector2(x,-6.72)])
		stairs.reverse()
		follow(stairs)
		assert(absf(game.ground-.64)<.01)
	follow([Vector2(0,11),Vector2(0,49.5)])
	assert(game.ground==0.)
	print("PASS front steps, reception, dance floor, stage, both stairs, observation rail, front and rear terraces, exit. Samples ",checks)
	game.queue_free()
	for i in 4:await process_frame
	quit()

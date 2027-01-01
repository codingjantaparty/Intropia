extends SceneTree
# godot --headless --path Game --script res://perf/cafe_check.gd
const Cafe=preload("res://island/cafe/cafe.gd")
var game
var reachable={}
var visiting=[]
var examined={}
var samples=0

func _initialize():run.call_deferred()

func follow(a:Vector2,b:Vector2):
	var steps=ceili(a.distance_to(b)/.115)
	for i in steps+1:
		var p=a.lerp(b,float(i)/steps)
		var point=Cafe.FRAME*Vector3(p.x,0,p.y)
		assert(game.free_walk(point),"Blocked route at "+str(p))
		var h=game.combat.floor_y(point)
		assert(absf(game.ground-h)<.17,"Unexpected rise at "+str(p))
		game.pos=point
		game.ground=h
		samples+=1

# Only count chairs selectable from open space connected to the porch.
func visit(cell:Vector2i):
	if examined.has(cell):return
	examined[cell]=true
	var p=Vector2(cell)*.2
	if absf(p.x)>20. or p.y< -12.45 or p.y>18.5:return
	var pt=Cafe.FRAME*Vector3(p.x,0,p.y)
	pt.y=game.combat.floor_y(pt)
	if not game.clear_at(pt,.34,pt.y>.25):return
	visiting.append(cell)
	var idx=game.hangouts.nearest(pt)
	if idx>=0 and not reachable.has(idx):reachable[idx]=pt

func run():
	game=preload("res://main.tscn").instantiate()
	root.add_child(game)
	game.process_mode=Node.PROCESS_MODE_DISABLED
	await physics_frame
	await physics_frame
	assert(game.find_children("Garden Cafe","Node3D",true,false).size()==1)
	assert(game.pos==(Cafe.START if Cafe.start_here else Vector3(0,0,22)))
	assert(Cafe.FRAME.basis.z.dot(-Cafe.ORIGIN.normalized())>.99999)
	game.ground=.5
	follow(Vector2(0,Cafe.END+.6),Vector2(0,-3.7))
	assert(is_equal_approx(game.ground,Cafe.FLOOR))
	follow(Vector2(0,-3.7),Vector2(0,12))
	follow(Vector2(0,12),Vector2(0,9.56))
	follow(Vector2(0,9.56),Vector2(7.22,9.56))
	for s in [-1,1]:
		var side=14. if s==1 else -15.
		game.ground=Cafe.PATIO
		follow(Vector2(side,11),Vector2(side,-11.49))
		follow(Vector2(side,-11.49),Vector2(0,-11.49))
	for wall in [Vector3(0,.32,-4.84),Vector3(-11.82,.32,3),Vector3(11.82,.32,4),Vector3(5.4,.32,8.82)]:
		assert(not game.clear_at(Cafe.FRAME*wall,.34,true))
	print("PASS entrance, plaza path, counter, side ramp, glazing and rear path. Samples ",samples)
	visit(Vector2i(0,70))
	while visiting:
		var c=visiting.pop_back()
		for d in [Vector2i.UP,Vector2i.DOWN,Vector2i.RIGHT,Vector2i.LEFT]:visit(c+d)
	var total=0
	var inside=0
	var missed=0
	var exercised={}
	for i in game.hangouts.seats.size():
		var seat=game.hangouts.get_seat(i)
		if not seat or not seat.get("cafe",false):continue
		total+=1
		if seat.pos.y>.2:inside+=1
		if not reachable.has(i):
			print("No connected approach to ",i," ",seat.label," ",seat.pos*Cafe.FRAME)
			missed+=1
			continue
		assert(absf(seat.pos.y-game.combat.floor_y(seat.pos))<.002)
		var key=seat.label+str(seat.pos.y)
		if exercised.has(key):continue
		exercised[key]=true
		var at=reachable[i]
		game.ground=at.y
		game.pos=at.slide(Vector3.UP)
		game.player.position=at
		game.try_solo_sit()
		assert(game.solo_action.index==i)
		game.solo_action.start-=3000
		game.update_solo_emote(.016)
		assert(game.player.position.distance_to(seat.pos)<.6)
		if seat.has("chair_node") and DisplayServer.get_name()!="headless":
			var chair=seat.chair_node
			assert(chair.batch.get_instance_transform(chair.index).origin.distance_to(chair.position)<.001)
		game.stop_solo_emote()
		assert(game.player.position.distance_to(at)<.01)
	print("Cafe seats ",total," indoor ",inside," outdoor ",total-inside," unreachable ",missed)
	assert(total>=54 and not missed and exercised.size()==4)
	print("PASS connected seating and sit / stand on both levels")
	game.queue_free()
	for i in 5:await process_frame
	quit()

extends "res://perf/npc_fixture.gd"
func _ready():
	super._ready()
	test=true
	call_deferred("check")

func scenario(index,person,distance):
	reset()
	for actor in combat.targets:actor.hide()
	for vehicle in fleet:vehicle.hide()
	var v=traffic[index]
	v.show()
	var t=city.traffic[v]
	t.personality="NORMAL"
	t.horns=0
	# Start on South Avenue, clear of the island's central fountain.
	v.position=Vector3(t.lane,0,125)
	player.visible=person==player
	person.show()
	person.position=v.position-v.basis.z*distance
	pos=person.position if person==player else Vector3.ZERO
	return t

func run_pass(t,person,hz):
	var dt=1.0/hz
	var v=t.v
	var steered=false
	var merged=false
	var reversed=false
	var pass_started=false
	var previous=v.transform
	for i in 24*hz:
		t.tick(dt)
		var step=v.position-previous.origin
		var yaw=acos(clampf(previous.basis.z.dot(v.basis.z),-1,1))
		assert(step.length()<=dt*city.cfg.trafficSpeed*1.25+.0001)
		assert(yaw<=dt*1.2+.001)
		if step.length()<.00001:assert(yaw<.001)
		var local=v.to_local(person.position)
		var edge=(Vector2(absf(local.x),absf(local.z))-t.half).max(Vector2.ZERO)
		assert(edge.length()>=.38)
		var rear=v.position+v.basis.z*t.axle
		var before=previous.origin+previous.basis.z*t.axle
		assert(absf((rear-before).dot(previous.basis.x))<.005)
		if t.state=="BLOCKED" and t.speed==0:assert(is_equal_approx(v.position.x,t.lane))
		if t.state=="PASS":pass_started=true
		if absf(v.basis.z.x)>.15:steered=true
		if t.speed<0:reversed=true
		if t.state=="MERGE":
			assert(local.z>t.half.y)
			merged=true
		if merged and t.state=="CRUISE":break
		previous=v.transform
	assert(t.horns>=3 and steered and merged and pass_started)
	assert(is_equal_approx(v.position.x,t.lane) and absf(v.basis.z.x)<.001)
	return reversed

func check():
	for hz in [30,60,120]:
		assert(run_pass(scenario(6,player,4),player,hz))
		assert(not run_pass(scenario(7,people[0],14),people[0],hz))
		run_pass(scenario(2,people[0],9),people[0],hz)
	print("PASS player, NPC, car and taxi passes at 30/60/120 Hz including close reverse and straight merge")
	var t=scenario(6,player,4)
	var obstacle=traffic[7]
	obstacle.show()
	obstacle.position=t.v.position+Vector3(2.6,0,-4)
	var outer=traffic[5]
	outer.show()
	outer.position=t.v.position+Vector3(-2.6,0,-4)
	for i in 600:t.tick(1.0/60)
	assert(t.state=="BLOCKED" and t.speed==0 and is_equal_approx(t.v.position.x,t.lane))
	outer.hide()
	obstacle.hide()
	for i in 600:
		t.tick(1.0/60)
		if t.state=="PASS" and t.progress>1:break
	assert(t.state=="PASS")
	var extra=people[1]
	extra.position=t.pose_at(t.progress+4).origin
	extra.show()
	for i in 240:t.tick(1.0/60)
	assert(t.speed==0 and t.fits(t.v.transform,.04))
	extra.hide()
	for i in 600:t.tick(1.0/60)
	assert(t.state=="CRUISE" and is_equal_approx(t.v.position.x,t.lane))
	print("PASS occupied lane waits, second pedestrian interrupts and traffic resumes")
	t=scenario(6,player,4)
	obstacle.show()
	obstacle.position=t.v.position+Vector3.BACK*5.9
	for i in 500:t.tick(1.0/60)
	assert(t.state=="BLOCKED" and t.speed==0)
	player.position.x+=5
	for i in 60:t.tick(1.0/60)
	assert(t.state=="CRUISE" and t.speed>0 and t.offset==0)
	print("PASS rear obstruction prevents backing, early clearance resumes straight ahead")
	t=scenario(6,player,4)
	for i in 420:t.tick(1.0/60)
	assert(t.speed<0)
	player.position.x+=5
	var here=t.v.position
	t.tick(.016)
	assert(t.v.position.distance_to(here)<.03 and t.speed==0 and t.offset==0)
	print("PASS blocker clearing during reverse cancels safely")
	get_tree().quit()


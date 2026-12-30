extends "res://main.gd"
# Only the standalone NPC regression scenes use this population.
# The perf directory is excluded from the player build.
func setup_fleet():
	super.setup_fleet()
	city.simulate_npcs=true
	for i in traffic.size():
		Actors.driver(traffic[i],0 if i<6 else i-6)
	for i in 12:
		people.append(Actors.human(self,Actors.civilian_kind(i)))
	street_life(0)

func reset_fleet():
	for vehicle in traffic:
		vehicle.get_node("Driver").show()
		if vehicle.has_meta("init"):vehicle.remove_meta("init")
		if vehicle.has_node("Body"):vehicle.get_node("Body").transform=Transform3D.IDENTITY
	street_life(0)

func _physics_process(dt):
	if not paused and not test and not studio:street_life(dt)
	super._physics_process(dt)

func street_life(dt):
	if dt>0:city.begin_traffic_scan()
	for i in traffic.size():
		var r=traffic[i]
		if parked.has(r):continue
		var side=1 if i%2 else -1
		var x=side*4.25
		if not r.has_meta("init"):
			r.position=Vector3(x,0,PARKING_Z[i])
			r.rotation.y=PI if side>0 else 0
			r.set_meta("init",true)
		if dt<=0:continue
		if not r.visible:continue
		var brain=city.traffic[r]
		if r.position.distance_squared_to(pos)>36*36 and brain.panic<=0 and brain.state=="CRUISE":
			brain.sleep_time+=dt
			if brain.sleep_time<.1:continue
			brain.tick(brain.sleep_time)
		else:brain.tick(dt+brain.sleep_time)
		brain.sleep_time=0
	if dt>0:
		city.end_traffic_scan()
		return
	for i in people.size():
		var npc=people[i]
		var a=i*TAU/maxf(1,people.size())
		var patrol=Vector3(cos(a)*20.0,0.0,sin(a)*20.0) if i<8 else Vector3((-12.0 if i%2 else 12.0),0.0,130.0+(i-8)*22.0)
		if not clear_at(patrol,.3):patrol=Vector3(0,0,22)
		npc.position=patrol
		npc.rotation.y=atan2(-patrol.x,-patrol.z)
		Actors.walk(npc,i*1.3,0.35)


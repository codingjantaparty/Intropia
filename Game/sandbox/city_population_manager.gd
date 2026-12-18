extends RefCounted
class_name CityPopulationManager
var g
var c
var bus
var units=[]
var patrol=preload("res://sandbox/patrol_car.gd").new()
var wait=0.0
var walkers=[]
var ped_count=0
var car_count=0
var recycled=0
var spawned=0
var original={}

func _init(city):
	bus=city
	g=city.g
	c=city.cfg
	patrol.setup(bus)
	walkers=g.people.duplicate()
	for n in walkers:original[n]=g.combat.brain(n).home

func hide_actor(n):
	n.hide()
	g.combat.world.hurtboxes.erase(n.get_instance_id())
	g.combat.brain(n).melee.cancel()

func wake(n,point):
	var ai=g.combat.brain(n)
	ai.home=Transform3D(Basis.IDENTITY,point)
	ai.reset()
	n.show()

func reset():
	for n in walkers:
		if original.has(n):wake(n,original[n].origin)
		else:hide_actor(n)
	for v in g.traffic:v.show()
	patrol.hide()
	wait=0

func outside(point):
	return not g.cam.is_position_in_frustum(point+Vector3.UP) and not g.cam.is_position_in_frustum(point)

func ring(point):
	var distance=point.distance_to(g.pos)
	return distance>=c.minSpawnRadius and distance<=c.maxSpawnRadius and outside(point)

func spot(lane=null):
	for i in 96:
		var x=lane if lane!=null else [-44,-8,8,44].pick_random()
		var at=Vector3(x,0,randf_range(-c.roadEnd,c.roadEnd))
		if lane==null and randf()<.5:at=Vector3(at.z,0,x)
		if lane!=null and absf(at.z)>c.roadEnd-c.sensor:continue
		if not ring(at) or not g.clear_at(at,.5):continue
		var empty=true
		for v in g.fleet:
			if v.visible and v.position.distance_to(at)<6:empty=false
		if not empty:continue
		for n in g.combat.targets:
			if n.visible and n.position.distance_to(at)<1.5:empty=false
		if empty:return at
	return null

func withdraw():
	patrol.recall()
	for n in units:hide_actor(n)

func deploy(level):
	for i in level:
		if i<units.size() and (units[i].visible or (i==0 and patrol.occupied)):continue
		var point=spot()
		if point==null:return
		if i>=units.size():
			var n=g.Actors.human(g,g.Actors.OFFICER)
			g.combat.register_actor(n)
			units.append(n)
			var tag=Label3D.new()
			n.add_child(tag)
			tag.text=c.units[mini(i,c.units.size()-1)]
			tag.position.y=2.18
			tag.billboard=BaseMaterial3D.BILLBOARD_ENABLED
			tag.modulate=Color.SKY_BLUE
			tag.visibility_range_end=c.witnessRange
		wake(units[i],point)
		if i==0:patrol.dispatch(units[i])

func chase(unit,d,dt,visible):
	# Route around blocks via the nearest street intersection.
	if not visible:
		var here=unit.position
		var route=INF
		var best=d
		for x in [-52,0,52]:
			for z in [-52,0,52]:
				var node=Vector3(x,0,z)
				var distance=here.distance_to(node)
				if distance<2 or distance+node.distance_to(g.pos)>=route:continue
				if bus.heat.sight(unit,node):
					route=distance+node.distance_to(g.pos)
					best=node-here
		d=best
	var ai=g.combat.brain(unit)
	unit.rotation.y=atan2(-d.x,-d.z)
	ai.move_by(d.normalized()*dt*c.pursuitSpeed)
	unit.position.y=g.combat.floor_y(unit.position)
	ai.phase+=dt*12
	g.Actors.walk(unit,ai.phase,.65)

func test_car():
	for v in g.traffic:
		if g.parked.has(v) or not v.has_node("Body"):continue
		var t=bus.traffic[v]
		v.show()
		v.position=g.pos+v.basis.z*c.heavyImpact
		t.lane=v.position.x
		t.speed=c.trafficSpeed
		t.panic=0
		t.offset=0
		t.blocked=0
		return

func tick(dt):
	wait-=dt
	if wait>0:return
	wait=c.spawnInterval
	var density=g.cycle.density()
	var target=roundi(c.pedCap*density)
	var cars=roundi(c.vehicleCap*density)
	ped_count=1
	for n in units:
		if n.visible:ped_count+=1
	for n in bus.hijack.drivers.values():
		if n.visible:ped_count+=1
	for n in walkers:
		if not n.visible:continue
		var far=n.position.distance_to(g.pos)>c.despawnRadius
		if far or (ped_count>=c.pedCap and not g.combat.busy(n) and bus.heat.witness!=bus.pedestrians[n]) or (ped_count>=target and outside(n.position) and not g.combat.busy(n) and bus.heat.witness!=bus.pedestrians[n]):
			hide_actor(n)
			recycled+=1
		else:ped_count+=1
	if ped_count<target:
		var point=spot()
		if point!=null:
			var free=null
			for n in walkers:
				if not n.visible:
					free=n
					break
			if not free and walkers.size()<c.pedCap:
				free=g.Actors.human(g,walkers.size()%5)
				walkers.append(free)
				g.combat.register_actor(free)
				bus.add_ped(free)
			if free:
				wake(free,point)
				free.set_meta("roam",true)
				bus.pedestrians[free].change("WALK")
				spawned+=1
				ped_count+=1
	car_count=1+g.parked.size()-int(g.parked.has(g.fleet[0]))
	for v in g.traffic:
		if g.parked.has(v) or not v.visible:continue
		if car_count>=c.vehicleCap or v.position.distance_to(g.pos)>c.despawnRadius or (car_count>=cars and outside(v.position)):
			v.hide()
			recycled+=1
		else:car_count+=1
	for v in g.traffic:
		if car_count>=cars:break
		if v.visible or g.parked.has(v):continue
		var point=spot(bus.traffic[v].lane)
		if point!=null:
			v.position=point
			v.show()
			bus.damage[v].reset()
			car_count+=1
			spawned+=1
	deploy(bus.heat.level)

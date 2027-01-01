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
	bus.impacts.forget(n)
	g.combat.brain(n).suspend()
	n.hide()
	g.combat.world.hurtboxes.erase(n.get_instance_id())
	g.combat.brain(n).melee.cancel()

func wake(n,point):
	bus.impacts.forget(n)
	var ai=g.combat.brain(n)
	ai.home=Transform3D(Basis.IDENTITY,point)
	ai.reset()
	if bus.pedestrians.has(n):bus.pedestrians[n].reset()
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
		var radius=randf_range(c.minSpawnRadius,c.maxSpawnRadius)
		var at=g.pos.slide(Vector3.UP)+Vector3.RIGHT.rotated(Vector3.UP,randf()*TAU)*radius
		if lane!=null:
			at.x=lane
			if absf(at.x-g.pos.x)>c.maxSpawnRadius:break
			at.z=g.pos.z+radius*(1 if i%2 else -1)
			if at.z>204 or at.z< -c.roadEnd:continue
		elif absf(g.pos.x)<36 and g.pos.z<180 and i<34:
			at.x=[-14.,14.,18.,-19.].pick_random()
			at.z=g.pos.z+radius*(1 if i%2 else -1)
		elif absf(at.x)<11 and at.z<205:continue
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
	if not bus.simulate_npcs:return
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

func test_car():
	if not bus.simulate_npcs:return
	for v in g.traffic:
		if g.parked.has(v) or not v.has_node("Body"):continue
		var t=bus.traffic[v]
		v.show()
		t.reset_lane(g.pos.x)
		v.position=g.pos+v.basis.z*c.heavyImpact
		return

func tick(dt):
	if not bus.simulate_npcs:return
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
		var unseen=outside(n.position)
		if (far and unseen) or (ped_count>=c.pedCap and unseen and not g.combat.busy(n) and bus.heat.witness!=bus.pedestrians[n]) or (ped_count>=target and unseen and not g.combat.busy(n) and bus.heat.witness!=bus.pedestrians[n]):
			if g.world_manager:g.world_manager.release_actor(n)
			else:hide_actor(n)
			recycled+=1
		else:ped_count+=1
	if ped_count<target:
		var point=spot()
		if point!=null:
			if g.world_manager:
				var wm=g.world_manager
				var kind=g.Actors.civilian_kind(walkers.size())
				wm.queue_spawn(func():
					var pooled=wm.acquire_actor(kind,point)
					if not walkers.has(pooled):walkers.append(pooled)
					wake(pooled,point)
					spawned+=1
				)
				ped_count+=1
			else:
				var free=null
				for n in walkers:
					if not n.visible:
						free=n
						break
				if not free and walkers.size()<c.pedCap:
					free=g.Actors.human(g,g.Actors.civilian_kind(walkers.size()))
					walkers.append(free)
					g.combat.register_actor(free)
					bus.add_ped(free)
				if free:
					wake(free,point)
					spawned+=1
					ped_count+=1
	car_count=1+g.parked.size()-int(g.parked.has(g.fleet[0]))
	for v in g.traffic:
		if g.parked.has(v) or not v.visible:continue
		if bus.impacts.stops.has(v) or v==bus.impacts.test_vehicle or bus.damage[v].fire>0 or bus.damage[v].fire_countdown>0 or (bus.traffic[v].offset!=0 and v.position.distance_squared_to(g.pos)<c.despawnRadius*c.despawnRadius):
			car_count+=1
			continue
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
			var ai=bus.traffic[v]
			ai.reset_lane(ai.lane)
			v.show()
			bus.damage[v].reset()
			car_count+=1
			spawned+=1
	deploy(bus.heat.level)

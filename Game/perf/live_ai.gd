extends "res://perf/npc_fixture.gd"

var p
var cop
var steps=0
var start=Vector3(-15.,0,67.5)
var end=Vector3(-15.,0,57.5)
var patrol_start
var reported=Vector3(17,0,8)

func _ready():
	super._ready()
	test=true
	for n in people:n.hide()
	for v in fleet:v.hide()
	pos=Vector3(88,0,-16)
	p=city.pedestrians[people[0]]
	city.population.wake(p.actor,start)
	p.goal=end
	p.change("SPECTATE_TAMASHA",30)
	cop=Actors.human(self,Actors.OFFICER)
	cop.position=Vector3(8,0,25)
	combat.register_actor(cop)
	city.population.units.append(cop)
	city.heat.level=1
	city.heat.last_seen=reported

func _physics_process(dt):
	if not test or NavigationServer3D.map_get_iteration_id(get_world_3d().navigation_map)==0:return
	steps+=1
	if steps<=703:p.tick(dt)
	city.heat.tick(dt)
	assert(clear_at(p.actor.position,.2) and clear_at(cop.position,.2))
	if steps<=700:assert(city.heat.last_seen==reported)
	if steps==600:
		print("Positions ",p.actor.position," ",cop.position)
		assert(p.actor.position.distance_to(end)<.65 and cop.position.distance_to(reported)<1)
		patrol_start=p.actor.position
		p.change("WALK")
	if steps==670:
		print("Patrol ",p.actor.position,p.ai.navigator.walking,p.ai.navigator.destination)
		assert(p.ai.navigator.walking and p.actor.position.distance_to(patrol_start)>1)
		p.flee(Vector3.BACK)
	if steps==700:
		assert(p.ai.navigator.mode=="Flee")
		p.ai.stagger=.3
		city.population.hide_actor(p.actor)
		assert(not p.ai.navigator.nav.avoidance_enabled)
		city.population.wake(p.actor,start)
		assert(not p.ai.busy() and not p.recording and p.state=="WALK")
		pos=cop.position+Vector3.RIGHT*4
	if steps==703:
		assert(city.heat.last_seen==pos)
		city.heat.clear()
		p.ai.home.origin=end
		p.ai.state="RETURN"
	if steps>703 and steps<=1100:
		p.ai.tick(dt)
	if steps==1100:
		print(p.ai.state,p.actor.position,p.ai.home.origin)
		assert(p.ai.state=="IDLE" and p.actor.position.distance_to(end)<.15)
		print("PASS live crowd, patrol, escape, reuse, police search, reacquisition and combat return")
		p.change("WALK")
		pos=Vector3(5,0,32)
		player.position=pos
		city.population.wake(p.actor,Vector3(0,0,30))
		p.tick(dt)
		assert(p.ai.navigator.walking)
		var v=traffic[6]
		v.show()
		var driver=city.traffic[v]
		driver.reset_lane(0)
		driver.speed=20.0/3.6
		driver.personality="NORMAL"
		v.position=Vector3(0,0,32.55)
		city.impacts.test_vehicle=v
		city.impacts.test_remaining=1
		city.impacts.positions.clear()
		driver.tick(dt)
		assert(p.ai.state=="VEHICLE_IMPACT" and not p.ai.navigator.nav.avoidance_enabled)
	if steps>1100:
		city.impacts.begin_frame(dt)
		p.tick(dt)
		if steps==1130:assert(not p.ai.navigator.walking and p.ai.busy())
		if steps==1240:
			assert(not p.ai.busy() and p.ai.navigator.mode=="Flee" and p.ai.navigator.walking)
			print("PASS live LimboAI suspends on contact and resumes escape on recovery")
			get_tree().quit()

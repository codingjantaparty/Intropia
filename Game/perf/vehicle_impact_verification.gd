extends "res://perf/npc_fixture.gd"
var sensor
var npc
var v
var ai
var events=0
var crimes=0
var dt=1.0/60.0

func _ready():
	super._ready()
	test=true
	sensor=city.impacts
	sensor.rng.seed=835
	npc=people[1]
	city.VehicleStruckCharacter.connect(func(_v,_n,_s,_z,_t,_d,_l):events+=1)
	city.CrimeCommittedEvent.connect(func(_data):crimes+=1)
	call_deferred("checks")

func stage(manual=false):
	reset()
	health=100
	recovery_delay=0
	for actor in combat.targets:actor.hide()
	for vehicle in fleet:vehicle.hide()
	if manual:
		car.show()
		toggle_vehicle()
		assert(driving)
		v=car
	else:
		v=traffic[6]
		ai=city.traffic[v]
		ai.personality="NORMAL"
		ai.reset_lane(0)
		v.show()
	v.position=Vector3(0,0,30)
	v.rotation=Vector3.ZERO
	pos=v.position if manual else Vector3(6,0,32)
	player.position=pos
	events=0
	crimes=0

func hit(kmh,victim,side=0,reverse=false):
	victim.show()
	victim.position=v.position+Vector3(side*1.23,0,(-2.55 if side==0 else -.4)*(-1 if reverse else 1))
	if victim==player:pos=victim.position
	var before=v.transform
	ai.speed=kmh/3.6*(-1 if reverse else 1)
	v.position-=v.basis.z*ai.speed*dt
	sensor.sweep(v,before,dt)
	return sensor.last

func simulate(seconds):
	for i in ceili(seconds/dt):
		elapsed+=dt
		sensor.begin_frame(dt)
		if sensor.stops.has(v):sensor.braking(v,ai,dt)

func checks():
	assert(sensor.effects.pools.size()==6)
	for pair in [[1.49,0],[1.5,1],[29.99,1],[30,2],[50.99,2],[51,3],[70.99,3],[71,4],[90.99,4],[91,5],[120,5]]:
		assert(sensor.tier_for(pair[0])==pair[1])
	for who in [player,npc]:
		stage()
		var e=hit(20,who,1)
		assert(e.zone=="SIDE_R" and e.stumble and e.loss in [2,3] and ai.speed==0 and v.get_meta("bark")=="collision_light")
		simulate(.3)
		assert(who.basis.y.y>.9)
		simulate(.4)
		assert(not sensor.reactions.active.has(who) and not city.body.down and e.placed==0 and events==1)
	print("PASS 1 lateral balance, instant stop, bark and recovery for both rigs")
	for who in [player,npc]:
		stage()
		var e=hit(20,who)
		assert(e.zone=="FRONT" and not e.stumble and e.loss>=6 and e.loss<=8 and ai.speed==0)
		simulate(.45)
		assert(absf(who.basis.y.y)<.05 and e.placed in [3,4])
		simulate(2)
		assert(e.origin.distance_to(e.at)>=.999 and e.origin.distance_to(e.at)<=2.001)
		assert(not sensor.reactions.active.has(who) and combat.world.hurtboxes.has(who.get_instance_id()))
	print("PASS 2 front knockdown, travel, landing marks, control restored")
	for kmh in [20,60,105]:
		stage(true)
		npc.show()
		npc.position=v.position+Vector3.FORWARD*2.55
		speed=kmh/3.6
		move_car(dt,1,0,false)
		assert(events==1 and sensor.last.manual and sensor.stops.is_empty() and not sensor.last.auto_brake)
		assert(crimes==(1 if kmh>=51 else 0))
		var after=speed
		move_car(dt,1,1,false)
		assert(speed>after and yaw!=0)
		move_car(dt,0,0,true)
		assert(speed<after and speed>0 and events==1)
		assert(combat.brain(npc).health.meleeHitsTaken==0)
	print("PASS 3 manual throttle, steering, braking and crime attribution")
	for kmh in [40,65]:
		stage()
		var e=hit(kmh,npc)
		var start=v.position
		var braking_distance=sensor.stops[v].skid
		assert(e.auto_brake and e.profile.crack and npc.get_meta("bark")=="collision_pain")
		assert(sensor.effects.cars[v].dent>0 and city.damage[v].glass==(kmh==65))
		simulate(5)
		var distance=e.at.distance_to(e.origin)
		assert(absf(v.position.distance_to(start)-braking_distance)<.04)
		assert(distance>=e.profile.meters[0]-.01 and distance<=e.profile.meters[1]+.01)
		assert(not combat.busy(npc) and not city.heat.witness and events==1)
	print("PASS 4 throw, skid distances, damage stages and NPC recovery")
	stage()
	combat.world.box(Vector3(0,1.5,23),Vector3(4,3,.25),"CONCRETE")
	var wall_event=hit(75,npc)
	simulate(1)
	assert(wall_event.wall_damage>=15 and wall_event.wall_damage<=25 and wall_event.blocked)
	var hp=combat.brain(npc).health.hp
	simulate(4)
	assert(hp==maxi(0,120-wall_event.damage-wall_event.wall_damage) and combat.brain(npc).health.hp==hp)
	print("PASS 5 single secondary wall hit")
	stage()
	v.position.z=-10
	var fatal=hit(105,npc)
	assert(fatal.lethal and fatal.damage>=125 and fatal.damage<=150 and city.damage[v].lights_out)
	assert(sensor.effects.cars[v].steam and sensor.effects.cars[v].glass==3)
	simulate(4)
	assert(fatal.placed>=24 and fatal.at.distance_to(fatal.origin)>17.99)
	assert(events==1 and combat.brain(npc).state=="DEAD" and not combat.world.hurtboxes.has(npc.get_instance_id()))
	print("PASS 6 lethal front, multi-bounce trail, lights and one event")
	stage()
	var rev=hit(25,npc,0,true)
	assert(rev.reverse and rev.zone=="FRONT" and rev.lift<rev.profile.lift)
	stage()
	npc.show()
	npc.position=Vector3(0,0,26)
	var before=v.transform
	v.position.z=22
	ai.speed=120/3.6
	sensor.sweep(v,before,.24)
	assert(events==1 and sensor.last.zone=="FRONT" and sensor.last.tier==5)
	stage(true)
	pos=Vector3(0,0,47)
	car.position=pos
	for i in 230:move_car(dt,1,0,false)
	assert(absf(speed*3.6-120)<.001)
	print("PASS boundaries, reverse lift, swept 8 m pass, 120 km/h cap")
	stage()
	player.show()
	player.position=pos
	sensor.preset=2
	sensor.launch_test()
	assert(sensor.test_vehicle)
	for i in 45:
		if events>0:break
		ai.tick(dt)
	assert(events==1 and sensor.last.tier==3 and sensor.last.actor==player)
	print("PASS physical test launch and AI feedback")
	stage()
	motion.velocity=Vector3.FORWARD*3.0
	var slow=hit(35,player)
	assert(slow.tier==1 and absf(slow.kmh-24.2)<.01)
	stage()
	ai.personality="AGGRESSIVE"
	var chance=sensor.cfg.fleeChance
	sensor.cfg.fleeChance=1
	var side=hit(80,npc,-1)
	sensor.cfg.fleeChance=chance
	assert(side.zone=="SIDE_L" and ai.fleeing and not sensor.stops.has(v) and sensor.effects.debris.size()==1)
	assert(ai.state=="PANIC_FLEE" and not city.heat.witness)
	stage()
	assert(sensor.effects.debris.is_empty() and not sensor.reactions.active.has(npc))
	npc.show()
	npc.position=v.position+Vector3.FORWARD*2.6
	ai.speed=18
	ai.tick(dt)
	assert(events==1 and sensor.last.tier==3 and sensor.stops.has(v))
	simulate(5)
	assert(combat.brain(npc).health.hp>0 and not combat.busy(npc))
	print("PASS relative velocity, aggressive escape, emergency braking, recycling")
	for hz in [30,60,120]:
		dt=1.0/hz
		for kmh in sensor.cfg.presets:
			stage()
			npc.show()
			npc.position=Vector3(0,0,27)
			sensor.test_vehicle=v
			sensor.test_remaining=2
			ai.speed=kmh/3.6
			for i in hz:
				if events:break
				ai.tick(dt)
			assert(events==1 and sensor.last.tier==sensor.tier_for(kmh))
			var record=sensor.last
			simulate(5)
			assert(events==1 and record.placed==record.drops)
			assert(sensor.effects.marks.size()<=sensor.cfg.markLimit)
	print("PASS all five preset speeds at 30, 60 and 120 Hz with bounded effects")
	stage()
	hit(1.2,npc,1)
	assert(not events)
	var saved=v.position
	hit(20,npc,1)
	assert(events==1)
	# Re-enable the target early to test the cooldown independently of the pose.
	sensor.reactions.finish(sensor.last)
	v.position=saved
	elapsed+=.44
	hit(20,npc,1)
	assert(events==1)
	v.position=saved
	elapsed+=.02
	hit(20,npc,1)
	assert(events==2)
	stage()
	var witness=people[2]
	witness.show()
	witness.position=Vector3(2,0,27)
	hit(60,npc)
	assert(city.heat.witness==null and city.pedestrians[witness].state=="FLEE")
	stage(true)
	witness.show()
	witness.position=Vector3(2,0,27)
	npc.show()
	npc.position=v.position+Vector3.FORWARD*2.55
	speed=65/3.6
	move_car(dt,1,0,false)
	assert(city.heat.witness==city.pedestrians[witness])
	print("PASS brush threshold, 450 ms per-pair cooldown and witness attribution")
	stage()
	hit(105,player)
	recover(0)
	assert(health==0 and city.respawn.mode=="WASTED")
	city.respawn.tick(2)
	assert(health==100 and not city.body.down and Engine.time_scale==1 and sensor.reactions.active.is_empty())
	print("PASS lethal player impact, hospital and reset")
	get_tree().quit()


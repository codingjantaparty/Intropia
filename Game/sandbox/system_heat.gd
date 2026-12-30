extends RefCounted
class_name SystemHeat
var bus
var c
var g
var level=0
var witness
var left=0.0
var hidden=0.0
var cornered=0.0
var last_seen=Vector3.ZERO
var crime

func _init(city):
	bus=city
	c=bus.cfg
	g=bus.g
	if bus.simulate_npcs:bus.CrimeCommittedEvent.connect(report)

func clear():
	level=0
	hidden=0
	cornered=0
	cancel()
	bus.population.withdraw()

func cancel():
	if witness and witness.state=="WITNESS_REPORT":witness.change("WALK")
	witness=null
	left=0

func sight(actor,point):
	var start=actor.position+Vector3.UP*(1.85 if actor==bus.population.patrol else 1.5)
	var end=point+Vector3.UP*1.35
	var hit=g.combat.world.solid(start,end,.03,false,null,true)
	return not hit or (g.driving and hit.targetId==g.car.get_instance_id()) or hit.hitPoint.distance_to(end)<.4

func report(data):
	if not data.get("player_caused",true):return
	if witness or bus.respawn.mode!="":return
	var nearest=c.witnessRange
	for p in bus.pedestrians.values():
		if not p.actor.visible or p.ai.busy() or p.actor.get_instance_id()==data.get("victim",0):continue
		var distance=p.actor.position.distance_to(data.point)
		if distance<=nearest and sight(p.actor,data.point):
			witness=p
			nearest=distance
	if witness:
		crime=data
		bus.population.patrol.prefetch()
		left=c.reportSeconds
		witness.change("WITNESS_REPORT",left,"witness_call")
		witness.icon.text="!  %.1f"%left

func increase(point=null):
	if not bus.simulate_npcs:return
	last_seen=g.pos if point==null else point
	level=mini(c.maxHeat,level+1)
	hidden=0
	bus.population.patrol.ensure_loaded()
	bus.population.deploy(level)

func cooldown():
	return lerpf(c.cooldown[0],c.cooldown[1],float(level-1)/(c.maxHeat-1))

func tick(dt):
	bus.population.patrol.finish_prefetch()
	if witness:
		var n=witness.actor
		if witness.state!="WITNESS_REPORT" or not n.visible or witness.ai.busy() or n.position.distance_to(g.pos)>c.witnessRange:
			cancel()
		else:
			left-=dt
			witness.icon.text="!  %.1f"%maxf(0,left)
			if left<=.00001:
				bus.WitnessReportedCrime.emit(crime)
				cancel()
				increase(crime.point)
				return
	if level<=0:return
	var patrol=bus.population.patrol
	patrol.tick(dt)
	var seen=patrol.occupied and sight(patrol,g.pos)
	if seen:last_seen=g.pos
	var close=false
	for unit in bus.population.units:
		if not unit.visible or g.combat.brain(unit).state=="DEAD":continue
		var d=(g.pos-unit.position).slide(Vector3.UP)
		var visible=sight(unit,g.pos)
		if visible:last_seen=g.pos
		seen=seen or visible
		var ai=g.combat.brain(unit)
		if ai.busy():
			ai.suspend()
			continue
		if visible and d.length()<c.arrestRadius+(g.Actors.size_of(g.car).x if g.driving else 0):
			close=true
			ai.suspend()
			g.Actors.walk(unit,0,0)
			unit.rotation.y=atan2(-d.x,-d.z)
		else:
			ai.navigation().decide(dt)
	var speed=absf(g.speed) if g.driving else g.motion.pace
	cornered=cornered+dt if close and speed<c.arrestSpeed else 0
	if cornered>=c.arrestDelay or (cornered>0 and Input.is_key_pressed(KEY_X)):
		bus.respawn.begin("BUSTED")
		return
	hidden=0 if seen else hidden+dt
	if hidden>=cooldown():clear()

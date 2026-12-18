extends Node
class_name WorldEventBus
signal PlayerBumpedNpc(data)
signal WeaponBrandished(data)
signal FightStarted(data)
signal VehicleBlocked(data)
signal VehicleHijacked(data)
signal LoudChaosEvent(data)
signal CrimeCommittedEvent(data)
signal WitnessReportedCrime(data)
signal PlayerWasted(data)
signal PlayerBusted(data)
var cfg=JSON.parse_string(FileAccess.get_file_as_string("res://config/city_sandbox_config.json"))
var barks=preload("res://sandbox/barks.gd").new()
var g

func setup(game):
	g=game
	hijack.setup(self)
	setup_props()
	for v in g.fleet:damage[v]=preload("res://sandbox/vehicle_damage_system.gd").new(self,v)
	for v in g.traffic:traffic[v]=preload("res://sandbox/traffic_vehicle_ai.gd").new(self,v)
	LoudChaosEvent.connect(chaos)
	g.combat.router.impact_event.connect(impact)
	add_child(barks)
	barks.city=self
	for n in g.people:add_ped(n)
	population=preload("res://sandbox/city_population_manager.gd").new(self)
	heat=preload("res://sandbox/system_heat.gd").new(self)
	respawn=preload("res://sandbox/respawn.gd").new(self)
	PlayerBumpedNpc.connect(func(data):pedestrians[data.actor].bump(data.impactSpeed))
	WeaponBrandished.connect(func(data):
		for p in pedestrians.values():p.threat(data))
	FightStarted.connect(crowd)
	g.combat.router.crime_committed_event.connect(assault)

func reset():
	contact_speed=0
	barks.tick(INF)
	hijack.reset()
	body.reset()
	heat.clear()
	population.reset()
	loot.tick(self,INF)
	for prop in props:
		prop.tick(INF)
		prop.node.show()
	for d in damage.values():d.reset()
	for t in traffic.values():
		t.lane=t.v.get_meta("lane")
		t.speed=cfg.trafficSpeed
		t.blocked=0
		t.offset=0
		t.panic=0
		t.state="CRUISE"
	for p in pedestrians.values():
		p.change("WALK")
		p.touching=false
		p.stare=0

func tick(dt):
	barks.tick(dt)
	hijack.tick(dt)
	body.tick(dt)
	heat.tick(dt)
	population.tick(dt)
	loot.tick(self,dt)
	for prop in props:
		prop.tick(dt)
		if not g.driving and prop.node.position.distance_to(g.pos)<.78:prop.strike(g.motion.velocity)
	for d in damage.values():d.tick(dt)
	for p in pedestrians.values():p.tick(dt)
	contact_speed=0
	if g.driving:dodge(g.car,g.speed)

var pedestrians={}
func personality():
	var roll=randf()*100
	for key in cfg.personality:
		roll-=cfg.personality[key]
		if roll<0:return key
	return "NORMAL"

func brandish(swing):
	WeaponBrandished.emit({"point":g.pos,"swing":swing})

func assault(event):
	LoudChaosEvent.emit({"point":event.hitPoint})
	FightStarted.emit({"point":event.hitPoint})
	CrimeCommittedEvent.emit({"point":event.hitPoint,"type":"ASSAULT","victim":event.targetId})

func crowd(data):
	var count=0
	for p in pedestrians.values():
		if p.actor.visible and not p.ai.busy() and p.personality!="TIMID" and p.state in ["WALK","IDLE"] and p.actor.position.distance_to(data.point)<cfg.threatRadius:
			p.watch(data.point,TAU*count/cfg.spectators)
			count+=1
			if count>=cfg.spectators:break

func dodge(v,speed):
	if absf(speed)<cfg.dodgeSpeed:return
	for p in pedestrians.values():
		if not p.actor.visible or p.ai.busy() or p.state=="FLEE":continue
		var local=v.to_local(p.actor.position)
		var dist=-local.z*signf(speed)-g.Actors.size_of(v).y
		if dist>0 and dist<cfg.dodgeDistance and absf(local.x)<g.Actors.size_of(v).x+dist*.2:
			var side=v.basis.x*(-1 if local.x<0 else 1)
			p.flee(side)
			p.ai.stagger=g.combat.router.config.staggerSeconds
			p.ai.impulse=side*cfg.dodgeSpeed

var contact_speed=0.0

var traffic={}
var damage={}
var hijack=preload("res://sandbox/vehicle_hijack_controller.gd").new()

func add_ped(n):
	pedestrians[n]=preload("res://sandbox/pedestrian_brain.gd").new(self,n)

func chaos(data):
	for v in traffic:
		if v.position.distance_to(data.point)<cfg.panicRadius and not g.parked.has(v):
			traffic[v].panic=cfg.panicSeconds
			traffic[v].state="PANIC_DRIVE"

func impact(event):
	var v=instance_from_id(event.targetId)
	if event.weaponId=="baseball_bat":
		for prop in props:
			if prop.node==v:prop.strike(event.swingDirection*cfg.heavyImpact)
	if v in damage and event.weaponId=="baseball_bat":
		damage[v].hit(cfg.batDamage,event.hitPoint,true,event.surfaceType=="CAR_GLASS")

func crash(speed):
	var v=g.car
	var size=g.Actors.size_of(v)
	var point=v.position-v.basis.z*size.y*signf(g.speed)+v.basis.x*size.x+Vector3.UP*.35
	if speed>cfg.hardBump:damage[v].hit(speed*cfg.crashScale,point,speed>=cfg.heavyImpact)
	if speed>=cfg.heavyImpact:
		LoudChaosEvent.emit({"point":point})
		for other in g.fleet:
			if other!=v and other.position.distance_to(point)<g.Actors.size_of(other).y+1:
				damage[other].hit(speed*cfg.crashScale,point,true)

var body
var props=[]
var stall=preload("res://sandbox/interactable_stall.gd").new()
var loot=preload("res://sandbox/loot.gd").new()

func setup_props():
	body=preload("res://sandbox/player_physicality.gd").new(self)
	g.cash=int(cfg.initialCash)
	var ground=StaticBody3D.new()
	var plane=CollisionShape3D.new()
	plane.shape=WorldBoundaryShape3D.new()
	ground.add_child(plane)
	g.add_child(ground)
	for entry in cfg.props:props.append(preload("res://sandbox/breakable_prop.gd").new(self,entry))

func knockout(actor):
	loot.drop(self,actor)
	CrimeCommittedEvent.emit({"point":actor.position,"victim":actor.get_instance_id(),"type":"NPC_DEATH"})

var population
var heat
var respawn

func debug_key(key):
	match key:
		KEY_F4:g.cycle.hours=cfg.rush[1][0]
		KEY_F5:g.cycle.hours=cfg.night[0]
		KEY_F7:population.test_car()
		KEY_F9:stall.spawn(g)
		KEY_F10:heat.increase()
		_:return false
	g.cycle.apply()
	population.wait=0
	return true

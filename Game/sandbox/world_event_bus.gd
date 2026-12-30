extends Node
class_name WorldEventBus
signal PlayerBumpedNpc(data)
signal WeaponBrandished(data)
signal FightStarted(data)
signal VehicleStruckCharacter(vehicle,victim,speed_kmh,zone,tier,damage,is_lethal)
signal VehicleBlocked(data)
var impacts=preload("res://sandbox/vehicle_impact_sensor.gd").new()
var island_physics=preload("res://sandbox/island_physics.gd").new()
signal VehicleHijacked(data)
signal LoudChaosEvent(data)
signal CrimeCommittedEvent(data)
signal WitnessReportedCrime(data)
signal PlayerWasted(data)
signal PlayerBusted(data)
var solid_config=JSON.parse_string(FileAccess.get_file_as_string("res://config/solid_collision.json"))
var cfg=JSON.parse_string(FileAccess.get_file_as_string("res://config/city_sandbox_config.json"))
var barks=preload("res://sandbox/barks.gd").new()
var g
# Enabled only by the standalone NPC test fixture.
var simulate_npcs=false

func setup(game):
	g=game
	add_child(impacts)
	impacts.setup(self)
	hijack.setup(self)
	setup_props()
	for v in g.fleet:damage[v]=preload("res://sandbox/vehicle_damage_system.gd").new(self,v)
	island_physics.name="IslandPhysics"
	add_child(island_physics)
	island_physics.setup(self)
	if simulate_npcs:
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
	impacts.reset()
	if island_physics:island_physics.reset()
	g.district.repair_supports()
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
		t.reset_lane(t.v.get_meta("lane"))
	for p in pedestrians.values():
		p.reset()

func district_range_squared():
	return g.district.radius*g.district.radius

func tick(dt):
	barks.tick(dt)
	body.tick(dt)
	if simulate_npcs:
		hijack.tick(dt)
		heat.tick(dt)
		population.tick(dt)
	loot.tick(self,dt)
	for prop in props:
		prop.tick(dt)
		if not g.driving and prop.node.position.distance_squared_to(g.pos)<.6084:prop.strike(g.motion.velocity)
	var range_sq=district_range_squared()
	for d in damage.values():
		if d.active_damage or d.tier>0 or d.v.position.distance_squared_to(g.pos)<=range_sq:d.tick(dt)
	for p in pedestrians.values():
		if p.actor.visible and (p.state!="WALK" or p.actor.position.distance_squared_to(g.pos)<=range_sq):p.tick(dt)
		elif p.ai.navigator and p.ai.navigator.walking:p.ai.suspend()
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
var _scan_active=false
var _scan_actors=[]
var _scan_bounds:Array[Vector4]=[]

func begin_traffic_scan():
	_scan_active=true
	_scan_actors.clear()
	_scan_bounds.clear()
	if not g.driving and g.player.visible:
		var r=maxf(.33,g.player.get_meta("movement_radius",.33))
		_scan_actors.append(g.player)
		_scan_bounds.append(Vector4(g.player.position.x,g.player.position.z,r,r))
	for n in g.combat.targets:
		if n.visible and g.combat.world.hurtboxes.has(n.get_instance_id()):
			var r=maxf(.33,n.get_meta("movement_radius",.33))
			_scan_actors.append(n)
			_scan_bounds.append(Vector4(n.position.x,n.position.z,r,r))
	for other in g.fleet:
		if not other.visible:continue
		var size=g.Actors.size_of(other)
		var ext=other.basis.x.abs()*size.x+other.basis.z.abs()*size.y
		_scan_actors.append(other)
		_scan_bounds.append(Vector4(other.position.x,other.position.z,ext.x,ext.z))

func end_traffic_scan():
	_scan_active=false
var hijack=preload("res://sandbox/vehicle_hijack_controller.gd").new()

func add_ped(n):
	pedestrians[n]=preload("res://sandbox/pedestrian_brain.gd").new(self,n)

func chaos(data):
	if data.get("type")=="VEHICLE_IMPACT":
		for p in pedestrians.values():
			if not p.actor.visible or p.ai.busy() or p.state in ["WITNESS_REPORT","FLEE"]:continue
			var away=(p.actor.position-data.point).slide(Vector3.UP)
			if away.length_squared()<cfg.threatRadius*cfg.threatRadius:p.flee(away)
	for v in traffic:
		if v==data.get("source") or impacts.stops.has(v):continue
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

func top_speed(v=null):
	if v is RigidBody3D and v.drive:return float(v.drive.top_kmh)/3.6
	return impacts.top_speed()

func vehicle_velocity(v):
	if v is RigidBody3D:return v.linear_velocity
	if g.driving and v==g.car:return -v.basis.z*g.speed
	if damage[v].coast!=Vector3.ZERO:return damage[v].coast
	if v==population.patrol and v.occupied:return -v.basis.z*v.speed
	if traffic.has(v) and not g.parked.has(v):return -v.basis.z*traffic[v].speed
	return Vector3.ZERO

func crash(vehicle,velocity,contact):
	var other=contact.other
	if not other:
		return damage[vehicle].process_solid(velocity,contact.normal,contact.point)
	# Only relative motion into the contact face contributes damage.
	var other_vel=contact.get("other_velocity",vehicle_velocity(other))
	var speed=maxf(0,-(velocity-other_vel).dot(contact.normal))
	var tuning=cfg.crash
	var first=damage[vehicle]
	var previous=first.contact_times.get(other,-INF)
	first.contact_times[other]=g.elapsed
	if other:damage[other].contact_times[vehicle]=g.elapsed
	if g.elapsed-previous<tuning.contactCooldown or speed<=tuning.safeSpeed:return
	var amount=roundf(tuning.damageScale*pow(speed-tuning.safeSpeed,2))
	if amount<=0:return
	var heavy=speed>=cfg.heavyImpact
	for target in [vehicle,other]:
		if target==null:continue
		var d=damage[target]
		d.hit(minf(amount,d.max_hp*tuning.maxFraction),contact.point,heavy,false,true)
	if heavy:LoudChaosEvent.emit({"point":contact.point})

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
		KEY_F9:stall.spawn(g)
		_:return false
	g.cycle.apply()
	population.wait=0
	return true

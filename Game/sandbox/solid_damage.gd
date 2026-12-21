extends RefCounted
# Shared base of VehicleDamageSystem. Legacy vehicle-pair and melee HP stay
# independent of structure so those impacts cannot start a structural fire.
const Profile=preload("res://sandbox/vehicle_damage_profile.gd")
const Zone=Profile.HitZone
signal impact_processed(zone:int,impact_tier:int,visual_tier:int,effective_kmh:float,world_contact_point:Vector3,occupant_trauma:float)
signal scrape_updated(active:bool,zone:int,tangent_speed_kmh:float,world_contact_point:Vector3)
signal zone_visual_tier_changed(zone:int,old_tier:int,new_tier:int)
signal wheel_blown_out(wheel_node:Node3D,zone_side:int)
signal engine_state_changed(state:StringName,engine_hp:float)
signal vehicle_fire_started(zone:int,world_position:Vector3)

var v
var bus
var g
var profile
var tuning
var visuals
var zone_hp=[100.0,100.0,100.0,100.0]
var visual_tier=[0,0,0,0]
var mechanical_tier=[0,0,0,0]
var cooldown=[0.0,0.0,0.0,0.0]
var engine_hp=100.0
var engine_dead=false
var engine_state=&"ok"
var engine_fire_risk=false
var fuel_tank_leak=false
var radiator_leak=false
var fire_zone=-1
var fire_countdown=0.0
var stall_seconds=0.0
var stun_seconds=0.0
var exit_delay=[false,false,false,false]
var speed_factor=1.0
var pull=0.0
var grip=1.0
var spin=0.0
var steering_lock=false
var axle_lock=false
var scrape_zone=-1
var scrape_point=Vector3.ZERO
var scrape_speed=0.0
var scrape_contact=false
var spark_time=0.0
var active_damage=false
var rng=RandomNumberGenerator.new()

func configure_structure(kind):
	tuning=bus.solid_config
	profile=load("res://config/%s_damage.tres"%kind).duplicate(true)
	profile.bind(v,g.cycle)
	visuals=preload("res://sandbox/zone_visuals.gd").new(bus,v,profile)

func reset_structure():
	end_scrape()
	visuals.reset()
	for zone in 4:
		zone_hp[zone]=100.0
		mechanical_tier[zone]=0
		cooldown[zone]=0.0
		exit_delay[zone]=false
		var old=visual_tier[zone]
		visual_tier[zone]=0
		if old:zone_visual_tier_changed.emit(zone,old,0)
	for w in profile.wheel_map:
		w.blowout_state=false
		w.locked=false
		if is_instance_valid(w.node):w.node.transform=w.rest
	engine_hp=100.0
	engine_dead=false
	engine_fire_risk=false
	radiator_leak=false
	fuel_tank_leak=false
	fire_zone=-1
	fire_countdown=0.0
	stall_seconds=0.0
	stun_seconds=0.0
	speed_factor=1.0
	grip=1.0
	pull=0.0
	spin=0.0
	steering_lock=false
	axle_lock=false
	active_damage=false
	spark_time=0.0
	set_engine_state(&"ok")

func end_scrape():
	if scrape_zone<0:return
	var last=scrape_zone
	scrape_zone=-1
	scrape_contact=false
	scrape_speed=0.0
	scrape_updated.emit(false,last,0.0,scrape_point)

func process_solid(velocity:Vector3,normal:Vector3,point:Vector3,breakable=false):
	if normal.is_zero_approx():return 0
	var n=normal.normalized()
	var normal_speed=snappedf(absf(velocity.dot(n))*3.6,.0001)
	var tangent_speed=snappedf(velocity.slide(n).length()*3.6,.0001)
	var zone=profile.classify(v,point)
	if not breakable and normal_speed<tuning.scrapeNormalKmh and tangent_speed>tuning.scrapeTangentKmh:
		if zone!=scrape_zone:end_scrape()
		scrape_zone=zone
		scrape_contact=true
		scrape_point=point
		scrape_speed=tangent_speed
		active_damage=true
		scrape_updated.emit(true,zone,tangent_speed,point)
		return 0
	if not breakable:end_scrape()
	if normal_speed<tuning.minImpactKmh or cooldown[zone]>0:return 0
	var material=tuning.breakable if breakable else tuning.solid
	var kmh=normal_speed*material.solidity
	var level=1
	for i in tuning.tiers.size():
		if kmh>=tuning.tiers[i].minKmh:level=i+1
	level=mini(level,int(material.maxTier))
	var spec=tuning.tiers[level-1]
	active_damage=true
	cooldown[zone]=tuning.cooldownSeconds
	degrade(zone,spec.loss,level,point)
	# A high-speed hit charges the selected row once, not every crossed row.
	if zone==profile.engine_location:
		damage_engine(spec.engineLoss)
		if level==4 and stall_seconds<=0:stall_engine()
	var trauma=rng.randf_range(spec.trauma[0],spec.trauma[1])
	if zone!=Zone.BACK:trauma*=profile.occupant_exposure_mult
	if level==5 and zone in [Zone.LEFT,Zone.RIGHT]:trauma*=tuning.sideIntrusionMultiplier
	if level>=4:stun_seconds=tuning.stunSeconds
	if g.driving and g.car==v and trauma>0:g.combat.router.damage_player(trauma)
	impact_processed.emit(zone,level,visual_tier[zone],kmh,point,trauma)
	return level

func degrade(zone,loss,level,point):
	zone_hp[zone]=maxf(0,zone_hp[zone]-loss)
	var target=maxi(mechanical_tier[zone],level)
	for i in tuning.promoteBelowHp.size():
		if zone_hp[zone]<tuning.promoteBelowHp[i]:target=maxi(target,i+2)
	while mechanical_tier[zone]<target:
		mechanical_tier[zone]+=1
		var step=mechanical_tier[zone]
		transition(zone,step,point)
		if step<=profile.max_damage_tier:
			var old=visual_tier[zone]
			visual_tier[zone]=step
			visuals.transition(zone,step,visual_tier,point)
			zone_visual_tier_changed.emit(zone,old,step)

func transition(zone,step,point):
	var spec=tuning.tiers[step-1]
	if zone==profile.engine_location:
		speed_factor=minf(speed_factor,spec.speedFactor)
		if step==3:radiator_leak=true
		if step==4:stall_engine()
	if zone==Zone.BACK:
		if step==4:fuel_tank_leak=true
		if step==5 and zone!=profile.engine_location:start_fire(zone)
	if zone in [Zone.LEFT,Zone.RIGHT]:
		if step==3 and profile.has_side_doors:exit_delay[zone]=true
		grip=minf(grip,spec.grip)
		pull=tuning.tiers[maxi(0,mechanical_tier[Zone.RIGHT]-1)].pull-tuning.tiers[maxi(0,mechanical_tier[Zone.LEFT]-1)].pull
		if step==4:
			speed_factor=minf(speed_factor,tuning.axleSpeedFactor)
			var nearest=null
			var dist=INF
			for w in profile.wheel_map:
				if w.zone_side!=zone or not is_instance_valid(w.node):continue
				var d=point.distance_squared_to(w.node.global_position)
				if d<dist:
					nearest=w
					dist=d
			if nearest and rng.randf()<tuning.tireBlowoutChance:blow_out(nearest)
		if step==5:spin=tuning.spinRate*(-1 if zone==Zone.LEFT else 1)
	for w in profile.wheel_map:
		var center_front=zone==Zone.FRONT and w.is_center_wheel and w.axle==zone
		if center_front and step==4:
			blow_out(w)
			steering_lock=true
			grip=minf(grip,.42)
		if (center_front and step==4) or (step==5 and (w.axle==zone or w.zone_side==zone)):
			w.locked=true
			axle_lock=true
			speed_factor=minf(speed_factor,tuning.lockedSpeedFactor)
			if zone==Zone.FRONT:steering_lock=true
			if w.zone_side==zone:blow_out(w)
			visuals.wheel(w)

func blow_out(w):
	if w.blowout_state:return
	w.blowout_state=true
	visuals.wheel(w)
	if is_instance_valid(w.node):wheel_blown_out.emit(w.node,w.zone_side)

func set_engine_state(value:StringName):
	if engine_state==value:return
	engine_state=value
	engine_state_changed.emit(value,engine_hp)

func stall_engine():
	if engine_dead:return
	stall_seconds=tuning.stallSeconds
	set_engine_state(&"stalled")

func damage_engine(amount):
	if engine_dead or amount<=0:return
	engine_hp=maxf(0,engine_hp-amount)
	if engine_hp<tuning.fireRiskHp and not engine_fire_risk:
		engine_fire_risk=true
		visuals.dark_smoke()
	if engine_hp<=0:
		engine_dead=true
		speed_factor=0.0
		stall_seconds=0.0
		set_engine_state(&"dead")
		start_fire(profile.engine_location)

func start_fire(zone):
	if fire_zone!=-1:return
	fire_zone=zone
	fire_countdown=tuning.fireDelaySeconds
	var origin=visuals.fire_at(zone)
	vehicle_fire_started.emit(zone,origin)

func drive_enabled():
	return not engine_dead and stall_seconds<=0 and stun_seconds<=0

func steering(input):
	if steering_lock:return sin(g.elapsed*15)*.22
	return (0 if stun_seconds>0 else input)*grip+pull

func tick_structure(dt):
	if not active_damage:return
	for zone in 4:cooldown[zone]=maxf(0,cooldown[zone]-dt)
	stun_seconds=maxf(0,stun_seconds-dt)
	spark_time-=dt
	if scrape_zone>=0:
		if not scrape_contact or not v.visible:end_scrape()
		else:
			# Charge once per physics interval, even with several contact samples.
			var fraction=clampf(inverse_lerp(tuning.scrapeTangentKmh,tuning.scrapePeakKmh,scrape_speed),0,1)
			var loss=lerpf(tuning.scrapeHpPerSecond[0],tuning.scrapeHpPerSecond[1],fraction)
			degrade(scrape_zone,loss*dt,1,scrape_point)
			scrape_contact=false
			if spark_time<=0:
				visuals.sparks(scrape_point)
				spark_time=tuning.sparkInterval
	if radiator_leak:damage_engine(tuning.radiatorHpPerSecond*dt)
	if stall_seconds>0:
		stall_seconds=maxf(0,stall_seconds-dt)
		if stall_seconds<=0:set_engine_state(&"ok")
	if fire_countdown>0:
		fire_countdown=maxf(0,fire_countdown-dt)
		if fire_countdown<=0:
			damage_engine(engine_hp)
			visuals.ignite()
	if v.visible:
		visuals.tick(visual_tier,engine_fire_risk)
		if spark_time<=0 and (axle_lock or grip<.8 or fuel_tank_leak) and bus.vehicle_velocity(v).length_squared()>9:
			visuals.drag_sparks(mechanical_tier)
			spark_time=tuning.sparkInterval

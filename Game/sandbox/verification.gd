extends "res://perf/npc_fixture.gd"
func _ready():
	super._ready()
	test=true
	call_deferred("checks")

func checks():
	var n=people[0]
	assert(city.barks.lines.has("collision_light") and city.barks.lines.has("witness_call") and city.cfg.damageTiers==[70.0,40.0,15.0,0.0])
	city.barks.say(n,"bump_light")
	assert(city.barks.active[n].label.text in city.barks.lines.bump_light)
	city.tick(3)
	assert(city.barks.active.is_empty())
	print("PASS phase 1 config and floating dialogue")
	var p=city.pedestrians[n]
	n.position=pos+Vector3.FORWARD*.45
	city.tick(.016)
	assert(p.state=="ANNOYED" and n.get_meta("bark")=="bump_light" and p.ai.stagger>0)
	p.ai.reset()
	p.personality="AGGRESSIVE"
	n.position=pos+Vector3.FORWARD*.53
	p.touching=false
	city.contact_speed=6
	assert(not free_walk(pos+Vector3.FORWARD*.1) and p.ai.state=="RETALIATE_COMBAT")
	p.ai.reset()
	n.position=pos-player.basis.z
	p.change("IDLE",5)
	p.tick(3.6)
	assert(n.get_meta("bark")=="stare_annoyed")
	p.tick(3.1)
	assert(p.ai.state=="RETALIATE_COMBAT")
	reset()
	n.position=pos+Vector3.FORWARD*2
	p.personality="TIMID"
	combat.choose(0)
	assert(p.state=="FLEE")
	combat.choose(-1)
	p.personality="NORMAL"
	p.change("IDLE")
	city.crowd({"point":pos})
	assert(p.state=="SPECTATE_TAMASHA")
	p.change("WALK")
	n.position=car.position-car.basis.z*4
	city.dodge(car,8)
	assert(p.state=="FLEE" and p.ai.impulse.length()>0)
	reset()
	print("PASS phase 2 contact, stare, panic, crowd and dodge")
	var v=traffic[6]
	var t=city.traffic[v]
	t.personality="NORMAL"
	pos=v.position-v.basis.z*4
	player.position=pos
	for i in 130:t.tick(.02)
	assert(t.speed==0 and t.horns>=3 and v.get_meta("bark")=="traffic_honk_warn")
	for i in 180:t.tick(.02)
	assert(t.offset!=0)
	pos=v.position+v.basis.x*1.5
	toggle_vehicle()
	assert(driving and car==v and city.hijack.drivers[v].visible)
	toggle_vehicle()
	var d=city.damage[v]
	d.hit(d.max_hp*.30,v.to_global(Vector3(.9,.4,-2)),true)
	assert(d.tier==1 and d.tire!=0 and d.glass)
	d.hit(d.max_hp*.30,v.position)
	assert(d.smoke.emitting)
	d.hit(d.max_hp*.25,v.position)
	assert(d.tier==3)
	d.hit(d.max_hp*.15,v.position)
	traffic[7].position=v.position+Vector3.RIGHT*6
	d.tick(3.99)
	assert(d.flame.emitting and not d.wreck)
	d.tick(.01)
	assert(d.wreck and city.traffic[traffic[7]].state=="PANIC_DRIVE")
	health=100
	reset()
	print("PASS phase 3 stop, honks, swerve, theft, tire, glass, smoke, fire delay and panic")
	toggle_vehicle()
	for i in 45:move_car(1.0/60,1,0,false)
	assert(speed*3.6>15)
	toggle_vehicle()
	var start=car.position
	city.body.tick(.1)
	assert(not driving and city.body.down and health<100 and car.position!=start)
	for i in 120:city.body.before_move(.016)
	assert(not city.body.down)
	pos.y=5
	for i in 70:city.body.before_move(.016)
	assert(city.body.down)
	reset()
	health=50
	pos=city.stall.point+Vector3.RIGHT*1.5
	var money=cash
	assert(city.stall.interact(city) and cash==money-20 and health==85)
	var prop=city.props[0]
	prop.strike(Vector3.RIGHT*7)
	assert(prop.body and not prop.node.visible)
	prop.tick(8)
	assert(not prop.body)
	n.position=pos
	city.knockout(n)
	city.loot.tick(city,.1)
	assert(cash>money-20 and city.loot.drops.is_empty())
	reset()
	print("PASS phase 4 bailout, coast, stand, fall, chai healing, rigid prop and cash")
	var heat=city.heat
	n.position=pos+Vector3.RIGHT*2
	city.CrimeCommittedEvent.emit({"point":pos,"type":"ASSAULT"})
	assert(heat.witness==p and p.icon.visible and heat.level==0)
	heat.tick(3.99)
	assert(heat.level==0)
	pos.x-=30
	heat.tick(.1)
	assert(not heat.witness and heat.level==0)
	pos.x+=30
	city.CrimeCommittedEvent.emit({"point":pos,"type":"ASSAULT"})
	heat.tick(4)
	assert(heat.level==1 and city.population.units.size()==1)
	var cop=city.population.units[0]
	assert(city.population.ring(cop.position))
	var patrol=city.population.patrol
	assert(cop.get_meta("kind")==Actors.OFFICER and patrol.occupied)
	var origin=patrol.position
	patrol.tick(.1)
	assert(patrol.position!=origin and patrol.speaker.stream.loop_end>0)
	patrol.dismount()
	assert(cop.visible and not patrol.seat.visible)
	print("PASS police dispatch, siren, movement and dismount")
	cop.position=Vector3(8,0,8)
	pos=Vector3(88,0,-16)
	assert(not heat.sight(cop,pos))
	heat.tick(16)
	assert(heat.level==0 and not patrol.visible and not patrol.active and not patrol.speaker.playing)
	city.debug_key(KEY_F5)
	city.population.tick(1)
	var quiet=cycle.density()
	city.debug_key(KEY_F4)
	assert(cycle.density()>quiet)
	city.population.tick(1)
	city.debug_key(KEY_F9)
	city.debug_key(KEY_F7)
	city.debug_key(KEY_F10)
	cash=1200
	pos=Vector3(-6,0,39)
	health=0
	recover(0)
	assert(city.respawn.mode=="WASTED" and cash==700 and heat.level==0)
	city.respawn.tick(2)
	assert(health==100 and pos==Vector3(-8,0,38) and Engine.time_scale==1)
	heat.increase()
	patrol.dismount()
	cop.position=pos+Vector3.RIGHT
	heat.tick(3)
	assert(city.respawn.mode=="BUSTED" and cash==0 and not combat.carrying())
	city.respawn.tick(2)
	assert(city.respawn.mode=="" and heat.level==0)
	print("PASS phase 5 delayed report, interruption, pursuit ring, cover, clock, debug, hospital and thana")
	reset()
	test=false
	for i in 480:
		if i==80:city.debug_key(KEY_F5)
		if i==200:city.debug_key(KEY_F4)
		if i==300:city.debug_key(KEY_F10)
		_physics_process(1.0/60)
	assert(city.population.spawned>0 and city.population.recycled>0)
	assert(city.population.car_count<=city.cfg.vehicleCap and city.population.ped_count<=city.cfg.pedCap)
	print("PASS integrated city loop, reuse and caps")
	verify_sprint()
	# The accelerated simulation above runs in one frame. Let queued frees and
	# the final streaming job finish before checking engine shutdown.
	test=true
	district.join_worker()
	for i in 4:await get_tree().process_frame
	get_tree().quit()

func verify_sprint():
	reset()
	car.position=Vector3(5,0,29)
	pos=Vector3(0,0,42)
	player.position=pos
	# Run down the centre of the road for twelve seconds using the gameplay input path.
	set_key(KEY_W,true)
	set_key(KEY_SHIFT,true)
	for i in 720:
		_physics_process(1.0/60)
		if i>=60:assert(absf(motion.pace-Motion.RUN)<.02,"Tick %d at %s, pace %.2f"%[i,pos,motion.pace])
	set_key(KEY_SHIFT,false)
	for i in 60:_physics_process(1.0/60)
	set_key(KEY_W,false)
	assert(absf(motion.pace-Motion.WALK)<.02)
	print("PASS sustained sprint for 12 seconds and walking on Shift release")

func set_key(code,pressed):
	var event=InputEventKey.new()
	event.keycode=code
	event.physical_keycode=code
	event.pressed=pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

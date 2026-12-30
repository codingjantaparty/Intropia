extends RefCounted
class_name VehicleHijackController
var bus
var g
var drivers={}
var chase={}

func setup(city):
	bus=city
	g=city.g

func reset():
	chase.clear()
	for n in drivers.values():
		n.hide()
		g.combat.world.hurtboxes.erase(n.get_instance_id())

func eject(v,rage=false,fire=false):
	if not bus.simulate_npcs:return
	if v==bus.population.patrol:
		v.dismount()
		v.silence()
		if not fire:bus.CrimeCommittedEvent.emit({"point":v.position,"type":"VEHICLE_THEFT"})
		return
	var seat=v.get_node_or_null("Driver")
	if not seat or not seat.visible:return
	g.parked[v]=true
	seat.hide()
	var door=v.position+v.basis.x*(g.Actors.size_of(v).x+.6)
	if not g.clear_at(door,.3):door=2*v.position-door
	if not drivers.has(v):
		var n=g.Actors.human(g,seat.get_meta("kind"))
		drivers[v]=n
		g.combat.register_actor(n)
		bus.add_ped(n)
	var actor=drivers[v]
	var p=bus.pedestrians[actor]
	bus.impacts.forget(actor)
	actor.show()
	p.ai.home=Transform3D(Basis.IDENTITY,door)
	p.ai.reset()
	p.reset()
	p.personality=bus.traffic[v].personality
	if rage:
		p.change("RETALIATE_COMBAT",0,"traffic_road_rage")
	elif fire:p.flee(v.basis.x)
	else:
		g.player.position=door
		if p.personality=="AGGRESSIVE":
			chase[v]=bus.cfg.pullDelay
			p.change("IDLE",bus.cfg.rageDelay)
		else:p.flee((door-v.position).normalized())
		bus.barks.say(actor,"hijack_victim")
		bus.VehicleHijacked.emit({"vehicle":v,"actor":actor})
		bus.CrimeCommittedEvent.emit({"point":door,"type":"VEHICLE_THEFT"})

func tick(dt):
	for v in chase.keys():
		var p=bus.pedestrians[drivers[v]]
		chase[v]-=dt
		if p.ai.busy() or not g.driving or g.car!=v or absf(g.speed)>bus.cfg.hardBump:
			chase.erase(v)
		elif chase[v]<=0 and absf(v.to_local(p.actor.position).x)<g.Actors.size_of(v).x+1 and absf(v.to_local(p.actor.position).z)<1.5:
			g.toggle_vehicle()
			if not g.driving:p.change("RETALIATE_COMBAT")
			chase.erase(v)
		elif chase[v]<=-bus.cfg.rageDelay:
			chase.erase(v)
			p.change("WALK")
		else:
			var side=v.basis.x*signf(v.to_local(p.actor.position).x)
			p.step(v.position+side*(g.Actors.size_of(v).x+.32)-p.actor.position,bus.cfg.flightSpeed,dt)

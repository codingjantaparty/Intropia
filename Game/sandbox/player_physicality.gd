extends RefCounted
class_name PlayerPhysicality
var bus
var c
var g
var stamina
var momentum=Vector3.ZERO
var down=false
var elapsed=0.0
var rise=0.0
var vertical=0.0
var drinking=0.0
var exhausted=false

func _init(city):
	bus=city
	g=city.g
	c=city.cfg
	reset()

func reset():
	stamina=c.staminaMax
	exhausted=false
	down=false
	drinking=0
	vertical=0

func fall(velocity,damage):
	if down or g.driving:return
	g.combat.cancel()
	g.motion=g.Motion.new()
	g.combat.router.damage_player(roundf(damage))
	momentum=velocity.slide(Vector3.UP)
	down=true
	elapsed=0
	rise=0

func leave(side):
	var speed=absf(g.speed)
	if speed*3.6<c.bailKmh:
		g.motion.compress=.4
		return
	var drift=-g.car.basis.z*g.speed
	bus.damage[g.car].coast=drift
	fall(drift+g.car.basis.x*c.sideLaunch*side,speed*c.roadRash)

func drain(amount):
	stamina=maxf(0,stamina-amount)
	if stamina==0:exhausted=true

func before_move(dt):
	if down:
		elapsed+=dt
		var next=g.pos+momentum*dt
		if g.clear_at(next,.34):g.pos=next
		else:momentum=Vector3.ZERO
		momentum*=exp(-dt*c.rollDrag)
		if momentum.length()<c.getUpSpeed:rise=minf(1,rise+dt/c.getUpSeconds)
		var blend=1-smoothstep(0,1,rise)
		g.ground=g.combat.floor_y(g.pos)
		g.player.pose(g.motion,dt)
		g.player.rotation.x=-PI*.5*blend*smoothstep(0,.18,elapsed)
		g.player.rotation.z=TAU*(smoothstep(0,.55,elapsed)-1)*blend
		var arc=maxf(0,c.sideLaunch*elapsed-.5*c.gravity*elapsed*elapsed)
		g.player.position=g.pos+Vector3.UP*(g.ground+.32*blend+arc)
		for i in 2:
			g.player.knees[i].rotation.x+=.9*blend
			g.player.hips[i].rotation.x-=.65*blend
		if rise>=1:
			down=false
			g.player.rotation.x=0
			g.player.rotation.z=0
		return true
	if g.motion.jump_time<0 and g.pos.y>0:
		vertical-=dt*c.gravity
		g.pos.y=maxf(0,g.pos.y+vertical*dt)
		g.player.position=g.pos+Vector3.UP*g.ground
		if g.pos.y<=0:
			var excess=-vertical-sqrt(2*c.gravity*c.safeHeight)
			if excess>0:fall(g.motion.velocity,excess*c.fallDamage)
			vertical=0
		return true
	return false

func tick(dt):
	if not down and not g.driving and g.motion.pace>g.Motion.WALK+.1:drain(c.sprintDrain*dt)
	elif g.combat.action!="swing":
		stamina=minf(c.staminaMax,stamina+c.regen*dt)
		if stamina>=c.batDrain:exhausted=false
	if drinking>0:
		drinking-=dt
		g.player.elbows[1].rotation.x=-2.2
	for v in bus.damage:
		if not v.visible:continue
		var d=bus.damage[v]
		var velocity=Vector3.ZERO
		if d.coast.length()>.01:
			velocity=d.coast
			var next=v.position+velocity*dt
			var size=g.Actors.size_of(v)
			var clear=g.clear_at(next+velocity.normalized()*size.y,size.x)
			for other in g.fleet:
				if other==v or not other.visible:continue
				var gap=other.to_local(next)
				var bounds=g.Actors.size_of(other)+size
				if absf(gap.x)<bounds.x and absf(gap.z)<bounds.y:clear=false
			if clear:
				v.position=next
				d.coast=velocity.move_toward(Vector3.ZERO,c.drag*dt)
			else:
				d.hit(velocity.length()*c.crashScale,next,true)
				d.coast=Vector3.ZERO
		elif g.driving and g.car==v:velocity=-v.basis.z*g.speed
		elif bus.traffic.has(v) and not g.parked.has(v):velocity=-v.basis.z*bus.traffic[v].speed
		if velocity.length()<c.hardBump:continue
		var local=v.to_local(g.pos)
		var half=g.Actors.size_of(v)+Vector2.ONE*.26
		if not down and not g.driving and absf(local.x)<half.x and absf(local.z)<half.y:
			fall(velocity,velocity.length()*c.roadRash)
		for prop in bus.props:
			var offset=v.to_local(prop.node.position)
			if absf(offset.x)<half.x and absf(offset.z)<half.y:prop.strike(velocity)

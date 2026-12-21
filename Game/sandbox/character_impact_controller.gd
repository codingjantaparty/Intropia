extends RefCounted
# The current rigs have no physical joints. Keep the gameplay root on a
# swept ground path and pose the rig relative to its feet during the fall.
var sensor
var bus
var g
var cfg
var active={}

func setup(owner):
	sensor=owner
	bus=sensor.bus
	g=bus.g
	cfg=sensor.cfg

func reset():
	for n in active.keys():cancel(n)

func cancel(n):
	if not active.has(n):return
	active.erase(n)
	if n==g.player:
		bus.body.down=false
		g.combat.world.register(n)

func harm(s,amount):
	var n=s.actor
	if n==g.player:
		g.combat.router.damage_player(amount)
		s.lethal=g.health<=0
	else:
		var ai=g.combat.brain(n)
		ai.health.damage(amount,false)
		s.lethal=ai.health.hp<=0
		if s.lethal:
			ai.state="DEAD"
			ai.express(0)
			ai.fall=1.0

func start(s):
	var n=s.actor
	var p=s.profile
	s.stumble=p.reaction=="STUMBLE_BALANCE"
	s.base=Basis(Vector3.UP,n.rotation.y)
	s.origin=n.position.slide(Vector3.UP)
	s.at=s.origin
	s.initial_height=maxf(0,n.position.y-g.combat.floor_y(n.position))
	s.clock=-p.hitstopMs*.001
	s.distance=sensor.rng.randf_range(p.meters[0],p.meters[1])
	s.drops=sensor.rng.randi_range(p.drops[0],p.drops[1])
	s.placed=0
	s.blocked=false
	s.lift=p.lift*(cfg.reverseLift if s.reverse else 1.0)
	s.arc=2*sqrt(2*s.lift/cfg.gravity)
	s.flight=s.arc
	for i in int(p.get("bounces",0)):s.flight+=s.arc*pow(cfg.bounce,i+1)
	s.duration=p.recovery if s.stumble else s.flight+cfg.slideSeconds
	s.height=0.0
	s.landed=false
	active[n]=s
	# Suspend both manual animation layers and LimboAI until get-up finishes.
	g.combat.world.hurtboxes.erase(n.get_instance_id())
	if n==g.player:
		g.combat.cancel()
		g.motion=g.Motion.new()
		bus.body.down=true
		bus.body.drinking=0
		bus.body.vertical=0
	else:
		var ai=g.combat.brain(n)
		if ai.navigator:ai.navigator.suspend()
		ai.melee.cancel()
		ai.stagger=0
		ai.state="VEHICLE_IMPACT"
		g.Actors.walk(n,0,0)
	s.loss=mini(s.damage,g.health if n==g.player else g.combat.brain(n).health.hp)
	harm(s,s.damage)

func arc_height(s):
	var t=s.clock
	var duration=s.arc
	for i in int(s.profile.get("bounces",0))+1:
		if t<duration:return .5*cfg.gravity*t*(duration-t)
		t-=duration
		duration*=cfg.bounce
	return 0.0

func travel(s,dt):
	var t=clampf(s.clock/s.duration,0,1)
	if s.stumble and s.actor==g.player:
		var input=Vector3(int(Input.is_key_pressed(KEY_D))-int(Input.is_key_pressed(KEY_A)),0,int(Input.is_key_pressed(KEY_S))-int(Input.is_key_pressed(KEY_W)))
		s.origin+=input.normalized().rotated(Vector3.UP,g.yaw+g.orbit)*g.Motion.WALK*dt*.24
	var next=s.origin+s.dir*s.distance*t*(2-t)
	var delta=next-s.at
	if delta.length_squared()<.00000001:return
	var offset=Vector3.UP*(.65+minf(s.height,.7))
	var hit=g.combat.world.solid(s.at+offset,next+offset,.22,false,s.vehicle)
	if hit or not g.clear_at(next,.22):
		s.blocked=true
		if hit:
			s.at+=delta*maxf(0,hit.fraction-.01)
			var speed=-delta.dot(hit.hitNormal)/dt
			if s.kmh>=cfg.wallKmh and s.clock<=s.flight and speed>cfg.wallSpeed and hit.surfaceType in ["CONCRETE","METAL","CAR_BODY","CAR_GLASS"]:
				s.wall_damage=sensor.rng.randi_range(cfg.wallDamage[0],cfg.wallDamage[1])
				if not s.lethal:harm(s,s.wall_damage)
				sensor.effects.wall(hit)
				if s.lethal:sensor.alert(s)
		return
	s.at=next

func pose(s,blend):
	var n=s.actor
	var axis=Vector3.UP.cross(s.dir).normalized()
	var angle=.29*sin(PI*minf(1,s.clock/s.duration)) if s.stumble else PI*.5*blend
	var spin=s.profile.get("turns",0.0)*TAU*smoothstep(0,s.duration,s.clock)
	var ground=g.combat.floor_y(s.at)
	var lift=s.height+(.0 if s.stumble else .23*blend)
	if s.profile.reaction=="CARTWHEEL":
		angle+=TAU*smoothstep(0,s.arc,s.clock)
		spin=0
	n.basis=Basis(axis,angle)*Basis(Vector3.UP,spin)*s.base
	# Keep the feet above ground when spinning on the side.
	n.position=s.at+Vector3.UP*(ground+lift)
	var reach=minf(absf(angle),PI*.5)*.6
	if n==g.player:
		g.ground=ground
		g.pos=s.at+Vector3.UP*lift
		n.pose(g.motion,0)
		for j in 2:
			n.hips[j].rotation.x=-reach*.6
			n.knees[j].rotation.x=reach
			n.shoulders[j].rotation.x=reach*(1 if j==0 else -.6)
	else:
		var rig=n.get_meta("rig")
		for j in [1,5]:
			rig.set_bone_pose_rotation(j,Quaternion(Vector3.RIGHT,-reach*.6))
			rig.set_bone_pose_rotation(j+1,Quaternion(Vector3.RIGHT,reach))
			rig.set_bone_pose_rotation(j+2,Quaternion(Vector3.RIGHT,reach*(1 if j==1 else -.6)))

func finish(s):
	var n=s.actor
	active.erase(n)
	if s.lethal:
		if n!=g.player:bus.loot.drop(bus,n)
		return
	n.basis=s.base
	g.combat.world.register(n)
	if n==g.player:
		bus.body.down=false
		g.motion=g.Motion.new()
		n.pose(g.motion,0)
		return
	var ai=g.combat.brain(n)
	ai.state="IDLE"
	g.Actors.walk(n,0,0)
	var p=bus.pedestrians.get(n)
	if not p:return
	p.reset()
	if s.manual and s.tier<=2:
		if p.personality=="AGGRESSIVE":p.change("RETALIATE_COMBAT",0,"traffic_road_rage")
		elif p.personality=="TIMID":p.flee(s.dir)
		else:p.change("ANNOYED",bus.cfg.reactionSeconds,"collision_anger")
	else:p.flee(s.dir)

func tick(dt):
	for n in active.keys():
		if not n.visible:
			cancel(n)
			continue
		var s=active[n]
		s.clock+=dt
		if s.clock<0:continue
		s.height=(arc_height(s) if s.arc>0 else 0.0)+s.initial_height*(1-smoothstep(0,s.duration,s.clock))
		if not s.blocked:travel(s,minf(dt,maxf(.00001,s.clock)))
		var rise=0.0 if s.lethal or s.stumble else smoothstep(0,bus.cfg.getUpSeconds,s.clock-s.duration-s.profile.recovery)
		var blend=smoothstep(0,.18,s.clock)*(1-rise)
		pose(s,blend)
		if not s.stumble and not s.landed and s.clock>=s.arc:
			s.landed=true
			sensor.effects.sound("landing",n.position)
		var fraction=clampf(s.clock/s.duration,0,1)
		var count=floori(s.drops*fraction) if s.tier>=3 else (s.drops if s.landed else 0)
		while s.placed<count:
			sensor.effects.drop(s.at)
			s.placed+=1
		if rise>=1 or ((s.stumble or s.lethal) and s.clock>=s.duration):finish(s)


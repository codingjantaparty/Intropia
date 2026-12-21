extends Node
class_name NpcCombatBrain
const Health=preload("res://melee/npc_health_component.gd")
const Melee=preload("res://melee/melee_combat_controller.gd")
var state="IDLE"
var actor
var rig
var health
var melee
var router
var home:Transform3D
var stagger=0.0
var cooldown=0.0
var phase=0.0
var impulse=Vector3.ZERO
var fall=0.0
var fall_origin:Transform3D
var fall_axis=Vector3.RIGHT
var speech
var mouth_time=0.0

func setup(npc,service):
	actor=npc
	actor.add_child(self)
	rig=actor.get_meta("rig")
	router=service
	melee=Melee.new()
	melee.setup(npc,router)
	home=npc.transform
	for node in actor.find_children("*","Node",true,false):
		if node.has_method("set_expression"):
			speech=node
			break
	reset()

var navigator

func navigation():
	if not navigator:
		navigator=preload("res://navigation/live_agent.gd").new()
		navigator.bind_actor(router.game,actor,1.3,preload("res://navigation/city_ai.tres"))
	return navigator

func suspend():
	if navigator and navigator.mode!="Combat":navigator.suspend()

func reset():
	if navigator:
		navigator.suspend()
		navigator.direction=0
	phase=0
	actor.rotation=Vector3.ZERO
	state="IDLE"
	actor.transform=home
	melee.cancel()
	health=Health.new(router.config.npcDefaultMaxHp)
	router.world.register(actor)
	stagger=0
	cooldown=0
	fall=0
	impulse=Vector3.ZERO
	express(0)
	router.game.Actors.walk(actor,0,0)

func express(duration):
	mouth_time=duration
	if is_instance_valid(speech):
		for key in ["Mouth_Open","Angry"]:speech.call("set_expression",key,1.0 if duration>0 else 0.0)

func struck(event,spec):
	suspend()
	health.damage(spec.damage)
	melee.cancel()
	melee.freeze=spec.hitstopMs*.001
	var direction=event.swingDirection.slide(Vector3.UP).normalized()
	if direction.length_squared()<.01:direction=-router.game.player.global_basis.z
	if health.hp==0:
		state="DEAD"
		router.game.city.knockout(actor)
		express(0)
		router.world.hurtboxes.erase(actor.get_instance_id())
		fall_origin=actor.transform
		impulse=direction*router.config.deathImpulse*(router.config.headMultiplier if event.hitZone=="HEAD" else 1.0)
		var torque=(event.hitPoint-actor.position).cross(impulse)
		fall_axis=Vector3.UP.cross(direction).normalized()
		if torque.length()>.01:fall_axis=fall_axis.lerp(torque.normalized(),.24).normalized()
		return
	if spec.triggersNpcRetaliation:state="RETALIATE_COMBAT"
	stagger=router.config.staggerSeconds
	impulse=direction*.42

func busy():
	return state!="IDLE" or stagger>0 or melee.freeze>0

func move_by(offset):
	var next=actor.position+offset
	if router.game.clear_at(next,.22) and not router.world.solid(actor.position+Vector3.UP,next+Vector3.UP,.2):
		actor.position=next

func tick(dt):
	if mouth_time>0:
		mouth_time-=dt
		if mouth_time<=0:express(0)
	if melee.freeze>0:
		melee.freeze-=dt
		return
	if state=="DEAD":
		if fall>=1:return
		fall=minf(1,fall+dt/router.config.fallSeconds)
		move_by(impulse*dt)
		impulse*=exp(-4*dt)
		actor.basis=Basis(fall_axis,PI*.5*smoothstep(0,1,fall))*fall_origin.basis
		actor.position.y=router.game.combat.floor_y(actor.position)+.16*fall
		return
	if not busy():return
	var game=router.game
	cooldown-=dt
	if stagger>0:
		stagger=maxf(0,stagger-dt)
		move_by(impulse*dt)
		var lean=sin(PI*stagger/router.config.staggerSeconds)*.26
		actor.rotation.x=lean*impulse.normalized().dot(actor.basis.z)
		actor.rotation.z=-lean*impulse.normalized().dot(actor.basis.x)
		return
	var delta=(game.player.position-actor.position).slide(Vector3.UP)
	if game.driving or delta.length()>router.config.patrolLeash or state=="RETURN":
		state="RETURN"
		melee.cancel()
		delta=(home.origin-actor.position).slide(Vector3.UP)
		if delta.length()<.13:
			if navigator:navigator.suspend()
			actor.transform=home
			state="IDLE"
			return
		var heading=navigation().combat_heading(delta,dt)
		actor.rotation=Vector3(0,atan2(-heading.x,-heading.z),0)
		move_by(heading*minf(delta.length(),router.config.chaseSpeed*dt))
		actor.position.y=game.combat.floor_y(actor.position)
		phase+=dt*8
		game.Actors.walk(actor,phase,.33)
		return
	actor.rotation=Vector3(0,atan2(-delta.x,-delta.z),0)
	var gap=delta.length()-router.config.attackDistance
	if gap>.02 and melee.state==Melee.State.IDLE:
		var step=minf(gap,router.config.chaseSpeed*dt)
		var heading=navigation().combat_heading(delta,dt)
		actor.rotation.y=atan2(-heading.x,-heading.z)
		move_by(heading*step)
		actor.position.y=game.combat.floor_y(actor.position)
		phase+=step*5
		game.Actors.walk(actor,phase,.38)
		return
	game.Actors.walk(actor,0,0)
	if cooldown<=0 and melee.state==Melee.State.IDLE:
		melee.start("unarmed_punch")
		cooldown=router.config.retaliationCooldown
	if melee.state!=Melee.State.IDLE:
		var t=(melee.timer+dt)/melee.spec.seconds
		var reach=smoothstep(.22,.49,t)*(1-smoothstep(.56,.94,t))
		var arm=3 if melee.left else 7
		rig.set_bone_pose_rotation(arm,Quaternion(Vector3.RIGHT,-lerpf(.14,1.51,reach)))
		rig.set_bone_pose_rotation(arm+1,Quaternion(Vector3.RIGHT,-lerpf(1.42,.12,reach)))
		var fist=rig.to_global(rig.get_bone_global_pose(arm+1)*(Vector3.DOWN*.33))
		melee.advance(dt,[fist])


extends Node
class_name MeleeCombatController
enum State { IDLE, WINDUP, ACTIVE_SWING, RECOVERY, SELF_RECOIL }
signal hit_window_opened
signal hit_window_closed
var state=State.IDLE
var hitEntitiesThisSwing={}
var hitSolidThisSwing=false
var weaponId="unarmed_punch"
var actor
var router
var buffered=false
var left=false
var previous=[]
var timer=0.0
var freeze=0.0
var spec

func setup(host,service):
	actor=host
	router=service
	actor.add_child(self)

func start(id):
	if state!=State.IDLE:
		if state==State.RECOVERY and spec.seconds-timer<=router.config.inputBufferMs*.001:
			buffered=true
		return false
	weaponId=id
	spec=router.config.weapons[id]
	if id=="unarmed_punch":left=not left
	state=State.WINDUP
	timer=0
	previous.clear()
	router.fx.sound(["whoosh1","whoosh2"],actor.global_position+Vector3.UP,7)
	return true

func onHitWindowOpen():
	state=State.ACTIVE_SWING
	hit_window_opened.emit()

func onHitWindowClose():
	hitEntitiesThisSwing.clear()
	hitSolidThisSwing=false
	if state==State.ACTIVE_SWING:
		state=State.RECOVERY
		hit_window_closed.emit()

func cancel():
	onHitWindowClose()
	timer=0
	freeze=0
	buffered=false
	previous.clear()
	state=State.IDLE

func advance(dt,markers):
	if state==State.IDLE:return
	var old=timer/spec.seconds
	timer+=dt
	var t=timer/spec.seconds
	if state==State.WINDUP and t>=spec.open:onHitWindowOpen()
	if state==State.ACTIVE_SWING:
		if previous.is_empty():previous=markers
		var contacts=[]
		for i in markers.size():
			var a=previous[i].lerp(markers[i],clampf(inverse_lerp(old,t,spec.open),0,1) if t>old else 0)
			var b=previous[i].lerp(markers[i],clampf(inverse_lerp(old,t,spec.close),0,1) if t>old else 1)
			var delta=b-a
			for hit in router.world.trace(actor,a,b,spec.radius):
				var flat=hit.hitPoint-actor.global_position
				flat.y=0
				if flat.length()>spec.rangeMeters+.001:continue
				var line=router.world.solid(actor.global_position+Vector3.UP*1.22,hit.hitPoint,0)
				if hit.surfaceType=="FLESH" and line:continue
				hit.attackerId=actor.get_instance_id()
				hit.weaponId=weaponId
				hit.swingDirection=delta.normalized() if delta.length_squared()>.000001 else -actor.global_basis.z
				hit.velocity=delta.length()/maxf(.001,dt)
				contacts.append(hit)
		contacts.sort_custom(func(a,b):return a.fraction<b.fraction)
		for hit in contacts:
			if hitSolidThisSwing:break
			if hit.surfaceType=="FLESH":
				if hitEntitiesThisSwing.has(hit.targetId):continue
				hitEntitiesThisSwing[hit.targetId]=true
			else:hitSolidThisSwing=true
			router.route(hit)
			if hitSolidThisSwing and spec.solidSurfaceSelfDamage>0 and router.matrix[hit.surfaceType].isHardSolid:
				onHitWindowClose()
				state=State.SELF_RECOIL
				break
		if t>=spec.close:onHitWindowClose()
	previous=markers
	if t>=1:
		onHitWindowClose()
		state=State.IDLE


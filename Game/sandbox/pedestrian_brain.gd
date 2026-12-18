extends RefCounted
class_name PedestrianBrain
var bus
var g
var cfg
var actor
var ai
var personality
var state="WALK"
var timer=0.0
var stare=0.0
var touching=false
var goal=Vector3.ZERO
var escape=Vector3.ZERO
var phase=0.0
var icon
var recording=false

func _init(city,n):
	bus=city
	g=bus.g
	cfg=city.cfg
	actor=n
	ai=g.combat.brain(n)
	personality=bus.personality()

func change(next,seconds=0.0,bark=""):
	state=next
	timer=seconds
	recording=false
	if icon:icon.hide()
	if not bark.is_empty():bus.barks.say(actor,bark)
	if next=="RETALIATE_COMBAT":ai.state=next
	if next in ["WITNESS_REPORT","SPECTATE_TAMASHA"]:
		recording=next=="WITNESS_REPORT" or randf()<cfg.recordChance
		if recording:
			if not icon:
				icon=Label3D.new()
				actor.add_child(icon)
				icon.position.y=2.68
				icon.pixel_size=.009
				icon.outline_size=14
				icon.billboard=BaseMaterial3D.BILLBOARD_ENABLED
				icon.modulate=Color.GOLD
			icon.text="REC"
			icon.show()

func face(d):
	if d.length_squared()>.001:actor.rotation.y=atan2(-d.x,-d.z)

func flee(d):
	escape=d.normalized()
	change("FLEE",cfg.escalate,"panic_flee")

func bump(speed):
	if ai.busy():return
	stare=0
	var hard=speed>=cfg.hardBump
	var d=(actor.position-g.pos).slide(Vector3.UP).normalized()
	face(-d)
	ai.stagger=g.combat.router.config.staggerSeconds
	ai.impulse=d*(cfg.hardBump if hard else .35)
	if hard and actor.has_meta("held_prop"):
		var prop=actor.get_meta("held_prop")
		prop.reparent(g)
		prop.position.y=g.combat.floor_y(actor.position)
		actor.remove_meta("held_prop")
	if hard and personality=="AGGRESSIVE":
		change("RETALIATE_COMBAT",0,"bump_hard_aggro")
	elif hard:
		escape=d
		change("FLEE",cfg.escalate,"bump_light")
	else:change("ANNOYED",cfg.reactionSeconds,"bump_light")

func threat(data):
	var d=(actor.position-data.point).slide(Vector3.UP)
	if ai.busy() or d.length()>cfg.threatRadius or state in ["FLEE","WITNESS_REPORT"]:return
	if personality=="TIMID" or (data.swing and state=="SPECTATE_TAMASHA" and d.normalized().dot(-g.player.basis.z)>.75 and d.length()<=cfg.ring[1]):
		flee(d)
	elif personality=="NORMAL" and state in ["IDLE","WALK"] and randf()<cfg.recordChance:
		watch(data.point,0)
		recording=true

func watch(point,angle):
	goal=point+Vector3.FORWARD.rotated(Vector3.UP,angle)*randf_range(cfg.ring[0],cfg.ring[1])
	change("SPECTATE_TAMASHA",cfg.threatRadius,"tamasha_cheer")

func step(d,speed,dt):
	face(d)
	ai.move_by(d.normalized()*minf(d.length(),dt*speed))
	actor.position.y=g.combat.floor_y(actor.position)
	phase+=dt*speed*4
	g.Actors.walk(actor,phase,.42)

func tick(dt):
	if not actor.visible:return
	if ai.state!="IDLE":
		if state!=ai.state:change(ai.state)
		return
	if ai.stagger>0:return
	if state in ["RETURN","RETALIATE_COMBAT","DEAD"]:change("WALK")
	var d=(actor.position-g.pos).slide(Vector3.UP)
	var contact=not g.driving and g.pos.y<1 and d.length()<=actor.get_meta("movement_radius")+.24
	if contact and not touching:bus.PlayerBumpedNpc.emit({"actor":actor,"impactSpeed":maxf(bus.contact_speed,g.motion.velocity.length())})
	touching=contact
	if ai.busy():return
	var looking=not g.driving and d.length()<cfg.stareRadius and g.motion.velocity.length()<.1 and d.normalized().dot(-g.player.basis.z)>.8
	if looking and state in ["IDLE","ANNOYED"]:
		stare+=dt
		if stare>cfg.stareTime+cfg.escalate:
			if personality=="AGGRESSIVE":change("RETALIATE_COMBAT")
			else:flee(d)
			stare=0
		elif stare>cfg.stareTime and state=="IDLE":change("ANNOYED",cfg.escalate,"stare_annoyed")
	else:stare=0
	timer-=dt
	if state=="WALK":
		if looking:change("IDLE",cfg.stareTime)
		elif actor.get_meta("roam",false) or not actor in g.people:
			if timer<=0:
				timer=cfg.escalate
				escape=[Vector3.FORWARD,Vector3.BACK,Vector3.RIGHT,Vector3.LEFT].pick_random()
			step(escape,1.3,dt)
		return
	if timer<=0 and (not looking or state not in ["IDLE","ANNOYED"]) and state!="WITNESS_REPORT":
		change("WALK")
		return
	if state=="FLEE":
		step(escape*cfg.flightSpeed,cfg.flightSpeed,dt)
		return
	var diff=(goal-actor.position).slide(Vector3.UP)
	if state=="SPECTATE_TAMASHA" and diff.length()>.25:
		step(diff,cfg.flightSpeed,dt)
		return
	face(-d)
	g.Actors.walk(actor,0,0)
	if state in ["SPECTATE_TAMASHA","WITNESS_REPORT"]:
		if not recording and randf()<dt*.25:bus.barks.say(actor,"tamasha_cheer")
		ai.rig.set_bone_pose_rotation(7,Quaternion(Vector3.RIGHT,-1.3 if recording else -2+sin(timer*6)*.5))
		ai.rig.set_bone_pose_rotation(8,Quaternion(Vector3.RIGHT,-1.2))

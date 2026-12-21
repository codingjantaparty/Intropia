extends Node3D
const Bat=preload("res://bat.gd")
const GRAVITY=Vector3(0,-9.81,0)
var arc_points=PackedVector3Array()
const DURATION={"jab":0.42,"swing":0.73,"throw":0.62}
var game
var slots=["Cricket bat","","","","",""]
var selected=-1
var bat:Node3D
var partner:Node3D
var targets=[]
var reactions={}
var action=""
var clock=0.0
var attack_yaw=0.0
var attack_pitch=0.0
var previous_hand=Vector3.ZERO
var previous_tip=Vector3.ZERO
var struck=false
var flash=0.0
var hits=0
var airborne=false
var velocity=Vector3.ZERO
var spin=Vector3.ZERO
var armed=false
var aiming=false
var aim_point=Vector3.ZERO
var aim_actor=null
var destination=Vector3.ZERO
var impact=AudioStreamPlayer.new()
var swish=AudioStreamPlayer.new()
var recovery=0.0

func setup(host,vendor):
	game=host
	bat=Bat.create(self)
	bat.visible=false
	targets=game.people.duplicate()
	if game.test:
		partner=game.Actors.human(self,0)
		partner.position=Vector3(-2.42,0,26.6)
		partner.rotation.y=PI
		targets.append(partner)
	targets.append(vendor)
	for npc in targets:
		reactions[npc]={"home":npc.position,"offset":Vector3.ZERO,"v":Vector3.ZERO,"time":0.0}
	add_child(impact)
	add_child(swish)
	impact.stream=sound_clip(true)
	swish.stream=sound_clip(false)
	swish.volume_db=-14
	impact.volume_db=-8

func sound_clip(hit):
	var clip=AudioStreamWAV.new()
	clip.format=AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate=22050
	var bytes=PackedByteArray()
	bytes.resize(10000)
	var rng=RandomNumberGenerator.new()
	rng.seed=12
	var wind=0.0
	for i in 5000:
		var t=i/22050.0
		wind=lerpf(wind,rng.randf_range(-1,1),0.23)
		var value=wind*sin(PI*i/5000.0)
		if hit:value=wind*exp(-43*t)+0.55*sin(TAU*t*(147-200*t))*exp(-24*t)
		bytes.encode_s16(i*2,int(value*17200))
	clip.data=bytes
	return clip

func carrying():
	return slots.has("Cricket bat")

func equipped():
	return selected>=0 and slots[selected]=="Cricket bat"

func pickup_range():
	return not carrying() and not airborne and game.pos.distance_to(bat.position)<2.25

func cancel():
	aiming=false
	action=""
	clock=0
	game.player.grip(false)
	if carrying():bat.visible=false

func reset_player():
	cancel()
	if not carrying():
		# R recovers items that ended up behind scenery.
		airborne=false
		bat.rotation=Vector3(PI/2,0,0)
		bat.position=Vector3(-4.16,0.04,30.4)
		bat.visible=true

func choose(i):
	if action!="":return
	aiming=false
	selected=i if i>=0 and slots[i]!="" and selected!=i else -1
	if carrying():bat.visible=equipped()

func handle(e):
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode>=KEY_1 and e.keycode<=KEY_6:choose(e.keycode-KEY_1)
		if e.keycode==KEY_0:choose(-1)
		if action!="":return
		if e.keycode==KEY_G and equipped():
			release(false)
		if e.keycode==KEY_F:
			if pickup_range() and not solid((bat.position+game.pos)*0.5+Vector3.UP*0.65):
				var slot=slots.find("")
				if slot>=0:
					slots[slot]="Cricket bat"
					choose(slot)
					game.tell("Cricket bat picked up")
			elif not carrying():game.tell("Move closer to the bat to pick it up")
	if e is InputEventMouseButton:
		if e.button_index==MOUSE_BUTTON_LEFT and e.pressed:
			aiming=false
			begin("swing" if equipped() else "jab")
		if e.button_index==MOUSE_BUTTON_RIGHT:
			if e.pressed:aiming=equipped() and action==""
			elif aiming:
				aiming=false
				begin("throw")

func begin(kind):
	if action!="" or game.driving or (kind!="jab" and not equipped()):return
	trace_aim()
	action=kind
	clock=0
	struck=false
	destination=aim_point
	var delta=destination-(game.player.position+Vector3.UP*1.34)
	attack_yaw=atan2(-delta.x,-delta.z)
	attack_pitch=clampf(atan2(delta.y,Vector2(delta.x,delta.z).length()),-0.73,0.47)
	previous_hand=hand()
	previous_tip=previous_hand
	if not game.test:
		swish.pitch_scale=1.51 if kind=="jab" else 0.87
		swish.play()

func floor_y(p):
	var curb=minf(26-absf(absf(p.x)-26),26-absf(absf(p.z)-26))
	return 0.155 if curb>7.18 else 0.0

func solid(p):
	if not game.clear_at(p,0.04):return true
	for r in game.fleet:
		var half=game.Actors.size_of(r)
		var local=r.to_local(p)
		if local.y<(1.46 if half.y>2 else 1.82) and absf(local.x)<half.x and absf(local.z)<half.y:return true
	return false

func body_at(p,margin=0.0):
	for npc in targets:
		var d=p-npc.position
		d.y-=clampf(d.y,0.29,1.57)
		if d.length_squared()<pow(0.315+margin,2):return npc
	return null

func trace_aim():
	aim_actor=null
	var direction=-game.cam.global_basis.z
	var start=game.cam.global_position
	var near=maxf(0.0,(game.player.position+Vector3.UP*1.32-start).dot(direction))
	for i in 226:
		aim_point=start+direction*(near+0.13*i)
		if aim_point.y<=floor_y(aim_point)+0.035 or solid(aim_point):break
		aim_actor=body_at(aim_point)
		if aim_actor:break
	aim_point.y=maxf(floor_y(aim_point)+0.045,aim_point.y)

const CARRY=Vector3(.25,-.57,-.79)
const RAISED=Vector3(.21,.94,.13)
const WRIST=Vector3(.015,0,.061)

func hand():
	var p=game.player
	if p.bat_hand.visible:return p.bat_hand.global_position
	return p.elbows[1].to_global(Vector3(0,-.326,0))

func hold(axis):
	var p=game.player
	var arm=p.elbows[1]
	var wrist=arm.to_global(Vector3(0,-.25,0))
	# The bat and curled fingers share one transform. Align the wrist to
	# the end of the forearm, even when the torso leans or rotates.
	var back=arm.global_basis.y.slide(axis)
	if action=="swing":
		var support=p.global_basis.x.cross(axis)
		back+=support*(1.0-smoothstep(.05,.9,back.length()))
	if back.length_squared()<.001:back=arm.global_basis.z.slide(axis)
	var z=back.normalized()
	var frame=Basis(axis.cross(z),axis,z).orthonormalized()
	p.bat_hand.global_transform=Transform3D(frame,wrist-frame*WRIST)
	bat.global_transform=p.bat_hand.global_transform.translated_local(Vector3.UP*Bat.GRIP)
	bat.visible=true

func animate(dt):
	var p=game.player
	if action=="" and not equipped():return
	var t=clock/DURATION[action] if action!="" else 0.0
	var yaw=game.yaw+game.orbit if action=="" else attack_yaw
	if aiming or action!="":
		p.rotation.y=lerp_angle(p.rotation.y,yaw,1-exp(-dt*28))
	var base=p.global_basis
	var shoulder=p.shoulders[1]
	var elbow=p.elbows[1]
	var raised=aiming or action=="throw"
	if equipped():
		shoulder.rotation=Vector3(.34 if raised else -.32,0,.28)
		elbow.rotation.x=1.12 if raised else .20
	if action=="":
		hold((base*(RAISED if raised else CARRY)).normalized())
		return
	var load=smoothstep(0,0.25,t)
	var reach=smoothstep(0.24,0.49,t)
	var follow=smoothstep(0.49,0.69,t)
	var blend=smoothstep(0,0.18,t)*(1-smoothstep(0.67,1.0,t))
	var twist=(-0.51*load+0.92*reach+0.34*follow)*blend
	p.torso.rotation.y+=twist
	p.head.rotation.y-=twist*0.7
	p.shoulders[0].rotation.x=lerpf(p.shoulders[0].rotation.x,0.24,blend)
	p.elbows[0].rotation.x=lerpf(p.elbows[0].rotation.x,1.88,blend)
	var elbow_angle=lerpf(1.86,0.17,reach)+0.44*follow
	var arm_angle=lerpf(-0.33,1.46+attack_pitch,reach)-0.36*follow
	if action=="throw":
		arm_angle=lerpf(3.55,1.74,reach)-1.31*follow
		elbow_angle=lerpf(1.09,0.16,reach)
	shoulder.rotation=shoulder.rotation.lerp(Vector3(arm_angle,0,0.19),blend)
	elbow.rotation.x=lerpf(elbow.rotation.x,elbow_angle,blend)
	var fist=hand()
	var tip=fist
	if equipped():
		var axis=(RAISED if raised else CARRY).normalized()
		if action=="swing":
			var arc=lerpf(-1.61,1.35,smoothstep(0.23,0.69,t))
			var dir=Vector3(0,0,-1).rotated(Vector3.RIGHT,attack_pitch+0.54-0.98*reach*0.52-0.4*follow).rotated(Vector3.UP,arc)
			axis=axis.slerp(dir,blend)
		else:axis=axis.slerp(Vector3(0.15,0.88,0.44).normalized(),blend)
		hold((base*axis).normalized())
		fist=hand()
		tip=bat.position+bat.basis.y*0.31
		if action=="throw" and t>=0.45:release(true)
	if t>0.28 and t<0.68 and action!="throw" and not struck:
		# Sweep the hand and full blade between consecutive animation poses.
		var steps=maxi(1,ceili(previous_tip.distance_to(tip)/0.065))
		for j in range(1,steps+1):
			var u=float(j)/steps
			var a=previous_hand.lerp(fist,u)
			var b=previous_tip.lerp(tip,u)
			for k in (10 if action=="swing" else 1):
				var point=a.lerp(b,k/9.0)
				if solid(point):
					struck=true
					break
				var npc=body_at(point,0.099)
				if npc:
					var rate=(tip-previous_tip).length()/dt
					react(npc,-base.z,clampf(rate*0.31,1.6,3.1 if action=="jab" else 5.2))
					struck=true
					break
			if struck:break
	previous_tip=tip
	previous_hand=fist
	if t>=1:action=""

func launch(origin,target):
	var delta=target-origin
	var time=clampf(delta.length()/15.0,0.18,1.72)
	return ((delta-GRAVITY*time*time*0.5)/time).limit_length(19)

func show_arc():
	arc_points.clear()
	var origin=game.player.position+Vector3.UP*1.82- game.cam.basis.z*0.52
	var v=launch(origin,aim_point)
	var duration=clampf(origin.distance_to(aim_point)/15.0,0.18,1.72)
	for i in range(1,25):
		var t=duration*i/24.0
		var p=origin+v*t+GRAVITY*0.5*t*t
		arc_points.append(p)
		if solid(p) or body_at(p) or p.y<=floor_y(p):break

func release(thrown):
	game.player.grip(false)
	aiming=false
	slots[selected]=""
	selected=-1
	airborne=true
	armed=thrown
	bat.visible=true
	var dir=Vector3.FORWARD.rotated(Vector3.UP,game.yaw+game.orbit)
	if not thrown:bat.position=game.player.position+Vector3.UP*0.88+dir*0.44
	if solid(bat.position):bat.position=game.player.position+Vector3.UP*1.15
	if thrown:
		velocity=launch(bat.position,destination)
		spin=dir.cross(Vector3.UP)*15+Vector3.UP*1.3
	else:
		velocity=dir*1.25+game.motion.velocity*0.36
		spin=Vector3(3,0.7,2.1)
	recovery=0

func react(npc,dir,power):
	var r=reactions[npc]
	r.v=Vector3(dir.x,0,dir.z).normalized()*power
	r.time=0.61
	flash=0.19
	hits+=1
	if not game.test:
		impact.pitch_scale=clampf(1.48-power*0.12,0.73,1.35)
		impact.play()

func simulate_bat(dt):
	recovery+=dt
	var steps=maxi(1,ceili((velocity.length()+spin.length()*0.55)*dt/0.06))
	var h=dt/steps
	for i in steps:
		var next=bat.position+velocity*h+GRAVITY*h*h*0.5
		velocity+=GRAVITY*h
		if spin.length()>0.001:bat.basis=(Basis(spin.normalized(),spin.length()*h)*bat.basis).orthonormalized()
		var blocked=false
		for j in 8:
			var q=next+bat.basis.y*(-0.55+j*0.123)
			if solid(q):
				blocked=true
				break
			if armed:
				var npc=body_at(q,0.065)
				if npc:
					react(npc,velocity,clampf(velocity.length()*0.29,1.5,5))
					armed=false
					velocity=velocity*(-0.19)+Vector3.UP*1.6
					spin*=0.51
					break
		if blocked:
			var x_block=solid(Vector3(next.x,next.y,bat.position.z))
			var z_block=solid(Vector3(bat.position.x,next.y,next.z))
			velocity.x*=(-0.28 if x_block or not z_block else 0.7)
			velocity.z*=(-0.28 if z_block or not x_block else 0.7)
			spin*=0.34
			armed=false
			next=bat.position+Vector3.UP*velocity.y*h
		var floor_level=floor_y(next)+0.045
		var bottom=minf(-0.55*bat.basis.y.y,0.32*bat.basis.y.y)
		if next.y+bottom<=floor_level and velocity.y<=0:
			armed=false
			next.y=floor_level-bottom
			velocity=Vector3(velocity.x*0.58,-velocity.y*0.28,velocity.z*0.58)
			spin*=0.45
			if velocity.length()<1.17 or recovery>3:
				bat.rotation=Vector3(PI/2,atan2(bat.basis.y.x,bat.basis.y.z),0)
				next.y=floor_level
				airborne=false
		bat.position=next
		if not airborne:break

func tick(dt):
	flash=maxf(0,flash-dt)
	for npc in targets:
		var r=reactions[npc]
		if npc==partner or npc==targets.back():npc.position=r.home
		r.time=maxf(0,r.time-dt)
		var candidate=r.offset+r.v*dt
		if game.clear_at(npc.position+candidate,0.24):r.offset=candidate
		r.v*=exp(-5.8*dt)
		if r.time==0:r.offset=r.offset.move_toward(Vector3.ZERO,dt*0.78)
		npc.position+=r.offset
		npc.rotation.x=0.34*sin(r.time/0.61*PI)*signf(r.v.dot(npc.basis.z))
	if airborne:simulate_bat(dt)
	if game.driving:return
	trace_aim()
	if aiming:show_arc()
	game.player.grip(equipped() or action!="",equipped())
	if action!="":clock+=dt
	animate(dt)





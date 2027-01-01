extends Node3D
const Bat=preload("res://bat.gd")
const Layout=preload("res://island/layout.gd")
const ParkPlan=preload("res://island/park_plan.gd")
const Terrain=preload("res://island/terrain.gd")
const GRAVITY=Vector3(0,-9.81,0)
var arc_points=PackedVector3Array()
const Brain=preload("res://melee/npc_combat_brain.gd")
const Melee=preload("res://melee/melee_combat_controller.gd")
var world=preload("res://melee/combat_world.gd").new()
var router=preload("res://melee/combat_impact_router.gd").new()
var melee=Melee.new()
var DURATION={}
var game
var slots=["Baseball bat","","","","",""]
var selected=-1
var bat:Node3D
var targets=[]
var action=""
var clock=0.0
var attack_yaw=0.0
var attack_pitch=0.0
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
var recovery=0.0

func setup(host):
	game=host
	world.game=game
	world.vehicles(game.fleet)
	world.register(game.player)
	add_child(router)
	router.setup(host,world)
	melee.setup(game.player,router)
	var cfg=router.config
	DURATION={"jab":cfg.weapons.unarmed_punch.seconds,"swing":cfg.weapons.baseball_bat.seconds,"throw":cfg.throwSeconds}
	bat=Bat.baseball(self)
	bat.visible=false
	for npc in game.people:register_actor(npc)

func register_actor(npc):
	if not targets.has(npc):targets.append(npc)
	var ai=Brain.new()
	ai.setup(npc,router)
	router.brains[npc.get_instance_id()]=ai

func brain(npc):
	return router.brains.get(npc.get_instance_id())

func busy(npc):
	var ai=brain(npc)
	return ai and ai.busy()

func weapon_id():
	return "baseball_bat" if equipped() else "unarmed_punch"

func carrying():
	return slots.has("Baseball bat")

func equipped():
	return selected>=0 and slots[selected]=="Baseball bat"

func pickup_range():
	return not carrying() and not airborne and game.pos.distance_to(bat.position)<2.25

func cancel():
	melee.cancel()
	aiming=false
	action=""
	clock=0
	game.player.grip(false)
	if carrying():
		if bat.get_parent()!=self:bat.reparent(self,true)
		bat.visible=false

func reset_player():
	cancel()
	for ai in router.brains.values():ai.reset()
	router.last_target=null
	router.last={}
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
	if carrying():
		if not equipped() and bat.get_parent()!=self:bat.reparent(self,true)
		bat.visible=equipped()
		if equipped():game.city.brandish(false)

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
					slots[slot]="Baseball bat"
					choose(slot)
					game.tell("Baseball bat picked up")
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
	if game.city.body.down:return
	if game.driving or (kind!="jab" and not equipped()):return
	if action!="":
		if kind==action and kind!="throw":melee.start(weapon_id())
		return
	if kind!="throw":
		if not melee.start(weapon_id()):return
	else:router.fx.sound(["whoosh1","whoosh2"],hand(),8)
	trace_aim(true)
	action=kind
	game.city.brandish(true)
	clock=0
	destination=aim_point
	var delta=destination-(game.player.position+Vector3.UP*1.34)
	attack_yaw=atan2(-delta.x,-delta.z)
	attack_pitch=clampf(atan2(delta.y,Vector2(delta.x,delta.z).length()),-0.73,0.47)

func floor_y(p):
	var p2=Vector2(p.x,p.z)
	if Layout.DOCK_RECT.has_point(p2):return Layout.DOCK_HEIGHT
	if p.x<0. and p.z>45. and p.z<160.:
		var cafe_y=Layout.Cafe.floor_y(p)
		if cafe_y>0.:return maxf(cafe_y,Layout.sidewalk_height(p2))
	if Layout.Nova.SITE.has_point(p2):
		return Layout.Nova.floor_y(p)
	var deck=maxf(ParkPlan.deck_y(p2),Layout.coaster_deck_y(p2,p.y))
	return maxf(maxf(deck,Layout.sidewalk_height(p2)),Terrain.height(p2))

func solid(p,vehicles=game.fleet):
	if not game.clear_at(p,0.04,true):return true
	for r in vehicles:
		if not r.visible:continue
		var half=game.Actors.size_of(r)
		var local=r.to_local(p)
		if local.y<(1.46 if half.y>2 else 1.82) and absf(local.x)<half.x and absf(local.z)<half.y:return true
	return false

func body_at(p,margin=0.0,actors=targets):
	for npc in actors:
		if not world.hurtboxes.has(npc.get_instance_id()):continue
		var d=p-npc.position
		d.y-=clampf(d.y,0.29,1.57)
		if d.length_squared()<pow(0.315+margin,2):return npc
	return null

func trace_aim(force:bool=false):
	aim_actor=null
	var direction=-game.cam.global_basis.z
	var start=game.cam.global_position
	var near=maxf(0.0,(game.player.position+Vector3.UP*1.32-start).dot(direction))
	var origin=Vector2(start.x,start.z)
	var end=origin+Vector2(direction.x,direction.z)*(near+30)
	var actors=[]
	for n in targets:
		if not n.visible:continue
		var center=Vector2(n.position.x,n.position.z)
		if Geometry2D.get_closest_point_to_segment(center,origin,end).distance_squared_to(center)<.11:actors.append(n)
	# Skip expensive 226-step terrain/solid raymarch when idle with no NPC near the aim line
	# (begin() always calls trace_aim(true) directly when attacking/throwing).
	if not force and not aiming and action=="" and actors.is_empty():
		aim_point=start+direction*(near+12.0)
		return
	var vehicles=[]
	for v in game.fleet:
		if not v.visible:continue
		var center=Vector2(v.position.x,v.position.z)
		if Geometry2D.get_closest_point_to_segment(center,origin,end).distance_squared_to(center)<=game.Actors.size_of(v).length_squared():vehicles.append(v)
	var max_d=29.25
	var hit_d=max_d
	var step_c=0.52
	var d=0.0
	while d<=max_d:
		var q=start+direction*(near+d)
		if q.y<=floor_y(q)+0.035 or solid(q,vehicles) or body_at(q,0,actors)!=null:
			hit_d=d
			break
		d+=step_c
	var start_f=maxf(0.0,hit_d-step_c)
	var end_f=minf(max_d,hit_d+0.13)
	var f=start_f
	while f<=end_f:
		aim_point=start+direction*(near+f)
		if aim_point.y<=floor_y(aim_point)+0.035 or solid(aim_point,vehicles):break
		aim_actor=body_at(aim_point,0,actors)
		if aim_actor:break
		f+=0.13
	aim_point.y=maxf(floor_y(aim_point)+0.045,aim_point.y)

const CARRY=Vector3(.25,-.57,-.79)
const RAISED=Vector3(.21,.94,.13)
const WRIST=Vector3(.015,0,.061)

func hand():
	var p=game.player
	if p.bat_hand.visible:return p.bat_hand.global_position
	return p.fist_socket(action=="jab" and melee.left)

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
	if bat.get_parent()!=p.bat_hand:bat.reparent(p.bat_hand,false)
	bat.transform=Transform3D(Basis.IDENTITY,Vector3.UP*Bat.GRIP)
	bat.visible=true

func animate(dt):
	var p=game.player
	if action=="" and not equipped():return
	var t=clock/DURATION[action] if action!="" else 0.0
	var yaw=game.yaw+game.orbit if action=="" else attack_yaw
	if aiming or action!="":
		p.rotation.y=lerp_angle(p.rotation.y,yaw,1-exp(-dt*28))
	var base=p.global_basis
	var active=0 if action=="jab" and melee.left else 1
	var guard=1-active
	var side=1 if active else -1
	var shoulder=p.shoulders[active]
	var elbow=p.elbows[active]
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
	var twist=side*(-0.51*load+0.92*reach+0.34*follow)*blend
	p.torso.rotation.y+=twist
	p.head.rotation.y-=twist*0.7
	p.shoulders[guard].rotation.x=lerpf(p.shoulders[guard].rotation.x,0.24,blend)
	p.elbows[guard].rotation.x=lerpf(p.elbows[guard].rotation.x,1.88,blend)
	var elbow_angle=lerpf(1.86,0.17,reach)+0.44*follow
	var arm_angle=lerpf(-0.33,1.46+attack_pitch,reach)-0.36*follow
	if action=="throw":
		arm_angle=lerpf(3.55,1.74,reach)-1.31*follow
		elbow_angle=lerpf(1.09,0.16,reach)
	if melee.state==Melee.State.SELF_RECOIL:
		arm_angle=.36
		elbow_angle=1.92
	shoulder.rotation=shoulder.rotation.lerp(Vector3(arm_angle,0,.19*side),blend)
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
		tip=bat.to_global(Vector3.UP*.31)
		if action=="throw" and t>=0.45:release(true)
	if action!="throw":
		var markers=[fist,fist.lerp(tip,.5),tip] if equipped() else [fist]
		melee.advance(dt,markers)
	if t>=1:
		var next=action
		action=""
		if melee.buffered:
			melee.buffered=false
			begin(next)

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
	if bat.get_parent()!=self:bat.reparent(self,true)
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
					router.route({"attackerId":game.player.get_instance_id(),"targetId":npc.get_instance_id(),
						"weaponId":"baseball_bat","surfaceType":"FLESH","hitZone":"TORSO",
						"hitPoint":q,"hitNormal":-velocity.normalized(),"swingDirection":velocity.normalized(),"velocity":velocity.length()})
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
	router.tick(dt)
	for ai in router.brains.values():
		if ai.actor.visible and not game.city.impacts.reactions.active.has(ai.actor):ai.tick(dt)
	if melee.freeze>0:
		melee.freeze=maxf(0,melee.freeze-dt)
		return
	if airborne:simulate_bat(dt)
	if game.driving or game.city.body.down or game.solo_action or (game.social and game.social.busy()):return
	trace_aim()
	if aiming:show_arc()
	game.player.grip(equipped() or action!="",equipped())
	if action!="":clock+=dt
	animate(dt)





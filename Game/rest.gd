extends RefCounted
# Rest poses run from shared timestamps so a late observer sees the same phase.
const Motion=preload("res://motion.gd")
const GROUND_MS=1250
const ROLL_MS=1100
const SEAT_MS=1400

static func active(a):
	return a.get("kind","")=="seat" or (a.get("kind","")=="emote" and a.index==5)

static func recline(a,now):
	a.lie=maxi(now,a.start+GROUND_MS)

static func rise(a,now):
	if a.end:return
	var duration=SEAT_MS if a.kind=="seat" else GROUND_MS
	if a.has("lie"):duration+=clampi(now-a.lie,0,ROLL_MS)
	a.end=now+clampi(now-a.start,1,duration)

static func guide(a):
	if a.end:return []
	if a.kind=="seat":return [["C","Stand up"]]
	if a.has("lie"):return [["L","Stand up"]]
	return [["L","Lie down"],["E","Stand up"]]

static func animate(h,a,clock,seat):
	var t=maxf(0.,(clock-a.start)*.001)
	var left=maxf(0.,(a.end-clock)*.001) if a.end else INF
	var u=minf(t,left)
	h.grip(false)
	if a.kind=="seat":
		furniture(h,a,seat,u,t)
	else:
		var lie=0.
		if a.has("lie"):lie=smoothstep(0.,ROLL_MS*.001,minf((clock-a.lie)*.001,left-GROUND_MS*.001))
		floor_pose(h,u,t,lie)
	h.sync_rig()

# Approach the seat, turn, then move the hips back over the cushion.
static func furniture(h,a,seat,u,t):
	var height=seat.height if seat else .47
	var lounge=seat and seat.label=="Lounger"
	var high=height>.6
	var frame=Basis(Vector3.UP,a.yaw)
	var entry=frame.inverse()*(a.get("exit",a.pos)-a.pos)
	var front=Vector3(0,0,-.425)
	var approach=smoothstep(0.,.58,u)
	var sit=smoothstep(.58,SEAT_MS*.001,u)
	var pivot=entry.lerp(front,approach)
	# Walk around the backrest when coming from behind.
	if entry.z>.1:
		var side=signf(entry.x) if absf(entry.x)>.01 else 1.
		var width=.53
		if seat and seat.label=="Bench":
			width=1.39-side*seat.get("slot",0.)
		pivot.x+=side*maxf(0.,width-absf(pivot.x))*sin(PI*approach)
	var yaw=lerp_angle(a.get("from_yaw",a.yaw),a.yaw,approach)
	h.transform=Transform3D(Basis(Vector3.UP,yaw),a.pos+frame*pivot.lerp(Vector3.ZERO,sit))
	if u<.58:
		var step=Motion.new()
		step.pace=minf(1.48,entry.distance_to(front)*2.4)*sin(PI*u/.58)
		step.phase=.25+u/.93
		h.pose(step,0)
		return
	var rock=sin(PI*sit)
	var lean=(-.39*rock if not high else -.19*rock)+(.80 if lounge else .055)*sit
	var y=height+(.098 if h.character==0 else .09)
	var center=body(h,sit,0.,y,lean,0.,t,.25*lean)
	for i in 2:
		var s=2*i-1
		var sole=h.SOLES[h.character][i]
		var toe=(1.16 if lounge else (-.35 if high else 0.))*sit
		var foot_y=sole.x
		if lounge:foot_y=height+sole.y+.03
		elif high:foot_y=y-h.leg_lengths[i].y-.025
		var length=(h.leg_lengths[i].x+h.leg_lengths[i].y-.013) if lounge else (.36 if high else .425+.027*s)
		var foot=Vector3(s*lerpf(.12,.16,sit),lerpf(sole.x,foot_y,sit),-length*sit)
		leg(h,i,foot,toe,0.,sit)
	h.sync_rig()
	for i in 2:
		var s=2*i-1
		var target=center+Vector3(s*.157,(.098 if h.character==0 else .039)+.006*s,-.275+.016*s)
		if lounge:target=center+Vector3(s*.226,-.027,.128)
		arm(h,i,target,Vector3(s*.68,-.22,1.),palm_basis(i,Vector3.FORWARD,Vector3.DOWN),smoothstep(0.,.86,sit))

# Squat with planted feet, reach behind, then extend one leg. A second
# action rolls onto the right hip, folds the support arm and stacks the legs.
static func floor_pose(h,u,t,lie):
	var sit=smoothstep(0.,GROUND_MS*.001,u)
	var extend=smoothstep(.48,1.25,u)
	var rock=sin(PI*sit)
	# Rock back onto the pelvis as the legs extend. The ribcage follows
	# with a small counter-tilt so the waist stays relaxed under load.
	var male=h.character==0
	var lean=-.69*rock+(.53 if male else .47)*extend
	var tilt=-.17*rock+(.62 if male else .56)*extend
	var height=lerpf(.126 if male else .092,.182 if male else .165,lie)
	var center=body(h,sit,lie,height,lean,-1.12*lie,t,tilt)
	for i in 2:
		var s=2*i-1
		var sole=h.SOLES[h.character][i]
		var toe=extend*(1.24 if i==0 else .55)
		var heel=sole.x*cos(toe)+sole.y*sin(toe)
		var foot=Vector3(s*lerpf(.12,.185,sit),heel,-.18*rock-extend*((h.leg_lengths[i].x+h.leg_lengths[i].y-.01) if i==0 else .575))
		leg(h,i,foot,toe,lie,sit)
	h.sync_rig()
	for i in 2:
		var s=2*i-1
		var target=Vector3(s*.255,.059 if male else .049,.413 if male else .456)
		var pole=Vector3(s*.55,.16,1.)
		var fingers=Vector3(s*.88,0,.46)
		var palm=Vector3.DOWN
		var hand=palm_basis(i,fingers,palm)
		if i==1:
			target=target.lerp(center+Vector3(.622,.137,-.013),lie)
			target.x+=.18*sin(PI*lie)
			target.z-=.21*sin(PI*lie)
			pole=Vector3(1.,-1.1*lie,.47-.92*lie)
			hand=hand.slerp(palm_basis(i,Vector3(.6,.88,.41),Vector3(-.72,.55,-.3)),lie)
		else:
			target=target.lerp(Vector3(.30,.056,-.235),lie)
			target.x-=.23*sin(PI*lie)
			target.z-=.28*sin(PI*lie)
			pole=pole.lerp(Vector3(-.7,0,-1.),lie)
			hand=hand.slerp(palm_basis(i,Vector3(-.92,0,-.32),palm),lie)
		arm(h,i,target,pole,hand,smoothstep(.14,.93,sit))

static func body(h,weight,lie,height,lean,roll,t,tilt):
	var rest=(h.hip_rest[0]+h.hip_rest[1])*.5
	var center=Vector3(rest.x,lerpf(rest.y-.008,height,weight),rest.z)
	var breath=.014*sin(t*2.1)*weight
	h.pelvis.rotation=Vector3(tilt*(1.-lie),0,-1.47*lie)
	h.pelvis.position=center-rest+h.pelvis.basis*(h.root_rest-rest)-(h.root_rest-rest)
	h.torso.rotation=Vector3(lerpf(lean,-.04,lie)+breath,.035*weight*sin(.77*t),roll+breath*.4)
	h.head.rotation=Vector3(-lean*(1.-lie)*.66-.09*lie-breath,.102*weight*sin(.71*t),.21*lie)
	for i in 2:h.hips[i].position=center+h.pelvis.basis*(h.hip_rest[i]-rest)
	return center

static func leg(h,i,target,pitch,lie,weight):
	var side=i*2-1
	var lengths=h.leg_lengths[i]
	if lie>0:
		# Swing the feet in an arc along the ground instead of twisting
		# each thigh between the two poses through the floor.
		var angle=lie*PI*.5
		var length=lerpf(-target.z,lengths.x+lengths.y-(.051 if i==0 else .022),lie)
		target=Vector3(-sin(angle)*length+target.x*(1.-lie),lerpf(target.y,.184 if i==0 else .054,lie),-cos(angle)*length-lie*(.185 if i==0 else .092))
	var v=target-h.hips[i].position
	var d=clampf(v.length(),absf(lengths.x-lengths.y)+.004,lengths.x+lengths.y-.001)
	var alpha=acos(clampf((lengths.x*lengths.x+d*d-lengths.y*lengths.y)/(2.*lengths.x*d),-1.,1.))
	var bend=acos(clampf((d*d-lengths.length_squared())/(2.*lengths.x*lengths.y),-1.,1.))
	var y=-v.normalized()
	var x=Vector3.RIGHT.rotated(Vector3.BACK,-lie*PI*.5).slide(y).normalized()
	var axis=Basis(x,y,x.cross(y))
	var hip=axis*Basis(Vector3.RIGHT,alpha)
	var boot=Basis(Vector3.UP,-side*.09)*Basis(Vector3.RIGHT,pitch)
	boot=boot.slerp(Basis(Vector3.BACK,-1.55)*Basis(Vector3.RIGHT,-.28),lie)
	h.hips[i].basis=hip
	h.knees[i].rotation.x=-bend
	h.ankles[i].basis=(hip*h.knees[i].basis).inverse()*boot

# Solve from the actual skinned shoulder after the spine has bent. Both
# characters have different upper-arm lengths and different rest poses.
static func arm(h,i,target,pole,hand,w):
	var key="LeftArm" if i==0 else "RightArm"
	var origin=h.skel_to_hero_basis*h.skel.get_bone_global_pose(h.bone_ids[key]).origin*h.skel_scale
	var l=h.arm_lengths[i]
	var v=target-origin
	var n=v.normalized()
	var d=clampf(v.length(),absf(l.x-l.y)+.01,l.x+l.y-.001)
	var a=(l.x*l.x-l.y*l.y+d*d)/(2.*d)
	var mid=n*a+pole.slide(n).normalized()*sqrt(maxf(0.,l.x*l.x-a*a))
	var upper=Basis(Quaternion(Vector3.DOWN,mid.normalized()))
	var fore=Basis(Quaternion(mid.normalized(),(n*d-mid).normalized()))*upper
	var shoulder=h.shoulders[i]
	shoulder.basis=shoulder.basis.slerp(h.torso.basis.inverse()*upper,w)
	h.elbows[i].basis=h.elbows[i].basis.slerp(upper.inverse()*fore,w)
	h.wrists[i]=Basis.IDENTITY.slerp(fore.inverse()*hand,w)

static func palm_basis(i,fingers,palm):
	var y=-fingers.normalized()
	var x=palm.slide(y).normalized()*(1-2*i)
	return Basis(x,y,x.cross(y))

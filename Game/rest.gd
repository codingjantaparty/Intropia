extends RefCounted
# Rest poses run from shared timestamps so a late observer sees the same phase.
const Motion=preload("res://motion.gd")
const GROUND_MS=1250
const ROLL_MS=1100
const SEAT_MS=1400
const TABLE_POSTURES=["Classic","Folded Arms","Chin Rest","Crossed Legs"]
const BENCH_POSTURES=["Classic","Elbows on Knees","Crossed Legs"]
const SEAT_POSTURES=["Classic","Crossed Legs"]
const POSTURE_BLEND_S=0.34
const TABLE_TOP_Y=0.785

static func table_seat(seat):
	return seat!=null and seat.label=="Chair" and not seat.get("no_table",false)

static func bench_seat(seat):
	return seat!=null and (seat.label=="Bench" or seat.label=="Park bench" or (seat.label=="Chair" and seat.get("no_table",false)))

static func postures_for(seat)->Array:
	if seat==null:return []
	if table_seat(seat):return TABLE_POSTURES
	if bench_seat(seat):return BENCH_POSTURES
	return SEAT_POSTURES

static func is_crossed(seat,posture:int)->bool:
	var list=postures_for(seat)
	return posture>=0 and posture<list.size() and list[posture]=="Crossed Legs"

static func set_posture(a,index,now,seat=null):
	var list=postures_for(seat) if seat!=null else TABLE_POSTURES
	if list.is_empty():return false
	var next=clampi(index,0,list.size()-1)
	if a.get("posture",-1)==next:return false
	a.posture_from=a.get("posture",0)
	a.posture=next
	a.posture_at=now
	return true

static func active(a):
	return a.get("kind","")=="seat" or (a.get("kind","")=="emote" and a.index==5)

static func recline(a,now):
	a.lie=maxi(now,a.start+GROUND_MS)

static func rise(a,now):
	if a.end:return
	var duration=SEAT_MS if a.kind=="seat" else GROUND_MS
	if a.has("lie"):duration+=clampi(now-a.lie,0,ROLL_MS)
	a.end=now+clampi(now-a.start,1,duration)

static func guide(a,seat=null):
	if a.end:return []
	if a.kind=="seat":
		var list=postures_for(seat)
		if not list.is_empty():return [["P","Posture"],["1-%d"%list.size(),"Pick"],["F","Default"],["C","Stand up"]]
		return [["C","Stand up"]]
	if a.has("lie"):return [["L","Stand up"]]
	return [["L","Lie down"],["E","Stand up"]]

static func animate(h,a,clock,seat):
	var t=maxf(0.,(clock-a.start)*.001)
	var left=maxf(0.,(a.end-clock)*.001) if a.end else INF
	var u=minf(t,left)
	h.grip(false)
	var is_cross_pose=a.kind=="seat" and is_crossed(seat,clampi(int(a.get("posture",0)),0,maxi(0,postures_for(seat).size()-1)))
	var is_elbows_pose=a.kind=="seat" and bench_seat(seat) and clampi(int(a.get("posture",0)),0,maxi(0,postures_for(seat).size()-1))==1
	var is_classic_pose=a.kind=="seat" and not (seat and seat.label=="Lounger") and clampi(int(a.get("posture",0)),0,maxi(0,postures_for(seat).size()-1))==0
	var is_chin_pose=a.kind=="seat" and table_seat(seat) and clampi(int(a.get("posture",0)),0,maxi(0,postures_for(seat).size()-1))==2
	if h.has_method("set_running_grip"):h.set_running_grip(0.55 if is_chin_pose else (0.42 if is_cross_pose else (0.50 if is_elbows_pose else (0.30 if is_classic_pose else 0.0))))
	if a.kind=="seat":
		furniture(h,a,seat,u,t,clock)
	else:
		var lie=0.
		if a.has("lie"):lie=smoothstep(0.,ROLL_MS*.001,minf((clock-a.lie)*.001,left-GROUND_MS*.001))
		floor_pose(h,u,t,lie)
	h.sync_rig()

static func reset_chair(seat):
	if seat==null or not seat.has("chair_node"):return
	var node=seat.chair_node
	if is_instance_valid(node) and seat.has("chair_rest"):
		node.position=seat.chair_rest

static func _table_metrics(seat)->Dictionary:
	return {
		"top_y":float(seat.get("table_top_y",TABLE_TOP_Y)) if seat else TABLE_TOP_Y,
		"edge_d":float(seat.get("table_edge_dist",0.57)) if seat else 0.57,
		"depth":float(seat.get("table_depth",1.50)) if seat else 1.50,
		"has_chair":seat!=null and seat.has("chair_node") and is_instance_valid(seat.chair_node),
	}

# Adaptively solves chair slide, forward seat scoot, torso lean, and tabletop elbow
# coordinates so elbows touch the table surface cleanly for ANY table height & gap.
static func _solve_table_fit(h,seat,posture:int)->Dictionary:
	var tm=_table_metrics(seat)
	var height=seat.height if seat else .50
	var male=h.character==0
	if posture not in [1,2]:
		return {"slide":0.,"scoot":0.,"lean":.01 if posture==3 else .055,"head_x":-.01 if posture==3 else -.036,
			"elbow_y":tm.top_y,"elbow_z":-(tm.edge_d+0.10),"top_y":tm.top_y,"inset":0.10,"edge_eff":tm.edge_d,"drop":0.0}
	var elbow_r=0.042 if male else 0.028
	var elbow_y=tm.top_y+elbow_r
	var low_clearance=tm.top_y<0.68
	var ideal_edge=0.30 if low_clearance else (0.24 if posture==2 else 0.26)
	var slide=clampf(tm.edge_d-ideal_edge,0.0,0.58) if tm.has_chair else 0.0
	var edge_eff=tm.edge_d-slide
	var scoot=-clampf(edge_eff-ideal_edge,0.0,0.18)
	var inset=clampf(0.11 if posture==2 else 0.14,0.06,tm.depth*0.28)
	var elbow_z=-(edge_eff+inset)
	var lu=(h.arm_lengths[0].x+h.arm_lengths[1].x)*0.5 if h.arm_lengths.size()>=2 else 0.21
	var hip_y=height+(.098 if male else .090)
	var dy=maxf(0.08,hip_y+0.44-elbow_y)
	var init_lean=-clampf(acos(clampf((hip_y-elbow_y+0.44*0.72)/0.44,0.2,0.99)),0.22,0.88)
	if dy<0.20:init_lean=-0.22
	var head_x=clampf(-init_lean*0.86,0.08,0.82) if posture==2 else clampf(-init_lean*0.78,0.08,0.70)
	return {"slide":slide,"scoot":scoot,"lean":init_lean,"head_x":head_x,
		"elbow_y":elbow_y,"elbow_z":elbow_z,"top_y":tm.top_y,"inset":inset,"edge_eff":edge_eff,"drop":0.0,"lu":lu}

# Iteratively adjusts torso lean (and gentle seat drop only on ultra-low tables) against
# the REAL live skinned shoulder bone so elbows land flush on top of ANY table height
# and well past the tabletop rim without detaching or hovering.
static func _refine_table_body(h,sit:float,y:float,t:float,tilt_k:float,scoot:float,fit:Dictionary,posture:int)->Vector3:
	var lu=float(fit.lu)
	var max_u=lu*0.95
	var max_dy=lu*0.80
	var lean=float(fit.lean)
	var drop=0.0
	var elbow_y=float(fit.elbow_y)
	var elbow_z=float(fit.elbow_z)
	var ex=0.145 if h.character==0 else 0.122
	var center=Vector3.ZERO
	for _iter in 18:
		center=body(h,sit,0.,y-drop,lean*sit,0.,t,tilt_k*lean*sit,scoot*sit)
		h.sync_rig()
		if not h.bone_ids.has("LeftArm"):break
		var sh=h.skel_to_hero_basis*h.skel.get_bone_global_pose(h.bone_ids.LeftArm).origin*h.skel_scale
		var dy=sh.y-elbow_y
		var dist_3d=sh.distance_to(Vector3(-ex,elbow_y,elbow_z))
		if dy<=max_dy and dist_3d<=max_u:
			break
		if lean>-1.04:
			lean-=0.06
		elif dy>max_dy and drop<0.12:
			drop+=0.015
		elif scoot>-0.22:
			scoot-=0.02
		else:
			break
	var head_x=clampf(-lean*0.92,0.10,0.92) if posture==2 else clampf(-lean*0.86,0.10,0.78)
	fit["lean"]=lean
	fit["head_x"]=head_x
	fit["scoot"]=scoot
	fit["drop"]=drop
	h.head.rotation.x=lerpf(h.head.rotation.x,head_x-.014*sin(t*2.1),sit)
	return center

static func _table_elbow_pose(h,i:int,posture:int,chin:Vector3,breath:float,fit:Dictionary)->Array:
	var s=2*i-1
	var male=h.character==0
	var ex=s*((0.155 if male else 0.130) if posture==2 else (0.195 if male else 0.168))
	var elbow_t=Vector3(ex,fit.elbow_y,fit.elbow_z)
	if posture==1:
		# Forearms folded across the tabletop ahead of the planted elbows.
		# Lift wrist and counter-pitch fingers upward to cancel the Mixamo hand rest curl
		# so knuckles and fingertips rest flush on top of ANY table height without clipping.
		var hx=-s*(0.085 if male else 0.070)
		var hy=fit.top_y+((0.024 if i==0 else 0.040) if male else (0.024 if i==0 else 0.040))+breath*0.003
		var hz=fit.elbow_z-(0.115 if male else 0.098)-(0.022 if i==1 else 0.0)
		var fy=0.22 if male else 0.14
		var fdir=Vector3(-s*0.84,fy,-0.53).normalized()
		return [elbow_t,Vector3(hx,hy,hz),palm_basis(i,fdir,Vector3.DOWN)]
	# Chin Rest: forearms angle up & inward from planted elbows; wrists sit apart under
	# the jawline so fingertips clasp neatly at the center without protruding past cheeks.
	var hand_t=chin+Vector3(s*(0.086 if male else 0.072),-0.048 if i==0 else -0.034,0.006 if i==0 else -0.014)+Vector3(0,breath*0.003,0)
	var fingers=Vector3(-s*0.86,0.28,-0.42)
	var palm=Vector3(0.0,-0.52,0.85)
	return [elbow_t,hand_t,palm_basis(i,fingers,palm)]

static func _classic_arm_pose(h,i:int,center:Vector3):
	var s=2*i-1
	var male=h.character==0
	var hip_key="LeftUpLeg" if i==0 else "RightUpLeg"
	var knee_key="LeftLeg" if i==0 else "RightLeg"
	var target=center+Vector3(s*(0.130 if male else 0.118),0.044 if male else 0.004,-0.245)
	if h.bone_ids.has(hip_key) and h.bone_ids.has(knee_key):
		var hp=h.skel_to_hero_basis*h.skel.get_bone_global_pose(h.bone_ids[hip_key]).origin*h.skel_scale
		var kp=h.skel_to_hero_basis*h.skel.get_bone_global_pose(h.bone_ids[knee_key]).origin*h.skel_scale
		var pt=hp.lerp(kp,0.62)
		target=Vector3(pt.x+s*0.006,pt.y+(0.072 if male else 0.056),pt.z)
	var pole=Vector3(s*0.72,-0.45,0.65)
	var fingers=Vector3(-s*0.14,-0.20,-0.97)
	var palm=Vector3(0.0,-0.98,0.20)
	return [target,pole,palm_basis(i,fingers,palm)]

static func _crossed_arm_pose(h,i:int,center:Vector3,height:float,breath:float):
	var s=2*i-1
	var male=h.character==0
	# Palms rest gently on top of the crossed right thigh crest, angled forward-inward
	# so fingertips meet naturally over the knee without crossing off either side.
	var thigh_y=height+(0.278 if male else 0.242)+breath*0.005
	var target=Vector3(s*(0.068 if male else 0.062),thigh_y+(0.015 if i==1 else 0.0),-0.232 if i==1 else -0.226)
	var pole=Vector3(s*0.86,-0.72,0.22)
	var fingers=Vector3(-s*0.56,-0.14,-0.81)
	var palm=Vector3(0.0,-0.96,0.28)
	return [target,pole,palm_basis(i,fingers,palm)]

static func _table_arm_pose(h,i:int,posture:int,center:Vector3,chin:Vector3,height:float,breath:float):
	var s=2*i-1
	if posture==3:
		return _crossed_arm_pose(h,i,center,height,breath)
	if posture==1:
		# Folded arms resting flat and crossed directly on the tabletop (z <= -0.57, y = 0.785).
		var male=h.character==0
		var tx=-s*0.105
		var ty=TABLE_TOP_Y+((0.024 if i==0 else 0.040) if male else (0.024 if i==0 else 0.040))+breath*0.003
		var tz=-0.705 if i==0 else -0.748
		var fdir=Vector3(-s*0.88,0.22 if male else 0.14,-0.42).normalized()
		return [Vector3(tx,ty,tz),Vector3(s*0.95,-0.78,-0.34),palm_basis(i,fdir,Vector3.DOWN)]
	if posture==2:
		# Elbows dropped toward the tabletop, forearms angled up, palms cupped tightly under chin.
		var target=chin+Vector3(s*0.020,-0.025,0.045 if i==0 else 0.035)
		var pole=Vector3(s*0.24,-1.0,-0.18)
		var fingers=Vector3(-s*0.90,0.34,0.22)
		var palm=Vector3(0.15*s,-0.32,0.93)
		return [target,pole,palm_basis(i,fingers,palm)]
	return _classic_arm_pose(h,i,center)

static func _bench_arm_pose(h,i:int,posture:int,center:Vector3,height:float,breath:float):
	var s=2*i-1
	if posture==2:
		return _crossed_arm_pose(h,i,center,height,breath)
	if posture==1:
		# Elbows resting out on thighs/knees, forearms angled smoothly inward, hands
		# gently cupped together between the knees without splayed crossed fingers.
		var male=h.character==0
		var hy=height+(0.142 if male else 0.128)+breath*0.004
		var target=Vector3(s*(0.072 if male else 0.064),hy+(0.022 if i==1 else 0.0),-0.436 if i==1 else -0.428)
		var pole=Vector3(s*0.88,-0.74,-0.14)
		var fingers=Vector3(-s*0.48,-0.16,-0.86)
		var palm=Vector3(-s*0.18,-0.94,0.29)
		return [target,pole,palm_basis(i,fingers,palm)]
	return _classic_arm_pose(h,i,center)

# Approach the seat, turn, then move the hips back over the cushion.
static func furniture(h,a,seat,u,t,clock=0):
	var height=seat.height if seat else .47
	var lounge=seat and seat.label=="Lounger"
	var high=height>.6
	var is_table=table_seat(seat)
	var is_bench=bench_seat(seat)
	var list=postures_for(seat)
	var has_p=not list.is_empty()
	var cur_p=clampi(int(a.get("posture",0)),0,list.size()-1) if has_p else 0
	var prev_p=clampi(int(a.get("posture_from",cur_p)),0,list.size()-1) if has_p else 0
	var pw=smoothstep(0.,POSTURE_BLEND_S,(clock-a.get("posture_at",a.start))*.001) if prev_p!=cur_p else 1.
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
	var fit0=_solve_table_fit(h,seat,prev_p) if is_table else {}
	var fit1=_solve_table_fit(h,seat,cur_p) if is_table else {}
	var active_slide=lerpf(fit0.slide,fit1.slide,pw)*sit if is_table else 0.0
	if is_table and seat and seat.has("chair_node") and is_instance_valid(seat.chair_node) and seat.has("chair_rest") and seat.has("chair_dir"):
		seat.chair_node.position=seat.chair_rest+seat.chair_dir*active_slide
	h.transform=Transform3D(Basis(Vector3.UP,yaw),a.pos+frame*(pivot.lerp(Vector3.ZERO,sit)+Vector3(0.0,0.0,-active_slide)))
	if u<.58:
		var step=Motion.new()
		step.pace=minf(1.48,entry.distance_to(front)*2.4)*sin(PI*u/.58)
		step.phase=.25+u/.93
		h.pose(step,0)
		return
	var rock=sin(PI*sit)
	var prev_cross=1. if is_crossed(seat,prev_p) else 0.
	var cur_cross=1. if is_crossed(seat,cur_p) else 0.
	var cross_w=lerpf(prev_cross,cur_cross,pw)*sit if has_p else 0.
	var target_lean=.055
	if is_table:target_lean=lerpf(fit0.lean,fit1.lean,pw)
	elif is_bench:
		var bl0=-.58 if prev_p==1 else (.01 if prev_p==2 else .055)
		var bl1=-.58 if cur_p==1 else (.01 if cur_p==2 else .055)
		target_lean=lerpf(bl0,bl1,pw)
	elif lounge:target_lean=.80
	elif cross_w>0.:target_lean=lerpf(.055,.01,lerpf(prev_cross,cur_cross,pw))
	var scoot=0.
	if is_table:scoot=lerpf(fit0.scoot,fit1.scoot,pw)*sit
	elif is_bench:scoot=lerpf(-.10 if prev_p==1 else 0.,-.10 if cur_p==1 else 0.,pw)*sit
	var lean=(-.39*rock if not high else -.19*rock)+target_lean*sit
	var y=height+(.098 if h.character==0 else .09)
	var tilt_k=.42 if (is_table or is_bench) and ((prev_p in [1,2] and not is_crossed(seat,prev_p)) or (cur_p in [1,2] and not is_crossed(seat,cur_p))) else .25
	var center=body(h,sit,0.,y,lean,0.,t,tilt_k*lean,scoot)
	var breath=sin(t*2.1)
	if is_table:
		if cur_p in [1,2] and sit>0.01:
			center=_refine_table_body(h,sit,y,t,tilt_k,scoot,fit1,cur_p)
		else:
			var target_head_x=lerpf(fit0.head_x,fit1.head_x,pw)
			h.head.rotation.x=lerpf(h.head.rotation.x,target_head_x-.014*breath,sit)
	elif is_bench:
		var bh0=.22 if prev_p==1 else (-.01 if prev_p==2 else -.036)
		var bh1=.22 if cur_p==1 else (-.01 if cur_p==2 else -.036)
		var bench_hx=lerpf(bh0,bh1,pw)
		h.head.rotation.x=lerpf(h.head.rotation.x,bench_hx-.014*breath,sit)
	elif cross_w>0. and not lounge:
		h.head.rotation.x=lerpf(h.head.rotation.x,-.01-.014*breath,cross_w)
	var b_elbow_w=lerpf(1. if prev_p==1 else 0.,1. if cur_p==1 else 0.,pw) if is_bench else 0.
	var wide_knees=lerpf(.16,.205,b_elbow_w)
	for i in 2:
		var s=2*i-1
		var sole=h.SOLES[h.character][i]
		var toe=(1.16 if lounge else (-.35 if high else 0.))*sit
		var foot_y=sole.x
		if lounge:foot_y=height+sole.y+.03
		elif high:foot_y=y-h.leg_lengths[i].y-.025
		var length=(h.leg_lengths[i].x+h.leg_lengths[i].y-.013) if lounge else (.36 if high else .425+.027*s)
		if (is_table or is_bench) and scoot<0.:length+=absf(scoot)*0.55
		var foot=Vector3(s*lerpf(.12,wide_knees,sit),lerpf(sole.x,foot_y,sit),-length*sit)
		if cross_w>0.:
			if i==0:
				# Supporting left leg shifts subtly toward midline.
				foot.x=lerpf(foot.x,-0.085,cross_w)
			else:
				# Right leg crosses cleanly over the left thigh and dangles forward-left.
				var cross_foot:Vector3
				var cross_toe:float
				if lounge:
					cross_foot=Vector3(-0.08,height+sole.y+.11,-(h.leg_lengths[i].x+h.leg_lengths[i].y-.13))
					cross_toe=1.08
				elif high:
					cross_foot=Vector3(-0.11,height-0.02,-0.41)
					cross_toe=-0.38
				else:
					cross_foot=Vector3(-0.115,sole.x+0.20,-0.48)
					cross_toe=-0.28
				# Lift foot smoothly along a small arc during transition to clear the left shin.
				foot=foot.lerp(cross_foot,cross_w)+Vector3(0.,0.08*sin(PI*cross_w),-0.07*sin(PI*cross_w))
				toe=lerpf(toe,cross_toe,cross_w)
		leg(h,i,foot,toe,0.,sit)
	h.sync_rig()
	var chin=center+Vector3(0,.50,-.36)
	if is_table and h.bone_ids.has("Head"):
		var hp=h.skel_to_hero_basis*h.skel.get_bone_global_pose(h.bone_ids.Head).origin*h.skel_scale
		chin=hp+Vector3(0.,-0.055 if h.character==0 else -0.078,-0.095)
	var arm_w=smoothstep(0.,.86,sit)
	for i in 2:
		var s=2*i-1
		if is_table:
			if cur_p in [1,2] and prev_p in [1,2]:
				var e0=_table_elbow_pose(h,i,prev_p,chin,breath,fit0)
				var e1=_table_elbow_pose(h,i,cur_p,chin,breath,fit1)
				arm_via_elbow(h,i,e0[0].lerp(e1[0],pw),e0[1].lerp(e1[1],pw),e0[2].slerp(e1[2],pw),arm_w)
			elif cur_p in [1,2]:
				var a0=_table_arm_pose(h,i,prev_p,center,chin,height,breath)
				arm(h,i,a0[0],a0[1],a0[2],arm_w*(1.0-pw))
				var e1=_table_elbow_pose(h,i,cur_p,chin,breath,fit1)
				arm_via_elbow(h,i,e1[0],e1[1],e1[2],arm_w*pw)
			elif prev_p in [1,2]:
				var e0=_table_elbow_pose(h,i,prev_p,chin,breath,fit0)
				arm_via_elbow(h,i,e0[0],e0[1],e0[2],arm_w*(1.0-pw))
				var a1=_table_arm_pose(h,i,cur_p,center,chin,height,breath)
				arm(h,i,a1[0],a1[1],a1[2],arm_w*pw)
			else:
				var a0=_table_arm_pose(h,i,prev_p,center,chin,height,breath)
				var a1=_table_arm_pose(h,i,cur_p,center,chin,height,breath)
				arm(h,i,a0[0].lerp(a1[0],pw),a0[1].lerp(a1[1],pw).normalized(),a0[2].slerp(a1[2],pw),arm_w)
		elif is_bench:
			var b0=_bench_arm_pose(h,i,prev_p,center,height,breath)
			var b1=_bench_arm_pose(h,i,cur_p,center,height,breath)
			arm(h,i,b0[0].lerp(b1[0],pw),b0[1].lerp(b1[1],pw).normalized(),b0[2].slerp(b1[2],pw),arm_w)
		else:
			var cl=_classic_arm_pose(h,i,center)
			var base_t=cl[0]
			var base_p=cl[1]
			var base_h=cl[2]
			if lounge:
				base_t=center+Vector3(s*.226,-.027,.128)
				base_p=Vector3(s*.68,-.22,1.)
				base_h=palm_basis(i,Vector3.FORWARD,Vector3.DOWN)
			var ca=_crossed_arm_pose(h,i,center,height,breath)
			var k=lerpf(prev_cross,cur_cross,pw)
			arm(h,i,base_t.lerp(ca[0],k),base_p.lerp(ca[1],k).normalized(),base_h.slerp(ca[2],k),arm_w)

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
		if h.character==h.ZOYA:target=Vector3(s*.233,.055,.356)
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

static func body(h,weight,lie,height,lean,roll,t,tilt,z_shift=0.):
	var rest=(h.hip_rest[0]+h.hip_rest[1])*.5
	var center=Vector3(rest.x,lerpf(rest.y-.008,height,weight),rest.z+z_shift)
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

# Exact tabletop-pinned 2-bone solver: locks the elbow bone to elbow_target.y (tabletop
# surface + sleeve/skin radius) whenever reachable from the live skinned shoulder, then
# angles the forearm directly from that planted elbow to the hand/chin target.
static func arm_via_elbow(h,i,elbow_target:Vector3,hand_target:Vector3,hand:Basis,w:float):
	if w<=0.001:return
	var key="LeftArm" if i==0 else "RightArm"
	var origin=h.skel_to_hero_basis*h.skel.get_bone_global_pose(h.bone_ids[key]).origin*h.skel_scale
	var l=h.arm_lengths[i]
	var dy=elbow_target.y-origin.y
	var max_u=maxf(0.05,l.x*0.995)
	var elbow=elbow_target
	if absf(dy)<=max_u:
		var r_xz=sqrt(maxf(0.0,max_u*max_u-dy*dy))
		var horiz=Vector2(elbow_target.x-origin.x,elbow_target.z-origin.z)
		var hlen=horiz.length()
		if hlen>0.001:
			# Snap onto the exact upper-arm sphere at the tabletop elevation.
			horiz=horiz*(r_xz/hlen)
			elbow=Vector3(origin.x+horiz.x,elbow_target.y,origin.z+horiz.y)
	else:
		elbow=origin+(elbow_target-origin).normalized()*max_u
	var upper_dir=(elbow-origin).normalized()
	var fore_vec=hand_target-elbow
	var fore_dir=fore_vec.normalized() if fore_vec.length_squared()>0.0001 else Vector3.UP
	var upper=Basis(Quaternion(Vector3.DOWN,upper_dir))
	var fore=Basis(Quaternion(upper_dir,fore_dir))*upper
	var shoulder=h.shoulders[i]
	shoulder.basis=shoulder.basis.slerp(h.torso.basis.inverse()*upper,w)
	h.elbows[i].basis=h.elbows[i].basis.slerp(upper.inverse()*fore,w)
	h.wrists[i]=h.wrists[i].slerp(fore.inverse()*hand,w)

static func palm_basis(i,fingers,palm):
	var y=-fingers.normalized()
	var x=palm.slide(y).normalized()*(1-2*i)
	return Basis(x,y,x.cross(y))

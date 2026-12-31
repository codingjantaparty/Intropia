extends RefCounted
# Animated driver-door enter/exit controller for vehicles.
# Features:
# - Perimeter auto-walk routing when far or on the opposite (passenger) side
# - Collision-free stand points clear of the full door swing arc
# - Real hinged DriverDoor animation with weighted open/close inertia
# - World-space 2-bone right-arm IK keeping the hand anchored to the door handle
# - Frame-accurate latch and slam audio cues synced to door angle
const Actors=preload("res://actors.gd")
const Motion=preload("res://motion.gd")

const OPEN_ANGLE=0.88 # ~50 deg outward swing around front A-pillar hinge (+Y turns +Z to +X)

var active=false
var mode=""      # "enter" or "exit"
var phase=""     # "walk", "open", "board", "unboard", "close"
var timer=0.0
var vehicle:Node3D
var door:Node3D
var spec:Dictionary={}
var waypoints:Array[Vector3]=[]
var wp_index=0
var start_pos=Vector3.ZERO
var start_yaw=0.0
var latched=false
var slammed=false
var engine_kicked=false
var walk_timeout=0.0
var _walk_motion=Motion.new()

static func find_door(v:Node3D)->Node3D:
	if v==null:return null
	var d=v.get_node_or_null("Body/DriverDoor")
	if d==null:d=v.get_node_or_null("Sedan/DriverDoor")
	return d

static func _door_spec(v:Node3D)->Dictionary:
	if v.get_meta("taxi",false):
		return {
			"stand":Vector3(1.52,0.0,0.22),
			"open_back":Vector3(1.78,0.0,0.34),
			"close_stand":Vector3(1.86,0.0,0.16),
			"final_stand":Vector3(1.48,0.0,0.06),
			"seat":Actors.TAXI_SEAT,
			"outer_handle":Vector3(0.03,0.26,1.02),
			"inner_handle":Vector3(-0.15,0.18,0.68),
			"hd":2.36,"hw":1.04
		}
	if v.has_node("Sedan"):
		return {
			"stand":Vector3(1.48,0.0,0.32),
			"open_back":Vector3(1.72,0.0,0.42),
			"close_stand":Vector3(1.80,0.0,0.26),
			"final_stand":Vector3(1.42,0.0,0.14),
			"seat":Actors.PATROL_SEAT,
			"outer_handle":Vector3(0.02,0.23,0.88),
			"inner_handle":Vector3(-0.15,0.18,0.56),
			"hd":2.08,"hw":1.02
		}
	return {
		"stand":Vector3(1.56,0.0,0.34),
		"open_back":Vector3(1.90,0.0,0.34),
		"close_stand":Vector3(1.92,0.0,0.28),
		"final_stand":Vector3(1.52,0.0,0.16),
		"seat":Actors.DRIVER_SEAT,
		"outer_handle":Vector3(0.03,0.28,0.94),
		"inner_handle":Vector3(-0.165,0.295,0.50),
		"hd":2.26,"hw":1.06
	}

static func door_stand_world(v:Node3D)->Vector3:
	var wp=v.to_global(_door_spec(v).stand)
	wp.y=0.0
	return wp

func _route_to_door(v:Node3D,from_world:Vector3)->Array[Vector3]:
	var sp=_door_spec(v)
	var stand:Vector3=sp.stand
	var hw:float=sp.hw+0.52
	var zf:float=-(sp.hd+0.52)
	var zr:float=sp.hd+0.52
	var loc=v.to_local(from_world)
	loc.y=0.0
	var pts:Array[Vector3]=[]
	var d_direct=loc.distance_to(stand)
	if d_direct<=0.48 and loc.x>=sp.hw-0.1:
		pts.append(stand)
		return pts
	if loc.x<sp.hw-0.12:
		var side_x=-hw if loc.x<0.0 else 0.0
		var len_front=absf(loc.z-zf)+absf(hw-loc.x)+absf(stand.z-zf)
		var len_rear=absf(loc.z-zr)+absf(hw-loc.x)+absf(stand.z-zr)
		if len_front<=len_rear:
			if loc.x<-0.15 and loc.z>zf+0.2:
				pts.append(Vector3(side_x,0.0,zf))
			elif loc.z>zf+0.2 and loc.x<sp.hw-0.12:
				pts.append(Vector3(loc.x,0.0,zf))
			pts.append(Vector3(stand.x,0.0,zf))
		else:
			if loc.x<-0.15 and loc.z<zr-0.2:
				pts.append(Vector3(side_x,0.0,zr))
			elif loc.z<zr-0.2 and loc.x<sp.hw-0.12:
				pts.append(Vector3(loc.x,0.0,zr))
			pts.append(Vector3(stand.x,0.0,zr))
	else:
		if loc.z<zf+0.2:
			pts.append(Vector3(stand.x,0.0,zf+0.25))
		elif loc.z>zr-0.2:
			pts.append(Vector3(stand.x,0.0,zr-0.25))
	pts.append(stand)
	return pts

func start_enter(g,v:Node3D)->bool:
	var sp=_door_spec(v)
	var stand_w=v.to_global(sp.stand)
	stand_w.y=0.0
	if not g.clear_at(stand_w,0.30) or not g.free_walk(stand_w):
		g.tell("Driver's door is blocked")
		return false
	vehicle=v
	door=find_door(v)
	spec=sp
	waypoints=_route_to_door(v,g.pos)
	wp_index=0
	mode="enter"
	active=true
	timer=0.0
	walk_timeout=0.0
	latched=false
	slammed=false
	engine_kicked=false
	_walk_motion=Motion.new()
	var dist=g.pos.distance_to(stand_w)
	if dist>0.46 or waypoints.size()>1:
		phase="walk"
	else:
		phase="open"
		start_pos=g.pos
		start_yaw=g.player.rotation.y
	g.combat.cancel()
	g.city.hijack.eject(v)
	g.city.damage[v].coast=Vector3.ZERO
	g.city.impacts.stops.erase(v)
	if g.city.impacts.test_vehicle==v:g.city.impacts.test_vehicle=null
	g.select_vehicle(v)
	g.parked[v]=true
	if v.has_node("Driver"):v.get_node("Driver").hide()
	g.reverse_gear=false
	g.reverse_hold=0.0
	g.space_ignore_hold=false
	g.space_tap_time=-10.0
	if v is RigidBody3D:
		v.controls(0.0,0.0,v.handbrake_latched,false)
		g.speed=v.forward_speed()
	else:
		g.kinematic_handbrake_latched=false
		g.speed=0.0
	g._prev_car_xform=v.transform
	return true

func start_exit(g)->bool:
	var v=g.car
	var sp=_door_spec(v)
	var stand_w=v.to_global(sp.final_stand)
	stand_w.y=0.0
	var close_w=v.to_global(sp.close_stand)
	close_w.y=0.0
	if not g.clear_at(stand_w,0.32) or not g.free_walk(stand_w):
		return false
	if not g.clear_at(close_w,0.28):
		sp=sp.duplicate()
		sp.close_stand=sp.stand
	vehicle=v
	door=find_door(v)
	spec=sp
	mode="exit"
	phase="open"
	active=true
	timer=0.0
	latched=false
	slammed=false
	engine_kicked=false
	g.engine.stop()
	g.engine_start_fx.stop()
	g.reverse_gear=false
	g.reverse_hold=0.0
	g.space_ignore_hold=false
	g.space_tap_time=-10.0
	if v is RigidBody3D:
		v.park()
	elif g.chassis:
		g.chassis.transform=Transform3D.IDENTITY
	g.speed=0.0
	g.driving=false
	g.pos=v.position
	g.yaw=v.rotation.y
	g.player.position=_seat_world(v)
	g.player.rotation.y=v.rotation.y
	g.seated_player.show()
	g.player.hide()
	return true

func cancel(g=null):
	var was_entering=active and mode=="enter"
	var prev_v=vehicle
	if is_instance_valid(door):
		door.rotation.y=0.0
	if g and g.seated_player:
		var is_patrol=is_instance_valid(vehicle) and vehicle.has_node("Sedan")
		var is_taxi=is_instance_valid(vehicle) and vehicle.get_meta("taxi",false)
		Actors.seat_pose(g.seated_player,is_patrol,is_taxi)
	active=false
	mode=""
	phase=""
	timer=0.0
	waypoints.clear()
	vehicle=null
	door=null
	if g and was_entering and not g.driving and is_instance_valid(prev_v):
		g.on_vehicle_exited(prev_v)

func _set_door(angle:float):
	if is_instance_valid(door):
		door.rotation.y=angle

func _handle_world(inner:bool)->Vector3:
	if not is_instance_valid(door):
		return vehicle.to_global(spec.seat)
	var loc:Vector3=spec.inner_handle if inner else spec.outer_handle
	return door.to_global(loc)

func _seat_world(v:Node3D)->Vector3:
	var factor=0.89
	var seat_local:Vector3=spec.seat
	return v.to_global(seat_local-Vector3.UP*(0.888*factor))

# Weighted smooth door-swing curve: gentle start, steady travel, subtle acceleration into latch.
func _door_close_ease(t:float)->float:
	var u=clampf(t,0.0,1.0)
	return u*u*(2.2-1.2*u)

func _door_open_ease(t:float)->float:
	var u=clampf(t,0.0,1.0)
	return 1.0-pow(1.0-u,2.8)

# Minimum-twist right-arm IK delegating to Actors.aim_arm_ik (shortest-arc swing quaternions
# prevent sleeve/deltoid corkscrewing at the shoulder joint).
func _aim_right_arm(h,target_w:Vector3,blend:float,pole_local:Vector3=Vector3(0.46,-0.82,0.28)):
	Actors.aim_arm_ik(h,1,target_w,blend,pole_local)

func _pose_neutral(h,blend_k:float=1.0):
	h.pelvis.position=h.pelvis.position.lerp(Vector3.ZERO,blend_k)
	h.torso.position=h.torso.position.lerp(Vector3(0,0.99,0),blend_k)
	h.torso.rotation=h.torso.rotation.lerp(Vector3.ZERO,blend_k)
	h.head.rotation=h.head.rotation.lerp(Vector3.ZERO,blend_k)
	for i in 2:
		h.hips[i].rotation=h.hips[i].rotation.lerp(Vector3.ZERO,blend_k)
		h.knees[i].rotation=h.knees[i].rotation.lerp(Vector3.ZERO,blend_k)
		h.ankles[i].rotation=h.ankles[i].rotation.lerp(Vector3.ZERO,blend_k)
		h.shoulders[i].rotation=h.shoulders[i].rotation.lerp(Vector3.ZERO,blend_k)
		h.elbows[i].rotation=h.elbows[i].rotation.lerp(Vector3.ZERO,blend_k)
	h.grip(false)

func _pose_standing_base(h,lean_amt:float,yaw_twist:float):
	h.pelvis.position=Vector3(0,-0.03*lean_amt,0)
	h.torso.position=Vector3(0,0.99-0.025*lean_amt,0)
	h.torso.rotation=Vector3(-0.14*lean_amt,yaw_twist,0)
	h.head.rotation=Vector3(0.06*lean_amt,-yaw_twist*0.5,0)
	for i in 2:
		h.hips[i].rotation=Vector3(0.06*lean_amt,0,0)
		h.knees[i].rotation=Vector3(-0.12*lean_amt,0,0)
		h.ankles[i].rotation=Vector3(0.06*lean_amt,0,0)
	# Relaxed left counterbalance arm.
	h.shoulders[0].rotation=Vector3(0.14*lean_amt,0,-0.08*lean_amt)
	h.elbows[0].rotation=Vector3(0.24*lean_amt,0,0)

func _pose_board(h,u:float):
	var sit=smoothstep(0.25,0.95,u)
	var duck=sin(u*PI)*0.36
	h.pelvis.position=Vector3(0,-0.08*duck,0)
	h.torso.position=Vector3(0,lerpf(0.99,0.94,sit)-0.08*duck,0)
	h.torso.rotation=Vector3(-0.32*duck,lerpf(0.18,0.0,sit),0.10*sin(u*PI))
	h.head.rotation=Vector3(0.14*duck,0,0)
	var l_step=smoothstep(0.0,0.55,u)
	var r_step=smoothstep(0.32,0.95,u)
	h.hips[0].rotation=Vector3(lerpf(0.0,1.61,l_step)+sin(l_step*PI)*0.22,0,0)
	h.knees[0].rotation=Vector3(lerpf(0.0,-0.48,l_step)-sin(l_step*PI)*0.65,0,0)
	h.ankles[0].rotation=Vector3.ZERO
	h.hips[1].rotation=Vector3(lerpf(0.0,1.61,r_step)+sin(r_step*PI)*0.16,0,0)
	h.knees[1].rotation=Vector3(lerpf(0.0,-0.48,r_step)-sin(r_step*PI)*0.55,0,0)
	h.ankles[1].rotation=Vector3.ZERO
	h.shoulders[0].rotation=Vector3(lerpf(0.12,0.76,sit),0,lerpf(-0.08,0.0,sit))
	h.elbows[0].rotation=Vector3(lerpf(0.22,1.32,sit),lerpf(0.0,-0.21,sit),0)
	h.shoulders[1].rotation=Vector3(lerpf(0.35,0.76,sit),0,0.06)
	h.elbows[1].rotation=Vector3(lerpf(0.45,1.32,sit),0.21*sit,0)
	h.grip(sit>0.5)

func update(g,dt:float)->bool:
	if not active:return false
	if not is_instance_valid(vehicle):
		cancel(g)
		return false
	timer+=dt
	var v=vehicle
	var stand_w=v.to_global(spec.stand); stand_w.y=0.0
	var open_back_w=v.to_global(spec.open_back); open_back_w.y=0.0
	var close_stand_w=v.to_global(spec.close_stand); close_stand_w.y=0.0
	var final_stand_w=v.to_global(spec.final_stand); final_stand_w.y=0.0
	var in_dir=(-v.basis.x).slide(Vector3.UP).normalized()
	var face_in_yaw=atan2(-in_dir.x,-in_dir.z)
	var seat_dir=(-v.basis.z).slide(Vector3.UP).normalized()
	var seat_yaw=atan2(-seat_dir.x,-seat_dir.z)
	var is_patrol=v.has_node("Sedan")
	var is_taxi=v.get_meta("taxi",false)
	var pole_local=Vector3(0.46,-0.82,0.28)

	if mode=="enter":
		match phase:
			"walk":
				walk_timeout+=dt
				if wp_index>=waypoints.size() or walk_timeout>7.5:
					phase="open"; timer=0.0
					start_pos=g.pos; start_yaw=g.player.rotation.y
					return true
				var tgt_w=v.to_global(waypoints[wp_index]); tgt_w.y=0.0
				var to_t=(tgt_w-g.pos).slide(Vector3.UP)
				var rem=to_t.length()
				var is_last=(wp_index==waypoints.size()-1)
				if rem<=(0.14 if is_last else 0.42):
					wp_index+=1
					if wp_index>=waypoints.size():
						g.pos=stand_w
						g.ground=g.combat.floor_y(stand_w)
						g.player.position=stand_w+Vector3.UP*g.ground
						phase="open"; timer=0.0
						start_pos=g.pos; start_yaw=g.player.rotation.y
					return true
				var dir=to_t/rem
				var sprint=rem>2.4
				var disp=_walk_motion.accelerate(dt,dir,sprint)
				if is_last and disp.length()>rem:
					disp=dir*rem
				var before=g.pos
				g.pos+=Vector3(disp.x,0,disp.z)
				var moved=(g.pos-before).length()/maxf(dt,0.0001)
				var desired_yaw=atan2(-dir.x,-dir.z)
				g.player.rotation.y=lerp_angle(g.player.rotation.y,desired_yaw,1.0-exp(-dt*14.0))
				_walk_motion.travel(dt,moved)
				g.ground=g.combat.floor_y(g.pos)
				g.player.position=g.pos+Vector3.UP*g.ground
				g.player.pose(_walk_motion,dt,true)
				g.play_footstep(_walk_motion)
				return true

			"open":
				var u=clampf(timer/0.54,0.0,1.0)
				var reach=smoothstep(0.0,0.28,u)*(1.0-smoothstep(0.76,1.0,u))
				var swing=smoothstep(0.24,1.0,u)
				_set_door(OPEN_ANGLE*_door_open_ease(swing))
				# Step back smoothly clear of the swinging door blade arc.
				var stand_lerp=start_pos.lerp(stand_w,smoothstep(0.0,0.30,u))
				var p=stand_lerp.lerp(open_back_w,smoothstep(0.24,0.92,u))
				g.pos=p
				g.ground=g.combat.floor_y(p)
				g.player.position=p+Vector3.UP*g.ground
				g.player.rotation.y=lerp_angle(start_yaw,face_in_yaw,smoothstep(0.0,0.35,u))
				if not latched and u>=0.22:
					latched=true
					g.play_door_sfx("latch")
				_pose_standing_base(g.player,reach*0.68,-0.12*reach)
				_aim_right_arm(g.player,_handle_world(false),reach,pole_local)
				g.player.grip(reach>0.28)
				g.player.set_running_grip(0.75*reach)
				g.player.sync_rig()
				if timer>=0.54:
					phase="board"; timer=0.0
					start_pos=g.player.position
					start_yaw=g.player.rotation.y
				return true

			"board":
				var u=clampf(timer/0.56,0.0,1.0)
				_set_door(OPEN_ANGLE)
				var seat_w=_seat_world(v)
				var p=start_pos.lerp(seat_w,smoothstep(0.06,0.98,u))
				p.y+=sin(u*PI)*0.12
				g.player.position=p
				g.player.rotation.y=lerp_angle(start_yaw,seat_yaw,smoothstep(0.18,0.92,u))
				g.player.scale=Vector3.ONE*lerpf(1.0,0.89,smoothstep(0.15,0.95,u))
				_pose_board(g.player,u)
				g.player.sync_rig()
				if timer>=0.56:
					g.player.scale=Vector3.ONE
					g.player.hide()
					g.seated_player.show()
					g.pos=v.position
					g.yaw=v.rotation.y
					phase="close"; timer=0.0
				return true

			"close":
				# Weighted 0.68s close: reach out to inner pull first, draw door smoothly shut,
				# release just before latching so it finishes with realistic momentum.
				var u=clampf(timer/0.68,0.0,1.0)
				var swing=1.0-_door_close_ease((u-0.18)/0.68)
				_set_door(OPEN_ANGLE*clampf(swing,0.0,1.0))
				var reach=smoothstep(0.0,0.22,u)*(1.0-smoothstep(0.72,0.98,u))
				var hdl_w=_handle_world(true)
				Actors.seat_pose(g.seated_player,is_patrol,is_taxi)
				# Dynamic rightward/forward reach lean so the right hand stays flush on the
				# inner door handle throughout the entire wide-open closing swing.
				var hdl_car=v.to_local(hdl_w)
				var seat_pos:Vector3=spec.seat
				var sh_base_car=seat_pos+Vector3(0.173,0.44,0.0)
				var excess=hdl_car-sh_base_car
				var lean_car=Vector3(clampf(excess.x-0.28,0.0,0.22),0.0,clampf(excess.z+0.14,-0.22,0.0))*reach
				var base_model_pos=seat_pos-Vector3.UP*(0.888*0.89)
				g.seated_player.position=base_model_pos+lean_car
				g.seated_player.torso.position=Vector3(0.11*reach,0.99-0.025*reach,-0.06*reach)
				g.seated_player.torso.rotation=Vector3(-0.14*reach,-0.20*reach,-0.11*reach)
				g.seated_player.head.rotation=Vector3(0.04*reach,-0.12*reach,0.04*reach)
				_aim_right_arm(g.seated_player,hdl_w,reach,Vector3(0.50,-0.80,0.26))
				g.seated_player.grip(true)
				g.seated_player.set_running_grip(0.84)
				g.seated_player.sync_rig()
				if not engine_kicked and u>=0.50:
					engine_kicked=true
					g.start_engine_audio()
				if not slammed and u>=0.70:
					slammed=true
					g.play_door_sfx("slam")
				if timer>=0.68:
					_set_door(0.0)
					Actors.seat_pose(g.seated_player,is_patrol,is_taxi)
					g.driving=true
					g.orbit=0.0
					g.motion=Motion.new()
					g.ground=0.0
					cancel(null)
				return true

	elif mode=="exit":
		match phase:
			"open":
				var u=clampf(timer/0.54,0.0,1.0)
				var reach=smoothstep(0.0,0.28,u)*(1.0-smoothstep(0.76,1.0,u))
				var swing=smoothstep(0.24,1.0,u)
				_set_door(OPEN_ANGLE*_door_open_ease(swing))
				Actors.seat_pose(g.seated_player,is_patrol,is_taxi)
				g.seated_player.torso.position=Vector3(0.08*reach,0.99-0.02*reach,0)
				g.seated_player.torso.rotation=Vector3(-0.08*reach,-0.16*reach,-0.07*reach)
				g.seated_player.head.rotation=Vector3(0.04*reach,-0.12*reach,0.04*reach)
				_aim_right_arm(g.seated_player,_handle_world(true),reach,Vector3(0.55,-0.78,0.28))
				g.seated_player.grip(true)
				g.seated_player.set_running_grip(0.84)
				g.seated_player.sync_rig()
				if not latched and u>=0.22:
					latched=true
					g.play_door_sfx("latch")
				if timer>=0.54:
					g.seated_player.hide()
					Actors.seat_pose(g.seated_player,is_patrol,is_taxi)
					g.player.show()
					g.player.position=_seat_world(v)
					g.player.rotation.y=seat_yaw
					g.player.scale=Vector3.ONE*0.89
					start_pos=g.player.position
					start_yaw=seat_yaw
					phase="unboard"; timer=0.0
				return true

			"unboard":
				# Step out cleanly behind/outside the open door edge so closing never clips the body.
				var u=clampf(timer/0.56,0.0,1.0)
				_set_door(OPEN_ANGLE)
				var landing=close_stand_w+Vector3.UP*g.combat.floor_y(close_stand_w)
				var p=start_pos.lerp(landing,smoothstep(0.0,0.96,u))
				p.y+=sin(u*PI)*0.12
				g.player.position=p
				# Aim toward the open door panel so the right hand lines up naturally to push it shut.
				var to_door=(_handle_world(false)-close_stand_w).slide(Vector3.UP)
				var face_door_yaw=atan2(-to_door.x,-to_door.z) if to_door.length_squared()>0.01 else face_in_yaw
				g.player.rotation.y=lerp_angle(start_yaw,face_door_yaw,smoothstep(0.25,0.98,u))
				g.player.scale=Vector3.ONE*lerpf(0.89,1.0,smoothstep(0.0,0.85,u))
				_pose_board(g.player,1.0-u)
				g.player.sync_rig()
				if timer>=0.56:
					g.player.scale=Vector3.ONE
					g.pos=close_stand_w
					g.ground=landing.y
					g.player.position=landing
					start_pos=close_stand_w
					start_yaw=g.player.rotation.y
					phase="close"; timer=0.0
				return true

			"close":
				# Standing clearly outside the door arc, push door shut with real right-arm IK.
				var u=clampf(timer/0.72,0.0,1.0)
				var swing=1.0-_door_close_ease((u-0.18)/0.66)
				_set_door(OPEN_ANGLE*clampf(swing,0.0,1.0))
				var reach=smoothstep(0.0,0.24,u)*(1.0-smoothstep(0.68,0.96,u))
				# Follow the closing door gently inward while staying clear of the frame.
				var cur_pos=start_pos.lerp(final_stand_w,smoothstep(0.18,0.88,u))
				g.pos=cur_pos
				g.ground=g.combat.floor_y(cur_pos)
				g.player.position=cur_pos+Vector3.UP*g.ground
				var to_handle=(_handle_world(false)-cur_pos).slide(Vector3.UP)
				var look_yaw=atan2(-to_handle.x,-to_handle.z) if to_handle.length_squared()>0.01 else face_in_yaw
				g.player.rotation.y=lerp_angle(start_yaw,lerp_angle(look_yaw,face_in_yaw,smoothstep(0.62,1.0,u)),smoothstep(0.0,0.35,u))
				_pose_standing_base(g.player,reach*0.62,-0.08*reach)
				_aim_right_arm(g.player,_handle_world(false),reach,pole_local)
				g.player.grip(reach>0.25)
				g.player.set_running_grip(0.78*reach)
				g.player.sync_rig()
				if not slammed and u>=0.68:
					slammed=true
					g.play_door_sfx("slam")
				if timer>=0.72:
					_set_door(0.0)
					g.player.set_running_grip(0.0)
					_pose_neutral(g.player,1.0)
					g.player.sync_rig()
					g.pos=final_stand_w
					g.yaw=v.rotation.y
					g.player.rotation.y=face_in_yaw
					g.city.body.leave(1)
					g.on_vehicle_exited(v)
					g.motion=Motion.new()
					cancel(null)
				return true

	return true

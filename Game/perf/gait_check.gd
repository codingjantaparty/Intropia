extends SceneTree
# Based on MCV India's gait_check.gd (see Play/MCV-Motion-LICENSE.txt).
# Run with Godot --headless --path Game --script res://perf/gait_check.gd
const Hero=preload("res://hero.gd")
const Motion=preload("res://motion.gd")
var player
var max_slide=0.0
var max_gap=0.0

func _initialize():
	run.call_deferred()

func run():
	for character in Hero.MODELS.size():
		player=Hero.new(character)
		root.add_child(player)
		await process_frame
		assert(player.curl_joints.size()==30)
		for rate in [30,60,120]:
			check_jump(rate,0.0)
			for pace in [Motion.WALK,Motion.RUN]:
				check_stride(rate,pace)
				check_jump(rate,pace)
		var m=Motion.new()
		m.pace=Motion.RUN
		player.pose(m,0)
		assert(player.hand_curl==1.0)
		player.pose(m,0,false)
		assert(player.hand_curl==0.0)
		player.free()
	print("Gait checks passed for all rigs at 30/60/120 Hz. Maximum slide %.3f mm, ground error %.3f mm."%[max_slide*1000,max_gap*1000])
	quit()

func check_stride(rate,pace):
	var m=Motion.new()
	m.pace=pace
	m.phase=0.0
	var steps=0
	var lifted=[0.0,0.0]
	var dt=1.0/rate
	var anchors=[null,null]
	var travel=0.0
	var hip_z=(player.hip_rest[0].z+player.hip_rest[1].z)*0.5
	for i in rate*2:
		player.pose(m,dt)
		for side in 2:
			# Measure on the skinned skeleton, including each boot's own pivot.
			var key=["LeftFoot","RightFoot"][side]
			var bone=player.skel.global_transform*player.skel.get_bone_global_pose(player.bone_ids[key])
			var basis=bone.basis.orthonormalized()*player.rest_hero_basis[key].inverse()
			var foot=player.fitted_foot(m,side)
			assert(absf(bone.origin.y-foot.y)<0.001 and absf(bone.origin.z+foot.x-hip_z)<0.001)
			assert(player.knees[side].rotation.x<0.0 and player.knees[side].rotation.x> -2.6)
			lifted[side]=maxf(lifted[side],bone.origin.y)
			var contact=0.87 if pace==Motion.WALK else 0.78
			if fposmod(m.phase+side*0.5,1.0)*m.stride_length()>=contact:
				anchors[side]=null
				continue
			var sole=player.SOLES[player.character][side]
			var edge=sole.y if foot.z>0 else -sole.z
			var hit=bone.origin+basis*Vector3(0,-sole.x,edge)
			var fixed=hit.z-edge-travel
			if anchors[side]==null:anchors[side]=fixed
			max_gap=maxf(max_gap,absf(hit.y))
			max_slide=maxf(max_slide,absf(anchors[side]-fixed))
			assert(max_gap<0.001 and max_slide<0.001)
		m.travel(dt,pace)
		travel+=pace*dt
		if m.step_event:steps+=1
	assert(steps==floori(2.0*travel/m.stride_length()))
	assert(lifted.min()>(0.52 if pace==Motion.RUN else 0.24))

func check_jump(rate,pace):
	var m=Motion.new()
	m.pace=pace
	m.velocity=Vector3.FORWARD*pace
	m.request_jump()
	var peak=0.0
	var landings=0
	var absorption=0.0
	var dt=1.0/rate
	for i in rate*2:
		m.accelerate(dt,Vector3.ZERO if pace==0 else Vector3.FORWARD,pace==Motion.RUN)
		m.travel(dt,m.velocity.length())
		player.pose(m,dt)
		if m.landed:landings+=1
		if landings>0:absorption=maxf(absorption,m.compress)
		if m.airborne():
			assert(not m.step_event)
			if m.air>0.38 and m.air<0.56:
				var lead=0 if m.lead==1 else 1
				assert(m.foot(lead).y>m.foot(1-lead).y)
				assert(m.foot(lead).x>m.foot(1-lead).x)
		peak=maxf(peak,m.height)
	assert(absf(peak-(0.69+0.09*pace/m.RUN))<0.01)
	assert(landings==1 and absorption>0.88 and m.jump_time<0 and m.height==0)

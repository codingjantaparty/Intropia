extends Node3D
# A Man in suit (by anuragk1229) and Emily (Biker Female by RustyGREINDER), CC BY 4.0.
# Zoya (Casual Denim and Blac by Grauwolf) is rigged in Pipeline/zoya.py.
# All drive the same proxy joint hierarchy so movement, combat, seating,
# gestures, and multiplayer replication share one unchanged backend contract.
const NAMES=["Male","Female","Zoya"]
const ZOYA=2
const Styles=preload("res://assets/Characters/male/hairstyles/styles.gd")
var hair:MeshInstance3D
const MODELS=[
	preload("res://assets/Characters/male/a_man_in_suit.glb"),
	preload("res://assets/Characters/female/emily.glb"),
	preload("res://assets/Characters/female/ZoyaPlayable.glb"),
]

var character=0
var torso:Node3D
var head:Node3D
var hips=[]
var knees=[]
var ankles=[]
var shoulders=[]
var elbows=[]
var fingers=[]
var knuckles=[]
var right_arm:MeshInstance3D
var bat_arm:MeshInstance3D
var bat_hand:MeshInstance3D
var breath=0.0
var pelvis:Node3D
var root_rest:Vector3
var hip_rest:Array[Vector3]=[]
var leg_lengths:Array[Vector2]=[]
var arm_lengths:Array[Vector2]=[]
var wrists=[Basis.IDENTITY,Basis.IDENTITY]
var hand_curl=0.0
var curl_joints=[]

var visual:Node3D
var skel:Skeleton3D
const BONE_ORDER=[
	"Hips","Spine","Spine1","Spine2","Neck","Head",
	"LeftUpLeg","LeftLeg","LeftFoot","RightUpLeg","RightLeg","RightFoot",
	"LeftArm","LeftForeArm","LeftHand","RightArm","RightForeArm","RightHand",
]
var bone_ids={}
var bone_parent={}
var bone_direct_parent={}
var bone_inter_rel={}
var rest_local_pos={}
var rest_hero_basis={}
var align_quat={}
var hips_parent_rest_hero=Basis.IDENTITY
var hips_rest_pos=Vector3.ZERO
var _posed_hero={}
var _desired_b={}
var _posed_this_frame=false
var skel_to_hero_basis=Basis.IDENTITY
var skel_scale=1.0
var tinted_materials={}
var base_materials=[]

func joint(parent,at):
	var node=Node3D.new()
	parent.add_child(node)
	node.position=at
	return node

func _init(char_id=0):
	character=clampi(int(char_id),0,MODELS.size()-1)
	pelvis=joint(self,Vector3.ZERO)
	torso=joint(self,Vector3(0,0.99,0))
	head=joint(torso,Vector3(0,0.53,-0.016))
	for s in [-1,1]:
		var hip=joint(self,Vector3.ZERO)
		var knee=joint(hip,Vector3.ZERO)
		var ankle=joint(knee,Vector3.ZERO)
		hips.append(hip)
		knees.append(knee)
		ankles.append(ankle)
		var sx=[.194,.178,.158][character]
		var shoulder=joint(torso,Vector3(s*sx,0.414,0))
		var elbow=joint(shoulder,Vector3(s*0.019,-0.296,0))
		shoulders.append(shoulder)
		elbows.append(elbow)
		var arm_proxy=MeshInstance3D.new()
		elbow.add_child(arm_proxy)
		var hand_proxy=MeshInstance3D.new()
		elbow.add_child(hand_proxy)
		fingers.append(hand_proxy)
		var fist_proxy=MeshInstance3D.new()
		elbow.add_child(fist_proxy)
		fist_proxy.hide()
		knuckles.append(fist_proxy)
		if s==1:
			right_arm=arm_proxy
			bat_arm=MeshInstance3D.new()
			elbow.add_child(bat_arm)
			bat_arm.hide()
			bat_hand=MeshInstance3D.new()
			elbow.add_child(bat_hand)
			bat_hand.hide()
	mount_visual()
	pose(preload("res://motion.gd").new(),0)

func find_bone(key):
	for i in skel.get_bone_count():
		var nm=skel.get_bone_name(i)
		var clean=nm.replace("mixamorig:","").replace("mixamorig_","")
		if clean==key or clean.begins_with(key+"_"):
			return i
	return -1

func hero_basis_of_node(node):
	var b=Basis.IDENTITY
	var cur=node
	while cur and cur!=self:
		b=cur.basis*b
		cur=cur.get_parent()
	return b

func mount_visual():
	visual=MODELS[character].instantiate()
	add_child(visual)
	# Source models face +Z with Mixamo Left on +X; rotate PI to face -Z with Left on -X.
	visual.rotation.y=PI
	skel=visual.find_child("Skeleton3D",true,false)
	if not skel:return
	# Compute rest transforms in Hero local space using pure node hierarchy (safe before entering tree).
	var raw_b=hero_basis_of_node(skel)
	skel_scale=maxf(0.001,raw_b.get_scale().y)
	skel_to_hero_basis=raw_b.orthonormalized()
	for mesh in visual.find_children("*","MeshInstance3D",true,false):
		mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		mesh.extra_cull_margin=0.45
		if mesh.mesh:
			for s in mesh.mesh.get_surface_count():
				var mat=mesh.mesh.surface_get_material(s)
				if mat is StandardMaterial3D:
					if character==0 and (mat.resource_name.begins_with("Wolf3D_Hair") or mat.resource_name=="haircut"):
						mesh.hide()
						continue
					base_materials.append([mesh,s,mat,mat.albedo_color])
	var map=[
		["Hips",""],["Spine","Hips"],["Spine1","Spine"],["Spine2","Spine1"],
		["Neck","Spine2"],["Head","Neck"],
		["LeftUpLeg","Hips"],["LeftLeg","LeftUpLeg"],["LeftFoot","LeftLeg"],
		["RightUpLeg","Hips"],["RightLeg","RightUpLeg"],["RightFoot","RightLeg"],
		["LeftArm","Spine2"],["LeftForeArm","LeftArm"],["LeftHand","LeftForeArm"],
		["RightArm","Spine2"],["RightForeArm","RightArm"],["RightHand","RightForeArm"],
	]
	for pair in map:
		var idx=find_bone(pair[0])
		if idx>=0:
			bone_ids[pair[0]]=idx
			bone_parent[pair[0]]=pair[1]
			rest_local_pos[pair[0]]=skel.get_bone_rest(idx).origin
			rest_hero_basis[pair[0]]=skel_to_hero_basis*skel.get_bone_global_rest(idx).basis.orthonormalized()
	if character==0 and bone_ids.has("Head"):
		hair=Styles.attach(skel,bone_ids.Head)
		Styles.select(hair,0)
	# Align each limb's actual rest direction (A-pose or T-pose) onto proxy rest Vector3.DOWN.
	var limb_pairs=[
		["LeftArm","LeftForeArm"],
		["LeftForeArm","LeftHand"],
		["RightArm","RightForeArm"],
		["RightForeArm","RightHand"],
		["LeftUpLeg","LeftLeg"],
		["LeftLeg","LeftFoot"],
		["RightUpLeg","RightLeg"],
		["RightLeg","RightFoot"],
	]
	for pair in limb_pairs:
		if bone_ids.has(pair[0]) and bone_ids.has(pair[1]):
			var p0=skel.get_bone_global_rest(bone_ids[pair[0]]).origin
			var p1=skel.get_bone_global_rest(bone_ids[pair[1]]).origin
			var rest_dir=(skel_to_hero_basis*(p1-p0)).normalized()
			align_quat[pair[0]]=Basis(Quaternion(rest_dir,Vector3.DOWN))
		else:
			align_quat[pair[0]]=Basis.IDENTITY
	for k in ["Hips","Spine","Spine1","Spine2","Neck","Head","LeftFoot","RightFoot"]:
		align_quat[k]=Basis.IDENTITY
	align_quat["LeftHand"]=align_quat.get("LeftForeArm",Basis.IDENTITY)
	align_quat["RightHand"]=align_quat.get("RightForeArm",Basis.IDENTITY)
	if bone_ids.has("Hips"):
		var h_idx=bone_ids["Hips"]
		var h_p=skel.get_bone_parent(h_idx)
		hips_parent_rest_hero=skel_to_hero_basis if h_p<0 else skel_to_hero_basis*skel.get_bone_global_rest(h_p).basis.orthonormalized()
		hips_rest_pos=rest_local_pos["Hips"]
	for key in BONE_ORDER:
		if not bone_ids.has(key):continue
		var idx=bone_ids[key]
		var pkey=bone_parent[key]
		var direct_p=skel.get_bone_parent(idx)
		bone_direct_parent[key]=direct_p
		if pkey!="" and direct_p!=bone_ids[pkey]:
			var intermediate=skel_to_hero_basis*skel.get_bone_global_rest(direct_p).basis.orthonormalized()
			bone_inter_rel[key]=rest_hero_basis[pkey].inverse()*intermediate

	measure_rig()

func landmark(key):
	return skel_to_hero_basis*skel.get_bone_global_rest(bone_ids[key]).origin*skel_scale

func measure_rig():
	root_rest=landmark("Hips")
	for i in 2:
		var prefix=["Left","Right"][i]
		var hip=landmark(prefix+"UpLeg")
		var knee=landmark(prefix+"Leg")
		var ankle=landmark(prefix+"Foot")
		hip_rest.append(hip)
		var segments=Vector2(hip.distance_to(knee),knee.distance_to(ankle))
		leg_lengths.append(segments)
		var elbow=landmark(prefix+"ForeArm")
		arm_lengths.append(Vector2(landmark(prefix+"Arm").distance_to(elbow),elbow.distance_to(landmark(prefix+"Hand"))))
		if character==ZOYA:
			shoulders[i].position.y=.353
			elbows[i].position=Vector3.DOWN*arm_lengths[i].x
		# align_quat straightens the skinned limbs onto the proxy's -Y axis.
		knees[i].position=Vector3.DOWN*segments.x
		ankles[i].position=Vector3.DOWN*segments.y
	# These rigs have finger bones instead of MCV's forearm blend shapes.
	var suit_male=character==0
	for id in skel.get_bone_count():
		var name_key=skel.get_bone_name(id).trim_prefix("mixamorig_").trim_prefix("mixamorig:").get_slice("_",0)
		if not ("Hand" in name_key and name_key.right(1) in ["1","2","3"]):continue
		var left=name_key.begins_with("Left")
		var seg=int(name_key.right(1))
		var align=align_quat["LeftHand" if left else "RightHand"]
		var world=align*skel_to_hero_basis*skel.get_bone_global_rest(id).basis.orthonormalized()
		var base_rot=skel.get_bone_rest(id).basis.get_rotation_quaternion()
		var axis=Vector3.BACK if left else Vector3.FORWARD
		var flex=[1.0,1.22,0.86][seg-1]
		var idle_curl=0.0
		if "Thumb" in name_key:
			axis=Vector3.LEFT
			flex=0.29
			if suit_male:
				# Tuck the splayed T-pose thumb neatly alongside the index finger.
				var out_axis=Vector3.FORWARD if left else Vector3.BACK
				if seg==1:
					base_rot=base_rot*Quaternion((world.inverse()*out_axis).normalized(),0.44)
					base_rot=base_rot*Quaternion((world.inverse()*Vector3.RIGHT).normalized(),-0.16)
				elif seg==2:
					base_rot=base_rot*Quaternion((world.inverse()*axis).normalized(),0.22)
		elif suit_male:
			flex*=0.82
			# Close the wide T-pose finger fan gaps at the knuckles (segment 1)
			# so fingers rest naturally side by side on both hands.
			if seg==1:
				var spread=0.0
				if "Index" in name_key:spread=-0.085
				elif "Middle" in name_key:spread=0.025
				elif "Ring" in name_key:spread=0.145
				elif "Pinky" in name_key:spread=0.315
				if spread!=0.0:
					base_rot=base_rot*Quaternion((world.inverse()*Vector3.RIGHT).normalized(),spread)
			# Gentle progressive relaxed idle curl (index least, pinky most).
			var digit_k=0.22
			if "Index" in name_key:digit_k=0.18
			elif "Middle" in name_key:digit_k=0.24
			elif "Ring" in name_key:digit_k=0.31
			elif "Pinky" in name_key:digit_k=0.38
			idle_curl=digit_k*[0.62,0.95,0.72][seg-1]
		curl_joints.append([id,base_rot,world.inverse()*axis,flex,idle_curl])
	if suit_male:
		hand_curl=-1.0

func set_running_grip(curl):
	if is_equal_approx(hand_curl,curl):return
	hand_curl=curl
	for joint_data in curl_joints:
		var angle:float=lerpf(joint_data[4],joint_data[3],curl)
		var rotation=joint_data[1]*Quaternion(joint_data[2].normalized(),angle)
		skel.set_bone_pose_rotation(joint_data[0],rotation)

func grip(active,holding_bat=false):
	right_arm.visible=not holding_bat
	bat_arm.visible=holding_bat
	bat_hand.visible=holding_bat
	for i in 2:
		fingers[i].visible=not active
		knuckles[i].visible=active and not (holding_bat and i==1)

# Adapted from MCV India Game/hero.gd (MIT, see Play/MCV-Motion-LICENSE.txt).
# Shoe dimensions relative to the ankle in metres (sole height, heel, toe).
# The two boots on the female model have slightly different pivots.
const SOLES=[
	[Vector3(.0833,.056,.185),Vector3(.0833,.056,.185)],
	[Vector3(.0843,.035,.193),Vector3(.0915,.035,.193)],
	[Vector3(.084,.066,.153),Vector3(.084,.057,.153)],
]

func fitted_foot(m,i):
	var shoe=m.foot(i)
	var sole=SOLES[character][i]
	# Replace only MCV's pivot correction. Keep the original contact and swing curves.
	var dh=sole.x-m.ANKLE
	var edge=sole.y-m.HEEL if shoe.z>0 else m.TOE-sole.z
	var c=cos(shoe.z)
	var sn=sin(shoe.z)
	shoe.x-=dh*sn+edge*(1.0-c)
	shoe.y+=dh*c+edge*sn
	if character==ZOYA:
		# Her shorter sneakers need more swing clearance. Keep planted
		# contacts and the jump curve exactly as the shared solver set them.
		var floor_y=sole.x*c+(sole.y if shoe.z>0 else -sole.z)*sn
		shoe.y+=.028*smoothstep(.005,.066,shoe.y-floor_y)*(1.-m.run_blend())*(1.-m.jump_blend)
	return shoe

func place_leg(i,shoe,lateral,forward):
	var thigh=leg_lengths[i].x
	var shin=leg_lengths[i].y
	var down=hips[i].position.y-shoe.y
	var depth=Vector2(down,lateral).length()
	var reach=clampf(Vector2(depth,forward).length(),0.05,thigh+shin-0.0001)
	var alpha=acos(clampf((thigh*thigh+reach*reach-shin*shin)/(2*thigh*reach),-1,1))
	var bend=acos(clampf((reach*reach-thigh*thigh-shin*shin)/(2*thigh*shin),-1,1))
	var side=2*i-1
	var roll=atan2(lateral,down)
	var a=atan2(forward,depth)+alpha
	var b=-bend
	hips[i].basis=Basis(Vector3.BACK,roll)*Basis(Vector3.RIGHT,a)
	knees[i].rotation.x=b
	ankles[i].basis=Basis(Vector3.RIGHT,-a-b)*Basis(Vector3.BACK,-roll)*Basis(Vector3.UP,-side*0.055)*Basis(Vector3.RIGHT,shoe.z)

func pose(m,dt,empty_handed=true):
	breath+=dt*2.4
	wrists.fill(Basis.IDENTITY)
	var run=m.run_blend()
	var curl=maxf(m.grip_blend,run) if empty_handed else 0.0
	set_running_grip(curl)
	var half_curl=1.0-absf(2*curl-1.0)
	var weight=smoothstep(0.0,1.32,m.pace)
	var grounded=weight*(1.0-m.jump_blend)
	var angle=m.phase*TAU
	var swing=angle+lerpf(0.03,0.64,run)
	var twist=grounded*cos(swing)
	var sway=-sin(angle+0.26)*grounded*lerpf(0.027,0.013,run)
	var feet=[fitted_foot(m,0),fitted_foot(m,1)]
	var walk_drop=0.036+0.025*cos(2*angle-0.38)
	var run_drop=0.045+0.057*cos(2*angle-1.44)
	var drop=lerpf(0.003,lerpf(walk_drop,run_drop,run),grounded)
	var load=m.compress*lerpf(1.0,0.52,run)
	drop+=load*0.144
	var lean=0.026+weight*(0.032+0.135*run)+m.push+0.31*load+0.095*m.tuck
	var yaw=twist*(0.085+0.062*run)+m.lead*m.jump_blend*lerpf(0.058,0.16,run)
	# Rotate the pelvis around the hips, not the origin at ground level.
	pelvis.rotation=Vector3(0,-0.078*twist,-0.88*sway)
	var center=(hip_rest[0]+hip_rest[1])*0.5
	var shift=Vector3(sway,0,0.036*load)
	# The skinned pelvis is already at root_rest. Apply just its displacement.
	pelvis.position=shift+(pelvis.basis*(root_rest-center))-(root_rest-center)
	var track=lerpf([.135,.095,.099][character],lerpf(.082,.057,run),weight)
	for i in 2:
		var side=2*i-1
		var hip=center+shift+pelvis.basis*(hip_rest[i]-center)
		hips[i].position=hip
		var lateral=side*track-hip.x
		var forward=feet[i].x+hip.z-center.z
		var max_reach=leg_lengths[i].x+leg_lengths[i].y-0.003
		var limit=sqrt(maxf(0.0,max_reach*max_reach-forward*forward-lateral*lateral))
		var required=hip.y-feet[i].y-limit
		# Ease into full extension to avoid a visible knee snap.
		var margin=maxf(0.0,0.018-absf(required-drop))
		drop=maxf(drop,required)+margin*margin/0.072
	pelvis.position.y-=drop
	torso.position=Vector3(sway,0.99-drop+0.003*sin(breath),shift.z)
	torso.rotation=Vector3(-lean+0.008*sin(breath),yaw,m.turn_lean+0.92*sway)
	head.rotation=Vector3(0.022+0.74*lean,-0.82*yaw+0.021*sin(breath*0.42),-0.65*torso.rotation.z)
	for i in 2:
		var side=2*i-1
		hips[i].position.y-=drop
		place_leg(i,feet[i],side*track-hips[i].position.x,feet[i].x+hips[i].position.z-center.z)
		pose_arm(i,m,side,weight,run,swing,empty_handed,half_curl)
	_posed_this_frame=true
	sync_rig()

func pose_arm(i,m,side,weight,run,swing,empty_handed,half_curl):
	# Elbows lag the shoulder reversal, and flex more on the forward drive.
	var drive=side*cos(swing-0.16)*weight
	var arm=-0.135-0.22*run+drive*lerpf(0.32,0.77,run)
	var elbow=0.28+weight*(0.09+0.93*run)+side*cos(swing-0.46)*weight*lerpf(0.09,0.18,run)
	var spread=0.133+0.035*weight
	var free=1.0 if empty_handed else 0.0
	if m.jump_time>=0:
		var speed=clampf(m.launch_speed/m.RUN,0,1)
		var windup=m.compress*(1.0-speed*0.64)
		var up=smoothstep(m.LOAD*0.42,m.LOAD+0.12,m.jump_time)
		var down=smoothstep(0.44,0.95,m.air)
		var release=1.0-smoothstep(m.LOAD+m.FLIGHT,m.DURATION,m.jump_time)
		var lift=up*release
		free*=1.0-lift
		var opposite=side*m.lead
		var reach=lerpf(1.0+opposite*0.21,0.02+opposite*0.83,speed)
		var balance=lerpf(-0.21+opposite*0.11,-0.34+opposite*0.62,speed)
		arm=lerpf(arm,lerpf(reach-0.23*m.tuck,balance,down),lift)-0.49*windup
		var bend=lerpf(0.7+0.25*m.tuck,1.21,speed)+0.13*opposite
		elbow=lerpf(elbow,lerpf(bend,lerpf(0.33,1.14,speed),down),lift)
		spread+=lift*(0.16+0.25*down)*(1.0-0.4*speed)
	# Keep the elbow outside the waist. Fold the forearm in towards the
	# midline only after the hand has swung past the front of the hip.
	var pump=run*free
	var forward=smoothstep(0.04,0.90,drive)
	arm+=pump*(0.06-0.05*drive)
	elbow+=pump*(0.17-0.04*drive)
	spread+=pump*0.109
	# Before the elbow rises, the curling fingertips sweep closest to the
	# leg. Allow extra room on the inside of a turn as the torso banks.
	var bank=maxf(0.0,-side*m.turn_lean)
	spread+=free*(1.0-run)*(0.06*(hand_curl+half_curl)+0.43*bank)
	var shoulder_yaw=run*lerpf(0.12,lerpf(-0.035,0.06,forward),free)
	var forearm_yaw=run*lerpf(0.14,lerpf(-0.02,0.17,forward),free)
	var run_inward=lerpf(0.165,lerpf(-0.015,0.12,forward),free)
	var inward=lerpf(0.055,run_inward,run)
	if character==0:
		# Offset the suit jacket's thicker sleeve & slightly rearward shoulder rest
		# so the relaxed idle elbow visibly bends forward like Emily's natural stance.
		var calm=(1.0-run)*free
		arm+=0.055*calm
		elbow+=0.21*calm
		spread+=0.015*calm
	shoulders[i].rotation=Vector3(arm,side*shoulder_yaw,side*spread)
	elbows[i].rotation=Vector3(elbow,side*forearm_yaw,-side*inward)

func _process(_dt):
	if _posed_this_frame:
		_posed_this_frame=false
		return
	if not is_visible_in_tree():return
	sync_rig()

func sync_rig():
	if not skel or not bone_ids.has("Hips"):return
	var pelvis_b=pelvis.basis
	var torso_b=torso.basis
	var head_b=torso_b*head.basis
	var hip_l_b=hips[0].basis
	var knee_l_b=hip_l_b*knees[0].basis
	var ankle_l_b=knee_l_b*ankles[0].basis
	var hip_r_b=hips[1].basis
	var knee_r_b=hip_r_b*knees[1].basis
	var ankle_r_b=knee_r_b*ankles[1].basis
	var sh_l_b=torso_b*shoulders[0].basis
	var el_l_b=sh_l_b*elbows[0].basis
	var sh_r_b=torso_b*shoulders[1].basis
	var el_r_b=sh_r_b*elbows[1].basis
	var desired=_desired_b
	desired["Hips"]=pelvis_b
	desired["Spine"]=pelvis_b.slerp(torso_b,0.35)
	desired["Spine1"]=pelvis_b.slerp(torso_b,0.70)
	desired["Spine2"]=torso_b
	desired["Neck"]=torso_b.slerp(head_b,0.45)
	desired["Head"]=head_b
	desired["LeftUpLeg"]=hip_l_b
	desired["LeftLeg"]=knee_l_b
	desired["LeftFoot"]=ankle_l_b
	desired["RightUpLeg"]=hip_r_b
	desired["RightLeg"]=knee_r_b
	desired["RightFoot"]=ankle_r_b
	desired["LeftArm"]=sh_l_b
	desired["LeftForeArm"]=el_l_b
	desired["LeftHand"]=el_l_b*wrists[0]
	desired["RightArm"]=sh_r_b
	desired["RightForeArm"]=el_r_b
	desired["RightHand"]=el_r_b*wrists[1]
	# Apply bone rotations in strict parent-to-child order using cached rest topology.
	var posed_hero=_posed_hero
	var hips_idx=bone_ids["Hips"]
	var offset_parent=hips_parent_rest_hero.inverse()*pelvis.position
	skel.set_bone_pose_position(hips_idx,hips_rest_pos+offset_parent/skel_scale)
	for key in BONE_ORDER:
		if not bone_ids.has(key):continue
		var idx=bone_ids[key]
		var target_hero=(desired[key]*align_quat[key]*rest_hero_basis[key]).orthonormalized()
		var pkey=bone_parent[key]
		var actual_parent=hips_parent_rest_hero if pkey=="" else (posed_hero[pkey]*bone_inter_rel[key] if bone_inter_rel.has(key) else posed_hero[pkey])
		var local_b=(actual_parent.inverse()*target_hero).orthonormalized()
		skel.set_bone_pose_rotation(idx,local_b.get_rotation_quaternion())
		posed_hero[key]=target_hero

func fist_socket(left):
	return elbows[0 if left else 1].to_global(Vector3(0,-0.343,0))

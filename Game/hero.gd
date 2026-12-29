extends Node3D
# Max (Cool Man by ardhanaputra) and Emily (Biker Female by RustyGREINDER), CC BY 4.0.
# Both drive the exact same proxy joint hierarchy so movement, combat, seating,
# gestures, and multiplayer replication share one unchanged backend contract.
const NAMES=["Max","Emily"]
const MODELS=[
	preload("res://characters/max.glb"),
	preload("res://characters/emily.glb"),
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
		var hip=joint(self,Vector3(0.091*s,0.888,0))
		var knee=joint(hip,Vector3(0.015*s,-0.41,-0.009))
		var ankle=joint(knee,Vector3(0.016*s,-0.386,0.011))
		hips.append(hip)
		knees.append(knee)
		ankles.append(ankle)
		var sx=0.178 if character==1 else 0.194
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

func grip(active,holding_bat=false):
	right_arm.visible=not holding_bat
	bat_arm.visible=holding_bat
	bat_hand.visible=holding_bat
	for i in 2:
		fingers[i].visible=not active
		knuckles[i].visible=active and not (holding_bat and i==1)

# Fit a two-link leg to each shoe, including the model's small knee and
# ankle offsets. Positive pitch swings a downward limb toward local -Z.
func place_leg(i,target,drop,sway):
	var side=2*i-1
	var thigh=Vector2(0.41,0.009).length()
	var shin=Vector2(0.386,0.011).length()
	var down=0.888-drop-target.y
	var reach=clampf(Vector2(down,target.x).length(),0.05,thigh+shin-0.0001)
	var alpha=acos(clampf((thigh*thigh+reach*reach-shin*shin)/(2*thigh*reach),-1,1))
	var beta=acos(clampf((thigh*thigh+shin*shin-reach*reach)/(2*thigh*shin),-1,1))
	var a=atan2(target.x,down)+alpha-atan2(0.009,0.41)
	var b=beta-PI+atan2(0.009,0.41)+atan2(0.011,0.386)
	hips[i].position=Vector3(0.091*side+sway,0.888-drop,0)
	hips[i].rotation=Vector3(a,0,-sway*1.15)
	knees[i].rotation.x=b
	ankles[i].rotation=Vector3(target.z-a-b,-side*0.045,sway)

func pose(m,dt):
	breath+=dt*2.4
	var running=m.run_blend()
	var weight=smoothstep(0.0,1.32,m.pace)
	var angle=m.phase*TAU
	var swing=cos(angle+running*0.5)
	var twist=weight*swing*(1-m.tuck)
	var sway=-sin(angle)*weight*lerpf(0.029,0.012,running)*(1-m.tuck)
	var feet=[m.foot(0),m.foot(1)]
	var walk_drop=0.021+0.062*pow(cos(angle-0.12),2)
	var run_drop=0.033+0.057*cos(2*angle-1.36)
	var drop=lerpf(0.009,lerpf(walk_drop,run_drop,running),weight)
	drop+=m.compress*0.145
	for foot in feet:
		var limit=foot.y+sqrt(maxf(0.0,0.795*0.795-foot.x*foot.x))
		drop=maxf(drop,0.888-limit)
	var lean=0.026+weight*(0.041+0.14*running)+m.push+0.32*m.compress+0.14*m.tuck
	pelvis.position=Vector3(sway,-drop,0)
	pelvis.rotation.y=0.065*twist
	torso.position=Vector3(sway,0.99-drop+0.003*sin(breath),-0.012*m.compress)
	torso.rotation=Vector3(-lean+0.008*sin(breath),-twist*(0.1+running*0.085),m.turn_lean-0.69*sway)
	head.rotation=Vector3(0.022+0.74*lean,twist*0.107+0.033*sin(breath*0.42),-0.5*m.turn_lean)
	for i in 2:
		place_leg(i,feet[i],drop,sway)
		var side=2*i-1
		var drive=side*twist
		var arm=-0.135-0.33*running+drive*lerpf(0.36,0.88,running)
		var elbow=0.28+0.16*weight+0.89*running+drive*0.14
		arm-=m.compress*0.48
		var takeoff=clampf(m.launch_speed/6.5,0,1)
		var reach=lerpf(1.14,0.64+0.81*side*m.lead,takeoff)
		arm+=m.tuck*reach
		shoulders[i].rotation=Vector3(arm,side*running*0.14,side*(0.133+0.055*weight+0.38*m.tuck))
		elbows[i].rotation=Vector3(elbow+0.22*m.tuck,0,-side*0.055)
	_posed_this_frame=true
	sync_rig()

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
	desired["LeftHand"]=el_l_b
	desired["RightArm"]=sh_r_b
	desired["RightForeArm"]=el_r_b
	desired["RightHand"]=el_r_b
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

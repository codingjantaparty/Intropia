extends Node3D
const Cut=preload("res://tailor.gd")
const Wear=preload("res://wardrobe.gd")
const Hands=preload("res://hands.gd")
const SKIN="825239"
const LIGHT="89573f"
const JEANS="272c36"
const LEATHER="493127"
const INK="312e2b"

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

func joint(parent,at):
	var node=Node3D.new()
	parent.add_child(node)
	node.position=at
	return node

func _init():
	torso=joint(self,Vector3(0,0.99,0))
	head=joint(torso,Vector3(0,0.53,-0.016))
	make_chest()
	make_head()
	for s in [-1,1]:
		make_leg(s)
		make_arm(s)
	pose(preload("res://motion.gd").new(),0)

func make_chest():
	var fabric=Wear.new()
	fabric.shirt()
	fabric.attach(torso)
	var m=Cut.new()
	# One continuous surface from the open shirt to the pivot inside the jaw.
	preload("res://portrait.gd").neck(torso)
	for s in [-1,1]:
		# Folded leaves meet the curved band behind the neck.
		m.shape("556d85",[[.407,.002,.003,-.142,s*.098],[.427,.014,.007,-.129,s*.088],
			[.459,.03,.011,-.107,s*.076],[.485,.022,.017,-.076,s*.068],
			[.503,.014,.021,-.047,s*.067],[.516,.009,.019,-.029,s*.067]],
			Vector3.ZERO,Vector3.ZERO,.58)
		m.shape("475e76",[[.481,.05,.024,.047,s*.039],[.508,.048,.025,.046,s*.039],
			[.521,.042,.019,.048,s*.038]],Vector3.ZERO,Vector3.ZERO,.67)
		m.seam("334b64",[Vector3(.096*s,.407,-.142),Vector3(.05*s,.459,-.114),Vector3(.058*s,.492,-.085)],.002)
		m.shape(INK,[[.065,.011,.006,-.013,.19*s],[.228,.015,.012,-.092,.166*s],[.35,.023,.019,-.102,.159*s],[.438,.03,.022,-.069,.152*s],[.47,.03,.022,-.038,.143*s],[.488,.028,.022,.006,.132*s]],Vector3.ZERO,Vector3.ZERO,.55)
		m.shape(INK,[[.368,.019,.014,.159,s*.079],[.406,.026,.015,.133,s*.096],[.45,.029,.018,.085,s*.119],[.477,.029,.019,.044,s*.127],[.49,.027,.02,.002,s*.132]],Vector3.ZERO,Vector3.ZERO,.6)
		m.pad("3e3934",s*.154,.095,.196,.022,.089,.061)
		m.pad("242221",s*.154,.161,.196,.024,.005,.062)
	m.seam(INK,[Vector3(-.047,.399,.19),Vector3(-.042,.449,.19),Vector3(0,.465,.19),Vector3(.042,.449,.19),Vector3(.047,.399,.19)],.011)
	for s in [-1,1]:
		m.seam("25211e",[Vector3(s*.048,.406,.241),Vector3(s*.105,.369,.251),Vector3(s*.139,.296,.249),Vector3(s*.145,.181,.254)],.003)
		m.pad("635746",s*.13,.174,.304,.003,.013,.003,Vector3(0,0,-s*.18))
	m.attach(torso)
	var hip=Cut.new()
	var waist=Wear.new()
	waist.waist()
	hip.shape(LEATHER,[[.914,.19,.139,.006],[.956,.182,.132,.006]])
	hip.pad("8c7b68",0,.937,-.13,.031,.02,.005)
	hip.pad(LEATHER,0,.937,-.136,.024,.014,.002)
	for s in [-1,1]:hip.pad(JEANS,.08*s,.935,-.114,.009,.027,.008,Vector3(0,-s*.38,0))
	pelvis=hip.attach(self)
	waist.attach(pelvis)

func make_leg(s):
	var hip=joint(self,Vector3(0.091*s,0.888,0))
	var knee=joint(hip,Vector3(0.015*s,-0.41,-0.009))
	var ankle=joint(knee,Vector3(0.016*s,-0.386,0.011))
	hips.append(hip)
	knees.append(knee)
	ankles.append(ankle)
	var upper=Wear.new()
	upper.thigh(s)
	upper.attach(hip)
	var lower=Wear.new()
	lower.shin(s)
	lower.attach(knee)
	var m=Cut.new()
	m.shape("302420",[[-.092,.057,.124,-.052],[-.086,.063,.136,-.054],[-.069,.064,.137,-.055],[-.064,.062,.134,-.055]],Vector3.ZERO,Vector3.ZERO,.71)
	m.shape("503528",[[-0.069,0.064,0.135,-0.055],[-.05,.064,.133,-.055],[-.037,.063,.13,-.054],[-.026,.061,.12,-.047],[-.014,.059,.102,-.032],[0.026,0.058,0.078,-0.007],[0.058,0.057,0.064,0.003]],Vector3.ZERO,Vector3.ZERO,0.7)
	for i in 4:
		var y=-.023+i*.011
		var z=[-.145,-.132,-.12,-.105][i]
		for side in [-1,1]:
			m.seam("37261f",[Vector3(-.029,y,z+.009),Vector3(0,y+.003,z+.001),Vector3(.029,y+.006*side,z+.009+.006*side)],.0023)
	m.seam("795542",[Vector3(-.058,-.037,-.124),Vector3(-.038,-.03,-.145),Vector3(0,-.024,-.148),Vector3(.038,-.03,-.145),Vector3(.058,-.037,-.124)],.002)
	m.attach(ankle)

func make_arm(s):
	var shoulder=joint(torso,Vector3(s*0.198,0.414,0))
	var elbow=joint(shoulder,Vector3(s*0.019,-0.296,0))
	shoulders.append(shoulder)
	elbows.append(elbow)
	var sleeve=Wear.new()
	sleeve.sleeve(s)
	sleeve.attach(shoulder)
	var arm=Hands.new()
	arm.arm(s)
	var normal_arm=arm.attach(elbow)
	if s==1:
		right_arm=normal_arm
		var short_arm=Hands.new()
		short_arm.arm(s,true)
		bat_arm=short_arm.attach(elbow)
		bat_arm.hide()
		var wrapped=Hands.new()
		wrapped.wrapped()
		bat_hand=wrapped.attach(elbow)
		bat_hand.hide()
	var hand=Hands.new()
	hand.hand(s)
	fingers.append(hand.attach(elbow))
	var m=Cut.new()
	for j in 4:
		m.oval(SKIN,-s*0.014,-0.347,j*0.021-0.032,0.031,0.021,0.013)
	m.oval(LIGHT,-s*0.035,-0.321,-0.013,0.016,0.018,0.034)
	knuckles.append(m.attach(elbow))
	knuckles.back().hide()

func grip(active,holding_bat=false):
	right_arm.visible=not holding_bat
	bat_arm.visible=holding_bat
	bat_hand.visible=holding_bat
	for i in 2:
		fingers[i].visible=not active
		knuckles[i].visible=active and not (holding_bat and i==1)

var eyes:Node3D

func make_head():
	eyes=preload("res://portrait.gd").mount(head)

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
	var blink=absf(fmod(breath,9.8)-7.4)
	eyes.scale.y=0.001*lerpf(0.045,1.0,smoothstep(0.0,0.22,blink))
	var running=m.run_blend()
	var weight=smoothstep(0.0,1.32,m.pace)
	var angle=m.phase*TAU
	var swing=cos(angle+running*0.5)
	var twist=weight*swing*(1-m.tuck)
	var sway=-sin(angle)*weight*lerpf(0.029,0.012,running)*(1-m.tuck)
	var feet=[m.foot(0),m.foot(1)]
	# Walking peaks at mid-stance. In a run the pelvis compresses over
	# the support leg and rises during the brief unsupported interval.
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



func fist_socket(left):
	return elbows[0 if left else 1].to_global(Vector3(0,-.343,0))

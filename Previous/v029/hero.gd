extends Node3D
const Cut=preload("res://tailor.gd")
const Wear=preload("res://wardrobe.gd")
const SKIN="9b6549"
const LIGHT="a36b4c"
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
var breath=0.0
var pelvis:Node3D

func joint(parent,at):
	var node=Node3D.new()
	parent.add_child(node)
	node.position=at
	return node

func _init():
	torso=joint(self,Vector3(0,0.99,0))
	head=joint(torso,Vector3(0,0.55,-0.025))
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
	m.shape(SKIN,[[.453,.081,.075],[.52,.068,.071,-.008],[.59,.064,.064,-.025],[.635,.073,.069,-.029]])
	m.shape("53677e",[[.486,.086,.077,.004],[.53,.076,.067,.002]])
	for s in [-1,1]:
		m.shape("566b83",[[.413,.002,.003,-.137,.092*s],[.465,.035,.012,-.112,.067*s],[.521,.016,.011,-.08,.064*s]])
		m.shape(INK,[[.065,.011,.006,-.013,.19*s],[.228,.015,.012,-.092,.166*s],[.35,.023,.019,-.102,.159*s],[.438,.03,.022,-.069,.152*s],[.47,.03,.022,-.038,.143*s],[.488,.028,.022,.006,.132*s]],Vector3.ZERO,Vector3.ZERO,.55)
		m.pad(INK,.128*s,.443,.077,.028,.014,.098,Vector3(.49,0,0))
		m.pad("3e3934",s*.154,.095,.196,.022,.089,.061)
		m.pad("242221",s*.154,.161,.196,.024,.005,.062)
	m.seam(INK,[Vector3(-.047,.399,.19),Vector3(-.042,.449,.19),Vector3(0,.465,.19),Vector3(.042,.449,.19),Vector3(.047,.399,.19)],.011)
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
	m.shape("563a2c",[[-0.069,0.064,0.135,-0.055],[-0.032,0.064,0.13,-0.053],[-0.009,0.061,0.112,-0.038],[0.026,0.058,0.078,-0.007],[0.058,0.057,0.064,0.003]],Vector3.ZERO,Vector3.ZERO,0.7)
	for i in 4:m.pad("39291e",0,0.001+i*0.009,-0.134+i*0.014,0.037,0.003,0.004)
	m.seam("795542",[Vector3(-.058,-.037,-.124),Vector3(-.038,-.017,-.139),Vector3(0,-.011,-.145),Vector3(.038,-.017,-.139),Vector3(.058,-.037,-.124)],.002)
	m.attach(ankle)

func make_arm(s):
	var shoulder=joint(torso,Vector3(s*0.198,0.414,0))
	var elbow=joint(shoulder,Vector3(s*0.019,-0.296,0))
	shoulders.append(shoulder)
	elbows.append(elbow)
	var sleeve=Wear.new()
	sleeve.sleeve(s)
	sleeve.attach(shoulder)
	var m=Cut.new()
	m.shape(SKIN,[[-0.276,0.027,0.035],[-0.205,0.034,0.041],[-0.123,0.048,0.056],[-0.072,0.055,0.061],[-0.018,0.052,0.051,0.006],[0.037,0.049,0.052]])
	m.shape(LIGHT,[[-0.35,0.021,0.038],[-0.321,0.028,0.047],[-0.285,0.027,0.044],[-0.252,0.029,0.033]])
	m.attach(elbow)
	m=Cut.new()
	for j in 4:
		m.oval(SKIN,-s*0.009,-0.36+absf(j-1.4)*0.006,-0.031+j*0.021,0.014,0.044-absf(j-1.4)*0.005,0.011,Vector3(0,0,-s*0.29),8)
	m.oval(LIGHT,-s*0.019,-0.31,-0.044,0.018,0.04,0.016,Vector3(0.44,0,0),8)
	fingers.append(m.attach(elbow))
	m=Cut.new()
	for j in 4:
		m.oval(SKIN,-s*0.014,-0.347,j*0.021-0.032,0.031,0.021,0.013)
	m.oval(LIGHT,-s*0.035,-0.321,-0.013,0.016,0.018,0.034)
	knuckles.append(m.attach(elbow))
	knuckles.back().hide()

func grip(active):
	for i in 2:
		fingers[i].visible=not active
		knuckles[i].visible=active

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



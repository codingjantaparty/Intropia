extends Node3D
const Cut=preload("res://tailor.gd")
const SKIN="b86b45"
const LIGHT="c77b51"
const HAIR="201923"
const JEANS="344967"
const SEAM="59718b"
const BLUE="5489b0"
const NAVY="203552"
const LEATHER="603d33"
const HONEY="e5a053"
const INK="252532"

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
	var m=Cut.new()
	m.shape(BLUE,[[-0.042,0.175,0.119],[-0.019,0.193,0.132],[0.003,0.194,0.13],[0.013,0.181,0.121],[0.036,0.188,0.126],[0.12,0.163,0.11],[0.21,0.174,0.12],[0.307,0.201,0.14,-0.004],[0.38,0.214,0.136,-0.007],[0.438,0.223,0.114],[0.47,0.204,0.102],[0.5,0.129,0.088],[0.511,0.082,0.075]],Vector3.ZERO,Vector3.ZERO,0.86,true,28)
	m.shape(SKIN,[[0.453,0.088,0.082],[0.514,0.069,0.07,-0.007],[0.582,0.065,0.067,-0.027],[0.635,0.073,0.069,-0.029]])
	m.shape("477ca3",[[0.478,0.103,0.105,-0.01],[0.535,0.085,0.083,-0.01]])
	m.shape("49789c",[[0.0,0.012,0.004,-0.131],[0.11,0.012,0.004,-0.113],[0.214,0.012,0.004,-0.124],[0.32,0.012,0.004,-0.149],[0.392,0.012,0.004,-0.144],[0.49,0.012,0.004,-0.101]])
	for p in [[0.063,-0.127],[0.141,-0.122],[0.217,-0.13],[0.299,-0.154],[0.38,-0.15]]:
		m.oval("f8e4bd",0,p[0],p[1],0.005,0.005,0.003)
	for s in [-1,1]:
		m.shape("86b7d5",[[0.405,0.004,0.004,-0.145,0.06*s],[0.466,0.04,0.016,-0.116,0.054*s],[0.525,0.029,0.019,-0.08,0.049*s]])
		# Shoulder straps follow the chest and wrap around the back.
		m.shape(INK,[[0.049,0.02,0.015,0.079,0.16*s],[0.118,0.026,0.024,-0.022,0.168*s],[0.225,0.029,0.019,-0.094,0.135*s],[0.35,0.03,0.018,-0.124,0.135*s],[0.467,0.032,0.017,-0.077,0.149*s],[0.489,0.031,0.024,-0.026,0.15*s]],Vector3.ZERO,Vector3.ZERO,0.53)
		m.pad(INK,0.15*s,0.454,0.061,0.032,0.019,0.105,Vector3(0.53,0,0))
		m.pad("a98d6b",s*0.134,0.248,-0.117,0.029,0.016,0.009,Vector3(-0.22,0,0))
		m.pad(INK,s*0.134,0.248,-0.126,0.019,0.008,0.004)
		m.seam("243758",[Vector3(s*0.085,0.48,-0.098),Vector3(s*0.047,0.34,-0.155),Vector3(0,0.262,-0.16)],0.005)
	m.pad("e6dac2",0.002,0.211,-0.157,0.036,0.05,0.005,Vector3(-0.13,0,0.1))
	m.pad("315081",0,0.251,-0.167,0.036,0.009,0.003)
	m.pad("986851",-0.012,0.218,-0.165,0.011,0.013,0.003)
	# Two-tone canvas backpack, zip piping, brass pulls and leather patch.
	m.shape("302b35",[[0.062,0.12,0.068],[0.077,0.156,0.09],[0.11,0.163,0.101],[0.322,0.163,0.103],[0.412,0.147,0.092],[0.46,0.111,0.068],[0.477,0.063,0.046]],Vector3(0,0,0.19),Vector3.ZERO,0.58,false,24)
	m.shape("514049",[[0.094,0.128,0.046],[0.154,0.154,0.059],[0.34,0.143,0.061],[0.4,0.127,0.052],[0.448,0.079,0.028]],Vector3(0,0,0.243),Vector3.ZERO,0.55)
	m.pad(LEATHER,0,0.125,0.25,0.15,0.052,0.063)
	m.pad("81513a",0,0.204,0.302,0.131,0.079,0.033)
	m.pad("392732",0,0.246,0.336,0.119,0.004,0.003)
	m.pad(HONEY,0.078,0.232,0.342,0.006,0.019,0.004,Vector3(0,0,-0.24))
	m.pad("d88c4b",0,0.354,0.302,0.028,0.027,0.004,Vector3(0,0,PI/4))
	for s in [-1,1]:
		m.pad("512e28",s*0.007,0.354,0.307,0.002,0.011,0.001)
		m.pad("493434",s*0.158,0.178,0.195,0.019,0.072,0.055)
		m.pad("b88056",s*0.158,0.245,0.195,0.019,0.004,0.054)
	m.attach(torso)
	var hip=Cut.new()
	hip.shape(JEANS,[[-0.113,0.095,0.081,0.01],[-0.079,0.162,0.113,0.013],[-0.014,0.179,0.128,0.012],[0.033,0.168,0.117],[0.063,0.165,0.112]],Vector3(0,0.92,0),Vector3.ZERO,0.84)
	hip.shape(LEATHER,[[0.924,0.18,0.132,0.011],[0.954,0.179,0.13,0.011]])
	hip.pad("be9868",0,0.939,-0.122,0.032,0.017,0.005)
	for s in [-1,1]:
		hip.pad("3e536e",s*0.079,0.883,0.121,0.051,0.041,0.009,Vector3(-0.21,s*0.31,-s*0.07))
		hip.pad("5a6c81",s*0.079,0.916,0.137,0.052,0.0024,0.003,Vector3(-0.21,s*0.31,-s*0.07))
	pelvis=hip.attach(self)

func make_leg(s):
	var hip=joint(self,Vector3(0.091*s,0.888,0))
	var knee=joint(hip,Vector3(0.015*s,-0.41,-0.009))
	var ankle=joint(knee,Vector3(0.016*s,-0.386,0.011))
	hips.append(hip)
	knees.append(knee)
	ankles.append(ankle)
	var m=Cut.new()
	m.shape(JEANS,[[-0.448,0.061,0.073,-0.013,s*0.015],[-0.41,0.068,0.082,-0.013,s*0.015],[-0.374,0.067,0.076,-0.011,s*0.015],[-0.356,0.071,0.078,-0.008,s*0.015],[-0.276,0.071,0.088,-0.005,s*0.014],[-0.18,0.086,0.104,0,s*0.01],[-0.092,0.093,0.115,0.004],[-0.025,0.095,0.112,0.01],[0.054,0.079,0.091,0.009]])
	m.seam(SEAM,[Vector3(0.093*s,-0.021,0.015),Vector3(0.094*s,-0.17,0.01),Vector3(0.083*s,-0.36,0.008)],0.0026)
	
	m.attach(hip)
	m=Cut.new()
	m.shape("30445e",[[-0.354,0.058,0.063,0.011,s*0.016],[-0.329,0.063,0.066,0.012,s*0.016],[-0.31,0.057,0.061,0.014,s*0.016],[-0.296,0.061,0.066,0.012,s*0.016],[-0.218,0.057,0.064,0.021,s*0.014],[-0.13,0.071,0.082,0.023,s*0.008],[-0.081,0.072,0.082,0.013],[-0.025,0.066,0.077,-0.003],[0.014,0.067,0.078],[0.05,0.048,0.049]])
	m.shape(SEAM,[[-0.36,0.064,0.069],[-0.329,0.065,0.068]],Vector3(0.016*s,0,0.011))
	m.attach(knee)
	m=Cut.new()
	m.shape("e5d0ac",[[-0.092,0.057,0.127,-0.053],[-0.086,0.063,0.135,-0.054],[-0.062,0.065,0.137,-0.055],[-0.056,0.062,0.131,-0.055]],Vector3.ZERO,Vector3.ZERO,0.67)
	m.shape("693c2c",[[-0.057,0.064,0.135,-0.055],[-0.032,0.064,0.13,-0.053],[-0.009,0.061,0.112,-0.038],[0.026,0.058,0.078,-0.007],[0.058,0.057,0.064,0.003]],Vector3.ZERO,Vector3.ZERO,0.7)
	for i in 4:m.pad("d1a47b",0,0.001+i*0.009,-0.134+i*0.014,0.037,0.003,0.004)
	m.attach(ankle)

func make_arm(s):
	var shoulder=joint(torso,Vector3(s*0.198,0.414,0))
	var elbow=joint(shoulder,Vector3(s*0.019,-0.296,0))
	shoulders.append(shoulder)
	elbows.append(elbow)
	var m=Cut.new()
	m.shape(BLUE,[[-0.29,0.061,0.069,0,s*0.02],[-0.25,0.068,0.077,0,s*0.02],[-0.234,0.064,0.073,0,s*0.018],[-0.206,0.071,0.079,0,s*0.019],[-0.139,0.071,0.084,0,s*0.018],[-0.074,0.082,0.097,0,s*0.009],[-0.032,0.081,0.094],[0.013,0.065,0.079,0,-s*0.009],[0.048,0.031,0.052,0,-s*0.024]],Vector3.ZERO,Vector3.ZERO,1,true)
	m.shape("82b4d0",[[-0.289,0.066,0.073],[-0.276,0.072,0.079],[-0.249,0.074,0.08],[-0.24,0.068,0.076]],Vector3(s*0.019,0,0))
	m.attach(shoulder)
	m=Cut.new()
	m.shape(SKIN,[[-0.265,0.034,0.034],[-0.205,0.034,0.041],[-0.123,0.048,0.056],[-0.072,0.055,0.061],[-0.018,0.052,0.051,0.006],[0.037,0.049,0.052]])
	if s<0:
		m.shape(INK,[[-0.235,0.041,0.043],[-0.212,0.04,0.045]])
		m.oval("c89c5c",-0.04,-0.224,0,0.007,0.024,0.024)
		m.oval(NAVY,-0.046,-0.224,0,0.003,0.018,0.018)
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



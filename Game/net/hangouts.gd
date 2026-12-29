extends RefCounted
# Indexed social seating across all 8 districts of the 600 m x 600 m Social Island.
# Every peer builds the exact same seat indices (0..29) for multiplayer compatibility.
const L=preload("res://island/layout.gd")
var seats=[]
var solids=[]
var spots=[]

func _init():
	# 0..5: Central Spawn Plaza fountain benches
	for i in 6:
		var a=i*TAU/6.0+PI/8.0
		add("Spawn Plaza",Vector3(cos(a)*15.5,0,sin(a)*15.5),atan2(-cos(a),-sin(a)))
	# 6..9: Nature Park Gazebo benches (NW)
	var gx=-68.0; var gz=-128.0
	for i in 4:
		var a=i*TAU/4.0
		add("Nature Gazebo",Vector3(gx+cos(a)*3.4,0,gz+sin(a)*3.4),atan2(-cos(a),-sin(a)))
	# 10..13: Nature Park Lake & Picnic seats (NW)
	add("Park Lake",Vector3(-112,0,-130),0.0)
	add("Park Lake",Vector3(-146,0,-126),0.4)
	add("Park Lake",Vector3(-178,0,-160),1.2)
	add("Park Picnic",Vector3(-60,0,-188.8),0.0)
	# 14..19: Resort Poolside loungers (SW)
	for i in 3:
		add("Pool Lounger",Vector3(-216.0+i*14.0,0,176.0),0.0)
	for i in 3:
		add("Pool Lounger",Vector3(-216.0+i*14.0,0,250.0),PI)
	# 20..25: Shopping Courtyard & Cafe patio (South-Central)
	add("Town Courtyard",Vector3(-11,0,214),PI/2)
	add("Town Courtyard",Vector3(11,0,214),-PI/2)
	add("Coffee Patio",Vector3(-82,0,159.2),0.0)
	add("Bistro Patio",Vector3(-40,0,159.2),0.0)
	add("Gelato Patio",Vector3(38,0,159.2),0.0)
	add("Diner Patio",Vector3(80,0,159.2),0.0)
	# 26..29: Waterfront Relaxation Zone & Nightclub lounge
	add("Relax Deck",Vector3(168,0,246),0.0)
	add("Relax Deck",Vector3(248,0,246),0.0)
	add("Nightclub VIP",Vector3(178,0,64),PI)
	add("Nightclub VIP",Vector3(202,0,64),PI)
	spots=L.DISTRICTS

func add(title,p,yaw):
	seats.append({"label":title,"pos":p,"yaw":yaw})

func block(p,x,z):
	solids.append(Rect2(p.x-x,p.z-z,x*2,z*2).grow(.24))

func blocked(_p):
	return false

func build(_g):
	# All 3D hangout furniture is built by Game/island/builder.gd!
	pass

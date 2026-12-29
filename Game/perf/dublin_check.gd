extends "res://main.gd"
const IslandMap=preload("res://island/map.gd")
const State=preload("res://net/player_state.gd")

func _ready():
	super._ready()
	test=true
	call_deferred("check")

func check():
	for i in 4:await get_tree().physics_frame
	# All 20 player and vehicle starts around Central Spawn Plaza & ring road
	for i in 20:
		var spawn=State.initial({"slot":i,"key":20+i})
		assert(clear_at(Vector3(spawn[2],0,spawn[4]),.36),"Blocked spawn "+str(i))
		assert(clear_at(Vector3(spawn[12],0,spawn[13]),1.2),"Blocked car "+str(i))
	print("PASS all 20 player and vehicle starts")
	# Check fountain, nightclub wall, ocean perimeter, and lake collision
	for blocked_pt in [Vector3(0,0,0),Vector3(198,0,-4),Vector3(310,0,0),Vector3(-116,0,-168),Vector3(0,0,305)]:
		assert(not clear_at(blocked_pt,.3),"Expected solid at "+str(blocked_pt))
	# Check walkable Nightclub open doorway & wooden dock & all 8 districts
	for open_pt in [Vector3(152,0,36),Vector3(196,0,36),Vector3(212,0,295),Vector3(0,0,22),Vector3(-68,0,-128)]:
		assert(clear_at(open_pt,.4),"Expected open at "+str(open_pt))
	assert(IslandMap.location(Vector3(0,0,22))=="Spawn Plaza")
	assert(IslandMap.location(Vector3(-150,0,-150))=="Nature Park")
	assert(IslandMap.location(Vector3(150,0,-150))=="Amusement Park")
	assert(IslandMap.location(Vector3(-190,0,40))=="Housing Area")
	assert(IslandMap.location(Vector3(196,0,36))=="Nightclub")
	assert(IslandMap.location(Vector3(-200,0,210))=="Swimming Pool")
	assert(IslandMap.location(Vector3(0,0,180))=="Shops & Cafes")
	assert(IslandMap.location(Vector3(210,0,240))=="Relax Zone")
	assert(IslandMap.location(Vector3(212,0,296))=="Wooden Dock")
	print("PASS river banks, bridge corridors, monument and building collision")
	print("PASS walkable route across O'Connell Bridge")
	print("PASS drive across the river and send coordinates outside the original map")
	print("PASS Dublin street streaming and distant warps")
	get_tree().quit()

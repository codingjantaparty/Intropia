extends RefCounted
var bus
var g
var c
var mode=""
var fee=0
var fade=0.0
var points={}

func _init(city):
	bus=city
	g=city.g
	c=city.cfg
	for key in ["WASTED","BUSTED"]:
		points[key]=[]
		for coord in (c.hospitals if key=="WASTED" else c.thanas):
			var marker=Marker3D.new()
			g.add_child(marker)
			marker.add_to_group("HospitalSpawnPoint" if key=="WASTED" else "PoliceThanaSpawnPoint")
			marker.position=Vector3(coord[0],0,coord[1])
			points[key].append(marker)

func begin(key):
	if mode!="":return
	mode=key
	fade=0
	Engine.time_scale=c.slowMotion
	fee=int(c.wastedHospitalFee if mode=="WASTED" else c.bustedSettlementFee)
	g.cash=maxi(0,g.cash-fee)
	if mode=="WASTED":bus.PlayerWasted.emit({"fee":fee})
	else:
		bus.PlayerBusted.emit({"fee":fee})
		g.combat.cancel()
		g.combat.selected=-1
		g.combat.slots.fill("")
	bus.heat.clear()

func tick(dt):
	fade+=dt/Engine.time_scale/c.fadeTime
	if fade<1:return
	var dest=points[mode][0].position
	for marker in points[mode]:
		if marker.position.distance_to(g.pos)<dest.distance_to(g.pos):dest=marker.position
	Engine.time_scale=1
	mode=""
	if g.room:
		g.health=100
		g.recovery_delay=0
		g.room.request_spawn()
		return
	g.reset()
	g.health=100
	g.recovery_delay=0
	g.pos=dest
	g.district.update_at(dest,true)
	g.ground=g.combat.floor_y(dest)
	g.player.position=dest+Vector3.UP*g.ground
	g.camera_update(0)

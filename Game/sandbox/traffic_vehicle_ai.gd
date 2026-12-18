extends RefCounted
class_name TrafficVehicleAI
var bus
var v
var g
var c
var lane
var speed
var personality
var blocked=0.0
var panic=0.0
var next_horn=0.0
var state="CRUISE"
var horn
var horns=0
var offset=0.0

func _init(city,vehicle):
	bus=city
	g=bus.g
	c=bus.cfg
	v=vehicle
	lane=v.position.x
	v.set_meta("lane",lane)
	speed=c.trafficSpeed
	personality=city.personality()
	horn=AudioStreamPlayer3D.new()
	v.add_child(horn)
	horn.stream=g.horn.stream
	horn.max_distance=c.voiceRange

func honk():
	horns+=1
	if DisplayServer.get_name()!="headless":horn.play()

func sensor():
	var size=g.Actors.size_of(v)
	var closest=c.sensor+speed*speed/(2*c.brake)
	var found=null
	for other in [g.player]+g.fleet:
		if other==v or not other.visible:continue
		var local=v.to_local(other.position)
		var half=Vector2(.38,.38)
		if other!=g.player:
			var extent=g.Actors.size_of(other)
			half=Vector2(absf(other.basis.x.x)*extent.x+absf(other.basis.z.x)*extent.y,absf(other.basis.x.z)*extent.x+absf(other.basis.z.z)*extent.y)
		var gap=-local.z-size.y-half.y
		if -local.z>0 and gap<closest and absf(local.x)<size.x+half.x+.18:
			found=other
			closest=gap
	return found

func tick(dt):
	if g.parked.has(v) or not v.visible:return
	var damage=bus.damage[v]
	if damage.hp<=0:return
	panic=maxf(0,panic-dt)
	var obstacle=sensor()
	var target=c.trafficSpeed
	if panic>0:
		state="PANIC_DRIVE"
		target*=2
		if obstacle and obstacle!=g.player:target=0
	elif obstacle:
		state="BLOCKED"
		target=0
		if blocked==0:
			bus.VehicleBlocked.emit({"vehicle":v,"obstacle":obstacle})
			next_horn=0 if obstacle==g.player else c.honkPeriod
			if obstacle==g.player:bus.barks.say(v,"traffic_honk_warn")
		blocked+=dt
		if blocked>=next_horn or (blocked>=c.honkEscalation and blocked-dt<c.honkEscalation):
			honk()
			next_horn=blocked+(c.doubleHonk if blocked>=c.honkEscalation else c.honkPeriod)
		if blocked>=c.rageDelay and obstacle==g.player:
			if personality=="AGGRESSIVE":
				bus.hijack.eject(v,true)
				return
			offset=signf(lane-roundf(lane/52)*52)*-c.swerving
			state="SWERVE"
	else:
		blocked=0
		state="CRUISE"
		if absf(g.pos.z-v.position.z)>g.Actors.size_of(v).y+c.sensor:offset=0
	speed=move_toward(speed,target,dt*c.brake)
	var next=v.position-v.basis.z*speed*dt
	next.x=move_toward(next.x,lane+offset,dt*c.trafficSpeed*.4)
	if absf(next.z)>c.roadEnd:
		v.hide()
		speed=0
		panic=0
		blocked=0
		offset=0
		return
	for other in g.fleet:
		if other==v or not other.visible:continue
		var extent=g.Actors.size_of(other)+g.Actors.size_of(v)
		if absf(next.x-other.position.x)<extent.x and absf(next.z-other.position.z)<extent.y:
			speed=0
			return
	v.position=next
	bus.dodge(v,speed)
	if v.has_node("Body"):
		for wheel in ["FrontLeft","FrontRight","RearLeft","RearRight"]:
			v.get_node(wheel).rotate_x(-speed*dt/.322)

extends Node3D

const Kit=preload("res://kit.gd")
const MODEL="res://vehicles/patrol.glb"
var bus
var g
var officer
var seat
var lamps=[]
var wheels=[]
var speaker=AudioStreamPlayer3D.new()
var clock=0.0
var speed=0.0
var occupied=false
var active=false
var corner
var approach

func setup(city):
	bus=city
	g=city.g
	g.add_child(self)
	hide()
	add_child(speaker)

var warming=false

func prefetch():
	if not bus.simulate_npcs or seat or warming:return
	warming=true
	for path in [MODEL,"res://crowd/officer.glb"]:ResourceLoader.load_threaded_request(path)

func finish_prefetch():
	if not warming:return
	if ResourceLoader.load_threaded_get_status(MODEL)==ResourceLoader.THREAD_LOAD_IN_PROGRESS:return
	if ResourceLoader.load_threaded_get_status("res://crowd/officer.glb")==ResourceLoader.THREAD_LOAD_IN_PROGRESS:return
	ensure_loaded()

func ensure_loaded():
	if has_node("Body"):return
	var model=ResourceLoader.load_threaded_get(MODEL) if warming else load(MODEL)
	var _uniform=ResourceLoader.load_threaded_get("res://crowd/officer.glb") if warming else null
	warming=false
	var body=model.instantiate()
	body.name="Body"
	add_child(body)
	if bus.simulate_npcs:
		seat=g.Actors.driver(self,g.Actors.OFFICER)
		seat.position+=Vector3(0,-.055,-.06)
	g.shade(self,1.02,2.02)
	var k=Kit.new(body)
	k.put(0,1.533,.15,1.11,.052,.244,"172037")
	k.put(0,1.61,.15,.26,.116,.205,"30313c")
	for i in 4:k.put(0,1.58+i*.019,.256,.21,.008,.01,"151820")
	for side in [-1,1]:
		k.put(.39*side,1.50,.15,.095,.09,.15,"191d27")
		var stripe=Kit.new(body)
		stripe.node.name="LeftStripe" if side<0 else "RightStripe"
		stripe.put(.868*side,.78,.21,.023,.095,1.82,"162d55")
		stripe.put(.869*side,.708,.21,.023,.033,1.82,"ca2335")
		stripe.sign_at(.887*side,.583,-.18,"POLICE",.148,"17325a",side*PI/2)
		stripe.sign_at(.885*side,.587,.73,"112",.128,"b02130",side*PI/2)
		stripe.finish()
		lens(body,side)
		for front in [true,false]:
			var rim=Kit.new(self)
			rim.put(0,0,0,.60,.18,.60,"18171d","round",0,0,PI/2)
			rim.put(side*.09,0,0,.415,.015,.415,"606370","round",0,0,PI/2)
			rim.put(side*.10,0,0,.377,.012,.377,"242330","round",0,0,PI/2)
			for j in 5:
				var angle=j*PI/5
				rim.put(side*.11,0,0,.018,.038,.383,"a4adba","box",angle)
			rim.put(side*.126,0,0,.115,.02,.115,"575966","round",0,0,PI/2)
			var wheel=rim.finish()
			wheel.name=("Front" if front else "Rear")+("Left" if side<0 else "Right")
			wheel.position=Vector3(.765*side,.304,-1.197 if front else 1.26)
			wheels.append(wheel)
		g.cycle.beam(body,Vector3(.60*side,.71,-1.93),19,24,.055*side)
	for side in [-1,1]:
		var trim=Kit.new(body)
		trim.node.name="RearTrim" if side>0 else "FrontTrim"
		var a=0 if side==1 else PI
		var y=.84 if side==1 else .52
		trim.put(0,y,side*1.99,.54,.163,.063,"192743")
		trim.sign_at(0,y,side*2.026,"POLICE",.107,"ffffff",a)
		trim.finish()
	k.finish()
	speaker.position.y=1.62
	speaker.unit_size=8
	speaker.volume_db=-9
	speaker.max_distance=85
	speaker.stream=siren()
	g.fleet.append(self)
	g.combat.world.vehicles([self])
	bus.damage[self]=preload("res://sandbox/vehicle_damage_system.gd").new(bus,self,"patrol")
	hide()

func lens(body,side):
	var color=Color("ee0010" if side<0 else "002afa")
	var light=OmniLight3D.new()
	body.add_child(light)
	light.position=Vector3(side*.349,1.62,.15)
	light.omni_range=3.7
	light.light_color=color
	var node=MeshInstance3D.new()
	light.add_child(node)
	node.mesh=BoxMesh.new()
	node.mesh.size=Vector3(.412,.135,.217)
	var mat=StandardMaterial3D.new()
	mat.albedo_color=color
	mat.emission_enabled=true
	mat.emission=color
	node.material_override=mat
	lamps.append(light)

func siren():
	var clip=AudioStreamWAV.new()
	clip.format=AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate=22050
	clip.loop_mode=AudioStreamWAV.LOOP_FORWARD
	clip.loop_end=44100
	var samples=PackedByteArray()
	samples.resize(clip.loop_end*2)
	for i in clip.loop_end:
		var t=i/22050.0
		var wave=TAU*850*t-450*sin(PI*t)
		samples.encode_s16(i*2,int(10500*(sin(wave)+.18*sin(2*wave))))
	clip.data=samples
	return clip

func flash():
	if not seat:return
	for i in 2:
		var on=active and int(clock*8)%2==i
		lamps[i].light_energy=3.2 if on else 0
		lamps[i].get_child(0).material_override.emission_energy_multiplier=2.4 if on else .04

func dispatch(unit):
	if not bus.simulate_npcs:return
	ensure_loaded()
	if g.driving and g.car==self:return
	if not g.driving and g.car==self:g.select_vehicle(g.fleet[0])
	var road=bus.heat.last_seen
	var x=0. if absf(road.x)<60 else (-118. if road.x<0 else 118.)
	var z=108.
	for street in [-180.,-90.,0.,108.,200.]:
		if absf(street-road.z)<absf(z-road.z):z=street
	var along_z=absf(road.x-x)<absf(road.z-z)
	var axis=Vector3.BACK if along_z else Vector3.RIGHT
	corner=null
	for option in 4:
		var sign_dir=1 if option%2 else -1
		var point=road+axis*sign_dir*(bus.cfg.minSpawnRadius+2)
		if along_z:point.x=x+sign_dir*2.4
		else:point.z=z-sign_dir*2.4
		var travel=axis
		var bend=null
		if option>=2:
			travel=axis.cross(Vector3.UP)
			bend=Vector3(x,0,z)
			approach=axis*signf((road-bend).dot(axis))
			bend+=Vector3(-approach.z,0,approach.x)*2.4
			point=bend+travel*sign_dir*49
		if not bus.population.ring(point) or not g.clear_at(point,2.1):continue
		var clear=true
		for v in g.fleet:
			if v!=self and v.visible and v.position.distance_to(point)<5:clear=false
		if not clear:continue
		position=point
		corner=bend
		rotation.y=atan2(travel.x*sign_dir,travel.z*sign_dir)
		bus.damage[self].reset()
		g.parked[self]=true
		officer=unit
		bus.population.hide_actor(unit)
		unit.position=position
		seat.show()
		show()
		active=true
		occupied=true
		speed=0
		flash()
		if DisplayServer.get_name()!="headless":speaker.play()
		return

func dismount():
	if not occupied:return
	occupied=false
	bus.impacts.stops.erase(self)
	seat.hide()
	speed=0
	var door=position+basis.x*1.55
	if not g.clear_at(door,.3):door=position-basis.x*1.55
	bus.population.wake(officer,door)

func silence():
	active=false
	speaker.stop()
	flash()

func recall():
	silence()
	occupied=false
	if not g.driving or g.car!=self:
		hide()
		g.parked.erase(self)

func tick(dt):
	if not active:return
	clock+=dt
	flash()
	var damage=bus.damage[self]
	if damage.hp<=0 or damage.engine_dead:
		dismount()
		silence()
	if not occupied:return
	if bus.impacts.braking(self,self,dt):return
	if not damage.drive_enabled():
		speed=0
		return
	if corner!=null and position.distance_to(corner)<1:
		corner=null
		rotation.y=atan2(-approach.x,-approach.z)
	var gap=to_local(bus.heat.last_seen if corner==null else corner)
	if corner==null and (-gap.z<6 or absf(gap.x)>12):
		dismount()
		return
	speed=move_toward(speed,minf(clampf(-gap.z,5,16),bus.impacts.top_speed()*damage.speed_factor),dt*7)
	var next=position-basis.z*speed*dt
	for v in g.fleet:
		if v==self or not v.visible:continue
		var offset=to_local(v.position)
		if absf(offset.x)<2.1 and offset.z<0 and offset.z> -5.2:
			dismount()
			return
	var hit=g.vehicle_contact(self,next,rotation.y,true)
	if hit:
		bus.crash(self,-basis.z*speed,hit)
		dismount()
		return
	var before=transform
	position=next
	bus.impacts.sweep(self,before,dt)
	for wheel in wheels:wheel.rotate_x(-speed*dt/.30)
	officer.position=position
	bus.dodge(self,speed)


func _exit_tree():
	if warming:
		for path in [MODEL,"res://crowd/officer.glb"]:ResourceLoader.load_threaded_get(path)
		warming=false

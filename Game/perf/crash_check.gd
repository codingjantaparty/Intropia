extends "res://main.gd"

func _ready():
	super._ready()
	test=true
	call_deferred("checks")

func checks():
	toggle_vehicle()
	assert(driving)
	var other=traffic[6]
	var auto=traffic[0]
	for v in traffic:v.hide()
	other.show()
	auto.show()
	parked[other]=true
	parked[auto]=true
	city.population.patrol.ensure_loaded()
	var a=city.damage[car]
	var b=city.damage[other]
	var nearby=city.damage[auto]
	assert(a.hp==300 and b.hp==300 and nearby.hp==200 and city.damage[city.population.patrol].hp==350)
	other.position=pos+Vector3.FORWARD*4.39
	auto.position=pos+Vector3(2.2,0,-2.3)
	var contact=vehicle_contact(car,pos+Vector3.FORWARD*.2,0)
	assert(contact.other==other)
	city.crash(car,Vector3.FORWARD*2,contact)
	assert(a.hp==300 and b.hp==300)
	elapsed+=1
	# Enter at exactly 24 m/s after throttle, even with the higher speed limit.
	speed=24-9.0/60
	move_car(1.0/60,1,0,false)
	assert(speed<0 and a.hp==247 and b.hp==247 and nearby.hp==200)
	for i in 300:
		elapsed+=1.0/60
		city.crash(car,Vector3.FORWARD*24,contact)
	assert(a.hp==247 and b.hp==247 and nearby.hp==200)
	print("PASS parking bump, 24 m/s hit, nearby car excluded and five seconds of sustained contact")
	elapsed+=1
	parked.erase(other)
	city.traffic[other].speed=20
	city.crash(car,Vector3.FORWARD*21,contact)
	assert(a.hp==247 and b.hp==247)
	other.rotation.y=PI
	elapsed+=1
	city.crash(car,Vector3.FORWARD*24,contact)
	assert(a.hp==187 and b.hp==187 and a.tier==1)
	for i in 4:
		elapsed+=1
		city.crash(car,Vector3.FORWARD*24,contact)
	for d in [a,b]:
		d.tick(city.cfg.fireExplosionDelaySec+10)
		assert(d.hp==0 and d.stalled and not d.wreck and d.fire==0 and d.smoke.emitting)
	speed=0
	move_car(.1,1,0,false)
	assert(speed==0)
	print("PASS relative speed, 20% limit, repeated heavy impacts stall with smoke and no explosion")
	reset()
	toggle_vehicle()
	for v in traffic:v.hide()
	auto.show()
	auto.position=pos+Vector3.FORWARD*3.65
	parked[auto]=true
	toggle_vehicle()
	a.coast=Vector3.FORWARD*24
	city.body.tick(1.0/60)
	assert(a.coast==Vector3.ZERO and a.hp==247 and nearby.hp==160)
	print("PASS coasting vehicle, auto durability and reset")
	reset()
	toggle_vehicle()
	for v in traffic:v.hide()
	other.show()
	parked[other]=true
	other.position=pos+Vector3.FORWARD*4.39
	speed=city.impacts.top_speed()
	move_car(1.0/60,1,0,false)
	assert(speed<0 and a.hp==240 and b.hp==240 and not a.wreck and not b.wreck)
	print("PASS 120 km/h vehicle collision still caps loss at 20 percent")
	get_tree().quit()


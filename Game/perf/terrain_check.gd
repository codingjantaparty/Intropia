extends SceneTree
# godot --headless --path Game --script res://perf/terrain_check.gd
const L=preload("res://island/layout.gd")
const T=preload("res://island/terrain.gd")
const Vehicle=preload("res://sandbox/physics_vehicle.gd")

func _initialize():
	run.call_deferred()

func run():
	var game=preload("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	await physics_frame
	await physics_frame
	for road in L.ROADS:
		var side=(road[1]-road[0]).normalized().orthogonal()
		for i in 101:
			var center=road[0].lerp(road[1],i*.01)
			for offset in [-road[2],0.,road[2]]:
				assert(absf(T.height(center+side*offset))<.01,"Uneven avenue at "+str(center))
	for seat in game.hangouts.seats:
		if seat==null:continue # Reserved slots for buildable plots.
		var p=Vector2(seat.pos.x,seat.pos.z)
		if (p.x< -15. and p.y< -40.) or L.Nova.SITE.has_point(p) or seat.get("cafe",false):
			var gap=absf(seat.pos.y-game.combat.floor_y(seat.pos))
			assert(gap<.05,"Ungrounded seat at "+str(p)+" gap="+str(gap))
		else:
			assert(absf(T.height(p))<.01,"Raised seat base at "+str(p))
	var trail_min=INF
	var trail_max=-INF
	var max_grade=0.
	for trail in game.district.builder.park.plan.trails:
		var pts:PackedVector2Array=trail[0]
		for i in pts.size():
			var h=T.height(pts[i])
			trail_min=minf(trail_min,h)
			trail_max=maxf(trail_max,h)
			if i>0:
				var d=pts[i-1].distance_to(pts[i])
				if d>.1:max_grade=maxf(max_grade,absf(h-T.height(pts[i-1]))/d)
	assert(trail_max-trail_min>1.5 and max_grade<.40,"Park trail slope out of range: %.2f..%.2f grade=%.3f"%[trail_min,trail_max,max_grade])
	print("PASS flat road lanes, graded park trails (%.2f..%.2f m, max grade %.3f) and grounded seat bases"%[trail_min,trail_max,max_grade])
	# Sample triangle interiors, not just vertices. A flipped diagonal in
	# either system can make wheel contacts disagree with the walking height.
	var space=root.world_3d.direct_space_state
	var samples=0
	var max_error=0.
	var peak=0.
	for z in range(-268,265,2):
		for x in range(-276,270,2):
			var p=Vector2(x+.86,z+1.12)
			var h=T.height(p)
			if h<.005:continue
			var pos=Vector3(p.x,0.,p.y)
			assert(is_equal_approx(game.combat.floor_y(pos),h))
			var ray=PhysicsRayQueryParameters3D.create(pos+Vector3.UP*8.,pos+Vector3.DOWN,Vehicle.ROAD)
			var hit=space.intersect_ray(ray)
			assert(hit,"Missing ground at "+str(p))
			max_error=maxf(max_error,absf(hit.position.y-h))
			peak=maxf(peak,h)
			samples+=1
	assert(max_error<.005 and samples>500 and peak>1.)
	for z in [274.5,280.,295.,317.]:
		var p=Vector3(212,0,z)
		var hit=space.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP,p+Vector3.DOWN,Vehicle.ROAD))
		assert(absf(hit.position.y-L.DOCK_HEIGHT)<.005 and game.combat.floor_y(p)==L.DOCK_HEIGHT)
	print("PASS dock, ",samples," graded samples, max walking vs wheel height difference ",max_error," m")
	# The former ocean drag band cut through the walkable dry sand.
	for z in range(270,300):
		var p=Vector2(175,z)
		if L.island_sdf(p)<0.:
			assert(L.water_depth(p)==0. and absf(T.height(p))<.005)
		elif L.island_sdf(p)>8.:
			assert(T.height(p)<L.WATER_Y and L.water_depth(p)>0.)
	# Exercise the animated door sequence on an incline, including the
	# handoff between ground-relative walking and world-space boarding.
	var spot=Vector3(196,0,150)
	spot.y=game.combat.floor_y(spot)
	assert(spot.y>.4)
	game.car.teleport(Transform3D(Basis.IDENTITY,spot))
	game.pos=spot.slide(Vector3.UP)+Vector3.RIGHT*1.8
	game.ground=game.combat.floor_y(game.pos)
	game.player.position=game.pos+Vector3.UP*game.ground
	var entered=game.car_entry.start_enter(game,game.car)
	assert(entered)
	for i in 600:
		if not game.car_entry.active:break
		game.car_entry.update(game,1./60.)
	assert(game.driving)
	var exited=game.car_entry.start_exit(game)
	assert(exited)
	for i in 240:
		if not game.car_entry.active:break
		game.car_entry.update(game,1./60.)
	assert(not game.car_entry.active and not game.driving)
	assert(absf(game.player.position.y-game.combat.floor_y(game.pos))<.005)
	print("PASS beach dry line and boarding and leaving a car on a slope")
	game.queue_free()
	for i in 4:await process_frame
	quit()

extends SceneTree
# godot --headless --path Game --script res://perf/rest_check.gd
const Rest=preload("res://rest.gd")
const Hero=preload("res://hero.gd")
const Motion=preload("res://motion.gd")
var game

func _initialize():
	run.call_deferred()

func press(key):
	var e=InputEventKey.new()
	e.keycode=key
	e.pressed=true
	game._input(e)

func place(point):
	game.ground=game.combat.floor_y(point)
	game.pos=point.slide(Vector3.UP)
	game.player.position=game.pos+Vector3.UP*game.ground
	game.player.rotation=Vector3.ZERO
	game.player.pose(game.solo_idle,0)

func settle():
	game.solo_action.start=Time.get_ticks_msec()-3000
	if game.solo_action.has("lie"):game.solo_action.lie=Time.get_ticks_msec()-1500
	game.update_solo_emote(.016)

func stand(key):
	press(key)
	assert(game.solo_action.end>0)
	game.solo_action.end=Time.get_ticks_msec()-1
	game.update_solo_emote(.016)
	assert(not game.solo_action and game.player.position.is_equal_approx(game.pos+Vector3.UP*game.ground))

# Teleporting the fixture between floors must also reset its step-height reference.
func walkable(point):
	var previous=game.ground
	game.ground=game.combat.floor_y(point)
	var result=game.free_walk(point)
	game.ground=previous
	return result

func reachable(index):
	var seat=game.hangouts.seats[index]
	for radius in [.68,.90,1.22,1.54,1.85]:
		for step in 30:
			var point=seat.pos+Vector3.FORWARD.rotated(Vector3.UP,seat.yaw+TAU*step/30)*radius
			if walkable(point) and game.hangouts.nearest(point)==index:return true
	return false

func run():
	game=preload("res://main.tscn").instantiate()
	root.add_child(game)
	game.process_mode=Node.PROCESS_MODE_DISABLED
	await process_frame
	var counts={}
	var places=game.hangouts
	for index in places.seats.size():
		var seat=places.seats[index]
		if not seat:continue
		counts[seat.label]=counts.get(seat.label,0)+1
		assert(reachable(index),"Unreachable %s at %s"%[seat.label,seat.pos])
	for label in ["Chair","Bench","Picnic bench","Lounger","Bar stool","Booth"]:
		assert(counts.has(label))
	print("PASS reachable island seating ",counts)
	var builder=game.district.builder
	builder.claim_plot(1)
	var first=places.seats[places.plot_base+6].pos
	builder.cycle_house_style(1)
	assert(places.seats[places.plot_base+6].pos==first and places.seats.count(null)==12)
	place(Vector3(0,0,22))
	press(KEY_C)
	assert(not game.solo_action)
	press(KEY_L)
	assert(Rest.active(game.solo_action))
	settle()
	assert(game.player.pelvis.position.y<-.75)
	press(KEY_L)
	settle()
	assert(game.player.pelvis.rotation.z< -1.4)
	stand(KEY_L)
	press(KEY_L)
	settle()
	stand(KEY_E)
	press(KEY_L)
	settle()
	stand(KEY_W)
	place(Vector3(-196,0,212))
	press(KEY_L)
	assert(not game.solo_action)
	print("PASS ground sit, recline, rise, water and out-of-range checks")
	var cases=counts.keys()
	cases.append("Gallery booth")
	for label in cases:
		var found=false
		var kind="Booth" if label=="Gallery booth" else label
		for seat in places.seats:
			if not seat or seat.label!=kind:continue
			if kind=="Booth" and (seat.pos.y>6.)!=(label=="Gallery booth"):continue
			for i in 16:
				var p=seat.pos+Vector3(.92,0,0).rotated(Vector3.UP,TAU*i/16)
				if not walkable(p):continue
				var idx=places.nearest(p)
				if idx<0 or places.seats[idx].label!=kind:continue
				place(p)
				press(KEY_C)
				assert(game.solo_action.kind=="seat" and game.solo_action.index==idx)
				settle()
				var chosen=places.seats[idx]
				var slide_dist=game.player.position.distance_to(chosen.pos)
				assert(slide_dist<(.6 if game.Rest.table_seat(chosen) else .005))
				assert(absf(angle_difference(game.player.rotation.y,chosen.yaw))<.001)
				game.rest_focus=1.
				game.yaw=chosen.yaw+PI-.68
				game.orbit=0.
				game.camera_update(0)
				assert(game.cam.position.distance_to(game.player.position)>1.5,label+" camera too close")
				stand(KEY_C)
				if chosen.has("chair_node") and is_instance_valid(chosen.chair_node):
					assert(chosen.chair_node.position.distance_to(chosen.chair_rest)<.005,"Chair did not return to rest")
				assert(absf(game.ground-chosen.pos.y)<.15,"Stood up on wrong level")
				found=true
				break
			if found:break
		assert(found,"No reachable "+label)
	print("PASS C sits and stands on each furniture type and both club levels")
	for character in Hero.MODELS.size():
		var h=Hero.new(character)
		root.add_child(h)
		var a={"kind":"emote","index":5,"start":0,"lie":1250,"end":0,"pos":Vector3.ZERO,"yaw":0.0}
		var idle=Motion.new()
		check_supported_sit(h,idle)
		var prev={}
		for ms in range(0,2450,16):
			h.pose(idle,.016)
			Rest.animate(h,a,ms,null)
			for key in ["Head","LeftFoot","RightFoot","LeftHand","RightHand","LeftLeg","RightLeg"]:
				var b=h.skel.get_bone_global_pose(h.bone_ids[key])
				var p=h.skel_to_hero_basis*b.origin*h.skel_scale
				var rotation=b.basis.orthonormalized().get_rotation_quaternion()
				assert(rotation.angle_to(prev.get(key,rotation))<.34,"%s snaps at %d"%[key,ms])
				prev[key]=rotation
				assert(b.is_finite() and p.y>-.01,"%s below ground at %d"%[key,ms])
		assert(h.pelvis.rotation.z< -1.4)
		h.free()
	print("PASS all skinned rigs across all ground transition frames")
	game.queue_free()
	await process_frame
	quit()

func check_supported_sit(h,idle):
	var a={"kind":"emote","index":5,"start":0,"end":0}
	var hands={}
	for ms in range(1250,10250,100):
		h.pose(idle,.1)
		Rest.animate(h,a,ms,null)
		# Check the actual skinning bones through several breaths and head turns.
		var lower=bone_point(h,"Spine")-bone_point(h,"Hips")
		var upper=bone_point(h,"Spine2")-bone_point(h,"Spine1")
		assert(lower.angle_to(upper)<deg_to_rad(10.),"Excessive arch in ground sit")
		for key in ["LeftHand","RightHand"]:
			var p=bone_point(h,key)
			if not hands.has(key):hands[key]=p
			assert(p.y<.065 and p.distance_to(hands[key])<.002,"Support hand lifted or slid")

func bone_point(h,key):
	var bone=h.skel.get_bone_global_pose(h.bone_ids[key])
	return h.skel_to_hero_basis*bone.origin*h.skel_scale

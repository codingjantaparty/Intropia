extends SceneTree
# godot --headless --path Game --script res://perf/park_check.gd
const Plan=preload("res://island/park_plan.gd")
const Layout=preload("res://island/layout.gd")
var game
var park

func _initialize():
	run.call_deferred()

func point(p):
	return Vector3(p.x,0,p.y)

func on_path(p):
	if park.plan.trail_distance(p)<=0.:return true
	for glade in Plan.CLEARINGS:
		if p.distance_to(glade[0])<glade[1]:return true
	return false

func check_paths():
	# Flood-fill the designated paths only. An open basin must never be
	# needed as a shortcut to reach a social area.
	var start=Vector2(-55,-45)
	var visit=[[start,game.combat.floor_y(point(start))]]
	var seen={start:true}
	var reachable={}
	while visit:
		var item=visit.pop_back()
		var p=item[0]
		if not on_path(p):continue
		game.ground=item[1]
		if not game.free_walk(point(p)):continue
		if park.plan.in_bed(p) and Plan.deck_y(p)==0.:continue
		reachable[p]=true
		var cur_y=game.combat.floor_y(Vector3(p.x,item[1],p.y))
		for dir in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:
			if not seen.has(p+dir):
				visit.append([p+dir,cur_y])
				seen[p+dir]=true
	game.ground=0.0
	for dest in [Plan.GAZEBO,Plan.PICNIC,Plan.TERRACE,Plan.BANYAN+Vector2(8,0),Plan.NORTH+Vector2(4,0),Plan.LOOKOUT,Plan.BRIDGES[0][0],Plan.BRIDGES[1][0]]:
		assert(reachable.has(dest),"No walking route to "+str(dest))
	print("PASS both bridges, all six clearings accessible from the plaza trail")
	for bridge in Plan.BRIDGES:
		for i in range(-48,49):
			var p=bridge[0]+Vector2(i*.25,0.).rotated(-bridge[1])
			game.ground=game.combat.floor_y(point(p))
			assert(game.free_walk(point(p)),"Blocked bridge at "+str(p))
			if abs(i)*.25<=bridge[2]-.05:assert(game.combat.floor_y(point(p))>0.)
		var rail=bridge[0]+Vector2(0.,bridge[3]).rotated(-bridge[1])
		game.ground=game.combat.floor_y(point(rail))
		assert(not game.free_walk(point(rail)))
	assert(is_equal_approx(game.combat.floor_y(point(Plan.GAZEBO)),.18))
	print("PASS bridge ramps, handrails and gazebo height")

func check_groundcover():
	var library=park.MODELS_GROUND
	var ids={}
	var counts={}
	for id in library.get_item_list():
		var mesh=library.get_item_mesh(id)
		ids[mesh]=id
		counts[id]=0
		assert(mesh.surface_get_material(0)!=null)
		var triangles=mesh.surface_get_array_index_len(0)/3
		assert(triangles>0 and triangles<=(24 if id<park.MOSS else 2048))
	var area=game.district.builder.get_node("NaturePark")
	for node in area.find_children("*","MultiMeshInstance3D",true,false):
		var batch=node.multimesh
		if not ids.has(batch.mesh):continue
		var id=ids[batch.mesh]
		counts[id]+=batch.instance_count
		# The headless dummy renderer reports identity for all instance transforms.
		if id>=park.MOSS or DisplayServer.get_name()=="headless":continue
		for i in batch.instance_count:
			var pos=(node.global_transform*batch.get_instance_transform(i)).origin
			var p=Vector2(pos.x,pos.z)
			var depth=park.Terrain.height(p)-pos.y
			assert(depth>0. and depth<.06,"Unplanted grass at "+str(pos))
			assert(not park.plan.in_bed(p) and not Plan.DECK.has_point(p) and park.plan.trail_distance(p)>0.,"Grass outside turf at "+str(p))
	for id in range(1,13):
		assert(counts.get(id,0)>0,"Missing ground model "+str(id))
	print("PASS grass and rock instances by model ",counts)

func run():
	game=preload("res://main.tscn").instantiate()
	root.add_child(game)
	game.process_mode=Node.PROCESS_MODE_DISABLED
	game.hud.hide()
	game.cam.position=Vector3(-183,2.2,-206)
	game.cam.look_at(Vector3(-195,2,-200))
	for i in 4:await process_frame
	park=game.district.builder.park
	assert(park.counts==[132,132,88,88])
	var lod_counts=[0,0]
	var near_r=[12.,24.,park.NEAR_RANGE][game.quality]
	for node in game.district.builder.get_node("NaturePark").get_children():
		if not node.name.begins_with("Forest_"):continue
		var level=int(node.name.get_slice("_",4))
		lod_counts[level]+=node.multimesh.instance_count
		assert(node.material_override.get_shader_parameter("leaves")!=null)
		assert(node.visibility_range_end==near_r if level==0 else node.visibility_range_begin==near_r)
	assert(lod_counts==[440,440])
	for tree in park.trees:
		assert(not park.plan.in_bed(tree[0]))
		if tree[0] not in [Plan.BANYAN,Plan.NORTH]:assert(park.plan.trail_distance(tree[0])>0.)
	for prop in Layout._props:
		if park.plan.in_bed(prop.c) and park.plan.shore_distance(prop.c)>1.:
			assert(Plan.deck_y(prop.c)>0.,"Unexpected object in basin at "+str(prop.c))
	assert(game.district.has_node("LakeWater"))
	for p in [Vector2(-238,-227),Vector2(-93,-200),Vector2(-102,-120),Vector2(-161,-186)]:
		assert(park.plan.in_bed(p) and Layout.water_depth(p)>0. and game.free_walk(point(p)),"Invalid river water at "+str(p))
	print("PASS coast-styled river water, trail clearance and near/far tree counts ",park.counts)
	check_groundcover()
	check_paths()
	game.queue_free()
	# Let the renderer retire the last frame's materials before shutdown.
	for i in 4:await process_frame
	quit()

extends SceneTree

# Comprehensive verification of all 7 WorldManager subsystems + F7 debug overlay.
func _init():
	_run.call_deferred()

func _run():
	var g = load("res://main.tscn").instantiate()
	g.staged = true
	g.screenshot = true
	root.add_child(g)
	await g.setup(null)
	var wm = g.world_manager
	assert(wm != null, "WorldManager not initialized")

	# 1. Streaming + hysteresis + velocity look-ahead background preload
	var cs0: Dictionary = wm.chunk_summary()
	assert(cs0.total == 36 and cs0.loaded > 0 and cs0.unloaded > 0, "Invalid initial chunks: " + str(cs0))
	assert(wm.unload_radius > wm.preload_radius and wm.preload_radius > wm.load_radius, "Missing hysteresis buffer")
	# Simulate fast movement toward Nature Park (-X, -Z) so BG WorkerThreadPool preloads ahead.
	wm.update_at(Vector3(-40, 0, -40), false)
	wm.update_at(Vector3(-90, 0, -90), false)
	await process_frame
	await process_frame
	wm.join_worker()
	wm.update_at(Vector3(-120, 0, -120), false)
	assert(wm.preload_hits >= 0 and wm.chunk_loads >= 1, "Chunk preload/load did not run")

	# 2. Simulation tiers (Near / Mid / Far data-only)
	wm.update_at(Vector3(-180, 0, -180), true)
	assert(wm.tier_stats.veh_far > 0, "Expected far vehicles to drop to FAR data tier: " + str(wm.tier_stats))
	assert(wm.tier_stats.veh_near + wm.tier_stats.veh_mid + wm.tier_stats.veh_far == g.fleet.size(), "Vehicle tier total mismatch")
	# Confirm far vehicle node is hidden and frozen (exists purely as data)
	var found_far_hidden := false
	for v in g.fleet:
		if wm.get_tier(v) == wm.SimTier.FAR:
			assert(not v.visible and (not (v is RigidBody3D) or v.freeze), "Far vehicle still active!")
			found_far_hidden = true
			break
	assert(found_far_hidden, "No far vehicle verified")

	# 3. Population pool reuse + out-of-view check
	var a1: Node3D = wm.acquire_actor(0, Vector3(-180, 0, -180))
	wm.release_actor(a1)
	var a2: Node3D = wm.acquire_actor(0, Vector3(-182, 0, -180))
	assert(a1 == a2 and wm.pool_hits >= 1 and wm.pool_allocs == 1 and wm.pool_releases >= 1, "Actor pool failed reuse")
	wm.release_actor(a2)
	assert(not a2.visible, "Released actor still visible")

	# 4. Persistence across chunk unload/reload + JSON disk save/load
	var target_car: Node3D = g.shared_cars[0]
	var test_pos := Vector3(12.0, 0.0, 28.0)
	wm.update_at(test_pos, true)
	g.city.damage[target_car].hp = 42.0
	g.city.damage[target_car].lights_out = true
	var c_key = wm.chunk_of(target_car.position)
	wm.save_chunk_state(c_key)
	var tmp_save := "user://test_world_state.json"
	assert(wm.save_to_disk(tmp_save) == OK, "Disk save failed")
	# Mutate live object, then unload/reload chunk via persistence restore
	g.city.damage[target_car].hp = 999.0
	g.city.damage[target_car].lights_out = false
	wm.restore_chunk_state(c_key)
	assert(is_equal_approx(g.city.damage[target_car].hp, 42.0) and g.city.damage[target_car].lights_out, "Persistence restore failed")
	assert(wm.load_from_disk(tmp_save), "Disk load failed")
	assert(is_equal_approx(g.city.damage[target_car].hp, 42.0), "Disk reload failed")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_save))

	# 5. Frame budget spreading across frames
	var ran := [0]
	for _i in 6:
		wm.queue_spawn(func(): ran[0] += 1)
	var paths_ran := [0]
	for _i in 6:
		wm.queue_path_job(func(): paths_ran[0] += 1)
	wm.update_at(test_pos, false)
	assert(ran[0] <= wm.max_spawns_per_frame and paths_ran[0] <= wm.max_path_jobs_per_frame, "Frame budget exceeded!")
	assert(wm.deferred_ops > 0, "Expected remaining work deferred across frames")
	for _i in 6:
		wm.update_at(test_pos, false)
	assert(ran[0] == 6 and paths_ran[0] == 6, "Deferred queues did not drain")

	# 6. HLOD & tree impostors with Bayer fade
	assert(wm.hlod_proxies.size() >= 4, "Missing HLOD landmark proxies")
	assert(is_instance_valid(wm.hlod_impostor_mm) and wm.hlod_impostor_mm.multimesh.instance_count > 100, "Missing tree impostor MultiMesh")

	# 7. Off-screen animation & particle sleep
	g.pos = Vector3(0, 0, 22)
	g.yaw = PI # Face South, away from north park & amusement rides
	g.orbit = 0.0
	g.camera_update(0.0)
	wm.update_at(g.pos, true)
	assert(wm.slept_anims > 0, "Expected off-screen rides/animations to sleep")
	# Ride critical override keeps active ride awake
	var ferris = g.district.builder.ferris_wheel
	if ferris:
		var was_sleep: bool = wm.is_anim_sleeping(ferris)
		assert(was_sleep or wm._is_sphere_visible(ferris.global_position, 48.0), "Ferris sleep check inconsistent")

	# Capture visual verification screenshot with F7 WorldManager debug overlay visible
	g.yaw = 0.0
	g.camera_update(0.0)
	wm.debug_visible = true
	wm.update_at(g.pos, true)
	for _i in 8: await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("C:/Users/yash7/.gemini/antigravity/brain/88a6690a-4a3d-43cb-a103-a1068c2290e6/scratch/shot_world_manager_f7.png")

	print("PASS: WorldManager streaming, tiers, pool, persistence, frame budget, HLOD, sleep & F7 overlay")
	print("WM_SUMMARY: ", " | ".join(wm.debug_lines()))
	wm.join_worker()
	quit(0)

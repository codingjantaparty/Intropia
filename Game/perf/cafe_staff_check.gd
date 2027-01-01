extends SceneTree
# Run: godot --headless --path Game --script res://perf/cafe_staff_check.gd
const Cafe = preload("res://island/cafe/cafe.gd")
const OrderMgr = preload("res://island/cafe/cafe_order_manager.gd")

var game
var served_log: Array = []
var dispatched_log: Array = []
var cancelled_log: Array = []
var crime_count: int = 0

func _initialize() -> void:
	run.call_deferred()

func _on_served(order: Dictionary, waiter_id: String) -> void:
	served_log.append([int(order.id), waiter_id])

func _on_dispatched(order: Dictionary, waiter_id: String) -> void:
	dispatched_log.append([int(order.id), waiter_id])

func _on_cancelled(order: Dictionary, waiter_id: String, reason: String) -> void:
	cancelled_log.append([int(order.id), waiter_id, reason])

func _on_crime(_ev) -> void:
	crime_count += 1

func _is_non_combatant_check(cs) -> void:
	for s in cs.staff:
		var sid: int = s.get_instance_id()
		var bid: int = s.body.get_instance_id()
		assert(s.is_in_group("cafe_staff"))
		assert(s.get_meta("non_combatant", false) == true)
		assert(s.get_meta("invulnerable", false) == true)
		assert(not game.people.has(s))
		assert(not game.combat.targets.has(s))
		assert(not game.combat.world.hurtboxes.has(sid))
		assert(not game.combat.world.hurtboxes.has(bid))
		assert(not game.combat.router.brains.has(sid))
		assert(not game.combat.router.brains.has(bid))
		assert(not game.city.pedestrians.has(s))
		# clear_at() must NOT treat cafe staff as hard combat walls (no bat bounce/self-damage).
		var wp: Vector3 = Cafe.FRAME * s.position
		assert(game.clear_at(wp, 0.34, true), "clear_at wrongly blocked by staff " + s.staff_id)
		# free_walk() MUST block the player from walking through cafe staff.
		game.pos = wp + Cafe.FRAME.basis.z * 0.85
		game.ground = Cafe.FLOOR
		assert(not game.free_walk(wp), "free_walk allowed player through staff " + s.staff_id)
		# Verify capsule collider sits on isolated non-combat layer 20 (1 << 19).
		assert(s.body.collision_layer == (1 << 19))
		assert(s.body.collision_mask == 0)
	print("PASS non-combatant registration, clear_at exemption, and player blocking")

func _check_attacks_immune(cs) -> void:
	crime_count = 0
	var heat_before: int = game.city.heat.level
	var player_hp_before: float = game.health
	var start_states: Dictionary = {}
	for wid in cs.orders.waiter_ids:
		start_states[wid] = cs.orders.get_state(wid)

	# Test fist sweep, baseball bat sweep, and thrown-bat trajectory directly through all 3 staff!
	for s in cs.staff:
		var wp: Vector3 = Cafe.FRAME * s.position
		var p_front: Vector3 = wp + Cafe.FRAME.basis.z * 0.65
		var p_back: Vector3 = wp - Cafe.FRAME.basis.z * 0.65
		var chest_a := Vector3(p_front.x, Cafe.FLOOR + 1.15, p_front.z)
		var chest_b := Vector3(p_back.x, Cafe.FLOOR + 1.15, p_back.z)
		# 1. CombatWorld segment trace (used by fists, bat swing, and melee controller)
		var trace_hits: Array = game.combat.world.trace(game.player, chest_a, chest_b, 0.25)
		assert(trace_hits.is_empty(), "combat.world.trace hit staff " + s.staff_id + ": " + str(trace_hits))
		# 2. Combat.body_at (used by thrown bat / direct hit checks)
		var body_hit = game.combat.body_at(Vector3(wp.x, Cafe.FLOOR + 1.15, wp.z), 0.35)
		assert(body_hit == null, "combat.body_at hit staff " + s.staff_id)
		# 3. Actual player fist jab & baseball bat swing directly in front of the NPC
		game.combat.slots[0] = "Baseball bat"
		for use_bat in [false, true]:
			game.combat.choose(0 if use_bat else -1)
			game.pos = Vector3(p_front.x, 0.0, p_front.z)
			game.ground = Cafe.FLOOR
			game.yaw = Cafe.YAW
			game.player.position = Vector3(p_front.x, Cafe.FLOOR, p_front.z)
			game.player.rotation.y = Cafe.YAW
			game.combat.aim_point = chest_b
			game.combat.begin("swing" if use_bat else "jab")
			for _f in 18:
				game.combat.tick(1.0 / 60.0)
				cs.tick(1.0 / 60.0, game)
			game.combat.cancel()
		# 4. Simulate thrown bat flight straight through the NPC chest
		var threw_hits: Array = game.combat.world.trace(
			game.player,
			chest_a + Vector3(0, 0.1, 0),
			chest_b + Vector3(0, 0.1, 0),
			0.18
		)
		assert(threw_hits.is_empty(), "Thrown bat trace hit staff " + s.staff_id + ": " + str(threw_hits))
		assert(game.combat.router.last_target == null, "Router locked onto cafe staff " + s.staff_id)

	assert(crime_count == 0, "Crime event fired while attacking cafe staff!")
	assert(game.city.heat.level == heat_before, "Heat increased while attacking cafe staff!")
	assert(is_equal_approx(game.health, player_hp_before), "Player took self-damage hitting cafe staff!")
	for wid in cs.orders.waiter_ids:
		assert(cs.orders.get_state(wid) == start_states[wid], "Waiter state interrupted by player attack!")
	print("PASS zero hits, zero damage, zero crime/Heat, zero interruption across fists/bat/thrown traces")

func _step_until(cs, pred: Callable, max_sec: float, label: String) -> void:
	var dt: float = 1.0 / 30.0
	var steps: int = int(ceil(max_sec / dt))
	for i in steps:
		cs.tick(dt, game)
		# Check waiters never clip counter or back wall cabinet while moving.
		for w in [cs.male_waiter, cs.female_waiter]:
			var p: Vector3 = w.position
			var in_counter: bool = absf(p.x) < 5.72 and p.z > -5.63 and p.z < -4.35
			assert(not in_counter, w.staff_id + " clipped into counter at " + str(p) + " during " + label)
			var in_back: bool = absf(p.x) < 5.63 and p.z > -8.58 and p.z < -7.70
			assert(not in_back, w.staff_id + " clipped into back cabinet at " + str(p) + " during " + label)
			if w.staff_id == "female_waiter":
				var d_bar: float = Vector2(p.x - cs.barista.position.x, p.z - cs.barista.position.z).length()
				assert(d_bar > 0.35, "female_waiter overlapped barista at " + str(p) + " dist=" + str(d_bar))
		if pred.call():
			return
	assert(false, "Timed out waiting for: " + label)

func run() -> void:
	game = preload("res://main.tscn").instantiate()
	root.add_child(game)
	game.process_mode = Node.PROCESS_MODE_DISABLED
	await physics_frame
	await physics_frame

	var cs = game.cafe_staff()
	assert(cs != null, "CafeStaffManager missing!")
	assert(cs.staff.size() == 3, "Expected 3 cafe staff")
	cs.orders.order_served.connect(_on_served)
	cs.orders.order_dispatched.connect(_on_dispatched)
	cs.orders.order_cancelled.connect(_on_cancelled)
	game.city.CrimeCommittedEvent.connect(_on_crime)

	# 1. Verify all 3 models loaded with 9-bone Skeleton3D & feet planted on Cafe FLOOR
	for s in cs.staff:
		assert(s.rig != null, "Missing Skeleton3D on " + s.staff_id)
		assert(s.rig.get_bone_count() == 9, "Expected 9 bones on " + s.staff_id + ", got " + str(s.rig.get_bone_count()))
		assert(is_equal_approx(s.position.y, Cafe.FLOOR), s.staff_id + " not on cafe floor y")
		assert(s.model != null, "Missing model on " + s.staff_id)
	assert(cs.male_waiter.position.distance_to(cs.female_waiter.position) > 1.0)
	assert(cs.female_waiter.position.distance_to(cs.barista.position) > 0.85)
	assert(cs.male_waiter.position.distance_to(cs.barista.position) > 1.0)
	print("PASS 3 cafe staff loaded with 9-bone Skeleton3D, distinct behind-counter stations")

	# 2. Verify non-combatant contract, player blocking, and clear_at exemption
	_is_non_combatant_check(cs)

	# 3. Verify Barista counter look-at & order prompt
	var front_world: Vector3 = Cafe.FRAME * Vector3(1.5, Cafe.FLOOR, -3.4)
	game.pos = Vector3(front_world.x, 0.0, front_world.z)
	game.ground = Cafe.FLOOR
	assert(cs.near_counter(game.pos), "near_counter failed directly in front of barista")
	for _i in 20:
		cs.tick(1.0 / 30.0, game)
	# Barista must never leave counter
	assert(cs.barista.position.distance_to(cs.HOME_BARISTA) < 0.01)

	# 4. Verify attack immunity while idle behind counter
	_check_attacks_immune(cs)

	# 5. Verify round-robin dispatch + FIFO queue + full delivery & return-to-counter
	var seat_l: Dictionary = {}
	var seat_r: Dictionary = {}
	for entry in cs._cafe_seats:
		if entry.indoor and entry.local_pos.x < -3.0 and seat_l.is_empty():
			seat_l = entry
		if entry.indoor and entry.local_pos.x > 3.0 and seat_r.is_empty():
			seat_r = entry
	assert(not seat_l.is_empty() and not seat_r.is_empty())

	var o1: Dictionary = cs.orders.place_order("guest_1", int(seat_l.index), seat_l.anchor, seat_l.local_pos, "Espresso", false, "counter")
	var o2: Dictionary = cs.orders.place_order("guest_2", int(seat_r.index), seat_r.anchor, seat_r.local_pos, "Latte", false, "table")
	var o3: Dictionary = cs.orders.place_order("guest_3", int(seat_l.index), seat_l.anchor, seat_l.local_pos, "Cappuccino", false, "counter")
	cs.tick(1.0 / 30.0, game)
	assert(dispatched_log.size() == 2, "Expected 2 dispatched, got " + str(dispatched_log))
	assert(dispatched_log[0][1] == "male_waiter" and dispatched_log[1][1] == "female_waiter", "Expected round-robin male->female: " + str(dispatched_log))
	assert(cs.orders.pending_orders.size() == 1 and int(cs.orders.pending_orders[0].id) == int(o3.id), "Expected order 3 queued in FIFO")

	# Attack immunity while waiters are mid-delivery!
	_check_attacks_immune(cs)

	# Wait for all 3 orders to complete and both waiters to return to IDLE_AT_COUNTER
	_step_until(cs, func() -> bool:
		return served_log.size() == 3 and cs.orders.pending_orders.is_empty() \
			and cs.orders.get_state("male_waiter") == OrderMgr.State.IDLE_AT_COUNTER \
			and cs.orders.get_state("female_waiter") == OrderMgr.State.IDLE_AT_COUNTER
	, 48.0, "3 FIFO orders delivered and both waiters returned idle")
	assert(cs.barista.position.distance_to(cs.HOME_BARISTA) < 0.01, "Barista left counter!")
	print("PASS round-robin dispatch, FIFO queue, counter clearance (zero clipping), serve & return: ", served_log)

	# 6. Verify counter interact_counter() + graceful cancellation when leaving Cafe
	dispatched_log.clear()
	cancelled_log.clear()
	game.pos = Vector3(front_world.x, 0.0, front_world.z)
	game.ground = Cafe.FLOOR
	assert(cs.interact_counter(game, "Flat White"))
	assert(dispatched_log.size() == 1 and (dispatched_log[0][1] == "male_waiter" or dispatched_log[0][1] == "female_waiter"))
	var mid_waiter: String = dispatched_log[0][1]
	# Step a bit into delivery then walk player > 22 m away from Cafe
	for _i in 35:
		cs.tick(1.0 / 30.0, game)
	game.pos = Cafe.FRAME * Vector3(0.0, 0.0, 28.0)
	cs.tick(1.0 / 30.0, game)
	assert(cancelled_log.size() == 1, "Order did not cancel when customer left Cafe!")
	_step_until(cs, func() -> bool:
		return cs.orders.get_state(mid_waiter) == OrderMgr.State.IDLE_AT_COUNTER
	, 24.0, "Waiter returned cleanly after cancellation")
	print("PASS counter interaction & graceful cancellation when leaving Cafe")

	# 7. Verify seated table-service cancellation when standing up mid-delivery
	cancelled_log.clear()
	game.pos = Vector3(seat_r.world_pos.x, 0.0, seat_r.world_pos.z)
	game.ground = seat_r.world_pos.y
	game.player.position = seat_r.world_pos
	game.solo_action = {"kind": "seat", "index": int(seat_r.index), "end": false, "start": Time.get_ticks_msec(), "posture": 0}
	assert(cs.request_table_service(game, int(seat_r.index), "Mocha"))
	for _i in 20:
		cs.tick(1.0 / 30.0, game)
	# Stand up
	game.solo_action = {}
	cs.tick(1.0 / 30.0, game)
	assert(cancelled_log.size() == 1 and cancelled_log[0][2] == "left_seat", "Seated order did not cancel on stand-up: " + str(cancelled_log))
	_step_until(cs, func() -> bool:
		return cs.orders.get_state("male_waiter") == OrderMgr.State.IDLE_AT_COUNTER \
			and cs.orders.get_state("female_waiter") == OrderMgr.State.IDLE_AT_COUNTER
	, 24.0, "Waiter returned after seated cancel")
	print("PASS seated table service cancellation on stand-up")

	# 8. Verify sleep mode when > 54 m away
	game.pos = Vector3(0.0, 0.0, 22.0) # Far from Cafe (-40, 0, 139) -> ~124 m
	cs.tick(1.0 / 30.0, game)
	assert(not cs.is_active(), "CafeStaffManager should sleep when player is > 54 m away")
	print("PASS distance sleep > 54 m")

	game.queue_free()
	for _i in 5:
		await process_frame
	print("CAFE_STAFF_CHECK_OK")
	quit()

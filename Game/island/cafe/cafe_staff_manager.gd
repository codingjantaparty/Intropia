extends Node3D
class_name CafeStaffManager

# Manages the 3 non-combatant Garden Cafe staff NPCs inside GardenCafe's local
# frame (front = +Z, floor = 0.32 m, patio = 0.035 m).
# All 3 staff are deliberately omitted from game.people, combat.targets,
# combat.world.hurtboxes/boxes, combat.router.brains, city.pedestrians, and
# clear_at() so melee, bat, thrown items, witnesses, and Heat never interact.

const OrderMgr = preload("res://island/cafe/cafe_order_manager.gd")
const StaffNpc = preload("res://island/cafe/cafe_staff_npc.gd")

const MODEL_BARISTA = "res://assets/NPCs/Cafe/male_c_cafestaff.glb"
const MODEL_MALE_WAITER = "res://assets/NPCs/Cafe/male_cafestaff.glb"
const MODEL_FEMALE_WAITER = "res://assets/NPCs/Cafe/female_cafestaff.glb"

const FLOOR_Y: float = 0.32
const PATIO_Y: float = 0.035
const SLEEP_DIST: float = 54.0
const CANCEL_DIST: float = 22.0

# Explicit behind-counter stations & clearance waypoints (Cafe local coords).
# Counter spans x in [-5.72, +5.72], z in [-5.63, -4.35]; back cabinet z in [-8.58, -7.70].
const HOME_MALE_WAITER := Vector3(-4.05, FLOOR_Y, -6.35)
const HOME_FEMALE_WAITER := Vector3(0.76, FLOOR_Y, -6.45)
const HOME_BARISTA := Vector3(1.66, FLOOR_Y, -6.22)

const LEFT_EXIT_BACK := Vector3(-6.55, FLOOR_Y, -6.45)
const LEFT_EXIT_FRONT := Vector3(-6.55, FLOOR_Y, -3.55)
const RIGHT_EXIT_BACK := Vector3(6.55, FLOOR_Y, -6.45)
const RIGHT_EXIT_FRONT := Vector3(6.55, FLOOR_Y, -3.55)
const BACK_PASS_Z: float = -7.12

# Indoor + patio A* navigation grid in Cafe local XZ space.
const GRID_MIN := Vector2(-18.5, -8.5)
const GRID_MAX := Vector2(18.5, 17.5)
const CELL_SIZE: float = 0.50

var cafe_frame: Transform3D = Transform3D.IDENTITY
var orders: OrderMgr = OrderMgr.new()
var barista: StaffNpc
var male_waiter: StaffNpc
var female_waiter: StaffNpc
var staff: Array[StaffNpc] = []
var waiters: Dictionary = {} # staff_id -> StaffNpc

var _grid: AStarGrid2D
var _grid_w: int = 0
var _grid_h: int = 0
var _obstacles: Array = []
var _cafe_seats: Array[Dictionary] = []
var _elapsed: float = 0.0
var _active: bool = true
var _last_cafe_seat_idx: int = -1
var _last_game = null
var _default_indoor_seat: Dictionary = {}

func setup(frame: Transform3D, layout_data: Dictionary, hangouts) -> void:
	name = "CafeStaff"
	cafe_frame = frame
	_obstacles = layout_data.get("obstacles", [])
	_build_nav_grid()
	_index_cafe_seats(hangouts)

	barista = StaffNpc.new()
	barista.configure(
		"barista", "barista", "Counter Barista",
		MODEL_BARISTA, 1.04, HOME_BARISTA, 0.0, 0.42, 0.0, 1
	)
	add_child(barista)

	male_waiter = StaffNpc.new()
	male_waiter.configure(
		"male_waiter", "waiter", "Male Waiter",
		MODEL_MALE_WAITER, 1.00, HOME_MALE_WAITER, 0.0, 0.04, 0.9, -1
	)
	add_child(male_waiter)

	female_waiter = StaffNpc.new()
	female_waiter.configure(
		"female_waiter", "waiter", "Female Waiter",
		MODEL_FEMALE_WAITER, 1.04, HOME_FEMALE_WAITER, 0.0, 0.0, 2.7, 1
	)
	add_child(female_waiter)

	staff = [barista, male_waiter, female_waiter]
	waiters = {
		"male_waiter": male_waiter,
		"female_waiter": female_waiter,
	}
	orders.register_waiter("male_waiter")
	orders.register_waiter("female_waiter")
	orders.order_dispatched.connect(_on_order_dispatched)
	orders.order_served.connect(_on_order_served)
	orders.order_cancelled.connect(_on_order_cancelled)

func _index_cafe_seats(hangouts) -> void:
	_cafe_seats.clear()
	_default_indoor_seat = {}
	if not hangouts:
		return
	var best_d: float = 1e9
	for i in hangouts.seats.size():
		var s = hangouts.get_seat(i)
		if not s or not s.get("cafe", false):
			continue
		var lp: Vector3 = cafe_frame.affine_inverse() * s.pos
		var entry := {
			"index": i,
			"local_pos": lp,
			"world_pos": s.pos,
			"indoor": lp.y > 0.2,
			"anchor": _compute_service_anchor(lp),
		}
		_cafe_seats.append(entry)
		if entry.indoor:
			var d: float = Vector2(lp.x, lp.z - 2.0).length()
			if d < best_d:
				best_d = d
				_default_indoor_seat = entry

func _local_floor_y(x: float, z: float) -> float:
	if absf(x) <= 12.0 and absf(z) <= 9.0:
		return FLOOR_Y
	if z >= 9.0 and z <= 10.3:
		if absf(x) <= 3.7:
			return FLOOR_Y if z <= 9.74 else 0.178
		if x > 3.7 and x <= 7.25:
			return lerpf(FLOOR_Y, PATIO_Y, (x - 3.7) / 3.55)
	return PATIO_Y

func _point_blocked(pt: Vector2, inflate: float = 0.34) -> bool:
	# Keep behind-counter aisle explicit and walkable (counter & back wall handled cleanly).
	for row in _obstacles:
		var top_y: float = float(row[4])
		if top_y < 0.35:
			continue # Skip flat garden kerbs / patio pads.
		var cx: float = float(row[0])
		var cz: float = float(row[1])
		var hw: float = float(row[2]) * 0.5 + inflate
		var hd: float = float(row[3]) * 0.5 + inflate
		var rot: float = float(row[5])
		var dx: float = pt.x - cx
		var dz: float = pt.y - cz
		var c: float = cos(rot)
		var s: float = sin(rot)
		var lx: float = dx * c - dz * s
		var lz: float = dx * s + dz * c
		if absf(lx) < hw and absf(lz) < hd:
			return true
	return false

func _build_nav_grid() -> void:
	_grid_w = int(round((GRID_MAX.x - GRID_MIN.x) / CELL_SIZE)) + 1
	_grid_h = int(round((GRID_MAX.y - GRID_MIN.y) / CELL_SIZE)) + 1
	_grid = AStarGrid2D.new()
	_grid.region = Rect2i(0, 0, _grid_w, _grid_h)
	_grid.cell_size = Vector2(CELL_SIZE, CELL_SIZE)
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()
	for gy in _grid_h:
		for gx in _grid_w:
			var wp: Vector2 = _cell_to_local(Vector2i(gx, gy))
			if _point_blocked(wp, 0.34):
				_grid.set_point_solid(Vector2i(gx, gy), true)

	# Guarantee behind-counter service aisle & both counter exits stay walkable.
	for wx in range(-14, 15):
		for wz in [-6.5, -7.0, -3.5]:
			var c: Vector2i = _local_to_cell(Vector2(float(wx) * 0.5, wz))
			if _in_grid(c) and not _point_blocked(_cell_to_local(c), 0.22):
				_grid.set_point_solid(c, false)
	for side_x in [-6.5, 6.5]:
		for step in range(0, 7):
			var c2: Vector2i = _local_to_cell(Vector2(side_x, -6.5 + step * 0.5))
			if _in_grid(c2):
				_grid.set_point_solid(c2, false)

func _in_grid(c: Vector2i) -> bool:
	return c.x >= 0 and c.x < _grid_w and c.y >= 0 and c.y < _grid_h

func _local_to_cell(p: Vector2) -> Vector2i:
	return Vector2i(
		clampi(int(round((p.x - GRID_MIN.x) / CELL_SIZE)), 0, _grid_w - 1),
		clampi(int(round((p.y - GRID_MIN.y) / CELL_SIZE)), 0, _grid_h - 1)
	)

func _cell_to_local(c: Vector2i) -> Vector2:
	return Vector2(GRID_MIN.x + c.x * CELL_SIZE, GRID_MIN.y + c.y * CELL_SIZE)

func _nearest_walkable_cell(p: Vector2, min_dist: float = 0.0) -> Vector2i:
	var start: Vector2i = _local_to_cell(p)
	var best: Vector2i = start
	var best_d2: float = 1e12
	for r in range(0, 9):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absf(dx) != r and absf(dy) != r:
					continue
				var c := Vector2i(start.x + dx, start.y + dy)
				if not _in_grid(c) or _grid.is_point_solid(c):
					continue
				var wp: Vector2 = _cell_to_local(c)
				var d2: float = wp.distance_squared_to(p)
				if d2 < min_dist * min_dist:
					continue
				if d2 < best_d2:
					best_d2 = d2
					best = c
		if best_d2 < 1e11:
			return best
	return Vector2i(-1, -1)

func _compute_service_anchor(seat_local: Vector3) -> Vector3:
	var p2 := Vector2(seat_local.x, seat_local.z)
	var c: Vector2i = _nearest_walkable_cell(p2, 0.55)
	if c.x >= 0:
		var wp: Vector2 = _cell_to_local(c)
		return Vector3(wp.x, _local_floor_y(wp.x, wp.y), wp.y)
	# Fallback directly outside main aisle
	var sx: float = clampf(seat_local.x * 0.6, -2.0, 2.0)
	return Vector3(sx, FLOOR_Y, clampf(seat_local.z, -3.5, 8.0))

func _nav_path(from_local: Vector3, to_local: Vector3) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var c0: Vector2i = _nearest_walkable_cell(Vector2(from_local.x, from_local.z))
	var c1: Vector2i = _nearest_walkable_cell(Vector2(to_local.x, to_local.z))
	if c0.x < 0 or c1.x < 0:
		out.append(to_local)
		return out
	var cells: Array[Vector2i] = _grid.get_id_path(c0, c1)
	if cells.is_empty():
		out.append(to_local)
		return out
	# Skip very first cell if already right there, and mildly thin collinear points.
	var prev_dir := Vector2i(99, 99)
	for i in range(1, cells.size()):
		var cur: Vector2i = cells[i]
		var is_last: bool = (i == cells.size() - 1)
		var dir: Vector2i = cur - cells[i - 1]
		if is_last or dir != prev_dir:
			var wp: Vector2 = _cell_to_local(cur)
			out.append(Vector3(wp.x, _local_floor_y(wp.x, wp.y), wp.y))
			prev_dir = dir
	if out.is_empty():
		out.append(to_local)
	return out

func _pick_exit_side(waiter: StaffNpc, target_local: Vector3) -> int:
	if waiter.staff_id == "male_waiter":
		return -1 # Always exits straight out the open left end of counter.
	# Female waiter exits right (behind barista along z=-7.12) for right-side tables,
	# or left for left-side tables (never clips counter, pastry case, or barista).
	return 1 if target_local.x >= 0.0 else -1

func _build_exit_route(waiter: StaffNpc, side: int) -> Array[Vector3]:
	var pts: Array[Vector3] = []
	if side < 0:
		if waiter.staff_id == "female_waiter":
			pts.append(Vector3(waiter.home_local.x, FLOOR_Y, -6.55))
		pts.append(LEFT_EXIT_BACK)
		pts.append(LEFT_EXIT_FRONT)
	else:
		# Route cleanly behind Counter Barista (z=-7.12 vs barista at z=-6.22).
		pts.append(Vector3(waiter.home_local.x, FLOOR_Y, BACK_PASS_Z))
		pts.append(Vector3(5.20, FLOOR_Y, BACK_PASS_Z))
		pts.append(RIGHT_EXIT_BACK)
		pts.append(RIGHT_EXIT_FRONT)
	return pts

func _build_entry_route(waiter: StaffNpc, side: int) -> Array[Vector3]:
	var pts: Array[Vector3] = []
	if side < 0:
		pts.append(LEFT_EXIT_BACK)
		if waiter.staff_id == "female_waiter":
			pts.append(Vector3(waiter.home_local.x, FLOOR_Y, -6.55))
		pts.append(waiter.home_local)
	else:
		pts.append(RIGHT_EXIT_BACK)
		pts.append(Vector3(5.20, FLOOR_Y, BACK_PASS_Z))
		pts.append(Vector3(waiter.home_local.x, FLOOR_Y, BACK_PASS_Z))
		pts.append(waiter.home_local)
	return pts

func _on_order_dispatched(order: Dictionary, waiter_id: String) -> void:
	var w: StaffNpc = waiters.get(waiter_id)
	if not w:
		return
	var side: int = _pick_exit_side(w, order.anchor_local)
	w.set_meta("active_side", side)
	w.set_path(_build_exit_route(w, side))

func _on_order_served(_order: Dictionary, waiter_id: String) -> void:
	var w: StaffNpc = waiters.get(waiter_id)
	if not w:
		return
	var side: int = int(w.get_meta("active_side", w.exit_side))
	var entry_front: Vector3 = LEFT_EXIT_FRONT if side < 0 else RIGHT_EXIT_FRONT
	var nav: Array[Vector3] = _nav_path(w.position, entry_front)
	w.set_path(nav)
	if _last_game and _last_game.has_method("tell") and String(_order.get("customer_id", "")) == "local":
		_last_game.tell("%s served your %s!" % [w.display_name, String(_order.get("item", "Coffee"))])

func _on_order_cancelled(_order: Dictionary, waiter_id: String, _reason: String) -> void:
	if waiter_id == "":
		return
	var w: StaffNpc = waiters.get(waiter_id)
	if not w:
		return
	var st: int = orders.get_state(waiter_id)
	if st == OrderMgr.State.RETURNING_TO_COUNTER:
		var side: int = int(w.get_meta("active_side", w.exit_side))
		if w.position.z < -5.8:
			# Already behind the counter; go directly home around barista if needed.
			orders.set_state(waiter_id, OrderMgr.State.ENTERING_COUNTER)
			var back_pts: Array[Vector3] = []
			if side > 0 and w.staff_id == "female_waiter":
				back_pts.append(Vector3(w.position.x, FLOOR_Y, BACK_PASS_Z))
				back_pts.append(Vector3(w.home_local.x, FLOOR_Y, BACK_PASS_Z))
			back_pts.append(w.home_local)
			w.set_path(back_pts)
		else:
			var entry_front: Vector3 = LEFT_EXIT_FRONT if side < 0 else RIGHT_EXIT_FRONT
			w.set_path(_nav_path(w.position, entry_front))

# --- Public queries for main.gd, hud.gd, and tests ---

func is_active() -> bool:
	return _active

func world_position_of(npc: StaffNpc) -> Vector3:
	return cafe_frame * npc.position

func blocks_player(world_p: Vector3, player_radius: float = 0.34) -> bool:
	# Quick world-space reject so distant island movement pays near-zero cost.
	var dx0: float = world_p.x - cafe_frame.origin.x
	var dz0: float = world_p.z - cafe_frame.origin.z
	if dx0 * dx0 + dz0 * dz0 > 625.0:
		return false
	var lp: Vector3 = cafe_frame.affine_inverse() * world_p
	for s in staff:
		if absf(lp.y - s.position.y) > 1.65:
			continue
		var ddx: float = lp.x - s.position.x
		var ddz: float = lp.z - s.position.z
		var min_r: float = s.radius + player_radius
		if ddx * ddx + ddz * ddz < min_r * min_r:
			return true
	return false

func near_counter(world_p: Vector3) -> bool:
	var lp: Vector3 = cafe_frame.affine_inverse() * world_p
	return absf(lp.x) <= 5.4 and lp.z >= -4.45 and lp.z <= -2.35 and absf(lp.y - FLOOR_Y) <= 1.25

func seat_entry(seat_idx: int) -> Dictionary:
	for entry in _cafe_seats:
		if int(entry.index) == seat_idx:
			return entry
	return {}

func interact_counter(game, item: String = "Coffee") -> bool:
	if not game or game.driving or (game.has_method("riding") and game.riding()):
		return false
	if not near_counter(game.pos):
		return false
	_last_game = game
	if orders.active_order_count() >= 6:
		game.tell("Kitchen queue is full — please wait a moment")
		return true
	var target_entry: Dictionary = seat_entry(_last_cafe_seat_idx)
	if target_entry.is_empty():
		target_entry = _default_indoor_seat
	if target_entry.is_empty():
		target_entry = {"index": -1, "anchor": Vector3(0.0, FLOOR_Y, -3.2), "local_pos": Vector3(0.0, FLOOR_Y, -3.6)}
	var ord: Dictionary = orders.place_order(
		"local", int(target_entry.index), target_entry.anchor, target_entry.local_pos, item, false, "counter"
	)
	var dispatched: Dictionary = orders.try_dispatch_next()
	if not dispatched.is_empty():
		var w: StaffNpc = waiters.get(dispatched.waiter_id)
		game.tell("Order #%d placed! %s is bringing your %s." % [ord.id, w.display_name if w else "Staff", item])
	else:
		game.tell("Order #%d queued (#%d in line) — staff will deliver shortly." % [ord.id, orders.pending_orders.size()])
	return true

func request_table_service(game, seat_idx: int, item: String = "Coffee") -> bool:
	if not game:
		return false
	var entry: Dictionary = seat_entry(seat_idx)
	if entry.is_empty():
		return false
	_last_game = game
	_last_cafe_seat_idx = seat_idx
	if orders.has_order_for_customer("local"):
		game.tell("Your Cafe order is already on the way")
		return true
	var ord: Dictionary = orders.place_order(
		"local", seat_idx, entry.anchor, entry.local_pos, item, true, "table"
	)
	var dispatched: Dictionary = orders.try_dispatch_next()
	if not dispatched.is_empty():
		var w: StaffNpc = waiters.get(dispatched.waiter_id)
		game.tell("Order #%d received — %s is heading to your table." % [ord.id, w.display_name if w else "Staff"])
	else:
		game.tell("Order #%d queued (#%d in line) for table service." % [ord.id, orders.pending_orders.size()])
	return true

func is_point_clear(local_p: Vector3, inflate: float = 0.25) -> bool:
	return not _point_blocked(Vector2(local_p.x, local_p.z), inflate)

func tick(dt: float, game = null) -> void:
	if game:
		_last_game = game
	var player_dist: float = 0.0
	var player_local := Vector3.INF
	if game:
		player_dist = Vector2(game.pos.x - cafe_frame.origin.x, game.pos.z - cafe_frame.origin.z).length()
		if game.Rest.active(game.solo_action) and game.solo_action.kind == "seat":
			var si: int = int(game.solo_action.index)
			var se: Dictionary = seat_entry(si)
			if not se.is_empty():
				_last_cafe_seat_idx = si
		# Cancel active local orders gracefully if player leaves the cafe or stands up from a table-only order.
		if player_dist > CANCEL_DIST:
			orders.cancel_for_customer("local", "left_cafe")
		elif game.solo_action.is_empty() or game.solo_action.get("kind", "") != "seat" or game.solo_action.get("end", false):
			for wid in orders.waiter_ids:
				var o: Dictionary = orders.active_order_for_waiter(wid)
				if not o.is_empty() and String(o.get("customer_id", "")) == "local" and bool(o.get("require_seated", false)):
					orders.cancel_for_customer("local", "left_seat")
					break
			for po in orders.pending_orders:
				if String(po.get("customer_id", "")) == "local" and bool(po.get("require_seated", false)):
					orders.cancel_for_customer("local", "left_seat")
					break

	# Distance sleep when player is far away and no waiter is active.
	if player_dist > SLEEP_DIST:
		if orders.active_order_count() > 0 or orders.get_state("male_waiter") != OrderMgr.State.IDLE_AT_COUNTER or orders.get_state("female_waiter") != OrderMgr.State.IDLE_AT_COUNTER:
			orders.reset()
			male_waiter.snap_home()
			female_waiter.snap_home()
		_active = false
		return
	_active = true
	_elapsed += dt

	if game:
		player_local = cafe_frame.affine_inverse() * game.pos

	# Barista stays permanently behind counter and looks smoothly at front customers.
	var look_pt := Vector3.INF
	if player_local != Vector3.INF and absf(player_local.x) < 6.0 and player_local.z > -4.5 and player_local.z < 3.5:
		look_pt = player_local
	barista.update_anim(dt, _elapsed, false, false, look_pt)

	# Dispatch pending FIFO orders if any waiter is idle.
	while orders.try_dispatch_next().size() > 0:
		pass

	# Update each waiter's state machine & steering.
	for wid in orders.waiter_ids:
		var w: StaffNpc = waiters[wid]
		var st: int = orders.get_state(wid)
		var ord: Dictionary = orders.active_order_for_waiter(wid)
		var avoids: Array[Vector3] = []
		if player_local != Vector3.INF and absf(player_local.x) < 16.0 and player_local.z > -8.0 and player_local.z < 16.0:
			avoids.append(player_local)
		for other_id in orders.waiter_ids:
			if other_id != wid:
				avoids.append(waiters[other_id].position)

		match st:
			OrderMgr.State.IDLE_AT_COUNTER:
				w.target_yaw = w.home_yaw
				w.current_speed = 0.0
				w.update_anim(dt, _elapsed, false, false)
			OrderMgr.State.EXITING_COUNTER:
				if w.step_movement(dt, avoids):
					if ord.is_empty():
						orders.set_state(wid, OrderMgr.State.ENTERING_COUNTER)
						var side_abort: int = int(w.get_meta("active_side", w.exit_side))
						w.set_path(_build_entry_route(w, side_abort))
					else:
						orders.set_state(wid, OrderMgr.State.GOING_TO_TABLE)
						w.set_path(_nav_path(w.position, ord.anchor_local))
				w.update_anim(dt, _elapsed, not ord.is_empty(), false)
			OrderMgr.State.GOING_TO_TABLE:
				if w.step_movement(dt, avoids):
					if ord.is_empty():
						orders.set_state(wid, OrderMgr.State.RETURNING_TO_COUNTER)
						var side_c: int = int(w.get_meta("active_side", w.exit_side))
						w.set_path(_nav_path(w.position, LEFT_EXIT_FRONT if side_c < 0 else RIGHT_EXIT_FRONT))
					else:
						orders.set_state(wid, OrderMgr.State.SERVING_TABLE)
						w.serve_timer = StaffNpc.SERVE_DURATION
						w.face_point(ord.focus_local)
				w.update_anim(dt, _elapsed, not ord.is_empty(), false)
			OrderMgr.State.SERVING_TABLE:
				w.current_speed = 0.0
				if not ord.is_empty():
					w.face_point(ord.focus_local)
				w.serve_timer -= dt
				if w.serve_timer <= 0.0:
					orders.mark_served(wid)
				w.update_anim(dt, _elapsed, false, true)
			OrderMgr.State.RETURNING_TO_COUNTER:
				if w.step_movement(dt, avoids):
					orders.set_state(wid, OrderMgr.State.ENTERING_COUNTER)
					var side_e: int = int(w.get_meta("active_side", w.exit_side))
					w.set_path(_build_entry_route(w, side_e))
				w.update_anim(dt, _elapsed, false, false)
			OrderMgr.State.ENTERING_COUNTER:
				if w.step_movement(dt, avoids):
					w.snap_home()
					orders.mark_idle(wid)
				w.update_anim(dt, _elapsed, false, false)

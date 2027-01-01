extends Node3D
class_name CafeStaffNpc

# All Cafe staff models face local +Z, are rigged with the 9-bone Intropia
# skeleton (Root=0, LeftUpLeg=1, LeftLeg=2, LeftArm=3, LeftForeArm=4,
# RightUpLeg=5, RightLeg=6, RightArm=7, RightForeArm=8), and are strictly
# non-combatant / invulnerable / silent.

const NON_COMBAT_LAYER: int = 1 << 19
const SERVE_DURATION: float = 3.0
const WALK_SPEED: float = 1.65
const TURN_SPEED: float = 6.2

var staff_id: String = ""
var role: String = "waiter" # "barista" or "waiter"
var display_name: String = ""
var home_local: Vector3 = Vector3.ZERO
var home_yaw: float = 0.0 # 0.0 faces local +Z (toward the cafe dining area)
var radius: float = 0.30
var arm_rest_drop: float = 0.0 # Lowers A-pose arms (e.g. male_c_cafestaff.glb)
var phase_offset: float = 0.0
var exit_side: int = -1 # -1 left, +1 right default preference

var model: Node3D
var rig: Skeleton3D
var tray: Node3D
var body: StaticBody3D

# Runtime locomotion & animation state
var walk_phase: float = 0.0
var walk_weight: float = 0.0
var current_speed: float = 0.0
var waypoints: Array[Vector3] = []
var serve_timer: float = 0.0
var target_yaw: float = 0.0
var carry_blend: float = 0.0
var serve_blend: float = 0.0
var tend_timer: float = 4.5
var tend_active: float = 0.0
var base_model_y: float = 0.0

func configure(
	p_id: String,
	p_role: String,
	p_name: String,
	model_path: String,
	p_scale: float,
	p_home: Vector3,
	p_home_yaw: float,
	p_arm_drop: float,
	p_phase: float,
	p_exit_side: int = -1
) -> void:
	staff_id = p_id
	role = p_role
	display_name = p_name
	home_local = p_home
	home_yaw = p_home_yaw
	target_yaw = p_home_yaw
	arm_rest_drop = p_arm_drop
	phase_offset = p_phase
	exit_side = p_exit_side
	name = p_id
	position = p_home
	rotation = Vector3(0.0, p_home_yaw, 0.0)

	# Non-combatant & invulnerable contract: explicitly excluded from hurtboxes,
	# combat.targets, brains, people, and pedestrians.
	add_to_group("cafe_staff")
	set_meta("cafe_staff", true)
	set_meta("non_combatant", true)
	set_meta("invulnerable", true)
	set_meta("staff_id", p_id)
	set_meta("staff_role", p_role)

	var scene: PackedScene = load(model_path)
	model = scene.instantiate()
	model.scale = Vector3.ONE * p_scale
	# Keep facing +Z directly so rotation.y = atan2(dir.x, dir.z) aligns smoothly.
	model.rotation = Vector3.ZERO
	add_child(model)
	base_model_y = 0.0
	rig = model.find_child("Skeleton3D", true, false) as Skeleton3D
	if rig:
		for mesh in rig.find_children("*", "MeshInstance3D", true, false):
			mesh.visibility_range_end = 52.0
			mesh.extra_cull_margin = 0.55
			mesh.lod_bias = 0.5

	# Lightweight capsule collider on dedicated non-combat layer (never hits combat/world rays).
	body = StaticBody3D.new()
	body.name = "StaffBody"
	body.collision_layer = NON_COMBAT_LAYER
	body.collision_mask = 0
	body.set_meta("cafe_staff", true)
	body.set_meta("non_combatant", true)
	body.set_meta("invulnerable", true)
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.27
	cap.height = 1.68
	col.shape = cap
	col.position = Vector3(0.0, 0.84, 0.0)
	body.add_child(col)
	add_child(body)

	if role == "waiter":
		_build_tray()

	tend_timer = 3.5 + fposmod(phase_offset * 1.7, 4.5)
	_apply_pose(0.0, 0.0, false)

func _build_tray() -> void:
	tray = Node3D.new()
	tray.name = "ServingTray"
	tray.visible = false
	var disc := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.165
	cyl.bottom_radius = 0.145
	cyl.height = 0.018
	cyl.radial_segments = 12
	var mat_tray := StandardMaterial3D.new()
	mat_tray.albedo_color = Color("3b2920")
	mat_tray.roughness = 0.55
	mat_tray.metallic_specular = 0.25
	cyl.material = mat_tray
	disc.mesh = cyl
	disc.visibility_range_end = 42.0
	tray.add_child(disc)

	var cup := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.042
	cm.bottom_radius = 0.032
	cm.height = 0.085
	cm.radial_segments = 10
	var mat_cup := StandardMaterial3D.new()
	mat_cup.albedo_color = Color("f2ece1")
	mat_cup.roughness = 0.35
	cm.material = mat_cup
	cup.mesh = cm
	cup.position = Vector3(0.02, 0.052, 0.01)
	cup.visibility_range_end = 42.0
	tray.add_child(cup)

	tray.position = Vector3(-0.18, 1.04, 0.34)
	add_child(tray)

func set_path(pts: Array[Vector3]) -> void:
	waypoints.clear()
	for p in pts:
		waypoints.append(p)

func clear_path() -> void:
	waypoints.clear()
	current_speed = 0.0

func has_path() -> bool:
	return not waypoints.is_empty()

# Advances waiter along queued waypoints with soft waiter/player avoidance.
# Returns true when the final waypoint is reached.
func step_movement(dt: float, avoid_points: Array[Vector3]) -> bool:
	if waypoints.is_empty():
		current_speed = move_toward(current_speed, 0.0, dt * 6.0)
		return true
	var target: Vector3 = waypoints[0]
	var to_t: Vector3 = Vector3(target.x - position.x, 0.0, target.z - position.z)
	var dist: float = to_t.length()
	var stop_r: float = 0.14 if waypoints.size() == 1 else 0.22
	if dist <= stop_r:
		waypoints.pop_front()
		if waypoints.is_empty():
			position.x = target.x
			position.z = target.z
			position.y = target.y
			current_speed = 0.0
			return true
		target = waypoints[0]
		to_t = Vector3(target.x - position.x, 0.0, target.z - position.z)
		dist = to_t.length()
		if dist < 0.001:
			return false

	var dir: Vector3 = to_t / maxf(dist, 0.001)
	# Soft lateral steering away from other waiters / player without leaving counter corridors.
	var push := Vector3.ZERO
	for ap in avoid_points:
		var delta := Vector3(position.x - ap.x, 0.0, position.z - ap.z)
		var d: float = delta.length()
		if d > 0.001 and d < 0.62:
			push += (delta / d) * ((0.62 - d) / 0.62) * 0.45
	var move_dir: Vector3 = dir + push
	if move_dir.length_squared() > 0.0001:
		move_dir = move_dir.normalized()
	else:
		move_dir = dir

	var desired_spd: float = WALK_SPEED
	if waypoints.size() == 1 and dist < 0.55:
		desired_spd = maxf(0.45, WALK_SPEED * (dist / 0.55))
	current_speed = move_toward(current_speed, desired_spd, dt * 5.0)
	var step_len: float = minf(current_speed * dt, dist)
	position.x += move_dir.x * step_len
	position.z += move_dir.z * step_len
	position.y = lerpf(position.y, target.y, minf(1.0, dt * 10.0))
	target_yaw = atan2(move_dir.x, move_dir.z)
	return false

func face_point(pt_local: Vector3) -> void:
	var dx: float = pt_local.x - position.x
	var dz: float = pt_local.z - position.z
	if dx * dx + dz * dz > 0.0004:
		target_yaw = atan2(dx, dz)

func snap_home() -> void:
	waypoints.clear()
	position = home_local
	target_yaw = home_yaw
	rotation.y = home_yaw
	current_speed = 0.0
	walk_weight = 0.0
	carry_blend = 0.0
	serve_blend = 0.0
	serve_timer = 0.0
	if tray:
		tray.visible = false

func update_anim(
	dt: float,
	now: float,
	carrying: bool,
	serving: bool,
	look_target_local: Vector3 = Vector3.INF
) -> void:
	# Smooth orientation
	if role == "barista" and look_target_local != Vector3.INF:
		var dx: float = look_target_local.x - position.x
		var dz: float = look_target_local.z - position.z
		if dz > 0.25 and absf(dx) < 5.5:
			var want: float = clampf(atan2(dx, dz), -0.58, 0.58)
			target_yaw = home_yaw + want
		else:
			target_yaw = home_yaw
	rotation.y = lerp_angle(rotation.y, target_yaw, minf(1.0, dt * TURN_SPEED))

	var target_w: float = clampf(current_speed / WALK_SPEED, 0.0, 1.0)
	walk_weight = move_toward(walk_weight, target_w, dt * 5.2)
	if walk_weight > 0.01:
		walk_phase += dt * (4.6 + 2.8 * walk_weight)

	carry_blend = move_toward(carry_blend, 1.0 if carrying else 0.0, dt * 4.5)
	serve_blend = move_toward(serve_blend, 1.0 if serving else 0.0, dt * 4.0)

	if role == "barista":
		tend_timer -= dt
		if tend_timer <= 0.0:
			tend_active = 2.4
			tend_timer = 6.2 + fposmod(now * 1.37, 4.0)
		if tend_active > 0.0:
			tend_active = maxf(0.0, tend_active - dt)

	if tray:
		tray.visible = carrying or serving
		if tray.visible:
			var bob: float = absf(sin(walk_phase)) * walk_weight * 0.016
			var reach_z: float = lerpf(0.30, 0.34, serve_blend)
			var reach_y: float = lerpf(0.98, 1.00, serve_blend) + bob
			var reach_x: float = lerpf(-0.14, 0.0, serve_blend)
			tray.position = Vector3(reach_x, reach_y, reach_z)

	_apply_pose(now, dt, carrying or serving)

func _apply_pose(now: float, _dt: float, has_tray: bool) -> void:
	if not rig:
		return
	var t: float = now + phase_offset
	var breath: float = sin(t * 1.7) * 0.022
	var sway: float = sin(t * 0.85) * 0.018
	var w: float = walk_weight

	# Legs (bones 1,2 = LeftUpLeg, LeftLeg; 5,6 = RightUpLeg, RightLeg)
	for side_pair in [[1, 1.0], [5, -1.0]]:
		var hip: int = side_pair[0]
		var sgn: float = side_pair[1]
		var stride: float = sgn * sin(walk_phase) * w * 0.42
		var knee: float = maxf(0.0, sgn * cos(walk_phase)) * w * 0.58
		rig.set_bone_pose_rotation(hip, Quaternion(Vector3.RIGHT, -stride - 0.24 * knee))
		rig.set_bone_pose_rotation(hip + 1, Quaternion(Vector3.RIGHT, knee))

	# Arms (bones 3,4 = LeftArm, LeftForeArm; 7,8 = RightArm, RightForeArm)
	# Model faces +Z: NEGATIVE X rotation lifts arms FORWARD (+Z), and around
	# Vector3.FORWARD (0,0,-1), POSITIVE Z pulls LeftArm (+X) inward toward torso
	# while NEGATIVE Z pulls RightArm (-X) inward toward torso.
	var l_sh_x: float = sin(walk_phase) * w * 0.26 + breath * 0.4
	var r_sh_x: float = -sin(walk_phase) * w * 0.26 + breath * 0.4
	var l_el_x: float = -0.14 - 0.16 * w - breath * 0.3
	var r_el_x: float = -0.14 - 0.16 * w - breath * 0.3
	var l_sh_z: float = arm_rest_drop + 0.03 * (1.0 - w)
	var r_sh_z: float = -arm_rest_drop - 0.03 * (1.0 - w)

	if role == "barista":
		# Relaxed counter posture with occasional espresso/counter tending motion.
		l_sh_x -= 0.08 + breath * 0.6
		r_sh_x -= 0.08 + breath * 0.6
		l_el_x = -0.28 - absf(sway) * 0.6
		r_el_x = -0.28 - absf(sway) * 0.6
		if tend_active > 0.0:
			var k: float = sin(clampf(tend_active / 2.4, 0.0, 1.0) * PI)
			var wipe: float = sin(now * 5.0) * 0.18 * k
			r_sh_x -= 0.56 * k
			r_el_x -= 0.68 * k
			r_sh_z += wipe * 0.5
			l_sh_x -= 0.26 * k
			l_el_x -= 0.35 * k
	else:
		# Subtle idle gesture variation so waiters never stand stiffly or in lockstep.
		var idle_k: float = 1.0 - w
		l_el_x -= idle_k * (0.08 + 0.06 * maxf(0.0, sin(t * 0.6)))
		r_el_x -= idle_k * (0.08 + 0.06 * maxf(0.0, cos(t * 0.5)))

	if has_tray:
		# Cradle tray right on both forearms/hands (centered slightly inward when presenting).
		var cb: float = maxf(carry_blend, serve_blend)
		r_sh_x = lerpf(r_sh_x, -0.34 - 0.18 * serve_blend, cb)
		r_el_x = lerpf(r_el_x, -1.26 + 0.16 * serve_blend, cb)
		r_sh_z = lerpf(r_sh_z, -0.14 - 0.08 * serve_blend, cb)
		l_sh_x = lerpf(l_sh_x, -0.24 - 0.28 * serve_blend, serve_blend * 0.95 + carry_blend * 0.65)
		l_el_x = lerpf(l_el_x, -1.10 - 0.04 * serve_blend, serve_blend * 0.95 + carry_blend * 0.65)
		l_sh_z = lerpf(l_sh_z, 0.14 + 0.10 * serve_blend, serve_blend * 0.95 + carry_blend * 0.65)

	var ql_sh: Quaternion = Quaternion(Vector3.FORWARD, l_sh_z) * Quaternion(Vector3.RIGHT, l_sh_x)
	var qr_sh: Quaternion = Quaternion(Vector3.FORWARD, r_sh_z) * Quaternion(Vector3.RIGHT, r_sh_x)
	rig.set_bone_pose_rotation(3, ql_sh)
	rig.set_bone_pose_rotation(4, Quaternion(Vector3.RIGHT, l_el_x))
	rig.set_bone_pose_rotation(7, qr_sh)
	rig.set_bone_pose_rotation(8, Quaternion(Vector3.RIGHT, r_el_x))

	var bob_y: float = absf(sin(walk_phase)) * w * 0.032 + (sin(t * 1.7) * 0.004 * (1.0 - w))
	if model:
		model.position.y = base_model_y + bob_y

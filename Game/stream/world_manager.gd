extends Node3D
class_name WorldManager
# Central open-world manager coordinating:
#  1. Chunk streaming with velocity look-ahead, WorkerThreadPool prep & hysteresis unload
#  2. Simulation tiers (NEAR full, MID throttled Hz, FAR lightweight data record)
#  3. Population control (out-of-view spawn/despawn + reusable object pools)
#  4. Persistence (save/restore chunk & entity state on unload/reload + JSON disk I/O)
#  5. Frame budget scheduler (spreads chunk commits, spawns, pathfinding & mid-tier AI)
#  6. Distance detail (HLOD landmark proxies & cross-quad tree impostors with Bayer fade)
#  7. Sleep off-screen work (pauses distant/off-screen animations & particles safely)

enum ChunkState { UNLOADED = 0, PRELOADING = 1, LOADED = 2, UNLOADING = 3 }
enum SimTier { NEAR = 0, MID = 1, FAR = 2 }

# --- Adjustable distances & budgets (scaled cleanly by apply_quality(q)) ---
@export var chunk_size: float = 100.0
@export var load_radius: float = 165.0
@export var preload_radius: float = 215.0
@export var unload_radius: float = 260.0       # Hysteresis buffer > preload_radius > load_radius
@export var preload_lookahead_sec: float = 1.6
@export var max_preload_offset: float = 55.0

@export var sim_near: float = 48.0
@export var sim_mid: float = 115.0
@export var mid_hz: float = 4.0

@export var hlod_start: float = 160.0
@export var hlod_fade: float = 24.0

@export var frame_budget_ms: float = 1.5
@export var max_chunks_per_frame: int = 1
@export var max_spawns_per_frame: int = 2
@export var max_path_jobs_per_frame: int = 2
@export var persist_path: String = "user://world_state.json"

var game
var debug_visible: bool = false

# --- 1. Chunk streaming state ---
# key: Vector2i(cx, cz) -> Dictionary
var chunks: Dictionary = {}
var _chunk_nodes: Dictionary = {}      # key -> Array[Node3D]
var _bg_mutex: Mutex = Mutex.new()
var _bg_results: Array = []            # completed worker-thread chunk manifests
var _bg_tasks: Dictionary = {}         # key -> task_id (int)
var _chunk_commit_queue: Array = []    # Array[{key, action, manifest}]
var _last_player_pos: Vector3 = Vector3.ZERO
var _velocity: Vector3 = Vector3.ZERO
var _preload_focus: Vector3 = Vector3.ZERO
var _last_chunk: Vector2i = Vector2i(999, 999)
var chunk_loads: int = 0
var chunk_unloads: int = 0
var preload_hits: int = 0

# --- 2. Simulation tiers ---
# entity_id (int) -> {id, kind, node, data, tier, chunk, critical, last_mid_time}
var _entities: Dictionary = {}
var _mid_cursor: int = 0
var _mid_ids: Array[int] = []
var _mid_acc: float = 0.0
var tier_stats: Dictionary = {
	"veh_near": 0, "veh_mid": 0, "veh_far": 0,
	"npc_near": 0, "npc_mid": 0, "npc_far": 0,
}

# --- 3. Population control & pooling ---
var _actor_pool: Array[Node3D] = []
var _traffic_pool: Array[Node3D] = []
var _spawn_queue: Array = []           # Array[Callable]
var pool_hits: int = 0
var pool_allocs: int = 0
var pool_releases: int = 0

# --- 4. Persistence ---
# chunk_key_str -> { "vehicles": {}, "npcs": {}, "props": {}, "plots": {} }
var persisted_chunks: Dictionary = {}
var _prop_entries: Dictionary = {}     # prop_idx -> BreakableProp
var persist_saves: int = 0
var persist_restores: int = 0

# --- 5. Frame budget telemetry ---
var _path_queue: Array = []            # Array[Callable]
var last_budget_ms: float = 0.0
var peak_budget_ms: float = 0.0
var deferred_ops: int = 0
var _elapsed: float = 0.0
var _last_update_usec: int = 0

# --- 6. Distance detail (HLOD + tree impostors with GL Compatibility Bayer fade) ---
var hlod_root: Node3D
var hlod_proxies: Array[MeshInstance3D] = []
var hlod_impostor_mm: MultiMeshInstance3D
var _hlod_shader: Shader
var _hlod_mat_cache: Dictionary = {}
var _impostor_mat: ShaderMaterial
var hlod_active_count: int = 0

# --- 7. Sleep off-screen work ---
# Array[{node, anim, pos, radius, kind, critical_fn, sleeping, base_speed}]
var _sleep_items: Array = []
var _sleep_particles: Array = []       # Array[{node, pos, radius, was_emitting, sleeping}]
var slept_anims: int = 0
var slept_particles: int = 0
var active_anims: int = 0
var _sleep_tick_acc: float = 0.0

const DitherHLODCode := """
shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_back;
uniform vec4 albedo_color : source_color = vec4(0.6, 0.6, 0.6, 1.0);
uniform float fade_start = 160.0;
uniform float fade_end = 184.0;
varying float cam_dist;
void vertex() {
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	cam_dist = distance(CAMERA_POSITION_WORLD, world_pos);
}
float bayer4(ivec2 p) {
	int idx = (p.x & 3) + ((p.y & 3) << 2);
	float m[16] = float[16](
		0.0/16.0,  8.0/16.0,  2.0/16.0, 10.0/16.0,
		12.0/16.0, 4.0/16.0, 14.0/16.0,  6.0/16.0,
		3.0/16.0, 11.0/16.0,  1.0/16.0,  9.0/16.0,
		15.0/16.0, 7.0/16.0, 13.0/16.0,  5.0/16.0
	);
	return m[idx];
}
void fragment() {
	float vis = smoothstep(fade_start, fade_end, cam_dist);
	if (vis < 0.01 || vis < bayer4(ivec2(FRAGCOORD.xy))) discard;
	ALBEDO = albedo_color.rgb;
	ROUGHNESS = 0.92;
}
"""

const ImpostorTreeCode := """
shader_type spatial;
render_mode diffuse_lambert, specular_disabled, cull_disabled;
uniform vec4 tint_color : source_color = vec4(0.24, 0.44, 0.19, 1.0);
uniform float fade_start = 160.0;
uniform float fade_end = 184.0;
uniform float fade_out_start = 320.0;
uniform float fade_out_end = 360.0;
varying float cam_dist;
varying float v_y;
void vertex() {
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	cam_dist = distance(CAMERA_POSITION_WORLD, world_pos);
	// Collapse out-of-range impostors to a degenerate point so zero fragments run (saves Early-Z on Mali-G52/HD 5500).
	if (cam_dist < fade_start || cam_dist > fade_out_end) {
		VERTEX = vec3(0.0);
	}
	v_y = UV.y;
}
float bayer4(ivec2 p) {
	int idx = (p.x & 3) + ((p.y & 3) << 2);
	float m[16] = float[16](
		0.0/16.0,  8.0/16.0,  2.0/16.0, 10.0/16.0,
		12.0/16.0, 4.0/16.0, 14.0/16.0,  6.0/16.0,
		3.0/16.0, 11.0/16.0,  1.0/16.0,  9.0/16.0,
		15.0/16.0, 7.0/16.0, 13.0/16.0,  5.0/16.0
	);
	return m[idx];
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	// Soft oval canopy + trunk silhouette without needing an extra texture fetch.
	bool in_crown = (p.y > -0.25) && (dot(vec2(p.x * 0.95, (p.y - 0.35) * 1.45), vec2(p.x * 0.95, (p.y - 0.35) * 1.45)) < 0.72);
	bool in_trunk = (p.y <= 0.15) && (abs(p.x) < 0.10);
	if (!in_crown && !in_trunk) discard;
	float fin = smoothstep(fade_start, fade_end, cam_dist);
	float fout = 1.0 - smoothstep(fade_out_start, fade_out_end, cam_dist);
	float vis = fin * fout;
	if (vis < 0.01 || vis < bayer4(ivec2(FRAGCOORD.xy))) discard;
	vec3 leaf = mix(tint_color.rgb * 0.65, tint_color.rgb * 1.25, clamp(UV.y, 0.0, 1.0));
	ALBEDO = in_crown ? leaf : vec3(0.28, 0.20, 0.13);
	ROUGHNESS = 0.95;
}
"""

func setup(host) -> void:
	game = host
	name = "WorldManager"
	_init_chunk_grid()
	_index_static_world()
	_build_hlod_and_impostors()
	_register_world_sleep_items()
	_register_fleet_and_props()
	_last_player_pos = game.pos
	_preload_focus = game.pos
	_last_update_usec = Time.get_ticks_usec()
	apply_quality(game.quality)
	# Immediately bring starting chunks online with no waiting stall.
	update_at(game.pos, true)

func _exit_tree() -> void:
	join_worker()

func chunk_of(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / chunk_size), floori(p.z / chunk_size))

func chunk_key_str(c: Vector2i) -> String:
	return "%d_%d" % [c.x, c.y]

func chunk_center(c: Vector2i) -> Vector3:
	return Vector3((float(c.x) + 0.5) * chunk_size, 0.0, (float(c.y) + 0.5) * chunk_size)

func _init_chunk_grid() -> void:
	chunks.clear()
	_chunk_nodes.clear()
	for cz in range(-3, 3):
		for cx in range(-3, 3):
			var c := Vector2i(cx, cz)
			chunks[c] = {
				"key": c,
				"center": chunk_center(c),
				"state": ChunkState.UNLOADED,
				"dist": 0.0,
				"node_count": 0,
				"entity_count": 0,
			}
			_chunk_nodes[c] = []

func _assign_node_to_chunk(n: Node3D, world_pos: Vector3) -> void:
	var c := chunk_of(world_pos)
	c.x = clampi(c.x, -3, 2)
	c.y = clampi(c.y, -3, 2)
	var list: Array = _chunk_nodes[c]
	list.append(n)
	chunks[c]["node_count"] = list.size()

# Index spatially localized world nodes into chunks (global (0,0,0) meshes stay always-loaded).
func _index_static_world() -> void:
	if not game or not game.district or not game.district.builder:
		return
	var b: Node3D = game.district.builder
	var np := b.get_node_or_null("NaturePark")
	if np:
		for ch in np.get_children():
			if ch is Node3D and (
				ch.name.begins_with("Forest_") or ch.name.begins_with("CanopyShadow_")
				or ch.name.begins_with("Understory") or ch.name.begins_with("CliffRocks")
			):
				_assign_node_to_chunk(ch, ch.global_position)
	var land := b.get_node_or_null("Landscape")
	if land:
		for ch in land.get_children():
			if ch is Node3D and (
				ch.name.begins_with("ExtTrees_") or ch.name.begins_with("ExtTreeShadow_")
				or ch.name.begins_with("CoastRocks_")
			):
				_assign_node_to_chunk(ch, ch.global_position)
	# Register localized district tree batches too.
	for grp_name in ["ShopsCafes", "HousingArea", "AmusementPark", "RelaxZone", "PoolResort", "Plaza"]:
		var grp := b.get_node_or_null(grp_name)
		if not grp:
			continue
		for ch in grp.get_children():
			if ch is Node3D and (ch.name.begins_with("ExtTrees_") or ch.name.begins_with("ExtTreeShadow_")):
				_assign_node_to_chunk(ch, ch.global_position)

func _hlod_material(col: Color) -> ShaderMaterial:
	var key := col.to_html(false)
	if _hlod_mat_cache.has(key):
		return _hlod_mat_cache[key]
	if _hlod_shader == null:
		_hlod_shader = Shader.new()
		_hlod_shader.code = DitherHLODCode
	var mat := ShaderMaterial.new()
	mat.shader = _hlod_shader
	mat.set_shader_parameter("albedo_color", col)
	mat.set_shader_parameter("fade_start", hlod_start)
	mat.set_shader_parameter("fade_end", hlod_start + hlod_fade)
	_hlod_mat_cache[key] = mat
	return mat

# 6. Build lightweight HLOD landmark shells & cross-quad tree impostor MultiMesh.
func _build_hlod_and_impostors() -> void:
	if hlod_root and is_instance_valid(hlod_root):
		hlod_root.queue_free()
	hlod_proxies.clear()
	hlod_root = Node3D.new()
	hlod_root.name = "HLODLayer"
	add_child(hlod_root)

	# Lightweight 12-tri landmark HLOD boxes (fade IN via ordered dither past hlod_start).
	var landmarks := [
		["ClubNova_HLOD", Vector3(172.5, 6.2, 36.0), Vector3(44.0, 12.4, 58.0), Color("3c2856")],
		["CoasterStation_HLOD", Vector3(128.0, 5.5, -214.0), Vector3(26.0, 11.0, 16.0), Color("5c7894")],
		["PoolResort_HLOD", Vector3(-190.0, 3.2, 185.0), Vector3(38.0, 6.4, 24.0), Color("d9d2c5")],
		["ShopsWest_HLOD", Vector3(-165.0, 4.0, 40.0), Vector3(42.0, 8.0, 26.0), Color("b8a898")],
	]
	for spec in landmarks:
		var mi := MeshInstance3D.new()
		mi.name = spec[0]
		var bm := BoxMesh.new()
		bm.size = spec[2]
		mi.mesh = bm
		mi.position = spec[1]
		mi.material_override = _hlod_material(spec[3])
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_begin = maxf(0.0, hlod_start - 4.0)
		mi.extra_cull_margin = 4.0
		hlod_root.add_child(mi)
		hlod_proxies.append(mi)

	# Cross-quad tree impostor MultiMesh (4 tris per tree vs 1,486-2,068 tris far crown!).
	var park = game.district.builder.park if game and game.district and game.district.builder else null
	if park and park.trees.size() > 0:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for rot in [0.0, PI * 0.5]:
			var b := Basis(Vector3.UP, rot)
			var p0 := b * Vector3(-0.5, 0.0, 0.0)
			var p1 := b * Vector3(0.5, 0.0, 0.0)
			var p2 := b * Vector3(0.5, 1.0, 0.0)
			var p3 := b * Vector3(-0.5, 1.0, 0.0)
			var nrm := b * Vector3(0.0, 0.0, 1.0)
			st.set_normal(nrm); st.set_uv(Vector2(0, 1)); st.add_vertex(p0)
			st.set_normal(nrm); st.set_uv(Vector2(1, 1)); st.add_vertex(p1)
			st.set_normal(nrm); st.set_uv(Vector2(1, 0)); st.add_vertex(p2)
			st.set_normal(nrm); st.set_uv(Vector2(0, 1)); st.add_vertex(p0)
			st.set_normal(nrm); st.set_uv(Vector2(1, 0)); st.add_vertex(p2)
			st.set_normal(nrm); st.set_uv(Vector2(0, 0)); st.add_vertex(p3)
		var card_mesh := st.commit()
		var sh := Shader.new()
		sh.code = ImpostorTreeCode
		_impostor_mat = ShaderMaterial.new()
		_impostor_mat.shader = sh
		_impostor_mat.set_shader_parameter("fade_start", hlod_start)
		_impostor_mat.set_shader_parameter("fade_end", hlod_start + hlod_fade)
		_impostor_mat.set_shader_parameter("fade_out_start", 330.0)
		_impostor_mat.set_shader_parameter("fade_out_end", 390.0)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = card_mesh
		mm.instance_count = park.trees.size()
		for i in park.trees.size():
			var t = park.trees[i]
			var p2: Vector2 = t[0]
			var scale_v: float = float(t[3]) * 1.15
			var y: float = preload("res://island/terrain.gd").height(p2)
			var xf := Transform3D(Basis.from_scale(Vector3(scale_v * 0.85, scale_v, scale_v * 0.85)), Vector3(p2.x, y, p2.y))
			mm.set_instance_transform(i, xf)
		hlod_impostor_mm = MultiMeshInstance3D.new()
		hlod_impostor_mm.name = "TreeImpostors"
		hlod_impostor_mm.multimesh = mm
		hlod_impostor_mm.material_override = _impostor_mat
		hlod_impostor_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hlod_impostor_mm.extra_cull_margin = 20.0
		hlod_impostor_mm.visible = false
		hlod_root.add_child(hlod_impostor_mm)

func apply_quality(q: int) -> void:
	load_radius = [125.0, 165.0, 215.0][q]
	preload_radius = [170.0, 215.0, 265.0][q]
	unload_radius = [215.0, 260.0, 320.0][q]
	sim_near = [36.0, 48.0, 62.0][q]
	sim_mid = [85.0, 115.0, 150.0][q]
	mid_hz = [3.0, 4.0, 6.0][q]
	hlod_start = [94.0, 185.0, 310.0][q]
	hlod_fade = [18.0, 24.0, 28.0][q]
	for mat in _hlod_mat_cache.values():
		mat.set_shader_parameter("fade_start", hlod_start)
		mat.set_shader_parameter("fade_end", hlod_start + hlod_fade)
	for mi in hlod_proxies:
		if is_instance_valid(mi):
			mi.visibility_range_begin = maxf(0.0, hlod_start - 4.0)
	if _impostor_mat:
		_impostor_mat.set_shader_parameter("fade_start", hlod_start)
		_impostor_mat.set_shader_parameter("fade_end", hlod_start + hlod_fade)
		_impostor_mat.set_shader_parameter("fade_out_start", [190.0, 290.0, 420.0][q])
		_impostor_mat.set_shader_parameter("fade_out_end", [230.0, 340.0, 480.0][q])

# --- 7. Sleep off-screen animations & particles ---
func register_animated(node: Node3D, radius: float = 28.0, anim: AnimationPlayer = null, critical_fn: Callable = Callable()) -> void:
	if not node or not is_instance_valid(node):
		return
	_sleep_items.append({
		"node": node,
		"anim": anim,
		"radius": radius,
		"critical_fn": critical_fn,
		"sleeping": false,
		"base_speed": anim.speed_scale if anim else 1.0,
	})

func register_particles(node: Node3D, radius: float = 24.0) -> void:
	if not node or not is_instance_valid(node):
		return
	_sleep_particles.append({
		"node": node,
		"radius": radius,
		"was_emitting": node.emitting if (node is CPUParticles3D or node is GPUParticles3D) else false,
		"sleeping": false,
	})

func is_anim_sleeping(node: Node3D) -> bool:
	for item in _sleep_items:
		if item.node == node:
			return item.sleeping
	return false

func _register_world_sleep_items() -> void:
	if not game or not game.district or not game.district.builder:
		return
	var b = game.district.builder
	if is_instance_valid(b.ferris_wheel):
		register_animated(b.ferris_wheel, 48.0, null, func(): return game.riding() and game.ride.kind == "ferris")
	if is_instance_valid(b.carousel_rot):
		register_animated(b.carousel_rot, 32.0)
	if is_instance_valid(b.swing_rot):
		register_animated(b.swing_rot, 32.0)
	if is_instance_valid(b.boat_node):
		register_animated(b.boat_node, 36.0)
	if is_instance_valid(b.coaster_root) and is_instance_valid(b.coaster_anim):
		register_animated(b.coaster_root, 80.0, b.coaster_anim, func(): return game.riding() and game.ride.kind == "coaster")

# --- 2 & 4. Register fleet vehicles, NPCs & breakable props ---
func _register_fleet_and_props() -> void:
	if not game:
		return
	for v in game.fleet:
		register_vehicle(v)
	if game.city:
		for i in game.city.props.size():
			_prop_entries[i] = game.city.props[i]

func on_reset() -> void:
	persisted_chunks.clear()
	_spawn_queue.clear()
	_path_queue.clear()
	for id in _entities:
		var e: Dictionary = _entities[id]
		var n: Node3D = e.node
		if not is_instance_valid(n):
			continue
		if e.kind == "vehicle":
			e.data = _snapshot_vehicle(n)
			e.chunk = chunk_of(n.position)
			e.tier = SimTier.NEAR
			n.visible = true
			if n is RigidBody3D:
				n.collision_layer = n.SUV
				n.freeze = false
		elif e.kind == "npc":
			e.data = _snapshot_actor(n)
			e.chunk = chunk_of(n.position)

func register_vehicle(v: Node3D) -> void:
	if not v or not is_instance_valid(v):
		return
	var id := v.get_instance_id()
	if _entities.has(id):
		return
	var c := chunk_of(v.position)
	_entities[id] = {
		"id": id,
		"kind": "vehicle",
		"node": v,
		"chunk": c,
		"tier": SimTier.NEAR,
		"critical": false,
		"data": _snapshot_vehicle(v),
	}
	_mid_ids.append(id)

func register_actor(n: Node3D) -> void:
	if not n or not is_instance_valid(n):
		return
	var id := n.get_instance_id()
	if _entities.has(id):
		return
	var c := chunk_of(n.position)
	_entities[id] = {
		"id": id,
		"kind": "npc",
		"node": n,
		"chunk": c,
		"tier": SimTier.NEAR,
		"critical": false,
		"data": _snapshot_actor(n),
	}
	_mid_ids.append(id)

func _is_vehicle_critical(v: Node3D) -> bool:
	if v == game.car and (game.driving or (game.car_entry and game.car_entry.active) or (v is RigidBody3D and not v.sleeping)):
		return true
	if game.room:
		var cid := int(v.get_meta("car_id", -1))
		if cid >= 0 and game.room.vehicle_busy(cid):
			return true
	if game.city and game.city.damage.has(v):
		var d = game.city.damage[v]
		if d.fire > 0.0 or d.fire_countdown > 0.0:
			return true
	return false

func _is_actor_critical(n: Node3D) -> bool:
	if not game or not game.combat:
		return false
	if game.combat.busy(n):
		return true
	if game.city and game.city.heat and game.city.pedestrians.has(n) and game.city.heat.witness == game.city.pedestrians[n]:
		return true
	return false

func _snapshot_vehicle(v: Node3D) -> Dictionary:
	var d := {
		"pos": [v.position.x, v.position.y, v.position.z],
		"yaw": v.rotation.y,
		"parked": bool(game.parked.get(v, true)),
		"car_id": int(v.get_meta("car_id", -1)),
		"taxi": bool(v.get_meta("taxi", false)),
	}
	if game.city and game.city.damage.has(v):
		var dmg = game.city.damage[v]
		d["hp"] = dmg.hp
		d["tier"] = dmg.tier
		d["lights_out"] = dmg.lights_out
		d["wreck"] = dmg.wreck
		d["stalled"] = dmg.stalled
	return d

func _restore_vehicle(v: Node3D, d: Dictionary) -> void:
	if not is_instance_valid(v) or d.is_empty():
		return
	var p: Array = d.get("pos", [v.position.x, v.position.y, v.position.z])
	var pos := Vector3(float(p[0]), float(p[1]), float(p[2]))
	var yaw := float(d.get("yaw", v.rotation.y))
	if v is RigidBody3D:
		v.teleport(Transform3D(Basis(Vector3.UP, yaw), pos))
		if d.get("parked", true):
			v.park()
	else:
		v.position = pos
		v.rotation = Vector3(0.0, yaw, 0.0)
	if game.city and game.city.damage.has(v) and d.has("hp"):
		var dmg = game.city.damage[v]
		dmg.hp = float(d.hp)
		dmg.tier = int(d.get("tier", 0))
		dmg.lights_out = bool(d.get("lights_out", false))
		dmg.wreck = bool(d.get("wreck", false))
		dmg.stalled = bool(d.get("stalled", false))

func _snapshot_actor(n: Node3D) -> Dictionary:
	var d := {
		"pos": [n.position.x, n.position.y, n.position.z],
		"yaw": n.rotation.y,
		"visible": n.visible,
	}
	if game.city and game.city.pedestrians.has(n):
		d["state"] = game.city.pedestrians[n].state
	return d

func _restore_actor(n: Node3D, d: Dictionary) -> void:
	if not is_instance_valid(n) or d.is_empty():
		return
	var p: Array = d.get("pos", [n.position.x, n.position.y, n.position.z])
	n.position = Vector3(float(p[0]), float(p[1]), float(p[2]))
	n.rotation.y = float(d.get("yaw", n.rotation.y))
	if game.city and game.city.pedestrians.has(n) and d.has("state"):
		game.city.pedestrians[n].state = str(d.state)

# --- 4. Persistence API (chunk unload/reload + optional JSON disk save/load) ---
func save_chunk_state(c: Vector2i) -> void:
	var k := chunk_key_str(c)
	var rec := {"vehicles": {}, "npcs": {}, "props": {}, "plots": {}}
	var count := 0
	for id in _entities:
		var e: Dictionary = _entities[id]
		if e.chunk != c:
			continue
		var n: Node3D = e.node
		if not is_instance_valid(n):
			continue
		if e.kind == "vehicle":
			e.data = _snapshot_vehicle(n)
			var vid := str(e.data.get("car_id", id))
			if e.data.get("taxi", false):
				vid = "taxi_" + str(id)
			rec.vehicles[vid] = e.data
			count += 1
		elif e.kind == "npc":
			e.data = _snapshot_actor(n)
			rec.npcs[str(id)] = e.data
			count += 1
	for idx in _prop_entries:
		var prop = _prop_entries[idx]
		if not prop or not is_instance_valid(prop.node):
			continue
		if chunk_of(prop.node.position) == c:
			rec.props[str(idx)] = {"visible": prop.node.visible}
			count += 1
	if game and game.district and game.district.builder:
		var plots: Array = game.district.builder.plots
		for i in plots.size():
			var pl = plots[i]
			if chunk_of(pl.pos) == c and pl.get("claimed", false):
				rec.plots[str(i)] = {"claimed": true, "style": int(pl.get("style", 0))}
				count += 1
	if count > 0:
		persisted_chunks[k] = rec
		persist_saves += 1

func restore_chunk_state(c: Vector2i) -> void:
	var k := chunk_key_str(c)
	if not persisted_chunks.has(k):
		return
	var rec: Dictionary = persisted_chunks[k]
	for id in _entities:
		var e: Dictionary = _entities[id]
		if e.chunk != c:
			continue
		var n: Node3D = e.node
		if not is_instance_valid(n):
			continue
		if e.kind == "vehicle":
			var vid := str(e.data.get("car_id", id))
			if e.data.get("taxi", false):
				vid = "taxi_" + str(id)
			if rec.vehicles.has(vid):
				_restore_vehicle(n, rec.vehicles[vid])
				e.data = rec.vehicles[vid]
		elif e.kind == "npc" and rec.npcs.has(str(id)):
			_restore_actor(n, rec.npcs[str(id)])
			e.data = rec.npcs[str(id)]
	for idx_s in rec.props:
		var idx := int(idx_s)
		if _prop_entries.has(idx) and is_instance_valid(_prop_entries[idx].node):
			_prop_entries[idx].node.visible = bool(rec.props[idx_s].get("visible", true))
	if game and game.district and game.district.builder:
		var b = game.district.builder
		for idx_s in rec.plots:
			var pi := int(idx_s)
			var pdata: Dictionary = rec.plots[idx_s]
			if pdata.get("claimed", false) and pi >= 0 and pi < b.plots.size() and not b.plots[pi].claimed:
				b.claim_plot(pi, int(pdata.get("style", 0)))
	persist_restores += 1

func save_to_disk(path: String = "") -> Error:
	var target := path if not path.is_empty() else persist_path
	for c in chunks:
		if chunks[c].state == ChunkState.LOADED:
			save_chunk_state(c)
	var f := FileAccess.open(target, FileAccess.WRITE)
	if not f:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(persisted_chunks))
	return OK

func load_from_disk(path: String = "") -> bool:
	var target := path if not path.is_empty() else persist_path
	if not FileAccess.file_exists(target):
		return false
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(target))
	if not (parsed is Dictionary):
		return false
	persisted_chunks = parsed
	for c in chunks:
		if chunks[c].state == ChunkState.LOADED:
			restore_chunk_state(c)
	return true

# --- 3. Reusable entity pool & out-of-view checks ---
func is_out_of_view(world_pos: Vector3) -> bool:
	if not game or not game.cam or not game.cam.is_inside_tree():
		return true
	var cam: Camera3D = game.cam
	if cam.is_position_in_frustum(world_pos) or cam.is_position_in_frustum(world_pos + Vector3.UP * 1.4):
		return false
	return true

func acquire_actor(kind: int, at_pos: Vector3) -> Node3D:
	var actor: Node3D
	while not _actor_pool.is_empty():
		var cand: Node3D = _actor_pool.pop_back()
		if is_instance_valid(cand):
			actor = cand
			pool_hits += 1
			break
	if actor == null:
		actor = game.Actors.human(game, kind)
		game.combat.register_actor(actor)
		if game.city:
			game.city.add_ped(actor)
		register_actor(actor)
		pool_allocs += 1
	actor.position = at_pos
	actor.show()
	return actor

func release_actor(actor: Node3D) -> void:
	if not actor or not is_instance_valid(actor):
		return
	if game.city:
		game.city.impacts.forget(actor)
	if game.combat:
		var ai = game.combat.brain(actor)
		if ai:
			ai.suspend()
			ai.melee.cancel()
		game.combat.world.hurtboxes.erase(actor.get_instance_id())
	actor.hide()
	if not _actor_pool.has(actor):
		_actor_pool.append(actor)
	pool_releases += 1

func queue_spawn(fn: Callable) -> void:
	_spawn_queue.append(fn)

func queue_path_job(fn: Callable) -> void:
	_path_queue.append(fn)

func get_tier(node: Node3D) -> int:
	if not node:
		return SimTier.FAR
	var e = _entities.get(node.get_instance_id(), null)
	return int(e.tier) if e else SimTier.NEAR

func wake_entity(node: Node3D) -> void:
	if not node:
		return
	var e = _entities.get(node.get_instance_id(), null)
	if e != null and e.tier != SimTier.NEAR:
		_apply_entity_tier(e, SimTier.NEAR)

func should_tick_ai(node: Node3D) -> bool:
	if not node:
		return false
	var e = _entities.get(node.get_instance_id(), null)
	if e == null:
		return true
	if e.critical or e.tier == SimTier.NEAR:
		return true
	if e.tier == SimTier.FAR:
		return false
	var interval := 1.0 / maxf(0.5, mid_hz)
	return (_elapsed - float(e.get("last_mid_time", -99.0))) >= interval

# --- Background thread prep (pure data only — zero SceneTree access) ---
func _queue_bg_preload(c: Vector2i, dist: float) -> void:
	if _bg_tasks.has(c) or chunks[c].state != ChunkState.UNLOADED:
		return
	chunks[c].state = ChunkState.PRELOADING
	var snap: Dictionary = persisted_chunks.get(chunk_key_str(c), {}).duplicate(true)
	var node_count: int = _chunk_nodes[c].size()
	var task_id := WorkerThreadPool.add_task(func():
		var manifest := {
			"key": c,
			"dist": dist,
			"has_persistence": not snap.is_empty(),
			"node_count": node_count,
			"prepared_usec": Time.get_ticks_usec(),
		}
		_bg_mutex.lock()
		_bg_results.append(manifest)
		_bg_mutex.unlock()
	)
	_bg_tasks[c] = task_id

func join_worker() -> void:
	for task_id in _bg_tasks.values():
		WorkerThreadPool.wait_for_task_completion(int(task_id))
	_bg_tasks.clear()

# --- Main update tick (called every physics frame via district.update_at(pos)) ---
func update_at(player_pos: Vector3, force: bool = false) -> void:
	var t0_usec := Time.get_ticks_usec()
	var dt := clampf((t0_usec - _last_update_usec) / 1000000.0, 0.001, 0.25)
	_last_update_usec = t0_usec
	_elapsed += dt

	# Smooth player velocity for look-ahead preloading.
	if force:
		_last_player_pos = player_pos
		_velocity = Vector3.ZERO
	else:
		var inst_vel := (player_pos - _last_player_pos) / dt
		_velocity = _velocity.lerp(inst_vel.clamp(Vector3(-60, -20, -60), Vector3(60, 20, 60)), 1.0 - exp(-dt * 4.0))
		_last_player_pos = player_pos
	var lead := (_velocity * preload_lookahead_sec)
	lead.y = 0.0
	if lead.length() > max_preload_offset:
		lead = lead.normalized() * max_preload_offset
	_preload_focus = player_pos + lead

	# 1. Harvest finished background preload jobs.
	_bg_mutex.lock()
	var ready := _bg_results.duplicate()
	_bg_results.clear()
	_bg_mutex.unlock()
	for manifest in ready:
		var ck: Vector2i = manifest.key
		if _bg_tasks.has(ck):
			WorkerThreadPool.wait_for_task_completion(int(_bg_tasks[ck]))
			_bg_tasks.erase(ck)
		if chunks[ck].state == ChunkState.PRELOADING:
			_chunk_commit_queue.append({"key": ck, "action": "load", "manifest": manifest})
			preload_hits += 1

	# Evaluate chunk rings with velocity look-ahead & hysteresis unload buffer.
	var cur_chunk := chunk_of(player_pos)
	if force or cur_chunk != _last_chunk or fmod(_elapsed, 0.50) < dt:
		_last_chunk = cur_chunk
		for c in chunks:
			var ch: Dictionary = chunks[c]
			var center: Vector3 = ch.center
			var d_player := Vector2(player_pos.x - center.x, player_pos.z - center.z).length()
			var d_ahead := Vector2(_preload_focus.x - center.x, _preload_focus.z - center.z).length()
			var d_min := minf(d_player, d_ahead)
			ch.dist = d_player
			if force:
				if d_player <= preload_radius:
					_commit_chunk_load(c)
				elif ch.state == ChunkState.LOADED:
					_commit_chunk_unload(c)
				else:
					for n in _chunk_nodes[c]:
						if is_instance_valid(n): n.visible = false
					ch.state = ChunkState.UNLOADED
			elif ch.state == ChunkState.UNLOADED:
				if d_player <= load_radius:
					_commit_chunk_load(c)
				elif d_min <= preload_radius:
					_queue_bg_preload(c, d_min)
			elif ch.state == ChunkState.LOADED:
				# Hysteresis: only unload past unload_radius from BOTH player & look-ahead focus.
				if d_player > unload_radius and d_ahead > unload_radius:
					ch.state = ChunkState.UNLOADING
					_chunk_commit_queue.append({"key": c, "action": "unload", "manifest": {}})

	# 5. Frame-budgeted queue draining (commits, spawns, pathfinding).
	var budget_usec := int(frame_budget_ms * 1000.0)
	var committed := 0
	while committed < max_chunks_per_frame and not _chunk_commit_queue.is_empty():
		var job: Dictionary = _chunk_commit_queue.pop_front()
		if job.action == "load":
			_commit_chunk_load(job.key)
		else:
			_commit_chunk_unload(job.key)
		committed += 1
		if not force and (Time.get_ticks_usec() - t0_usec) >= budget_usec:
			break

	var spawns := 0
	while spawns < max_spawns_per_frame and not _spawn_queue.is_empty():
		var fn: Callable = _spawn_queue.pop_front()
		if fn.is_valid():
			fn.call()
		spawns += 1
		if not force and (Time.get_ticks_usec() - t0_usec) >= budget_usec:
			break

	var paths := 0
	while paths < max_path_jobs_per_frame and not _path_queue.is_empty():
		var pfn: Callable = _path_queue.pop_front()
		if pfn.is_valid():
			pfn.call()
		paths += 1
		if not force and (Time.get_ticks_usec() - t0_usec) >= budget_usec:
			break

	deferred_ops = _chunk_commit_queue.size() + _spawn_queue.size() + _path_queue.size()

	# 2. Update simulation tiers (staggered slice unless forced).
	_update_tiers(player_pos, force, t0_usec, budget_usec)

	# 7. Sleep off-screen animations & particles (~10 Hz to stay ultra cheap).
	_sleep_tick_acc += dt
	if force or _sleep_tick_acc >= 0.10:
		_sleep_tick_acc = 0.0
		_update_offscreen_sleep(player_pos)

	var spent_ms := (Time.get_ticks_usec() - t0_usec) / 1000.0
	last_budget_ms = spent_ms
	peak_budget_ms = maxf(peak_budget_ms * 0.995, spent_ms)

func _commit_chunk_load(c: Vector2i) -> void:
	var ch: Dictionary = chunks[c]
	if ch.state == ChunkState.LOADED:
		return
	ch.state = ChunkState.LOADED
	for n in _chunk_nodes[c]:
		if is_instance_valid(n):
			n.visible = true
	restore_chunk_state(c)
	chunk_loads += 1

func _commit_chunk_unload(c: Vector2i) -> void:
	var ch: Dictionary = chunks[c]
	if ch.state == ChunkState.UNLOADED:
		return
	save_chunk_state(c)
	ch.state = ChunkState.UNLOADED
	for n in _chunk_nodes[c]:
		if is_instance_valid(n):
			n.visible = false
	chunk_unloads += 1

func _update_tiers(player_pos: Vector3, force: bool, t0_usec: int, budget_usec: int) -> void:
	if _mid_ids.is_empty():
		return
	var v_near := 0; var v_mid := 0; var v_far := 0
	var n_near := 0; var n_mid := 0; var n_far := 0
	var total := _mid_ids.size()
	var full_pass := force or total <= 36
	var count := total if full_pass else mini(16, total)
	for _i in count:
		if not full_pass and _i > 4 and (Time.get_ticks_usec() - t0_usec) >= budget_usec:
			break
		_mid_cursor = (_mid_cursor + 1) % total
		var id: int = _mid_ids[_mid_cursor]
		if not _entities.has(id):
			continue
		var e: Dictionary = _entities[id]
		var n: Node3D = e.node
		if not is_instance_valid(n):
			continue
		var is_veh: bool = e.kind == "vehicle"
		var critical: bool = _is_vehicle_critical(n) if is_veh else _is_actor_critical(n)
		e.critical = critical
		var p: Vector3 = n.position if n.visible else Vector3(
			float(e.data.pos[0]), float(e.data.pos[1]), float(e.data.pos[2])
		) if e.data.has("pos") else n.position
		var c := chunk_of(p)
		c.x = clampi(c.x, -3, 2)
		c.y = clampi(c.y, -3, 2)
		e.chunk = c
		var d := Vector2(player_pos.x - p.x, player_pos.z - p.z).length()
		var loaded: bool = chunks[c].state == ChunkState.LOADED
		var new_tier: int
		if critical or (loaded and d <= sim_near):
			new_tier = SimTier.NEAR
		elif loaded and d <= sim_mid:
			new_tier = SimTier.MID
		else:
			new_tier = SimTier.FAR
		if new_tier != e.tier:
			_apply_entity_tier(e, new_tier)
		elif new_tier == SimTier.MID:
			var interval := 1.0 / maxf(0.5, mid_hz)
			if _elapsed - float(e.get("last_mid_time", -99.0)) >= interval:
				e.last_mid_time = _elapsed
	# Recount live tier totals cheaply across entity table.
	for id in _entities:
		var e: Dictionary = _entities[id]
		if e.kind == "vehicle":
			match e.tier:
				SimTier.NEAR: v_near += 1
				SimTier.MID: v_mid += 1
				_: v_far += 1
		else:
			match e.tier:
				SimTier.NEAR: n_near += 1
				SimTier.MID: n_mid += 1
				_: n_far += 1
	tier_stats.veh_near = v_near
	tier_stats.veh_mid = v_mid
	tier_stats.veh_far = v_far
	tier_stats.npc_near = n_near
	tier_stats.npc_mid = n_mid
	tier_stats.npc_far = n_far

func _apply_entity_tier(e: Dictionary, new_tier: int) -> void:
	var old_tier: int = e.tier
	var n: Node3D = e.node
	if e.kind == "vehicle":
		if new_tier == SimTier.FAR:
			e.data = _snapshot_vehicle(n)
			n.visible = false
			if n is RigidBody3D:
				n.freeze = true
				n.collision_layer = 0
		elif old_tier == SimTier.FAR:
			_restore_vehicle(n, e.data)
			n.visible = true
			if n is RigidBody3D:
				n.collision_layer = n.SUV
				if new_tier == SimTier.NEAR or not e.data.get("parked", true):
					n.freeze = false
					if e.data.get("parked", true):
						n.park()
				else:
					n.freeze = true
		elif new_tier == SimTier.MID and n is RigidBody3D and e.data.get("parked", true) and not e.critical:
			n.freeze = true
		elif new_tier == SimTier.NEAR and old_tier == SimTier.MID and n is RigidBody3D and n.freeze and not game.paused:
			n.freeze = false
			if e.data.get("parked", true):
				n.park()
	elif e.kind == "npc":
		if new_tier == SimTier.FAR:
			e.data = _snapshot_actor(n)
			if not e.critical:
				n.visible = false
				if game.combat:
					game.combat.world.hurtboxes.erase(n.get_instance_id())
		elif old_tier == SimTier.FAR and e.data.get("visible", true):
			_restore_actor(n, e.data)
			n.visible = true
	e.tier = new_tier

func _is_sphere_visible(pos: Vector3, radius: float) -> bool:
	if not game or not game.cam or not game.cam.is_inside_tree():
		return true
	var cam: Camera3D = game.cam
	var d := cam.global_position.distance_to(pos)
	if d > unload_radius + radius:
		return false
	if d <= radius * 1.4:
		return true
	var to := (pos - cam.global_position) / maxf(d, 0.001)
	var fwd := -cam.global_basis.z
	# Generous FOV cone (~82 deg half-angle) so tall rides never freeze at screen edges.
	return fwd.dot(to) > 0.14 or cam.is_position_in_frustum(pos)

func _update_offscreen_sleep(player_pos: Vector3) -> void:
	slept_anims = 0
	active_anims = 0
	for item in _sleep_items:
		var node: Node3D = item.node
		if not is_instance_valid(node):
			continue
		var critical: bool = item.critical_fn.is_valid() and bool(item.critical_fn.call())
		var visible_now := critical or _is_sphere_visible(node.global_position, float(item.radius))
		item.sleeping = not visible_now
		var anim: AnimationPlayer = item.anim
		if is_instance_valid(anim):
			if item.sleeping and anim.is_playing():
				anim.pause()
			elif not item.sleeping and not anim.is_playing():
				anim.play()
		if item.sleeping:
			slept_anims += 1
		else:
			active_anims += 1
	slept_particles = 0
	for pitem in _sleep_particles:
		var pnode: Node3D = pitem.node
		if not is_instance_valid(pnode):
			continue
		var vis := _is_sphere_visible(pnode.global_position, float(pitem.radius))
		if not vis and not pitem.sleeping:
			pitem.was_emitting = pnode.emitting
			pnode.emitting = false
			pitem.sleeping = true
		elif vis and pitem.sleeping:
			pnode.emitting = pitem.was_emitting
			pitem.sleeping = false
		if pitem.sleeping:
			slept_particles += 1
	# Count visible HLOD proxies.
	hlod_active_count = 0
	for mi in hlod_proxies:
		if is_instance_valid(mi) and player_pos.distance_to(mi.position) >= hlod_start:
			hlod_active_count += 1
	if is_instance_valid(hlod_impostor_mm):
		# Only draw tree impostors when standing far enough that trees cross hlod_start.
		hlod_impostor_mm.visible = hlod_start <= 220.0

func chunk_summary() -> Dictionary:
	var loaded := 0; var preloading := 0; var unloaded := 0
	for c in chunks.values():
		match c.state:
			ChunkState.LOADED: loaded += 1
			ChunkState.PRELOADING: preloading += 1
			_: unloaded += 1
	return {
		"loaded": loaded,
		"preloading": preloading,
		"unloaded": unloaded,
		"total": chunks.size(),
		"chunk": _last_chunk,
		"speed": _velocity.length(),
		"loads": chunk_loads,
		"unloads": chunk_unloads,
		"preload_hits": preload_hits,
	}

func debug_lines() -> Array[String]:
	var cs := chunk_summary()
	return [
		"CHUNK (%d,%d)  L:%d P:%d U:%d / %d  spd:%.1fm/s" % [cs.chunk.x, cs.chunk.y, cs.loaded, cs.preloading, cs.unloaded, cs.total, cs.speed],
		"RADII load:%.0f pre:%.0f unl:%.0f  tier:%.0f/%.0f hlod:%.0f" % [load_radius, preload_radius, unload_radius, sim_near, sim_mid, hlod_start],
		"VEH  N:%d M:%d F:%d   NPC  N:%d M:%d F:%d" % [tier_stats.veh_near, tier_stats.veh_mid, tier_stats.veh_far, tier_stats.npc_near, tier_stats.npc_mid, tier_stats.npc_far],
		"POOL hit:%d alloc:%d rel:%d  queue:%d" % [pool_hits, pool_allocs, pool_releases, deferred_ops],
		"PERSIST chunks:%d  saves:%d  restores:%d" % [persisted_chunks.size(), persist_saves, persist_restores],
		"BUDGET %.2f / %.2f ms (peak %.2f)" % [last_budget_ms, frame_budget_ms, peak_budget_ms],
		"SLEEP anim:%d/%d  HLOD:%d  bg:%d" % [slept_anims, slept_anims + active_anims, hlod_active_count, _bg_tasks.size()],
	]

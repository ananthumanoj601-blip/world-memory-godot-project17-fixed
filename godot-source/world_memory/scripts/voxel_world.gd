class_name VoxelWorld
extends Node3D
## Streams chunks around the player. Terrain generation and meshing run on worker threads;
## block edits re-mesh only the touched 16x16x16 sections on the main thread.

signal chunk_loaded(key: Vector2i)
signal chunk_unloaded(key: Vector2i)
signal player_edited(x: int, y: int, z: int, old: int, id: int)
signal tree_grown(pos: Vector3i)

const CS := Blocks.CS
const H := Blocks.H
const SECTIONS := Blocks.SECTIONS

var terrain: TerrainGen
var view_radius := 8
var max_gen := 4
var max_mesh := 2

var chunks := {}   # Vector2i -> Chunk
var edits := {}    # Vector2i -> {block index: id}  (persistent player changes)
var memory := {}   # Vector2i(region 64x64) -> {"built": int, "broken": int}  (World Memory hook)

var solid_mat: StandardMaterial3D
var water_mat: ShaderMaterial
var glow_mat: StandardMaterial3D

const LIGHT_DEFS := {
	Blocks.TORCH: {"c": Color(1.0, 0.62, 0.26), "r": 12.0, "e": 1.7, "f": true},
	Blocks.CAMPFIRE: {"c": Color(1.0, 0.50, 0.18), "r": 17.0, "e": 2.8, "f": true},
	Blocks.LANTERN: {"c": Color(1.0, 0.82, 0.52), "r": 14.0, "e": 2.0, "f": false},
	Blocks.LANTERN_HANG: {"c": Color(1.0, 0.82, 0.52), "r": 14.0, "e": 2.0, "f": false},
	Blocks.WALL_TORCH_PX: {"c": Color(1.0, 0.62, 0.26), "r": 12.0, "e": 1.7, "f": true},
	Blocks.WALL_TORCH_NX: {"c": Color(1.0, 0.62, 0.26), "r": 12.0, "e": 1.7, "f": true},
	Blocks.WALL_TORCH_PZ: {"c": Color(1.0, 0.62, 0.26), "r": 12.0, "e": 1.7, "f": true},
	Blocks.WALL_TORCH_NZ: {"c": Color(1.0, 0.62, 0.26), "r": 12.0, "e": 1.7, "f": true},
}
const SUPPORT_DIRS := [
	Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0),
	Vector3i(0, -1, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1),
]
const WATER_SHADER := """
shader_type spatial;
render_mode blend_mix, cull_disabled, specular_schlick_ggx;

uniform sampler2D normalmap : hint_roughness_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w = sin(wpos.x * 1.7 + TIME * 1.6) * 0.03 + cos(wpos.z * 1.3 + TIME * 1.3) * 0.03;
	VERTEX.y += w;
}

void fragment() {
	vec2 uv1 = wpos.xz * 0.11 + vec2(TIME * 0.03, TIME * 0.02);
	vec2 uv2 = wpos.xz * 0.23 - vec2(TIME * 0.025, TIME * 0.04);
	vec3 n = (texture(normalmap, uv1).rgb + texture(normalmap, uv2).rgb) * 0.5;
	NORMAL_MAP = n;
	NORMAL_MAP_DEPTH = 0.8;
	vec3 under = textureLod(screen_tex, SCREEN_UV + (n.xy - vec2(0.5)) * 0.05, 0.0).rgb;
	float fres = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0);
	vec3 tint = COLOR.rgb;
	ALBEDO = mix(under * tint * 1.6, tint, 0.35 + fres * 0.4);
	ALPHA = clamp(COLOR.a + 0.25 + fres * 0.3, 0.0, 1.0);
	ROUGHNESS = mix(0.08, 0.0, fres);
	SPECULAR = 0.8;
	METALLIC = 0.0;
}
"""
const WAKE := [
	Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(-1, 0, 0),
	Vector3i(0, 1, 0), Vector3i(0, -1, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1),
]
const WATER_DIRS := [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]

var _mutex := Mutex.new()
var _gen_results: Array = []
var _mesh_results: Array = []
var _gen_pending := {}
var _gen_inflight := 0
var _mesh_inflight := 0
var _task_ids: Array[int] = []
var _needed: Array[Vector2i] = []
var _center := Vector2i(1 << 30, 1 << 30)
var _dirty := {}   # Vector3i(cx, cz, section) -> true
var _uid := 0
var _lights := {}   # Vector3i -> {"n": OmniLight3D, "e": float, "f": bool}
var _flick_t := 0.0
var _wq: Array = []        # water cells to update next tick
var _wset := {}
var _water_t := 0.0
var world_time := 0.0
var growth_mult := 1.0   # rain speeds growth timers up, drought slows them
var growth := {}   # Vector3i -> world_time when a berry sprout becomes a bush
var _grow_t := 0.0


func setup(p_seed: int) -> void:
	terrain = TerrainGen.new(p_seed)
	var cores := OS.get_processor_count()
	max_gen = clampi(cores - 2, 2, 6)
	max_mesh = clampi(cores >> 1, 1, 3)

	var atlas := Atlas.build()
	solid_mat = StandardMaterial3D.new()
	solid_mat.albedo_texture = atlas
	solid_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	solid_mat.vertex_color_use_as_albedo = true
	solid_mat.roughness = 1.0

	var wshader := Shader.new()
	wshader.code = WATER_SHADER
	water_mat = ShaderMaterial.new()
	water_mat.shader = wshader
	var wn := FastNoiseLite.new()
	wn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	wn.frequency = 0.02
	wn.fractal_octaves = 3
	var wtex := NoiseTexture2D.new()
	wtex.noise = wn
	wtex.width = 256
	wtex.height = 256
	wtex.seamless = true
	wtex.as_normal_map = true
	wtex.bump_strength = 6.0
	water_mat.set_shader_parameter("normalmap", wtex)

	glow_mat = StandardMaterial3D.new()
	glow_mat.albedo_texture = atlas
	glow_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	glow_mat.vertex_color_use_as_albedo = true
	glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED


func _exit_tree() -> void:
	for id in _task_ids:
		WorkerThreadPool.wait_for_task_completion(id)
	_task_ids.clear()


# ---------------------------------------------------------------- streaming

func stream(pos: Vector3) -> void:
	var c := Vector2i(floori(pos.x) >> 4, floori(pos.z) >> 4)
	if c != _center:
		_center = c
		_rebuild_needed()
		_unload_far()
	_reap_tasks()
	_collect_results()
	_submit_gen()
	_submit_mesh()
	_process_dirty()


func _rebuild_needed() -> void:
	_needed.clear()
	var r := view_radius + 1
	var tmp: Array = []
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var d2 := dx * dx + dz * dz
			if d2 <= r * r:
				tmp.append([d2, Vector2i(_center.x + dx, _center.y + dz)])
	tmp.sort_custom(func(a, b): return a[0] < b[0])
	for t in tmp:
		_needed.append(t[1])


func _unload_far() -> void:
	var lim := (view_radius + 3) * (view_radius + 3)
	for key in chunks.keys():
		var d: Vector2i = key - _center
		if d.x * d.x + d.y * d.y > lim:
			var ch: Chunk = chunks[key]
			for mi in ch.sections:
				if mi != null:
					mi.queue_free()
			_remove_lights_in_chunk(key)
			chunks.erase(key)
			chunk_unloaded.emit(key)


func _reap_tasks() -> void:
	var i := _task_ids.size() - 1
	while i >= 0:
		if WorkerThreadPool.is_task_completed(_task_ids[i]):
			WorkerThreadPool.wait_for_task_completion(_task_ids[i])
			_task_ids.remove_at(i)
		i -= 1


func _submit_gen() -> void:
	if _gen_inflight >= max_gen:
		return
	for key in _needed:
		if chunks.has(key) or _gen_pending.has(key):
			continue
		_gen_pending[key] = true
		_gen_inflight += 1
		_task_ids.append(WorkerThreadPool.add_task(_gen_task.bind(key)))
		if _gen_inflight >= max_gen:
			break


func _gen_task(key: Vector2i) -> void:
	# a private generator per job: its noise objects are used by this thread only, so no state is shared
	var tg := TerrainGen.new(terrain.seed_value, terrain)
	var data := tg.generate(key.x, key.y)
	_mutex.lock()
	_gen_results.append({"c": key, "data": data})
	_mutex.unlock()


func _submit_mesh() -> void:
	if _mesh_inflight >= max_mesh:
		return
	var lim := view_radius * view_radius
	for key in _needed:
		var d: Vector2i = key - _center
		if d.x * d.x + d.y * d.y > lim:
			break
		var ch: Chunk = chunks.get(key)
		if ch == null or ch.mesh_state != 0:
			continue
		var nx: Chunk = chunks.get(key + Vector2i(-1, 0))
		var px: Chunk = chunks.get(key + Vector2i(1, 0))
		var nz: Chunk = chunks.get(key + Vector2i(0, -1))
		var pz: Chunk = chunks.get(key + Vector2i(0, 1))
		if nx == null or px == null or nz == null or pz == null:
			continue
		ch.mesh_state = 1
		_mesh_inflight += 1
		var task := _mesh_task.bind(key, ch.uid, ch.data.duplicate(), nx.data.duplicate(), px.data.duplicate(), nz.data.duplicate(), pz.data.duplicate())
		_task_ids.append(WorkerThreadPool.add_task(task))
		if _mesh_inflight >= max_mesh:
			break


func _mesh_task(key: Vector2i, uid: int, data: PackedByteArray, nnx: PackedByteArray, npx: PackedByteArray, nnz: PackedByteArray, npz: PackedByteArray) -> void:
	var hm := Mesher.heightmap(data)
	var secs := []
	for sy in SECTIONS:
		secs.append(Mesher.build_section(data, nnx, npx, nnz, npz, hm, key.x, key.y, sy))
	_mutex.lock()
	_mesh_results.append({"c": key, "uid": uid, "secs": secs})
	_mutex.unlock()


func _collect_results() -> void:
	_mutex.lock()
	var g := _gen_results.duplicate()
	var m := _mesh_results.duplicate()
	_gen_results.clear()
	_mesh_results.clear()
	_mutex.unlock()

	for r in g:
		_gen_inflight -= 1
		var key: Vector2i = r["c"]
		_gen_pending.erase(key)
		var d := key - _center
		if d.x * d.x + d.y * d.y > (view_radius + 2) * (view_radius + 2):
			continue
		var data: PackedByteArray = r["data"]
		var gen_hash := hash(data)   # fingerprint of the generated terrain, before player edits
		if edits.has(key):
			var e: Dictionary = edits[key]
			for idx in e:
				data[idx] = e[idx]
				# holes dug at or below sea level may need to refill with water after loading
				if e[idx] == Blocks.AIR and (idx >> 8) <= Blocks.SEA:
					_wake_water(key.x * 16 + (idx & 15), idx >> 8, key.y * 16 + ((idx >> 4) & 15))
		_uid += 1
		var new_chunk := Chunk.new(key.x, key.y, _uid, data)
		new_chunk.gen_hash = gen_hash
		chunks[key] = new_chunk
		_scan_lights(new_chunk)
		chunk_loaded.emit(key)

	for r in m:
		_mesh_inflight -= 1
		var key: Vector2i = r["c"]
		var ch: Chunk = chunks.get(key)
		if ch == null or ch.uid != r["uid"]:
			continue
		for sy in SECTIONS:
			_apply_section(ch, sy, r["secs"][sy])
		ch.mesh_state = 2
		if ch.stale:
			ch.stale = false
			for sy in SECTIONS:
				_dirty[Vector3i(key.x, key.y, sy)] = true


func _apply_section(ch: Chunk, sy: int, res: Dictionary) -> void:
	var mi: MeshInstance3D = ch.sections[sy]
	var solid = res["solid"]
	var water = res["water"]
	var glow = res["glow"]
	if solid == null and water == null and glow == null:
		if mi != null:
			mi.queue_free()
			ch.sections[sy] = null
		return
	var mesh := ArrayMesh.new()
	if solid != null:
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, solid)
		mesh.surface_set_material(mesh.get_surface_count() - 1, solid_mat)
	if water != null:
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, water)
		mesh.surface_set_material(mesh.get_surface_count() - 1, water_mat)
	if glow != null:
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, glow)
		mesh.surface_set_material(mesh.get_surface_count() - 1, glow_mat)
	if mi == null:
		mi = MeshInstance3D.new()
		mi.position = Vector3(ch.cx * CS, sy * CS, ch.cz * CS)
		add_child(mi)
		ch.sections[sy] = mi
	mi.mesh = mesh


# ---------------------------------------------------------------- blocks

func get_block(x: int, y: int, z: int) -> int:
	if y < 0:
		return Blocks.STONE
	if y >= H:
		return Blocks.AIR
	var ch: Chunk = chunks.get(Vector2i(x >> 4, z >> 4))
	if ch == null:
		return -1   # not loaded
	return ch.data[(x & 15) + (z & 15) * CS + y * 256]


func is_solid(x: int, y: int, z: int) -> bool:
	var b := get_block(x, y, z)
	return b == -1 or Blocks.is_cube(b)


## persist=false is used by the water simulation: flowing water is re-simulated, not saved.
func set_block(x: int, y: int, z: int, id: int, persist: bool = true) -> bool:
	if y < 0 or y >= H:
		return false
	var key := Vector2i(x >> 4, z >> 4)
	var ch: Chunk = chunks.get(key)
	if ch == null:
		return false
	var lx := x & 15
	var lz := z & 15
	var idx := lx + lz * CS + y * 256
	var old: int = ch.data[idx]
	if old == id:
		return false
	ch.data[idx] = id
	if persist:
		if not edits.has(key):
			edits[key] = {}
		edits[key][idx] = id
	var sy := y >> 4
	_mark(key, sy)
	if (y & 15) == 0:
		_mark(key, sy - 1)
	if (y & 15) == 15:
		_mark(key, sy + 1)
	if lx == 0:
		_mark(key + Vector2i(-1, 0), sy)
	if lx == 15:
		_mark(key + Vector2i(1, 0), sy)
	if lz == 0:
		_mark(key + Vector2i(0, -1), sy)
	if lz == 15:
		_mark(key + Vector2i(0, 1), sy)
	_after_change(x, y, z, old, id)
	return true


func _after_change(x: int, y: int, z: int, old: int, id: int) -> void:
	var p := Vector3i(x, y, z)
	if LIGHT_DEFS.has(old):
		_remove_light(p)
	if LIGHT_DEFS.has(id):
		_add_light(p, id)
	_wake_water(x, y, z)
	# torches, lanterns and campfires need a solid block underneath
	if (old == Blocks.BERRY_SPROUT or old == Blocks.SAPLING) and id != old:
		growth.erase(p)
	if id == Blocks.BERRY_SPROUT:
		growth[p] = world_time + randf_range(50.0, 80.0)
	elif id == Blocks.SAPLING:
		growth[p] = world_time + randf_range(80.0, 140.0)
	# small blocks (torches, lanterns) fall off when what they hang on / stand on / lean on is removed
	if not Blocks.is_cube(id):
		for o in SUPPORT_DIRS:
			var q := Vector3i(x - o.x, y - o.y, z - o.z)
			var nb := get_block(q.x, q.y, q.z)
			if Blocks.is_shape(nb) and Blocks.support_offset(nb) == o:
				set_block(q.x, q.y, q.z, Blocks.AIR)


# ---------------------------------------------------------------- lights

const MAX_LIGHTS := 80   # placed lights kept alive at once (blocks beyond this still look lit but don't cast light)


func _add_light(p: Vector3i, id: int) -> void:
	if _lights.has(p) or not LIGHT_DEFS.has(id) or _lights.size() >= MAX_LIGHTS:
		return
	var d: Dictionary = LIGHT_DEFS[id]
	var l := OmniLight3D.new()
	var lp := Vector3(p.x + 0.5, p.y + 0.75, p.z + 0.5)
	if id == Blocks.LANTERN_HANG:
		lp.y = p.y + 0.45
	elif id >= Blocks.WALL_TORCH_PX and id <= Blocks.WALL_TORCH_NZ:
		var so := Blocks.support_offset(id)
		lp += Vector3(-so.x * 0.3, 0.2, -so.z * 0.3)
	l.position = lp
	l.light_color = d["c"]
	l.omni_range = d["r"]
	l.light_energy = d["e"]
	l.omni_attenuation = 1.3
	add_child(l)
	_lights[p] = {"n": l, "e": d["e"], "f": d["f"]}


func _remove_light(p: Vector3i) -> void:
	if _lights.has(p):
		var l: OmniLight3D = _lights[p]["n"]
		l.queue_free()
		_lights.erase(p)


func _remove_lights_in_chunk(key: Vector2i) -> void:
	for p in _lights.keys():
		if (p.x >> 4) == key.x and (p.z >> 4) == key.y:
			_remove_light(p)


func _scan_lights(ch: Chunk) -> void:
	for id in LIGHT_DEFS:
		var i := ch.data.find(id, 0)
		while i != -1:
			_add_light(Vector3i(ch.cx * CS + (i & 15), i >> 8, ch.cz * CS + ((i >> 4) & 15)), id)
			i = ch.data.find(id, i + 1)


func _process(delta: float) -> void:
	world_time += delta * growth_mult
	_grow_t += delta
	if _grow_t >= 2.0:
		_grow_t = 0.0
		_grow_tick()
	_flick_t -= delta
	if _flick_t <= 0.0:
		_flick_t = 0.09
		for p in _lights:
			var e: Dictionary = _lights[p]
			if e["f"]:
				var l: OmniLight3D = e["n"]
				l.light_energy = float(e["e"]) * (0.82 + 0.3 * randf())
	_water_t += delta
	if _water_t >= 0.12:
		_water_t = 0.0
		_water_tick()


## Grows a sapling into an oak. Returns false if there is no room.
func grow_tree(p: Vector3i) -> bool:
	var below := get_block(p.x, p.y - 1, p.z)
	if below != Blocks.GRASS and below != Blocks.DIRT:
		return false
	var h := 4 + randi() % 3
	for dy in range(1, h + 2):
		var b := get_block(p.x, p.y + dy, p.z)
		if b == -1:
			return false
		if b != Blocks.AIR and b != Blocks.LEAVES and not Blocks.is_shape(b):
			return false
	for dy in range(0, h):
		set_block(p.x, p.y + dy, p.z, Blocks.LOG)
	var top := p.y + h - 1
	for dy in range(-2, 2):
		var rad := 2 if dy < 0 else 1
		for dz in range(-rad, rad + 1):
			for dx in range(-rad, rad + 1):
				if rad == 2 and absi(dx) == 2 and absi(dz) == 2:
					continue
				if get_block(p.x + dx, top + dy, p.z + dz) == Blocks.AIR:
					set_block(p.x + dx, top + dy, p.z + dz, Blocks.LEAVES)
	tree_grown.emit(p)
	return true


func count_lights_near(pos: Vector3, r: float) -> int:
	var n := 0
	for p in _lights:
		if Vector3(p.x + 0.5, p.y + 0.5, p.z + 0.5).distance_to(pos) <= r:
			n += 1
	return n


## True if any placed light is within r blocks of pos.
func near_light(pos: Vector3, r: float) -> bool:
	for p in _lights:
		if Vector3(p.x + 0.5, p.y + 0.5, p.z + 0.5).distance_to(pos) <= r:
			return true
	return false


func _grow_tick() -> void:
	for p in growth.keys():
		if growth[p] > world_time:
			continue
		var b := get_block(p.x, p.y, p.z)
		if b == -1:
			continue   # chunk not loaded yet: it keeps growing when you come back
		growth.erase(p)
		if b == Blocks.BERRY_SPROUT:
			set_block(p.x, p.y, p.z, Blocks.BERRY_BUSH)
		elif b == Blocks.SAPLING:
			if not grow_tree(p):
				growth[p] = world_time + 30.0   # no room yet, try again later


# ---------------------------------------------------------------- water flow

func _wake_water(x: int, y: int, z: int) -> void:
	for o in WAKE:
		var p := Vector3i(x + o.x, y + o.y, z + o.z)
		if not _wset.has(p):
			_wset[p] = true
			_wq.append(p)


func _replaceable(b: int) -> bool:
	return b == Blocks.AIR or Blocks.is_shape(b)


func _water_tick() -> void:
	if _wq.is_empty():
		return
	var batch := _wq
	_wq = []
	_wset.clear()
	var n := 0
	for p in batch:
		if n >= 1500:
			if not _wset.has(p):
				_wset[p] = true
				_wq.append(p)
			continue
		n += 1
		_water_step(p)


func _water_step(p: Vector3i) -> void:
	var b := get_block(p.x, p.y, p.z)
	if b < 0 or not Blocks.is_water(b):
		return
	var lv := Blocks.water_level(b)
	var below := get_block(p.x, p.y - 1, p.z)
	if b != Blocks.WATER:
		# flowing water: re-check what feeds it
		var want := 0
		var sources := 0
		if Blocks.is_water(get_block(p.x, p.y + 1, p.z)):
			want = 7
		for d in WATER_DIRS:
			var nb := get_block(p.x + d.x, p.y, p.z + d.z)
			if Blocks.is_water(nb):
				want = maxi(want, Blocks.water_level(nb) - 1)
				if nb == Blocks.WATER:
					sources += 1
		if sources >= 2 and (below == Blocks.WATER or Blocks.is_cube(below)):
			set_block(p.x, p.y, p.z, Blocks.WATER, false)   # two sources make a new source
			return
		if want <= 0:
			set_block(p.x, p.y, p.z, Blocks.AIR, false)     # lost its feed: drain
			return
		if want != lv:
			set_block(p.x, p.y, p.z, Blocks.FLOW_BASE + want, false)
			lv = want
	if below < 0:
		return
	# fall first
	if _replaceable(below) or (Blocks.is_water(below) and below != Blocks.WATER and Blocks.water_level(below) < 7):
		set_block(p.x, p.y - 1, p.z, Blocks.FLOW_BASE + 7, false)
		return
	# flowing water resting on water does not spread (no thin sheets on lakes)
	if b != Blocks.WATER and Blocks.is_water(below):
		return
	if lv <= 1:
		return
	for d in WATER_DIRS:
		var nx: int = p.x + d.x
		var nz: int = p.z + d.z
		var nb2 := get_block(nx, p.y, nz)
		if nb2 < 0:
			continue
		if _replaceable(nb2):
			set_block(nx, p.y, nz, Blocks.FLOW_BASE + lv - 1, false)
		elif Blocks.is_water(nb2) and nb2 != Blocks.WATER and Blocks.water_level(nb2) < lv - 1:
			set_block(nx, p.y, nz, Blocks.FLOW_BASE + lv - 1, false)


func _mark(key: Vector2i, sy: int) -> void:
	if sy < 0 or sy >= SECTIONS:
		return
	_dirty[Vector3i(key.x, key.y, sy)] = true


## Player edits also feed the regional World Memory counters.
func player_edit(x: int, y: int, z: int, id: int) -> bool:
	var old := get_block(x, y, z)
	if not set_block(x, y, z, id):
		return false
	player_edited.emit(x, y, z, old, id)
	var rk := Vector2i(x >> 6, z >> 6)
	var m: Dictionary = memory.get(rk, {"built": 0, "broken": 0})
	if id == Blocks.AIR:
		m["broken"] += 1
	else:
		m["built"] += 1
	memory[rk] = m
	return true


func _nbr_data(key: Vector2i) -> PackedByteArray:
	var ch: Chunk = chunks.get(key)
	if ch == null:
		return PackedByteArray()
	return ch.data


func _process_dirty() -> void:
	if _dirty.is_empty():
		return
	var hm_cache := {}
	var done := 0
	for k in _dirty.keys():
		if done >= 8:
			break
		_dirty.erase(k)
		var key := Vector2i(k.x, k.y)
		var ch: Chunk = chunks.get(key)
		if ch == null or ch.mesh_state == 0:
			continue
		if ch.mesh_state == 1:
			ch.stale = true
			continue
		if not hm_cache.has(key):
			hm_cache[key] = Mesher.heightmap(ch.data)
		var res := Mesher.build_section(ch.data, _nbr_data(key + Vector2i(-1, 0)), _nbr_data(key + Vector2i(1, 0)), _nbr_data(key + Vector2i(0, -1)), _nbr_data(key + Vector2i(0, 1)), hm_cache[key], key.x, key.y, k.z)
		_apply_section(ch, k.z, res)
		done += 1


## Numbers for the F3 debug overlay.
func debug_stats() -> Dictionary:
	return {"chunks": chunks.size(), "gen": _gen_inflight, "mesh": _mesh_inflight, "dirty": _dirty.size(),
		"water": _wq.size(), "lights": _lights.size(), "growth": growth.size(), "max_gen": max_gen, "max_mesh": max_mesh}


func is_ready_at(pos: Vector3) -> bool:
	var ch: Chunk = chunks.get(Vector2i(floori(pos.x) >> 4, floori(pos.z) >> 4))
	return ch != null and ch.mesh_state == 2


func surface_y(x: int, z: int) -> int:
	for y in range(H - 1, -1, -1):
		var b := get_block(x, y, z)
		if b > 0 and b != Blocks.LEAVES and not Blocks.is_plant(b):
			return y
	return 60


## Voxel DDA raycast. Returns {} or {"pos": Vector3i, "normal": Vector3i, "block": int}.
func raycast(origin: Vector3, dir: Vector3, max_dist: float, include_water: bool = false) -> Dictionary:
	var p := Vector3i(floori(origin.x), floori(origin.y), floori(origin.z))
	var step := Vector3i.ZERO
	var tmax := Vector3(INF, INF, INF)
	var tdelta := Vector3(INF, INF, INF)
	for i in 3:
		var d: float = dir[i]
		if d > 0.0:
			step[i] = 1
			tdelta[i] = 1.0 / d
			tmax[i] = (float(p[i] + 1) - origin[i]) / d
		elif d < 0.0:
			step[i] = -1
			tdelta[i] = -1.0 / d
			tmax[i] = (origin[i] - float(p[i])) / -d
	var normal := Vector3i.ZERO
	var t := 0.0
	while t <= max_dist:
		var b := get_block(p.x, p.y, p.z)
		if b > 0 and not Blocks.is_plant(b) and (include_water or not Blocks.is_water(b)):
			return {"pos": p, "normal": normal, "block": b, "dist": t}
		var axis := 0
		if tmax.y < tmax.x:
			axis = 1
		if tmax.z < tmax[axis]:
			axis = 2
		p[axis] += step[axis]
		t = tmax[axis]
		tmax[axis] += tdelta[axis]
		normal = Vector3i.ZERO
		normal[axis] = -step[axis]
	return {}

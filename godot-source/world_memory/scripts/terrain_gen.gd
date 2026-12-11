class_name TerrainGen
extends RefCounted
## Deterministic procedural terrain. Safe to call from worker threads (read-only after _init).

const CS := Blocks.CS
const H := Blocks.H
const SEA := Blocks.SEA

enum Biome { OCEAN, BEACH, PLAINS, FOREST, DESERT, SNOW, MOUNTAIN }
const BIOME_NAMES := ["Ocean", "Coast", "Endless Plains", "Memory Forest", "Forgotten Desert", "Frozen Silence", "Mountains"]

var seed_value := 0
var n_cont: FastNoiseLite
var n_hill: FastNoiseLite
var n_ridge: FastNoiseLite
var n_temp: FastNoiseLite
var n_moist: FastNoiseLite
var n_cave1: FastNoiseLite
var n_cave2: FastNoiseLite
var n_cavern: FastNoiseLite
var n_crystal: FastNoiseLite
var n_coal: FastNoiseLite
var n_iron: FastNoiseLite
var n_range: FastNoiseLite
var n_warp: FastNoiseLite
var n_river: FastNoiseLite
var n_width: FastNoiseLite
var n_lake: FastNoiseLite

var spawn_xz := Vector2i.ZERO
var core_xz := Vector2i.ZERO   # the Memory Core shrine
var core_y := 40


## p_clone: copy spawn and shrine positions from an existing instance instead of searching again.
func _init(p_seed: int, p_clone: TerrainGen = null) -> void:
	seed_value = p_seed
	n_cont = _mk(1, 0.0030, 4)
	n_hill = _mk(2, 0.0120, 3)
	n_ridge = _mk(3, 0.0050, 4)
	n_temp = _mk(4, 0.0022, 2)
	n_moist = _mk(5, 0.0028, 2)
	n_cave1 = _mk(6, 0.016, 1)
	n_cave2 = _mk(7, 0.016, 1)
	n_cavern = _mk(8, 0.010, 1)
	n_crystal = _mk(9, 0.085, 1)
	n_coal = _mk(10, 0.11, 1)
	n_iron = _mk(11, 0.13, 1)
	n_range = _mk(12, 0.0022, 2)
	n_warp = _mk(13, 0.004, 1)
	n_river = _mk(14, 0.0035, 2)
	n_width = _mk(15, 0.003, 1)
	n_lake = _mk(16, 0.0045, 2)
	if p_clone != null:
		spawn_xz = p_clone.spawn_xz
		core_xz = p_clone.core_xz
		core_y = p_clone.core_y
	else:
		_find_spawn()


func _mk(off: int, freq: float, octaves: int) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.seed = seed_value + off * 1013
	n.frequency = freq
	if octaves > 1:
		n.fractal_type = FastNoiseLite.FRACTAL_FBM
		n.fractal_octaves = octaves
	else:
		n.fractal_type = FastNoiseLite.FRACTAL_NONE
	return n


func _hash(x: int, z: int, salt: int) -> int:
	var h := x * 374761393 + z * 668265263 + salt * 1442695041 + seed_value * 1274126177
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return h & 0x7fffffff


func height_at(x: int, z: int) -> int:
	var c := n_cont.get_noise_2d(x, z)
	var hl := n_hill.get_noise_2d(x, z)
	var rg := n_range.get_noise_2d(x, z)
	var r := 1.0 - absf(n_ridge.get_noise_2d(x, z))
	# continents carry mountain RANGES: tall, sharp peaks only inside the range mask
	var mask := smoothstep(0.0, 0.3, c) * smoothstep(-0.15, 0.35, rg)
	var peaks := pow(r, 3.0) * 54.0 + pow(r, 1.5) * 10.0
	var h := 31.0 + c * 12.0 + hl * 4.5 + mask * peaks
	if h > 55.0:   # gentle terracing on high ground gives cliffs and shelves
		h = lerpf(h, roundf(h / 5.0) * 5.0, smoothstep(55.0, 70.0, h) * 0.35)
	if c < -0.12:
		h += (c + 0.12) * 38.0
	if h > SEA - 6.0:
		# winding rivers: zero-crossings of a domain-warped noise, widening and fading out in the mountains
		var wx := x + n_warp.get_noise_2d(x, z) * 60.0
		var wz := z + n_warp.get_noise_2d(z + 1000, x - 1000) * 60.0
		var rv := absf(n_river.get_noise_2d(wx, wz))
		var width := 0.018 + 0.02 * smoothstep(-0.2, 0.6, n_width.get_noise_2d(x, z))
		var bank := 1.0 - smoothstep(0.0, width * 2.4, rv)
		bank *= 1.0 - smoothstep(SEA + 12.0, SEA + 32.0, h)
		h = lerpf(h, SEA - 2.0, bank)
		# lakes in low basins
		var lake := smoothstep(0.52, 0.66, n_lake.get_noise_2d(x, z))
		lake *= 1.0 - smoothstep(SEA + 8.0, SEA + 24.0, h)
		h = lerpf(h, SEA - 5.0, lake)
	return clampi(int(h), 2, H - 12)


func biome_at(x: int, z: int, h: int) -> int:
	if h < SEA - 1:
		return Biome.OCEAN
	if h <= SEA + 2:
		return Biome.BEACH
	if h > 66:
		return Biome.MOUNTAIN
	var t := n_temp.get_noise_2d(x, z) - maxf(0.0, float(h - 48)) * 0.012
	var w := n_moist.get_noise_2d(x, z)
	if t > 0.28 and w < 0.15:
		return Biome.DESERT
	if t < -0.28:
		return Biome.SNOW
	if w > 0.12:
		return Biome.FOREST
	return Biome.PLAINS


func biome_name(x: int, z: int) -> String:
	return BIOME_NAMES[biome_at(x, z, height_at(x, z))]


## 0 = solid rock, 1 = tunnel, 2 = cavern.
func _cave_kind(x: int, y: int, z: int) -> int:
	if absf(n_cave1.get_noise_3d(x, y * 1.6, z)) < 0.075:
		if absf(n_cave2.get_noise_3d(x, y * 1.6, z)) < 0.075:
			return 1
	if y < 44 and n_cavern.get_noise_3d(x, y * 1.8, z) > 0.55:
		return 2
	return 0


func _is_cave(x: int, y: int, z: int) -> bool:
	return _cave_kind(x, y, z) > 0


## Returns trunk height (>0) if a tree grows in this column, else 0.
func tree_at(x: int, z: int) -> int:
	var r := _hash(x, z, 1) % 1000
	if r >= 30:
		return 0
	var h := height_at(x, z)
	var chance := 0
	match biome_at(x, z, h):
		Biome.FOREST:
			chance = 30
		Biome.PLAINS:
			chance = 3
		Biome.SNOW:
			chance = 8
	if r >= chance:
		return 0
	if h > SEA + 3 and _is_cave(x, h, z):
		return 0
	return 4 + _hash(x, z, 2) % 3


func _no_tree_near(x: int, z: int) -> bool:
	for dz in range(-2, 3):
		for dx in range(-2, 3):
			if tree_at(x + dx, z + dz) != 0:
				return false
	return true


func _find_spawn() -> void:
	var found := false
	for want in [Biome.FOREST, Biome.PLAINS]:
		for i in range(0, 700):
			var a := float(i) * 0.9
			var r := float(i) * 3.0
			var x := int(cos(a) * r)
			var z := int(sin(a) * r)
			var h := height_at(x, z)
			if h <= SEA + 4 or h > 52:
				continue
			if biome_at(x, z, h) != want:
				continue
			if not _no_tree_near(x, z):
				continue
			spawn_xz = Vector2i(x, z)
			found = true
			break
		if found:
			break
	core_xz = spawn_xz + Vector2i(10, 4)
	core_y = maxi(height_at(core_xz.x, core_xz.y), SEA + 2)


func _put(data: PackedByteArray, x0: int, z0: int, x: int, y: int, z: int, id: int, only_air := false) -> void:
	var lx := x - x0
	var lz := z - z0
	if lx < 0 or lx >= CS or lz < 0 or lz >= CS or y < 0 or y >= H:
		return
	var i := lx + lz * CS + y * CS * CS
	if only_air and data[i] != 0:
		return
	data[i] = id


func generate(cx: int, cz: int) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(CS * CS * H)
	var x0 := cx * CS
	var z0 := cz * CS

	var hcol := PackedInt32Array()
	hcol.resize(CS * CS)

	# --- terrain columns ---
	for lz in CS:
		for lx in CS:
			var wx := x0 + lx
			var wz := z0 + lz
			var h := height_at(wx, wz)
			var bi := biome_at(wx, wz, h)
			var top: int = Blocks.GRASS
			var sub: int = Blocks.DIRT
			match bi:
				Biome.OCEAN:
					top = Blocks.SAND if h > SEA - 7 else Blocks.DIRT
				Biome.BEACH, Biome.DESERT:
					top = Blocks.SAND
					sub = Blocks.SAND
				Biome.SNOW:
					top = Blocks.SNOW
				Biome.MOUNTAIN:
					top = Blocks.SNOW if h > 76 else Blocks.STONE
					sub = Blocks.STONE
			var col := lz * CS + lx
			hcol[col] = h
			var can_carve := h > SEA + 3
			for y in range(0, h + 1):
				if y > 2 and can_carve:
					var ck := _cave_kind(wx, y, wz)
					if ck > 0:
						if ck == 2 and y <= 18:
							data[col + y * 256] = Blocks.WATER   # deep caverns hold underground lakes
						continue
				var b: int = Blocks.STONE
				if y == h:
					b = top
				elif y > h - 4:
					b = sub
				elif y < 34 and n_crystal.get_noise_3d(wx, y, wz) > 0.70:
					b = Blocks.CRYSTAL   # deep memory crystals
				elif y < 70 and n_coal.get_noise_3d(wx, y, wz) > 0.72:
					b = Blocks.COAL_ORE
				elif y < 48 and n_iron.get_noise_3d(wx, y, wz) > 0.76:
					b = Blocks.IRON_ORE
				data[col + y * 256] = b
			for y in range(h + 1, SEA + 1):
				data[col + y * 256] = Blocks.WATER
			# wild berry bushes in the forest
			if bi == Biome.FOREST and h + 1 < H and data[col + h * 256] == Blocks.GRASS and _hash(wx, wz, 7) % 1000 < 14:
				data[col + (h + 1) * 256] = Blocks.BERRY_BUSH
			# flowers and tall grass
			if (bi == Biome.PLAINS or bi == Biome.FOREST) and h + 1 < H and data[col + h * 256] == Blocks.GRASS and data[col + (h + 1) * 256] == 0:
				var pr := _hash(wx, wz, 8) % 1000
				var forest := bi == Biome.FOREST
				if pr < (10 if forest else 30):
					data[col + (h + 1) * 256] = Blocks.FLOWER_RED + _hash(wx, wz, 9) % 3
				elif pr < (70 if forest else 170):
					data[col + (h + 1) * 256] = Blocks.TALL_GRASS

	# --- cave decoration: glow mushrooms and crystal stalagmites on cave floors ---
	for lz in CS:
		for lx in CS:
			var dcol := lz * CS + lx
			var top_y := mini(hcol[dcol] - 6, 44)
			for y in range(4, top_y):
				var di := dcol + y * 256
				if data[di] != 0 or not Blocks.is_cube(data[di - 256]) or data[di + 256] != 0:
					continue
				var dr := _hash3(x0 + lx, y, z0 + lz) % 1000
				if dr < 28:
					data[di] = Blocks.GLOW_MUSHROOM
				elif dr < 36:
					var sh := 1 + dr % 3
					for k in sh:
						if data[di + k * 256] == 0:
							data[di + k * 256] = Blocks.CRYSTAL

	# --- trees (scan a border so canopies cross chunk edges) ---
	for tz in range(z0 - 3, z0 + CS + 3):
		for tx in range(x0 - 3, x0 + CS + 3):
			var th := tree_at(tx, tz)
			if th == 0:
				continue
			var gh := height_at(tx, tz)
			if biome_at(tx, tz, gh) == Biome.SNOW:
				th += 3   # tall spruce
				for i in range(1, th + 1):
					_put(data, x0, z0, tx, gh + i, tz, Blocks.LOG)
				for k in range(0, th):
					var ly := gh + th + 1 - k
					if ly <= gh + 2:
						continue
					var sr := mini((k + 1) / 2, 3)
					for dz in range(-sr, sr + 1):
						for dx in range(-sr, sr + 1):
							if sr == 3 and absi(dx) == 3 and absi(dz) == 3:
								continue
							_put(data, x0, z0, tx + dx, ly, tz + dz, Blocks.LEAVES, true)
				continue
			if th >= 6:
				th += 1   # a few big oaks
			for i in range(1, th + 1):
				_put(data, x0, z0, tx, gh + i, tz, Blocks.LOG)
			var top_y := gh + th
			var wide := th >= 6
			for dy in range(-2, 2):
				var rad := 2 if dy < 0 else 1
				if wide and dy < 0:
					rad = 3 if dy == -1 else 2
				for dz in range(-rad, rad + 1):
					for dx in range(-rad, rad + 1):
						if rad >= 2 and absi(dx) == rad and absi(dz) == rad:
							continue
						_put(data, x0, z0, tx + dx, top_y + dy, tz + dz, Blocks.LEAVES, true)

	_place_shrine(data, x0, z0)
	var lm := landmark_in_cell(floori(x0 / float(CELL)), floori(z0 / float(CELL)))
	if not lm.is_empty():
		_place_landmark(data, x0, z0, lm)
	var rn := ruin_in_cell(floori(x0 / float(RCELL)), floori(z0 / float(RCELL)))
	if not rn.is_empty():
		_place_ruin(data, x0, z0, rn)
	return data


## The starting Memory Core shrine: stone platform, four pillars, glowing crystal.
func _place_shrine(data: PackedByteArray, x0: int, z0: int) -> void:
	if core_xz.x + 3 < x0 or core_xz.x - 3 >= x0 + CS or core_xz.y + 3 < z0 or core_xz.y - 3 >= z0 + CS:
		return
	for dz in range(-3, 4):
		for dx in range(-3, 4):
			var x := core_xz.x + dx
			var z := core_xz.y + dz
			var gh := height_at(x, z)
			for y in range(mini(gh, core_y), core_y):
				_put(data, x0, z0, x, y, z, Blocks.STONE)
			_put(data, x0, z0, x, core_y, z, Blocks.BRICK)
			for y in range(core_y + 1, core_y + 12):
				_put(data, x0, z0, x, y, z, Blocks.AIR)
	for sx in [-3, 3]:
		for sz in [-3, 3]:
			for i in range(1, 5):
				_put(data, x0, z0, core_xz.x + sx, core_y + i, core_xz.y + sz, Blocks.BRICK)
			_put(data, x0, z0, core_xz.x + sx, core_y + 5, core_xz.y + sz, Blocks.TORCH)
	_put(data, x0, z0, core_xz.x, core_y + 1, core_xz.y, Blocks.BRICK)
	_put(data, x0, z0, core_xz.x, core_y + 2, core_xz.y, Blocks.CRYSTAL)


# ====================================================================== landmarks
# One landmark may stand in each 160x160 cell (always fully inside its cell), so a chunk
# only ever needs to look at its own cell.

const CELL := 160
enum Landmark { GIANT_TREE, TOWER, BRIDGE, SPIRE }
const LANDMARK_NAMES := ["Giant Tree", "Ancient Tower", "Ruined Bridge", "Crystal Spire"]


func landmark_in_cell(ci: int, cj: int) -> Dictionary:
	var hh := _hash(ci, cj, 77)
	if hh % 100 >= 72:
		return {}
	var lx := ci * CELL + 28 + _hash(ci, cj, 78) % (CELL - 56)
	var lz := cj * CELL + 28 + _hash(ci, cj, 79) % (CELL - 56)
	if absi(lx - core_xz.x) < 50 and absi(lz - core_xz.y) < 50:
		return {}
	var h := height_at(lx, lz)
	if h <= SEA + 1:
		return {}
	var bi := biome_at(lx, lz, h)
	var roll := (hh / 100) % 100
	var t := Landmark.SPIRE
	if (bi == Biome.FOREST or bi == Biome.PLAINS) and roll < 35:
		t = Landmark.GIANT_TREE
	elif roll < 62:
		t = Landmark.TOWER
	elif roll < 82:
		t = Landmark.BRIDGE
	return {"type": t, "x": lx, "z": lz, "y": h, "cell": Vector2i(ci, cj), "seed": hh}


## Landmark within r blocks of (x, z), or {}.
func landmark_near(x: int, z: int, r: float) -> Dictionary:
	var ci := floori(x / float(CELL))
	var cj := floori(z / float(CELL))
	for dj in range(-1, 2):
		for di in range(-1, 2):
			var lm := landmark_in_cell(ci + di, cj + dj)
			if not lm.is_empty() and Vector2(lm["x"] - x, lm["z"] - z).length() <= r:
				return lm
	return {}


## Nearest landmark farther than 25 blocks away (so repeated use cycles outward).
func find_landmark(pos: Vector2i, rings: int, exclude: Dictionary = {}) -> Dictionary:
	var ci := floori(pos.x / float(CELL))
	var cj := floori(pos.y / float(CELL))
	var best := {}
	var bd := INF
	for dj in range(-rings, rings + 1):
		for di in range(-rings, rings + 1):
			var lm := landmark_in_cell(ci + di, cj + dj)
			if lm.is_empty() or exclude.has(lm["cell"]):
				continue
			var d := Vector2(lm["x"] - pos.x, lm["z"] - pos.y).length()
			if d > 25.0 and d < bd:
				bd = d
				best = lm
	return best


func _hash3(x: int, y: int, z: int) -> int:
	var h := x * 374761393 + y * 668265263 + z * 1274126177 + seed_value * 1013904223
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return h & 0x7fffffff


func _fill(data: PackedByteArray, x0: int, z0: int, ax: int, ay: int, az: int, bx: int, by: int, bz: int, id: int, only_air := false) -> void:
	var xa := maxi(ax, x0)
	var xb := mini(bx, x0 + CS - 1)
	var za := maxi(az, z0)
	var zb := mini(bz, z0 + CS - 1)
	var ya := maxi(ay, 0)
	var yb := mini(by, H - 1)
	if xa > xb or za > zb or ya > yb:
		return
	for y in range(ya, yb + 1):
		for z in range(za, zb + 1):
			for x in range(xa, xb + 1):
				var i := (x - x0) + (z - z0) * CS + y * CS * CS
				if only_air and data[i] != 0:
					continue
				data[i] = id


func _place_landmark(data: PackedByteArray, x0: int, z0: int, lm: Dictionary) -> void:
	# skip quickly when the chunk is nowhere near
	if lm["x"] + 20 < x0 or lm["x"] - 20 >= x0 + CS or lm["z"] + 20 < z0 or lm["z"] - 20 >= z0 + CS:
		return
	match lm["type"]:
		Landmark.GIANT_TREE:
			_lm_giant_tree(data, x0, z0, lm)
		Landmark.TOWER:
			_lm_tower(data, x0, z0, lm)
		Landmark.BRIDGE:
			_lm_bridge(data, x0, z0, lm)
		Landmark.SPIRE:
			_lm_spire(data, x0, z0, lm)


func _ellipsoid(data: PackedByteArray, x0: int, z0: int, cx: int, cy: int, cz: int, rx: float, ry: float, rz: float, id: int) -> void:
	for y in range(cy - int(ry), cy + int(ry) + 1):
		for z in range(maxi(cz - int(rz), z0), mini(cz + int(rz), z0 + CS - 1) + 1):
			for x in range(maxi(cx - int(rx), x0), mini(cx + int(rx), x0 + CS - 1) + 1):
				var e := pow((x - cx) / rx, 2.0) + pow((y - cy) / ry, 2.0) + pow((z - cz) / rz, 2.0)
				var n := float(_hash3(x, y, z) % 100) / 100.0
				if e < 0.82 + n * 0.18 - (0.1 if y < cy - ry * 0.4 else 0.0):
					_put(data, x0, z0, x, y, z, id, true)


func _lm_giant_tree(data: PackedByteArray, x0: int, z0: int, lm: Dictionary) -> void:
	var tx: int = lm["x"]
	var tz: int = lm["z"]
	var gy: int = lm["y"]
	var sd: int = lm["seed"]
	var th := 32 + sd % 8
	for y in range(gy - 3, gy + th):
		var rad := 3.4 if y < gy else 3.4 - 1.2 * float(y - gy) / float(th)
		for dz in range(-4, 5):
			for dx in range(-4, 5):
				if dx * dx + dz * dz <= rad * rad:
					_put(data, x0, z0, tx + dx, y, tz + dz, Blocks.LOG)
	for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		for d in range(3, 9):
			for dw in range(-1, 2):
				var rx: int = tx + dir.x * d + (dw if dir.x == 0 else 0)
				var rz: int = tz + dir.y * d + (dw if dir.y == 0 else 0)
				_fill(data, x0, z0, rx, gy - 2, rz, rx, gy + maxi(1, 6 - d), rz, Blocks.LOG)
	var top := gy + th + 2
	_ellipsoid(data, x0, z0, tx, top, tz, 13.0, 8.0, 13.0, Blocks.LEAVES)
	_ellipsoid(data, x0, z0, tx + 8, top - 3, tz + 6, 8.0, 5.0, 8.0, Blocks.LEAVES)
	_ellipsoid(data, x0, z0, tx - 8, top - 3, tz + 5, 8.0, 5.0, 8.0, Blocks.LEAVES)
	_ellipsoid(data, x0, z0, tx + 5, top - 3, tz - 8, 8.0, 5.0, 8.0, Blocks.LEAVES)
	_ellipsoid(data, x0, z0, tx - 6, top - 4, tz - 7, 7.0, 4.0, 7.0, Blocks.LEAVES)


func _lm_tower(data: PackedByteArray, x0: int, z0: int, lm: Dictionary) -> void:
	var cx: int = lm["x"]
	var cz: int = lm["z"]
	var gy: int = lm["y"]
	var sd: int = lm["seed"]
	var r := 5
	var ht := 24 + sd % 8
	_fill(data, x0, z0, cx - r - 1, gy - 10, cz - r - 1, cx + r + 1, gy, cz + r + 1, Blocks.BRICK)
	_fill(data, x0, z0, cx - r, gy + 1, cz - r, cx + r, gy + ht, cz + r, Blocks.BRICK)
	_fill(data, x0, z0, cx - r + 1, gy + 1, cz - r + 1, cx + r - 1, gy + ht, cz + r - 1, Blocks.AIR)
	# deck with a small parapet
	_fill(data, x0, z0, cx - r - 1, gy + ht, cz - r - 1, cx + r + 1, gy + ht, cz + r + 1, Blocks.BRICK)
	for i in range(-r - 1, r + 2, 2):
		_fill(data, x0, z0, cx + i, gy + ht + 1, cz - r - 1, cx + i, gy + ht + 1, cz - r - 1, Blocks.BRICK)
		_fill(data, x0, z0, cx + i, gy + ht + 1, cz + r + 1, cx + i, gy + ht + 1, cz + r + 1, Blocks.BRICK)
		_fill(data, x0, z0, cx - r - 1, gy + ht + 1, cz + i, cx - r - 1, gy + ht + 1, cz + i, Blocks.BRICK)
		_fill(data, x0, z0, cx + r + 1, gy + ht + 1, cz + i, cx + r + 1, gy + ht + 1, cz + i, Blocks.BRICK)
	# spiral stairs hugging the inner wall (ring of the 9x9 shaft), one block higher per cell
	var ring: Array = []
	var ir := r - 1
	for i in range(-ir, ir + 1):
		ring.append(Vector2i(cx + i, cz - ir))
	for i in range(-ir + 1, ir + 1):
		ring.append(Vector2i(cx + ir, cz + i))
	for i in range(ir - 1, -ir - 1, -1):
		ring.append(Vector2i(cx + i, cz + ir))
	for i in range(ir - 1, -ir, -1):
		ring.append(Vector2i(cx - ir, cz + i))
	# open the deck above the last few steps so you can climb out
	for k in range(ht - 5, ht - 1):
		var cell: Vector2i = ring[k % ring.size()]
		_fill(data, x0, z0, cell.x, gy + ht, cell.y, cell.x, gy + ht, cell.y, Blocks.AIR)
	for k in range(0, ht - 1):
		var cell2: Vector2i = ring[k % ring.size()]
		_fill(data, x0, z0, cell2.x, gy + 1 + k, cell2.y, cell2.x, gy + 1 + k, cell2.y, Blocks.BRICK)
	# door and windows
	_fill(data, x0, z0, cx - 1, gy + 1, cz + r, cx + 1, gy + 3, cz + r, Blocks.AIR)
	for wy in [gy + 9, gy + 17, gy + 25]:
		if wy < gy + ht - 1:
			_fill(data, x0, z0, cx, wy, cz + r, cx, wy + 1, cz + r, Blocks.AIR)
			_fill(data, x0, z0, cx, wy, cz - r, cx, wy + 1, cz - r, Blocks.AIR)
			_fill(data, x0, z0, cx + r, wy, cz, cx + r, wy + 1, cz, Blocks.AIR)
			_fill(data, x0, z0, cx - r, wy, cz, cx - r, wy + 1, cz, Blocks.AIR)
	# beacon on top
	_fill(data, x0, z0, cx, gy + ht + 1, cz, cx, gy + ht + 2, cz, Blocks.BRICK)
	_fill(data, x0, z0, cx, gy + ht + 3, cz, cx, gy + ht + 3, cz, Blocks.CRYSTAL)
	for corner in [Vector2i(-r - 1, -r - 1), Vector2i(r + 1, -r - 1), Vector2i(-r - 1, r + 1), Vector2i(r + 1, r + 1)]:
		_fill(data, x0, z0, cx + corner.x, gy + ht + 2, cz + corner.y, cx + corner.x, gy + ht + 2, cz + corner.y, Blocks.TORCH)


func _lm_bridge(data: PackedByteArray, x0: int, z0: int, lm: Dictionary) -> void:
	var bx: int = lm["x"]
	var bz: int = lm["z"]
	var gy: int = lm["y"]
	var sd: int = lm["seed"]
	var deck_y := gy + 12
	for seg in range(-15, 15, 2):
		if absi(seg) > 3 and _hash(seg, sd, 91) % 100 < 22:
			continue   # a collapsed section
		_fill(data, x0, z0, bx + seg, deck_y, bz - 1, bx + seg + 1, deck_y, bz + 1, Blocks.BRICK)
		if seg % 4 == 0:
			_fill(data, x0, z0, bx + seg, deck_y + 1, bz - 1, bx + seg, deck_y + 1, bz - 1, Blocks.BRICK)
			_fill(data, x0, z0, bx + seg, deck_y + 1, bz + 1, bx + seg, deck_y + 1, bz + 1, Blocks.BRICK)
	for px in [-12, -4, 4, 12]:
		if _hash(px, sd, 92) % 100 < 25:
			continue
		_fill(data, x0, z0, bx + px - 1, gy - 12, bz - 1, bx + px + 1, deck_y - 1, bz + 1, Blocks.BRICK)
	# a worn ramp climbs the east end
	for i in range(1, 13):
		if _hash(i, sd, 93) % 100 < 12:
			continue
		_fill(data, x0, z0, bx + 15 + i, deck_y - i - 5, bz - 1, bx + 15 + i, deck_y - i, bz + 1, Blocks.BRICK)


func _lm_spire(data: PackedByteArray, x0: int, z0: int, lm: Dictionary) -> void:
	var cx: int = lm["x"]
	var cz: int = lm["z"]
	var gy: int = lm["y"]
	var sd: int = lm["seed"]
	_crystal_cone(data, x0, z0, cx, cz, gy - 2, 30 + sd % 10, 7.0)
	for i in 5:
		var ang := float(i) * 1.26 + float(sd % 100) * 0.1
		var sx := cx + int(cos(ang) * 9.0)
		var sz := cz + int(sin(ang) * 9.0)
		var sh := 8 + _hash(i, sd, 95) % 7
		_crystal_cone(data, x0, z0, sx, sz, gy - 2, sh, 2.6)


func _crystal_cone(data: PackedByteArray, x0: int, z0: int, cx: int, cz: int, base_y: int, height: int, radius: float) -> void:
	for y in range(base_y, base_y + height):
		var t := float(y - base_y) / float(height)
		var rad := radius * pow(1.0 - t, 1.4)
		var ri := int(radius) + 1
		for z in range(maxi(cz - ri, z0), mini(cz + ri, z0 + CS - 1) + 1):
			for x in range(maxi(cx - ri, x0), mini(cx + ri, x0 + CS - 1) + 1):
				var d := sqrt(float((x - cx) * (x - cx) + (z - cz) * (z - cz)))
				var jag := float(_hash3(x, y, z) % 100) / 100.0
				if d <= rad - jag * 0.9 + 0.6:
					_put(data, x0, z0, x, y, z, Blocks.CRYSTAL)


# ====================================================================== buried halls
# One buried hall per 96x96 cell (55% of cells), deep in the rock, reached from the surface by a
# brick well whose spiral stairs lead down a shaft and along a corridor into the hall.

const RCELL := 96


func ruin_in_cell(ci: int, cj: int) -> Dictionary:
	var hh := _hash(ci, cj, 177)
	if hh % 100 >= 55:
		return {}
	var rx := ci * RCELL + 26 + _hash(ci, cj, 178) % (RCELL - 52)
	var rz := cj * RCELL + 26 + _hash(ci, cj, 179) % (RCELL - 52)
	if absi(rx - core_xz.x) < 40 and absi(rz - core_xz.y) < 40:
		return {}
	var h := height_at(rx, rz)
	if h <= SEA + 3:
		return {}
	var cy := clampi(h - 24, 12, 34)
	var hs := height_at(rx - 16, rz)
	if h - cy < 12 or hs - cy < 10 or hs <= SEA + 2:
		return {}
	return {"x": rx, "z": rz, "y": cy, "cell": Vector2i(ci, cj), "seed": hh, "top": hs}


## The hall whose interior contains (x, y, z), or {}.
func ruin_near(x: int, y: int, z: int) -> Dictionary:
	var ci := floori(x / float(RCELL))
	var cj := floori(z / float(RCELL))
	for dj in range(-1, 2):
		for di in range(-1, 2):
			var rn := ruin_in_cell(ci + di, cj + dj)
			if rn.is_empty():
				continue
			if absi(x - int(rn["x"])) <= 8 and absi(z - int(rn["z"])) <= 6 and absi(y - (int(rn["y"]) + 2)) <= 8:
				return rn
	return {}


func find_ruin(pos: Vector2i, rings: int, exclude: Dictionary = {}) -> Dictionary:
	var ci := floori(pos.x / float(RCELL))
	var cj := floori(pos.y / float(RCELL))
	var best := {}
	var bd := INF
	for dj in range(-rings, rings + 1):
		for di in range(-rings, rings + 1):
			var rn := ruin_in_cell(ci + di, cj + dj)
			if rn.is_empty() or exclude.has(rn["cell"]):
				continue
			var d := Vector2(rn["x"] - pos.x, rn["z"] - pos.y).length()
			if d < bd:
				bd = d
				best = rn
	return best


func _place_ruin(data: PackedByteArray, x0: int, z0: int, rn: Dictionary) -> void:
	var rx: int = rn["x"]
	var rz: int = rn["z"]
	var cy: int = rn["y"]
	var sd: int = rn["seed"]
	if rx + 12 < x0 or rx - 22 >= x0 + CS or rz + 8 < z0 or rz - 8 >= z0 + CS:
		return
	# the hall: brick shell, empty inside, a row of pillars topped with glowing crystal, a pedestal in the middle
	_fill(data, x0, z0, rx - 8, cy - 1, rz - 6, rx + 8, cy + 7, rz + 6, Blocks.BRICK)
	_fill(data, x0, z0, rx - 7, cy, rz - 5, rx + 7, cy + 6, rz + 5, Blocks.AIR)
	for px in [-4, 0, 4]:
		for sz in [-3, 3]:
			_fill(data, x0, z0, rx + px, cy, rz + sz, rx + px, cy + 4, rz + sz, Blocks.BRICK)
			_fill(data, x0, z0, rx + px, cy + 5, rz + sz, rx + px, cy + 5, rz + sz, Blocks.CRYSTAL)
	_fill(data, x0, z0, rx, cy, rz, rx, cy, rz, Blocks.BRICK)
	_fill(data, x0, z0, rx, cy + 1, rz, rx, cy + 1, rz, Blocks.CRYSTAL)
	for i in 14:
		var bx := rx - 6 + _hash3(i, sd, 1) % 13
		var bz := rz - 4 + _hash3(i, sd, 2) % 9
		_put(data, x0, z0, bx, cy, bz, Blocks.BRICK, true)   # fallen rubble
	# corridor west of the hall
	_fill(data, x0, z0, rx - 13, cy - 1, rz - 2, rx - 8, cy + 3, rz + 2, Blocks.BRICK)
	_fill(data, x0, z0, rx - 12, cy, rz - 1, rx - 8, cy + 2, rz + 1, Blocks.AIR)
	# the well: a 7x7 brick shaft with spiral stairs up to the surface
	var sx := rx - 16
	var hs := height_at(sx, rz)
	_fill(data, x0, z0, sx - 3, cy - 1, rz - 3, sx + 3, hs, rz + 3, Blocks.BRICK)
	_fill(data, x0, z0, sx - 2, cy, rz - 2, sx + 2, hs + 3, rz + 2, Blocks.AIR)
	_fill(data, x0, z0, sx + 3, cy, rz - 1, sx + 3, cy + 2, rz + 1, Blocks.AIR)   # door from the corridor into the shaft
	var ring: Array = []
	for dz in range(-2, 3):
		for dx in range(-2, 3):
			if maxi(absi(dx), absi(dz)) == 2:
				ring.append(Vector2i(dx, dz))
	ring.sort_custom(func(a, b): return fposmod(atan2(a.y, a.x), TAU) < fposmod(atan2(b.y, b.x), TAU))
	for k in range(0, hs - cy + 1):
		var c: Vector2i = ring[k % ring.size()]
		_fill(data, x0, z0, sx + c.x, cy + k, rz + c.y, sx + c.x, cy + k, rz + c.y, Blocks.BRICK)
	# glowing crystals on the rim so the well can be spotted from afar at night
	for corner in [Vector2i(-3, -3), Vector2i(3, -3), Vector2i(-3, 3), Vector2i(3, 3)]:
		_fill(data, x0, z0, sx + corner.x, hs + 1, rz + corner.y, sx + corner.x, hs + 1, rz + corner.y, Blocks.CRYSTAL)

class_name Mesher
extends RefCounted
## Builds textured mesh arrays (with per-vertex ambient occlusion) for one 16x16x16 chunk section.
## Pure functions, thread-safe. Godot front faces are clockwise, so every quad is clockwise from outside.
## Three surfaces: solid (lit), water (transparent), glow (unshaded: crystals and flames).

const CS := Blocks.CS
const H := Blocks.H

const FACE_N := [
	Vector3i(0, 1, 0), Vector3i(0, -1, 0),
	Vector3i(1, 0, 0), Vector3i(-1, 0, 0),
	Vector3i(0, 0, 1), Vector3i(0, 0, -1),
]

# Side faces are ordered: top-left, top-right, bottom-right, bottom-left.
const FACE_V := [
	[Vector3(0, 1, 0), Vector3(1, 1, 0), Vector3(1, 1, 1), Vector3(0, 1, 1)],  # +Y
	[Vector3(0, 0, 1), Vector3(1, 0, 1), Vector3(1, 0, 0), Vector3(0, 0, 0)],  # -Y
	[Vector3(1, 1, 1), Vector3(1, 1, 0), Vector3(1, 0, 0), Vector3(1, 0, 1)],  # +X
	[Vector3(0, 1, 0), Vector3(0, 1, 1), Vector3(0, 0, 1), Vector3(0, 0, 0)],  # -X
	[Vector3(0, 1, 1), Vector3(1, 1, 1), Vector3(1, 0, 1), Vector3(0, 0, 1)],  # +Z
	[Vector3(1, 1, 0), Vector3(0, 1, 0), Vector3(0, 0, 0), Vector3(1, 0, 0)],  # -Z
]

const FACE_SHADE := [1.0, 0.7, 0.88, 0.88, 0.8, 0.8]
const AO_TABLE := [1.0, 0.82, 0.66, 0.5]

const FLAME := Color(1.0, 0.72, 0.22)
const FLAME_HOT := Color(1.0, 0.5, 0.12)
const IRON := Color(0.22, 0.22, 0.25)
const LANTERN_GLOW := Color(1.0, 0.84, 0.46)
const RED := Color(0.85, 0.12, 0.2)

static var _s1: Array = []
static var _s2: Array = []


## Precomputes, for every face vertex, the two side directions used for ambient occlusion.
static func _static_init() -> void:
	for f in 6:
		var n: Vector3i = FACE_N[f]
		var a1: Array = []
		var a2: Array = []
		for k in 4:
			var p: Vector3 = FACE_V[f][k]
			var comps: Array = []
			if n.x == 0:
				comps.append(Vector3i(int(p.x) * 2 - 1, 0, 0))
			if n.y == 0:
				comps.append(Vector3i(0, int(p.y) * 2 - 1, 0))
			if n.z == 0:
				comps.append(Vector3i(0, 0, int(p.z) * 2 - 1))
			a1.append(comps[0])
			a2.append(comps[1])
		_s1.append(a1)
		_s2.append(a2)


class Surf:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()

	func quad(p: Array, nrm: Vector3, cols: Array, uvs: Array, flip: bool) -> void:
		var i := v.size()
		for k in 4:
			v.append(p[k])
			n.append(nrm)
			c.append(cols[k])
			uv.append(uvs[k])
		if flip:
			idx.append_array(PackedInt32Array([i + 1, i + 2, i + 3, i + 1, i + 3, i]))
		else:
			idx.append_array(PackedInt32Array([i, i + 1, i + 2, i, i + 2, i + 3]))

	func pack() -> Array:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_COLOR] = c
		arr[Mesh.ARRAY_TEX_UV] = uv
		arr[Mesh.ARRAY_INDEX] = idx
		return arr


## Per column: [0..255] first open-sky Y (logs, leaves, water and small blocks don't block),
## [256..511] first Y above ANY solid (leaves count) = canopy height.
static func heightmap(data: PackedByteArray) -> PackedInt32Array:
	var hm := PackedInt32Array()
	hm.resize(CS * CS * 2)
	for i in CS * CS:
		var y := H - 1
		var canopy := -1
		while y >= 0:
			var b: int = data[i + y * 256]
			if b != 0 and not Blocks.is_water(b) and not Blocks.is_shape(b):
				if canopy < 0:
					canopy = y + 1
				if b != Blocks.LEAVES and b != Blocks.LOG:
					break
			y -= 1
		hm[i] = y + 1
		hm[CS * CS + i] = canopy if canopy >= 0 else y + 1
	return hm


static func _blk(data: PackedByteArray, nnx: PackedByteArray, npx: PackedByteArray, nnz: PackedByteArray, npz: PackedByteArray, x: int, y: int, z: int) -> int:
	if y < 0:
		return Blocks.STONE
	if y >= H:
		return 0
	if x < 0:
		if nnx.is_empty() or z < 0 or z >= CS:
			return 0
		return nnx[15 + z * CS + y * 256]
	if x >= CS:
		if npx.is_empty() or z < 0 or z >= CS:
			return 0
		return npx[z * CS + y * 256]
	if z < 0:
		if nnz.is_empty():
			return 0
		return nnz[x + 15 * CS + y * 256]
	if z >= CS:
		if npz.is_empty():
			return 0
		return npz[x + y * 256]
	return data[x + z * CS + y * 256]


static func tile_for(b: int, f: int) -> int:
	match b:
		Blocks.GRASS:
			return 1 if f == 0 else (3 if f == 1 else 2)
		Blocks.DIRT:
			return 3
		Blocks.STONE:
			return 4
		Blocks.SAND:
			return 5
		Blocks.LOG:
			return 7 if f < 2 else 6
		Blocks.LEAVES:
			return 8
		Blocks.SNOW:
			return 9
		Blocks.PLANKS:
			return 10
		Blocks.BRICK:
			return 11
		Blocks.CRYSTAL:
			return 12
		Blocks.COAL_ORE:
			return 13
		Blocks.IRON_ORE:
			return 14
	return 0


static func tile_uvs(tile: int, rot: int) -> Array:
	var tw := 1.0 / Atlas.COLS
	var th := 1.0 / Atlas.ROWS
	var u0 := float(tile % Atlas.COLS) * tw + 0.002
	var v0 := float(floori(tile / float(Atlas.COLS))) * th + 0.002
	var u1 := u0 + tw - 0.004
	var v1 := v0 + th - 0.004
	var cr := [Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v1)]
	return [cr[rot & 3], cr[(1 + rot) & 3], cr[(2 + rot) & 3], cr[(3 + rot) & 3]]


static func _box(s: Surf, mn: Vector3, mx: Vector3, tint: Color, off: Vector3, light: float, tile: int = 0) -> void:
	var sz := mx - mn
	var lin := tint.srgb_to_linear()
	var uvs := tile_uvs(tile, 0)
	for f in 6:
		var fv: Array = FACE_V[f]
		var p: Array = []
		for k in 4:
			var v: Vector3 = fv[k]
			p.append(mn + v * sz + off)
		var sh: float = FACE_SHADE[f] * light
		var col := Color(lin.r * sh, lin.g * sh, lin.b * sh, 1.0)
		s.quad(p, Vector3(FACE_N[f]), [col, col, col, col], uvs, false)


## Small shaped blocks. Flames/lamps go to the unshaded glow surface.
static func _shape(b: int, solid: Surf, glow: Surf, off: Vector3, light: float) -> void:
	match b:
		Blocks.TORCH:
			_box(solid, Vector3(0.43, 0.0, 0.43), Vector3(0.57, 0.6, 0.57), Color.WHITE, off, light, 6)
			_box(glow, Vector3(0.38, 0.6, 0.38), Vector3(0.62, 0.84, 0.62), FLAME, off, 1.0)
		Blocks.CAMPFIRE:
			_box(solid, Vector3(0.08, 0.0, 0.18), Vector3(0.92, 0.2, 0.36), Color.WHITE, off, light, 6)
			_box(solid, Vector3(0.08, 0.0, 0.64), Vector3(0.92, 0.2, 0.82), Color.WHITE, off, light, 6)
			_box(solid, Vector3(0.18, 0.2, 0.08), Vector3(0.36, 0.38, 0.92), Color.WHITE, off, light, 6)
			_box(glow, Vector3(0.28, 0.2, 0.28), Vector3(0.72, 0.62, 0.72), FLAME_HOT, off, 1.0)
			_box(glow, Vector3(0.38, 0.62, 0.38), Vector3(0.62, 0.86, 0.62), FLAME, off, 1.0)
		Blocks.LANTERN_HANG:
			_box(solid, Vector3(0.47, 0.77, 0.47), Vector3(0.53, 1.0, 0.53), IRON, off, light)
			_box(solid, Vector3(0.28, 0.7, 0.28), Vector3(0.72, 0.77, 0.72), IRON, off, light)
			_box(solid, Vector3(0.28, 0.18, 0.28), Vector3(0.72, 0.25, 0.72), IRON, off, light)
			_box(glow, Vector3(0.34, 0.25, 0.34), Vector3(0.66, 0.7, 0.66), LANTERN_GLOW, off, 1.0)
		Blocks.WALL_TORCH_PX, Blocks.WALL_TORCH_NX, Blocks.WALL_TORCH_PZ, Blocks.WALL_TORCH_NZ:
			_wbox(solid, Vector3(0.84, 0.28, 0.44), Vector3(1.0, 0.38, 0.56), b, Color.WHITE, off, light, 6)
			_wbox(solid, Vector3(0.72, 0.3, 0.44), Vector3(0.86, 0.62, 0.56), b, Color.WHITE, off, light, 6)
			_wbox(solid, Vector3(0.62, 0.58, 0.44), Vector3(0.76, 0.86, 0.56), b, Color.WHITE, off, light, 6)
			_wbox(glow, Vector3(0.57, 0.86, 0.39), Vector3(0.81, 1.0, 0.61), b, FLAME, off, 1.0, 0)
		Blocks.BERRY_BUSH:
			_box(solid, Vector3(0.12, 0.0, 0.12), Vector3(0.88, 0.55, 0.88), Color.WHITE, off, light, 8)
			_box(solid, Vector3(0.25, 0.25, 0.84), Vector3(0.37, 0.37, 0.96), RED, off, light)
			_box(solid, Vector3(0.6, 0.35, 0.04), Vector3(0.72, 0.47, 0.16), RED, off, light)
			_box(solid, Vector3(0.04, 0.2, 0.3), Vector3(0.16, 0.32, 0.42), RED, off, light)
			_box(solid, Vector3(0.84, 0.4, 0.55), Vector3(0.96, 0.52, 0.67), RED, off, light)
			_box(solid, Vector3(0.45, 0.5, 0.45), Vector3(0.57, 0.62, 0.57), RED, off, light)
		Blocks.GLOW_MUSHROOM:
			_box(solid, Vector3(0.45, 0.0, 0.45), Vector3(0.55, 0.28, 0.55), Color(0.85, 0.85, 0.9), off, light)
			_box(glow, Vector3(0.28, 0.28, 0.28), Vector3(0.72, 0.46, 0.72), Color(0.30, 0.95, 0.85), off, 1.0)
			_box(solid, Vector3(0.66, 0.0, 0.5), Vector3(0.74, 0.14, 0.58), Color(0.85, 0.85, 0.9), off, light)
			_box(glow, Vector3(0.58, 0.14, 0.42), Vector3(0.82, 0.26, 0.66), Color(0.65, 0.45, 1.0), off, 1.0)
		Blocks.TALL_GRASS:
			_box(solid, Vector3(0.18, 0.0, 0.22), Vector3(0.26, 0.55, 0.30), Color.WHITE, off, light, 1)
			_box(solid, Vector3(0.55, 0.0, 0.30), Vector3(0.63, 0.70, 0.38), Color.WHITE, off, light, 1)
			_box(solid, Vector3(0.35, 0.0, 0.62), Vector3(0.43, 0.45, 0.70), Color.WHITE, off, light, 1)
			_box(solid, Vector3(0.68, 0.0, 0.64), Vector3(0.76, 0.50, 0.72), Color.WHITE, off, light, 1)
		Blocks.FLOWER_RED, Blocks.FLOWER_YELLOW, Blocks.FLOWER_BLUE:
			_box(solid, Vector3(0.47, 0.0, 0.47), Vector3(0.53, 0.38, 0.53), Color(0.30, 0.55, 0.20), off, light)
			_box(solid, Vector3(0.36, 0.38, 0.36), Vector3(0.64, 0.56, 0.64), Blocks.COLORS[b], off, light)
			_box(solid, Vector3(0.44, 0.56, 0.44), Vector3(0.56, 0.62, 0.56), Color(0.95, 0.85, 0.3), off, light)
		Blocks.SAPLING:
			_box(solid, Vector3(0.46, 0.0, 0.46), Vector3(0.54, 0.4, 0.54), Color.WHITE, off, light, 6)
			_box(solid, Vector3(0.28, 0.32, 0.28), Vector3(0.72, 0.68, 0.72), Color.WHITE, off, light, 8)
		Blocks.BERRY_SPROUT:
			_box(solid, Vector3(0.38, 0.0, 0.38), Vector3(0.62, 0.28, 0.62), Color.WHITE, off, light, 8)
		Blocks.LANTERN:
			_box(solid, Vector3(0.26, 0.0, 0.26), Vector3(0.74, 0.07, 0.74), IRON, off, light)
			_box(solid, Vector3(0.26, 0.5, 0.26), Vector3(0.74, 0.57, 0.74), IRON, off, light)
			_box(solid, Vector3(0.44, 0.57, 0.44), Vector3(0.56, 0.72, 0.56), IRON, off, light)
			_box(glow, Vector3(0.32, 0.07, 0.32), Vector3(0.68, 0.5, 0.68), LANTERN_GLOW, off, 1.0)


## Wall torches are modelled for a wall on the +X side, then mapped to the other three walls.
static func _wt(p: Vector3, id: int) -> Vector3:
	match id:
		Blocks.WALL_TORCH_NX:
			return Vector3(1.0 - p.x, p.y, p.z)
		Blocks.WALL_TORCH_PZ:
			return Vector3(p.z, p.y, p.x)
		Blocks.WALL_TORCH_NZ:
			return Vector3(p.z, p.y, 1.0 - p.x)
	return p


static func _wbox(s: Surf, a: Vector3, b: Vector3, id: int, tint: Color, off: Vector3, light: float, tile: int) -> void:
	var a2 := _wt(a, id)
	var b2 := _wt(b, id)
	var mn := Vector3(minf(a2.x, b2.x), minf(a2.y, b2.y), minf(a2.z, b2.z))
	var mx := Vector3(maxf(a2.x, b2.x), maxf(a2.y, b2.y), maxf(a2.z, b2.z))
	_box(s, mn, mx, tint, off, light, tile)


static func _ao(data: PackedByteArray, nnx: PackedByteArray, npx: PackedByteArray, nnz: PackedByteArray, npz: PackedByteArray, x: int, y: int, z: int, f: int, k: int) -> float:
	var n: Vector3i = FACE_N[f]
	var s1: Vector3i = _s1[f][k]
	var s2: Vector3i = _s2[f][k]
	var bx := x + n.x
	var by := y + n.y
	var bz := z + n.z
	var o1 := Blocks.is_cube(_blk(data, nnx, npx, nnz, npz, bx + s1.x, by + s1.y, bz + s1.z))
	var o2 := Blocks.is_cube(_blk(data, nnx, npx, nnz, npz, bx + s2.x, by + s2.y, bz + s2.z))
	var oc := Blocks.is_cube(_blk(data, nnx, npx, nnz, npz, bx + s1.x + s2.x, by + s1.y + s2.y, bz + s1.z + s2.z))
	var occ := 3 if (o1 and o2) else (int(o1) + int(o2) + int(oc))
	return AO_TABLE[occ]


static func build_section(data: PackedByteArray, nnx: PackedByteArray, npx: PackedByteArray, nnz: PackedByteArray, npz: PackedByteArray, hm: PackedInt32Array, cx: int, cz: int, sy: int) -> Dictionary:
	var solid := Surf.new()
	var water := Surf.new()
	var glow := Surf.new()
	var y0 := sy * CS
	var bx := cx * CS
	var bz := cz * CS

	for y in range(y0, y0 + CS):
		for z in CS:
			for x in CS:
				var col := x + z * CS
				var b: int = data[col + y * 256]
				if b == 0:
					continue
				var sky := hm[col]
				var canopy := hm[CS * CS + col]

				if Blocks.is_shape(b):
					var lt := 1.0
					if y < sky:
						lt = maxf(0.5, 1.0 - float(sky - y) * 0.05)
					var so := Vector3(x, y - y0, z)
					if Blocks.is_plant(b):
						var jh := ((bx + x) * 73856093) ^ (y * 19349663) ^ ((bz + z) * 83492791)
						so += Vector3(float(jh & 7) * 0.035 - 0.12, 0.0, float((jh >> 3) & 7) * 0.035 - 0.12)
					_shape(b, solid, glow, so, lt)
					continue

				var is_water := Blocks.is_water(b)
				var wh := 1.0
				if is_water:
					if not Blocks.is_water(_blk(data, nnx, npx, nnz, npz, x, y + 1, z)):
						wh = 0.88 if b == Blocks.WATER else 0.15 + float(Blocks.water_level(b)) * 0.1
				var hv := ((bx + x) * 73856093) ^ (y * 19349663) ^ ((bz + z) * 83492791)
				var hsh := float(hv & 255) / 255.0
				var rotatable := b == Blocks.GRASS or b == Blocks.DIRT or b == Blocks.STONE or b == Blocks.SAND \
					or b == Blocks.SNOW or b == Blocks.LEAVES or b == Blocks.COAL_ORE or b == Blocks.IRON_ORE or b == Blocks.LOG

				for f in 6:
					var n: Vector3i = FACE_N[f]
					var nb := _blk(data, nnx, npx, nnz, npz, x + n.x, y + n.y, z + n.z)
					if is_water:
						if Blocks.is_water(nb) or Blocks.is_cube(nb):
							continue
					elif Blocks.is_cube(nb):
						continue

					var cy := y + n.y
					var light := 1.0
					if cy < sky:
						light = maxf(0.5, 1.0 - float(sky - cy) * 0.05)   # mild baked cave dimming
					elif cy < canopy and b != Blocks.LEAVES:
						light = 0.85                                      # mild shade under canopy
					var shade: float = FACE_SHADE[f] * light * (0.94 + hsh * 0.12)

					var off := Vector3(x, y - y0, z)
					var nrm := Vector3(n)
					var fv: Array = FACE_V[f]
					var p: Array = []
					for k in 4:
						var pv: Vector3 = fv[k]
						if wh < 0.999 and pv.y > 0.5:
							pv.y = wh
						p.append(pv + off)

					if is_water:
						var wc := (Blocks.COLORS[b] as Color).srgb_to_linear()
						var wcol := Color(wc.r * shade, wc.g * shade, wc.b * shade, wc.a)
						water.quad(p, nrm, [wcol, wcol, wcol, wcol], tile_uvs(0, 0), false)
						continue

					var tile := tile_for(b, f)
					var rot := 0
					if rotatable and f < 2:
						rot = (hv >> 8) & 3
					var uvs := tile_uvs(tile, rot)

					if b == Blocks.CRYSTAL:
						var cs := 0.9 + hsh * 0.2
						var ccol := Color(cs, cs, cs, 1.0)
						glow.quad(p, nrm, [ccol, ccol, ccol, ccol], uvs, false)
						continue

					var cols: Array = []
					var aos: Array = []
					for k in 4:
						var ao := _ao(data, nnx, npx, nnz, npz, x, y, z, f, k)
						aos.append(ao)
						var s := shade * ao
						cols.append(Color(s, s, s, 1.0))
					var flip: bool = aos[0] + aos[2] < aos[1] + aos[3]
					solid.quad(p, nrm, cols, uvs, flip)

	var res := {"solid": null, "water": null, "glow": null}
	if solid.v.size() > 0:
		res["solid"] = solid.pack()
	if water.v.size() > 0:
		res["water"] = water.pack()
	if glow.v.size() > 0:
		res["glow"] = glow.pack()
	return res

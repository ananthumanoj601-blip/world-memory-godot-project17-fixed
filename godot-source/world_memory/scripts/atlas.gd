class_name Atlas
extends RefCounted
## Procedural 16x16 pixel-art tile atlas (no image files needed).
## Tiles: 0 white, 1 grass top, 2 grass side, 3 dirt, 4 stone, 5 sand, 6 log side, 7 log top,
## 8 leaves, 9 snow, 10 planks, 11 ancient brick, 12 crystal, 13 coal ore, 14 iron ore, 15 water

const TILE := 16
const COLS := 8
const ROWS := 2


static func build() -> ImageTexture:
	var img := Image.create(TILE * COLS, TILE * ROWS, false, Image.FORMAT_RGBA8)
	for idx in COLS * ROWS:
		var ox := (idx % COLS) * TILE
		var oy := floori(idx / float(COLS)) * TILE
		for y in TILE:
			for x in TILE:
				img.set_pixel(ox + x, oy + y, _col(idx, x, y))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _h(x: int, y: int, s: int) -> float:
	var h := x * 374761393 + y * 668265263 + s * 1274126177
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return float(h & 0xffff) / 65535.0


static func _mul(c: Color, v: float) -> Color:
	return Color(clampf(c.r * v, 0.0, 1.0), clampf(c.g * v, 0.0, 1.0), clampf(c.b * v, 0.0, 1.0), 1.0)


static func _grass(x: int, y: int) -> Color:
	var n := _h(x, y, 11)
	var lump := _h(x >> 1, y >> 1, 12)
	var v := 0.78 + n * 0.28 + (lump - 0.5) * 0.2
	var c := Color(0.34, 0.60, 0.20)
	if n > 0.94:
		c = Color(0.52, 0.76, 0.28)
	elif n < 0.05:
		c = Color(0.22, 0.42, 0.14)
	return _mul(c, v)


static func _dirt(x: int, y: int) -> Color:
	var n := _h(x, y, 21)
	var lump := _h(x >> 1, y >> 1, 22)
	var v := 0.78 + n * 0.3 + (lump - 0.5) * 0.2
	var c := Color(0.47, 0.33, 0.21)
	if _h(x, y, 23) > 0.93:
		c = Color(0.55, 0.50, 0.44)   # pebbles
	return _mul(c, v)


static func _stone(x: int, y: int) -> Color:
	var n := _h(x, y, 41)
	var lump := _h(x >> 2, y >> 2, 42)
	var v := 0.82 + n * 0.22 + (lump - 0.5) * 0.22
	if _h(x >> 1, y, 43) > 0.9:
		v *= 0.72   # little cracks
	return _mul(Color(0.52, 0.53, 0.56), v)


static func _col(idx: int, x: int, y: int) -> Color:
	var n := _h(x, y, idx * 31 + 7)
	match idx:
		0:
			return Color.WHITE
		1:
			return _grass(x, y)
		2:
			if y < 3 + int(_h(x, 0, 5) * 3.0):
				return _grass(x, y)
			return _dirt(x, y)
		3:
			return _dirt(x, y)
		4:
			return _stone(x, y)
		5:
			var v := 0.9 + n * 0.14
			if _h(x, y, 51) > 0.92:
				v *= 0.85
			return _mul(Color(0.88, 0.82, 0.58), v)
		6:
			var stripe := _h(x, 0, 61)
			var v := 0.68 + stripe * 0.36 + n * 0.1
			if _h(x >> 1, y >> 1, 62) > 0.93:
				v *= 0.7
			return _mul(Color(0.42, 0.30, 0.18), v)
		7:
			var dx := x - 7.5
			var dy := y - 7.5
			var r := sqrt(dx * dx + dy * dy)
			if r > 6.6:
				return _mul(Color(0.38, 0.27, 0.16), 0.85 + n * 0.3)
			var ring := 0.0 if int(r * 0.9) % 2 == 0 else 1.0
			var c := Color(0.68, 0.52, 0.31).lerp(Color(0.54, 0.39, 0.22), ring)
			return _mul(c, 0.92 + n * 0.16)
		8:
			var v := 0.62 + n * 0.55
			var c := Color(0.20, 0.52, 0.20)
			if n < 0.12:
				c = Color(0.07, 0.24, 0.10)
				v = 1.0
			elif n > 0.9:
				c = Color(0.38, 0.68, 0.26)
			return _mul(c, v)
		9:
			var v := 0.94 + n * 0.06
			var c := Color(0.95, 0.97, 1.0)
			if _h(x >> 1, y >> 1, 91) > 0.85:
				c = Color(0.84, 0.90, 0.98)
			return _mul(c, v)
		10:
			var row := y >> 2
			var v := 0.84 + _h(row, 0, 101) * 0.16 + n * 0.1
			if y % 4 == 0:
				v *= 0.62
			var seam := ((x + row * 5) % 16)
			if seam == 0 and y % 4 != 0:
				v *= 0.7
			return _mul(Color(0.72, 0.54, 0.32), v)
		11:
			var row := y >> 2
			var off := (row % 2) * 4
			var bx := (x + off) >> 3
			if y % 4 == 0 or (x + off) % 8 == 0:
				return _mul(Color(0.26, 0.28, 0.36), 0.9 + n * 0.2)
			var v := 0.78 + _h(bx, row, 111) * 0.3 + n * 0.12
			return _mul(Color(0.46, 0.52, 0.66), v)
		12:
			var d := (x + y) % 8
			var c := Color(0.28, 0.88, 0.94)
			if d < 2:
				c = Color(0.78, 1.0, 1.0)
			elif d > 5:
				c = Color(0.12, 0.60, 0.78)
			if n > 0.95:
				c = Color(1.0, 1.0, 1.0)
			return _mul(c, 0.9 + n * 0.2)
		13:
			if _h(x >> 1, y >> 1, 131) > 0.76:
				return _mul(Color(0.10, 0.10, 0.12), 0.8 + n * 0.5)
			return _stone(x, y)
		14:
			if _h(x >> 1, y >> 1, 141) > 0.78:
				return _mul(Color(0.82, 0.60, 0.46), 0.85 + n * 0.3)
			return _stone(x, y)
		15:
			return _mul(Color(0.2, 0.45, 0.8), 0.9 + n * 0.2)
	return Color.WHITE

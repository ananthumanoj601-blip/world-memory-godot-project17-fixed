class_name Blocks
extends RefCounted

const CS := 16        # chunk width/depth
const H := 96         # world height
const SECTIONS := 6   # H / CS vertical mesh sections
const SEA := 28       # sea level

const AIR := 0
const GRASS := 1
const DIRT := 2
const STONE := 3
const SAND := 4
const LOG := 5
const LEAVES := 6
const WATER := 7
const SNOW := 8
const PLANKS := 9
const BRICK := 10
const CRYSTAL := 11
const FLOW_BASE := 11   # flowing water ids 12..18 = level 1..7
const TORCH := 19
const CAMPFIRE := 20
const LANTERN := 21
const BERRY_BUSH := 22
const BERRY_SPROUT := 23
const LANTERN_HANG := 24
const WALL_TORCH_PX := 25   # torch on a wall that is on the +X side of the torch
const WALL_TORCH_NX := 26
const WALL_TORCH_PZ := 27
const WALL_TORCH_NZ := 28
const SAPLING := 29
const FLOWER_RED := 32
const FLOWER_YELLOW := 33
const FLOWER_BLUE := 34
const TALL_GRASS := 35
const GLOW_MUSHROOM := 36
const COAL_ORE := 30
const IRON_ORE := 31

const NAMES := ["Air", "Grass", "Dirt", "Stone", "Sand", "Log", "Leaves", "Water", "Snow", "Planks", "Ancient Brick", "Memory Crystal", "Flowing Water", "Flowing Water", "Flowing Water", "Flowing Water", "Flowing Water", "Flowing Water", "Flowing Water", "Torch", "Campfire", "Lantern", "Berry Bush", "Berry Sprout", "Hanging Lantern", "Wall Torch", "Wall Torch", "Wall Torch", "Wall Torch", "Sapling", "Coal Ore", "Iron Ore", "Red Flower", "Yellow Flower", "Blue Flower", "Tall Grass", "Glow Mushroom"]

const COLORS := [
	Color(0, 0, 0, 0),
	Color(0.42, 0.70, 0.26),
	Color(0.47, 0.33, 0.21),
	Color(0.53, 0.54, 0.58),
	Color(0.88, 0.82, 0.58),
	Color(0.40, 0.28, 0.16),
	Color(0.22, 0.54, 0.22),
	Color(0.14, 0.42, 0.80, 0.62),
	Color(0.95, 0.97, 1.00),
	Color(0.72, 0.54, 0.32),
	Color(0.46, 0.52, 0.66),
	Color(0.35, 0.95, 0.98),
	Color(0.14, 0.42, 0.80, 0.62), Color(0.14, 0.42, 0.80, 0.62), Color(0.14, 0.42, 0.80, 0.62),
	Color(0.14, 0.42, 0.80, 0.62), Color(0.14, 0.42, 0.80, 0.62), Color(0.14, 0.42, 0.80, 0.62),
	Color(0.14, 0.42, 0.80, 0.62),
	Color(1.00, 0.65, 0.20),
	Color(0.90, 0.40, 0.10),
	Color(1.00, 0.85, 0.50),
	Color(0.18, 0.45, 0.20),
	Color(0.35, 0.65, 0.25),
	Color(1.00, 0.85, 0.50),
	Color(1.00, 0.65, 0.20), Color(1.00, 0.65, 0.20), Color(1.00, 0.65, 0.20), Color(1.00, 0.65, 0.20),
	Color(0.30, 0.65, 0.25),
	Color(0.20, 0.20, 0.24),
	Color(0.78, 0.58, 0.45),
	Color(0.85, 0.15, 0.2), Color(0.95, 0.8, 0.15), Color(0.3, 0.4, 0.9), Color(0.35, 0.62, 0.2),
	Color(0.35, 0.95, 0.85),
]

const LOG_TOP := Color(0.66, 0.50, 0.30)


static func is_water(b: int) -> bool:
	return b == WATER or (b > FLOW_BASE and b < TORCH)


static func is_shape(b: int) -> bool:
	return (b >= TORCH and b < 30) or (b >= 32 and b < 100)


## A full, opaque cube (not air, water or a small shaped block like a torch).
static func is_cube(b: int) -> bool:
	return (b > 0 and b < TORCH and not is_water(b)) or (b >= 30 and b < 32)


static func water_level(b: int) -> int:
	return 8 if b == WATER else b - FLOW_BASE


## Where the block that supports this small block must be, relative to it.
static func support_offset(id: int) -> Vector3i:
	match id:
		LANTERN_HANG:
			return Vector3i(0, 1, 0)
		WALL_TORCH_PX:
			return Vector3i(1, 0, 0)
		WALL_TORCH_NX:
			return Vector3i(-1, 0, 0)
		WALL_TORCH_PZ:
			return Vector3i(0, 0, 1)
		WALL_TORCH_NZ:
			return Vector3i(0, 0, -1)
	return Vector3i(0, -1, 0)


static func is_valid_id(id: int) -> bool:
	return id >= 0 and id < NAMES.size()


## Decorative ground plants: walk-through, ignored by the crosshair, replaced when you build.
static func is_plant(b: int) -> bool:
	return b >= 32 and b < 100

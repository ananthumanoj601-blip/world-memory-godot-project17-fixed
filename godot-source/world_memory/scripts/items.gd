class_name Items
extends RefCounted
## Item ids: 1..31 are blocks (see Blocks), 100+ are non-block items.

const STICK := 100
const APPLE := 101
const BERRIES := 102
const COAL := 103
const IRON_INGOT := 104
const RAW_MEAT := 105
const COOKED_MEAT := 106
const SAPLING := 107
const MEMORY_SHARD := 108
const WOOD_PICK := 110
const STONE_PICK := 111
const IRON_PICK := 112
const WOOD_AXE := 113
const STONE_AXE := 114
const IRON_AXE := 115
const WOOD_SHOVEL := 116
const STONE_SHOVEL := 117
const IRON_SHOVEL := 118
const FISH := 119      # a live fish you are carrying
const TURTLE := 120    # a live turtle you are carrying

const WOOD_C := Color(0.72, 0.54, 0.32)
const STONE_C := Color(0.55, 0.56, 0.60)
const IRON_C := Color(0.84, 0.86, 0.90)

const INFO := {
	STICK: ["Stick", Color(0.55, 0.38, 0.20)],
	APPLE: ["Apple", Color(0.85, 0.15, 0.15)],
	BERRIES: ["Berries", Color(0.75, 0.10, 0.30)],
	COAL: ["Coal", Color(0.12, 0.12, 0.14)],
	IRON_INGOT: ["Iron Ingot", Color(0.85, 0.85, 0.88)],
	RAW_MEAT: ["Raw Meat", Color(0.80, 0.30, 0.32)],
	COOKED_MEAT: ["Cooked Meat", Color(0.55, 0.30, 0.16)],
	SAPLING: ["Sapling", Color(0.30, 0.65, 0.25)],
	MEMORY_SHARD: ["Memory Shard", Color(0.40, 0.95, 0.98)],
	WOOD_PICK: ["Wooden Pickaxe", WOOD_C],
	STONE_PICK: ["Stone Pickaxe", STONE_C],
	IRON_PICK: ["Iron Pickaxe", IRON_C],
	WOOD_AXE: ["Wooden Axe", WOOD_C],
	STONE_AXE: ["Stone Axe", STONE_C],
	IRON_AXE: ["Iron Axe", IRON_C],
	WOOD_SHOVEL: ["Wooden Shovel", WOOD_C],
	STONE_SHOVEL: ["Stone Shovel", STONE_C],
	IRON_SHOVEL: ["Iron Shovel", IRON_C],
	FISH: ["Fish (alive)", Color(0.95, 0.55, 0.2)],
	TURTLE: ["Turtle (alive)", Color(0.3, 0.6, 0.3)],
}


## True for empty (0), a defined block id, or a defined item id.
static func is_valid_item(id: int) -> bool:
	return id == 0 or (id > 0 and id < Blocks.NAMES.size()) or INFO.has(id)


static func name_of(id: int) -> String:
	if id <= 0:
		return ""
	if id < 100:
		return Blocks.NAMES[id] if id < Blocks.NAMES.size() else "?"
	return INFO[id][0] if INFO.has(id) else "?"


static func color_of(id: int) -> Color:
	if id <= 0:
		return Color(0.1, 0.1, 0.1, 0.5)
	if id < 100:
		var c: Color = Blocks.COLORS[id] if id < Blocks.COLORS.size() else Color(0.5, 0.5, 0.5)
		return Color(c.r, c.g, c.b, 1.0)
	return INFO[id][1] if INFO.has(id) else Color(0.5, 0.5, 0.5)


static func is_tool_item(id: int) -> bool:
	return id >= 110 and id <= 118


static func tool_kind(id: int) -> int:   # 1 pickaxe, 2 axe, 3 shovel
	return floori((id - 110) / 3.0) + 1


static func tool_tier(id: int) -> int:   # 1 wood, 2 stone, 3 iron
	return (id - 110) % 3 + 1


static func max_stack(id: int) -> int:
	if id == FISH or id == TURTLE:
		return 16
	return 1 if is_tool_item(id) else 64


static func food_value(id: int) -> float:
	match id:
		APPLE:
			return 4.0
		BERRIES:
			return 2.0
		RAW_MEAT:
			return 3.0
		COOKED_MEAT:
			return 8.0
	return 0.0


## Foods that can be eaten with right-click (berries are for planting instead).
static func right_click_eats(id: int) -> bool:
	return id == APPLE or id == RAW_MEAT or id == COOKED_MEAT


static func attack_damage(id: int) -> float:
	if not is_tool_item(id):
		return 1.0
	var tier := float(tool_tier(id))
	match tool_kind(id):
		2:
			return 3.0 + tier
		1:
			return 2.0 + tier
	return 1.0 + tier


static func is_placeable(id: int) -> bool:
	return id > 0 and id < 100 and not Blocks.is_water(id) and id != Blocks.BERRY_BUSH and id != Blocks.BERRY_SPROUT and id != Blocks.SAPLING


# ------------------------------------------------------------ breaking

static func hardness(b: int) -> float:
	match b:
		Blocks.LEAVES:
			return 0.25
		Blocks.GRASS, Blocks.DIRT, Blocks.SAND, Blocks.SNOW:
			return 0.6
		Blocks.LOG:
			return 2.0
		Blocks.PLANKS:
			return 1.5
		Blocks.STONE, Blocks.COAL_ORE:
			return 3.0
		Blocks.IRON_ORE:
			return 3.5
		Blocks.BRICK:
			return 5.0
		Blocks.CRYSTAL:
			return 4.0
		Blocks.CAMPFIRE:
			return 0.4
		Blocks.TORCH, Blocks.LANTERN, Blocks.BERRY_BUSH, Blocks.BERRY_SPROUT, Blocks.SAPLING, Blocks.LANTERN_HANG, \
		Blocks.WALL_TORCH_PX, Blocks.WALL_TORCH_NX, Blocks.WALL_TORCH_PZ, Blocks.WALL_TORCH_NZ:
			return 0.15
	return 1.0


static func tool_kind_for(b: int) -> int:
	match b:
		Blocks.LOG, Blocks.PLANKS:
			return 2
		Blocks.GRASS, Blocks.DIRT, Blocks.SAND, Blocks.SNOW:
			return 3
		Blocks.STONE, Blocks.COAL_ORE, Blocks.IRON_ORE, Blocks.BRICK, Blocks.CRYSTAL:
			return 1
	return 0


static func required_tier(b: int) -> int:
	match b:
		Blocks.STONE, Blocks.COAL_ORE:
			return 1
		Blocks.IRON_ORE, Blocks.BRICK:
			return 2
		Blocks.CRYSTAL:
			return 2
	return 0


## Words for the tool a block needs, for the "nothing dropped" message.
static func requirement_text(b: int) -> String:
	match required_tier(b):
		1:
			return "a pickaxe (wooden or better)"
		2:
			return "a stone pickaxe or better"
		3:
			return "an iron pickaxe"
	return "a better tool"


static func can_harvest(b: int, held: int) -> bool:
	var req := required_tier(b)
	if req == 0:
		return true
	return is_tool_item(held) and tool_kind(held) == tool_kind_for(b) and tool_tier(held) >= req


static func break_time(b: int, held: int, creative: bool) -> float:
	if creative:
		return 0.01
	var t := hardness(b)
	var kind := tool_kind_for(b)
	if kind > 0 and is_tool_item(held) and tool_kind(held) == kind:
		t /= [1.0, 2.0, 4.0, 6.0][tool_tier(held)]
	if not can_harvest(b, held):
		t *= 3.0
	return t


## What a broken block gives: array of [item id, count].
static func drops(b: int) -> Array:
	match b:
		Blocks.GRASS:
			return [[Blocks.DIRT, 1]]
		Blocks.LEAVES:
			var roll := randf()
			if roll < 0.10:
				return [[APPLE, 1]]
			if roll < 0.30:
				return [[SAPLING, 1]]
			if roll < 0.40:
				return [[STICK, 1]]
			return []
		Blocks.SAPLING:
			return [[SAPLING, 1]]
		Blocks.COAL_ORE:
			return [[COAL, 1]]
		Blocks.LANTERN_HANG:
			return [[Blocks.LANTERN, 1]]
		Blocks.WALL_TORCH_PX, Blocks.WALL_TORCH_NX, Blocks.WALL_TORCH_PZ, Blocks.WALL_TORCH_NZ:
			return [[Blocks.TORCH, 1]]
		Blocks.BERRY_BUSH:
			return [[BERRIES, 2 + randi() % 2]]
		Blocks.BERRY_SPROUT:
			return [[BERRIES, 1]]
	return [[b, 1]]

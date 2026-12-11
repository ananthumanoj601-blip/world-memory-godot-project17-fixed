class_name Recipes
extends RefCounted

static var _cache: Array = []


static func all() -> Array:
	if not _cache.is_empty():
		return _cache
	var r: Array = []
	r.append({"out": Blocks.PLANKS, "n": 4, "in": {Blocks.LOG: 1}})
	r.append({"out": Items.STICK, "n": 4, "in": {Blocks.PLANKS: 2}})
	r.append({"out": Blocks.TORCH, "n": 4, "in": {Items.COAL: 1, Items.STICK: 1}})
	r.append({"out": Blocks.CAMPFIRE, "n": 1, "in": {Blocks.LOG: 3, Items.STICK: 3}})
	r.append({"out": Blocks.LANTERN, "n": 1, "in": {Blocks.TORCH: 1, Items.IRON_INGOT: 3}})
	var mats := [Blocks.PLANKS, Blocks.STONE, Items.IRON_INGOT]
	for t in 3:
		r.append({"out": Items.WOOD_PICK + t, "n": 1, "in": {mats[t]: 3, Items.STICK: 2}})
		r.append({"out": Items.WOOD_AXE + t, "n": 1, "in": {mats[t]: 3, Items.STICK: 2}})
		r.append({"out": Items.WOOD_SHOVEL + t, "n": 1, "in": {mats[t]: 1, Items.STICK: 2}})
	_cache = r
	return r


static func can_craft(inv: Inventory, r: Dictionary, near_fire: bool) -> bool:
	if r.get("fire", false) and not near_fire:
		return false
	for id in r["in"]:
		if inv.count_of(id) < r["in"][id]:
			return false
	return inv.can_add(r["out"], r["n"])


static func craft(inv: Inventory, r: Dictionary, near_fire: bool) -> bool:
	if not can_craft(inv, r, near_fire):
		return false
	for id in r["in"]:
		inv.remove(id, r["in"][id])
	inv.add(r["out"], r["n"])
	return true


static func describe(r: Dictionary) -> String:
	var parts: Array = []
	for id in r["in"]:
		parts.append("%d %s" % [r["in"][id], Items.name_of(id)])
	var s := ", ".join(parts)
	if r.get("fire", false):
		s += "  (near a campfire)"
	return s

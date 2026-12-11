class_name MemorySystem
extends Node
## The World Memory: every 64x64 region remembers what you do to it and reacts.

signal toast(text: String)
signal ending_reached(ending: Dictionary)
signal era_changed(era: int)

const ERA_NAMES := ["", "Awakening", "Settlement", "Discovery", "World Architect"]
const ERA_PERKS := ["", "", "The Memory panel reads region scores anywhere.", "Memory Sight: a compass points to the nearest undiscovered landmark.", "Renewal and the Release ritual are now possible at the Memory Core."]
const DIRS := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]

const KEYS := ["nature", "activity", "destruction", "civ", "discovery"]
const MOODS := ["Corrupted", "Unstable", "Strained", "Balanced", "Thriving"]
const CIV_BLOCKS := [Blocks.PLANKS, Blocks.BRICK, Blocks.STONE, Blocks.LOG, Blocks.TORCH, Blocks.CAMPFIRE, Blocks.LANTERN,
	Blocks.LANTERN_HANG, Blocks.WALL_TORCH_PX, Blocks.WALL_TORCH_NX, Blocks.WALL_TORCH_PZ, Blocks.WALL_TORCH_NZ]

const LANDMARK_LORE := [
	"The roots remember a tree older than the Core. Something was planted here before anything was written down.",
	"A watchtower built to look inward, not out. Its keepers were not guarding the land from invaders but from forgetting.",
	"The bridge was meant to join two memories. Whatever was meant to cross it never arrived, or never left.",
	"A spire of raw memory, grown where the Core's attention once rested. It still hums when no one is near.",
]

const DEEP_LORE := [
	"They built downward because the surface would not hold still. Every wall here was laid by someone afraid of being forgotten.",
	"The tablets are blank. The builders believed that remembering everything was the same as preserving it. They never wrote the part about choosing.",
	"At the center, a crystal lit by no one. It was the first Memory Core, and it was never alone. Others hum beneath the ground.",
]

const LORE := [
	{"at": 0, "text": "You wake in the First Earth. There are no cities and no voices, yet the ground remembers your footsteps."},
	{"at": 10, "text": "The Memory Core hums when you stand close. It does not record words. It records what the world suffers, and what it grows."},
	{"at": 25, "text": "Ruins lie beneath the roots. A people once tried to keep the world from ever changing, and bound every season and every wound into the Core."},
	{"at": 45, "text": "But the Core could not choose. It remembered the forests and the fires with equal force, and fear took root wherever things burned."},
	{"at": 70, "text": "The corruption is not an enemy. It is memory with nowhere to go. It fades wherever life returns."},
	{"at": 100, "text": "A balance can be kept. Not by forgetting, but by giving the world more to remember than its wounds."},
]

var world: VoxelWorld
var player: Player
var manager: AnimalManager

var regions := {}   # Vector2i -> {"nature","cap","destruction","civ","activity","discovery","mood"}
var history: Array = []   # [{"day": int, "r": Vector2i, "text": String}]
var discovery_points := 0
var days := 1
var found_shrine := false
var first_crystal := false
var first_core_use := false
var visited := {}
var found_landmarks := {}
var species_seen := {}
var found_ruins := {}   # Vector2i cell -> {"x","y","z","lore"}
var settlements := {}   # Vector2i region -> {"x": int, "z": int}
var _trans_t := 0.0
var _settle_t := 0.0
var drought := false
var exodus := {}   # Vector2i region -> clock time until which animals avoid it
var clock := 0.0
var is_night := false
var era := 1
var offerings := 0
var ending_seen := ""
var sight_text := ""
var stats := {"logs": 0, "hunted": 0, "planted": 0, "grown": 0, "built": 0, "beasts": 0, "echoes": 0}
var _sight_t := 0.0

var _tick_t := 0.0
var _regrow_t := 0.0
var _spawn_t := 0.0
var _cur := Vector2i.ZERO


func region_key(x: int, z: int) -> Vector2i:
	return Vector2i(x >> 6, z >> 6)


func _new_region(rk: Vector2i) -> Dictionary:
	var cx := rk.x * 64 + 32
	var cz := rk.y * 64 + 32
	var h := world.terrain.height_at(cx, cz)
	var nat := 50.0
	match world.terrain.biome_at(cx, cz, h):
		TerrainGen.Biome.FOREST:
			nat = 72.0
		TerrainGen.Biome.PLAINS:
			nat = 58.0
		TerrainGen.Biome.SNOW:
			nat = 45.0
		TerrainGen.Biome.DESERT:
			nat = 22.0
		TerrainGen.Biome.MOUNTAIN:
			nat = 38.0
	var r := {"nature": nat, "cap": minf(nat + 15.0, 100.0), "destruction": 0.0, "civ": 0.0, "activity": 0.0, "discovery": 0.0,
		"mood": "", "help": 0.0, "harm": 0.0, "ax": 0.0, "az": 0.0, "an": 0.0}
	r["mood"] = mood_of(r)
	return r


## For writing: creates and stores the region record if it does not exist yet.
func get_region(rk: Vector2i) -> Dictionary:
	if regions.has(rk):
		return regions[rk]
	var r := _new_region(rk)
	regions[rk] = r
	return r


## For reading: never stores anything, so background sampling cannot inflate the region list.
func peek_region(rk: Vector2i) -> Dictionary:
	if regions.has(rk):
		return regions[rk]
	return _new_region(rk)


func stability(r: Dictionary) -> float:
	return clampf(float(r["nature"]) * 0.6 + (100.0 - float(r["destruction"])) * 0.5 - 10.0 + float(r["civ"]) * 0.05, 0.0, 100.0)


func mood_of(r: Dictionary) -> String:
	var s := stability(r)
	if s >= 75.0:
		return "Thriving"
	if s >= 55.0:
		return "Balanced"
	if s >= 35.0:
		return "Strained"
	if s >= 20.0:
		return "Unstable"
	return "Corrupted"


func corruption(rk: Vector2i) -> float:
	return clampf((35.0 - stability(peek_region(rk))) / 35.0, 0.0, 1.0)


## How many animals a region supports compared with normal (0.05 .. 1.6).
func animal_factor(rk: Vector2i) -> float:
	var r := peek_region(rk)
	var f := clampf(float(r["nature"]) / 60.0, 0.05, 1.6) * clampf(1.0 - float(r["destruction"]) / 120.0, 0.1, 1.0)
	if exodus.has(rk) and exodus[rk] > clock:
		f *= 0.1   # the animals have left
	return f


func add(rk: Vector2i, key: String, amount: float) -> void:
	var r := get_region(rk)
	r[key] = clampf(float(r[key]) + amount, 0.0, 100.0)
	_check_mood(rk)


func _check_mood(rk: Vector2i) -> void:
	var r: Dictionary = regions[rk]
	var m := mood_of(r)
	var old: String = r["mood"]
	if old == m:
		return
	r["mood"] = m
	var better := MOODS.find(m) > MOODS.find(old)
	var txt := ""
	match m:
		"Thriving":
			txt = "The land here flourishes."
		"Balanced":
			txt = "The land settles into balance." if better else "The land grows uneasy."
		"Strained":
			txt = "The strain is easing." if better else "The land is strained by what was taken."
		"Unstable":
			txt = "The unrest is fading." if better else "The memory of this place wavers. Strange things stir."
		"Corrupted":
			txt = "Corruption seeps into the ground here."
	_log(rk, txt, rk == _cur)


func _log(rk: Vector2i, text: String, show: bool) -> void:
	history.append({"day": days, "r": rk, "text": text})
	if history.size() > 80:
		history.pop_front()
	if show:
		toast.emit(text)


func _add_discovery(n: int) -> void:
	var before := discovery_points
	discovery_points = mini(100, discovery_points + n)
	for l in LORE:
		if l["at"] > before and l["at"] <= discovery_points:
			toast.emit("A memory surfaces. Visit the Memory Core to read it.")
			break


func unlocked_lore() -> Array:
	var out: Array = []
	for l in LORE:
		if l["at"] <= discovery_points:
			out.append(l["text"])
	return out


func near_core(pos: Vector3) -> bool:
	var c := world.terrain.core_xz
	return Vector2(pos.x - c.x, pos.z - c.y).length() < 9.0 and absf(pos.y - world.terrain.core_y) < 12.0


# ------------------------------------------------------------ player actions

func on_player_edit(x: int, y: int, z: int, old: int, id: int) -> void:
	var rk := region_key(x, z)
	if id == Blocks.AIR:
		match old:
			Blocks.LOG:
				stats["logs"] += 1
				rep_add(rk, "harm", 0.5)
				add(rk, "destruction", 1.2)
				add(rk, "nature", -1.0)
			Blocks.LEAVES:
				add(rk, "nature", -0.15)
				add(rk, "destruction", 0.1)
			Blocks.CRYSTAL:
				add(rk, "destruction", 4.0)
				if not first_crystal:
					first_crystal = true
					_add_discovery(10)
					toast.emit("The crystal rings like a bell. Something far away answers.")
			Blocks.COAL_ORE, Blocks.IRON_ORE:
				add(rk, "destruction", 0.3)
			Blocks.BERRY_BUSH:
				add(rk, "nature", -0.2)
			Blocks.SAPLING:
				add(rk, "nature", -1.0)
			Blocks.GRASS, Blocks.DIRT, Blocks.SAND, Blocks.SNOW, Blocks.STONE:
				add(rk, "destruction", 0.03)
			_:
				if CIV_BLOCKS.has(old):
					add(rk, "civ", -0.2)
	else:
		stats["built"] += 1
		if id == Blocks.SAPLING:
			stats["planted"] += 1
			rep_add(rk, "help", 1.0)
			add(rk, "nature", 3.0)
		elif id == Blocks.BERRY_SPROUT:
			add(rk, "nature", 1.0)
		elif CIV_BLOCKS.has(id):
			var cr := get_region(rk)
			cr["ax"] = float(cr.get("ax", 0.0)) + x
			cr["az"] = float(cr.get("az", 0.0)) + z
			cr["an"] = float(cr.get("an", 0.0)) + 1.0
			add(rk, "civ", 0.3 if (id == Blocks.TORCH or id >= Blocks.LANTERN_HANG) else 0.5)
		add(rk, "activity", 0.1)


func on_animal_killed(kind: int, pos: Vector3) -> void:
	var rk := region_key(floori(pos.x), floori(pos.z))
	match kind:
		Animal.Kind.DEER:
			rep_add(rk, "harm", 1.5)
			stats["hunted"] += 1
			add(rk, "destruction", 3.0)
			add(rk, "nature", -1.0)
		Animal.Kind.RABBIT, Animal.Kind.FOX:
			rep_add(rk, "harm", 1.0)
			stats["hunted"] += 1
			add(rk, "destruction", 1.5)
			add(rk, "nature", -0.5)
		Animal.Kind.STALKER:
			rep_add(rk, "help", 1.0)
			stats["beasts"] += 1
			add(rk, "destruction", -3.0)
		Animal.Kind.FISH:
			rep_add(rk, "harm", 0.3)
		Animal.Kind.TURTLE:
			rep_add(rk, "harm", 2.0)
			add(rk, "nature", -1.0)
		Animal.Kind.CRAWLER, Animal.Kind.WOLF:
			rep_add(rk, "help", 0.5)
			stats["beasts"] += 1
		Animal.Kind.ECHO:
			rep_add(rk, "help", 3.0)
			stats["echoes"] += 1
			add(rk, "destruction", -6.0)


func on_tree_grown(_p: Vector3i) -> void:
	stats["grown"] += 1
	rep_add(region_key(_p.x, _p.z), "help", 1.0)
	add(region_key(_p.x, _p.z), "nature", 2.5)


func on_new_day() -> void:
	days += 1
	_add_discovery(2)


## Offerings at the Memory Core. Returns a message.
func offer(kind: String) -> String:
	var p := player.position
	var rk := region_key(floori(p.x), floori(p.z))
	var inv := player.inv
	match kind:
		"saplings":
			if not inv.remove(Items.SAPLING, 5):
				return "You need 5 saplings."
			offerings += 1
			rep_add(rk, "help", 5.0)
			add(rk, "nature", 20.0)
			_log(rk, "Saplings were offered. New growth stirs.", false)
			return "The land drinks in the saplings. Nature +20."
		"crystal":
			if not inv.remove(Blocks.CRYSTAL, 1):
				return "You need a Memory Crystal."
			offerings += 1
			rep_add(rk, "help", 5.0)
			add(rk, "destruction", -40.0)
			add(rk, "nature", 5.0)
			_log(rk, "A Memory Crystal was returned to the Core.", false)
			return "The Core brightens. Destruction -40."
		"shards":
			if not inv.remove(Items.MEMORY_SHARD, 3):
				return "You need 3 Memory Shards."
			offerings += 1
			rep_add(rk, "help", 5.0)
			add(rk, "destruction", -30.0)
			add(rk, "nature", 10.0)
			_log(rk, "Memory Shards were offered. The corruption recoils.", false)
			return "The shards dissolve into light. Destruction -30."
	return ""


# ------------------------------------------------------------ simulation

func tick(delta: float, pp: Vector3) -> void:
	clock += delta
	_cur = region_key(floori(pp.x), floori(pp.z))
	_tick_t += delta
	if _tick_t >= 1.0:
		var dt := _tick_t
		_tick_t = 0.0
		_slow_tick(dt, pp)
	_regrow_t += delta
	if _regrow_t >= 6.0:
		_regrow_t = 0.0
		_regrow(pp)
	_settle_t += delta
	if _settle_t >= 5.0:
		_settle_t = 0.0
		_settlement_tick(pp)
	_trans_t += delta
	if _trans_t >= 3.0:
		_trans_t = 0.0
		_transform(pp)
	_spawn_t += delta
	if _spawn_t >= 6.0:
		_spawn_t = 0.0
		_spawn_stalkers(pp)
		_spawn_echo(pp)
		_spawn_wolves(pp)
		_spawn_crawlers(pp)
		_spawn_aquatic(pp)


func _slow_tick(dt: float, pp: Vector3) -> void:
	if not visited.has(_cur):
		visited[_cur] = true
		_add_discovery(3)
	var cur := get_region(_cur)
	cur["activity"] = clampf(float(cur["activity"]) + 0.05 * dt, 0.0, 100.0)
	for k in regions.keys():
		var r: Dictionary = regions[k]
		r["destruction"] = maxf(0.0, float(r["destruction"]) - 0.02 * dt)
		if k != _cur:
			r["activity"] = maxf(0.0, float(r["activity"]) - 0.005 * dt)
		if float(r["destruction"]) < 50.0 and float(r["nature"]) < float(r["cap"]):
			r["nature"] = minf(float(r["cap"]), float(r["nature"]) + 0.03 * dt)
		_check_mood(k)
	var lm := world.terrain.landmark_near(floori(pp.x), floori(pp.z), 26.0)
	if not lm.is_empty() and not found_landmarks.has(lm["cell"]):
		found_landmarks[lm["cell"]] = {"type": lm["type"], "x": lm["x"], "z": lm["z"]}
		_add_discovery(4)
		add(_cur, "discovery", 10.0)
		toast.emit("You discovered a %s." % TerrainGen.LANDMARK_NAMES[lm["type"]])
	_update_era()
	_sight_t += dt
	if era >= 3 and _sight_t >= 2.0:
		_sight_t = 0.0
		_refresh_sight(pp)
	var rn := world.terrain.ruin_near(floori(pp.x), floori(pp.y), floori(pp.z))
	if not rn.is_empty() and not found_ruins.has(rn["cell"]):
		found_ruins[rn["cell"]] = {"x": rn["x"], "y": rn["y"], "z": rn["z"], "lore": int(rn["seed"]) % DEEP_LORE.size()}
		_add_discovery(8)
		add(_cur, "discovery", 10.0)
		player.inv.add(Items.MEMORY_SHARD, 2)
		_log(_cur, "You found a buried hall. Two Memory Shards lay in the dust.", true)
	if not found_shrine and near_core(pp):
		found_shrine = true
		_add_discovery(10)
		add(_cur, "discovery", 20.0)
		toast.emit("You found the Memory Core. Press M beside it to read this region's memory.")


## Where a sapling can go: grass with open air above, or -1.
func _grass_y(x: int, z: int, y_hint: int) -> int:
	var y := mini(y_hint + 30, Blocks.H - 4)
	while y > maxi(y_hint - 30, 1):
		var b := world.get_block(x, y, z)
		if b == -1:
			return -1
		if b != Blocks.AIR and not Blocks.is_shape(b) and not Blocks.is_water(b):
			if b == Blocks.GRASS and (world.get_block(x, y + 1, z) == Blocks.AIR or Blocks.is_plant(world.get_block(x, y + 1, z))):
				return y
			return -1
		y -= 1
	return -1


## Forest regeneration: healthy regions slowly seed new saplings around you.
func _regrow(pp: Vector3) -> void:
	if world.growth.size() > 60 or drought:
		return
	var core := world.terrain.core_xz
	for t in 2:
		var ang := randf() * TAU
		var rad := randf_range(12.0, 55.0)
		var x := floori(pp.x + cos(ang) * rad)
		var z := floori(pp.z + sin(ang) * rad)
		var r := peek_region(region_key(x, z))
		if float(r["destruction"]) > 60.0 or float(r["nature"]) < 25.0:
			continue
		if absi(x - core.x) < 6 and absi(z - core.y) < 6:
			continue
		var h := world.terrain.height_at(x, z)
		var w := 0.0
		match world.terrain.biome_at(x, z, h):
			TerrainGen.Biome.FOREST:
				w = 0.05
			TerrainGen.Biome.PLAINS:
				w = 0.015
			TerrainGen.Biome.SNOW:
				w = 0.01
		if randf() >= w * (float(r["nature"]) / 100.0) * (1.0 - float(r["destruction"]) / 100.0) * 4.0:
			continue
		var y := _grass_y(x, z, floori(pp.y))
		if y < 0:
			continue
		var logs := 0
		for dz in range(-3, 4):
			for dx in range(-3, 4):
				for dy in range(1, 4):
					if world.get_block(x + dx, y + dy, z + dz) == Blocks.LOG:
						logs += 1
		if logs >= 4:
			continue   # already dense
		world.set_block(x, y + 1, z, Blocks.SAPLING)


## Low stability brings corrupted beasts at night. Light keeps them away.
func _spawn_stalkers(pp: Vector3) -> void:
	if not is_night or manager == null:
		return
	var corr := corruption(_cur)
	if corr <= 0.0:
		return
	var want := 1 + int(corr * 3.0)
	if manager.count_kind(Animal.Kind.STALKER) >= want:
		return
	for t in 8:
		var ang := randf() * TAU
		var rad := randf_range(18.0, 30.0)
		var x := floori(pp.x + cos(ang) * rad)
		var z := floori(pp.z + sin(ang) * rad)
		var y := floori(pp.y) + 12
		var ground := -1
		while y > floori(pp.y) - 14:
			var b := world.get_block(x, y, z)
			if b == -1:
				break
			if Blocks.is_cube(b) and b != Blocks.LEAVES:
				if world.get_block(x, y + 1, z) == Blocks.AIR and world.get_block(x, y + 2, z) == Blocks.AIR:
					ground = y
				break
			if Blocks.is_water(b):
				break
			y -= 1
		if ground < 0:
			continue
		var pos := Vector3(x + 0.5, ground + 1.0, z + 0.5)
		if world.near_light(pos, 8.0):
			continue
		if manager.count_kind(Animal.Kind.STALKER) == 0:
			toast.emit("Something stirs in the dark. Keep a light close.")
		manager.spawn_one(Animal.Kind.STALKER, pos)
		return


# ------------------------------------------------------------ save / load

func to_dict() -> Dictionary:
	return {"regions": regions, "history": history, "discovery": discovery_points, "days": days,
		"found_shrine": found_shrine, "first_crystal": first_crystal, "first_core_use": first_core_use, "visited": visited, "landmarks": found_landmarks,
		"era": era, "offerings": offerings, "ending_seen": ending_seen, "stats": stats, "species": species_seen, "settlements": settlements, "ruins": found_ruins}


func from_dict(d: Dictionary) -> void:
	regions = d.get("regions", {})
	history = d.get("history", [])
	discovery_points = int(d.get("discovery", 0))
	days = int(d.get("days", 1))
	found_shrine = bool(d.get("found_shrine", false))
	first_crystal = bool(d.get("first_crystal", false))
	first_core_use = bool(d.get("first_core_use", false))
	visited = d.get("visited", {})
	found_landmarks = d.get("landmarks", {})
	era = int(d.get("era", 1))
	offerings = int(d.get("offerings", 0))
	ending_seen = str(d.get("ending_seen", ""))
	stats = d.get("stats", stats)
	species_seen = d.get("species", {})
	settlements = d.get("settlements", {})
	found_ruins = d.get("ruins", {})


# ====================================================================== eras and endings

func total_civ() -> float:
	var t := 0.0
	for r in regions.values():
		t += float(r["civ"])
	return t


func _update_era() -> void:
	var target := era
	if era == 1 and total_civ() >= 20.0:
		target = 2
	elif era == 2 and discovery_points >= 40 and first_core_use:
		target = 3
	elif era == 3 and discovery_points >= 75 and offerings >= 2:
		target = 4
	if target != era:
		era = target
		toast.emit("Era %d: %s. %s" % [era, ERA_NAMES[era], ERA_PERKS[era]])
		history.append({"day": days, "r": _cur, "text": "A new era began: %s." % ERA_NAMES[era]})
		era_changed.emit(era)


func next_era_hint() -> String:
	match era:
		1:
			return "Next era: build a settlement (civilization %d / 20 across the land)." % int(total_civ())
		2:
			return "Next era: 40 discovery points and read the Memory Core (%d / 40)." % discovery_points
		3:
			return "Next era: 75 discovery points and 2 offerings at the Core (%d / 75, offerings %d / 2)." % [discovery_points, offerings]
	return "You may renew the land, or release the Memory."


func _dir_name(dx: float, dz: float) -> String:
	return DIRS[posmod(int(roundf(atan2(dx, -dz) / (PI / 4.0))), 8)]


func _refresh_sight(pp: Vector3) -> void:
	var lines: Array = []
	var lm := world.terrain.find_landmark(Vector2i(floori(pp.x), floori(pp.z)), 6, found_landmarks)
	if not lm.is_empty():
		var dx: float = lm["x"] - pp.x
		var dz: float = lm["z"] - pp.z
		lines.append("Sight: %s, %d m %s" % [TerrainGen.LANDMARK_NAMES[lm["type"]], int(Vector2(dx, dz).length()), _dir_name(dx, dz)])
	var rn := world.terrain.find_ruin(Vector2i(floori(pp.x), floori(pp.z)), 4, found_ruins)
	if not rn.is_empty():
		var rx: float = rn["x"] - pp.x
		var rz: float = rn["z"] - pp.z
		lines.append("Sight: Buried Hall, %d m %s (look for a glowing brick well)" % [int(Vector2(rx, rz).length()), _dir_name(rx, rz)])
	sight_text = "\n".join(lines)


## Era 4 only: a Memory Crystal renews the land around you.
func renew() -> String:
	if era < 4:
		return "Not yet."
	if not player.inv.remove(Blocks.CRYSTAL, 1):
		return "You need a Memory Crystal."
	for dz in range(-2, 3):
		for dx in range(-2, 3):
			var k := _cur + Vector2i(dx, dz)
			add(k, "nature", 25.0)
			add(k, "destruction", -35.0)
	var pp := player.position
	var core := world.terrain.core_xz
	var n := 0
	for t in 60:
		if n >= 14:
			break
		var ang := randf() * TAU
		var rad := randf_range(6.0, 34.0)
		var x := floori(pp.x + cos(ang) * rad)
		var z := floori(pp.z + sin(ang) * rad)
		if absi(x - core.x) < 6 and absi(z - core.y) < 6:
			continue
		var y := _grass_y(x, z, floori(pp.y))
		if y >= 0:
			world.set_block(x, y + 1, z, Blocks.SAPLING)
			n += 1
	offerings += 1
	rep_add(_cur, "help", 8.0)
	_log(_cur, "The land was renewed.", false)
	return "The land is renewed. %d saplings take root." % n


func compute_ending() -> Dictionary:
	var n := 0
	var sn := 0.0
	var sd := 0.0
	var sc := 0.0
	for r in regions.values():
		n += 1
		sn += float(r["nature"])
		sd += float(r["destruction"])
		sc += float(r["civ"])
	var avg_n := sn / float(maxi(n, 1))
	var avg_d := sd / float(maxi(n, 1))
	if avg_d >= 45.0:
		return {"id": "ash", "number": 1, "title": "Echoes of Ash",
			"text": "The Core remembers the fires. You walk out of a world that will take a long time to forgive you. In the burned places, memories keep circling, and the corrupted beasts still wander the nights. Perhaps someone will plant again."}
	if avg_n >= 62.0 and avg_d <= 20.0 and sc < 40.0:
		return {"id": "green", "number": 2, "title": "The Quiet Green",
			"text": "You took little and gave back more. When the Core opens, the forests answer, deer step out of the trees, and the First Earth finally exhales. There are no cities here, only a world that is allowed to remember itself gently."}
	if sc >= 60.0 and avg_n >= 45.0:
		return {"id": "city", "number": 3, "title": "The First City",
			"text": "Your lanterns became streets, and your streets a city that remembers its builders. The Core hums beneath the foundations, no longer a prison of memory but a heart. The First Earth has its first people."}
	if discovery_points >= 95 and sc < 25.0 and avg_d < 35.0:
		return {"id": "wanderer", "number": 4, "title": "The Wanderer's Memory",
			"text": "You walked every road and left almost no mark. The world remembers you as a rumor: a traveler who read every ruin and carried the Core's secret across the horizon. The map stays open, and so do you."}
	return {"id": "balance", "number": 5, "title": "The Keeper's Balance",
		"text": "Neither wild nor built, neither healed nor broken: the world holds both memories and chooses neither. The Core settles into a steady pulse. You remain its keeper, giving the First Earth more to remember than its wounds."}


func summary_lines() -> String:
	return "Days %d   |   Regions visited %d   |   Landmarks found %d   |   Trees planted %d, grown %d   |   Logs cut %d   |   Animals hunted %d   |   Beasts and echoes put to rest %d" % [
		days, visited.size(), found_landmarks.size(), stats["planted"], stats["grown"], stats["logs"], stats["hunted"], int(stats["beasts"]) + int(stats["echoes"])]


func trigger_ending() -> Dictionary:
	var e := compute_ending()
	ending_seen = e["id"]
	_log(_cur, "The Memory was released: %s." % e["title"], false)
	ending_reached.emit(e)
	return e


## Where night creatures can appear: dark ground 18-30 blocks away, not near light. Vector3.INF if none.
func _dark_spot(pp: Vector3) -> Vector3:
	for t in 8:
		var ang := randf() * TAU
		var rad := randf_range(18.0, 30.0)
		var x := floori(pp.x + cos(ang) * rad)
		var z := floori(pp.z + sin(ang) * rad)
		var y := floori(pp.y) + 12
		var ground := -1
		while y > floori(pp.y) - 14:
			var b := world.get_block(x, y, z)
			if b == -1:
				break
			if Blocks.is_cube(b) and b != Blocks.LEAVES:
				if world.get_block(x, y + 1, z) == Blocks.AIR and world.get_block(x, y + 2, z) == Blocks.AIR:
					ground = y
				break
			if Blocks.is_water(b):
				break
			y -= 1
		if ground < 0:
			continue
		var pos := Vector3(x + 0.5, ground + 1.0, z + 0.5)
		if world.near_light(pos, 8.0):
			continue
		return pos
	return Vector3.INF


## From Era 3, an Echo Hunter may follow your footprints on dark nights.
func _spawn_echo(pp: Vector3) -> void:
	if era < 3 or not is_night or manager == null or manager.count_kind(Animal.Kind.ECHO) > 0:
		return
	var r := get_region(_cur)
	if corruption(_cur) <= 0.05 and float(r["destruction"]) < 25.0:
		return
	if randf() > 0.5:
		return
	var pos := _dark_spot(pp)
	if pos == Vector3.INF:
		return
	toast.emit("An Echo has found your trail. It remembers how you fight.")
	manager.spawn_one(Animal.Kind.ECHO, pos)


# ====================================================================== reputation, transformation, journal

func rep_add(rk: Vector2i, key: String, amount: float) -> void:
	var r := get_region(rk)
	r[key] = float(r.get(key, 0.0)) + amount


## Helping minus harming, per region.
func reputation_score(rk: Vector2i) -> float:
	var r := peek_region(rk)
	return float(r.get("help", 0.0)) - float(r.get("harm", 0.0))


func reputation_name(score: float) -> String:
	if score >= 25.0:
		return "Revered"
	if score >= 8.0:
		return "Welcomed"
	if score > -8.0:
		return "Unknown"
	if score > -25.0:
		return "Wary"
	return "Resented"


## Animals flee at half the distance in regions that love you, and 1.5x in regions that resent you.
func fear_factor(pos: Vector3) -> float:
	return clampf(1.0 - reputation_score(region_key(floori(pos.x), floori(pos.z))) / 80.0, 0.5, 1.5)


## First solid, non-plant block of a column near y_hint (leaves count). -1 if unloaded or none.
func _top_y(x: int, z: int, y_hint: int) -> int:
	var y := mini(y_hint + 30, Blocks.H - 3)
	while y > maxi(y_hint - 30, 1):
		var b := world.get_block(x, y, z)
		if b == -1:
			return -1
		if b != Blocks.AIR and not Blocks.is_shape(b) and not Blocks.is_water(b):
			return y
		y -= 1
	return -1


## Regions visibly change: damaged land withers (grass dies, canopies thin), healed land greens again.
func _transform(pp: Vector3) -> void:
	var core := world.terrain.core_xz
	for t in 8:
		var ang := randf() * TAU
		var rad := randf_range(6.0, 40.0)
		var x := floori(pp.x + cos(ang) * rad)
		var z := floori(pp.z + sin(ang) * rad)
		if absi(x - core.x) < 8 and absi(z - core.y) < 8:
			continue
		var trk := region_key(x, z)
		if not regions.has(trk):
			continue   # sampling never creates a record
		var r: Dictionary = regions[trk]
		var nat := float(r["nature"])
		var dest := float(r["destruction"])
		var withering := nat < (50.0 if drought else 30.0) or dest > 55.0
		var recovering := nat > 60.0 and dest < 25.0
		if not withering and not recovering:
			continue
		var y := _top_y(x, z, floori(pp.y))
		if y < 0:
			continue
		var b := world.get_block(x, y, z)
		var above := world.get_block(x, y + 1, z)
		if withering:
			if b == Blocks.GRASS and (above == Blocks.AIR or Blocks.is_plant(above)):
				if Blocks.is_plant(above):
					world.set_block(x, y + 1, z, Blocks.AIR)
				world.set_block(x, y, z, Blocks.DIRT)
			elif b == Blocks.LEAVES and randf() < 0.5:
				world.set_block(x, y, z, Blocks.AIR)
		elif b == Blocks.DIRT and above == Blocks.AIR:
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if world.get_block(x + d.x, y, z + d.y) == Blocks.GRASS:
					world.set_block(x, y, z, Blocks.GRASS)
					break


func journal_text() -> String:
	var out: Array = []
	out.append("ERA %d: %s" % [era, ERA_NAMES[era]])
	out.append(next_era_hint())
	out.append("")
	out.append("DISCOVERIES")
	var any := false
	if found_shrine:
		var c := world.terrain.core_xz
		out.append("  Memory Core shrine at X %d, Z %d" % [c.x, c.y])
		any = true
	for k in found_landmarks:
		var v = found_landmarks[k]
		if v is Dictionary and v.get("type") is int and v["type"] >= 0 and v["type"] < TerrainGen.LANDMARK_NAMES.size() \
				and _num(v.get("x")) and _num(v.get("z")):
			out.append("  %s at X %d, Z %d" % [TerrainGen.LANDMARK_NAMES[v["type"]], int(v["x"]), int(v["z"])])
			out.append("     " + LANDMARK_LORE[v["type"]])
			any = true
	if not any:
		out.append("  Nothing yet. Follow the horizon.")
	out.append("")
	out.append("SETTLEMENTS")
	var settled := false
	for k in settlements:
		var sv = settlements[k]
		if sv is Dictionary and _num(sv.get("x")) and _num(sv.get("z")):
			out.append("  Settlement at X %d, Z %d: %d villagers" % [int(sv["x"]), int(sv["z"]), _villager_target(k)])
			settled = true
	if not settled:
		out.append("  None yet. Build a few homes and keep the land healthy.")
	out.append("")
	out.append("BURIED HALLS")
	var halls := false
	for k in found_ruins:
		var rv = found_ruins[k]
		if rv is Dictionary and _num(rv.get("x")) and _num(rv.get("y")) and _num(rv.get("z")) and rv.get("lore") is int and rv["lore"] >= 0 and rv["lore"] < DEEP_LORE.size():
			out.append("  Buried hall at X %d, Y %d, Z %d" % [int(rv["x"]), int(rv["y"]), int(rv["z"])])
			out.append("     " + DEEP_LORE[rv["lore"]])
			halls = true
	if not halls:
		out.append("  None yet. A glowing brick well on the surface leads down to one.")
	out.append("")
	out.append("REGIONS (most visited first)")
	var keys := regions.keys()
	keys.sort_custom(func(a, b): return float(regions[a]["activity"]) > float(regions[b]["activity"]))
	for i in mini(keys.size(), 12):
		var rk: Vector2i = keys[i]
		var r: Dictionary = regions[rk]
		out.append("  (%d, %d)  %s  |  %s  |  Nature %d  Destruction %d  Civilization %d" % [
			rk.x, rk.y, mood_of(r), reputation_name(reputation_score(rk)),
			int(r["nature"]), int(r["destruction"]), int(r["civ"])])
	out.append("")
	out.append("CREATURES SEEN")
	var names: Array = []
	for k in species_seen:
		if k is int and k >= 0 and k < Animal.KIND_NAMES.size():
			names.append(Animal.KIND_NAMES[k])
	out.append("  " + (", ".join(names) if not names.is_empty() else "None yet."))
	out.append("")
	out.append("HISTORY (latest first)")
	var shown := 0
	for i in range(history.size() - 1, -1, -1):
		if shown >= 25:
			break
		var e: Dictionary = history[i]
		out.append("  Day %d (%d, %d): %s" % [e["day"], e["r"].x, e["r"].y, e["text"]])
		shown += 1
	if shown == 0:
		out.append("  The world has not yet had anything to remember.")
	out.append("")
	out.append("MEMORIES")
	for t in unlocked_lore():
		out.append("  " + t)
	return "\n".join(out)


func _num(x) -> bool:
	return (x is int or x is float) and not is_nan(float(x)) and not is_inf(float(x))


# ====================================================================== settlements and villagers

func _villager_target(rk: Vector2i) -> int:
	var civ := float(peek_region(rk)["civ"])
	return clampi(1 + int((civ - 12.0) / 15.0), 1, 4)


## Homes you build attract villagers, but only where the land is healthy and trusts you.
func _settlement_tick(pp: Vector3) -> void:
	if manager == null:
		return
	for rk in regions.keys():
		var r: Dictionary = regions[rk]
		var stab := stability(r)
		if settlements.has(rk):
			if stab < 30.0 or float(r["destruction"]) > 70.0:
				settlements.erase(rk)
				manager.despawn_villagers(rk)
				_log(rk, "The villagers left. The land could no longer sustain them.", true)
			else:
				add(rk, "civ", 0.05 * float(manager.count_villagers(rk)))
			continue
		if float(r.get("an", 0.0)) >= 8.0 and float(r["civ"]) >= 12.0 and stab >= 50.0 and reputation_score(rk) >= 5.0:
			var an := float(r["an"])
			settlements[rk] = {"x": int(float(r["ax"]) / an), "z": int(float(r["az"]) / an)}
			_add_discovery(5)
			_log(rk, "A settlement formed here. Villagers have come to live among your buildings.", true)
	# keep each nearby settlement populated
	for rk in settlements.keys():
		var sv = settlements[rk]
		if not (sv is Dictionary and _num(sv.get("x")) and _num(sv.get("z"))):
			settlements.erase(rk)
			continue
		var center := Vector3(float(sv["x"]) + 0.5, pp.y, float(sv["z"]) + 0.5)
		if Vector2(center.x - pp.x, center.z - pp.z).length() > 70.0:
			continue
		var have := manager.count_villagers(rk)
		if have >= _villager_target(rk):
			continue
		var x := int(sv["x"]) + randi_range(-3, 3)
		var z := int(sv["z"]) + randi_range(-3, 3)
		var y := _top_y(x, z, floori(pp.y))
		if y < 0:
			continue
		var pos := Vector3(x + 0.5, y + 1.0, z + 0.5)
		manager.spawn_one(Animal.Kind.VILLAGER, pos, {"role": have, "home": Vector3(float(sv["x"]) + 0.5, y + 1.0, float(sv["z"]) + 0.5), "settlement": rk})


## Gardener job: plant a sapling near home.
func job_plant(home: Vector3) -> void:
	if world.growth.size() > 60:
		return
	var x := floori(home.x + randf_range(-10.0, 10.0))
	var z := floori(home.z + randf_range(-10.0, 10.0))
	var y := _grass_y(x, z, floori(home.y))
	if y < 0:
		return
	world.set_block(x, y + 1, z, Blocks.SAPLING)
	add(region_key(x, z), "nature", 1.0)


## Lamplighter job: set a torch on dark ground so the settlement keeps the night away.
func job_light(pos: Vector3, home: Vector3) -> void:
	if world.count_lights_near(home, 14.0) >= 8:
		return
	var x := floori(pos.x)
	var z := floori(pos.z)
	var y := _top_y(x, z, floori(pos.y))
	if y < 0:
		return
	var b := world.get_block(x, y, z)
	var above := world.get_block(x, y + 1, z)
	if Blocks.is_cube(b) and b != Blocks.LEAVES and (above == Blocks.AIR or Blocks.is_plant(above)) \
			and not world.near_light(Vector3(x + 0.5, y + 1.0, z + 0.5), 6.0):
		world.set_block(x, y + 1, z, Blocks.TORCH)
		add(region_key(x, z), "civ", 0.3)


# ====================================================================== natural night threats

## Wolves hunt in forests, plains and snow at night. Light keeps them back.
func _spawn_wolves(pp: Vector3) -> void:
	if not is_night or manager == null or manager.count_kind(Animal.Kind.WOLF) >= 3:
		return
	var h := world.terrain.height_at(floori(pp.x), floori(pp.z))
	var bi := world.terrain.biome_at(floori(pp.x), floori(pp.z), h)
	if bi != TerrainGen.Biome.FOREST and bi != TerrainGen.Biome.PLAINS and bi != TerrainGen.Biome.SNOW:
		return
	if randf() > 0.4:
		return
	var pos := _dark_spot(pp)
	if pos == Vector3.INF:
		return
	if manager.count_kind(Animal.Kind.WOLF) == 0:
		toast.emit("Wolves howl in the dark. Keep a light close.")
	manager.spawn_one(Animal.Kind.WOLF, pos)


## Cave crawlers live in dark caves under the ground.
func _spawn_crawlers(pp: Vector3) -> void:
	if manager == null or manager.count_kind(Animal.Kind.CRAWLER) >= 3 or pp.y > 55.0:
		return
	if player.sky_exposure() > 0.12:
		return
	if randf() > 0.5:
		return
	for t in 10:
		var ang := randf() * TAU
		var rad := randf_range(10.0, 20.0)
		var x := floori(pp.x + cos(ang) * rad)
		var z := floori(pp.z + sin(ang) * rad)
		for y in range(floori(pp.y) + 3, floori(pp.y) - 10, -1):
			var b := world.get_block(x, y, z)
			if b == -1:
				break
			if b == Blocks.AIR and world.get_block(x, y + 1, z) == Blocks.AIR and Blocks.is_cube(world.get_block(x, y - 1, z)):
				var pos := Vector3(x + 0.5, y, z + 0.5)
				if not world.near_light(pos, 6.0):
					manager.spawn_one(Animal.Kind.CRAWLER, pos)
					return
				break


## Fish and turtles appear in water bodies near you.
func _spawn_aquatic(pp: Vector3) -> void:
	if manager == null:
		return
	var want_fish := manager.count_kind(Animal.Kind.FISH) < 14
	var want_turtle := manager.count_kind(Animal.Kind.TURTLE) < 4
	if not (want_fish or want_turtle) or randf() > 0.7:
		return
	for t in 10:
		var ang := randf() * TAU
		var rad := randf_range(8.0, 34.0)
		var x := floori(pp.x + cos(ang) * rad)
		var z := floori(pp.z + sin(ang) * rad)
		for y in range(Blocks.SEA + 1, Blocks.SEA - 14, -1):
			var b := world.get_block(x, y, z)
			if b == -1 or Blocks.is_cube(b):
				break
			if Blocks.is_water(b) and Blocks.is_water(world.get_block(x, y - 1, z)) and Blocks.is_water(world.get_block(x, y - 2, z)):
				var pos := Vector3(x + 0.5, y - 0.6, z + 0.5)
				if want_turtle and randf() < 0.25:
					manager.spawn_one(Animal.Kind.TURTLE, pos)
				elif want_fish:
					for i in 3:
						manager.spawn_one(Animal.Kind.FISH, pos + Vector3(randf_range(-1.0, 1.0), randf_range(-0.3, 0.2), randf_range(-1.0, 1.0)))
				return

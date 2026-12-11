class_name AnimalManager
extends Node
## Spawns animals when chunks load, simulates the ones near the player, handles hits and drops.

const MAX_ANIMALS := 60     # wild animals (deer, rabbits, foxes)
const MAX_VILLAGERS := 16   # all settlements together
const MAX_HOSTILE := 6      # corrupted beasts and echo hunters

var world: VoxelWorld
var player: Player
var animals: Array[Animal] = []
var mem: MemorySystem
var daytime := true
var _route := {}
var _route_t := 0.0


func setup(w: VoxelWorld, p: Player) -> void:
	world = w
	player = p
	world.chunk_loaded.connect(_on_chunk_loaded)
	world.chunk_unloaded.connect(_on_chunk_unloaded)


## Where the player spends the most time: the Echo Hunter patrols there. Vector3.INF if unknown.
func hot_target(ppos: Vector3) -> Vector3:
	var best := Vector3.INF
	var bn := 0
	for c in _route:
		var pos := Vector3(c.x * 8 + 4, ppos.y, c.y * 8 + 4)
		if Vector2(pos.x - ppos.x, pos.z - ppos.z).length() < 24.0:
			continue
		if _route[c] > bn:
			bn = _route[c]
			best = pos
	return best


func _process(delta: float) -> void:
	var pp := player.position
	_route_t += delta
	if _route_t >= 5.0:
		_route_t = 0.0
		var cell := Vector2i(floori(pp.x) >> 3, floori(pp.z) >> 3)
		_route[cell] = int(_route.get(cell, 0)) + 1
		if _route.size() > 300:
			# keep the memory bounded: fade every cell, forget the ones that reach zero
			for c in _route.keys():
				_route[c] = int(_route[c]) / 2
				if _route[c] <= 0:
					_route.erase(c)
			# hard limit: if halving was not enough, drop the least-visited cells
			if _route.size() > 300:
				var cells := _route.keys()
				cells.sort_custom(func(a, b): return _route[a] < _route[b])
				for i in range(0, _route.size() - 300):
					_route.erase(cells[i])
	for a in animals.duplicate():
		if not is_instance_valid(a):
			continue
		var d := Vector2(a.position.x - pp.x, a.position.z - pp.z).length()
		if d < 14.0 and mem != null and not mem.species_seen.has(a.kind):
			mem.species_seen[a.kind] = true
			mem.toast.emit("Journal: you spotted a %s." % Animal.KIND_NAMES[a.kind])
		if d > 110.0:
			remove(a)
			a.queue_free()
			continue
		if d < 70.0 and world.get_block(floori(a.position.x), floori(a.position.y), floori(a.position.z)) != -1:
			a.tick(minf(delta, 0.05), pp)


func remove(a: Animal) -> void:
	animals.erase(a)


func nearest_of(kind: int, pos: Vector3, max_dist: float) -> Animal:
	var best: Animal = null
	var bd := max_dist
	for a in animals:
		if a.kind != kind:
			continue
		var d := Vector2(a.position.x - pos.x, a.position.z - pos.z).length()
		if d < bd:
			bd = d
			best = a
	return best


## Animals trust players a region loves (0.5x flee distance) and fear those it resents (1.5x).
func fear_factor(pos: Vector3) -> float:
	if mem == null:
		return 1.0
	return mem.fear_factor(pos)


func count_wild() -> int:
	return count_kind(Animal.Kind.DEER) + count_kind(Animal.Kind.RABBIT) + count_kind(Animal.Kind.FOX)


## Each class has its own limit, so the total can never exceed 60 + 16 + 6.
func at_cap(kind: int) -> bool:
	match kind:
		Animal.Kind.VILLAGER:
			return count_kind(Animal.Kind.VILLAGER) >= MAX_VILLAGERS
		Animal.Kind.STALKER, Animal.Kind.ECHO, Animal.Kind.CRAWLER, Animal.Kind.WOLF:
			return count_kind(Animal.Kind.STALKER) + count_kind(Animal.Kind.ECHO) + count_kind(Animal.Kind.CRAWLER) + count_kind(Animal.Kind.WOLF) >= MAX_HOSTILE
		Animal.Kind.DOG:
			return count_kind(Animal.Kind.DOG) >= 1
		Animal.Kind.FISH:
			return count_kind(Animal.Kind.FISH) >= 14
		Animal.Kind.TURTLE:
			return count_kind(Animal.Kind.TURTLE) >= 4
	return count_wild() >= MAX_ANIMALS


func count_kind(kind: int) -> int:
	var n := 0
	for a in animals:
		if a.kind == kind:
			n += 1
	return n


func spawn_one(kind: int, pos: Vector3, extra: Dictionary = {}) -> Animal:
	if at_cap(kind):
		return null
	var a := Animal.new()
	a.setup(kind, world, self, int(extra.get("role", 0)))
	a.position = pos
	if extra.has("home"):
		a.home = extra["home"]
	if extra.has("settlement"):
		a.settlement = extra["settlement"]
	world.add_child(a)
	animals.append(a)
	return a


## Wild animals leave a region (an exodus): villagers and hostile creatures stay.
func scatter_region(rk: Vector2i) -> void:
	for a in animals.duplicate():
		if a.kind == Animal.Kind.DEER or a.kind == Animal.Kind.RABBIT or a.kind == Animal.Kind.FOX:
			if Vector2i(floori(a.position.x) >> 6, floori(a.position.z) >> 6) == rk:
				remove(a)
				a.queue_free()


func count_role(role: int) -> int:
	var n := 0
	for a in animals:
		if a.kind == Animal.Kind.VILLAGER and a.role == role:
			n += 1
	return n


func count_villagers(rk: Vector2i) -> int:
	var n := 0
	for a in animals:
		if a.kind == Animal.Kind.VILLAGER and a.settlement == rk:
			n += 1
	return n


func despawn_villagers(rk: Vector2i) -> void:
	for a in animals.duplicate():
		if a.kind == Animal.Kind.VILLAGER and a.settlement == rk:
			remove(a)
			a.queue_free()


func nearest_hostile(pos: Vector3, max_dist: float) -> Animal:
	var best: Animal = null
	var bd := max_dist
	for a in animals:
		if a.kind != Animal.Kind.STALKER and a.kind != Animal.Kind.ECHO and a.kind != Animal.Kind.CRAWLER and a.kind != Animal.Kind.WOLF:
			continue
		var d := Vector2(a.position.x - pos.x, a.position.z - pos.z).length()
		if d < bd:
			bd = d
			best = a
	return best


func villager_job(a: Animal) -> void:
	if mem == null:
		return
	if a.role == 0:
		mem.job_plant(a.home)
	elif a.role == 1 and not daytime:
		mem.job_light(a.position, a.home)


## True when the player carries a light close to pos (torch, lantern or flashlight).
func player_light_near(pos: Vector3) -> bool:
	if not (player.held_light.visible or player.flashlight.visible):
		return false
	return player.position.distance_to(pos) < 7.0


func on_killed(kind: int, pos: Vector3) -> void:
	if mem != null:
		mem.on_animal_killed(kind, pos)
	match kind:
		Animal.Kind.STALKER:
			if randf() < 0.6:
				player.inv.add(Items.MEMORY_SHARD, 1)
		Animal.Kind.ECHO:
			player.inv.add(Items.MEMORY_SHARD, 2)
		Animal.Kind.CRAWLER:
			if randf() < 0.15:
				player.inv.add(Items.MEMORY_SHARD, 1)
		Animal.Kind.WOLF:
			player.inv.add(Items.RAW_MEAT, 1)
		Animal.Kind.FISH:
			player.inv.add(Items.RAW_MEAT, 1)
		Animal.Kind.TURTLE:
			player.inv.add(Items.RAW_MEAT, 2)
		Animal.Kind.DEER:
			player.inv.add(Items.RAW_MEAT, randi_range(2, 3))
		Animal.Kind.RABBIT:
			player.inv.add(Items.RAW_MEAT, 1)
		Animal.Kind.FOX:
			player.inv.add(Items.RAW_MEAT, 1)


## Ray vs animal boxes. Returns {} or {"animal": Animal, "dist": float}.
func raycast(origin: Vector3, dir: Vector3, max_dist: float) -> Dictionary:
	var best: Animal = null
	var best_t := max_dist
	for a in animals:
		var mn := a.aabb_min()
		var mx := a.aabb_max()
		var t0 := 0.0
		var t1 := best_t
		var hit := true
		for i in 3:
			var d: float = dir[i]
			var o: float = origin[i]
			if absf(d) < 0.000001:
				if o < mn[i] or o > mx[i]:
					hit = false
					break
			else:
				var ta := (mn[i] - o) / d
				var tb := (mx[i] - o) / d
				if ta > tb:
					var tmp := ta
					ta = tb
					tb = tmp
				t0 = maxf(t0, ta)
				t1 = minf(t1, tb)
				if t0 > t1:
					hit = false
					break
		if hit and t0 < best_t:
			best_t = t0
			best = a
	if best == null:
		return {}
	return {"animal": best, "dist": best_t}


func _on_chunk_unloaded(key: Vector2i) -> void:
	for a in animals.duplicate():
		if Vector2i(floori(a.position.x) >> 4, floori(a.position.z) >> 4) == key:
			remove(a)
			a.queue_free()


func _on_chunk_loaded(key: Vector2i) -> void:
	if count_wild() >= MAX_ANIMALS or player == null:
		return
	var pc := Vector2i(floori(player.position.x) >> 4, floori(player.position.z) >> 4)
	var d := key - pc
	if d.x * d.x + d.y * d.y > (world.view_radius - 1) * (world.view_radius - 1):
		return
	var ch: Chunk = world.chunks.get(key)
	if ch == null:
		return
	var cx := key.x * 16 + 8
	var cz := key.y * 16 + 8
	var h := world.terrain.height_at(cx, cz)
	var bi := world.terrain.biome_at(cx, cz, h)
	var factor := mem.animal_factor(mem.region_key(cx, cz)) if mem != null else 1.0
	var deer_c := 0.0
	var rabbit_c := 0.0
	var fox_c := 0.0
	match bi:
		TerrainGen.Biome.FOREST:
			deer_c = 0.45
			rabbit_c = 0.6
			fox_c = 0.2
		TerrainGen.Biome.PLAINS:
			deer_c = 0.5
			rabbit_c = 0.45
			fox_c = 0.08
		TerrainGen.Biome.SNOW:
			rabbit_c = 0.25
			fox_c = 0.3
	deer_c *= factor
	rabbit_c *= factor
	fox_c *= factor
	if randf() < deer_c:
		_spawn_group(ch, Animal.Kind.DEER, randi_range(1, 3))
	if randf() < rabbit_c:
		_spawn_group(ch, Animal.Kind.RABBIT, randi_range(1, 3))
	if randf() < fox_c:
		_spawn_group(ch, Animal.Kind.FOX, 1)


func _spawn_group(ch: Chunk, kind: int, count: int) -> void:
	var base := _find_spot(ch)
	if base == Vector3.INF:
		return
	for i in count:
		if count_wild() >= MAX_ANIMALS:
			return
		var p := base + Vector3(randf_range(-2.5, 2.5), 0.0, randf_range(-2.5, 2.5))
		# keep inside the chunk and re-find the ground for the jittered column
		var gy := _ground_y(ch, floori(p.x) - ch.cx * 16, floori(p.z) - ch.cz * 16)
		if gy < 0:
			continue
		p.y = float(gy) + 1.0
		var a := Animal.new()
		a.setup(kind, world, self)
		a.position = p
		world.add_child(a)
		animals.append(a)


func _find_spot(ch: Chunk) -> Vector3:
	var pp := player.position
	for t in 8:
		var lx := randi_range(3, 12)
		var lz := randi_range(3, 12)
		var gy := _ground_y(ch, lx, lz)
		if gy < 0:
			continue
		var p := Vector3(ch.cx * 16 + lx + 0.5, gy + 1.0, ch.cz * 16 + lz + 0.5)
		if Vector2(p.x - pp.x, p.z - pp.z).length() < 14.0:
			continue
		return p
	return Vector3.INF


## Top solid y of a column if it is grass/snow with 2 air blocks above, else -1.
func _ground_y(ch: Chunk, lx: int, lz: int) -> int:
	if lx < 0 or lx >= 16 or lz < 0 or lz >= 16:
		return -1
	for y in range(Blocks.H - 3, 0, -1):
		var b: int = ch.data[lx + lz * 16 + y * 256]
		if b == 0 or b >= 32:
			continue
		if b != Blocks.GRASS and b != Blocks.SNOW:
			return -1
		var a1: int = ch.data[lx + lz * 16 + (y + 1) * 256]
		var a2: int = ch.data[lx + lz * 16 + (y + 2) * 256]
		if (a1 == 0 or a1 >= 32) and (a2 == 0 or a2 >= 32):
			return y
		return -1
	return -1

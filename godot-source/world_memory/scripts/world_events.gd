class_name WorldEvents
extends Node
## Occasional events that follow the state of the land you are in: rain, thunderstorms, droughts,
## animal migrations and exoduses, and ancient awakenings.

signal lightning

var mem: MemorySystem
var world: VoxelWorld
var player: Player
var manager: AnimalManager

var rain := 0.0        # 0..1, smoothed
var drought := 0.0     # 0..1, smoothed
var current := ""      # "", "rain", "storm", "drought", "awakening"
var time_left := 0.0

var _rain_target := 0.0
var _drought_target := 0.0
var _cooldown := 75.0
var _lightning_t := 8.0
var _awake := {}


func label() -> String:
	if current == "":
		return ""
	var names := {"rain": "Rain", "storm": "Thunderstorm", "drought": "Drought", "awakening": "Ancient Awakening"}
	var secs := int(time_left)
	return "%s (%d:%02d)" % [names[current], secs / 60, secs % 60]


func tick(delta: float, pp: Vector3) -> void:
	rain = move_toward(rain, _rain_target, delta * 0.25)
	drought = move_toward(drought, _drought_target, delta * 0.15)
	# rain makes things grow faster, drought slows them
	world.growth_mult = 2.0 if rain > 0.3 else (0.4 if drought > 0.3 else 1.0)
	mem.drought = drought > 0.3
	if current == "":
		_cooldown -= delta
		if _cooldown <= 0.0:
			_roll(pp)
		return
	time_left -= delta
	if current == "storm":
		_lightning_t -= delta
		if _lightning_t <= 0.0:
			_lightning_t = randf_range(6.0, 14.0)
			lightning.emit()
	elif current == "awakening":
		_awake_tick(pp)
	if time_left <= 0.0:
		_end()


func _dir_text(dx: float, dz: float) -> String:
	var idx := posmod(int(roundf(atan2(dx, -dz) / (PI / 4.0))), 8)
	return MemorySystem.DIRS[idx]


func _roll(pp: Vector3) -> void:
	_cooldown = randf_range(100.0, 170.0)
	var rk := mem.region_key(floori(pp.x), floori(pp.z))
	var r := mem.peek_region(rk)
	var nat := float(r["nature"])
	var dest := float(r["destruction"])
	var stab := mem.stability(r)
	var options: Array = [["none", 4.0]]
	options.append(["rain", 3.0 * (1.5 if nat > 60.0 else 1.0)])
	if stab < 45.0:
		options.append(["storm", 3.0])
	options.append(["drought", 2.0 if (nat < 50.0 or dest > 40.0) else 0.5])
	if nat >= 65.0 and mem.animal_factor(rk) >= 0.8:
		options.append(["migration", 2.0])
	if dest >= 40.0:
		options.append(["exodus", 3.0])
	if mem.era >= 2 and mem.is_night and not world.terrain.landmark_near(floori(pp.x), floori(pp.z), 120.0).is_empty():
		options.append(["awakening", 3.0])
	var total := 0.0
	for o in options:
		total += float(o[1])
	var pick := randf() * total
	var chosen := "none"
	for o in options:
		pick -= float(o[1])
		if pick <= 0.0:
			chosen = o[0]
			break
	match chosen:
		"rain":
			_begin("rain", 120.0, rk, "Rain moves in. The soil drinks, and young plants grow faster.")
			_rain_target = 0.6
		"storm":
			_begin("storm", 100.0, rk, "A violent storm breaks over the unsettled land.")
			_rain_target = 1.0
		"drought":
			_begin("drought", 240.0, rk, "A drought settles over the land. Plants grow slowly and weak ground withers.")
			_drought_target = 1.0
		"migration":
			_migration(pp, rk)
		"exodus":
			mem.exodus[rk] = mem.clock + 300.0
			manager.scatter_region(rk)
			mem._log(rk, "The animals have left this region. They remember the damage.", true)
		"awakening":
			_awaken(pp, rk)


func _begin(kind: String, duration: float, rk: Vector2i, text: String) -> void:
	current = kind
	time_left = duration
	mem._log(rk, text, true)


func _end() -> void:
	var was := current
	current = ""
	_rain_target = 0.0
	_drought_target = 0.0
	_awake = {}
	match was:
		"rain", "storm":
			mem.toast.emit("The rain eases.")
		"drought":
			mem.toast.emit("The drought breaks.")
		"awakening":
			mem.toast.emit("The ancient hum fades.")


func _migration(pp: Vector3, rk: Vector2i) -> void:
	if manager.count_wild() + 7 > AnimalManager.MAX_ANIMALS:
		return
	for t in 8:
		var ang := randf() * TAU
		var rad := randf_range(28.0, 46.0)
		var x := floori(pp.x + cos(ang) * rad)
		var z := floori(pp.z + sin(ang) * rad)
		var y := mem._grass_y(x, z, floori(pp.y))
		if y < 0:
			continue
		var n := 0
		for i in 6:
			var jx := x + randi_range(-3, 3)
			var jz := z + randi_range(-3, 3)
			var jy := mem._grass_y(jx, jz, floori(pp.y))
			if jy >= 0:
				manager.spawn_one(Animal.Kind.DEER, Vector3(jx + 0.5, jy + 1.0, jz + 0.5))
				n += 1
		if n > 0:
			mem._log(rk, "A herd of deer is passing through. The healthy land draws them in.", true)
			return


func _awaken(pp: Vector3, rk: Vector2i) -> void:
	var lm := world.terrain.landmark_near(floori(pp.x), floori(pp.z), 120.0)
	if lm.is_empty():
		return
	_awake = lm
	var dx: float = lm["x"] - pp.x
	var dz: float = lm["z"] - pp.z
	_begin("awakening", 100.0, rk, "The %s hums in the dark, %d m %s. Something old is awake." % [
		TerrainGen.LANDMARK_NAMES[lm["type"]], int(Vector2(dx, dz).length()), _dir_text(dx, dz)])


func _awake_tick(pp: Vector3) -> void:
	if _awake.is_empty():
		return
	if Vector2(_awake["x"] - pp.x, _awake["z"] - pp.z).length() < 25.0:
		mem._add_discovery(6)
		player.inv.add(Items.MEMORY_SHARD, 1)
		mem._log(mem.region_key(floori(pp.x), floori(pp.z)), "The ancient structure answered you. A Memory Shard formed in your hands.", true)
		_end()

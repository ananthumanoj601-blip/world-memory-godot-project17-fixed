extends Node3D

const SAVE_PATH := "user://world_memory.save"
const TERRAIN_VERSION := 3   # bump when terrain generation changes
const DAY_LENGTH := 1500.0  # seconds per full day (25 minutes)
const DAY_FRAC := 0.64      # share of the cycle that is daylight: ~16 min day, ~9 min night

var world: VoxelWorld
var player: Player
var hud: HUD
var inv_ui: InventoryUI
var tp_ui: TeleportUI
var mem: MemorySystem
var mem_ui: MemoryUI
var end_ui: EndingUI
var journal_ui: JournalUI
var trade_ui: TradeUI
var guide_ui: GuideUI
var cooking: Cooking
var guide_greeted := false
var debug_on := false
var _stress := false
var _stress_waiting := false
var _stress_start := 0.0
var _stress_idle := 1.5
var _stress_n := 0
var _stress_sum := 0.0
var _stress_max := 0.0
var _stress_last := 0.0
var _guide_t := 3.0
var _goal_t := 0.0
var events: WorldEvents
var rain_fx: GPUParticles3D
var corr_s := 0.0
var home_pos := Vector3.ZERO
var has_home := false
var back_pos := Vector3.ZERO
var has_back := false
var animals: AnimalManager
var exposure := 1.0
var exposure_target := 1.0
var sun: DirectionalLight3D
var moon: DirectionalLight3D
var env: Environment
var sky_mat: ProceduralSkyMaterial

var seed_value := 0
var phase := 0.12   # 0..1 through the day; 0 = sunrise
var use_saved := false
var spawn_pos := Vector3.ZERO
var hud_timer := 0.0
var save_note := ""
var _autosave_t := 0.0
var _f9_arm := 0.0
var toast := ""
var toast_t := 0.0


func _ready() -> void:
	randomize()
	var save := _read_save()
	seed_value = int(save.get("seed", randi() % 900000 + 1))
	phase = float(save.get("phase", 0.12))

	world = VoxelWorld.new()
	add_child(world)
	world.setup(seed_value)
	if not save.is_empty():
		world.edits = save.get("edits", {})
		world.memory = save.get("memory", {})

	player = Player.new()
	player.world = world
	add_child(player)

	hud = HUD.new()
	add_child(hud)
	hud.setup(12)
	inv_ui = InventoryUI.new()
	add_child(inv_ui)
	inv_ui.build(player)
	tp_ui = TeleportUI.new()
	add_child(tp_ui)
	tp_ui.build(player, world.terrain.spawn_xz, world.terrain.core_xz)
	tp_ui.request_surface.connect(teleport_surface)
	tp_ui.request_exact.connect(teleport_exact)
	tp_ui.request_set_home.connect(_set_home)
	tp_ui.request_landmark.connect(_tp_landmark)
	animals = AnimalManager.new()
	add_child(animals)
	animals.setup(world, player)
	player.animals = animals
	mem = MemorySystem.new()
	mem.world = world
	mem.player = player
	mem.manager = animals
	add_child(mem)
	animals.mem = mem
	world.player_edited.connect(mem.on_player_edit)
	world.tree_grown.connect(mem.on_tree_grown)
	mem.toast.connect(func(t: String):
		toast = t
		toast_t = 5.0)
	events = WorldEvents.new()
	events.mem = mem
	events.world = world
	events.player = player
	events.manager = animals
	add_child(events)
	events.lightning.connect(func(): hud.flash_white())
	mem_ui = MemoryUI.new()
	add_child(mem_ui)
	mem_ui.build(player, mem)
	trade_ui = TradeUI.new()
	add_child(trade_ui)
	trade_ui.build(player, mem)
	guide_ui = GuideUI.new()
	add_child(guide_ui)
	guide_ui.build(player)
	cooking = Cooking.new()
	cooking.world = world
	cooking.player = player
	add_child(cooking)
	cooking.message.connect(_say)
	player.message.connect(_say)
	player.collected.connect(func(id: int, n: int): hud.show_pickup("+%d %s" % [n, Items.name_of(id)]))
	player.interact_block.connect(func(pos: Vector3i, _b: int): cooking.use(pos, player.held_id()))
	player.talk_requested.connect(func(v: Animal):
		if v.kind == Animal.Kind.DOG:
			_say("The dog wags its tail and licks your hand.")
		elif v.role == 4:
			guide_ui.open()
		else:
			trade_ui.open(v))
	journal_ui = JournalUI.new()
	add_child(journal_ui)
	journal_ui.build(player, mem)
	end_ui = EndingUI.new()
	add_child(end_ui)
	end_ui.build(player)
	mem.ending_reached.connect(func(e: Dictionary): end_ui.show_ending(e, mem.summary_lines()))
	end_ui.new_world.connect(_new_world)
	player.selection_changed.connect(func(_i: int): hud.refresh(player))
	player.died.connect(_on_died)
	player.hurt.connect(func(_a: float): hud.flash())
	player.view_changed.connect(func(t: String):
		toast = t
		toast_t = 1.5)

	if save.has("pos"):
		use_saved = true
		spawn_pos = save["pos"]
		player.yaw = float(save.get("yaw", 0.0))
		player.pitch = float(save.get("pitch", 0.0))
		world.growth = save.get("growth", {})
		world.world_time = float(save.get("wtime", 0.0))
		var inv_data: Dictionary = save.get("inv", {})
		if inv_data.has("ids"):
			player.inv.ids = inv_data["ids"]
			player.inv.counts = inv_data["counts"]
		player.health = float(save.get("health", 20.0))
		player.hunger = float(save.get("hunger", 20.0))
		player.creative = bool(save.get("creative", false))
		has_home = bool(save.get("has_home", false))
		home_pos = save.get("home", Vector3.ZERO)
		guide_greeted = bool(save.get("greeted", false))
		if save.has("mem"):
			mem.from_dict(save["mem"])
		if int(save.get("tv", 0)) != TERRAIN_VERSION:
			toast = "This world was saved with older terrain, so builds may look buried or floating. Press F9 for a fresh world."
			toast_t = 10.0
	else:
		var s := world.terrain.spawn_xz
		spawn_pos = Vector3(s.x + 0.5, 80.0, s.y + 0.5)
		player.yaw = atan2(-10.0, -4.0)   # face the Memory Core shrine
	player.position = spawn_pos

	_setup_environment()
	_make_rain()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if not use_saved:
		toast = "Punch a tree for logs, then press E to craft. Eat apples from leaves and berries from bushes."
		toast_t = 8.0
	hud.refresh(player)
	if save_note != "":
		toast = save_note
		toast_t = 10.0


func _setup_environment() -> void:
	sky_mat = ProceduralSkyMaterial.new()
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_density = 0.009
	env.fog_sky_affect = 0.35
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.12
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 100.0
	add_child(sun)
	moon = DirectionalLight3D.new()
	moon.light_color = Color(0.55, 0.65, 1.0)
	moon.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(moon)
	_update_sky(0.0)


func _sun_angle() -> float:
	if phase < DAY_FRAC:
		return PI * phase / DAY_FRAC
	return PI + PI * (phase - DAY_FRAC) / (1.0 - DAY_FRAC)


func _update_sky(delta: float) -> void:
	var prev_phase := phase
	phase = fposmod(phase + delta / DAY_LENGTH, 1.0)
	if mem != null and phase < prev_phase:
		mem.on_new_day()
	var a := _sun_angle()
	var e := sin(a)
	var night := e < 0.05
	if mem != null:
		mem.is_night = night
		animals.daytime = not night
	sun.rotation_degrees = Vector3(-rad_to_deg(a), -35.0, 0.0)
	sun.light_energy = clampf(e * 1.6, 0.0, 1.3)
	var warm := clampf(e * 3.0, 0.0, 1.0)
	sun.light_color = Color(1.0, 0.72 + 0.24 * warm, 0.50 + 0.38 * warm)
	var t := smoothstep(-0.12, 0.22, e)
	moon.rotation_degrees = Vector3(-rad_to_deg(a + PI), -35.0, 0.0)
	moon.light_energy = (1.0 - t) * 0.10
	var top := Color(0.01, 0.015, 0.045).lerp(Color(0.28, 0.54, 0.95), t)
	var hor := Color(0.03, 0.045, 0.09).lerp(Color(0.72, 0.84, 0.96), t)
	var wet := events.rain if events != null else 0.0
	var dry := events.drought if events != null else 0.0
	top = top.lerp(Color(0.32, 0.34, 0.38), wet * 0.7).lerp(Color(0.62, 0.5, 0.35), dry * 0.3)
	hor = hor.lerp(Color(0.45, 0.48, 0.52), wet * 0.7).lerp(Color(0.9, 0.72, 0.45), dry * 0.35)
	sun.light_energy *= (1.0 - wet * 0.55)
	sky_mat.sky_top_color = top
	sky_mat.sky_horizon_color = hor
	sky_mat.ground_horizon_color = hor
	sky_mat.ground_bottom_color = hor.darkened(0.4)
	var target_corr := 0.0
	if mem != null and player != null:
		target_corr = mem.corruption(mem.region_key(floori(player.position.x), floori(player.position.z)))
	corr_s = lerpf(corr_s, target_corr, minf(1.0, delta * 0.8))
	var purple := Color(0.32, 0.08, 0.42)
	hor = hor.lerp(purple, corr_s * 0.6)
	sky_mat.sky_horizon_color = hor
	sky_mat.ground_horizon_color = hor
	env.fog_density = 0.009 + corr_s * 0.008 + wet * 0.006 + dry * 0.002
	env.fog_light_color = hor
	exposure = lerpf(exposure, exposure_target, minf(1.0, delta * 2.0))
	env.ambient_light_energy = lerpf(0.30, 1.0, t) * exposure * (1.0 - wet * 0.2)   # dark nights, caves and forest floors


func _process(delta: float) -> void:
	world.stream(player.position)
	if not player.active:
		_try_activate()
	_update_sky(delta)
	mem.tick(delta, player.position)
	_guide_t -= delta
	if _guide_t <= 0.0:
		_guide_t = 4.0
		_guide_tick()
	_goal_t -= delta
	if _goal_t <= 0.0:
		_goal_t = 0.6
		hud.set_goal(GuideUI.next_goal(player, mem) if player.active else "")
	events.tick(delta, player.position)
	rain_fx.global_position = player.position + Vector3(0, 13, 0)
	rain_fx.emitting = events.rain > 0.05 and exposure > 0.5
	rain_fx.amount_ratio = clampf(events.rain, 0.05, 1.0)
	_f9_arm = maxf(0.0, _f9_arm - delta)
	if _stress:
		_stress_step(delta)
	if debug_on:
		hud.set_debug(_debug_text())
	_autosave_t += delta
	if _autosave_t >= 180.0 and player.active and not player.ui_open:
		_autosave_t = 0.0
		if _save():
			toast = "Autosaved"
			toast_t = 1.5
	hud.set_progress(player.progress, player.progress_kind)
	toast_t -= delta
	hud_timer -= delta
	if hud_timer <= 0.0:
		hud_timer = 0.2
		exposure_target = player.sky_exposure() if player.active else 1.0
		_update_hud()


func _try_activate() -> void:
	var p := player.position
	if not world.is_ready_at(p):
		return
	if not use_saved:
		p.y = float(world.surface_y(floori(p.x), floori(p.z))) + 1.0
	player.position = p
	player._peak_y = p.y
	player.active = true


func _update_hud() -> void:
	var p := player.position
	var x := floori(p.x)
	var z := floori(p.z)
	var rm: Dictionary = world.memory.get(Vector2i(x >> 6, z >> 6), {})
	var core := world.terrain.core_xz
	var dist := Vector2(p.x - core.x, p.z - core.y).length()
	hud.refresh(player)
	hud.set_info("%d FPS   |   %s\nXYZ %d, %d, %d   |   Memory Core: %d m\nRegion (%d, %d): %s   Built %d   Broken %d\nHP %d  Hunger %d   |   Chunks %d   |   Era %d: %s%s%s" % [
		Engine.get_frames_per_second(), world.terrain.biome_name(x, z), x, floori(p.y), z, int(dist),
		x >> 6, z >> 6, mem.mood_of(mem.peek_region(Vector2i(x >> 6, z >> 6))), rm.get("built", 0), rm.get("broken", 0), int(player.health), int(player.hunger), world.chunks.size(),
		mem.era, MemorySystem.ERA_NAMES[mem.era], ("\n" + mem.sight_text) if mem.sight_text != "" and mem.era >= 3 else "",
		("\nEvent: " + events.label()) if events.label() != "" else ""])
	if toast_t > 0.0:
		hud.set_center(toast)
	elif not player.active:
		hud.set_center("Loading terrain...")
	elif player.unloaded_t > 0.0:
		hud.set_center("Loading terrain ahead...")
	elif Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		hud.set_center("Click to play")
	elif player.villager_prompt:
		var lv := player.look_villager
		if lv != null and is_instance_valid(lv) and lv.kind == Animal.Kind.DOG:
			hud.set_center("Press R to pet the dog")
		elif lv != null and is_instance_valid(lv) and lv.role == 4:
			hud.set_center("Press R to talk to V")
		else:
			hud.set_center("Press R to trade")
	else:
		hud.set_center("")


func _unhandled_input(event: InputEvent) -> void:
	if end_ui != null and end_ui.is_open():
		return
	if guide_ui != null and guide_ui.is_open():
		if event is InputEventKey and event.pressed and not event.echo and (event.keycode == KEY_ESCAPE or event.keycode == KEY_H):
			guide_ui.close()
		return
	if trade_ui != null and trade_ui.is_open():
		if event is InputEventKey and event.pressed and not event.echo and (event.keycode == KEY_ESCAPE or event.keycode == KEY_R):
			trade_ui.close()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F5:
			toast = "World saved" if _save() else "Saving failed. Your last good save is untouched."
			toast_t = 2.5
		elif event.keycode == KEY_H and player.active and not inv_ui.is_open() and not tp_ui.is_open() and not mem_ui.is_open() and not journal_ui.is_open():
			guide_ui.open()
		elif event.keycode == KEY_J and player.active and not inv_ui.is_open() and not tp_ui.is_open() and not mem_ui.is_open():
			if journal_ui.is_open():
				journal_ui.close()
			else:
				journal_ui.open()
		elif event.keycode == KEY_ESCAPE and journal_ui.is_open():
			journal_ui.close()
		elif event.keycode == KEY_M and player.active and not inv_ui.is_open() and not tp_ui.is_open() and not journal_ui.is_open():
			if mem_ui.is_open():
				mem_ui.close()
			else:
				mem_ui.open()
		elif event.keycode == KEY_E and player.active and not tp_ui.is_open() and not mem_ui.is_open() and not journal_ui.is_open():
			if inv_ui.is_open():
				inv_ui.close()
			else:
				inv_ui.open()
		elif event.keycode == KEY_T and player.active and not inv_ui.is_open() and not mem_ui.is_open() and not journal_ui.is_open():
			if tp_ui.is_open():
				tp_ui.close()
			else:
				tp_ui.open(has_home, has_back)
		elif event.keycode == KEY_ESCAPE and inv_ui.is_open():
			inv_ui.close()
		elif event.keycode == KEY_ESCAPE and tp_ui.is_open():
			tp_ui.close()
		elif event.keycode == KEY_ESCAPE and mem_ui.is_open():
			mem_ui.close()
		elif event.keycode == KEY_F6 and player.active:
			player.set_creative(not player.creative)
			toast = "Creative mode: unlimited blocks, instant mining, flying (F)" if player.creative else "Survival mode"
			toast_t = 3.0
			hud.refresh(player)
		elif event.keycode == KEY_F3:
			debug_on = not debug_on
			hud.set_debug("")
		elif event.keycode == KEY_F7:
			_stress = not _stress
			_stress_waiting = false
			_stress_idle = 1.5
			if _stress:
				_stress_n = 0
				_stress_sum = 0.0
				_stress_max = 0.0
			_say("Stress test ON: random far teleports. Watch F3. Press F7 to stop." if _stress else "Stress test OFF.")
			debug_on = debug_on or _stress
		elif event.keycode == KEY_F9:
			if _f9_arm > 0.0:
				_new_world()
			else:
				_f9_arm = 4.0
				toast = "Press F9 again to delete this world and start a new one."
				toast_t = 4.0


func _abs(p: String) -> String:
	return ProjectSettings.globalize_path(p)


## A save is only trusted if it parses into a dictionary that has the essentials.
func _try_read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var v = f.get_var()
	f.close()
	if v is Dictionary:
		return _sanitize(v)
	return {}


func _finite(x) -> bool:
	return (x is float or x is int) and not is_nan(float(x)) and not is_inf(float(x))


## A real, reachable position: finite numbers, inside a sane distance from the origin and a sane height.
func _pos_ok(p: Vector3) -> bool:
	return _finite(p.x) and _finite(p.y) and _finite(p.z) \
		and absf(p.x) <= 500000.0 and absf(p.z) <= 500000.0 and p.y > -100.0 and p.y < 1000.0


## Keeps only well-formed parts of a loaded save. Returns {} if the essentials are broken.
func _sanitize(v: Dictionary) -> Dictionary:
	if not (v.get("seed") is int) or not (v.get("pos") is Vector3) or not _pos_ok(v["pos"]):
		return {}
	var out := v.duplicate()
	# block edits: Vector2i -> {index: block id}, indices inside a chunk, ids in range
	var edits := {}
	var e = v.get("edits", {})
	if e is Dictionary:
		for k in e:
			if k is Vector2i and e[k] is Dictionary:
				var ce := {}
				for idx in e[k]:
					var id = e[k][idx]
					if idx is int and idx >= 0 and idx < Blocks.CS * Blocks.CS * Blocks.H and id is int and Blocks.is_valid_id(id):
						ce[idx] = id
				if not ce.is_empty():
					edits[k] = ce
	out["edits"] = edits
	# inventory arrays must be the right size
	var inv = v.get("inv", {})
	var inv_ok: bool = inv is Dictionary and inv.get("ids") is PackedInt32Array and inv.get("counts") is PackedInt32Array
	if inv_ok:
		inv_ok = inv["ids"].size() == Inventory.SIZE and inv["counts"].size() == Inventory.SIZE
	if inv_ok:
		# every slot must hold a real item and a sensible stack, otherwise the slot is cleared
		var ids := PackedInt32Array(inv["ids"])
		var counts := PackedInt32Array(inv["counts"])
		for i in Inventory.SIZE:
			var good := Items.is_valid_item(ids[i]) and (ids[i] == 0 and counts[i] == 0 or ids[i] != 0 and counts[i] >= 1 and counts[i] <= Items.max_stack(ids[i]))
			if not good:
				ids[i] = 0
				counts[i] = 0
		out["inv"] = {"ids": ids, "counts": counts}
	else:
		out.erase("inv")
	# berry and sapling growth timers
	var growth := {}
	var wt := 0.0
	if _finite(v.get("wtime")):
		wt = maxf(0.0, float(v["wtime"]))
	var g = v.get("growth", {})
	if g is Dictionary:
		for k in g:
			if k is Vector3i and k.y >= 0 and k.y < Blocks.H and _finite(g[k]):
				# a timer is a moment in world time: never in the far future, never negative
				growth[k] = clampf(float(g[k]), 0.0, wt + 600.0)
	out["growth"] = growth
	# vitals: finite, 0..20. A saved health of 0 means the player had died, so they wake with full health.
	for key in ["health", "hunger"]:
		if v.has(key):
			if _finite(v[key]):
				out[key] = clampf(float(v[key]), 0.0, 20.0)
			else:
				out.erase(key)
	if out.has("health") and float(out["health"]) <= 0.0:
		out["health"] = 20.0
	for key in ["phase", "wtime", "yaw", "pitch"]:
		if v.has(key):
			if not _finite(v[key]):
				out.erase(key)
			elif key == "phase":
				out[key] = clampf(float(v[key]), 0.0, 1.0)
			elif key == "wtime":
				out[key] = maxf(0.0, float(v[key]))
			elif key == "pitch":
				out[key] = clampf(float(v[key]), -1.55, 1.55)
	if v.has("home") and not (v["home"] is Vector3 and _pos_ok(v["home"])):
		out.erase("home")
		out["has_home"] = false
	# world memory: keep well-formed regions and history only
	if v.has("mem"):
		if v["mem"] is Dictionary:
			out["mem"] = _sanitize_mem(v["mem"])
		else:
			out.erase("mem")
	return out


func _sanitize_mem(d: Dictionary) -> Dictionary:
	var out := d.duplicate()
	var regions := {}
	var r = d.get("regions", {})
	if r is Dictionary:
		for k in r:
			var ok: bool = k is Vector2i and r[k] is Dictionary
			var rc := {}
			if ok:
				rc = r[k].duplicate()
				for f in ["nature", "cap", "destruction", "civ", "activity", "discovery"]:
					if _finite(rc.get(f)):
						rc[f] = clampf(float(rc[f]), 0.0, 100.0)
					else:
						ok = false
				for f in ["ax", "az"]:
					if rc.has(f):
						if _finite(rc[f]):
							rc[f] = clampf(float(rc[f]), -1.0e9, 1.0e9)
						else:
							rc.erase(f)
				if rc.has("an"):
					if _finite(rc["an"]):
						rc["an"] = clampf(float(rc["an"]), 0.0, 1.0e7)
					else:
						rc.erase("an")
				for f in ["help", "harm"]:
					if rc.has(f):
						if _finite(rc[f]):
							rc[f] = clampf(float(rc[f]), 0.0, 100000.0)
						else:
							rc.erase(f)
				if not (rc.get("mood") is String):
					ok = false
			if ok:
				regions[k] = rc
	out["regions"] = regions
	var history := []
	var h = d.get("history", [])
	if h is Array:
		# keep only the most recent 80 entries (the runtime limit), each bounded in size
		for e in h.slice(maxi(0, h.size() - 80)):
			if e is Dictionary and e.get("r") is Vector2i and e.get("day") is int and e.get("text") is String \
					and absi(e["r"].x) <= 10000 and absi(e["r"].y) <= 10000:
				history.append({"day": clampi(e["day"], 1, 100000), "r": e["r"], "text": String(e["text"]).substr(0, 200)})
	out["history"] = history
	for key in ["visited", "landmarks"]:
		if d.has(key) and not (d[key] is Dictionary):
			out.erase(key)
	# journal data: landmark records, species seen, visited regions, settlements
	var clean_lm := {}
	var lms = d.get("landmarks", {})
	if lms is Dictionary:
		for k in lms:
			if not (k is Vector2i):
				continue
			var lv = lms[k]
			if lv is bool:
				clean_lm[k] = true   # older saves
			elif lv is Dictionary and lv.get("type") is int and lv["type"] >= 0 and lv["type"] < TerrainGen.LANDMARK_NAMES.size() \
					and _finite(lv.get("x")) and _finite(lv.get("z")) and absf(float(lv["x"])) <= 500000.0 and absf(float(lv["z"])) <= 500000.0:
				clean_lm[k] = {"type": lv["type"], "x": int(lv["x"]), "z": int(lv["z"])}
	out["landmarks"] = clean_lm
	var clean_ru := {}
	var rus = d.get("ruins", {})
	if rus is Dictionary:
		for k in rus:
			var rv = rus[k]
			if k is Vector2i and rv is Dictionary and _finite(rv.get("x")) and _finite(rv.get("y")) and _finite(rv.get("z")) \
					and rv.get("lore") is int and rv["lore"] >= 0 and rv["lore"] < MemorySystem.DEEP_LORE.size() \
					and absf(float(rv["x"])) <= 500000.0 and absf(float(rv["z"])) <= 500000.0 and float(rv["y"]) >= 0.0 and float(rv["y"]) < 200.0:
				clean_ru[k] = {"x": int(rv["x"]), "y": int(rv["y"]), "z": int(rv["z"]), "lore": rv["lore"]}
	out["ruins"] = clean_ru
	var clean_sp := {}
	var sps = d.get("species", {})
	if sps is Dictionary:
		for k in sps:
			if k is int and k >= 0 and k < Animal.KIND_NAMES.size():
				clean_sp[k] = true
	out["species"] = clean_sp
	var clean_vis := {}
	var vis = d.get("visited", {})
	if vis is Dictionary:
		for k in vis:
			if k is Vector2i:
				clean_vis[k] = true
	out["visited"] = clean_vis
	var clean_st := {}
	var sts = d.get("settlements", {})
	if sts is Dictionary:
		for k in sts:
			var sv = sts[k]
			if k is Vector2i and sv is Dictionary and _finite(sv.get("x")) and _finite(sv.get("z")) \
					and absf(float(sv["x"])) <= 500000.0 and absf(float(sv["z"])) <= 500000.0:
				clean_st[k] = {"x": int(sv["x"]), "z": int(sv["z"])}
	out["settlements"] = clean_st
	var limits := {"days": [1, 100000], "era": [1, 4], "offerings": [0, 100000], "discovery": [0, 100]}
	for key in limits:
		if d.has(key):
			if d[key] is int:
				out[key] = clampi(d[key], limits[key][0], limits[key][1])
			else:
				out.erase(key)
	for key in ["found_shrine", "first_crystal", "first_core_use"]:
		if d.has(key) and not (d[key] is bool):
			out.erase(key)
	if d.has("ending_seen") and not (d["ending_seen"] is String):
		out.erase("ending_seen")
	if d.has("stats"):
		var st = d["stats"]
		var st_ok: bool = st is Dictionary
		if st_ok:
			for f in ["logs", "hunted", "planted", "grown", "built", "beasts", "echoes"]:
				if not (st.get(f) is int) or st[f] < 0:
					st_ok = false
		if not st_ok:
			out.erase("stats")
	return out


func _read_save() -> Dictionary:
	var d := _try_read(SAVE_PATH)
	if not d.is_empty():
		return d
	d = _try_read(SAVE_PATH + ".bak")
	if not d.is_empty():
		save_note = "The main save was damaged, so your previous backup was loaded."
		return d
	if FileAccess.file_exists(SAVE_PATH):
		# keep the unreadable file instead of overwriting it
		DirAccess.rename_absolute(_abs(SAVE_PATH), _abs(SAVE_PATH + ".corrupt"))
		save_note = "The save could not be read. A new world was started; the old file was kept as world_memory.save.corrupt."
	return {}


## Writes to a temporary file first, keeps the previous good save as a backup, then swaps.
func _save() -> bool:
	var tmp := SAVE_PATH + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_var({
		"seed": seed_value, "edits": world.edits, "memory": world.memory,
		"pos": player.position, "yaw": player.yaw, "pitch": player.pitch, "phase": phase,
		"inv": {"ids": player.inv.ids, "counts": player.inv.counts},
		"health": player.health, "hunger": player.hunger, "creative": player.creative,
		"growth": world.growth, "wtime": world.world_time,
		"home": home_pos, "has_home": has_home, "mem": mem.to_dict(), "tv": TERRAIN_VERSION, "greeted": guide_greeted,
	})
	f.close()
	if _try_read(tmp).is_empty():
		return false   # the new file did not verify; keep the old one untouched
	if FileAccess.file_exists(SAVE_PATH):
		# only a valid current save becomes the backup (never overwrite a good backup with a damaged file)
		if not _try_read(SAVE_PATH).is_empty():
			if DirAccess.copy_absolute(_abs(SAVE_PATH), _abs(SAVE_PATH + ".bak")) != OK or _try_read(SAVE_PATH + ".bak").is_empty():
				return false   # could not make a safe backup; leave everything as it was
		if DirAccess.remove_absolute(_abs(SAVE_PATH)) != OK:
			return false
	var moved := DirAccess.rename_absolute(_abs(tmp), _abs(SAVE_PATH)) == OK
	if not moved or _try_read(SAVE_PATH).is_empty():
		# the swap failed: put a good file back (the verified new one if it still exists, else the backup)
		for src in [tmp, SAVE_PATH + ".bak"]:
			if FileAccess.file_exists(src):
				DirAccess.copy_absolute(_abs(src), _abs(SAVE_PATH))
				if not _try_read(SAVE_PATH).is_empty():
					return src == tmp
		return false
	return true


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and player != null and player.active:
		_save()


func _on_died() -> void:
	toast = "You died. Waking up near the shrine..."
	toast_t = 3.5
	var sp := world.terrain.spawn_xz
	spawn_pos = Vector3(sp.x + 0.5, 80.0, sp.y + 0.5)
	use_saved = false
	player.active = false
	player.position = spawn_pos
	player.respawn()
	if inv_ui.is_open():
		inv_ui.close()


# ---------------------------------------------------------------- teleporting

func teleport_surface(x: int, z: int) -> void:
	_begin_teleport(Vector3(x + 0.5, 90.0, z + 0.5), false)


func teleport_exact(kind: String) -> void:
	if kind == "home" and has_home:
		_begin_teleport(home_pos, true)
	elif kind == "back" and has_back:
		_begin_teleport(back_pos, true)


func _begin_teleport(pos: Vector3, exact: bool) -> void:
	back_pos = player.position
	has_back = true
	spawn_pos = pos
	use_saved = exact
	player.active = false
	player.position = pos
	player.vel = Vector3.ZERO
	player._peak_y = pos.y
	tp_ui.close()
	toast = "Teleporting..."
	toast_t = 1.5


func _set_home() -> void:
	home_pos = player.position
	has_home = true
	toast = "Home set"
	toast_t = 2.0
	tp_ui.close()


func _tp_landmark() -> void:
	var lm := world.terrain.find_landmark(Vector2i(floori(player.position.x), floori(player.position.z)), 6)
	if lm.is_empty():
		toast = "No landmark found nearby."
		toast_t = 3.0
		tp_ui.close()
		return
	teleport_surface(int(lm["x"]) + 9, int(lm["z"]))
	toast = "Heading to the %s..." % TerrainGen.LANDMARK_NAMES[lm["type"]]
	toast_t = 3.0


func _new_world() -> void:
	for suffix in ["", ".bak", ".tmp", ".corrupt"]:
		if FileAccess.file_exists(SAVE_PATH + suffix):
			DirAccess.remove_absolute(_abs(SAVE_PATH + suffix))
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	get_tree().reload_current_scene()


## Rain: streaks that follow the player, hidden under roofs and in caves.
func _make_rain() -> void:
	rain_fx = GPUParticles3D.new()
	rain_fx.amount = 1400
	rain_fx.lifetime = 1.1
	rain_fx.emitting = false
	rain_fx.visibility_aabb = AABB(Vector3(-22, -28, -22), Vector3(44, 40, 44))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(16, 0.5, 16)
	pm.direction = Vector3(0, -1, 0)
	pm.spread = 3.0
	pm.initial_velocity_min = 22.0
	pm.initial_velocity_max = 26.0
	pm.gravity = Vector3(0, -8, 0)
	rain_fx.process_material = pm
	var qm := QuadMesh.new()
	qm.size = Vector2(0.025, 0.7)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.72, 0.82, 1.0, 0.45)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	qm.material = mat
	rain_fx.draw_pass_1 = qm
	rain_fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(rain_fx)


func _say(text: String) -> void:
	toast = text
	toast_t = 4.0


## V and his dog live near where you started. They appear whenever you are close, and V greets you once.
func _guide_tick() -> void:
	if not player.active:
		return
	var sp := world.terrain.spawn_xz
	var gx := sp.x + 4
	var gz := sp.y - 3
	var dist := Vector2(player.position.x - gx, player.position.z - gz).length()
	if dist > 70.0:
		return
	if animals.count_role(4) == 0:
		var y := mem._top_y(gx, gz, floori(player.position.y))
		if y >= 0:
			var home := Vector3(gx + 0.5, y + 1.0, gz + 0.5)
			animals.spawn_one(Animal.Kind.VILLAGER, home, {"role": 4, "home": home, "settlement": Vector2i(99999, 99999)})
			if animals.count_kind(Animal.Kind.DOG) == 0:
				animals.spawn_one(Animal.Kind.DOG, home + Vector3(1.5, 0.0, 0.5), {"role": 9, "home": home, "settlement": Vector2i(99999, 99999)})
	elif not guide_greeted and dist < 9.0:
		guide_greeted = true
		_say("V: Welcome, traveler! Press R while looking at me and I will show you how this world works. (H opens my guide anywhere.)")
		toast_t = 9.0


# ---------------------------------------------------------------- developer test tools (F3 overlay, F7 stress)

## F7: teleports to random far places and records how long the terrain takes to become playable.
func _stress_step(delta: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if not player.active:
		return
	if _stress_waiting:
		_stress_waiting = false
		_stress_last = now - _stress_start
		_stress_n += 1
		_stress_sum += _stress_last
		_stress_max = maxf(_stress_max, _stress_last)
		_stress_idle = 1.5
		return
	_stress_idle -= delta
	if _stress_idle <= 0.0:
		teleport_surface(randi_range(-4000, 4000), randi_range(-4000, 4000))
		_stress_waiting = true
		_stress_start = now


func _debug_text() -> String:
	var st := world.debug_stats()
	var pc := Vector2i(floori(player.position.x) >> 4, floori(player.position.z) >> 4)
	var ch: Chunk = world.chunks.get(pc)
	var hash_txt := str(ch.gen_hash) if ch != null else "not loaded"
	var avg := _stress_sum / float(maxi(_stress_n, 1))
	return "STREAMING  chunks %d | generating %d/%d | meshing %d/%d | dirty %d | water queue %d\nPlayer chunk (%d, %d)  generated-terrain hash: %s\nAnimals %d (wild %d, villagers %d) | lights %d | growth timers %d | regions %d\nStress teleports %d | last wait %.2f s | average %.2f s | worst %.2f s" % [
		st["chunks"], st["gen"], st["max_gen"], st["mesh"], st["max_mesh"], st["dirty"], st["water"],
		pc.x, pc.y, hash_txt,
		animals.animals.size(), animals.count_wild(), animals.count_kind(Animal.Kind.VILLAGER), st["lights"], st["growth"], mem.regions.size(),
		_stress_n, _stress_last, avg, _stress_max]

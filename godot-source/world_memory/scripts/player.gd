class_name Player
extends Node3D
## First-person survival controller: voxel collision, mining, placing, eating, health and hunger.

signal selection_changed(index: int)
signal died
signal view_changed(text: String)
signal hurt(amount: float)
signal talk_requested(villager: Animal)
signal interact_block(pos: Vector3i, block: int)
signal collected(id: int, n: int)
signal message(text: String)

const HW := 0.3
const HEIGHT := 1.8
const EYE := 1.62
const GRAVITY := 28.0
const JUMP_SPEED := 8.6
const WALK := 4.6
const SPRINT := 7.4
const REACH := 4.5

var world: VoxelWorld
var animals: AnimalManager
var cam: Camera3D
var highlight: MeshInstance3D
var held_light: OmniLight3D
var flashlight: SpotLight3D
var held_root: Node3D
var head: Node3D
var fp_arm: Node3D
var model: Node3D
var head_pivot: Node3D
var arm_l: Node3D
var arm_r: Node3D
var leg_l: Node3D
var leg_r: Node3D
var tp_hand: Node3D
var view_mode := 0   # 0 first person, 1 third person behind, 2 third person in front
var _model_meshes: Array[MeshInstance3D] = []
var _walk_phase := 0.0
var _swing_t := 0.0
var _swing_phase := 0.0
var _swing_amt := 0.0

var inv := Inventory.new()
var creative := false
var health := 20.0
var hunger := 20.0
var air := 10.0

var vel := Vector3.ZERO
var on_floor := false
var in_water := false
var flying := false
var sprinting := false
var active := false
var ui_open := false
var yaw := 0.0
var pitch := 0.0
var selected := 0
var target := {}

var progress := 0.0
var progress_kind := 0   # 0 none, 1 breaking, 2 eating

var _act_cd := 0.0
var _break_pos := Vector3i.ZERO
var _break_t := 0.0
var _breaking := false
var _eat_t := 0.0
var _peak_y := 0.0
var _hunger_dmg_t := 0.0
var _regen_t := 0.0
var _drown_t := 0.0
var _flick_t := 0.0
var _last_held := -1
var _dead := false
var _g_down := false
var _eat_amt := 0.0
var unloaded_t := 0.0
var _hit_unloaded := false
var look_villager: Animal
var villager_prompt := false

# creative-mode palette (unlimited blocks)
var palette: Array[int] = [Blocks.GRASS, Blocks.DIRT, Blocks.STONE, Blocks.PLANKS, Blocks.LOG, Blocks.SAND, Blocks.LEAVES, Blocks.BRICK, Blocks.TORCH, Blocks.CAMPFIRE, Blocks.LANTERN, Blocks.CRYSTAL]


func _ready() -> void:
	cam = Camera3D.new()
	cam.position = Vector3(0, EYE, 0)
	cam.fov = 75.0
	cam.near = 0.05
	cam.far = 500.0
	add_child(cam)
	highlight = _make_highlight()
	add_child(highlight)

	# lights follow where the player looks, whatever the camera view
	head = Node3D.new()
	head.position = Vector3(0, EYE, 0)
	add_child(head)
	held_light = OmniLight3D.new()
	held_light.position = Vector3(0.2, 0.1, 0.1)   # at the eye: lights the item face you see and the world ahead
	held_light.omni_attenuation = 1.3
	held_light.visible = false
	head.add_child(held_light)
	flashlight = SpotLight3D.new()
	flashlight.position = Vector3(0.0, 0.0, -0.25)   # in front of the eye, beyond your hand and body
	flashlight.spot_range = 50.0
	flashlight.spot_angle = 30.0
	flashlight.spot_attenuation = 0.7
	flashlight.light_energy = 4.5
	flashlight.light_color = Color(1.0, 0.97, 0.88)
	flashlight.shadow_enabled = true
	flashlight.light_cull_mask = 0xFFFFF & ~2   # layer 2 = your own body: it neither blocks nor receives this light
	flashlight.visible = false
	head.add_child(flashlight)

	# first-person arm and the item in your hand
	fp_arm = Node3D.new()
	fp_arm.position = FP_REST
	cam.add_child(fp_arm)
	_mk_box(fp_arm, Vector3(0.1, 0.1, 0.32), Vector3(0, 0, -0.16), SHIRT, false)            # sleeve
	_mk_box(fp_arm, Vector3(0.08, 0.08, 0.2), Vector3(0, 0, -0.42), SKIN, false)            # forearm
	_mk_box(fp_arm, Vector3(0.1, 0.1, 0.09), Vector3(0, 0, -0.56), SKIN, false)             # fist
	_mk_box(fp_arm, Vector3(0.1, 0.03, 0.06), Vector3(0, -0.055, -0.55), SKIN.darkened(0.08), false)   # curled fingers
	_mk_box(fp_arm, Vector3(0.03, 0.04, 0.07), Vector3(-0.06, 0.02, -0.55), SKIN, false)    # thumb
	held_root = Node3D.new()
	held_root.position = Vector3(0.0, 0.0, -0.56)   # the grip point is inside the fist
	fp_arm.add_child(held_root)

	_build_model()
	_set_view_mode(0)


const FP_REST := Vector3(0.27, -0.30, -0.12)
const SKIN := Color(0.92, 0.74, 0.60)
const SHIRT := Color(0.18, 0.48, 0.70)
const PANTS := Color(0.22, 0.24, 0.46)


func _mk_box(parent: Node3D, size: Vector3, pos: Vector3, color: Color, shadows: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 1.0
	mi.material_override = m
	mi.position = pos
	if not shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _mbox(parent: Node3D, size: Vector3, pos: Vector3, color: Color) -> void:
	var mi := _mk_box(parent, size, pos, color, true)
	mi.layers = 2   # body parts live on layer 2 (see flashlight cull mask)
	_model_meshes.append(mi)


## A blocky character facing -Z, like the camera.
func _build_model() -> void:
	var hair := Color(0.22, 0.14, 0.08)
	var shoe := Color(0.12, 0.10, 0.10)
	model = Node3D.new()
	add_child(model)
	_mbox(model, Vector3(0.5, 0.7, 0.26), Vector3(0, 1.05, 0), SHIRT)
	head_pivot = Node3D.new()
	head_pivot.position = Vector3(0, 1.4, 0)
	model.add_child(head_pivot)
	_mbox(head_pivot, Vector3(0.42, 0.42, 0.42), Vector3(0, 0.21, 0), SKIN)
	_mbox(head_pivot, Vector3(0.45, 0.13, 0.45), Vector3(0, 0.41, 0), hair)
	_mbox(head_pivot, Vector3(0.45, 0.3, 0.1), Vector3(0, 0.24, 0.19), hair)
	_mbox(head_pivot, Vector3(0.07, 0.07, 0.02), Vector3(0.1, 0.24, -0.215), Color(0.1, 0.1, 0.15))
	_mbox(head_pivot, Vector3(0.07, 0.07, 0.02), Vector3(-0.1, 0.24, -0.215), Color(0.1, 0.1, 0.15))
	for side in [-1.0, 1.0]:
		var arm := Node3D.new()
		arm.position = Vector3(side * 0.33, 1.4, 0)
		model.add_child(arm)
		_mbox(arm, Vector3(0.16, 0.38, 0.16), Vector3(0, -0.19, 0), SHIRT)
		_mbox(arm, Vector3(0.15, 0.32, 0.15), Vector3(0, -0.54, 0), SKIN)
		var leg := Node3D.new()
		leg.position = Vector3(side * 0.13, 0.7, 0)
		model.add_child(leg)
		_mbox(leg, Vector3(0.2, 0.55, 0.2), Vector3(0, -0.275, 0), PANTS)
		_mbox(leg, Vector3(0.2, 0.15, 0.24), Vector3(0, -0.625, -0.02), shoe)
		if side < 0.0:
			arm_l = arm
			leg_l = leg
		else:
			arm_r = arm
			leg_r = leg
	tp_hand = Node3D.new()
	tp_hand.position = Vector3(0, -0.62, -0.1)
	tp_hand.rotation_degrees = Vector3(-90, 0, 0)
	tp_hand.scale = Vector3(1.5, 1.5, 1.5)
	arm_r.add_child(tp_hand)


func _set_view_mode(m: int) -> void:
	view_mode = m
	fp_arm.visible = m == 0
	tp_hand.visible = m != 0   # otherwise a second, animated copy of your item shows in first person
	# first person: no body at all, so nothing appears inside the camera or in front of the flashlight
	model.visible = m != 0
	for mi in _model_meshes:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	flashlight.shadow_enabled = m == 0   # in third person your own body would shade the beam
	view_changed.emit(["First person", "Third person (behind)", "Third person (front)"][m])


func _cam_distance(eye_local: Vector3, dir_local: Vector3, max_d: float) -> float:
	var origin := to_global(eye_local)
	var gdir := (global_transform.basis * dir_local).normalized()
	var hit := world.raycast(origin, gdir, max_d + 0.4)
	if hit.is_empty():
		return max_d
	return maxf(0.3, float(hit["dist"]) - 0.35)


func _eye_origin() -> Vector3:
	return global_position + Vector3(0, EYE, 0)


func _look_dir() -> Vector3:
	return -(global_transform.basis * (Basis(Vector3.RIGHT, pitch) * Vector3(0, 0, 1)))


func _update_view(delta: float) -> void:
	head.rotation.x = pitch
	var eye := Vector3(0, EYE, 0)
	if view_mode == 0:
		cam.position = eye
		cam.rotation = Vector3(pitch, 0, 0)
	elif view_mode == 1:
		var off := Basis(Vector3.RIGHT, pitch) * Vector3(0, 0, 1)
		cam.position = eye + off * _cam_distance(eye, off, 4.2)
		cam.rotation = Vector3(pitch, 0, 0)
	else:
		var off2 := Vector3(0, 0.12, -1).normalized()
		cam.position = eye + off2 * _cam_distance(eye, off2, 3.4)
		cam.rotation = Vector3(-0.12, PI, 0)
	# animation: walking, and swinging the arm when you mine, hit or place
	var speed := Vector2(vel.x, vel.z).length()
	_walk_phase += speed * delta * 1.7
	var walk := clampf(speed / 4.6, 0.0, 1.4)
	var sw := sin(_walk_phase) * 0.75 * walk
	_swing_t = maxf(0.0, _swing_t - delta)
	var swinging := _swing_t > 0.0
	_swing_amt = move_toward(_swing_amt, 1.0 if swinging else 0.0, delta * 8.0)
	if swinging:
		_swing_phase += delta * 14.0
	var chop := 0.5 - 0.5 * cos(_swing_phase)
	_eat_amt = move_toward(_eat_amt, 1.0 if (progress_kind == 2 and _eat_t > 0.0) else 0.0, delta * 5.0)
	var wind := sin(_swing_phase)   # a small wind-up lifts the arm, then it strikes down
	var rx := -0.14 + 0.30 * wind * _swing_amt - 0.75 * chop * _swing_amt + sw * 0.1
	var bite := sin(_eat_t * 16.0) * 0.04 * _eat_amt
	fp_arm.rotation = Vector3(lerpf(rx, 0.9, _eat_amt) + bite, lerpf(deg_to_rad(8.0), deg_to_rad(-12.0), _eat_amt), lerpf(0.0, -0.25, _eat_amt))
	fp_arm.position = FP_REST.lerp(Vector3(0.06, -0.14, -0.14), _eat_amt) \
		+ Vector3(0.0, absf(sw) * 0.04 - 0.03 * chop * _swing_amt, -0.05 * chop * _swing_amt)
	leg_l.rotation.x = sw
	leg_r.rotation.x = -sw
	arm_l.rotation.x = -sw
	var hold := 0.35 if held_id() != 0 else 0.0
	arm_r.rotation.x = sw + hold + 1.5 * chop * _swing_amt + 1.8 * _eat_amt
	head_pivot.rotation.x = clampf(pitch * 0.8, -1.0, 1.0)


# ------------------------------------------------------------ hotbar

func hotbar_size() -> int:
	return palette.size() if creative else 9


func slot_id(i: int) -> int:
	if creative:
		return palette[i] if i < palette.size() else 0
	return inv.ids[i]


func slot_count(i: int) -> int:
	return inv.counts[i]


func held_id() -> int:
	return slot_id(selected)


func select_slot(i: int) -> void:
	if i < 0:
		i += hotbar_size()
	selected = i % hotbar_size()
	selection_changed.emit(selected)


func set_creative(on: bool) -> void:
	creative = on
	flying = false
	selected = mini(selected, hotbar_size() - 1)
	if on:
		health = 20.0
		hunger = 20.0
		air = 10.0
	selection_changed.emit(selected)


func respawn() -> void:
	_dead = false
	vel = Vector3.ZERO
	health = 20.0
	hunger = 20.0
	air = 10.0
	_peak_y = position.y


func damage(amount: float) -> void:
	if creative or amount <= 0.0 or _dead:
		return
	health -= amount
	hurt.emit(amount)
	_check_death()


func _check_death() -> void:
	if health <= 0.0 and not _dead and not creative:
		health = 0.0
		_dead = true
		died.emit()


# ------------------------------------------------------------ held item visuals

func _held_mat(color: Color, unshaded: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.85
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	else:
		m.emission_enabled = true
		m.emission = Color(color.r * 0.3, color.g * 0.3, color.b * 0.3)
	return m


func _held_add(root: Node3D, mesh: Mesh, pos: Vector3, color: Color, unshaded: bool, rot: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _held_mat(color, unshaded)
	mi.position = pos
	mi.rotation_degrees = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)


func _held_box(root: Node3D, size: Vector3, pos: Vector3, color: Color, unshaded: bool, rot: Vector3 = Vector3.ZERO) -> void:
	var bm := BoxMesh.new()
	bm.size = size
	_held_add(root, bm, pos, color, unshaded, rot)


func _held_cyl(root: Node3D, radius: float, height: float, pos: Vector3, color: Color, rot: Vector3 = Vector3.ZERO, unshaded: bool = false) -> void:
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 8
	cm.rings = 1
	_held_add(root, cm, pos, color, unshaded, rot)


func _held_ball(root: Node3D, radius: float, pos: Vector3, color: Color, unshaded: bool = false) -> void:
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 8
	sm.rings = 5
	_held_add(root, sm, pos, color, unshaded, Vector3.ZERO)


## Tools and items modelled from simple solids: round wooden handles, metal heads, fruit as spheres.
func _build_item(root: Node3D, id: int) -> void:
	var wood := Color(0.50, 0.34, 0.18)
	var dark_wood := Color(0.34, 0.22, 0.11)
	match id:
		Blocks.TORCH:
			_held_cyl(root, 0.03, 0.34, Vector3.ZERO, wood)
			_held_cyl(root, 0.034, 0.05, Vector3(0, 0.13, 0), Color(0.15, 0.1, 0.08))
			_held_ball(root, 0.055, Vector3(0, 0.22, 0), Color(1.0, 0.7, 0.2), true)
		Blocks.LANTERN:
			_held_box(root, Vector3(0.14, 0.04, 0.14), Vector3(0, -0.08, 0), Color(0.22, 0.22, 0.25), false)
			_held_box(root, Vector3(0.12, 0.14, 0.12), Vector3(0, 0.0, 0), Color(1.0, 0.84, 0.46), true)
			_held_box(root, Vector3(0.14, 0.04, 0.14), Vector3(0, 0.09, 0), Color(0.22, 0.22, 0.25), false)
			_held_cyl(root, 0.008, 0.08, Vector3(0, 0.15, 0), Color(0.22, 0.22, 0.25))
		Blocks.CAMPFIRE:
			_held_cyl(root, 0.03, 0.22, Vector3(0, -0.04, 0), wood, Vector3(0, 0, 90))
			_held_cyl(root, 0.03, 0.22, Vector3(0, -0.01, 0), dark_wood, Vector3(90, 0, 0))
			_held_ball(root, 0.06, Vector3(0, 0.07, 0), Color(1.0, 0.5, 0.12), true)
		Items.STICK:
			_held_cyl(root, 0.02, 0.4, Vector3.ZERO, wood, Vector3(0, 0, 8))
		Items.APPLE:
			_held_ball(root, 0.075, Vector3.ZERO, Color(0.78, 0.1, 0.1))
			_held_cyl(root, 0.008, 0.05, Vector3(0, 0.08, 0), dark_wood)
			_held_box(root, Vector3(0.05, 0.015, 0.03), Vector3(0.03, 0.095, 0), Color(0.25, 0.6, 0.2), false, Vector3(0, 0, 20))
		Items.BERRIES:
			_held_ball(root, 0.04, Vector3(0.0, 0.0, 0.0), Color(0.7, 0.08, 0.3))
			_held_ball(root, 0.04, Vector3(0.06, -0.02, 0.02), Color(0.62, 0.06, 0.28))
			_held_ball(root, 0.04, Vector3(0.02, 0.05, -0.03), Color(0.75, 0.1, 0.32))
			_held_box(root, Vector3(0.05, 0.012, 0.03), Vector3(0.03, 0.09, 0), Color(0.25, 0.6, 0.2), false)
		Items.RAW_MEAT, Items.COOKED_MEAT:
			var meat := Color(0.85, 0.35, 0.38) if id == Items.RAW_MEAT else Color(0.55, 0.30, 0.15)
			_held_box(root, Vector3(0.15, 0.08, 0.1), Vector3.ZERO, meat, false, Vector3(0, 15, 0))
			_held_cyl(root, 0.012, 0.16, Vector3(0.1, 0.0, 0), Color(0.93, 0.9, 0.82), Vector3(0, 0, 90))
			_held_ball(root, 0.022, Vector3(0.18, 0.0, 0), Color(0.93, 0.9, 0.82))
		Items.COAL:
			_held_box(root, Vector3(0.09, 0.08, 0.08), Vector3.ZERO, Color(0.08, 0.08, 0.1), false, Vector3(10, 30, 20))
			_held_box(root, Vector3(0.06, 0.06, 0.06), Vector3(0.06, -0.02, 0.03), Color(0.14, 0.14, 0.16), false, Vector3(30, 10, 5))
		Items.IRON_INGOT:
			_held_box(root, Vector3(0.16, 0.045, 0.075), Vector3.ZERO, Color(0.82, 0.83, 0.87), false, Vector3(0, 20, 0))
			_held_box(root, Vector3(0.12, 0.02, 0.05), Vector3(0, 0.03, 0), Color(0.9, 0.9, 0.94), false, Vector3(0, 20, 0))
		Items.SAPLING:
			_held_cyl(root, 0.012, 0.16, Vector3(0, -0.02, 0), dark_wood)
			_held_box(root, Vector3(0.1, 0.02, 0.07), Vector3(0.03, 0.07, 0), Color(0.25, 0.6, 0.2), false, Vector3(0, 0, 25))
			_held_box(root, Vector3(0.1, 0.02, 0.07), Vector3(-0.03, 0.09, 0), Color(0.3, 0.68, 0.22), false, Vector3(0, 0, -25))
		Items.FISH:
			_held_box(root, Vector3(0.07, 0.1, 0.24), Vector3.ZERO, Color(0.95, 0.55, 0.2), false)
			_held_box(root, Vector3(0.02, 0.12, 0.08), Vector3(0, 0, -0.15), Color(0.8, 0.4, 0.15), false)
			_held_box(root, Vector3(0.02, 0.05, 0.08), Vector3(0, 0.07, 0.0), Color(0.8, 0.4, 0.15), false)
		Items.TURTLE:
			_held_box(root, Vector3(0.18, 0.06, 0.22), Vector3.ZERO, Color(0.3, 0.45, 0.2), false)
			_held_box(root, Vector3(0.13, 0.05, 0.16), Vector3(0, 0.05, 0), Color(0.4, 0.55, 0.26), false)
			_held_box(root, Vector3(0.06, 0.05, 0.06), Vector3(0, 0.0, 0.13), Color(0.35, 0.58, 0.28), false)
		Items.MEMORY_SHARD:
			_held_box(root, Vector3(0.05, 0.14, 0.05), Vector3.ZERO, Color(0.4, 0.95, 0.98), true, Vector3(0, 45, 12))
			_held_box(root, Vector3(0.05, 0.1, 0.05), Vector3(0.04, -0.02, 0), Color(0.6, 1.0, 1.0), true, Vector3(0, 10, -20))
		_:
			if Items.is_tool_item(id):
				var tier := Items.tool_tier(id)
				var head := wood.lightened(0.15) if tier == 1 else (Color(0.5, 0.5, 0.53) if tier == 2 else Color(0.82, 0.84, 0.88))
				var edge := head.lightened(0.18)
				_held_cyl(root, 0.022, 0.5, Vector3.ZERO, wood)
				_held_box(root, Vector3(0.07, 0.035, 0.07), Vector3(0, 0.17, 0), Color(0.3, 0.2, 0.1), false)   # binding
				match Items.tool_kind(id):
					1:   # pickaxe: curved double head
						_held_box(root, Vector3(0.05, 0.07, 0.05), Vector3(0, 0.22, 0), head, false)
						_held_box(root, Vector3(0.1, 0.045, 0.04), Vector3(0.075, 0.215, 0), head, false, Vector3(0, 0, -18))
						_held_box(root, Vector3(0.1, 0.045, 0.04), Vector3(-0.075, 0.215, 0), head, false, Vector3(0, 0, 18))
						_held_box(root, Vector3(0.05, 0.04, 0.035), Vector3(0.14, 0.19, 0), edge, false, Vector3(0, 0, -40))
						_held_box(root, Vector3(0.05, 0.04, 0.035), Vector3(-0.14, 0.19, 0), edge, false, Vector3(0, 0, 40))
					2:   # axe: broad blade on one side, blunt poll on the other
						_held_box(root, Vector3(0.05, 0.1, 0.05), Vector3(-0.02, 0.2, 0), head, false)
						_held_box(root, Vector3(0.12, 0.15, 0.03), Vector3(0.06, 0.2, 0), head, false)
						_held_box(root, Vector3(0.03, 0.17, 0.028), Vector3(0.125, 0.2, 0), edge, false)
					_:   # shovel: grip on the end, flat blade
						_held_box(root, Vector3(0.07, 0.03, 0.04), Vector3(0, -0.25, 0), wood, false)
						_held_box(root, Vector3(0.1, 0.17, 0.025), Vector3(0, 0.3, 0), head, false)
						_held_box(root, Vector3(0.08, 0.04, 0.026), Vector3(0, 0.39, 0), edge, false)
			elif id >= 100:
				_held_box(root, Vector3(0.14, 0.14, 0.14), Vector3.ZERO, Items.color_of(id), false)
			else:
				_held_box(root, Vector3(0.2, 0.2, 0.2), Vector3.ZERO, Items.color_of(id), false)


func _grip_shift(root: Node3D, id: int) -> void:
	var dy := 0.0
	if Items.is_tool_item(id) or id == Blocks.TORCH:
		dy = 0.1      # hold the handle low
	elif id == Blocks.LANTERN:
		dy = -0.17    # hold the lantern by its ring
	elif id == Items.STICK:
		dy = 0.12
	if dy != 0.0:
		for c in root.get_children():
			c.position.y += dy


func _refresh_held() -> void:
	for c in held_root.get_children():
		c.queue_free()
	for c in tp_hand.get_children():
		c.queue_free()
	var id := held_id()
	held_light.visible = false
	if id == 0:
		return
	_build_item(held_root, id)
	_build_item(tp_hand, id)
	# the grip point of each item is moved to the origin, which sits inside the fist
	_grip_shift(held_root, id)
	_grip_shift(tp_hand, id)
	held_root.position = Vector3(0.0, 0.0, -0.56)
	if Items.is_tool_item(id):
		held_root.rotation_degrees = Vector3(-40.0, -8.0, 8.0)   # the head leans forward
		tp_hand.rotation_degrees = Vector3(-75.0, 0.0, 0.0)
	elif id == Blocks.TORCH or id == Blocks.LANTERN or id == Blocks.CAMPFIRE:
		held_root.rotation_degrees = Vector3(-15.0, 0.0, 0.0)
		tp_hand.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	elif id == Items.STICK:
		held_root.rotation_degrees = Vector3(-35.0, 0.0, 0.0)
		tp_hand.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	else:
		held_root.position = Vector3(0.0, 0.07, -0.57)   # small things rest on top of the fist
		held_root.rotation_degrees = Vector3(0.0, -25.0, 0.0)
		tp_hand.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	match id:
		Blocks.TORCH:
			held_light.light_color = Color(1.0, 0.62, 0.26)
			held_light.omni_range = 12.0
			held_light.light_energy = 1.9
			held_light.visible = true
		Blocks.LANTERN:
			held_light.light_color = Color(1.0, 0.82, 0.52)
			held_light.omni_range = 15.0
			held_light.light_energy = 2.2
			held_light.visible = true


func _make_highlight() -> MeshInstance3D:
	var lo := -0.003
	var hi := 1.003
	var c := [
		Vector3(lo, lo, lo), Vector3(hi, lo, lo), Vector3(hi, lo, hi), Vector3(lo, lo, hi),
		Vector3(lo, hi, lo), Vector3(hi, hi, lo), Vector3(hi, hi, hi), Vector3(lo, hi, hi),
	]
	var edges := [[0, 1], [1, 2], [2, 3], [3, 0], [4, 5], [5, 6], [6, 7], [7, 4], [0, 4], [1, 5], [2, 6], [3, 7]]
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	for e in edges:
		im.surface_add_vertex(c[e[0]])
		im.surface_add_vertex(c[e[1]])
	im.surface_end()
	var mi := MeshInstance3D.new()
	mi.mesh = im
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0, 0, 0, 1)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.top_level = true
	mi.visible = false
	return mi


# ------------------------------------------------------------ input

func _unhandled_input(event: InputEvent) -> void:
	if ui_open:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= event.relative.x * 0.0023
		pitch = clampf(pitch - event.relative.y * 0.0023, -1.55, 1.55)
	elif event is InputEventMouseButton and event.pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			return
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			select_slot(selected - 1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			select_slot(selected + 1)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		elif event.keycode == KEY_F:
			flying = not flying
			vel = Vector3.ZERO
		elif event.keycode == KEY_R and villager_prompt and look_villager != null and is_instance_valid(look_villager):
			talk_requested.emit(look_villager)
		elif event.keycode == KEY_V:
			_set_view_mode((view_mode + 1) % 3)
		elif event.keycode == KEY_L:
			flashlight.visible = not flashlight.visible
		elif event.keycode >= KEY_1 and event.keycode <= KEY_9:
			_pick(event.keycode - KEY_1)
		elif event.keycode == KEY_0:
			_pick(9)
		elif event.keycode == KEY_MINUS:
			_pick(10)
		elif event.keycode == KEY_EQUAL:
			_pick(11)


func _pick(i: int) -> void:
	if i < hotbar_size():
		select_slot(i)


# ------------------------------------------------------------ per frame

func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	rotation.y = yaw
	_update_view(delta)
	var h := held_id()
	if h != _last_held:
		_last_held = h
		_refresh_held()
	_flick_t -= delta
	if _flick_t <= 0.0:
		_flick_t = 0.09
		if h == Blocks.TORCH:
			held_light.light_energy = 1.9 * (0.82 + 0.3 * randf())
	if not active:
		return
	_move(delta)
	if _hit_unloaded:
		unloaded_t = 0.7
		_hit_unloaded = false
	unloaded_t = maxf(0.0, unloaded_t - delta)
	_vitals(delta)
	_interact(delta)


func _move(delta: float) -> void:
	var cap := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not ui_open
	var ix := 0.0
	var iz := 0.0
	var jump := false
	var down := false
	var sprint := false
	if cap:
		if Input.is_physical_key_pressed(KEY_W): iz += 1.0
		if Input.is_physical_key_pressed(KEY_S): iz -= 1.0
		if Input.is_physical_key_pressed(KEY_D): ix += 1.0
		if Input.is_physical_key_pressed(KEY_A): ix -= 1.0
		jump = Input.is_physical_key_pressed(KEY_SPACE)
		down = Input.is_physical_key_pressed(KEY_CTRL)
		sprint = Input.is_physical_key_pressed(KEY_SHIFT) and hunger > 6.0
	sprinting = sprint and (ix != 0.0 or iz != 0.0)

	var fwd := -global_transform.basis.z
	var right := global_transform.basis.x
	var wish := right * ix + fwd * iz
	wish.y = 0.0
	if wish.length() > 0.01:
		wish = wish.normalized()

	in_water = Blocks.is_water(world.get_block(floori(position.x), floori(position.y + 0.6), floori(position.z)))
	var spd := SPRINT if sprint else WALK
	if flying:
		spd *= 3.0
	elif in_water:
		spd *= 0.6
	var accel := 50.0 if (on_floor or flying) else 16.0
	vel.x = move_toward(vel.x, wish.x * spd, accel * delta)
	vel.z = move_toward(vel.z, wish.z * spd, accel * delta)

	if flying:
		var up := (1.0 if jump else 0.0) - (1.0 if down else 0.0)
		vel.y = move_toward(vel.y, up * 12.0, 50.0 * delta)
	elif in_water:
		vel.y = move_toward(vel.y, 4.6 if jump else -2.6, 24.0 * delta)
		if jump and wish.length() > 0.1 and _ledge_ahead(wish):
			vel.y = 8.0   # a strong kick to climb out onto the bank
	else:
		vel.y = maxf(vel.y - GRAVITY * delta, -50.0)
		if jump and on_floor:
			vel.y = JUMP_SPEED
			if not creative:
				hunger = maxf(0.0, hunger - 0.04)

	on_floor = false
	_move_axis(0, vel.x * delta)
	_move_axis(2, vel.z * delta)
	_move_axis(1, vel.y * delta)

	# fall damage
	if flying or in_water:
		_peak_y = position.y
	elif on_floor:
		var fall := _peak_y - position.y
		if fall > 3.0:
			damage(floorf(fall - 3.0))
		_peak_y = position.y
	else:
		_peak_y = maxf(_peak_y, position.y)


func _vitals(delta: float) -> void:
	_check_death()   # catches any way health could reach zero
	if creative:
		health = 20.0
		hunger = 20.0
		air = 10.0
		return
	var drain := 0.015
	if sprinting:
		drain += 0.05
	if in_water:
		drain += 0.02
	hunger = maxf(0.0, hunger - drain * delta)
	if hunger <= 0.0:
		_regen_t = 0.0
		_hunger_dmg_t += delta
		if _hunger_dmg_t >= 4.0:
			_hunger_dmg_t = 0.0
			damage(1.0)
	else:
		_hunger_dmg_t = 0.0
		if hunger >= 15.0 and health < 20.0:
			_regen_t += delta
			if _regen_t >= 3.5:
				_regen_t = 0.0
				health = minf(20.0, health + 1.0)
				hunger = maxf(0.0, hunger - 0.5)
		else:
			_regen_t = 0.0
	var head_in := Blocks.is_water(world.get_block(floori(position.x), floori(position.y + EYE), floori(position.z)))
	if head_in:
		air = maxf(0.0, air - delta)
		if air <= 0.0:
			_drown_t += delta
			if _drown_t >= 1.0:
				_drown_t = 0.0
				damage(2.0)
	else:
		air = minf(10.0, air + delta * 4.0)
		_drown_t = 0.0


## A solid block in front at body height with room above it: a bank you can climb onto.
func _ledge_ahead(dir: Vector3) -> bool:
	var ahead := position + dir.normalized() * (HW + 0.45)
	var x := floori(ahead.x)
	var z := floori(ahead.z)
	var y := floori(position.y + 0.3)
	return Blocks.is_cube(world.get_block(x, y, z)) and not Blocks.is_cube(world.get_block(x, y + 1, z)) \
		and not Blocks.is_cube(world.get_block(x, y + 2, z))


func _collides(p: Vector3) -> bool:
	var x0 := floori(p.x - HW)
	var x1 := floori(p.x + HW - 0.0001)
	var z0 := floori(p.z - HW)
	var z1 := floori(p.z + HW - 0.0001)
	var y0 := floori(p.y)
	var y1 := floori(p.y + HEIGHT - 0.0001)
	for y in range(y0, y1 + 1):
		for z in range(z0, z1 + 1):
			for x in range(x0, x1 + 1):
				var b := world.get_block(x, y, z)
				if b == -1:
					_hit_unloaded = true   # terrain ahead has not loaded yet
					return true
				if Blocks.is_cube(b):
					return true
	return false


func _move_axis(axis: int, amount: float) -> void:
	var remaining := amount
	while absf(remaining) > 0.00001:
		var step := clampf(remaining, -0.25, 0.25)
		var np := position
		np[axis] += step
		if _collides(np):
			var lo := 0.0
			var hi := step
			for i in 8:
				var mid := (lo + hi) * 0.5
				var tp := position
				tp[axis] += mid
				if _collides(tp):
					hi = mid
				else:
					lo = mid
			var fp := position
			fp[axis] += lo
			position = fp
			if axis == 1:
				if step < 0.0:
					on_floor = true
				vel.y = 0.0
			elif axis == 0:
				vel.x = 0.0
			else:
				vel.z = 0.0
			return
		position = np
		remaining -= step


func _can_place(p: Vector3i, id: int) -> bool:
	if p.y < 0 or p.y >= Blocks.H:
		return false
	var b := world.get_block(p.x, p.y, p.z)
	if b != Blocks.AIR and not Blocks.is_water(b) and not Blocks.is_plant(b):
		return false
	if Blocks.is_shape(id):
		var so := Blocks.support_offset(id)
		if not Blocks.is_cube(world.get_block(p.x + so.x, p.y + so.y, p.z + so.z)):
			return false   # needs something to stand on, hang from, or lean against
	if Blocks.is_cube(id):
		var overlap := (p.x < position.x + HW and p.x + 1 > position.x - HW
			and p.y < position.y + HEIGHT and p.y + 1 > position.y
			and p.z < position.z + HW and p.z + 1 > position.z - HW)
		if overlap:
			return false
	return true


## 1.0 under open sky, lower under tree canopy, very low in caves. Drives ambient light.
func sky_exposure() -> float:
	var x := floori(position.x)
	var z := floori(position.z)
	var solids := 0
	var leaves := 0
	for y in range(floori(position.y + EYE) + 1, Blocks.H):
		var b := world.get_block(x, y, z)
		if b == Blocks.LEAVES or b == Blocks.LOG:
			leaves += 1
		elif Blocks.is_cube(b):
			solids += 1
	if solids >= 2:
		return 0.12
	if solids == 1:
		return 0.35
	if leaves >= 3:
		return 0.55
	if leaves >= 1:
		return 0.8
	return 1.0


func near_campfire() -> bool:
	var px := floori(position.x)
	var py := floori(position.y)
	var pz := floori(position.z)
	for dy in range(-2, 4):
		for dz in range(-5, 6):
			for dx in range(-5, 6):
				if world.get_block(px + dx, py + dy, pz + dz) == Blocks.CAMPFIRE:
					return true
	return false


func _give(id: int, n: int) -> void:
	inv.add(id, n)


func _interact(delta: float) -> void:
	_act_cd = maxf(0.0, _act_cd - delta)
	var ray_dir := _look_dir()
	target = world.raycast(_eye_origin(), ray_dir, REACH)
	var animal_target: Animal = null
	if animals != null:
		var ahit := animals.raycast(_eye_origin(), ray_dir, REACH)
		if not ahit.is_empty():
			var bd: float = target["dist"] if not target.is_empty() else 999.0
			if float(ahit["dist"]) < bd:
				animal_target = ahit["animal"]
	villager_prompt = false
	look_villager = null
	if animal_target != null and (animal_target.kind == Animal.Kind.VILLAGER or animal_target.kind == Animal.Kind.DOG):
		# villagers are talked to, never attacked or mined through
		look_villager = animal_target
		villager_prompt = position.distance_to(animal_target.position) < 4.5
		animal_target = null
	if target.is_empty() or animal_target != null:
		highlight.visible = false
	else:
		highlight.visible = true
		highlight.global_position = Vector3(target["pos"])
	progress = 0.0
	progress_kind = 0
	var cap := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not ui_open
	if not cap:
		_breaking = false
		_eat_t = 0.0
		return
	var held := held_id()

	# eating (G eats any food, right-click eats apples)
	var food := Items.food_value(held)
	var aiming_fire := not target.is_empty() and int(target["block"]) == Blocks.CAMPFIRE
	var aiming_soil := not target.is_empty() and (int(target["block"]) == Blocks.GRASS or int(target["block"]) == Blocks.DIRT) \
		and (target["normal"] as Vector3i).y == 1
	var rc_eat := (Items.right_click_eats(held) and not aiming_fire) or (held == Items.BERRIES and not aiming_soil)
	var g_now := Input.is_physical_key_pressed(KEY_G)
	if g_now and not _g_down and food > 0.0 and hunger >= 20.0 and not creative:
		message.emit("You are not hungry right now.")
	_g_down = g_now
	var want_eat := food > 0.0 and hunger < 20.0 and not creative \
		and (g_now or (rc_eat and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)))
	if want_eat:
		_eat_t += delta
		progress = _eat_t
		progress_kind = 2
		_breaking = false
		if _eat_t >= 1.0:
			_eat_t = 0.0
			hunger = minf(20.0, hunger + food)
			inv.take_one(selected)
			message.emit("Yum. Hunger restored.")
		return
	_eat_t = 0.0

	# catching fish and turtles with a right-click
	if animal_target != null and (animal_target.kind == Animal.Kind.FISH or animal_target.kind == Animal.Kind.TURTLE) \
			and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and _act_cd <= 0.0:
		var item := Items.FISH if animal_target.kind == Animal.Kind.FISH else Items.TURTLE
		_act_cd = 0.4
		_swing_t = 0.2
		if inv.can_add(item, 1):
			inv.add(item, 1)
			collected.emit(item, 1)
			message.emit("You scoop it up. Right-click water elsewhere to release it.")
			animals.remove(animal_target)
			animal_target.queue_free()
		else:
			message.emit("Your inventory is full.")
		return

	# attacking animals
	if animal_target != null and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_swing_t = 0.2
		_breaking = false
		if _act_cd <= 0.0:
			animal_target.hurt(Items.attack_damage(held), position, true, Items.tool_kind(held) if Items.is_tool_item(held) else 0)
			_act_cd = 0.45
		return

	# mining
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not target.is_empty() and animal_target == null:
		var p: Vector3i = target["pos"]
		var b: int = target["block"]
		_swing_t = 0.2
		if not _breaking or p != _break_pos:
			_breaking = true
			_break_pos = p
			_break_t = 0.0
		var need := maxf(Items.break_time(b, held, creative), 0.01)
		_break_t += delta
		progress = clampf(_break_t / need, 0.0, 1.0)
		progress_kind = 1
		if _break_t >= need:
			world.player_edit(p.x, p.y, p.z, Blocks.AIR)
			if not creative:
				if Items.can_harvest(b, held):
					for d in Items.drops(b):
						var left := inv.add(d[0], d[1])
						if d[1] - left > 0:
							collected.emit(d[0], d[1] - left)
						if left > 0:
							message.emit("Your inventory is full! Some items were lost.")
				elif Items.required_tier(b) > 0:
					message.emit("That needs %s to collect. Nothing dropped." % Items.requirement_text(b))
				hunger = maxf(0.0, hunger - 0.03)
			_breaking = false
			_break_t = 0.0
			progress = 0.0
			progress_kind = 0
		return
	_breaking = false
	_break_t = 0.0

	# releasing a carried fish or turtle into any water you aim at
	if (held == Items.FISH or held == Items.TURTLE) and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and _act_cd <= 0.0:
		_act_cd = 0.4
		_swing_t = 0.2
		var wh := world.raycast(_eye_origin(), _look_dir(), REACH + 1.5, true)
		if not wh.is_empty() and Blocks.is_water(int(wh["block"])):
			var wp: Vector3i = wh["pos"]
			var kind := Animal.Kind.FISH if held == Items.FISH else Animal.Kind.TURTLE
			var born: Animal = animals.spawn_one(kind, Vector3(wp.x + 0.5, wp.y + 0.3, wp.z + 0.5)) if animals != null else null
			if born != null:
				inv.take_one(selected)
				message.emit("Released. It swims away.")
			else:
				message.emit("There are already many of these around.")
		else:
			message.emit("Aim at water to release it.")
		return

	# placing / planting
	if _act_cd > 0.0 or target.is_empty() or animal_target != null or not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		return
	if int(target["block"]) == Blocks.CAMPFIRE:
		interact_block.emit(target["pos"], Blocks.CAMPFIRE)
		_act_cd = 0.35
		return
	_swing_t = 0.15
	var q: Vector3i = (target["pos"] as Vector3i) + (target["normal"] as Vector3i)
	if held == Items.BERRIES or held == Items.SAPLING:
		var below := world.get_block(q.x, q.y - 1, q.z)
		if (below == Blocks.GRASS or below == Blocks.DIRT) and (world.get_block(q.x, q.y, q.z) == Blocks.AIR or Blocks.is_plant(world.get_block(q.x, q.y, q.z))):
			world.player_edit(q.x, q.y, q.z, Blocks.BERRY_SPROUT if held == Items.BERRIES else Blocks.SAPLING)
			inv.take_one(selected)
			_act_cd = 0.25
	elif Items.is_placeable(held):
		var pid := _placement_id(held, target["normal"], q)
		if pid != 0 and _can_place(q, pid):
			world.player_edit(q.x, q.y, q.z, pid)
			if not creative:
				inv.take_one(selected)
			_act_cd = 0.2


## Torches go on the floor or on walls, lanterns stand or hang depending on the face you aim at.
func _placement_id(held: int, n: Vector3i, q: Vector3i) -> int:
	if held == Blocks.TORCH:
		if n.y == 1:
			return Blocks.TORCH
		if n.x == -1:
			return Blocks.WALL_TORCH_PX
		if n.x == 1:
			return Blocks.WALL_TORCH_NX
		if n.z == -1:
			return Blocks.WALL_TORCH_PZ
		if n.z == 1:
			return Blocks.WALL_TORCH_NZ
		return 0
	if held == Blocks.LANTERN:
		if n.y == -1:
			return Blocks.LANTERN_HANG
		if n.y == 0 and Blocks.is_cube(world.get_block(q.x, q.y + 1, q.z)) and not Blocks.is_cube(world.get_block(q.x, q.y - 1, q.z)):
			return Blocks.LANTERN_HANG
		return Blocks.LANTERN
	return held

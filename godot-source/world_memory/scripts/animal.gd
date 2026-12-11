class_name Animal
extends Node3D
## Simple voxel animal: wanders, flees from the player, foxes hunt rabbits. Made from box parts.

enum Kind { DEER, RABBIT, FOX, STALKER, ECHO, VILLAGER, CRAWLER, WOLF, DOG, FISH, TURTLE }
const KIND_NAMES := ["Deer", "Rabbit", "Fox", "Corrupted Beast", "Echo Hunter", "Villager", "Cave Crawler", "Night Wolf", "Dog", "Fish", "Turtle"]
const ROLE_NAMES := ["Gardener", "Lamplighter", "Trader", "Trader", "Guide"]

var kind := Kind.DEER
var world: VoxelWorld
var manager: AnimalManager

var hw := 0.3
var height := 1.0
var health := 10.0
var walk_speed := 1.2
var run_speed := 5.0
var fear_range := 9.0

var vel := Vector3.ZERO
var on_floor := false
var heading := 0.0
var move_dir := Vector3.ZERO
var speed_now := 0.0
var state_t := 0.0
var panic_t := 0.0
var threat := Vector3.ZERO

var _body: Node3D
var _legs: Array[Node3D] = []
var _mats: Array[StandardMaterial3D] = []
var _base: Array[Color] = []
var _flash := 0.0
var _anim := 0.0
var _hop_t := 0.0
var _attack_cd := 0.0
var _sun_t := 0.0
var role := 0                      # villagers: 0 gardener, 1 lamplighter, 2-3 trader
var home := Vector3.ZERO           # villagers stay near this point
var settlement := Vector2i.ZERO
var _job_t := 20.0
var _avoid_t := 0.0
var _avoid_dir := Vector3.ZERO
var _stuck_t := 0.0
var _stuck_pos := Vector3.ZERO
var resist := {}   # tool kind -> times hit (Echo Hunters learn)


func setup(k: int, w: VoxelWorld, m: AnimalManager, p_role: int = 0) -> void:
	role = p_role
	kind = k
	world = w
	manager = m
	_body = Node3D.new()
	add_child(_body)
	match kind:
		Kind.DEER:
			hw = 0.35
			height = 1.5
			health = 10.0
			walk_speed = 1.2
			run_speed = 6.0
			fear_range = 10.0
			_build_deer()
		Kind.RABBIT:
			hw = 0.2
			height = 0.5
			health = 3.0
			walk_speed = 1.5
			run_speed = 5.5
			fear_range = 8.0
			_build_rabbit()
		Kind.FOX:
			hw = 0.28
			height = 0.75
			health = 6.0
			walk_speed = 1.4
			run_speed = 5.2
			fear_range = 6.0
			_build_fox()
		Kind.STALKER:
			hw = 0.4
			height = 1.2
			health = 14.0
			walk_speed = 1.6
			run_speed = 4.6
			fear_range = 0.0
			_build_stalker()
		Kind.ECHO:
			hw = 0.3
			height = 1.8
			health = 22.0
			walk_speed = 1.4
			run_speed = 4.2
			fear_range = 0.0
			_build_echo()
		Kind.VILLAGER:
			hw = 0.3
			height = 1.8
			health = 20.0
			walk_speed = 1.2
			run_speed = 4.8
			fear_range = 0.0
			_build_villager()
		Kind.CRAWLER:
			hw = 0.4
			height = 0.65
			health = 8.0
			walk_speed = 1.8
			run_speed = 5.2
			fear_range = 0.0
			_build_crawler()
		Kind.WOLF:
			hw = 0.35
			height = 0.95
			health = 12.0
			walk_speed = 1.6
			run_speed = 5.6
			fear_range = 0.0
			_build_wolf()
		Kind.DOG:
			hw = 0.3
			height = 0.7
			health = 10.0
			walk_speed = 1.2
			run_speed = 4.5
			fear_range = 0.0
			_build_dog()
		Kind.FISH:
			hw = 0.18
			height = 0.28
			health = 3.0
			walk_speed = 1.0
			run_speed = 3.2
			fear_range = 6.0
			_build_fish()
		Kind.TURTLE:
			hw = 0.3
			height = 0.3
			health = 8.0
			walk_speed = 0.5
			run_speed = 1.2
			fear_range = 4.0
			_build_turtle()
	heading = randf() * TAU


func _box(parent: Node3D, size: Vector3, pos: Vector3, color: Color) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 1.0
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)
	_mats.append(m)
	_base.append(color)


func _leg(x: float, z: float, top: float, thick: float, color: Color) -> void:
	var pivot := Node3D.new()
	pivot.position = Vector3(x, top, z)
	_body.add_child(pivot)
	_box(pivot, Vector3(thick, top, thick), Vector3(0, -top * 0.5, 0), color)
	_legs.append(pivot)


func _build_deer() -> void:
	var coat := Color(0.58, 0.40, 0.24)
	var dark := Color(0.40, 0.28, 0.16)
	_box(_body, Vector3(0.5, 0.5, 1.0), Vector3(0, 0.95, 0), coat)
	_box(_body, Vector3(0.4, 0.14, 0.8), Vector3(0, 0.74, 0), Color(0.82, 0.72, 0.58))
	_box(_body, Vector3(0.2, 0.5, 0.2), Vector3(0, 1.3, 0.45), coat)
	_box(_body, Vector3(0.28, 0.28, 0.4), Vector3(0, 1.6, 0.62), coat)
	_box(_body, Vector3(0.15, 0.15, 0.18), Vector3(0, 1.55, 0.88), dark)
	_box(_body, Vector3(0.1, 0.18, 0.05), Vector3(0.15, 1.82, 0.55), coat)
	_box(_body, Vector3(0.1, 0.18, 0.05), Vector3(-0.15, 1.82, 0.55), coat)
	_box(_body, Vector3(0.04, 0.32, 0.04), Vector3(0.1, 1.98, 0.6), Color(0.8, 0.7, 0.5))
	_box(_body, Vector3(0.04, 0.32, 0.04), Vector3(-0.1, 1.98, 0.6), Color(0.8, 0.7, 0.5))
	_box(_body, Vector3(0.14, 0.16, 0.08), Vector3(0, 1.1, -0.54), Color(0.95, 0.92, 0.85))
	_leg(0.17, 0.4, 0.7, 0.13, dark)
	_leg(-0.17, 0.4, 0.7, 0.13, dark)
	_leg(0.17, -0.4, 0.7, 0.13, dark)
	_leg(-0.17, -0.4, 0.7, 0.13, dark)


func _build_rabbit() -> void:
	var fur := Color(0.62, 0.55, 0.45)
	_box(_body, Vector3(0.3, 0.28, 0.46), Vector3(0, 0.28, 0), fur)
	_box(_body, Vector3(0.2, 0.2, 0.22), Vector3(0, 0.42, 0.3), fur)
	_box(_body, Vector3(0.05, 0.24, 0.06), Vector3(0.06, 0.64, 0.28), Color(0.7, 0.62, 0.52))
	_box(_body, Vector3(0.05, 0.24, 0.06), Vector3(-0.06, 0.64, 0.28), Color(0.7, 0.62, 0.52))
	_box(_body, Vector3(0.12, 0.12, 0.1), Vector3(0, 0.34, -0.27), Color(0.95, 0.95, 0.92))
	_box(_body, Vector3(0.08, 0.07, 0.04), Vector3(0, 0.42, 0.42), Color(0.9, 0.6, 0.62))
	_leg(0.1, 0.15, 0.16, 0.07, Color(0.5, 0.44, 0.36))
	_leg(-0.1, 0.15, 0.16, 0.07, Color(0.5, 0.44, 0.36))
	_leg(0.1, -0.15, 0.18, 0.1, Color(0.5, 0.44, 0.36))
	_leg(-0.1, -0.15, 0.18, 0.1, Color(0.5, 0.44, 0.36))


func _build_fox() -> void:
	var fur := Color(0.86, 0.42, 0.12)
	var dark := Color(0.18, 0.10, 0.06)
	_box(_body, Vector3(0.32, 0.34, 0.7), Vector3(0, 0.5, 0), fur)
	_box(_body, Vector3(0.24, 0.1, 0.4), Vector3(0, 0.34, 0.12), Color(0.96, 0.92, 0.86))
	_box(_body, Vector3(0.28, 0.26, 0.3), Vector3(0, 0.62, 0.45), fur)
	_box(_body, Vector3(0.14, 0.12, 0.2), Vector3(0, 0.57, 0.65), Color(0.96, 0.92, 0.86))
	_box(_body, Vector3(0.06, 0.06, 0.04), Vector3(0, 0.6, 0.77), dark)
	_box(_body, Vector3(0.08, 0.14, 0.06), Vector3(0.09, 0.82, 0.42), dark)
	_box(_body, Vector3(0.08, 0.14, 0.06), Vector3(-0.09, 0.82, 0.42), dark)
	_box(_body, Vector3(0.18, 0.18, 0.5), Vector3(0, 0.5, -0.55), fur)
	_box(_body, Vector3(0.18, 0.18, 0.16), Vector3(0, 0.5, -0.88), Color(0.97, 0.95, 0.9))
	_leg(0.11, 0.25, 0.35, 0.1, dark)
	_leg(-0.11, 0.25, 0.35, 0.1, dark)
	_leg(0.11, -0.25, 0.35, 0.1, dark)
	_leg(-0.11, -0.25, 0.35, 0.1, dark)


func _eye(pos: Vector3) -> void:
	_box(_body, Vector3(0.1, 0.08, 0.05), pos, Color(1.0, 0.2, 0.9))
	var m: StandardMaterial3D = _mats.back()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED


func _build_crawler() -> void:
	var skin := Color(0.10, 0.22, 0.22)
	var dark := Color(0.05, 0.10, 0.12)
	_box(_body, Vector3(0.6, 0.32, 0.8), Vector3(0, 0.4, 0), skin)
	_box(_body, Vector3(0.4, 0.26, 0.34), Vector3(0, 0.42, 0.52), skin)
	_box(_body, Vector3(0.12, 0.14, 0.12), Vector3(0, 0.62, -0.1), dark)
	_eye(Vector3(0.1, 0.5, 0.7))
	_eye(Vector3(-0.1, 0.5, 0.7))
	_leg(0.38, 0.28, 0.35, 0.1, dark)
	_leg(-0.38, 0.28, 0.35, 0.1, dark)
	_leg(0.38, -0.28, 0.35, 0.1, dark)
	_leg(-0.38, -0.28, 0.35, 0.1, dark)


func _build_fish() -> void:
	var palette := [Color(0.95, 0.55, 0.20), Color(0.45, 0.62, 0.78), Color(0.95, 0.82, 0.25), Color(0.80, 0.30, 0.30)]
	var c: Color = palette[randi() % palette.size()]
	_box(_body, Vector3(0.12, 0.17, 0.4), Vector3(0, 0.14, 0), c)
	_box(_body, Vector3(0.1, 0.05, 0.3), Vector3(0, 0.07, 0.02), Color(0.95, 0.93, 0.85))
	_box(_body, Vector3(0.03, 0.2, 0.14), Vector3(0, 0.14, -0.26), c.darkened(0.15))
	_box(_body, Vector3(0.03, 0.09, 0.14), Vector3(0, 0.26, -0.02), c.darkened(0.2))
	_box(_body, Vector3(0.14, 0.04, 0.04), Vector3(0, 0.15, 0.18), Color(0.05, 0.05, 0.08))
	_box(_body, Vector3(0.14, 0.03, 0.03), Vector3(0, 0.15, 0.22), c.lightened(0.1))


func _build_turtle() -> void:
	var shell := Color(0.30, 0.45, 0.2)
	var green := Color(0.35, 0.58, 0.28)
	_box(_body, Vector3(0.5, 0.12, 0.6), Vector3(0, 0.2, 0), shell)
	_box(_body, Vector3(0.38, 0.1, 0.46), Vector3(0, 0.29, 0), Color(0.38, 0.52, 0.24))
	_box(_body, Vector3(0.24, 0.06, 0.3), Vector3(0, 0.36, 0), Color(0.45, 0.58, 0.28))
	_box(_body, Vector3(0.44, 0.05, 0.54), Vector3(0, 0.13, 0), Color(0.85, 0.78, 0.55))
	_box(_body, Vector3(0.14, 0.12, 0.16), Vector3(0, 0.2, 0.4), green)
	_box(_body, Vector3(0.03, 0.03, 0.02), Vector3(0.05, 0.24, 0.48), Color(0.05, 0.05, 0.05))
	_box(_body, Vector3(0.03, 0.03, 0.02), Vector3(-0.05, 0.24, 0.48), Color(0.05, 0.05, 0.05))
	_leg(0.26, 0.2, 0.14, 0.1, green)
	_leg(-0.26, 0.2, 0.14, 0.1, green)
	_leg(0.26, -0.2, 0.14, 0.1, green)
	_leg(-0.26, -0.2, 0.14, 0.1, green)


func _build_wolf() -> void:
	var fur := Color(0.34, 0.34, 0.38)
	var dark := Color(0.18, 0.18, 0.22)
	_box(_body, Vector3(0.42, 0.44, 0.95), Vector3(0, 0.62, 0), fur)
	_box(_body, Vector3(0.46, 0.3, 0.4), Vector3(0, 0.74, 0.3), Color(0.42, 0.42, 0.46))
	_box(_body, Vector3(0.36, 0.34, 0.4), Vector3(0, 0.82, 0.62), fur)
	_box(_body, Vector3(0.2, 0.16, 0.26), Vector3(0, 0.74, 0.92), dark)
	_box(_body, Vector3(0.1, 0.16, 0.06), Vector3(0.12, 1.06, 0.56), dark)
	_box(_body, Vector3(0.1, 0.16, 0.06), Vector3(-0.12, 1.06, 0.56), dark)
	_box(_body, Vector3(0.14, 0.14, 0.55), Vector3(0, 0.66, -0.72), fur)
	_eye(Vector3(0.1, 0.88, 0.82))
	_eye(Vector3(-0.1, 0.88, 0.82))
	_leg(0.14, 0.34, 0.45, 0.13, dark)
	_leg(-0.14, 0.34, 0.45, 0.13, dark)
	_leg(0.14, -0.34, 0.45, 0.13, dark)
	_leg(-0.14, -0.34, 0.45, 0.13, dark)


## The guide's companion: a white dog with a red collar.
func _build_dog() -> void:
	var cream := Color(0.90, 0.87, 0.80)
	var gray := Color(0.65, 0.64, 0.62)
	_box(_body, Vector3(0.34, 0.34, 0.7), Vector3(0, 0.5, 0), cream)
	_box(_body, Vector3(0.32, 0.3, 0.34), Vector3(0, 0.68, 0.46), cream)
	_box(_body, Vector3(0.18, 0.14, 0.16), Vector3(0, 0.62, 0.66), Color(0.86, 0.72, 0.55))
	_box(_body, Vector3(0.07, 0.05, 0.04), Vector3(0, 0.66, 0.75), Color(0.1, 0.07, 0.05))
	_box(_body, Vector3(0.1, 0.18, 0.06), Vector3(0.1, 0.9, 0.42), gray)
	_box(_body, Vector3(0.1, 0.18, 0.06), Vector3(-0.1, 0.9, 0.42), gray)
	_box(_body, Vector3(0.05, 0.05, 0.02), Vector3(0.08, 0.74, 0.63), Color(0.05, 0.04, 0.02))
	_box(_body, Vector3(0.05, 0.05, 0.02), Vector3(-0.08, 0.74, 0.63), Color(0.05, 0.04, 0.02))
	_box(_body, Vector3(0.36, 0.08, 0.2), Vector3(0, 0.58, 0.34), Color(0.8, 0.15, 0.1))
	_box(_body, Vector3(0.08, 0.08, 0.03), Vector3(0, 0.5, 0.46), Color(0.95, 0.7, 0.1))
	_box(_body, Vector3(0.1, 0.1, 0.3), Vector3(0, 0.62, -0.45), cream)
	_leg(0.11, 0.25, 0.35, 0.1, Color(0.85, 0.82, 0.75))
	_leg(-0.11, 0.25, 0.35, 0.1, Color(0.85, 0.82, 0.75))
	_leg(0.11, -0.25, 0.35, 0.1, Color(0.85, 0.82, 0.75))
	_leg(-0.11, -0.25, 0.35, 0.1, Color(0.85, 0.82, 0.75))


## V, the guide: green hooded cloak, brown hair and beard, a gold compass.
func _build_guide() -> void:
	var skin := Color(0.95, 0.72, 0.45)
	var hair := Color(0.35, 0.20, 0.10)
	var tunic := Color(0.25, 0.55, 0.20)
	var cape := Color(0.18, 0.42, 0.16)
	var gold := Color(0.95, 0.70, 0.10)
	var brown := Color(0.40, 0.25, 0.10)
	var boot := Color(0.28, 0.16, 0.07)
	_box(_body, Vector3(0.5, 0.7, 0.26), Vector3(0, 1.05, 0), tunic)
	_box(_body, Vector3(0.58, 0.85, 0.08), Vector3(0, 1.0, -0.17), cape)
	_box(_body, Vector3(0.52, 0.14, 0.32), Vector3(0, 1.43, -0.04), cape)
	_box(_body, Vector3(0.52, 0.1, 0.28), Vector3(0, 0.78, 0), brown)
	_box(_body, Vector3(0.12, 0.12, 0.03), Vector3(0, 0.78, 0.15), gold)
	_box(_body, Vector3(0.14, 0.1, 0.02), Vector3(0, 1.2, 0.14), gold)
	_box(_body, Vector3(0.42, 0.42, 0.42), Vector3(0, 1.6, 0), skin)
	_box(_body, Vector3(0.46, 0.16, 0.46), Vector3(0, 1.82, 0), hair)
	_box(_body, Vector3(0.46, 0.3, 0.1), Vector3(0, 1.66, -0.2), hair)
	_box(_body, Vector3(0.3, 0.1, 0.12), Vector3(0.05, 1.84, 0.12), hair)
	_box(_body, Vector3(0.38, 0.16, 0.1), Vector3(0, 1.46, 0.2), hair)
	_box(_body, Vector3(0.18, 0.05, 0.04), Vector3(0, 1.55, 0.24), hair)
	_box(_body, Vector3(0.12, 0.03, 0.03), Vector3(0.1, 1.7, 0.215), hair)
	_box(_body, Vector3(0.12, 0.03, 0.03), Vector3(-0.1, 1.7, 0.215), hair)
	_box(_body, Vector3(0.06, 0.08, 0.02), Vector3(0.1, 1.64, 0.215), Color(0.1, 0.07, 0.05))
	_box(_body, Vector3(0.06, 0.08, 0.02), Vector3(-0.1, 1.64, 0.215), Color(0.1, 0.07, 0.05))
	_box(_body, Vector3(0.09, 0.07, 0.07), Vector3(0, 1.58, 0.24), Color(0.85, 0.6, 0.4))
	_box(_body, Vector3(0.16, 0.3, 0.16), Vector3(0.34, 1.2, 0), tunic)
	_box(_body, Vector3(0.14, 0.4, 0.14), Vector3(0.34, 0.85, 0.04), skin)
	_box(_body, Vector3(0.16, 0.3, 0.16), Vector3(-0.34, 1.2, 0), tunic)
	_box(_body, Vector3(0.14, 0.4, 0.14), Vector3(-0.34, 0.85, 0.04), skin)
	_box(_body, Vector3(0.2, 0.2, 0.05), Vector3(0.34, 0.74, 0.2), gold)
	_box(_body, Vector3(0.14, 0.14, 0.02), Vector3(0.34, 0.74, 0.23), Color(0.95, 0.93, 0.8))
	_box(_body, Vector3(0.24, 0.04, 0.2), Vector3(-0.3, 0.66, 0.2), Color(0.9, 0.7, 0.35))
	_leg(0.13, 0.0, 0.7, 0.2, brown)
	_leg(-0.13, 0.0, 0.7, 0.2, brown)
	_box(_body, Vector3(0.24, 0.22, 0.3), Vector3(0.13, 0.11, 0.02), boot)
	_box(_body, Vector3(0.24, 0.22, 0.3), Vector3(-0.13, 0.11, 0.02), boot)


func _build_villager() -> void:
	if role == 4:
		_build_guide()
		return
	var skin := Color(0.88, 0.70, 0.56)
	var shirt: Color = [Color(0.30, 0.62, 0.30), Color(0.85, 0.55, 0.15), Color(0.55, 0.35, 0.70), Color(0.55, 0.35, 0.70)][mini(role, 3)]
	var pants := Color(0.35, 0.28, 0.20)
	_box(_body, Vector3(0.5, 0.7, 0.26), Vector3(0, 1.05, 0), shirt)
	_box(_body, Vector3(0.42, 0.42, 0.42), Vector3(0, 1.6, 0), skin)
	_box(_body, Vector3(0.45, 0.13, 0.45), Vector3(0, 1.8, 0), Color(0.25, 0.16, 0.10))
	_box(_body, Vector3(0.14, 0.7, 0.14), Vector3(0.34, 1.05, 0), skin)
	_box(_body, Vector3(0.14, 0.7, 0.14), Vector3(-0.34, 1.05, 0), skin)
	_box(_body, Vector3(0.07, 0.07, 0.02), Vector3(0.1, 1.64, 0.215), Color(0.1, 0.1, 0.15))
	_box(_body, Vector3(0.07, 0.07, 0.02), Vector3(-0.1, 1.64, 0.215), Color(0.1, 0.1, 0.15))
	_box(_body, Vector3(0.09, 0.15, 0.09), Vector3(0, 1.56, 0.25), Color(0.78, 0.6, 0.47))
	_leg(0.13, 0.0, 0.7, 0.2, pants)
	_leg(-0.13, 0.0, 0.7, 0.2, pants)


func _build_echo() -> void:
	var c := Color(0.45, 0.92, 1.0, 0.72)
	var d := Color(0.25, 0.65, 0.9, 0.72)
	_box(_body, Vector3(0.5, 0.7, 0.26), Vector3(0, 1.05, 0), d)
	_box(_body, Vector3(0.42, 0.42, 0.42), Vector3(0, 1.6, 0), c)
	_box(_body, Vector3(0.14, 0.7, 0.14), Vector3(0.34, 1.05, 0), c)
	_box(_body, Vector3(0.14, 0.7, 0.14), Vector3(-0.34, 1.05, 0), c)
	_leg(0.13, 0.0, 0.7, 0.2, d)
	_leg(-0.13, 0.0, 0.7, 0.2, d)
	_eye(Vector3(0.1, 1.65, 0.215))
	_eye(Vector3(-0.1, 1.65, 0.215))
	for m in _mats:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED


func _build_stalker() -> void:
	var skin := Color(0.17, 0.09, 0.24)
	var dark := Color(0.09, 0.05, 0.14)
	_box(_body, Vector3(0.6, 0.65, 1.1), Vector3(0, 0.75, 0), skin)
	_box(_body, Vector3(0.46, 0.42, 0.5), Vector3(0, 0.95, 0.72), skin)
	_box(_body, Vector3(0.3, 0.2, 0.3), Vector3(0, 0.82, 1.0), dark)
	_eye(Vector3(0.12, 1.02, 0.98))
	_eye(Vector3(-0.12, 1.02, 0.98))
	for i in 3:
		_box(_body, Vector3(0.1, 0.28, 0.1), Vector3(0, 1.2, 0.3 - i * 0.35), dark)
	_box(_body, Vector3(0.12, 0.12, 0.6), Vector3(0, 0.8, -0.8), dark)
	_leg(0.22, 0.4, 0.5, 0.18, dark)
	_leg(-0.22, 0.4, 0.5, 0.18, dark)
	_leg(0.22, -0.4, 0.5, 0.18, dark)
	_leg(-0.22, -0.4, 0.5, 0.18, dark)


func aabb_min() -> Vector3:
	return Vector3(position.x - hw, position.y, position.z - hw)


func aabb_max() -> Vector3:
	return Vector3(position.x + hw, position.y + height, position.z + hw)


# ------------------------------------------------------------ behaviour

func hurt(dmg: float, from: Vector3, by_player: bool, tool_kind: int = 0) -> void:
	if kind == Kind.VILLAGER or kind == Kind.DOG:
		return   # villagers and the dog cannot be harmed
	if kind == Kind.ECHO:
		# every blow with the same kind of tool teaches it to resist that tool
		var hits: int = resist.get(tool_kind, 0)
		dmg *= maxf(0.35, 1.0 - 0.14 * float(hits))
		resist[tool_kind] = hits + 1
		if hits == 3 and manager.mem != null:
			manager.mem.toast.emit("The Echo remembers how you fight. Try a different tool.")
	health -= dmg
	_flash = 0.25
	var away := position - from
	away.y = 0.0
	if away.length() > 0.01:
		away = away.normalized()
	vel.x = away.x * 5.0
	vel.z = away.z * 5.0
	vel.y = 4.5
	threat = from
	panic_t = 4.0
	if health <= 0.0:
		die(by_player)


func die(by_player: bool) -> void:
	if by_player:
		manager.on_killed(kind, position)
	manager.remove(self)
	queue_free()


func tick(delta: float, ppos: Vector3) -> void:
	_flash = maxf(0.0, _flash - delta)
	for i in _mats.size():
		_mats[i].albedo_color = Color(1.0, 0.3, 0.3) if _flash > 0.0 else _base[i]
	panic_t = maxf(0.0, panic_t - delta)
	state_t -= delta

	var to_p := ppos - position
	to_p.y = 0.0
	var dp := to_p.length()
	if kind == Kind.FISH or kind == Kind.TURTLE:
		_tick_aquatic(delta, ppos, dp)
		return
	if kind == Kind.STALKER or kind == Kind.CRAWLER or kind == Kind.WOLF:
		_ai_stalker(delta, ppos, to_p, dp)
	elif kind == Kind.ECHO:
		_ai_echo(delta, ppos, to_p, dp)
	elif kind == Kind.VILLAGER or kind == Kind.DOG:
		_ai_villager(delta, ppos, to_p, dp)
	else:
		_ai_passive(ppos, dp)

	# steer around water and cliffs, and turn away when stuck
	if _avoid_t > 0.0:
		_avoid_t -= delta
		move_dir = _avoid_dir
		speed_now = maxf(speed_now, walk_speed * 1.6)
	if speed_now > 0.0:
		move_dir = _steer(move_dir)
	_stuck_t += delta
	if _stuck_t >= 1.2:
		if speed_now > 0.5 and Vector2(position.x - _stuck_pos.x, position.z - _stuck_pos.z).length() < 0.35:
			_turn_away()
		_stuck_pos = position
		_stuck_t = 0.0

	var want := move_dir * speed_now
	vel.x = move_toward(vel.x, want.x, 25.0 * delta)
	vel.z = move_toward(vel.z, want.z, 25.0 * delta)
	if speed_now > 0.0:
		heading = lerp_angle(heading, atan2(move_dir.x, move_dir.z), minf(1.0, 10.0 * delta))
	rotation.y = heading

	var in_water := Blocks.is_water(world.get_block(floori(position.x), floori(position.y + 0.3), floori(position.z)))
	if in_water:
		vel.y = maxf(vel.y, 1.8)
	else:
		vel.y = maxf(vel.y - 26.0 * delta, -40.0)
	if kind == Kind.RABBIT and speed_now > 0.0 and on_floor:
		_hop_t -= delta
		if _hop_t <= 0.0:
			vel.y = 5.0
			_hop_t = 0.25

	on_floor = false
	var blocked := false
	blocked = _move_axis(0, vel.x * delta) or blocked
	blocked = _move_axis(2, vel.z * delta) or blocked
	_move_axis(1, vel.y * delta)
	if blocked and (on_floor or in_water) and speed_now > 0.0:
		if _can_hop():
			vel.y = 7.2   # hop up a one-block step (also lets animals climb out of water)
		else:
			_turn_away()

	# animation
	var moving := Vector2(vel.x, vel.z).length()
	_anim += moving * delta * 3.2
	var swing := sin(_anim) * 0.7 if moving > 0.3 else 0.0
	for i in _legs.size():
		_legs[i].rotation.x = swing if (i == 0 or i == 3) else -swing
	if kind == Kind.RABBIT:
		_body.rotation.x = clampf(-vel.y * 0.06, -0.5, 0.5)


## True if stepping to p is safe: no water underfoot and ground within 3 blocks.
func _water_cell(p: Vector3) -> bool:
	return Blocks.is_water(world.get_block(floori(p.x), floori(p.y), floori(p.z)))


## Fish and turtles swim in 3D, stay inside water, and scatter from you. Out of water they flop and give up.
func _tick_aquatic(delta: float, ppos: Vector3, dp: float) -> void:
	if not _water_cell(position + Vector3(0, height * 0.5, 0)):
		vel.y = maxf(vel.y - 26.0 * delta, -30.0)
		vel.x = move_toward(vel.x, 0.0, 10.0 * delta)
		vel.z = move_toward(vel.z, 0.0, 10.0 * delta)
		on_floor = false
		_move_axis(0, vel.x * delta)
		_move_axis(2, vel.z * delta)
		_move_axis(1, vel.y * delta)
		if on_floor:
			_sun_t += delta
			if _sun_t > 8.0:
				die(false)
				return
			if randf() < delta * 2.0:
				vel = Vector3(randf_range(-1.0, 1.0), 3.0, randf_range(-1.0, 1.0))
		return
	_sun_t = 0.0
	var fleeing := dp < fear_range and ppos.y - position.y < 3.0
	if fleeing:
		var away := position - ppos
		away.y = 0.0
		move_dir = Vector3(away.x, randf_range(-0.2, 0.2), away.z).normalized()
		speed_now = run_speed
	elif state_t <= 0.0:
		var a := randf() * TAU
		move_dir = Vector3(sin(a), randf_range(-0.25, 0.25), cos(a))
		speed_now = walk_speed if randf() < 0.8 else 0.0
		state_t = randf_range(2.0, 5.0)
	# stay under the surface and above the bed
	if not _water_cell(position + Vector3(0, height + 0.3, 0)):
		move_dir.y = -0.35
	elif not _water_cell(position + Vector3(0, -0.25, 0)):
		move_dir.y = 0.25
	var flat := Vector3(move_dir.x, 0, move_dir.z)
	if flat.length() > 0.01 and not _water_cell(position + flat.normalized() * 0.9):
		move_dir = Vector3(-move_dir.x, move_dir.y, -move_dir.z)
		state_t = 1.0
	var want := move_dir.normalized() * speed_now
	vel = vel.move_toward(want, 5.0 * delta)
	var blocked := false
	blocked = _move_axis(0, vel.x * delta) or blocked
	blocked = _move_axis(2, vel.z * delta) or blocked
	blocked = _move_axis(1, vel.y * delta) or blocked
	if blocked:
		move_dir = Vector3(-move_dir.x, move_dir.y, -move_dir.z)
		state_t = 1.0
	if Vector2(vel.x, vel.z).length() > 0.05:
		heading = lerp_angle(heading, atan2(vel.x, vel.z), minf(1.0, 6.0 * delta))
	rotation.y = heading
	_anim += delta * (3.0 + vel.length() * 6.0)
	if kind == Kind.FISH:
		_body.rotation.y = sin(_anim) * 0.25
	else:
		for i in _legs.size():
			_legs[i].rotation.x = sin(_anim) * 0.6 * (1.0 if i % 2 == 0 else -1.0)


func _step_ok(p: Vector3) -> bool:
	var x := floori(p.x)
	var z := floori(p.z)
	var y := floori(position.y)
	if Blocks.is_water(world.get_block(x, y, z)) or Blocks.is_water(world.get_block(x, y - 1, z)):
		return false
	for dy in [-1, -2, -3]:
		var b := world.get_block(x, y + dy, z)
		if b == -1 or Blocks.is_cube(b):
			return true
	return false


## Rotates the wanted direction until the step ahead is safe; reverses if everything is blocked.
func _steer(dir: Vector3) -> Vector3:
	for off in [0.0, 0.6, -0.6, 1.2, -1.2, 2.0, -2.0]:
		var d := dir.rotated(Vector3.UP, off)
		if _step_ok(position + d * 1.1):
			return d
	return -dir


## A wall cell ahead that is exactly climbable: solid at foot level with free headroom above it.
func _can_hop() -> bool:
	var ahead := position + move_dir * (hw + 0.35)
	var x := floori(ahead.x)
	var z := floori(ahead.z)
	var y := floori(position.y)
	if not Blocks.is_cube(world.get_block(x, y, z)):
		return false
	var need := 2 if height > 1.0 else 1
	for k in range(1, need + 1):
		if Blocks.is_cube(world.get_block(x, y + k, z)):
			return false
	return true


func _turn_away() -> void:
	var a := atan2(move_dir.x, move_dir.z) + PI + randf_range(-0.9, 0.9)
	_avoid_dir = Vector3(sin(a), 0, cos(a))
	_avoid_t = 1.6
	panic_t = 0.0


func _ai_passive(ppos: Vector3, dp: float) -> void:
	var flee_from := Vector3.ZERO
	var fleeing := false
	var chasing := false
	if panic_t > 0.0:
		flee_from = threat
		fleeing = true
	elif dp < fear_range * manager.fear_factor(position):
		flee_from = ppos
		fleeing = true
	if kind == Kind.RABBIT and not fleeing:
		var f := manager.nearest_of(Kind.FOX, position, 9.0)
		if f != null:
			flee_from = f.position
			fleeing = true
	if fleeing:
		var d := position - flee_from
		d.y = 0.0
		if d.length() < 0.01:
			d = Vector3(randf() - 0.5, 0, randf() - 0.5)
		move_dir = d.normalized().rotated(Vector3.UP, sin(Time.get_ticks_msec() * 0.003 + position.x) * 0.5)
		speed_now = run_speed
	elif kind == Kind.FOX:
		var r := manager.nearest_of(Kind.RABBIT, position, 14.0)
		if r != null:
			var d2 := r.position - position
			d2.y = 0.0
			if d2.length() < 1.0:
				r.die(false)
			else:
				move_dir = d2.normalized()
				speed_now = run_speed
				chasing = true
	if not fleeing and not chasing:
		if state_t <= 0.0:
			if randf() < 0.55:
				speed_now = 0.0
				state_t = randf_range(2.0, 6.0)
			else:
				var a := randf() * TAU
				move_dir = Vector3(sin(a), 0, cos(a))
				speed_now = walk_speed
				state_t = randf_range(2.0, 5.0)



## Corrupted beasts stalk the player at night, and shy away from light.
func _ai_stalker(delta: float, ppos: Vector3, to_p: Vector3, dp: float) -> void:
	_attack_cd -= delta
	if (kind == Kind.STALKER or kind == Kind.WOLF) and manager.daytime:   # crawlers live underground and ignore the sun
		_sun_t += delta
		if _sun_t > (5.0 if kind == Kind.STALKER else 15.0):
			die(false)
			return
	else:
		_sun_t = 0.0
	var lit := world.near_light(position, 5.5) or manager.player_light_near(position)
	if lit and dp < 30.0:
		move_dir = (-to_p).normalized()
		speed_now = run_speed
	elif dp < 26.0 and ppos.y - position.y < 4.0:   # cannot reach someone high above
		move_dir = to_p.normalized()
		speed_now = run_speed * 0.95
		if dp < 1.7 and absf(ppos.y - position.y) < 2.2 and _attack_cd <= 0.0:
			_attack_cd = 1.2
			manager.player.damage(2.0 if kind == Kind.CRAWLER else 3.0)
	elif state_t <= 0.0:
		if randf() < 0.5:
			speed_now = 0.0
		else:
			var a := randf() * TAU
			move_dir = Vector3(sin(a), 0, cos(a))
			speed_now = walk_speed
		state_t = randf_range(2.0, 5.0)


## Villagers stay near home, flee beasts, turn to face you, and do their daily job.
func _ai_villager(delta: float, ppos: Vector3, to_p: Vector3, dp: float) -> void:
	_job_t -= delta
	var threat := manager.nearest_hostile(position, 14.0)
	if threat != null:
		var away := position - threat.position
		away.y = 0.0
		move_dir = away.normalized()
		speed_now = run_speed
		return
	if dp < 5.0:
		speed_now = 0.0
		heading = lerp_angle(heading, atan2(to_p.x, to_p.z), minf(1.0, 6.0 * delta))
		return
	var to_home := home - position
	to_home.y = 0.0
	if to_home.length() > 16.0:
		move_dir = to_home.normalized()
		speed_now = walk_speed
		return
	if _job_t <= 0.0:
		_job_t = 45.0 if role == 0 else (20.0 if role == 1 else 60.0)
		manager.villager_job(self)
	if state_t <= 0.0:
		if randf() < 0.5:
			speed_now = 0.0
		else:
			var a := randf() * TAU
			move_dir = Vector3(sin(a), 0, cos(a))
			speed_now = walk_speed
		state_t = randf_range(2.0, 6.0)


## The Echo Hunter follows the paths you walk most, chases you on sight, and resists tools it has felt before.
func _ai_echo(delta: float, ppos: Vector3, to_p: Vector3, dp: float) -> void:
	_attack_cd -= delta
	if manager.daytime:
		_sun_t += delta
		if _sun_t > 12.0:
			die(false)
			return
	else:
		_sun_t = 0.0
	if world.near_light(position, 3.5):
		move_dir = (-to_p).normalized()
		speed_now = run_speed
	elif dp < 22.0 and ppos.y - position.y < 4.0:
		move_dir = to_p.normalized()
		speed_now = run_speed
		if dp < 1.8 and absf(ppos.y - position.y) < 2.2 and _attack_cd <= 0.0:
			_attack_cd = 1.0
			manager.player.damage(4.0)
	else:
		var target := manager.hot_target(ppos)
		if target != Vector3.INF and Vector2(target.x - position.x, target.z - position.z).length() > 5.0:
			var d := target - position
			d.y = 0.0
			move_dir = d.normalized()
			speed_now = walk_speed * 1.5
		elif state_t <= 0.0:
			var a := randf() * TAU
			move_dir = Vector3(sin(a), 0, cos(a))
			speed_now = walk_speed if randf() < 0.6 else 0.0
			state_t = randf_range(2.0, 5.0)


func _collides(p: Vector3) -> bool:
	var x0 := floori(p.x - hw)
	var x1 := floori(p.x + hw - 0.0001)
	var z0 := floori(p.z - hw)
	var z1 := floori(p.z + hw - 0.0001)
	var y0 := floori(p.y)
	var y1 := floori(p.y + height - 0.0001)
	for y in range(y0, y1 + 1):
		for z in range(z0, z1 + 1):
			for x in range(x0, x1 + 1):
				if world.is_solid(x, y, z):
					return true
	return false


## Returns true if movement was blocked.
func _move_axis(axis: int, amount: float) -> bool:
	var remaining := amount
	while absf(remaining) > 0.00001:
		var step := clampf(remaining, -0.25, 0.25)
		var np := position
		np[axis] += step
		if _collides(np):
			var lo := 0.0
			var hi := step
			for i in 6:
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
			return true
		position = np
		remaining -= step
	return false

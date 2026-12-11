class_name Cooking
extends Node
## Real campfire cooking: put raw meat (or iron ore plus coal) onto a campfire, wait while it cooks,
## then take it off before it burns. Right-click the campfire.

signal message(text: String)

const COOK_TIME := {"meat": 6.0, "ore": 10.0}
const BURN_AFTER := 8.0   # seconds after it is done before it burns

var world: VoxelWorld
var player: Player
var items := {}   # Vector3i -> {"kind": String, "t": float, "node": Node3D, "mat": StandardMaterial3D, "done": bool, "burnt": bool}


func use(pos: Vector3i, held: int) -> void:
	if items.has(pos):
		var it: Dictionary = items[pos]
		var cook: float = COOK_TIME[it["kind"]]
		if it["t"] < cook:
			message.emit("Still cooking... %d s left." % int(ceilf(cook - it["t"])))
			return
		if it["burnt"]:
			_give(Items.COAL, 1)
			message.emit("It burnt to charcoal. You take 1 coal.")
		elif it["kind"] == "meat":
			_give(Items.COOKED_MEAT, 1)
			message.emit("Perfectly cooked. You take the meat.")
		else:
			_give(Items.IRON_INGOT, 1)
			message.emit("The ore has melted into an iron ingot.")
		_remove(pos)
		return
	if held == Items.RAW_MEAT:
		player.inv.remove(Items.RAW_MEAT, 1)
		_start(pos, "meat")
		message.emit("The meat sizzles over the fire. About 6 seconds, then take it off before it burns.")
	elif held == Blocks.IRON_ORE:
		if player.inv.count_of(Items.COAL) < 1:
			message.emit("Smelting needs 1 coal as fuel in your inventory.")
			return
		player.inv.remove(Blocks.IRON_ORE, 1)
		player.inv.remove(Items.COAL, 1)
		_start(pos, "ore")
		message.emit("The ore heats up. About 10 seconds.")
	else:
		message.emit("Hold raw meat (or iron ore with coal in your bag) and right-click the campfire.")


func _give(id: int, n: int) -> void:
	player.inv.add(id, n)
	player.collected.emit(id, n)


func _start(pos: Vector3i, kind: String) -> void:
	var node := Node3D.new()
	node.position = Vector3(pos.x + 0.5, pos.y + 0.55, pos.z + 0.5)
	world.add_child(node)
	var stick := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 0.015
	sm.bottom_radius = 0.015
	sm.height = 0.7
	stick.mesh = sm
	stick.rotation_degrees = Vector3(0, 0, 90)
	var stick_mat := StandardMaterial3D.new()
	stick_mat.albedo_color = Color(0.4, 0.28, 0.14)
	stick.material_override = stick_mat
	node.add_child(stick)
	var chunk := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.22, 0.14, 0.16) if kind == "meat" else Vector3(0.16, 0.16, 0.16)
	chunk.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.roughness = 0.8
	chunk.material_override = mat
	node.add_child(chunk)
	items[pos] = {"kind": kind, "t": 0.0, "node": node, "mat": mat, "done": false, "burnt": false}
	_paint(items[pos])


func _remove(pos: Vector3i) -> void:
	if items.has(pos):
		var node: Node3D = items[pos]["node"]
		node.queue_free()
		items.erase(pos)


func _paint(it: Dictionary) -> void:
	var cook: float = COOK_TIME[it["kind"]]
	var t: float = it["t"]
	var mat: StandardMaterial3D = it["mat"]
	if it["kind"] == "meat":
		var raw := Color(0.85, 0.35, 0.38)
		var cooked := Color(0.55, 0.30, 0.15)
		var burnt := Color(0.10, 0.08, 0.07)
		if t < cook:
			mat.albedo_color = raw.lerp(cooked, t / cook)
		else:
			mat.albedo_color = cooked.lerp(burnt, clampf((t - cook - BURN_AFTER) / 4.0, 0.0, 1.0))
	else:
		var cold := Color(0.5, 0.5, 0.55)
		var hot := Color(1.0, 0.55, 0.15)
		var f := clampf(t / cook, 0.0, 1.0)
		mat.albedo_color = cold.lerp(hot, f)
		mat.emission_enabled = f > 0.3
		mat.emission = Color(1.0, 0.4, 0.1) * (f * 0.8)


func _process(delta: float) -> void:
	for pos in items.keys():
		if world.get_block(pos.x, pos.y, pos.z) != Blocks.CAMPFIRE:
			_remove(pos)   # the campfire was broken: the food is lost
			continue
		var it: Dictionary = items[pos]
		it["t"] += delta
		var cook: float = COOK_TIME[it["kind"]]
		if not it["done"] and it["t"] >= cook:
			it["done"] = true
			message.emit("Your %s is ready. Right-click the campfire to take it." % ("meat" if it["kind"] == "meat" else "iron"))
		if not it["burnt"] and it["t"] >= cook + BURN_AFTER:
			it["burnt"] = true
			message.emit("The food on the campfire is burning!")
		_paint(it)

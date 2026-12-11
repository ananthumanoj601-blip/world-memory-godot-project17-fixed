class_name TeleportUI
extends CanvasLayer
## Press T: jump to spawn, the Memory Core shrine, your home, your previous spot, or any X/Z.

signal request_surface(x: int, z: int)
signal request_exact(kind: String)   # "home" or "back"
signal request_set_home
signal request_landmark

var player: Player
var root: Control
var info: Label
var x_edit: LineEdit
var z_edit: LineEdit
var spawn_xz := Vector2i.ZERO
var core_xz := Vector2i.ZERO
var home_btn: Button
var back_btn: Button


func build(p: Player, spawn: Vector2i, core: Vector2i) -> void:
	player = p
	spawn_xz = spawn
	core_xz = core
	layer = 6
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.visible = false
	add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	panel.add_child(margin)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	vb.custom_minimum_size = Vector2(420, 0)
	margin.add_child(vb)

	var title := Label.new()
	title.text = "Teleport"
	title.add_theme_font_size_override("font_size", 22)
	vb.add_child(title)
	info = Label.new()
	vb.add_child(info)

	_btn(vb, "World spawn", func(): request_surface.emit(spawn_xz.x, spawn_xz.y))
	_btn(vb, "Memory Core shrine", func(): request_surface.emit(core_xz.x + 2, core_xz.y))
	_btn(vb, "Nearest landmark", func(): request_landmark.emit())
	home_btn = _btn(vb, "Go home", func(): request_exact.emit("home"))
	back_btn = _btn(vb, "Back to where I was", func(): request_exact.emit("back"))
	_btn(vb, "Set home here", func(): request_set_home.emit())

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	vb.add_child(row)
	var lx := Label.new()
	lx.text = "X"
	row.add_child(lx)
	x_edit = LineEdit.new()
	x_edit.custom_minimum_size = Vector2(90, 0)
	x_edit.placeholder_text = "0"
	row.add_child(x_edit)
	var lz := Label.new()
	lz.text = "Z"
	row.add_child(lz)
	z_edit = LineEdit.new()
	z_edit.custom_minimum_size = Vector2(90, 0)
	z_edit.placeholder_text = "0"
	row.add_child(z_edit)
	var go := Button.new()
	go.text = "Go"
	go.focus_mode = Control.FOCUS_NONE
	go.pressed.connect(func(): request_surface.emit(x_edit.text.to_int(), z_edit.text.to_int()))
	row.add_child(go)

	_btn(vb, "Close", close)


func _btn(parent: Control, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func is_open() -> bool:
	return root.visible


func open(has_home: bool, has_back: bool) -> void:
	var p := player.position
	info.text = "You are at X %d, Y %d, Z %d" % [floori(p.x), floori(p.y), floori(p.z)]
	home_btn.disabled = not has_home
	back_btn.disabled = not has_back
	root.visible = true
	player.ui_open = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close() -> void:
	root.visible = false
	player.ui_open = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

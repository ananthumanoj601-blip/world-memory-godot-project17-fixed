class_name JournalUI
extends CanvasLayer
## Press J: everything the world has recorded about you and the places you have been.

var player: Player
var mem: MemorySystem
var root: Control
var text_label: Label


func build(p: Player, m: MemorySystem) -> void:
	player = p
	mem = m
	layer = 8
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.visible = false
	add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.65)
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
	margin.add_child(vb)
	var title := Label.new()
	title.text = "Journal"
	title.add_theme_font_size_override("font_size", 24)
	vb.add_child(title)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(640, 440)
	vb.add_child(sc)
	text_label = Label.new()
	text_label.custom_minimum_size = Vector2(610, 0)
	text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sc.add_child(text_label)
	var close_btn := Button.new()
	close_btn.text = "Close (J)"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.pressed.connect(close)
	vb.add_child(close_btn)


func is_open() -> bool:
	return root.visible


func open() -> void:
	text_label.text = mem.journal_text()
	root.visible = true
	player.ui_open = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close() -> void:
	root.visible = false
	player.ui_open = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

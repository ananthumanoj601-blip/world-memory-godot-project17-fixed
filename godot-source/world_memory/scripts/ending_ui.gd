class_name EndingUI
extends CanvasLayer
## Full-screen epilogue shown when you release the Memory at the Core.

signal new_world

var player: Player
var root: Control
var number_label: Label
var title_label: Label
var text_label: Label
var stats_label: Label


func build(p: Player) -> void:
	player = p
	layer = 20
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.visible = false
	add_child(root)
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.03, 0.06, 0.94)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 16)
	vb.custom_minimum_size = Vector2(680, 0)
	center.add_child(vb)
	number_label = Label.new()
	number_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	number_label.add_theme_color_override("font_color", Color(0.6, 0.85, 0.95))
	vb.add_child(number_label)
	title_label = Label.new()
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.add_theme_font_size_override("font_size", 42)
	vb.add_child(title_label)
	text_label = Label.new()
	text_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_label.add_theme_font_size_override("font_size", 20)
	vb.add_child(text_label)
	stats_label = Label.new()
	stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stats_label.add_theme_color_override("font_color", Color(0.7, 0.7, 0.75))
	vb.add_child(stats_label)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	vb.add_child(row)
	var keep := Button.new()
	keep.text = "Keep exploring this world"
	keep.pressed.connect(close)
	row.add_child(keep)
	var fresh := Button.new()
	fresh.text = "Begin a new world"
	fresh.pressed.connect(func(): new_world.emit())
	row.add_child(fresh)


func is_open() -> bool:
	return root.visible


func show_ending(e: Dictionary, summary: String) -> void:
	number_label.text = "ENDING %d OF 5" % e["number"]
	title_label.text = e["title"]
	text_label.text = e["text"]
	stats_label.text = summary
	root.visible = true
	player.ui_open = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close() -> void:
	root.visible = false
	player.ui_open = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

class_name HUD
extends CanvasLayer

class StatBar extends Control:
	var value := 20.0
	var color := Color(0.85, 0.15, 0.15)
	var icons := 10

	func _draw() -> void:
		for i in icons:
			var full := clampf((value - i * 2.0) / 2.0, 0.0, 1.0)
			var r := Rect2(i * 22, 0, 18, 18)
			draw_rect(r, Color(0, 0, 0, 0.6))
			if full > 0.0:
				draw_rect(Rect2(r.position + Vector2(2, 2), Vector2(14.0 * full, 14)), color)

const SLOT := 46
const GAP := 6

var info_label: Label
var center_label: Label
var item_label: Label
var mode_label: Label
var health_bar: StatBar
var hunger_bar: StatBar
var air_bar: StatBar
var break_bg: ColorRect
var break_fill: ColorRect
var panels: Array[Panel] = []
var styles: Array[StyleBoxFlat] = []
var counts: Array[Label] = []
var selected := 0
var slots_total := 12
var flash_rect: ColorRect
var pickup_label: Label
var goal_label: Label
var _pickup_t := 0.0
var debug_label: Label


func _label(font_size: int) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 5)
	return l


func _bar(color: Color, left: float, top: float) -> StatBar:
	var b := StatBar.new()
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.color = color
	b.anchor_left = 0.5
	b.anchor_right = 0.5
	b.anchor_top = 1.0
	b.anchor_bottom = 1.0
	b.offset_left = left
	b.offset_right = left + 218
	b.offset_top = top
	b.offset_bottom = top + 18
	return b


func setup(slot_count: int) -> void:
	slots_total = slot_count
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	flash_rect = ColorRect.new()
	flash_rect.color = Color(0.8, 0.05, 0.05, 0.0)
	flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(flash_rect)

	for size in [Vector2(2, 18), Vector2(18, 2)]:
		var ch := ColorRect.new()
		ch.color = Color(1, 1, 1, 0.85)
		ch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ch.custom_minimum_size = size
		ch.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		root.add_child(ch)

	# mining / eating progress
	break_bg = ColorRect.new()
	break_bg.color = Color(0, 0, 0, 0.6)
	break_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	break_bg.anchor_left = 0.5
	break_bg.anchor_right = 0.5
	break_bg.anchor_top = 0.5
	break_bg.anchor_bottom = 0.5
	break_bg.offset_left = -40
	break_bg.offset_right = 40
	break_bg.offset_top = 26
	break_bg.offset_bottom = 32
	break_bg.visible = false
	root.add_child(break_bg)
	break_fill = ColorRect.new()
	break_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	break_fill.position = Vector2(1, 1)
	break_fill.size = Vector2(0, 4)
	break_bg.add_child(break_fill)

	info_label = _label(16)
	info_label.position = Vector2(12, 10)
	root.add_child(info_label)

	goal_label = _label(17)
	goal_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.45))
	goal_label.anchor_left = 0.0
	goal_label.anchor_right = 1.0
	goal_label.offset_top = 40
	goal_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(goal_label)

	pickup_label = _label(20)
	pickup_label.anchor_left = 0.0
	pickup_label.anchor_right = 1.0
	pickup_label.anchor_top = 1.0
	pickup_label.anchor_bottom = 1.0
	pickup_label.offset_top = -190
	pickup_label.offset_bottom = -160
	pickup_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(pickup_label)

	debug_label = _label(13)
	debug_label.anchor_left = 1.0
	debug_label.anchor_right = 1.0
	debug_label.offset_left = -620
	debug_label.offset_right = -12
	debug_label.offset_top = 36
	debug_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	root.add_child(debug_label)

	mode_label = _label(16)
	mode_label.anchor_left = 1.0
	mode_label.anchor_right = 1.0
	mode_label.offset_left = -300
	mode_label.offset_right = -12
	mode_label.offset_top = 10
	mode_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	root.add_child(mode_label)

	center_label = _label(30)
	center_label.anchor_left = 0.0
	center_label.anchor_right = 1.0
	center_label.anchor_top = 0.30
	center_label.anchor_bottom = 0.40
	center_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(center_label)

	var help := _label(13)
	help.text = "WASD move | Space jump | Shift sprint | E inventory & crafting | LMB mine | RMB place/plant/eat apple | G eat | L flashlight | V view | F fly | T teleport | M memory | J journal | H guide | R talk | F5 save | F6 creative | Esc free mouse"
	help.anchor_top = 1.0
	help.anchor_bottom = 1.0
	help.offset_left = 12
	help.offset_top = -26
	help.offset_right = 1600
	help.offset_bottom = -4
	root.add_child(help)

	var n := slot_count
	var total := n * SLOT + (n - 1) * GAP
	var hb := HBoxContainer.new()
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_theme_constant_override("separation", GAP)
	hb.anchor_left = 0.5
	hb.anchor_right = 0.5
	hb.anchor_top = 1.0
	hb.anchor_bottom = 1.0
	hb.offset_left = -total / 2.0
	hb.offset_right = total / 2.0
	hb.offset_top = -74
	hb.offset_bottom = -28
	root.add_child(hb)
	for i in n:
		var p := Panel.new()
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.custom_minimum_size = Vector2(SLOT, SLOT)
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(4)
		p.add_theme_stylebox_override("panel", sb)
		var cl := _label(14)
		cl.set_anchors_preset(Control.PRESET_FULL_RECT)
		cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		cl.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		cl.offset_right = -3
		p.add_child(cl)
		hb.add_child(p)
		panels.append(p)
		styles.append(sb)
		counts.append(cl)

	# survival bars sit above the hotbar: health left, hunger right, air above hunger
	health_bar = _bar(Color(0.85, 0.15, 0.15), -total / 2.0, -102)
	hunger_bar = _bar(Color(0.88, 0.58, 0.18), total / 2.0 - 218, -102)
	air_bar = _bar(Color(0.35, 0.65, 1.0), total / 2.0 - 218, -124)
	root.add_child(health_bar)
	root.add_child(hunger_bar)
	root.add_child(air_bar)

	item_label = _label(18)
	item_label.anchor_left = 0.0
	item_label.anchor_right = 1.0
	item_label.anchor_top = 1.0
	item_label.anchor_bottom = 1.0
	item_label.offset_top = -152
	item_label.offset_bottom = -126
	item_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(item_label)


func show_pickup(text: String) -> void:
	pickup_label.text = text
	_pickup_t = 2.2


func set_debug(text: String) -> void:
	debug_label.text = text


func set_goal(text: String) -> void:
	goal_label.text = text


func _process(delta: float) -> void:
	if pickup_label != null:
		_pickup_t = maxf(0.0, _pickup_t - delta)
		pickup_label.modulate.a = clampf(_pickup_t, 0.0, 1.0)
	if flash_rect != null and flash_rect.color.a > 0.0:
		flash_rect.color.a = maxf(0.0, flash_rect.color.a - delta * 1.6)


func flash() -> void:
	flash_rect.color = Color(0.8, 0.05, 0.05, 0.35)


func flash_white() -> void:
	flash_rect.color = Color(1.0, 1.0, 1.0, 0.5)


func refresh(p: Player) -> void:
	var size := p.hotbar_size()
	for i in panels.size():
		panels[i].visible = i < size
		if i >= size:
			continue
		var id := p.slot_id(i)
		var sb := styles[i]
		sb.bg_color = Items.color_of(id) if id != 0 else Color(0.1, 0.1, 0.1, 0.5)
		sb.set_border_width_all(4 if i == p.selected else 2)
		sb.border_color = Color(1, 1, 1, 0.95) if i == p.selected else Color(0, 0, 0, 0.6)
		var c := p.slot_count(i)
		counts[i].text = str(c) if (not p.creative and id != 0 and c > 1) else ""
	var held := p.held_id()
	var hint := ""
	if not p.creative:
		if held == Items.BERRIES:
			hint = "   (G or right-click to eat, right-click soil to plant)"
		elif held == Items.FISH or held == Items.TURTLE:
			hint = "   (right-click water to release it)"
		elif held == Items.RAW_MEAT:
			hint = "   (right-click a campfire to cook, or hold G to eat raw)"
		elif Items.food_value(held) > 0.0:
			hint = "   (hold G or right-click to eat)"
	item_label.text = Items.name_of(held) + hint
	health_bar.value = p.health
	hunger_bar.value = p.hunger
	hunger_bar.color = Color(0.88, 0.58, 0.18) if p.hunger > 6.0 else Color(0.8, 0.3, 0.1)
	air_bar.value = p.air * 2.0
	health_bar.visible = not p.creative
	hunger_bar.visible = not p.creative
	air_bar.visible = not p.creative and p.air < 10.0
	health_bar.queue_redraw()
	hunger_bar.queue_redraw()
	air_bar.queue_redraw()
	mode_label.text = "CREATIVE" if p.creative else "SURVIVAL"


func set_progress(value: float, kind: int) -> void:
	break_bg.visible = kind != 0
	if kind != 0:
		break_fill.size = Vector2(78.0 * clampf(value, 0.0, 1.0), 4)
		break_fill.color = Color(1, 1, 1, 0.9) if kind == 1 else Color(0.9, 0.6, 0.2, 0.95)


func set_info(text: String) -> void:
	info_label.text = text


func set_center(text: String) -> void:
	center_label.text = text

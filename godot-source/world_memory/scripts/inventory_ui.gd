class_name InventoryUI
extends CanvasLayer
## Press E: inventory grid (click to pick up / drop / swap stacks) and a crafting list.

var player: Player
var inv: Inventory
var root: Control
var buttons: Array[Button] = []
var recipe_box: VBoxContainer
var cursor_label: Label
var status_label: Label
var cursor_id := 0
var cursor_n := 0
var near_fire := false


func build(p: Player) -> void:
	player = p
	inv = p.inv
	layer = 5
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
		margin.add_theme_constant_override("margin_" + side, 14)
	panel.add_child(margin)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 22)
	margin.add_child(hb)

	# crafting list
	var left := VBoxContainer.new()
	hb.add_child(left)
	var t1 := Label.new()
	t1.text = "Crafting"
	t1.add_theme_font_size_override("font_size", 20)
	left.add_child(t1)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(430, 430)
	left.add_child(sc)
	recipe_box = VBoxContainer.new()
	recipe_box.add_theme_constant_override("separation", 6)
	sc.add_child(recipe_box)

	# inventory
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 6)
	hb.add_child(right)
	var t2 := Label.new()
	t2.text = "Inventory"
	t2.add_theme_font_size_override("font_size", 20)
	right.add_child(t2)
	var grid := GridContainer.new()
	grid.columns = 9
	right.add_child(grid)
	for i in range(9, Inventory.SIZE):
		grid.add_child(_make_slot(i))
	var t3 := Label.new()
	t3.text = "Hotbar"
	right.add_child(t3)
	var hot := HBoxContainer.new()
	right.add_child(hot)
	for i in 9:
		hot.add_child(_make_slot(i))
	status_label = Label.new()
	status_label.custom_minimum_size = Vector2(0, 40)
	right.add_child(status_label)

	cursor_label = Label.new()
	cursor_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cursor_label.add_theme_font_size_override("font_size", 16)
	cursor_label.add_theme_color_override("font_outline_color", Color.BLACK)
	cursor_label.add_theme_constant_override("outline_size", 5)
	root.add_child(cursor_label)


func _make_slot(i: int) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(48, 48)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 12)
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(4)
	sb.set_border_width_all(2)
	sb.border_color = Color(0, 0, 0, 0.7)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	b.add_theme_stylebox_override("pressed", sb)
	b.pressed.connect(_on_slot.bind(i))
	buttons.append(b)   # buttons are appended in creation order, so index by slot via meta
	b.set_meta("slot", i)
	return b


func is_open() -> bool:
	return root.visible


func open() -> void:
	near_fire = player.near_campfire()
	root.visible = true
	player.ui_open = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	refresh()


func close() -> void:
	if cursor_n > 0:
		inv.add(cursor_id, cursor_n)
		cursor_id = 0
		cursor_n = 0
	root.visible = false
	player.ui_open = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _process(_delta: float) -> void:
	if root.visible:
		cursor_label.position = get_viewport().get_mouse_position() + Vector2(14, 10)
		cursor_label.text = "%s x%d" % [Items.name_of(cursor_id), cursor_n] if cursor_n > 0 else ""


func _on_slot(i: int) -> void:
	var sid := inv.ids[i]
	var sn := inv.counts[i]
	if cursor_n == 0:
		if sid != 0:
			cursor_id = sid
			cursor_n = sn
			inv.ids[i] = 0
			inv.counts[i] = 0
	elif sid == cursor_id and Items.max_stack(sid) > 1:
		var t := mini(cursor_n, Items.max_stack(sid) - sn)
		inv.counts[i] += t
		cursor_n -= t
		if cursor_n == 0:
			cursor_id = 0
	else:
		inv.ids[i] = cursor_id
		inv.counts[i] = cursor_n
		cursor_id = sid
		cursor_n = sn
	refresh()


func refresh() -> void:
	for b in buttons:
		var i: int = b.get_meta("slot")
		var id := inv.ids[i]
		var sb: StyleBoxFlat = b.get_theme_stylebox("normal")
		sb.bg_color = Items.color_of(id) if id != 0 else Color(0.15, 0.15, 0.17, 0.9)
		var nm := Items.name_of(id)
		b.text = ("%s\n%d" % [nm.substr(0, 3), inv.counts[i]]) if id != 0 else ""
		b.tooltip_text = nm
	for c in recipe_box.get_children():
		c.queue_free()
	for r in Recipes.all():
		var row := HBoxContainer.new()
		var lbl := Label.new()
		lbl.custom_minimum_size = Vector2(320, 0)
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.text = "%s x%d\n   %s" % [Items.name_of(r["out"]), r["n"], Recipes.describe(r)]
		row.add_child(lbl)
		var btn := Button.new()
		btn.text = "Craft"
		btn.focus_mode = Control.FOCUS_NONE
		btn.disabled = not Recipes.can_craft(inv, r, near_fire)
		btn.pressed.connect(_on_craft.bind(r))
		row.add_child(btn)
		recipe_box.add_child(row)
	if player.creative:
		status_label.text = "Creative mode: unlimited blocks on the hotbar. Press F6 to return to survival."
	else:
		status_label.text = "Campfire nearby: yes" if near_fire else "Smelting iron needs a campfire within 5 blocks."


func _on_craft(r: Dictionary) -> void:
	Recipes.craft(inv, r, near_fire)
	refresh()

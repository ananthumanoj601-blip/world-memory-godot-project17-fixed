class_name TradeUI
extends CanvasLayer
## Press R while looking at a villager. What they offer depends on their role and what the region thinks of you.

var player: Player
var mem: MemorySystem
var root: Control
var title: Label
var rows: VBoxContainer
var msg: Label
var villager: Animal


static func offers(role: int) -> Array:
	var list: Array = [
		{"give": {Items.BERRIES: 2}, "get": {Items.SAPLING: 3}, "rep": -1000.0},
		{"give": {Items.RAW_MEAT: 2}, "get": {Items.COOKED_MEAT: 1}, "rep": -1000.0},
		{"give": {Items.STICK: 4}, "get": {Items.COAL: 1}, "rep": -1000.0},
	]
	if role == 0:
		list.append({"give": {Items.APPLE: 2}, "get": {Items.SAPLING: 4}, "rep": -1000.0})
	elif role == 1:
		list.append({"give": {Items.COAL: 1}, "get": {Blocks.TORCH: 6}, "rep": -1000.0})
	list.append({"give": {Blocks.IRON_ORE: 1}, "get": {Items.IRON_INGOT: 1}, "rep": 8.0})
	list.append({"give": {Items.SAPLING: 3}, "get": {Items.MEMORY_SHARD: 1}, "rep": 8.0})
	list.append({"give": {Blocks.TORCH: 1, Items.IRON_INGOT: 2}, "get": {Blocks.LANTERN: 1}, "rep": 8.0})
	return list


func build(p: Player, m: MemorySystem) -> void:
	player = p
	mem = m
	layer = 9
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.visible = false
	add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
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
	vb.add_theme_constant_override("separation", 8)
	vb.custom_minimum_size = Vector2(560, 0)
	margin.add_child(vb)
	title = Label.new()
	title.add_theme_font_size_override("font_size", 22)
	vb.add_child(title)
	rows = VBoxContainer.new()
	rows.add_theme_constant_override("separation", 6)
	vb.add_child(rows)
	msg = Label.new()
	vb.add_child(msg)
	var close_btn := Button.new()
	close_btn.text = "Close (R or Esc)"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.pressed.connect(close)
	vb.add_child(close_btn)


func is_open() -> bool:
	return root.visible


func open(v: Animal) -> void:
	villager = v
	msg.text = ""
	root.visible = true
	player.ui_open = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	refresh()


func close() -> void:
	root.visible = false
	player.ui_open = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _text(items: Dictionary) -> String:
	var parts: Array = []
	for id in items:
		parts.append("%d %s" % [items[id], Items.name_of(id)])
	return ", ".join(parts)


func refresh() -> void:
	if villager == null or not is_instance_valid(villager):
		close()
		return
	var rk := mem.region_key(floori(player.position.x), floori(player.position.z))
	var score := mem.reputation_score(rk)
	title.text = "%s. They regard you as: %s" % [Animal.ROLE_NAMES[mini(villager.role, 3)], mem.reputation_name(score)]
	for c in rows.get_children():
		c.queue_free()
	for t in offers(villager.role):
		var row := HBoxContainer.new()
		var lbl := Label.new()
		lbl.custom_minimum_size = Vector2(380, 0)
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.text = "Give %s  ->  get %s" % [_text(t["give"]), _text(t["get"])]
		row.add_child(lbl)
		var btn := Button.new()
		btn.focus_mode = Control.FOCUS_NONE
		var trusted: bool = score >= float(t["rep"])
		var can := trusted
		if can:
			for id in t["give"]:
				if player.inv.count_of(id) < t["give"][id]:
					can = false
		btn.text = "Trade" if trusted else "Needs trust"
		btn.disabled = not can
		btn.pressed.connect(_on_trade.bind(t))
		row.add_child(btn)
		rows.add_child(row)


func _on_trade(t: Dictionary) -> void:
	for id in t["give"]:
		if player.inv.count_of(id) < t["give"][id]:
			msg.text = "You don't have enough."
			return
	for id in t["get"]:
		if not player.inv.can_add(id, t["get"][id]):
			msg.text = "Your inventory is full."
			return
	for id in t["give"]:
		player.inv.remove(id, t["give"][id])
	for id in t["get"]:
		player.inv.add(id, t["get"][id])
	var rk := mem.region_key(floori(player.position.x), floori(player.position.z))
	mem.rep_add(rk, "help", 0.5)
	msg.text = "A fair trade."
	refresh()

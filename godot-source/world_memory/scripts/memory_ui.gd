class_name MemoryUI
extends CanvasLayer
## Press M. Anywhere: a hint of how the region feels. Beside the Memory Core: full scores, history, lore and offerings.

var player: Player
var mem: MemorySystem
var root: Control
var title: Label
var mood_label: Label
var bars := {}            # key -> ProgressBar
var bars_box: VBoxContainer
var offer_box: VBoxContainer
var offer_btns := {}      # kind -> Button
var log_label: Label
var lore_label: Label
var msg_label: Label
var era_label: Label
var renew_btn: Button
var release_btn: Button
var _armed := false


func build(p: Player, m: MemorySystem) -> void:
	player = p
	mem = m
	layer = 7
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
	vb.custom_minimum_size = Vector2(540, 0)
	margin.add_child(vb)

	title = Label.new()
	title.add_theme_font_size_override("font_size", 22)
	vb.add_child(title)
	mood_label = Label.new()
	mood_label.add_theme_font_size_override("font_size", 16)
	vb.add_child(mood_label)

	era_label = Label.new()
	era_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(era_label)

	bars_box = VBoxContainer.new()
	vb.add_child(bars_box)
	for entry in [["nature", "Nature"], ["activity", "Activity"], ["destruction", "Destruction"], ["civ", "Civilization"], ["discovery", "Discovery"], ["stability", "Stability"]]:
		var row := HBoxContainer.new()
		var lbl := Label.new()
		lbl.text = entry[1]
		lbl.custom_minimum_size = Vector2(110, 0)
		row.add_child(lbl)
		var pb := ProgressBar.new()
		pb.max_value = 100.0
		pb.show_percentage = false
		pb.custom_minimum_size = Vector2(300, 18)
		row.add_child(pb)
		bars_box.add_child(row)
		bars[entry[0]] = pb

	offer_box = VBoxContainer.new()
	vb.add_child(offer_box)
	var ot := Label.new()
	ot.text = "Offerings"
	offer_box.add_child(ot)
	_offer(offer_box, "saplings", "Offer 5 saplings: Nature +20")
	_offer(offer_box, "crystal", "Offer 1 Memory Crystal: Destruction -40")
	_offer(offer_box, "shards", "Offer 3 Memory Shards: Destruction -30 (from corrupted beasts)")

	renew_btn = Button.new()
	renew_btn.text = "Renew the land (1 Memory Crystal): nearby regions heal, saplings take root"
	renew_btn.focus_mode = Control.FOCUS_NONE
	renew_btn.pressed.connect(func():
		msg_label.text = mem.renew()
		refresh())
	offer_box.add_child(renew_btn)
	release_btn = Button.new()
	release_btn.focus_mode = Control.FOCUS_NONE
	release_btn.pressed.connect(_on_release)
	offer_box.add_child(release_btn)

	msg_label = Label.new()
	vb.add_child(msg_label)
	var ht := Label.new()
	ht.text = "Memories of this region"
	vb.add_child(ht)
	log_label = Label.new()
	log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(log_label)
	lore_label = Label.new()
	lore_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(lore_label)

	var close_btn := Button.new()
	close_btn.text = "Close"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.pressed.connect(close)
	vb.add_child(close_btn)


func _offer(parent: Control, kind: String, text: String) -> void:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func():
		msg_label.text = mem.offer(kind)
		refresh())
	parent.add_child(b)
	offer_btns[kind] = b


func is_open() -> bool:
	return root.visible


func _on_release() -> void:
	if not _armed:
		_armed = true
		refresh()
		return
	_armed = false
	close()
	mem.trigger_ending()


func open() -> void:
	_armed = false
	if mem.near_core(player.position) and not mem.first_core_use:
		mem.first_core_use = true
		mem._add_discovery(10)
	msg_label.text = ""
	root.visible = true
	player.ui_open = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	refresh()


func close() -> void:
	root.visible = false
	player.ui_open = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func refresh() -> void:
	var p := player.position
	var rk := mem.region_key(floori(p.x), floori(p.z))
	var r := mem.peek_region(rk)
	var near := mem.near_core(p)
	title.text = "Memory Core" if near else "Memory"
	mood_label.text = "Region (%d, %d): %s   |   Reputation: %s" % [rk.x, rk.y, mem.mood_of(r), mem.reputation_name(mem.reputation_score(rk))]
	bars_box.visible = near or mem.era >= 2
	offer_box.visible = near
	era_label.text = "Era %d: %s\n%s" % [mem.era, MemorySystem.ERA_NAMES[mem.era], mem.next_era_hint()]
	renew_btn.visible = mem.era >= 4
	release_btn.visible = mem.era >= 4
	release_btn.text = "Press again to release the Memory. This brings the story to an ending." if _armed else "Release the Memory (ending)"
	lore_label.visible = true
	if near or mem.era >= 2:
		for k in ["nature", "activity", "destruction", "civ", "discovery"]:
			(bars[k] as ProgressBar).value = float(r[k])
		(bars["stability"] as ProgressBar).value = mem.stability(r)
		var inv := player.inv
		(offer_btns["saplings"] as Button).disabled = inv.count_of(Items.SAPLING) < 5
		(offer_btns["crystal"] as Button).disabled = inv.count_of(Blocks.CRYSTAL) < 1
		(offer_btns["shards"] as Button).disabled = inv.count_of(Items.MEMORY_SHARD) < 3
		renew_btn.disabled = inv.count_of(Blocks.CRYSTAL) < 1
		var lines: Array = []
		for e in mem.history:
			if e["r"] == rk:
				lines.append("Day %d: %s" % [e["day"], e["text"]])
		lines = lines.slice(maxi(0, lines.size() - 6))
		log_label.text = "\n".join(lines) if not lines.is_empty() else "Nothing remembered yet."
		lore_label.text = "\n\n".join(mem.unlocked_lore())
	else:
		log_label.text = "Stand beside a Memory Core to read the numbers, the history, and to make offerings.\nFor now, watch the land: thinning forests, quiet wildlife, and restless nights are all signs."
		lore_label.text = ""

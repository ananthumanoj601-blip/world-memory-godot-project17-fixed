class_name GuideUI
extends CanvasLayer
## V, the guide, explains how the game works. Talk to him (R) near the start, or press H anywhere.

const TOPICS := [
	["What is this game?", """WORLD MEMORY is a first-person sandbox survival game in an endless block world, the First Earth.

Like other sandbox games you explore, gather, craft, build and survive. What is different is that the world remembers. Every region keeps a record of what you do to it. Cut down a forest and the animals leave and the land withers. Plant trees, protect wildlife and build with care, and the land flourishes, villagers move in and the world rewards you.

At the center of it all is the Memory Core, a glowing crystal on a stone shrine near where you started. It is the key to the mystery: who built it, and why does this world remember things from thousands of years ago?

There is no timer and no fixed quest line. The goal shown at the top of your screen always tells you a sensible next step."""],
	["First steps", """1. Walk to a tree. Hold the left mouse button on the trunk until a log drops. Your hand works, but slowly.
2. Press E to open your inventory. Craft Planks from a log, then Sticks from planks.
3. Craft a Wooden Pickaxe (3 planks + 2 sticks). Craft an axe too: it chops wood much faster.
4. Mine stone (grey blocks). Craft a Stone Pickaxe (3 stone + 2 sticks).
5. Find coal (black-speckled stone) in caves or hillsides. Coal + stick makes 4 torches.
6. Before the first night, make a campfire (3 logs + 3 sticks) or place torches around you. Nights are dark and dangerous.

Everything you mine goes straight into your inventory. A message appears at the bottom, such as +1 Stone. If a block needs a better tool you will be told and nothing drops."""],
	["Controls", """WASD  move       Space  jump (swim up)       Shift  sprint
Mouse  look                F  fly on/off (Space up, Ctrl down)
Left click (hold)  mine a block or hit an animal
Right click  place a block, plant, use a campfire, eat apples and meat
G (hold)  eat the food in your hand
1-9 or mouse wheel  choose a hotbar slot
E  inventory and crafting       L  flashlight       V  change camera view
T  teleport menu                M  Memory panel     J  Journal     H  this guide
R  talk to a villager and trade, or pet the dog
F5  save       F6  creative mode       F9 twice  new world       Esc  free the mouse"""],
	["Survival", """HEALTH (hearts) and HUNGER (the orange bar) sit above your hotbar.
When hunger is above 15 you slowly heal. At zero hunger you starve. Sprinting and swimming burn hunger faster.

FOOD
- Apples drop from tree leaves. Hold G, or right-click, to eat.
- Berries grow on wild forest bushes. Eat them with G, or right-click on the air. Right-click a berry on grass or dirt to plant it: it grows into a bush in about a minute, so you can farm food.
- Meat comes from deer, rabbits, foxes and wolves. Hold raw meat and right-click a campfire to cook it. About 6 seconds later, right-click the campfire again to take it. Leave it too long and it burns to charcoal.
- Iron ore plus a coal in your bag can be smelted on a campfire in about 10 seconds.

NIGHT
Wolves hunt in forests, plains and snow. Corrupted beasts appear where the land is damaged. Torches, lanterns and campfires keep them away, and they cannot reach you if you stand high up. Falls of more than 3 blocks hurt, and you can drown."""],
	["Tools and crafting", """Open crafting with E. Recipes appear as a list, and you can click Craft whenever you have the items.

Tool tiers: wood, stone, iron.
- Stone and coal ore: any pickaxe.
- Iron ore, ancient brick and Memory Crystal: a stone pickaxe or better.
- Axes chop wood faster, shovels dig dirt, sand and snow faster.
- If you mine something without the right tool, nothing drops, and the game tells you what you need.

Torches stand on the ground or hang on walls (aim at the side of a block). Lanterns can stand or hang from a ceiling (aim at the underside of a block)."""],
	["The World Memory", """The land is split into regions, each remembering six things: Nature, Activity, Destruction, Civilization, Discovery and Stability.

Cutting logs, hunting and mining crystals raise Destruction. Planting, protecting and rebuilding raise Nature. Your region's mood runs from Thriving to Corrupted, and the world reacts: grass withers on damaged land, corrupted beasts walk at night, animals flee or trust you.

Regions also grade your reputation, from Resented to Revered.

Stand beside the Memory Core shrine and press M to see the numbers, read the world's history and make offerings: saplings, Memory Crystals and Memory Shards heal the land.

Press J for your Journal: discoveries, regions, creatures and history."""],
	["Settlements and events", """Build several homes, lamps and a few other blocks in a healthy, friendly region and a settlement may form. Villagers move in: gardeners plant trees, lamplighters set torches at night, and traders swap goods when you press R. Better trades need a good reputation.

Every few minutes the world may start an event: rain makes plants grow faster, storms and droughts follow unhealthy land, herds of deer pass through healthy land, animals leave damaged land, and at night an ancient structure may awaken and reward you if you reach it in time."""],
	["Underground", """The ground is full of caves, lakes and glowing mushrooms. Dark caves are very dark, so bring torches. Cave crawlers live in them and avoid light.

Deep crystals are Memory Crystals: mine them with a stone pickaxe or better.

Look for glowing crystals on a brick ring in the ground: a well. Spiral stairs lead down to a buried hall, a ruin with a Memory Crystal on a pedestal. Finding one rewards you with Memory Shards and part of the world's history."""],
	["Eras and endings", """Your progress is measured in four eras: Awakening, Settlement, Discovery and World Architect. They unlock from what you do: building, exploring and restoring the land.

In the final era you may release the Memory at the Core. The ending depends on how you treated the world: ruined, wild, a city, a wanderer's world, or a balance. You can keep playing afterwards."""],
	["Good habits", """- Always carry torches. Light is safety.
- Plant a sapling or two for every tree you cut.
- Keep an apple or berries in your hotbar.
- Save with F5 now and then (the game also autosaves).
- Look at the goal at the top of the screen when you are lost.
- If you are stuck in a hole, you can dig sideways, build steps with blocks, or teleport (T).
- Ask me again any time: press H."""],
]

var player: Player
var root: Control
var title: Label
var body: Label
var scroll: ScrollContainer


## A sensible next step for the HUD, based on what you have and have done.
static func next_goal(p: Player, m: MemorySystem) -> String:
	if p.creative:
		return "Creative mode: build anything. F6 returns to survival."
	var inv := p.inv
	var logs := inv.count_of(Blocks.LOG)
	var planks := inv.count_of(Blocks.PLANKS)
	var sticks := inv.count_of(Items.STICK)
	var has_pick := inv.count_of(Items.WOOD_PICK) + inv.count_of(Items.STONE_PICK) + inv.count_of(Items.IRON_PICK) > 0
	var has_stone_pick := inv.count_of(Items.STONE_PICK) + inv.count_of(Items.IRON_PICK) > 0
	var has_food := inv.count_of(Items.APPLE) + inv.count_of(Items.BERRIES) + inv.count_of(Items.COOKED_MEAT) + inv.count_of(Items.RAW_MEAT) > 0
	if m.stats["logs"] == 0 and logs + planks + sticks == 0 and not has_pick:
		return "Goal: walk up to a tree and hold the left mouse button on the trunk to collect logs."
	if not has_pick:
		if planks == 0:
			return "Goal: press E and craft Planks from your logs."
		if sticks == 0:
			return "Goal: in the E menu, craft Sticks from planks."
		return "Goal: craft a Wooden Pickaxe (3 planks + 2 sticks) in the E menu."
	if not has_stone_pick:
		if inv.count_of(Blocks.STONE) < 3:
			return "Goal: mine 3 stone (grey blocks) with your pickaxe."
		return "Goal: craft a Stone Pickaxe (3 stone + 2 sticks) in the E menu."
	if inv.count_of(Items.COAL) == 0 and inv.count_of(Blocks.TORCH) == 0:
		return "Goal: find coal (black-speckled stone) and craft torches. Nights are dark."
	if inv.count_of(Blocks.TORCH) == 0:
		return "Goal: craft torches (coal + stick) in the E menu, then place them with right-click."
	if p.hunger < 12.0 and has_food:
		return "Goal: you are hungry. Hold G to eat."
	if p.hunger < 14.0:
		return "Goal: find food: apples from leaves, berries on forest bushes, or hunt and cook meat on a campfire."
	if not m.found_shrine:
		return "Goal: find the stone shrine with the glowing crystal (the Memory Core) near where you started."
	if m.era == 1:
		return "Goal: build a small home from planks and torches. Civilization grows when you build."
	if m.era == 2:
		return "Goal: explore, find landmarks, and press M beside the Memory Core to read the world."
	if m.era == 3:
		return "Goal: explore underground: look for a glowing brick well leading to a buried hall."
	return "Goal: restore the land, then press M at the Memory Core when you feel ready."


func build(p: Player) -> void:
	player = p
	layer = 10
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
		margin.add_theme_constant_override("margin_" + side, 16)
	panel.add_child(margin)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	margin.add_child(vb)
	title = Label.new()
	title.text = "V, your guide"
	title.add_theme_font_size_override("font_size", 24)
	vb.add_child(title)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	vb.add_child(hb)
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(230, 0)
	hb.add_child(left)
	for i in TOPICS.size():
		var b := Button.new()
		b.text = TOPICS[i][0]
		b.focus_mode = Control.FOCUS_NONE
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(_show.bind(i))
		left.add_child(b)
	scroll = ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(560, 420)
	hb.add_child(scroll)
	body = Label.new()
	body.custom_minimum_size = Vector2(540, 0)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	scroll.add_child(body)
	var close_btn := Button.new()
	close_btn.text = "Close (H or Esc)"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.pressed.connect(close)
	vb.add_child(close_btn)
	_show(0)


func _show(i: int) -> void:
	body.text = TOPICS[i][1]
	scroll.scroll_vertical = 0


func is_open() -> bool:
	return root.visible


func open() -> void:
	root.visible = true
	player.ui_open = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close() -> void:
	root.visible = false
	player.ui_open = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

# WORLD MEMORY (Godot 4.3+)

All systems below are implemented: world, survival, animals, World Memory, landmarks, eras and endings.

Open the folder in Godot 4.3 or newer (Project Manager -> Import -> project.godot), let it
finish the first import, then press F5. Open it in the editor once before running from the
command line, so Godot can register the class_name scripts.

## Web export
- Open the project with Godot 4.7.2 or newer and install its matching export templates.
- Select the "Web" preset and export to `web/index.html`, or create a `web` folder and run `godot --headless --export-release "Web" web/index.html` from this folder.
- Serve the `web` directory over HTTP (not `file://`). GitHub Pages deployment is automated on pushes to `main` and the HTML-export branch.

## Controls
WASD move, Space jump, Shift sprint, F fly (Space up / Ctrl down), L flashlight,
1-9, 0, -, = or scroll to pick an item (torch, campfire and lantern are slots 9-11),
LMB break, RMB place, F5 save, F9 new world, Esc frees the mouse (click to recapture).

## Layout
- scripts/blocks.gd       block ids, names, colors, world constants
- scripts/terrain_gen.gd  continents, mountains, biomes, caves, trees, deep crystals, Memory Core shrine
- scripts/mesher.gd       face-culled section meshes, cave darkening, grass sides
- scripts/voxel_world.gd  threaded chunk streaming, block get/set, raycast, edits, region memory counters
- scripts/player.gd       first-person movement, voxel collision, break/place, hotbar
- scripts/hud.gd, main.gd UI, day/night, fog, shadows, save/load

## Tuning
- VoxelWorld.view_radius (chunks, default 8). Lower it if FPS is poor.
- TerrainGen.height_at / biome_at: mountain height, ocean depth, biome thresholds.
- TerrainGen._is_cave: tunnel thickness (0.075) and cavern threshold (0.55).
- Main.DAY_LENGTH (seconds per day) and Main.DAY_FRAC (share of the day that is daylight).
- Player.REACH: how far you can break/place (4.5 blocks).
- Light blocks: VoxelWorld.LIGHT_DEFS (color, range, energy, flicker).

## Survival (Stage 3)
- Mining drops items into your inventory (E). Stone needs a pickaxe, iron ore a stone pickaxe, Memory Crystal an iron pickaxe.
- Crafting is a list in the E screen: planks, sticks, torches (coal + stick), campfire, tools, iron ingots (ore + coal near a campfire), lantern.
- Food: apples drop from leaves, wild berry bushes grow in forests. Right-click berries on grass/dirt to plant a sprout; it becomes a bush in about a minute.
  Eat with G (any food) or right-click (apples). Hunger drains faster when sprinting; at zero you take starvation damage; above 15 you heal.
- Fall damage and drowning are on. F6 toggles creative (unlimited blocks, instant mining, flying with F).
- Items: scripts/items.gd. Recipes: scripts/recipes.gd. Hunger/health numbers: Player._vitals.

## Animals and visuals (Stage 3b)
- Animals: deer, rabbits and foxes (scripts/animal.gd, animal_manager.gd). They spawn as chunks load, flee from you, and foxes hunt rabbits.
  Hit them with LMB (tools do more damage). Meat drops; eat it raw (3 hunger) or cook it near a campfire in the craft list (8 hunger).
- Blocks use a procedural 16x16 pixel-art atlas (scripts/atlas.gd) with per-vertex ambient occlusion, random top-face rotation and slight tint variation.
- Ambient light follows where you stand: open sky, tree canopy, or cave, so torches matter. Taller oaks and spruce forests in snow.

## Flying, teleporting, lights (Stage 3c)
- F toggles flying in any mode (Space up, Ctrl down). T opens the teleport menu: spawn, Memory Core shrine, home, back, any X/Z.
- Torches: aim at the top of a block for a standing torch, at the side of a block for a wall torch.
- Lanterns: aim at the underside of a block (or the side of a block with a roof above) to hang one; aim at the top to stand it.
- Day is 25 minutes long (about 16 min day, 9 min night): Main.DAY_LENGTH and Main.DAY_FRAC.

## World Memory (Stage 4)
- Every 64x64 region tracks Nature, Activity, Destruction, Civilization, Discovery and a derived Stability (scripts/memory_system.gd).
  Cutting logs and killing animals raise Destruction; planting saplings and berries raises Nature; building raises Civilization.
- Regions recover slowly on their own. Healthy forests seed saplings near you, and saplings grow into oaks (80-140 s).
- Animal spawns scale with a region's health. Low stability (Corrupted) tints the sky purple and spawns corrupted beasts at night; they flee from light.
  Their Memory Shards can be offered at the Core.
- M opens the memory panel. Beside the Memory Core (the shrine) it shows the numbers, history, lore fragments and offerings.
- Tunables: MemorySystem.tick/_slow_tick rates, stability(), CIV_BLOCKS, LORE.

## World upgrade (Stage 5a)
- Rivers wind across the land (domain-warped noise), widen, and fade out in the mountains; lakes fill low basins. Banks are sandy.
- Mountain ranges: tall sharp peaks only inside large range masks, with terraced cliffs. See TerrainGen.height_at.
- Landmarks (one per 160x160 cell, ~72% of cells): Giant Tree, Ancient Tower (spiral stairs, beacon), Ruined Bridge, Crystal Spire.
  Finding one gives discovery points. T -> "Nearest landmark" teleports to the nearest one beyond 25 blocks.
- Flowers and tall grass decorate plains and forests (walk-through, not targetable). Water is animated (scripts/voxel_world.gd WATER_SHADER).
- NOTE: terrain changed, so old saves get different ground under their edits. Press F9 for a fresh world.

## Player character (Stage 5b)
- V cycles first person, third person behind, and third person in front. The camera pulls in when walls are in the way.
- In first person you see your right arm and the item in your hand; the arm swings when you mine, hit or place.
- In third person you see a blocky character that walks, swings its arms and holds your item. Lights (torch, lantern, flashlight) follow where you look.
- Your character's shadow is visible on the ground even in first person. Colors are the SKIN / SHIRT / PANTS constants in scripts/player.gd.

## Eras and endings (Stage 6)
- Four eras, unlocked by what you do rather than what you hold: Awakening, Settlement (civilization 20 across the land),
  Discovery (40 discovery points and read the Memory Core), World Architect (75 discovery points and 2 offerings).
  Perks: Era 2 shows region scores anywhere, Era 3 adds Memory Sight (compass to the nearest undiscovered landmark), Era 4 adds Renewal and the Release ritual.
- Release the Memory (M beside the Core, Era 4) ends the story. Five endings depend on your world's history:
  Echoes of Ash, The Quiet Green, The First City, The Wanderer's Memory, The Keeper's Balance. You can keep exploring afterwards.
- Echo Hunter (Era 3+, dark nights, damaged land): patrols where you spend the most time, chases you, and resists tool types it has felt before.
- Tunables: MemorySystem._update_era, compute_ending, _spawn_echo; Animal._ai_echo.

## Known limits
- These scripts were written without being run in Godot by their author. The project owner has launched them (screenshots and video), but it has not been stress-tested.

## Testing tools and a test plan
- F3 shows a debug overlay: chunks loaded, generation and meshing jobs in flight, queues, animals, lights, and a hash of the chunk you stand in.
- F7 starts a stress test: random teleports up to 4000 blocks away every couple of seconds, recording how long the terrain takes to become playable (last, average, worst).
- Terrain generation is thread-isolated: each worker job builds its own TerrainGen, so no noise object is ever shared between threads.
- Determinism test: start two new worlds with the same seed (edit `seed_value` in main.gd temporarily) and compare the F3 "generated-terrain hash" for the same chunk. Hashes ignore player edits.
- Concurrency test: change `VoxelWorld.max_gen` (default cores-2, between 2 and 6) to 2, 4 and 6 and repeat the F7 test; look in Godot's debugger for errors.
- High-speed test: fly (F) at full speed across the map and along chunk edges; the screen says "Loading terrain ahead..." when you hit terrain that has not loaded yet.
- Lights: at most 80 placed torches/campfires/lanterns cast light at once (VoxelWorld.MAX_LIGHTS). The flashlight casts shadows; set `flashlight.shadow_enabled = false` in player.gd if FPS suffers.
- Saves record a terrain version; older saves warn that builds may sit on different ground.
- Saving writes a temporary file, verifies it, keeps the previous save as world_memory.save.bak, then swaps. Autosave runs every 3 minutes. F9 needs two presses.
- Only player and growth changes are saved as edits. Flowing water is re-simulated after loading (holes at or below sea level are re-checked when their chunk loads).
- Loaded saves are sanitized: malformed edits, inventory arrays, growth timers and memory regions are dropped rather than crashing. A failed save swap restores the verified new file, or else the backup.
- The Echo Hunter's route memory is bounded (about 300 cells; old cells fade).
- Natural growth (trees, sprouts) is saved with edits on purpose, so grown forests persist. A tree is roughly 70 entries, so hours of play stay small.
- Save loading also checks block ids against the real block list, clears malformed inventory slots (unknown item, bad count, tool stacks over 1), and clamps era, days, offerings and discovery.
- Saving never copies a damaged save over a good backup, checks each copy/remove/rename, and reports failure if no safe path exists.

## Journal, reputation, transformation (Stage 7)
- J opens the Journal: era, discoveries (with lore per landmark type), regions with mood and reputation, creatures seen, world history, memories.
- Region reputation (Revered, Welcomed, Unknown, Wary, Resented) comes from helping (planting, regrowing, offerings, putting beasts to rest) versus harming (cutting logs, hunting).
  Animals flee at half the distance in regions that love you and 1.5x where you are resented (MemorySystem.fear_factor).
- Regions visibly change: damaged land (low Nature or high Destruction) loses grass and canopy leaves; healed land spreads grass again (MemorySystem._transform).
- You flash red when hurt. Your own character model no longer blocks the flashlight (it sits on render layer 2, excluded from the flashlight).
- Save validation also range-checks: position and home must be finite and within 500,000 blocks; health and hunger are clamped to 0-20 (a saved health of 0 means you wake with full health);
  growth timers cannot be negative or far in the future; region scores are clamped to 0-100 and non-finite regions are discarded.

## Settlements and villagers (Stage 8)
- Place homes and other civilization blocks (planks, bricks, stone, logs, torches, campfires, lanterns). When a region has 8+ such blocks, Civilization 12+, Stability 50+ and reputation Welcomed-ish (5+),
  a settlement forms at the average position of what you built. Villagers (1-4, more with more civilization) live there. They leave if the land falls below Stability 30 or Destruction 70.
- Villagers are invulnerable and cannot be attacked. They wander near home, face you, and flee corrupted beasts. Gardeners plant saplings, lamplighters set torches at night (torches also keep beasts away).
  Press R while looking at one to trade; better trades need reputation Welcomed (8+).
- The Journal lists settlements. Region records are only created when something real happens there: reading or sampling a region no longer creates one (MemorySystem.peek_region).
- Saved landmark, species, visited and settlement data are validated, and the Journal checks each entry before drawing it.

## World events (Stage 9)
- Every 100-170 seconds the game may start an event, weighted by the state of the land you are in (scripts/world_events.gd):
  Rain (plants grow 2x faster), Thunderstorm (unstable land; lightning flashes), Drought (plants grow slowly, grass withers on weaker land, regrowth pauses),
  Migration (a herd of deer arrives on healthy land), Exodus (animals leave damaged land for a while), Ancient Awakening (at night near a landmark: reach it within 100 s for discovery points and a Memory Shard).
- Weather changes the sky, fog and light; rain falls around you and stops under roofs and in caves. Events appear in the info panel and the Journal history.
- Population limits are per class (AnimalManager): up to 60 wild animals, 16 villagers across all settlements, and 6 hostile creatures. AnimalManager.spawn_one enforces them for every spawner.
- Loaded history is capped at the latest 80 entries, with text limited to 200 characters and bounded day and region numbers.

## Guide, fixes and the underground (Stage 10)
- V, the guide (look at him near the start and press R, or press H anywhere): explains the game in ten topics. A "Goal:" line at the top of the screen suggests the next step (scripts/guide_ui.gd, GuideUI.next_goal). His dog is a companion.
- Animals no longer get trapped in rivers: they steer around water and cliffs, hop out of water, and turn away when stuck or when a wall is too tall.
- Wolves hunt at night in forests, plains and snow; cave crawlers live in dark caves. All hostile creatures need you to be at roughly their height (they cannot reach you if you are high above).
- Flashlight: your body casts no shadow in first person, and the flashlight sits in front of your eye, so nothing blocks it. In third person the flashlight casts no shadows.
- Mining shows "+1 Stone" and tells you when a block needs a better tool. Memory Crystal now needs a stone pickaxe.
- Berries: eat with G or right-click (not on soil); right-click soil to plant. Held items are modelled from rounder, more detailed shapes.
- Cooking is real: right-click a campfire with raw meat (or iron ore plus a coal in your bag), wait, then right-click again before it burns.
- Water has moving normal-mapped ripples, reflections and see-through refraction. Swimming up is faster and a jump near the bank kicks you out onto it.
- Underground: caverns with lakes, glow mushrooms, crystal stalagmites, and buried halls reached through glowing brick wells (found via Memory Sight in Era 3 or by spotting the crystals at night).

## First-person fixes, fish and turtles (Stage 11)
- In first person your body model is hidden completely (before, its eyes and head showed up inside the camera and a second pair of hands appeared). Only a slim arm with a fist is drawn.
- Items are gripped by the fist: tools by the handle with the head leaning forward, torches by the stick, lanterns by the ring, small things resting on top of the fist.
- Swinging has a small wind-up and a strike; eating raises the item to your mouth with little bites.
- Fish and turtles swim in water bodies near you (up to 14 fish and 4 turtles). Right-click one to scoop it up (it becomes an inventory item), then right-click water anywhere to release it. Hitting them with left-click kills them and gives raw meat.

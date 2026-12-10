extends SceneTree
## Renders each nature model (Stylized Nature MegaKit by Quaternius, CC0) into transparent pictures
## for Dragonbound, in the same toon look as the 3D beasts:
##   "iso"  - from the island map's angle (orthographic, 30 degrees down, turned 45 degrees),
##            rendered at 2x so it stays sharp on phones (the game draws it at half size);
##   "side" - a low front view for the battle background.
## Writes PNGs to ../../godot/art/nature/ and the sizes and foot points to ../../godot/data/nature.json.
## Run (not headless, it needs a real renderer):
##   godot --path tools/nature_bake --import          (once, after copying the kit's glTF files into assets/)
##   godot --path tools/nature_bake -s bake.gd
##   godot --path tools/nature_bake -s bake.gd -- --only npc/   (only the names starting with npc/, the
##            other entries of nature.json are kept as they are)

const OUT_DIR := "../../godot/art/nature/"
const OUT_JSON := "../../godot/data/nature.json"
const ISO_SCALE := 2.0  # iso pictures are rendered at twice the size the map shows them

# name: [kind, iso height in map pixels, side height in pixels, widest iso width in map pixels].
# "Model@deg" renders assets/Model.gltf turned by deg degrees (the same tree seen from another side).
const LIST := {
	# oaks from the Cenji LowPoly Nature Forest pack (assets/cenji/*.glb), three sizes, two sides each
	"cenji/TREE_01_OakLarge@0": ["tree", 140, 340, 170], "cenji/TREE_01_OakLarge@150": ["tree", 140, 340, 170],
	"cenji/TREE_02_OakMedium@0": ["tree", 112, 280, 150], "cenji/TREE_02_OakMedium@150": ["tree", 112, 280, 150],
	"cenji/TREE_03_OakSmall@0": ["tree", 80, 200, 120], "cenji/TREE_03_OakSmall@150": ["tree", 80, 200, 120],
	# the big white tree in the town (owner's pick): the pack's ancient tree with white leaves
	# (white_tree.py), much bigger than the oaks; kind "whitetree", so it is not used as an ordinary tree
	"cenji/HERO_01_AncientTree_White@0": ["whitetree", 210, 400, 260],
	# the tall grass (wild beasts): a chunky low-poly clump in the oaks' greens with rounded tips arching
	# outward (grass_build.py; owner's pick, it replaced the pack's fine medium grass), three sides
	"cenji/GrassClump_Arch@0": ["tallgrass", 24, 70, 40], "cenji/GrassClump_Arch@120": ["tallgrass", 24, 70, 40],
	"cenji/GrassClump_Arch@240": ["tallgrass", 24, 70, 40],
	# the wooden (unlocked) chests: the "Gold chest" of the owner's Chest folder (a wooden chest with
	# brass bands), front toward the viewer; converted from FBX to assets/chest/*.glb in Blender
	"chest/GoldChest@0": ["chest", 30, 80, 48],
	# the locked chests: the "Stone chest" (dark stone, glowing teal trim), front toward the viewer
	"chest/StoneChest@0": ["chest_locked", 48, 110, 70],
	# the shrines: the Cenji pack's large mossy stone arch over its campfire ring (owner's choice),
	# put together in Blender (assets/shrine/Shrine.glb), the arch's opening toward the viewer
	"shrine/Shrine@45": ["shrine", 96, 170, 110],
	# the same turned 45 degrees more, its opening toward +x (map x), the arch parallel to a wall along y (the town shrine, world.json "turn": 45)
	"shrine/Shrine@90": ["shrine", 96, 170, 110],
}
## Chests whose lid opens (owner: "make the animation of the opening ... leave it there opened"):
## picture name -> the lid's bone. Each gets "open" frames (map view) with the lid turned back by
## LID_ANGLES degrees, at the same scale as the closed picture.
const LIDS := {"chest/GoldChest@0": "Chest roof", "chest/StoneChest@0": "Chest Roff"}
const LID_ANGLES := [25, 50, 78, 105]
## Pieces baked at a fixed scale (map pixels per metre) instead of to a height, map view only:
## name -> [kind, pixels per metre, turns]. Road pieces also record which sides they reach ("links").
const TILE_M := 4.0  # the Cenji path pieces are made for a 4 m grid: one piece per map tile
const MAP_PPM := 45.2548 / TILE_M  # map pixels per metre: a tile's side (4 m) is (32, 16) px on screen
const SMALL_PPM := 24.0  # flowers, plants and mushrooms: bigger than true scale, so they read next to the hero
const WOOD_PPM := 13.0  # stumps, roots and logs: close to the tile scale (a 3 m log fills about one tile)
const PATH_PPM := 15.0  # stones along the roads: a little bigger than the road's own scale
const R4 := [0, 90, 180, 270]
const R2 := [0, 180]
const R2B := [0, 90]
const FARM_PPM := 26.0  # the farm: wheat about waist high on a villager, the scarecrow a head taller
const ROOM_PPM := 16.0  # room furniture: a chair about 20 px tall, a table about 30 px with what stands on it
const TAVERN_PPM := 20.0  # the tavern pieces: the fireplace about one tile wide, the chimney up to the wall top
const BIRD_PPM := 13.0  # the ambient sparrow (about 1 m long as modelled): a dozen pixels long on the map
const BUTTERFLY_PPM := 14.0  # the ambient butterfly (about 1 m across as modelled)
const METEOR_PPM := 20.0  # the meteor's crater (3.4 m) about a tile wide
const EGG_PPM := 26.0  # an egg (0.85 m) about 22 px tall, under half the hero's height
const FLAT := {
	# the story's meteor and its three eggs (meteor_build.py; world.gd _add_meteor)
	"meteor/MeteorClosed": ["meteor", METEOR_PPM, [0]],
	"meteor/MeteorOpen": ["meteor", METEOR_PPM, [0]],
	"meteor/EggFire": ["egg", EGG_PPM, [0]],
	"meteor/EggDark": ["egg", EGG_PPM, [0]],
	"meteor/EggWind": ["egg", EGG_PPM, [0]],
	# ambient life (ambient_build.py, world: ambient.gd)
	"ambient/AmbientBird_perch": ["bird", BIRD_PPM, R4],
	"ambient/AmbientBird_peck": ["bird", BIRD_PPM, R4],
	"ambient/AmbientBird_flyA": ["bird", BIRD_PPM, R4],
	"ambient/AmbientBird_flyB": ["bird", BIRD_PPM, R4],
	"ambient/AmbientBird_flyC": ["bird", BIRD_PPM, R4],
	"ambient/AmbientButterfly_A": ["butterfly", BUTTERFLY_PPM, R4],
	"ambient/AmbientButterfly_B": ["butterfly", BUTTERFLY_PPM, R4],
	"ambient/AmbientButterfly_C": ["butterfly", BUTTERFLY_PPM, R4],
	# the farm in the north-west meadow (farm_build.py): crops in the fields, hay and a scarecrow
	"farm/FarmWheat": ["crop", FARM_PPM, [0, 120, 240]],
	"farm/FarmCabbage": ["crop", FARM_PPM, [0, 120, 240]],
	"farm/FarmPumpkin": ["crop", FARM_PPM, [0, 120, 240]],
	"farm/FarmHayRound": ["townprop", FARM_PPM, R4],
	"farm/FarmHayStack": ["townprop", FARM_PPM, R4],
	"farm/FarmScarecrow": ["townprop", FARM_PPM, R4],
	# props in the town's streets (VISUAL_IDEAS.md 5): our own (town_props_build.py), Cenji, the village kit and
	# KayKit; each at its own scale, chosen so they stand right next to the villagers
	"town/MarketStall": ["townprop", 22.9, R4],
	"town/Anvil": ["townprop", 20.1, R4],
	"town/WashingLine": ["townprop", 22.9, R4],
	"town/FlowerBox": ["townprop", 18.7, R4],
	"cenji/PROP_12_LanternPost": ["townprop", 27.8, R4],
	"cenji/PROP_10_WoodenBench": ["townprop", 13.2, R4],
	"cenji/PROP_03_Signpost": ["townprop", 26.1, R4],
	"cenji/PROP_04_DirectionSign": ["townprop", 26.0, R4],
	"cenji/PROP_05_FenceStraight": ["townprop", 11.0, R4],
	"village/Prop_WoodenFence_Single": ["townprop", 17.4, R4],
	"village/Prop_MetalFence_Ornament": ["townprop", 13.7, R4],
	"village/Prop_Wagon": ["townprop", 14.6, R4],
	"village/Prop_Crate": ["townprop", 13.1, R4],
	"town/Town_barrel_large": ["townprop", 9.3, R4],
	"town/Town_crates_stacked": ["townprop", 10.6, R4],
	"town/Town_keg_decorated": ["townprop", 7.0, R4],
	"town/Town_sword_shield": ["townprop", 12.7, R4],
	"town/Town_box_stacked": ["townprop", 5.6, R4],
	"village/Prop_Vine1": ["townprop", 20.9, R4],
	"cenji/PATH_01_Straight": ["road", MAP_PPM, R4], "cenji/PATH_02_Curve": ["road", MAP_PPM, R4],
	"cenji/PATH_03_TJunction": ["road", MAP_PPM, R4], "cenji/PATH_04_Crossroad": ["road", MAP_PPM, R4],
	"cenji/PATH_05_End": ["road", MAP_PPM, R4],
	"cenji/GROUND_02_MudPatch": ["mud", MAP_PPM, R4], "cenji/GROUND_03_GravelPatch": ["gravel", MAP_PPM, R4],
	"cenji/GROUND_04_ForestFloor": ["forestfloor", MAP_PPM, R4],
	# decorations (owner: "take some of these and decorate the place")
	"cenji/FLOWER_01_WhiteCluster": ["flower", SMALL_PPM, R2], "cenji/FLOWER_02_YellowCluster": ["flower", SMALL_PPM, R2],
	"cenji/FLOWER_03_PurpleSpikes": ["flower", SMALL_PPM, R2], "cenji/FLOWER_04_BlueBells": ["flower", SMALL_PPM, R2],
	"cenji/FLOWER_05_RedWildflower": ["flower", SMALL_PPM, R2], "cenji/FLOWER_06_TinyWildflowers": ["flower", SMALL_PPM, R2],
	"cenji/FLOWER_08_MixedFlowers": ["flower", SMALL_PPM, R2],
	"cenji/PLANT_12_CloverCover": ["meadow", SMALL_PPM, R2], "cenji/PLANT_07_FernSmall": ["meadow", SMALL_PPM, R2],
	"cenji/PLANT_08_FernLarge": ["forestplant", SMALL_PPM, R2], "cenji/PLANT_09_WoodlandPlant": ["forestplant", SMALL_PPM, R2],
	"cenji/PLANT_10_BroadleafPlant": ["forestplant", SMALL_PPM, R2],
	"cenji/MUSH_01_RedSmall": ["mushroom", SMALL_PPM, R2], "cenji/MUSH_02_BrownSmall": ["mushroom", SMALL_PPM, R2],
	"cenji/MUSH_05_WideCap": ["mushroom", SMALL_PPM, R2], "cenji/MUSH_06_Cluster": ["mushroom", SMALL_PPM, R2],
	"cenji/MUSH_07_ForestCluster": ["mushroom", SMALL_PPM, R2],
	"cenji/TREE_14_Stump": ["stump", WOOD_PPM, R2], "cenji/TREE_15_StumpBroken": ["stump", WOOD_PPM, R2],
	"cenji/TREE_19_RootCluster": ["stump", WOOD_PPM, R2],
	"cenji/TREE_16_FallenLog": ["log", WOOD_PPM, [0, 90]], "cenji/TREE_17_FallenLogMossy": ["log", WOOD_PPM, [0, 90]],
	# rocks and pebbles along the roads (owner's picture: a dirt path lined with grey stones)
	"cenji/ROCK_01_Small": ["pathrock", PATH_PPM, R2], "cenji/ROCK_02_Medium": ["pathrock", PATH_PPM, R2],
	"cenji/ROCK_07_ClusterSmall": ["pathrock", PATH_PPM, R2], "cenji/DETAIL_06_Pebbles": ["pebbles", PATH_PPM, R2],
	# tall rock groups around the shrines (owner's picture)
	"cenji/ROCK_09_CliffSmall": ["shrinerock", 11.0, [0, 90, 180, 270]], "cenji/ROCK_10_CliffMedium": ["shrinerock", 9.0, [0, 90, 180, 270]],
	# mountains and foothills around the island (owner: no sea, "add grass and mountain rocks"): the big
	# cliffs at 2.5 times the map's scale (the large cliff about 290 px wide and 185 px tall), the boulders
	# and rock clusters at 1.5 times
	"cenji/ROCK_11_CliffLarge": ["mountain", MAP_PPM * 2.5, R4], "cenji/ROCK_12_CliffCorner": ["mountain", MAP_PPM * 2.5, R4],
	"cenji/ROCK_08_ClusterLarge": ["foothill", MAP_PPM * 1.5, R4], "cenji/ROCK_04_BoulderTall": ["foothill", MAP_PPM * 1.5, R4],
	"cenji/ROCK_03_BoulderLarge": ["foothill", MAP_PPM * 1.5, R4], "cenji/ROCK_06_BoulderMossy": ["foothill", MAP_PPM * 1.5, R4],
	# the stone staircase up to a raised level: the KayKit Dungeon Pack's "stairs" (CC0), fitted in Blender
	# to one map tile and one level (assets/kaykit/Stairs.glb climbs toward -x at turn 0)
	"kaykit/Stairs": ["stairs", MAP_PPM, R4],
	# the waterfall on the lake's north shore (owner's pick from the Cenji pack): twice the map's scale,
	# about 12 m (three tiles) wide and 10 m tall, so it reads next to the oaks
	"cenji/HERO_06_MultiWaterfall": ["waterfall", MAP_PPM * 2.0, R4],
	# the castle and the town walls from the Kenney Castle Kit (CC0), put together in Blender by
	# castle_build.py (grey stone, blue roofs; 1 kit cell = 1 map tile, heights x 1.3)
	"kenney/Castle": ["castle", MAP_PPM, [0]],  # the whole castle, centred on its 9 x 7 tile footprint
	"kenney/TownWall": ["townwall", MAP_PPM, R4],  # one wall tile, battlements on its outer side ("out")
	"kenney/TownCorner": ["towncorner", MAP_PPM, [0]],  # a round tower at a corner of the town wall
	"kenney/TownGateTower": ["towngate", MAP_PPM, [0]],  # the towers on both sides of a town gate
	# the town's houses from the Medieval Village MegaKit (Quaternius, CC0), put together in Blender by
	# houses_build.py: design_roofcolour, centred on the house's footprint, door toward +y
	"village/TwoStorey_red": ["house", MAP_PPM, [0]], "village/TwoStorey_purple": ["house", MAP_PPM, [0]],
	"village/Cottage_green": ["house", MAP_PPM, [0]], "village/Cottage_brown": ["house", MAP_PPM, [0]],
	"village/Stonehouse_blue": ["house", MAP_PPM, [0]], "village/Stonehouse_brown": ["house", MAP_PPM, [0]],
	"village/Timber_purple": ["house", MAP_PPM, [0]], "village/Timber_red": ["house", MAP_PPM, [0]],
	"village/Shop_red": ["house", MAP_PPM, [0]], "village/Forge_slate": ["house", MAP_PPM, [0]],
	# the town well (owner's pick of three): the castle kit's round stone base, the village kit's posts,
	# log and tiled roof, a KayKit barrel as the bucket; put together by well_build.py
	"well/WellTiled": ["well", MAP_PPM, [0]],
	# furniture for the rooms (owner: "decorate the place with this pack", the KayKit Dungeon Pack, CC0;
	# picked from a sheet): assets/kaykit/room/, the pack's glTF files and its one shared picture.
	# Baked at ROOM_PPM (so a table is about as tall as the drawn ones were) from two turns; the
	# stairs from four, each recording the tile direction it climbs ("climb").
	"kaykit/room/stairs_wood_decorated": ["roomstairs", ROOM_PPM, R4],
	"kaykit/room/bed_frame": ["room", ROOM_PPM, R2B], "kaykit/room/table_medium_tablecloth_decorated_B": ["room", ROOM_PPM, R2B],
	"kaykit/room/table_small_decorated_A": ["room", ROOM_PPM, R2B], "kaykit/room/chair": ["room", ROOM_PPM, R4],
	"kaykit/room/stool": ["room", ROOM_PPM, R2B], "kaykit/room/barrel_large": ["room", ROOM_PPM, R2B],
	"kaykit/room/barrel_small_stack": ["room", ROOM_PPM, R2B], "kaykit/room/keg_decorated": ["room", ROOM_PPM, R2B],
	"kaykit/room/crates_stacked": ["room", ROOM_PPM, R2B], "kaykit/room/trunk_medium_A": ["room", ROOM_PPM, R2B],
	"kaykit/room/candle_triple": ["room", ROOM_PPM, R2B], "kaykit/room/plate_food_A": ["room", ROOM_PPM, R2B],
	"kaykit/room/bottle_A_labeled_green": ["room", ROOM_PPM, R2B],
	# hung on the back walls: turn 0 faces tile +y (the wall along row 0), 90 faces +x (column 0)
	"kaykit/room/shelves_stocked": ["roomwall", ROOM_PPM, R2B], "kaykit/room/shelf_small_candles": ["roomwall", ROOM_PPM, R2B],
	"kaykit/room/banner_patternA_red": ["roomwall", ROOM_PPM, R2B],
	# the windows on the back walls (room_windows.py): the village kit's frames, the houses' own windows
	"village/room/WindowRound": ["roomwall", ROOM_PPM, R2B], "village/room/WindowFlat": ["roomwall", ROOM_PPM, R2B],
	# the tavern pack (soiTavern_fbx, owner's pick from a sheet): the stone fireplace with its chimney and the
	# cupboard in place of the bookshelf, warmed and fitted by tavern_build.py (assets/tavern/). The pack is
	# in true metres, smaller than the KayKit pieces, so it is baked a little bigger (TAVERN_PPM).
	"tavern/Fireplace": ["roomtall", TAVERN_PPM, R2B], "tavern/Cupboard": ["roomtall", TAVERN_PPM, R2B],
}

# The villagers (npc_build.py: the Modular Character Outfits pack with chibi heads), each as three still
# poses from four turns, map view only: "npc/<id>_<frame>@<deg>". Turn 0 faces tile +y, 90 +x, 180 -y,
# 270 -x. NPC_PPM makes a grown-up (1.2 m) about 50 px tall, like the hero (36 looked a little small).
const NPC_PPM := 41.0
const NPCS := ["elder", "healer", "shop", "kira", "pip", "smith", "brann", "selene", "morwen", "mira",
	"bryn", "fen", "guard1", "guard2", "tam", "lia", "hob"]
const NPC_FRAMES := ["stand", "stepA", "stepB"]

var out := {}


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + OUT_DIR))
	_bake_all()


func _bake_all() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var only := ""
	if args.has("--only"):
		only = args[args.find("--only") + 1]
		var old := FileAccess.open("res://" + OUT_JSON, FileAccess.READ)
		if old:
			out = JSON.parse_string(old.get_as_text())
			for n in out:  # JSON gives floats back: keep the sizes and tile directions whole numbers
				_whole(out[n])
	for name in LIST:
		if only != "" and not name.begins_with(only):
			continue
		var spec: Array = LIST[name]
		var entry := {"kind": spec[0]}
		entry["iso"] = await _bake(name, true, float(spec[1]) * ISO_SCALE, float(spec[3]) * ISO_SCALE)
		entry["iso"]["scale"] = 1.0 / ISO_SCALE
		entry["side"] = await _bake(name, false, float(spec[2]), float(spec[2]) * 3.0)
		entry["side"]["scale"] = 1.0
		if LIDS.has(name):
			var frames := []
			for a in LID_ANGLES:
				var fr: Dictionary = await _bake(name, true, 0.0, 0.0, entry["iso"]["ppm"], LIDS[name], a)
				fr["scale"] = 1.0 / ISO_SCALE
				fr.erase("ppm")
				frames.append(fr)
			entry["open"] = frames
		entry["iso"].erase("ppm")
		entry["side"].erase("ppm")
		out[name] = entry
		print("baked ", name)
	var flat := FLAT.duplicate()
	for id in NPCS:
		for fr in NPC_FRAMES:
			flat["npc/%s_%s" % [id, fr]] = ["npc", NPC_PPM, R4]
	for base in flat:
		var spec: Array = flat[base]
		if only != "" and not base.begins_with(only):
			continue
		for deg in spec[2]:
			var name: String = "%s@%d" % [base, deg]
			var entry := {"kind": spec[0]}
			warm_stone = spec[0] in WARM_STONE_KINDS
			entry["iso"] = await _bake(name, true, 0.0, 0.0, float(spec[1]) * ISO_SCALE)
			warm_stone = false
			entry["iso"]["scale"] = 1.0 / ISO_SCALE
			entry["iso"].erase("ppm")
			if spec[0] == "stairs" or spec[0] == "townwall":  # the tile direction this turn climbs / faces out
				var c := Basis(Vector3.UP, deg_to_rad(float(deg))) * Vector3(-1, 0, 0)
				entry["climb" if spec[0] == "stairs" else "out"] = [roundi(c.x), roundi(c.z)]
			if spec[0] == "roomstairs":  # the KayKit stairs climb toward -z (tile -y) at turn 0
				var c := Basis(Vector3.UP, deg_to_rad(float(deg))) * Vector3(0, 0, -1)
				entry["climb"] = [roundi(c.x), roundi(c.z)]
			if spec[0] == "road":
				entry["links"] = _links(name)
				entry["edge"] = _road_edge(name)
			out[name] = entry
			print("baked ", name, " ", entry.get("links", ""))
	var f := FileAccess.open("res://" + OUT_JSON, FileAccess.WRITE)
	f.store_string(JSON.stringify(out, "\t"))
	f.close()
	print("done: ", out.size(), " models")
	quit()


## Sizes ("w", "h") and tile directions ("links", "climb", "out") back to whole numbers after reading JSON.
func _whole(d: Dictionary) -> void:
	for k in d:
		if (k == "w" or k == "h") and d[k] is float:
			d[k] = int(d[k])
		elif k in ["climb", "out"]:
			d[k] = d[k].map(func(v): return int(v))
		elif k == "links":
			d[k] = d[k].map(func(l): return l.map(func(v): return int(v)))
		elif d[k] is Dictionary:
			_whole(d[k])
		elif k == "open":
			for fr in d[k]:
				_whole(fr)


## Renders one model from one view; returns {file, w, h, ax, ay} (ax, ay = where the model's foot
## point, its origin on the ground, lands in the picture, in pixels) and the pixels per metre used.
## With `lid`, that bone is turned back by `lid_deg` degrees (a chest opening) and the picture gets room
## around the model for the lid.
func _bake(name: String, iso: bool, target_h: float, max_w: float, fixed_ppm := 0.0, lid := "", lid_deg := 0.0) -> Dictionary:
	var vp := SubViewport.new()
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 0.55
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var parts := name.split("@")
	var path := "res://assets/%s.gltf" % parts[0]
	if not ResourceLoader.exists(path):
		path = "res://assets/%s.glb" % parts[0]
	var model: Node3D = (load(path) as PackedScene).instantiate()
	vp.add_child(model)
	if parts.size() > 1:
		model.rotation_degrees.y = float(parts[1])
	_toon(model)
	if warm_stone:
		_warm_stone(model)
	if lid != "":
		var sk: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
		var bi := sk.find_bone(lid)
		sk.set_bone_pose_rotation(bi, sk.get_bone_pose_rotation(bi) * Quaternion(Vector3.RIGHT, deg_to_rad(-lid_deg)))
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	vp.add_child(cam)
	cam.rotation_degrees = Vector3(-30, 45, 0) if iso else Vector3(-12, 0, 0)
	var light := DirectionalLight3D.new()
	vp.add_child(light)
	light.light_energy = 1.0
	# light from the upper right of the picture, a little from the front
	light.global_transform.basis = cam.global_transform.basis * Basis.from_euler(Vector3(deg_to_rad(-50), deg_to_rad(30), 0))
	# the model's box seen from the camera
	var box := _bounds(model)
	var inv := cam.global_transform.basis.inverse()
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	for i in 8:
		var p: Vector3 = inv * box.get_endpoint(i)
		lo = lo.min(p)
		hi = hi.max(p)
	var w_m := hi.x - lo.x
	var h_m := hi.y - lo.y
	var model_h := box.size.y * (cos(deg_to_rad(30)) if iso else cos(deg_to_rad(12)))
	var ppm := target_h / maxf(model_h, 0.01)
	ppm = minf(ppm, max_w / maxf(w_m, 0.01))
	if fixed_ppm > 0.0:
		ppm = fixed_ppm
	var pad := 4.0 if lid == "" else maxf(w_m, h_m) * ppm * 0.5
	vp.size = Vector2i(int(ceil(w_m * ppm + pad * 2)), int(ceil(h_m * ppm + pad * 2)))
	cam.size = vp.size.y / ppm
	var mid := Vector3((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, hi.z + 20.0)
	cam.global_position = cam.global_transform.basis * mid
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	var used := img.get_used_rect()
	var foot := cam.unproject_position(Vector3.ZERO)
	var cropped := img.get_region(used)
	var file := "%s_%s.png" % [name.get_file().replace("@", "_r"), "iso" if iso else "side"]
	if lid != "":
		file = "%s_open%d.png" % [name.get_file().replace("@", "_r"), int(lid_deg)]
	cropped.save_png(ProjectSettings.globalize_path("res://" + OUT_DIR + file))
	vp.queue_free()
	return {"file": "res://art/nature/" + file, "w": used.size.x, "h": used.size.y,
		"ax": snappedf(foot.x - used.position.x, 0.1), "ay": snappedf(foot.y - used.position.y, 0.1), "ppm": ppm}


## Which sides of its tile a road piece reaches, as tile directions [dx, dy] (world +X is the tile's
## x, +Z its y): a side counts when the piece has a vertex on that edge near its middle.
func _links(name: String) -> Array:
	var parts := name.split("@")
	var model: Node3D = (load("res://assets/%s.glb" % parts[0]) as PackedScene).instantiate()
	var basis := Basis(Vector3.UP, deg_to_rad(float(parts[1])))
	var half := TILE_M / 2.0
	var found := {}
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		for si in mi.mesh.get_surface_count():
			for v in mi.mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]:
				var p: Vector3 = basis * (mi.transform * v)
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var along: float = p.x * d.x + p.z * d.y
					var across: float = p.z if d.x != 0 else p.x
					if absf(along - half) < 0.1 and absf(across) < 1.05:
						found[d] = true
	model.free()
	var out_links := []
	for d in found:
		out_links.append([d.x, d.y])
	return out_links


## The spots of a road piece's tile just beside the dirt, where stones can lie (owner's picture: a path
## lined with stones): the tile is cut into 8 x 8 cells; a cell is beside the road when the piece does
## not cover its middle but covers a neighbouring cell's. Returned as [u, v] offsets from the tile's
## middle in tiles (-0.5 .. 0.5; u along the tile's x, v along its y).
func _road_edge(name: String) -> Array:
	var parts := name.split("@")
	var model: Node3D = (load("res://assets/%s.glb" % parts[0]) as PackedScene).instantiate()
	var basis := Basis(Vector3.UP, deg_to_rad(float(parts[1])))
	var tris: Array = []  # triangles flat on the ground (x, z)
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		for si in mi.mesh.get_surface_count():
			var arr: Array = mi.mesh.surface_get_arrays(si)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] else PackedInt32Array(range(vs.size()))
			for i in range(0, idx.size(), 3):
				var t := []
				for k in 3:
					var p: Vector3 = basis * (mi.transform * vs[idx[i + k]])
					t.append(Vector2(p.x, p.z))
				tris.append(t)
	model.free()
	var n := 8
	var cell := TILE_M / n
	var covered := {}
	for a in n:
		for b in n:
			var q := Vector2(-TILE_M / 2 + (a + 0.5) * cell, -TILE_M / 2 + (b + 0.5) * cell)
			for t in tris:
				if Geometry2D.point_is_inside_triangle(q, t[0], t[1], t[2]):
					covered[Vector2i(a, b)] = true
					break
	var spots := []
	for a in n:
		for b in n:
			if covered.has(Vector2i(a, b)):
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if covered.has(Vector2i(a, b) + d):
					spots.append([snappedf((a + 0.5) / n - 0.5, 0.001), snappedf((b + 0.5) / n - 0.5, 0.001)])
					break
	return spots


func _bounds(n: Node) -> AABB:
	var box := AABB()
	var first := true
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
		box = b if first else box.merge(b)
		first = false
	if n is MeshInstance3D:
		box = (n as MeshInstance3D).global_transform * (n as MeshInstance3D).get_aabb()
	return box


## The same comic look as the beasts: banded toon light, no shine, cut-out leaves kept.
## The mountains, the rocks at their foot and the waterfall's rocks are baked in a warm grey stone instead of
## the pack's pale, cool green-grey (2026-12-10, owner's pick 2 of four: now, warm grey, warm brown, dark
## slate): close to the castle's dark stone, with the light and dark faces further apart than the pack's so
## the faces read. The Cenji rocks share these materials (linear colours, as in the glTF).
const WARM_STONE_KINDS := ["mountain", "foothill", "waterfall"]
const WARM_STONE := {
	"CENJI | RockLight": Color(0.32, 0.29, 0.26),  # was 0.44, 0.46, 0.41
	"CENJI | Rock": Color(0.22, 0.20, 0.18),  # was 0.32, 0.36, 0.34
	"CENJI | RockDark": Color(0.14, 0.126, 0.113),  # was 0.23, 0.28, 0.28
	"CENJI | WetRock": Color(0.10, 0.09, 0.085),  # was 0.13, 0.2, 0.2 (the waterfall's)
}
var warm_stone := false


func _warm_stone(n: Node) -> void:
	if n is MeshInstance3D:
		var mi: MeshInstance3D = n
		for i in mi.mesh.get_surface_count():
			var m := mi.get_surface_override_material(i) as StandardMaterial3D
			var src := mi.mesh.surface_get_material(i)
			if m == null or src == null or not WARM_STONE.has(String(src.resource_name)):
				continue
			m.albedo_color = (WARM_STONE[String(src.resource_name)] as Color).linear_to_srgb()
	for c in n.get_children():
		_warm_stone(c)


func _toon(n: Node) -> void:
	if n is MeshInstance3D:
		var mi: MeshInstance3D = n
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if m == null:
				continue
			m = m.duplicate()
			m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
			m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
			m.roughness = 1.0
			m.metallic = 0.0
			m.normal_enabled = false
			mi.set_surface_override_material(i, m)
	for c in n.get_children():
		_toon(c)

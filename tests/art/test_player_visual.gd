## The player's Visual (art-pass-1 T10): each preset shows its own layered sheets, only the clothing layers
## (top, bottom) take the profile colours, the feet sit on the cell's bottom edge, and player.tscn keeps its
## hidden Body, FacingIndicator and GridMover exactly as they were. Needs the import step (docs/lanes/art.md):
## without it exactly one test fails with one message and the rest stand down.
extends "res://tests/test_case.gd"

const ImportCheck := preload("res://tests/art/import_check.gd")
const Visual := preload("res://assets/actors/visual.gd")
const PlayerVisual := preload("res://assets/actors/player_visual.gd")
const PlayerScene := preload("res://scenes/actors/player/player.tscn")
const PlayerController := preload("res://scripts/core/player_controller.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")
const PlayerProfile := preload("res://scripts/core/player_profile.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

const PRESETS_PATH: String = "res://data/player/presets.json"
const PRESET_IDS: Array[String] = ["male_light", "male_dark", "female_light", "female_dark"]
const LAYER_IDS: Array[String] = ["body", "bottom", "shoes", "top", "hair"]
const TINTED: Dictionary = {"bottom": "bottom_color", "top": "top_color"}
const UNTINTED: Array[String] = ["body", "shoes", "hair"]


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _all_paths() -> Array:
	var out: Array = []
	for preset in PRESET_IDS:
		for layer in LAYER_IDS:
			for pose in ["walk", "idle"]:
				out.append(PlayerVisual.sheet_path(preset, layer, pose))
	return out


func _imported() -> bool:
	return ImportCheck.missing_imports(_all_paths()).is_empty()


func _profile(preset: String, top: String = "#3b6ea5", bottom: String = "#3a3a48") -> PlayerProfile:
	var p := PlayerProfile.new()
	p.preset_id = preset
	p.top_color = top
	p.bottom_color = bottom
	return p


## A bare PlayerVisual in the tree (no actor siblings), with `profile` injected.
func _visual(profile: PlayerProfile) -> PlayerVisual:
	var v: PlayerVisual = PlayerVisual.new()
	v.profile = profile
	v.auto_advance = false
	_tree().root.add_child(v)
	return v


## Reports a missing import once, naming the files and the procedure.
func test_a_import_has_run() -> void:
	var missing: Array[String] = ImportCheck.missing_imports(_all_paths())
	if not missing.is_empty():
		failures.append(ImportCheck.message(missing))


func test_the_mapping_covers_exactly_the_presets_of_the_content_file() -> void:
	var presets: Variant = JSON.parse_string(FileAccess.get_file_as_string(PRESETS_PATH))
	var ids: Array[String] = []
	for p: Dictionary in presets["presets"]:
		ids.append(p["id"])
	var mapped: Array = (PlayerVisual.sheets_data()["presets"] as Dictionary).keys()
	ids.sort()
	mapped.sort()
	assert_eq(mapped, ids as Array, "players.json maps every preset id of data/player/presets.json and no other")
	assert_true(PlayerVisual.sheets_data()["fallback"] in ids, "the fallback is a real preset")


func test_every_layer_sheet_has_the_contract_size_and_pixels() -> void:
	if not _imported():
		return
	# Frame counts come from each sheet (art-quality T5, D-202): the male_light sample has an 8-frame walk and a
	# 4-frame idle, the other presets keep 4 and 2 until Phase B. Every sheet is whole 16x32 frames, 4 rows.
	var frames: Dictionary = {"male_light": {"walk": 8, "idle": 4}}
	for path: String in _all_paths():
		var tex: Texture2D = load(path)
		assert_true(tex != null, path)
		var preset: String = "male_light" if "/player_male_light_" in path else "other"
		var n: int = int(frames.get(preset, {}).get("walk" if path.ends_with("_walk.png") else "idle",
			4 if path.ends_with("_walk.png") else 2))
		assert_eq(tex.get_size(), Vector2(16 * n, 128), path)
		var img: Image = tex.get_image()
		assert_true(img.detect_alpha() != Image.ALPHA_NONE, "alpha " + path)
		var opaque: int = 0
		for y in img.get_height():
			for x in img.get_width():
				if img.get_pixel(x, y).a > 0.0:
					opaque += 1
		assert_true(opaque > 0, "not empty " + path)


func test_each_preset_shows_its_own_sheets() -> void:
	if not _imported():
		return
	var seen: Dictionary = {}
	for preset in PRESET_IDS:
		var v: PlayerVisual = _visual(_profile(preset))
		assert_eq(v.get_layer_ids(), LAYER_IDS, "layers for " + preset)
		for layer in LAYER_IDS:
			var sprite: Sprite2D = v.get_layer(layer)
			assert_eq(sprite.texture.resource_path, PlayerVisual.sheet_path(preset, layer, "idle"), "%s %s idle sheet" % [preset, layer])
			seen[sprite.texture.resource_path] = true
		v.set_pose("walk")
		for layer in LAYER_IDS:
			assert_eq(v.get_layer(layer).texture.resource_path, PlayerVisual.sheet_path(preset, layer, "walk"), "%s %s walk sheet" % [preset, layer])
		v.free()
	assert_eq(seen.size(), 4 * 5, "no two presets share an idle layer sheet")


func test_a_preset_change_swaps_the_sheets() -> void:
	if not _imported():
		return
	var profile: PlayerProfile = _profile("male_light")
	var v: PlayerVisual = _visual(profile)
	assert_eq(v.get_layer("body").texture.resource_path, PlayerVisual.sheet_path("male_light", "body", "idle"))
	profile.preset_id = "female_dark"
	v.refresh_appearance()
	assert_eq(v.get_layer("body").texture.resource_path, PlayerVisual.sheet_path("female_dark", "body", "idle"))
	assert_eq(v.get_layer_ids(), LAYER_IDS)
	v.free()


func test_top_and_bottom_layers_take_the_profile_colours_and_nothing_else_is_tinted() -> void:
	if not _imported():
		return
	var profile: PlayerProfile = _profile("female_light", "#c0504d", "#7a5c9e")
	var v: PlayerVisual = _visual(profile)
	assert_eq(v.get_layer("top").modulate, Color("#c0504d"), "top")
	assert_eq(v.get_layer("bottom").modulate, Color("#7a5c9e"), "bottom")
	for layer in UNTINTED:
		assert_eq(v.get_layer(layer).modulate, Color.WHITE, "%s is never tinted" % layer)
	# A colour change reaches only its own layer.
	profile.top_color = "#e0b040"
	v.refresh_appearance()
	assert_eq(v.get_layer("top").modulate, Color("#e0b040"), "top follows top_color")
	assert_eq(v.get_layer("bottom").modulate, Color("#7a5c9e"), "bottom unchanged")
	profile.bottom_color = "#5a4636"
	v.refresh_appearance()
	assert_eq(v.get_layer("bottom").modulate, Color("#5a4636"), "bottom follows bottom_color")
	assert_eq(v.get_layer("top").modulate, Color("#e0b040"), "top unchanged")
	for layer in UNTINTED:
		assert_eq(v.get_layer(layer).modulate, Color.WHITE, "%s still untinted" % layer)
	# A preset change keeps the colours on the new layers.
	profile.preset_id = "male_dark"
	v.refresh_appearance()
	assert_eq(v.get_layer("top").modulate, Color("#e0b040"))
	assert_eq(v.get_layer("bottom").modulate, Color("#5a4636"))
	for layer in UNTINTED:
		assert_eq(v.get_layer(layer).modulate, Color.WHITE)
	v.free()


func test_no_layer_uses_a_shader_or_material() -> void:
	if not _imported():
		return
	var v: PlayerVisual = _visual(_profile("male_light"))
	assert_true(v.material == null)
	for layer in LAYER_IDS:
		assert_true(v.get_layer(layer).material == null, layer)
	v.free()


func test_the_layers_composited_with_the_default_colours_equal_the_baked_reference() -> void:
	if not _imported():
		return
	# tests/fixtures/art/player_male_light_<pose>_composite.png is the art-quality sample (D-202) composited with the
	# preset's default colours (hoodie #3b6ea5, jeans #3a3a48) by docs/features/art-quality/tools/compose_player.py
	# when the sheets were generated. Tinting the shipped layers with the same colours and stacking them must reproduce
	# it, so a layer cannot drift on its own. (assets/proof/player_male_light_walk.png stays the art package's import
	# proof for test_import_proof; it is no longer this preset's look.)
	for pose: String in ["walk", "idle"]:
		var ref := Image.load_from_file(ProjectSettings.globalize_path(
			"res://tests/fixtures/art/player_male_light_%s_composite.png" % pose))
		assert_true(ref != null and not ref.is_empty(), "the baked %s reference loads" % pose)
		ref.convert(Image.FORMAT_RGBA8)
		var size: Vector2i = ref.get_size()
		var out := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
		for layer in LAYER_IDS:
			var src: Image = (load(PlayerVisual.sheet_path("male_light", layer, pose)) as Texture2D).get_image()
			src.convert(Image.FORMAT_RGBA8)
			assert_eq(src.get_size(), size, "%s %s: every layer has the reference's size" % [layer, pose])
			var tint: Color = Color.WHITE
			if layer == "top":
				tint = Color("#3b6ea5")
			elif layer == "bottom":
				tint = Color("#3a3a48")
			for y in src.get_height():
				for x in src.get_width():
					var c: Color = src.get_pixel(x, y)
					src.set_pixel(x, y, Color(c.r * tint.r, c.g * tint.g, c.b * tint.b, c.a))
			out.blend_rect(src, Rect2i(Vector2i.ZERO, size), Vector2i.ZERO)
		var differing: int = 0
		for y in size.y:
			for x in size.x:
				var a: Color = out.get_pixel(x, y)
				var b: Color = ref.get_pixel(x, y)
				if absf(a.a - b.a) > 0.01:
					differing += 1
				elif a.a > 0.0 and (absf(a.r - b.r) > 0.01 or absf(a.g - b.g) > 0.01 or absf(a.b - b.b) > 0.01):
					differing += 1  # colours of fully transparent pixels do not matter
		assert_eq(differing, 0, "%s: pixels that differ from the baked reference" % pose)


func test_the_sample_preset_gets_its_idle_holds_and_the_others_keep_the_default() -> void:
	assert_eq(PlayerVisual.preset_frame_times("male_light")["idle"], [0.8, 0.6, 0.8, 0.12], "players.json frame_times")
	for preset: String in ["male_dark", "female_light", "female_dark"]:
		assert_eq(PlayerVisual.preset_frame_times(preset), {"idle": 0.5}, preset + ": unchanged")


func test_an_unknown_or_empty_preset_shows_the_fallback_and_never_crashes() -> void:
	if not _imported():
		return
	var fallback: String = PlayerVisual.sheets_data()["fallback"]
	for bad in ["", "no_such_preset"]:
		var v: PlayerVisual = _visual(_profile(bad))
		assert_eq(v.get_layer("body").texture.resource_path, PlayerVisual.sheet_path(fallback, "body", "idle"), "fallback for '%s'" % bad)
		v.free()


func test_player_scene_keeps_its_hidden_contract_nodes_and_gains_visual() -> void:
	var player: PlayerController = PlayerScene.instantiate()
	assert_true(player is PlayerController, "root script unchanged")
	assert_true(player.get_mover() is GridMover, "GridMover child and script")
	var body := player.get_node("Body") as ColorRect
	assert_false(body.visible, "Body is hidden, not removed")
	assert_eq(body.size, Vector2(16, 32))
	assert_eq(body.position, Vector2(-8, -24))
	assert_eq(body.color, Color(0.25, 0.45, 0.85, 1))
	var ind := player.get_node("FacingIndicator") as ColorRect
	assert_false(ind.visible, "FacingIndicator is hidden, not removed")
	assert_eq(ind.size, Vector2(4, 4))
	var visual: Node = player.get_node("Visual")
	assert_true(visual is PlayerVisual, "Visual runs player_visual.gd")
	assert_eq(visual.get_index(), ind.get_index() + 1, "Visual comes after FacingIndicator")
	player.free()


func test_feet_sit_on_the_cells_bottom_edge() -> void:
	if not _imported():
		return
	var player: PlayerController = PlayerScene.instantiate()
	_tree().root.add_child(player)
	var visual: PlayerVisual = player.get_node("Visual")
	var rect: Rect2 = visual.get_rect()
	assert_eq(rect.size, Vector2(16, 32), "16x32")
	assert_eq(rect.end.y, WorldGrid.TILE_SIZE * 0.5, "frame bottom at +8 from the origin")
	assert_eq(rect.position.x + rect.size.x * 0.5, 0.0, "centred on the cell")
	for layer in LAYER_IDS:
		var s: Sprite2D = visual.get_layer(layer)
		assert_eq(s.position, Vector2(-8, -24), layer)
		assert_eq(s.region_rect.size, Vector2(16, 32), layer)
	# The bottom row of the walk frames holds pixels: the feet really are on the frame's last row.
	var img: Image = (visual.get_layer("shoes").texture as Texture2D).get_image()
	var feet_row: int = 0
	for y in 32:
		for x in 16:
			if img.get_pixel(x, y).a > 0.0:
				feet_row = y
	assert_eq(feet_row, 31, "the shoes reach the frame's last row")
	player.free()


func test_the_player_scene_reads_game_state_and_follows_its_mover() -> void:
	if not _imported():
		return
	var saved: Dictionary = GameState.to_dict()
	var profile := _profile("female_dark", "#4f8a4b", "#5a4636")
	GameState.new_game(profile)
	var player: PlayerController = PlayerScene.instantiate()
	_tree().root.add_child(player)
	var visual: PlayerVisual = player.get_node("Visual")
	var mover: GridMover = player.get_mover()
	assert_eq(visual.get_layer("body").texture.resource_path, PlayerVisual.sheet_path("female_dark", "body", "idle"))
	assert_eq(visual.get_layer("top").modulate, Color("#4f8a4b"))
	assert_eq(visual.get_layer("bottom").modulate, Color("#5a4636"))
	# The real mover turning (a solid neighbour) moves the real sprite row.
	var grid := WorldGrid.new(Rect2i(0, 0, 3, 3))
	var solid: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(2, 1), Vector2i(1, 2)]
	grid.set_solid_cells(solid)
	assert_true(mover.setup(grid, Vector2i(1, 1), Vector2i.DOWN))
	for dir: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		mover.try_step(dir)
		var expected: int = {Vector2i.DOWN: 0, Vector2i.LEFT: 1, Vector2i.RIGHT: 2, Vector2i.UP: 3}[dir]
		assert_eq(visual.get_row(), expected, "row for %s" % [dir])
		assert_eq(visual.get_layer("top").region_rect.position.y, expected * 32.0, "top layer region row for %s" % [dir])
	# A profile colour change in GameState reaches the sprite on the next refresh (each frame in play).
	GameState.player.top_color = "#e8e8e8"
	visual.refresh_appearance()
	assert_eq(visual.get_layer("top").modulate, Color("#e8e8e8"))
	player.free()
	GameState.new_game()
	GameState.from_dict(saved)

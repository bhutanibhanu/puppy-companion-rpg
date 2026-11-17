## Import proof (art-pass-1 T2, OQ-D6): a tile sheet, a human sheet and Monogram load through real
## Godot scene resources, not through Image.load_from_file. Needs the import step to have run
## (docs/lanes/art.md); when it has not, exactly one test fails with one message and the rest stand down.
extends "res://tests/test_case.gd"

const ImportCheck := preload("res://tests/art/import_check.gd")

const SCENE: String = "res://assets/proof/import_proof.tscn"
const TILES: String = "res://assets/proof/roguelikeSheet_transparent.png"
const HUMAN: String = "res://assets/proof/player_male_light_walk.png"
const FONT: String = "res://assets/proof/monogram-extended.ttf"
const CANVAS_FILTER_SETTING: String = "rendering/textures/canvas_textures/default_texture_filter"
const SETTING_NEAREST: int = 0


func _imported() -> bool:
	return ImportCheck.missing_imports([TILES, HUMAN, FONT]).is_empty()


## Reports a missing import once, naming the files and the procedure.
func test_a_import_has_run() -> void:
	var missing: Array[String] = ImportCheck.missing_imports([TILES, HUMAN, FONT])
	if not missing.is_empty():
		failures.append(ImportCheck.message(missing))


func test_precheck_flags_a_file_with_no_import() -> void:
	var path := "res://assets/proof/never_imported.png"
	assert_false(ImportCheck.is_imported(path))
	assert_eq(ImportCheck.missing_imports([path]), [path] as Array[String])
	var msg: String = ImportCheck.message([path])
	assert_has(msg, path)
	assert_has(msg, ImportCheck.PROCEDURE_DOC)


func test_precheck_flags_an_import_whose_imported_file_is_gone() -> void:
	# A `.import` file that points at a missing .godot/imported file is exactly a fresh clone.
	var path := "user://import_check_probe.png"
	var cfg := ConfigFile.new()
	cfg.set_value("remap", "path", "res://.godot/imported/does_not_exist.ctex")
	assert_eq(cfg.save(path + ".import"), OK)
	assert_false(ImportCheck.is_imported(path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path + ".import"))


func test_precheck_accepts_the_proof_files_once_imported() -> void:
	if not _imported():
		return
	for p in [TILES, HUMAN, FONT]:
		assert_true(ImportCheck.is_imported(p), p)


func test_scene_exposes_region_atlas_and_label_from_imported_resources() -> void:
	if not _imported():
		return
	var packed: PackedScene = load(SCENE)
	assert_true(packed != null, "scene loads")
	if packed == null:
		return
	var scene: Node = packed.instantiate()
	var region := scene.get_node("TileRegion") as Sprite2D
	assert_true(region != null and region.region_enabled, "TileRegion is a region Sprite2D")
	if region != null:
		assert_eq(region.texture.resource_path, TILES)
		assert_eq(region.region_rect, Rect2(0, 0, 16, 16))
	var atlas_sprite := scene.get_node("TileAtlas") as Sprite2D
	var atlas := atlas_sprite.texture as AtlasTexture if atlas_sprite != null else null
	assert_true(atlas != null, "TileAtlas uses an AtlasTexture")
	if atlas != null:
		assert_eq(atlas.atlas.resource_path, TILES)
		# 16 px tiles on a 17 px pitch: the second tile starts at x = 17.
		assert_eq(atlas.region, Rect2(17, 0, 16, 16))
	var human := scene.get_node("Human") as Sprite2D
	assert_true(human != null, "Human sprite exists")
	if human != null:
		assert_eq(human.texture.resource_path, HUMAN)
		assert_eq(human.region_rect, Rect2(0, 0, 16, 32))
	var label := scene.get_node("Label") as Label
	assert_true(label != null, "Label exists")
	if label != null:
		assert_eq(label.get_theme_font("font").resource_path, FONT)
		assert_eq(label.get_theme_font_size("font_size"), 16)
		assert_true(label.get_minimum_size().x > 0.0, "label lays out with the font")
	scene.free()


func test_sheets_have_the_expected_size_and_are_not_empty() -> void:
	if not _imported():
		return
	var tiles: Texture2D = load(TILES)
	var human: Texture2D = load(HUMAN)
	assert_true(tiles != null and human != null, "both load as Texture2D")
	if tiles == null or human == null:
		return
	# The Kenney sheet is packed with a 1 px gap (pitch 17), so 968 is not a multiple of 16.
	assert_eq(tiles.get_size(), Vector2(968, 526))
	assert_eq(human.get_size(), Vector2(64, 128))
	assert_eq((968 + 1) / 17, 57, "57 tile columns at pitch 17")
	assert_eq((526 + 1) / 17, 31, "31 tile rows at pitch 17")
	# The headless renderer may return no image from an imported texture, so the pixel check reads the
	# source PNG (a test-only read; the scene itself uses the imported resources).
	for path in [TILES, HUMAN]:
		var img := Image.load_from_file(ProjectSettings.globalize_path(path))
		assert_true(img != null and not img.is_empty(), "source PNG readable: " + path)
		if img != null and not img.is_empty():
			assert_true(_has_opaque_pixel(img), "sheet has visible pixels: " + path)


func test_textures_import_lossless_without_mipmaps_and_draw_nearest() -> void:
	for path in [TILES, HUMAN]:
		var cfg := ConfigFile.new()
		assert_eq(cfg.load(path + ".import"), OK, path)
		assert_eq(cfg.get_value("params", "compress/mode"), 0, "lossless: " + path)
		assert_eq(cfg.get_value("params", "mipmaps/generate"), false, "no mipmaps: " + path)
	# Nearest filtering comes from the project default (project.godot is not edited) and the scene
	# must not override it.
	assert_eq(ProjectSettings.get_setting(CANVAS_FILTER_SETTING), SETTING_NEAREST)
	if not _imported():
		return
	var scene: Node = (load(SCENE) as PackedScene).instantiate()
	for node_name in ["TileRegion", "TileAtlas", "Human"]:
		var sprite := scene.get_node(node_name) as Sprite2D
		assert_eq(sprite.texture_filter, CanvasItem.TEXTURE_FILTER_PARENT_NODE, node_name)
	scene.free()


func test_font_has_the_glyphs_and_pixel_render_settings() -> void:
	if not _imported():
		return
	var font: FontFile = load(FONT)
	assert_true(font != null, "font loads as FontFile")
	if font == null:
		return
	for ch in ["?", "!", "…", "—"]:
		assert_true(font.has_char(ch.unicode_at(0)), "glyph %s" % ch)
	assert_eq(font.antialiasing, TextServer.FONT_ANTIALIASING_NONE)
	assert_eq(font.hinting, TextServer.HINTING_NONE)
	assert_eq(font.subpixel_positioning, TextServer.SUBPIXEL_POSITIONING_DISABLED)
	assert_false(font.multichannel_signed_distance_field)


func _has_opaque_pixel(img: Image) -> bool:
	for y in img.get_height():
		for x in img.get_width():
			if img.get_pixel(x, y).a > 0.0:
				return true
	return false

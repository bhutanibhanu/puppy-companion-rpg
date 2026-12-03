## Sizes, transparency and import flags of the tile sheets and draft props (art-pass-1 T6, spec 05).
## Packed Kenney sheets use 16 px tiles with a 1 px gap (pitch 17), so their sizes are not multiples
## of 16: they are validated against the real pitch (the gap lines are transparent, the tile grid
## fits the size), not against 16. Needs the import step (docs/lanes/art.md): without it exactly one
## test fails with one message and the rest stand down.
extends "res://tests/test_case.gd"

const ImportCheck := preload("res://tests/art/import_check.gd")

const PITCH: int = 17
const TILE: int = 16
const CANVAS_FILTER_SETTING: String = "rendering/textures/canvas_textures/default_texture_filter"
const SETTING_NEAREST: int = 0

## path -> [width, height, tile columns Godot sees, tile rows Godot sees]. Columns = (w + 1) / 17, the
## way TileSetAtlasSource counts them with separation 1.
const SHEETS: Dictionary = {
	"res://assets/proof/roguelikeSheet_transparent.png": [968, 526, 57, 31],
	"res://assets/tiles/roguelike_home.png": [968, 526, 57, 31],
	"res://assets/tiles/roguelike_outdoor.png": [968, 526, 57, 31],
	"res://assets/tiles/roguelike_roof_1.png": [968, 526, 57, 31],
	"res://assets/tiles/roguelike_roof_2.png": [968, 526, 57, 31],
	"res://assets/tiles/roguelike_roof_3.png": [968, 526, 57, 31],
	# 457 px: 26 full tile columns (the 27th would need 458). The tiles used all sit in columns 0-25.
	"res://assets/tiles/roguelike_indoor.png": [457, 305, 26, 18],
	"res://assets/tiles/roguelike_city.png": [628, 475, 37, 28],
	"res://assets/tiles/roguelike_city_road.png": [628, 475, 37, 28],
}
## Opaque pixels that sit in a gap line of the UNMODIFIED Kenney sheet (verified against the package
## source): the Indoor sheet has one at x=347, y=169, in a tile the game does not use. A grade keeps it.
const KNOWN_GAP_PIXELS: Dictionary = {
	"res://assets/tiles/roguelike_indoor.png": 1,
}
## path -> [width, height]. Single images, no atlas grid.
const PROPS: Dictionary = {
	"res://assets/props/prop_draft_bowl_empty.png": [12, 6],
	"res://assets/props/prop_draft_bowl_full.png": [12, 6],
	"res://assets/props/prop_draft_dog_bed.png": [14, 8],
	"res://assets/props/prop_draft_toy_basket.png": [14, 9],
	"res://assets/props/prop_draft_leash_hook.png": [10, 11],
	"res://assets/props/prop_draft_hook_empty.png": [10, 4],
	"res://assets/props/prop_draft_ball.png": [5, 5],
	"res://assets/props/prop_draft_bone.png": [10, 5],
	"res://assets/props/prop_draft_doormat.png": [48, 16],
}


func _all_paths() -> Array:
	return SHEETS.keys() + PROPS.keys()


func _imported() -> bool:
	return ImportCheck.missing_imports(_all_paths()).is_empty()


## Reports a missing import once, naming the files and the procedure.
func test_a_import_has_run() -> void:
	var missing: Array[String] = ImportCheck.missing_imports(_all_paths())
	if not missing.is_empty():
		failures.append(ImportCheck.message(missing))


func test_imported_textures_have_the_expected_size() -> void:
	if not _imported():
		return
	for path: String in SHEETS:
		var tex: Texture2D = load(path)
		assert_true(tex != null, "loads: " + path)
		if tex != null:
			var spec: Array = SHEETS[path]
			assert_eq(tex.get_size(), Vector2(spec[0], spec[1]), path)
	for path: String in PROPS:
		var tex: Texture2D = load(path)
		assert_true(tex != null, "loads: " + path)
		if tex != null:
			assert_eq(tex.get_size(), Vector2(PROPS[path][0], PROPS[path][1]), path)


func test_sheets_fit_the_atlas_pitch() -> void:
	for path: String in SHEETS:
		var spec: Array = SHEETS[path]
		var w: int = spec[0]
		var h: int = spec[1]
		assert_eq((w + 1) / PITCH, spec[2], "tile columns at pitch 17: " + path)
		assert_eq((h + 1) / PITCH, spec[3], "tile rows at pitch 17: " + path)
		var img := _load_source(path)
		if img == null:
			continue
		assert_eq(img.get_size(), Vector2i(w, h), "source PNG size: " + path)
		# The 1 px gap really is a gap: every gap column and row is fully transparent, except the
		# upstream stray pixels listed in KNOWN_GAP_PIXELS (present in the unmodified Kenney sheet).
		assert_eq(_opaque_gap_pixels(img, spec[2], spec[3]), KNOWN_GAP_PIXELS.get(path, 0),
				"opaque pixels in the gap lines: " + path)


func test_sheets_keep_their_transparency() -> void:
	for path in _all_paths():
		var img := _load_source(path)
		if img == null:
			continue
		var counts: Vector2i = _alpha_counts(img)  # x = fully transparent px, y = fully opaque px
		assert_true(counts.y > 0, "has opaque pixels: " + path)
		if path in SHEETS:
			assert_true(counts.x > 0, "has transparent pixels (not flattened onto a background): " + path)


func test_imports_are_lossless_without_mipmaps_and_draw_nearest() -> void:
	for path in _all_paths():
		var cfg := ConfigFile.new()
		assert_eq(cfg.load(path + ".import"), OK, path)
		assert_eq(cfg.get_value("params", "compress/mode"), 0, "lossless: " + path)
		assert_eq(cfg.get_value("params", "mipmaps/generate"), false, "no mipmaps: " + path)
	# Nearest filtering is the project default (project.godot is not edited).
	assert_eq(ProjectSettings.get_setting(CANVAS_FILTER_SETTING), SETTING_NEAREST)


func test_baked_sheets_match_their_source_layout() -> void:
	# A baked grade must not move pixels: a tile that is transparent in the proof (unmodified) sheet is
	# transparent in every grade of the same sheet, and the other way round.
	var base := _load_source("res://assets/proof/roguelikeSheet_transparent.png")
	if base == null:
		return
	for path in ["res://assets/tiles/roguelike_home.png", "res://assets/tiles/roguelike_outdoor.png",
			"res://assets/tiles/roguelike_roof_1.png", "res://assets/tiles/roguelike_roof_2.png",
			"res://assets/tiles/roguelike_roof_3.png"]:
		var graded := _load_source(path)
		if graded == null:
			continue
		assert_eq(graded.get_size(), base.get_size(), path)
		var mismatches: int = 0
		var step: int = 3  # a sparse grid keeps the test fast; alpha edges differ by whole tiles anyway
		for y in range(0, base.get_height(), step):
			for x in range(0, base.get_width(), step):
				if (base.get_pixel(x, y).a > 0.0) != (graded.get_pixel(x, y).a > 0.0):
					mismatches += 1
		assert_eq(mismatches, 0, "alpha layout equals the unmodified sheet: " + path)


# The headless renderer may return no image from an imported texture, so pixel checks read the
# source PNG (a test-only read; the game uses the imported resources).
func _load_source(path: String) -> Image:
	var img := Image.load_from_file(ProjectSettings.globalize_path(path))
	if img == null or img.is_empty():
		failures.append("source PNG not readable: " + path)
		return null
	img.convert(Image.FORMAT_RGBA8)
	return img


func _opaque_gap_pixels(img: Image, cols: int, rows: int) -> int:
	var data: PackedByteArray = img.get_data()
	var w: int = img.get_width()
	var h: int = img.get_height()
	var bad: int = 0
	for k in cols:
		var x: int = TILE + k * PITCH  # the gap column after tile column k
		if x >= w:
			continue
		for y in h:
			if data[(y * w + x) * 4 + 3] != 0:
				bad += 1
	for k in rows:
		var y: int = TILE + k * PITCH
		if y >= h:
			continue
		for x in w:
			if data[(y * w + x) * 4 + 3] != 0:
				bad += 1
	return bad


func _alpha_counts(img: Image) -> Vector2i:
	var data: PackedByteArray = img.get_data()
	var clear: int = 0
	var solid: int = 0
	for i in range(3, data.size(), 4):
		if data[i] == 0:
			clear += 1
		elif data[i] == 255:
			solid += 1
		if clear > 0 and solid > 0:
			break  # both kinds found: enough for the presence checks
	return Vector2i(clear, solid)

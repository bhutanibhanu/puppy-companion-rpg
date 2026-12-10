## The art-quality standard (docs/features/art-quality/standard.md, D-202), checked on the sample human `male_light`:
## five layers of one size with 8 walk and 4 idle frames, feet on the bottom row in every frame, the right row the
## exact mirror of the left row, every walk frame different from the next, an idle that breathes (head and feet still)
## and blinks (the up view does not), and the edge-contrast aid (at most 5% of outer-edge pixels under 1.5:1 and a
## median of at least 3:1 against each walkable surface, for every clothing colour). The contrast numbers are an
## engineering aid reviewed with the enlarged frames (R9c 1), not a taste verdict. Needs the import step (D-060).
## The Beagle sample (D-203, both furs, 16x16 frames): 6 walk and 8 idle frames, side rows facing the way they walk, legs
## that move in every facing, a 1 px bob on the two pass frames, an idle that breathes with the legs still and blinks
## (not in the up view), and the same edge-contrast aid. The breed contract (masks, silhouettes, feet line) stays in
## test_breed_sheets.gd.
extends "res://tests/test_case.gd"

const ImportCheck := preload("res://tests/art/import_check.gd")
const PlayerVisual := preload("res://assets/actors/player_visual.gd")
const PlayerProfile := preload("res://scripts/core/player_profile.gd")

## Every human preset is held to the standard (Phase B, D-205); the checks below run once per preset.
const PRESETS: Array[String] = ["male_light", "male_dark", "female_light", "female_dark"]
const LAYER_IDS: Array[String] = ["body", "bottom", "shoes", "top", "hair"]
const FW: int = 16
const FH: int = 32
const FRAMES: Dictionary = {"walk": 8, "idle": 4}
const ROW_DOWN: int = 0
const ROW_LEFT: int = 1
const ROW_RIGHT: int = 2
const ROW_UP: int = 3
## The walkable surfaces' dominant colours, sampled from the 480x270 movie frames (contrast_table.py, findings.md).
const SURFACES: Dictionary = {
	"honey wood": Color8(185, 137, 91), "honey wood dark": Color8(168, 124, 82), "rug": Color8(75, 166, 106),
	"grass": Color8(148, 188, 87), "sidewalk": Color8(234, 213, 172), "path": Color8(174, 140, 105),
	"road": Color8(166, 163, 157),
}
const PALETTE: Array[String] = ["#3b6ea5", "#4f8a4b", "#c0504d", "#e0b040", "#7a5c9e", "#e8e8e8", "#3a3a48", "#5a4636"]

var _images: Dictionary = {}
var _preset: String = "male_light"


## Points the helpers at `preset` (and drops the image cache).
func _use(preset: String) -> void:
	_preset = preset
	_images = {}


func _paths() -> Array:
	var out: Array = []
	for layer: String in LAYER_IDS:
		for pose: String in FRAMES:
			out.append(PlayerVisual.sheet_path(_preset, layer, pose))
	return out


func _imported() -> bool:
	var missing: Array = ImportCheck.missing_imports(_paths())
	if not missing.is_empty():
		assert_true(false, "art not imported (run the import step): %s" % [missing])
	return missing.is_empty()


func _image(layer: String, pose: String) -> Image:
	var key: String = layer + ":" + pose
	if not _images.has(key):
		var img: Image = (load(PlayerVisual.sheet_path(_preset, layer, pose)) as Texture2D).get_image()
		img.convert(Image.FORMAT_RGBA8)
		_images[key] = img
	return _images[key]


## The composite of one pose with `top` and `bottom` as the tints (the game's multiply), as an Image.
func _composite(pose: String, top: String, bottom: String) -> Image:
	var size: Vector2i = _image("body", pose).get_size()
	var out := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	for layer: String in LAYER_IDS:
		var src: Image = _image(layer, pose)
		var tint: Color = Color(top) if layer == "top" else (Color(bottom) if layer == "bottom" else Color.WHITE)
		for y in size.y:
			for x in size.x:
				var c: Color = src.get_pixel(x, y)
				if c.a > 0.0:
					out.set_pixel(x, y, Color(c.r * tint.r, c.g * tint.g, c.b * tint.b, 1.0))
	return out


func _frame(img: Image, row: int, col: int) -> Image:
	return img.get_region(Rect2i(col * FW, row * FH, FW, FH))


## Same picture: every pixel equal, where all fully transparent pixels count as equal (the import's alpha-border fix
## gives transparent pixels the colour of an opaque neighbour, which a mirror does not preserve).
func _same_img(a: Image, b: Image) -> bool:
	return a.get_size() == b.get_size() and _diff_count(a, b) == 0


func _diff_count(a: Image, b: Image) -> int:
	var n: int = 0
	for y in a.get_height():
		for x in a.get_width():
			var pa: Color = a.get_pixel(x, y)
			var pb: Color = b.get_pixel(x, y)
			if pa != pb and not (pa.a <= 0.0 and pb.a <= 0.0):
				n += 1
	return n


static func _lum(c: Color) -> float:
	var ch := func(v: float) -> float:
		return v / 12.92 if v <= 0.03928 else pow((v + 0.055) / 1.055, 2.4)
	return 0.2126 * ch.call(c.r) + 0.7152 * ch.call(c.g) + 0.0722 * ch.call(c.b)


static func _contrast(a: Color, b: Color) -> float:
	var la: float = _lum(a)
	var lb: float = _lum(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)


## Outer-edge pixels of every frame of `img`: opaque, with a transparent 4-neighbour or the frame's edge.
func _edge_colours(img: Image, fh: int = FH) -> Array[Color]:
	var out: Array[Color] = []
	for fy in img.get_height() / fh:
		for fx in img.get_width() / FW:
			for y in fh:
				for x in FW:
					var c: Color = img.get_pixel(fx * FW + x, fy * fh + y)
					if c.a <= 0.0:
						continue
					var edge: bool = false
					for d: Vector2i in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
						var nx: int = x + d.x
						var ny: int = y + d.y
						if nx < 0 or ny < 0 or nx >= FW or ny >= fh or img.get_pixel(fx * FW + nx, fy * fh + ny).a <= 0.0:
							edge = true
					if edge:
						out.append(c)
	return out


func test_every_layer_has_8_walk_and_4_idle_frames_of_one_size() -> void:
	for preset: String in PRESETS:
		_use(preset)
		_check_every_layer_has_8_walk_and_4_idle_frames_of_one_size()
	_use("male_light")


func _check_every_layer_has_8_walk_and_4_idle_frames_of_one_size() -> void:
	if not _imported():
		return
	for pose: String in FRAMES:
		for layer: String in LAYER_IDS:
			assert_eq(_image(layer, pose).get_size(), Vector2i(FW * int(FRAMES[pose]), FH * 4), "%s %s" % [layer, pose])


func test_feet_stand_on_the_bottom_row_in_every_frame() -> void:
	for preset: String in PRESETS:
		_use(preset)
		_check_feet_stand_on_the_bottom_row_in_every_frame()
	_use("male_light")


func _check_feet_stand_on_the_bottom_row_in_every_frame() -> void:
	if not _imported():
		return
	for pose: String in FRAMES:
		var img: Image = _composite(pose, PALETTE[0], PALETTE[6])
		for row in 4:
			for col in int(FRAMES[pose]):
				var fr: Image = _frame(img, row, col)
				var used: Rect2i = fr.get_used_rect()
				assert_true(used.size.y > 0, "%s row %d col %d is drawn" % [pose, row, col])
				assert_eq(used.end.y, FH, "%s row %d col %d: the lowest pixel is on row 31" % [pose, row, col])
				assert_true(used.size.y >= 30, "%s row %d col %d: the figure keeps its height (%d)" % [pose, row, col, used.size.y])


func test_the_right_row_is_the_exact_mirror_of_the_left_row() -> void:
	for preset: String in PRESETS:
		_use(preset)
		_check_the_right_row_is_the_exact_mirror_of_the_left_row()
	_use("male_light")


func _check_the_right_row_is_the_exact_mirror_of_the_left_row() -> void:
	if not _imported():
		return
	for pose: String in FRAMES:
		for layer: String in LAYER_IDS:
			var img: Image = _image(layer, pose)
			for col in int(FRAMES[pose]):
				var left: Image = _frame(img, ROW_LEFT, col)
				left.flip_x()
				assert_true(_same_img(left, _frame(img, ROW_RIGHT, col)), "%s %s col %d mirrors" % [layer, pose, col])


func test_the_side_rows_face_the_way_they_walk() -> void:
	for preset: String in PRESETS:
		_use(preset)
		_check_the_side_rows_face_the_way_they_walk()
	_use("male_light")


func _check_the_side_rows_face_the_way_they_walk() -> void:
	# The source's side figure faces right with its eye in the front half of the head (the bug found in T5: the old
	# "left" row was the right-facing figure). The eye (the darkest body pixel in the head) is right of the frame's
	# centre in the right row.
	if not _imported():
		return
	var body: Image = _image("body", "walk")
	for col in 8:
		var fr: Image = _frame(body, ROW_RIGHT, col)
		var darkest: float = 2.0
		var at: int = -1
		for y in 14:
			for x in FW:
				var c: Color = fr.get_pixel(x, y)
				# Interior pixels only: on the dark skin tones the outline is darker than the eye.
				var inside: bool = x > 0 and y > 0 and x < FW - 1 and fr.get_pixel(x - 1, y).a > 0.0 \
					and fr.get_pixel(x + 1, y).a > 0.0 and fr.get_pixel(x, y - 1).a > 0.0 and fr.get_pixel(x, y + 1).a > 0.0
				if c.a > 0.0 and inside and _lum(c) < darkest:
					darkest = _lum(c)
					at = x
		assert_true(at >= FW / 2, "%s right row col %d: the eye is in the front (right) half, x=%d" % [_preset, col, at])


func test_every_walk_frame_differs_from_the_next() -> void:
	for preset: String in PRESETS:
		_use(preset)
		_check_every_walk_frame_differs_from_the_next()
	_use("male_light")


func _check_every_walk_frame_differs_from_the_next() -> void:
	if not _imported():
		return
	var img: Image = _composite("walk", PALETTE[0], PALETTE[6])
	for row in 4:
		for col in 8:
			var a: Image = _frame(img, row, col)
			var b: Image = _frame(img, row, (col + 1) % 8)
			assert_false(_same_img(a, b), "walk row %d: frame %d and %d differ" % [row, col, (col + 1) % 8])


func test_the_idle_breathes_with_head_and_feet_still_and_blinks() -> void:
	for preset: String in PRESETS:
		_use(preset)
		_check_the_idle_breathes_with_head_and_feet_still_and_blinks()
	_use("male_light")


func _check_the_idle_breathes_with_head_and_feet_still_and_blinks() -> void:
	if not _imported():
		return
	var img: Image = _composite("idle", PALETTE[0], PALETTE[6])
	for row in 4:
		var stand: Image = _frame(img, row, 0)
		var breath: Image = _frame(img, row, 1)
		assert_true(_same_img(stand, _frame(img, row, 2)), "row %d: frame 2 is the stand again" % row)
		assert_false(_same_img(stand, breath), "row %d: the breath frame moves" % row)
		assert_true(_same_img(stand.get_region(Rect2i(0, 0, FW, 10)), breath.get_region(Rect2i(0, 0, FW, 10))),
			"row %d: the head (top 10 rows) does not move when breathing" % row)
		assert_true(_same_img(stand.get_region(Rect2i(0, FH - 8, FW, 8)), breath.get_region(Rect2i(0, FH - 8, FW, 8))),
			"row %d: the legs and feet (bottom 8 rows) do not move" % row)
		var blink: Image = _frame(img, row, 3)
		if row == ROW_UP:
			assert_true(_same_img(stand, blink), "the up view has no eyes: frame 3 is the stand")
		else:
			var n: int = _diff_count(stand, blink)
			var outside: int = _diff_count(stand.get_region(Rect2i(0, 0, FW, 5)), blink.get_region(Rect2i(0, 0, FW, 5))) \
				+ _diff_count(stand.get_region(Rect2i(0, 15, FW, FH - 15)), blink.get_region(Rect2i(0, 15, FW, FH - 15)))
			assert_true(n > 0, "%s row %d: the blink frame closes the eyes" % [_preset, row])
			assert_eq(outside, 0, "row %d: the blink changes only the face (rows 5-14)" % row)


func test_edge_contrast_aid_on_every_surface_and_clothing_colour() -> void:
	for preset: String in PRESETS:
		_use(preset)
		_check_edge_contrast_aid_on_every_surface_and_clothing_colour()
	_use("male_light")


func _check_edge_contrast_aid_on_every_surface_and_clothing_colour() -> void:
	if not _imported():
		return
	var combos: Array = [[PALETTE[0], PALETTE[6]]]
	for c: String in PALETTE:
		combos.append([c, c])
	for combo: Array in combos:
		for pose: String in FRAMES:
			var edges: Array[Color] = _edge_colours(_composite(pose, combo[0], combo[1]))
			assert_true(edges.size() > 100, "edge pixels found")
			for surface: String in SURFACES:
				var ratios: Array[float] = []
				var low: int = 0
				for c: Color in edges:
					var r: float = _contrast(c, SURFACES[surface])
					ratios.append(r)
					if r < 1.5:
						low += 1
				ratios.sort()
				var median: float = ratios[ratios.size() / 2]
				var share: float = float(low) / float(edges.size())
				assert_true(share <= 0.05, "%s %s %s on %s: %.1f%% of edge pixels under 1.5:1" % [_preset, combo, pose, surface, share * 100.0])
				assert_true(median >= 3.0, "%s %s %s on %s: median %.2f:1" % [_preset, combo, pose, surface, median])


func test_the_game_visual_uses_the_sample_sheets_and_idle_holds() -> void:
	if not _imported():
		return
	var profile := PlayerProfile.new()
	profile.preset_id = _preset
	profile.top_color = PALETTE[0]
	profile.bottom_color = PALETTE[6]
	var v: PlayerVisual = PlayerVisual.new()
	v.profile = profile
	v.auto_advance = false
	(Engine.get_main_loop() as SceneTree).root.add_child(v)
	assert_eq(v.get_pose(), "idle")
	assert_eq(v.get_frame_count(), 4, "the 4-frame idle")
	assert_eq(v.frame_times["idle"], [0.8, 0.6, 0.8, 0.12], "the per-frame holds from players.json")
	v.advance(0.79)
	assert_eq(v.get_col(), 0, "the stand holds 0.8 s")
	v.advance(0.02)
	assert_eq(v.get_col(), 1, "then the breath")
	v.advance(0.6 + 0.8)
	assert_eq(v.get_col(), 3, "then the stand, then the blink")
	v.advance(0.12)
	assert_eq(v.get_col(), 0, "the blink is short")
	v.free()


# ---------------------------------------------------------------- the Beagle sample (D-203)

const BEAGLE_FURS: Array[String] = ["beagle_tricolor", "beagle_lemon"]
const DOG_FRAMES: Dictionary = {"walk": 6, "idle": 8}
const DS: int = 16


func _dog_path(fur: String, pose: String) -> String:
	return "res://assets/dogs/%s_%s.png" % [fur, pose]


func _dog_imported() -> bool:
	var paths: Array = []
	for fur: String in BEAGLE_FURS:
		for pose: String in DOG_FRAMES:
			paths.append(_dog_path(fur, pose))
	var missing: Array = ImportCheck.missing_imports(paths)
	if not missing.is_empty():
		assert_true(false, "art not imported (run the import step): %s" % [missing])
	return missing.is_empty()


func _dog(fur: String, pose: String) -> Image:
	var key: String = "dog:" + fur + ":" + pose
	if not _images.has(key):
		var img: Image = (load(_dog_path(fur, pose)) as Texture2D).get_image()
		img.convert(Image.FORMAT_RGBA8)
		_images[key] = img
	return _images[key]


func _dog_frame(img: Image, row: int, col: int) -> Image:
	return img.get_region(Rect2i(col * DS, row * DS, DS, DS))


## The first opaque row of `fr` within columns x0..x1-1 (the side rows measure the head half, away from the tail).
func _top(fr: Image, x0: int = 0, x1: int = DS) -> int:
	for y in DS:
		for x in range(x0, x1):
			if fr.get_pixel(x, y).a > 0.0:
				return y
	return -1


func _rows_same(a: Image, b: Image, y0: int, y1: int) -> bool:
	return _diff_count(a.get_region(Rect2i(0, y0, DS, y1 - y0)), b.get_region(Rect2i(0, y0, DS, y1 - y0))) == 0


func test_the_beagle_has_6_walk_and_8_idle_frames_in_four_rows() -> void:
	if not _dog_imported():
		return
	for fur: String in BEAGLE_FURS:
		for pose: String in DOG_FRAMES:
			assert_eq(_dog(fur, pose).get_size(), Vector2i(DS * int(DOG_FRAMES[pose]), DS * 4), "%s %s size" % [fur, pose])


func test_the_beagle_side_rows_face_the_way_they_walk() -> void:
	# The nose (the darkest pixel) is in the left half of the left row and the right half of the right row.
	if not _dog_imported():
		return
	for fur: String in BEAGLE_FURS:
		for pose: String in DOG_FRAMES:
			var img: Image = _dog(fur, pose)
			for col in int(DOG_FRAMES[pose]):
				for row: int in [ROW_LEFT, ROW_RIGHT]:
					var fr: Image = _dog_frame(img, row, col)
					var darkest: float = 2.0
					var at: int = -1
					for y in DS:
						for x in DS:
							var c: Color = fr.get_pixel(x, y)
							if c.a > 0.0 and _lum(c) < darkest:
								darkest = _lum(c)
								at = x
					if row == ROW_LEFT:
						assert_true(at < DS / 2, "%s %s left row col %d: the nose is on the left (x=%d)" % [fur, pose, col, at])
					else:
						assert_true(at >= DS / 2, "%s %s right row col %d: the nose is on the right (x=%d)" % [fur, pose, col, at])


func test_the_beagle_walk_moves_its_legs_in_every_facing() -> void:
	if not _dog_imported():
		return
	for fur: String in BEAGLE_FURS:
		var img: Image = _dog(fur, "walk")
		for row in 4:
			for col in 6:
				assert_false(_same_img(_dog_frame(img, row, col), _dog_frame(img, row, (col + 1) % 6)),
					"%s walk row %d: frame %d differs from the next" % [fur, row, col])
			# side rows: the two contacts (frames 0 and 3) put opposite diagonal pairs forward; front and back rows: the two
			# passes (frames 1 and 4) lift opposite paws. Either way the leg rows differ.
			var pair: Array = [0, 3] if row in [ROW_LEFT, ROW_RIGHT] else [1, 4]
			assert_false(_rows_same(_dog_frame(img, row, pair[0]), _dog_frame(img, row, pair[1]), 10, 14),
				"%s walk row %d: the legs differ between frames %d and %d" % [fur, row, pair[0], pair[1]])


func test_the_beagle_walk_bobs_one_pixel_on_the_pass_frames() -> void:
	if not _dog_imported():
		return
	for fur: String in BEAGLE_FURS:
		var img: Image = _dog(fur, "walk")
		for row in 4:
			var x0: int = DS / 2 if row == ROW_RIGHT else 0
			var x1: int = DS / 2 if row == ROW_LEFT else DS
			var base: int = _top(_dog_frame(img, row, 0), x0, x1)
			for col in 6:
				var want: int = base - 1 if col in [1, 4] else base
				assert_eq(_top(_dog_frame(img, row, col), x0, x1), want, "%s walk row %d frame %d top row" % [fur, row, col])


func test_the_beagle_idle_breathes_with_its_legs_still_and_blinks() -> void:
	if not _dog_imported():
		return
	for fur: String in BEAGLE_FURS:
		var img: Image = _dog(fur, "idle")
		for row in 4:
			var stand: Image = _dog_frame(img, row, 0)
			for col: int in [2, 3, 6]:
				var fr: Image = _dog_frame(img, row, col)
				assert_false(_same_img(stand, fr), "%s idle row %d frame %d moves (breath or tail)" % [fur, row, col])
				assert_true(_rows_same(stand, fr, 11, DS), "%s idle row %d frame %d: legs and feet still" % [fur, row, col])
			var blink: Image = _dog_frame(img, row, 5)
			if row == ROW_UP:
				assert_true(_same_img(stand, blink), "%s: the up view has no eyes, frame 5 is the stand" % fur)
			else:
				assert_false(_same_img(stand, blink), "%s idle row %d: frame 5 closes the eyes" % [fur, row])
				assert_true(_rows_same(stand, blink, 5, DS), "%s idle row %d: the blink changes only the head" % [fur, row])


func test_the_beagle_edge_contrast_aid_on_every_surface() -> void:
	if not _dog_imported():
		return
	for fur: String in BEAGLE_FURS:
		for pose: String in DOG_FRAMES:
			var edges: Array[Color] = _edge_colours(_dog(fur, pose), DS)
			assert_true(edges.size() > 100, "edge pixels found")
			for surface: String in SURFACES:
				var ratios: Array[float] = []
				var low: int = 0
				for c: Color in edges:
					var r: float = _contrast(c, SURFACES[surface])
					ratios.append(r)
					if r < 1.5:
						low += 1
				ratios.sort()
				var share: float = float(low) / float(edges.size())
				assert_true(share <= 0.05, "%s %s on %s: %.1f%% of edge pixels under 1.5:1" % [fur, pose, surface, share * 100.0])
				assert_true(ratios[ratios.size() / 2] >= 3.0, "%s %s on %s: median %.2f:1" % [fur, pose, surface, ratios[ratios.size() / 2]])

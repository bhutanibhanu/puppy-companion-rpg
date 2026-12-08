## The redrawn Retriever (art-pass-1 T12): sheet contract, poses, rows, silhouette, and that only the fallback is still a placeholder.
## Reads the source PNGs directly (no import needed) and assets/dogs/sheets.json. The look itself is judged by eye in
## the owner's review (G3); these checks only stop a broken, empty or accidentally reverted sheet from passing.
extends "res://tests/test_case.gd"

const FURS: Array[String] = ["retriever_golden", "retriever_cream"]
## pose -> frame count (16x16 frames, four rows: down, left, right, up).
const FRAMES: Dictionary = {"walk": 6, "idle": 8, "happy": 6, "sleep": 12, "sit": 6, "uneasy": 4}
const ROW_DOWN: int = 0
const ROW_LEFT: int = 1
const ROW_RIGHT: int = 2
const ROW_UP: int = 3
const SHEETS_PATH: String = "res://assets/dogs/sheets.json"


func _sheets() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SHEETS_PATH))
	return parsed as Dictionary if parsed is Dictionary else {}


func _image(res_path: String) -> Image:
	var img := Image.load_from_file(ProjectSettings.globalize_path(res_path))
	return img if img != null and not img.is_empty() else null


func _frame(img: Image, row: int, col: int) -> Image:
	return img.get_region(Rect2i(col * 16, row * 16, 16, 16))


func _opaque_count(frame: Image) -> int:
	var n := 0
	for y in 16:
		for x in 16:
			if frame.get_pixel(x, y).a > 0.5:
				n += 1
	return n


## Lowest opaque pixel row of a frame, or -1.
func _bottom(frame: Image) -> int:
	for y in range(15, -1, -1):
		for x in 16:
			if frame.get_pixel(x, y).a > 0.5:
				return y
	return -1


func _same_pixels(a: Image, b: Image) -> bool:
	return a.get_data() == b.get_data()


func _flipped(frame: Image) -> Image:
	var copy: Image = frame.duplicate()
	copy.flip_x()
	return copy


func _alpha_mask(frame: Image) -> PackedByteArray:
	var mask := PackedByteArray()
	for y in 16:
		for x in 16:
			mask.append(1 if frame.get_pixel(x, y).a > 0.5 else 0)
	return mask


func test_sheets_json_lists_all_six_poses_for_both_retriever_furs() -> void:
	var furs: Dictionary = _sheets().get("furs", {})
	for fur in FURS:
		assert_true(furs.has(fur), fur)
		var entry: Dictionary = furs.get(fur, {})
		for pose in FRAMES:
			assert_true(entry.has(pose), "%s %s" % [fur, pose])
			if entry.has(pose):
				assert_true(FileAccess.file_exists(entry[pose]), "%s exists" % entry[pose])
				assert_false("PLACEHOLDER" in String(entry[pose]), "the Retriever no longer uses a placeholder file: " + String(entry[pose]))


func test_every_retriever_sheet_has_the_contract_size_four_rows_and_no_empty_frame() -> void:
	var furs: Dictionary = _sheets().get("furs", {})
	for fur in FURS:
		var entry: Dictionary = furs.get(fur, {})
		for pose: String in FRAMES:
			if not entry.has(pose):
				continue
			var img := _image(entry[pose])
			assert_true(img != null, "%s %s loads" % [fur, pose])
			if img == null:
				continue
			assert_eq(img.get_size(), Vector2i(16 * (FRAMES[pose] as int), 64), "%s %s size" % [fur, pose])
			for row in 4:
				for col in (FRAMES[pose] as int):
					assert_true(_opaque_count(_frame(img, row, col)) >= 20, "%s %s row %d frame %d has a body" % [fur, pose, row, col])


func test_the_four_facings_differ_and_right_is_the_declared_mirror_of_left() -> void:
	var furs: Dictionary = _sheets().get("furs", {})
	for fur in FURS:
		var entry: Dictionary = furs.get(fur, {})
		for pose: String in FRAMES:
			if not entry.has(pose):
				continue
			var img := _image(entry[pose])
			if img == null:
				continue
			for col in (FRAMES[pose] as int):
				var down := _frame(img, ROW_DOWN, col)
				var left := _frame(img, ROW_LEFT, col)
				var right := _frame(img, ROW_RIGHT, col)
				var up := _frame(img, ROW_UP, col)
				var where := "%s %s frame %d" % [fur, pose, col]
				assert_false(_same_pixels(down, left), where + ": down differs from left")
				assert_false(_same_pixels(down, up), where + ": down differs from up")
				assert_false(_same_pixels(left, up), where + ": left differs from up")
				assert_true(_same_pixels(right, _flipped(left)), where + ": right is the horizontal mirror of left (declared)")


func test_walk_and_idle_keep_the_feet_on_one_line() -> void:
	var furs: Dictionary = _sheets().get("furs", {})
	for fur in FURS:
		var entry: Dictionary = furs.get(fur, {})
		for pose in ["walk", "idle"]:
			var img := _image(entry.get(pose, ""))
			if img == null:
				continue
			for row in 4:
				var lo := 99
				var hi := -1
				for col in (FRAMES[pose] as int):
					var b := _bottom(_frame(img, row, col))
					lo = mini(lo, b)
					hi = maxi(hi, b)
				assert_true(hi - lo <= 1, "%s %s row %d: lowest pixel moves %d..%d" % [fur, pose, row, lo, hi])


func test_the_retriever_silhouette_is_not_the_shiba_placeholder() -> void:
	var furs: Dictionary = _sheets().get("furs", {})
	var shiba := _image(String(_sheets().get("fallback", {}).get("idle", "")))
	assert_true(shiba != null, "the Shiba fallback sheet loads")
	if shiba == null:
		return
	for fur in FURS:
		var img := _image(furs.get(fur, {}).get("idle", ""))
		if img == null:
			continue
		for row in 4:
			assert_false(_alpha_mask(_frame(img, row, 0)) == _alpha_mask(_frame(shiba, row, 0)), "%s idle row %d silhouette differs from the Shiba" % [fur, row])


## Opaque bounding box size of a frame (width, height).
func _extent(frame: Image) -> Vector2i:
	var x0 := 99
	var x1 := -1
	var y0 := 99
	var y1 := -1
	for y in 16:
		for x in 16:
			if frame.get_pixel(x, y).a > 0.5:
				x0 = mini(x0, x)
				x1 = maxi(x1, x)
				y0 = mini(y0, y)
				y1 = maxi(y1, y)
	return Vector2i(x1 - x0 + 1, y1 - y0 + 1) if x1 >= 0 else Vector2i.ZERO


## Owner's G3 note: the rear-facing sleep pose must read as lying down (it first stood up like a bell). Lying means
## wider than tall in every facing and every frame, and no taller than the standing pose's body.
func test_every_sleep_frame_is_lying_down_wider_than_tall_in_all_four_facings() -> void:
	var furs: Dictionary = _sheets().get("furs", {})
	for fur in FURS:
		var img := _image(furs.get(fur, {}).get("sleep", ""))
		if img == null:
			continue
		for row in 4:
			for col in (FRAMES["sleep"] as int):
				var size := _extent(_frame(img, row, col))
				assert_true(size.x > size.y, "%s sleep row %d frame %d is wider than tall (%s)" % [fur, row, col, size])
				assert_true(size.y <= 11, "%s sleep row %d frame %d stays low (%s)" % [fur, row, col, size])


func test_golden_and_cream_are_different_furs_of_the_same_drawing() -> void:
	var furs: Dictionary = _sheets().get("furs", {})
	for pose: String in FRAMES:
		var golden := _image(furs.get("retriever_golden", {}).get(pose, ""))
		var cream := _image(furs.get("retriever_cream", {}).get(pose, ""))
		if golden == null or cream == null:
			continue
		assert_false(_same_pixels(golden, cream), pose + ": the two furs have different colours")
		assert_eq(golden.get_size(), cream.get_size(), pose + ": same sheet size")
		assert_true(_alpha_mask(golden) == _alpha_mask(cream), pose + ": same drawing (same silhouette), only the fur colour differs")


## art-completion: Corgi, Beagle and Cooper are drawn now (tests/art/test_breed_sheets.gd); only the fallback is still a labelled
## placeholder (shown for an unknown fur id or an unlisted NPC dog).
func test_only_the_fallback_is_still_a_labelled_placeholder() -> void:
	var data := _sheets()
	var fallback: Dictionary = data.get("fallback", {})
	for pose in ["walk", "idle", "happy", "sleep"]:
		assert_true("PLACEHOLDER" in String(fallback.get(pose, "")), "the fallback stays labelled: " + String(fallback.get(pose, "")))
	var entries: Array = (data.get("furs", {}) as Dictionary).values() + (data.get("npc_dogs", {}) as Dictionary).values()
	assert_eq(entries.size(), 7, "six furs and Cooper")
	for entry: Dictionary in entries:
		for pose: String in FRAMES:
			assert_false("PLACEHOLDER" in String(entry.get(pose, "")), "drawn for this game: " + String(entry.get(pose, "")))

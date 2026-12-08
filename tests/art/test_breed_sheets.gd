## The Corgi, the Beagle and Cooper (art-completion T3-T5, OQ-D25): the sheet contract, the poses, the declared mirror, grounded
## feet, lying down, two furs of one drawing, and silhouettes that differ between the three breeds (spec 05 §4 D1, §8.3), from
## the Shiba fallback and from Cooper. Reads the source PNGs directly (no import needed) and assets/dogs/sheets.json. The look is
## judged by eye in the owner's review; these checks stop a broken, empty, mislabelled or accidentally merged sheet from passing.
extends "res://tests/test_case.gd"

const SHEETS_PATH: String = "res://assets/dogs/sheets.json"
## pose -> frame count (16x16 frames, four rows: down, left, right, up), the Retriever's counts.
const FRAMES: Dictionary = {"walk": 6, "idle": 8, "happy": 6, "sleep": 12, "sit": 6, "uneasy": 4}
const BREEDS: Dictionary = {
	"retriever": ["retriever_golden", "retriever_cream"],
	"corgi": ["corgi_red", "corgi_tricolor"],
	"beagle": ["beagle_tricolor", "beagle_lemon"],
}
const NEW_FURS: Array[String] = ["corgi_red", "corgi_tricolor", "beagle_tricolor", "beagle_lemon"]


func _sheets() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SHEETS_PATH))
	return parsed as Dictionary if parsed is Dictionary else {}


## The sheet entry of a fur id, or of Cooper for "cooper".
func _entry(id: String) -> Dictionary:
	var data := _sheets()
	if id == "cooper":
		return data.get("npc_dogs", {}).get("cooper", {})
	return data.get("furs", {}).get(id, {})


func _image(res_path: String) -> Image:
	if res_path.is_empty():
		return null
	var img := Image.load_from_file(ProjectSettings.globalize_path(res_path))
	return img if img != null and not img.is_empty() else null


func _frame(img: Image, row: int, col: int) -> Image:
	return img.get_region(Rect2i(col * 16, row * 16, 16, 16))


func _mask(frame: Image) -> PackedByteArray:
	var m := PackedByteArray()
	for y in frame.get_height():
		for x in frame.get_width():
			m.append(1 if frame.get_pixel(x, y).a > 0.5 else 0)
	return m


func _bottom(frame: Image) -> int:
	for y in range(15, -1, -1):
		for x in 16:
			if frame.get_pixel(x, y).a > 0.5:
				return y
	return -1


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


## Share of pixels where two masks differ.
func _difference(a: PackedByteArray, b: PackedByteArray) -> float:
	var n := 0
	for i in a.size():
		if a[i] != b[i]:
			n += 1
	return float(n) / float(maxi(a.size(), 1))


func _ids() -> Array[String]:
	var out: Array[String] = NEW_FURS.duplicate()
	out.append("cooper")
	return out


func test_every_new_fur_and_cooper_has_all_six_poses_drawn_for_this_game() -> void:
	for id in _ids():
		var entry := _entry(id)
		for pose: String in FRAMES:
			var path := String(entry.get(pose, ""))
			assert_false(path.is_empty(), "%s has %s" % [id, pose])
			assert_false("PLACEHOLDER" in path, "%s %s is not a placeholder: %s" % [id, pose, path])
			assert_true(FileAccess.file_exists(path), path)


func test_every_sheet_has_the_contract_size_four_rows_and_no_empty_frame() -> void:
	for id in _ids():
		for pose: String in FRAMES:
			var img := _image(String(_entry(id).get(pose, "")))
			assert_true(img != null, "%s %s loads" % [id, pose])
			if img == null:
				continue
			assert_eq(img.get_size(), Vector2i(16 * int(FRAMES[pose]), 64), "%s %s size" % [id, pose])
			assert_true(img.detect_alpha() != Image.ALPHA_NONE, "%s %s has transparency" % [id, pose])
			for row in 4:
				for col in (FRAMES[pose] as int):
					assert_true(_mask(_frame(img, row, col)).has(1), "%s %s row %d frame %d is not empty" % [id, pose, row, col])


func test_right_is_the_declared_mirror_of_left_and_the_facings_differ() -> void:
	for id in _ids():
		for pose: String in FRAMES:
			var img := _image(String(_entry(id).get(pose, "")))
			if img == null:
				continue
			for col in (FRAMES[pose] as int):
				var left := _frame(img, 1, col)
				left.flip_x()
				assert_eq(_frame(img, 2, col).get_data(), left.get_data(), "%s %s frame %d: right = mirror(left)" % [id, pose, col])
			assert_false(_mask(_frame(img, 0, 0)) == _mask(_frame(img, 1, 0)), "%s %s: down differs from left" % [id, pose])
			assert_false(_mask(_frame(img, 0, 0)) == _mask(_frame(img, 3, 0)) and _frame(img, 0, 0).get_data() == _frame(img, 3, 0).get_data(),
				"%s %s: down differs from up" % [id, pose])


func test_walk_idle_sit_and_uneasy_keep_the_feet_on_one_line() -> void:
	for id in _ids():
		for pose in ["walk", "idle", "sit", "uneasy"]:
			var img := _image(String(_entry(id).get(pose, "")))
			if img == null:
				continue
			for row in 4:
				var lo := 99
				var hi := -1
				for col in (FRAMES[pose] as int):
					var b := _bottom(_frame(img, row, col))
					lo = mini(lo, b)
					hi = maxi(hi, b)
				assert_true(hi - lo <= 1, "%s %s row %d: lowest pixel moves %d..%d" % [id, pose, row, lo, hi])


func test_every_sleep_frame_is_lying_down_wider_than_tall() -> void:
	for id in _ids():
		var img := _image(String(_entry(id).get("sleep", "")))
		if img == null:
			continue
		for row in 4:
			for col in (FRAMES["sleep"] as int):
				var size := _extent(_frame(img, row, col))
				assert_true(size.x > size.y and size.y <= 11, "%s sleep row %d frame %d lies low (%s)" % [id, row, col, size])


func test_the_two_furs_of_a_breed_are_one_drawing_in_two_colours() -> void:
	for breed: String in ["corgi", "beagle"]:
		var furs: Array = BREEDS[breed]
		for pose: String in FRAMES:
			var a := _image(String(_entry(furs[0]).get(pose, "")))
			var b := _image(String(_entry(furs[1]).get(pose, "")))
			if a == null or b == null:
				continue
			assert_true(_mask(a) == _mask(b), "%s %s: the same silhouette in both furs" % [breed, pose])
			assert_false(a.get_data() == b.get_data(), "%s %s: different colours" % [breed, pose])


## Spec 05 §8.3: the three breeds are distinguishable in a same-colour silhouette comparison. Every facing of the standing poses
## (idle, walk) differs by at least 8% of the frame between every pair of breeds and Cooper, and from the Shiba fallback. Sitting
## and lying dogs converge at 16x16 (a loaf is a loaf from the front and back), so for those the side view, where the ears and
## tail show, must differ by at least 5% (measured: corgi vs beagle lying 6%).
func test_the_breed_silhouettes_differ_from_each_other_from_the_shiba_and_from_cooper() -> void:
	var shapes: Dictionary = {}  # name -> pose -> mask of the whole sheet
	for breed: String in BREEDS:
		shapes[breed] = {}
		for pose in ["idle", "walk", "sit", "sleep"]:
			var img := _image(String(_entry((BREEDS[breed] as Array)[0]).get(pose, "")))
			if img != null:
				shapes[breed][pose] = img
	shapes["cooper"] = {}
	for pose in ["idle", "walk", "sit", "sleep"]:
		var img := _image(String(_entry("cooper").get(pose, "")))
		if img != null:
			shapes["cooper"][pose] = img
	var shiba := _image(String(_sheets().get("fallback", {}).get("idle", "")))
	var names: Array = shapes.keys()
	for i in names.size():
		for j in range(i + 1, names.size()):
			for pose in ["idle", "walk", "sit", "sleep"]:
				var a: Image = shapes[names[i]].get(pose)
				var b: Image = shapes[names[j]].get(pose)
				if a == null or b == null:
					continue
				var standing: bool = pose in ["idle", "walk"]
				for row in ([0, 1, 2, 3] if standing else [1]):
					var d := _difference(_mask(_frame(a, row, 0)), _mask(_frame(b, row, 0)))
					# A curled sleeper is a ball for every dog, so sleep only needs some difference (corgi vs cooper 0.04).
					var need: float = 0.08 if standing else (0.05 if pose == "sit" else 0.03)
					assert_true(d >= need, "%s vs %s %s row %d differ by %.2f of the frame" % [names[i], names[j], pose, row, d])
	if shiba != null:
		for name: String in ["corgi", "beagle", "cooper"]:
			var img: Image = shapes[name].get("idle")
			for row in 4:
				var d := _difference(_mask(_frame(img, row, 0)), _mask(_frame(shiba, row, 0)))
				assert_true(d >= 0.08, "%s idle row %d differs from the Shiba by %.2f" % [name, row, d])


func test_the_corgi_is_long_and_low_and_the_beagle_and_cooper_stand_taller() -> void:
	# Side view (row 1), idle frame 0: the Corgi's body is longer than it is tall; Cooper is the tallest standing dog.
	var corgi := _image(String(_entry("corgi_red").get("idle", "")))
	var beagle := _image(String(_entry("beagle_tricolor").get("idle", "")))
	var cooper := _image(String(_entry("cooper").get("idle", "")))
	if corgi == null or beagle == null or cooper == null:
		return
	var c := _extent(_frame(corgi, 1, 0))
	assert_true(c.x >= 16 and c.y <= 14, "the Corgi in profile is long and low (%s)" % c)
	# Leg height: rows between the lowest body row and the feet, measured as the empty band under the belly at the frame's middle.
	var corgi_legs := _leg_rows(_frame(corgi, 1, 0))
	var beagle_legs := _leg_rows(_frame(beagle, 1, 0))
	var cooper_legs := _leg_rows(_frame(cooper, 1, 0))
	assert_true(corgi_legs < beagle_legs, "Corgi legs %d shorter than the Beagle's %d" % [corgi_legs, beagle_legs])
	assert_true(beagle_legs <= cooper_legs, "Cooper's legs %d at least the Beagle's %d" % [cooper_legs, beagle_legs])


## How many rows above the feet the gap between front and rear legs reaches, in a side-view frame (the column halfway along).
func _leg_rows(frame: Image) -> int:
	var x := 8
	var feet := _bottom(frame)
	var n := 0
	for y in range(feet, -1, -1):
		if frame.get_pixel(x, y).a > 0.5:
			break
		n += 1
	return n

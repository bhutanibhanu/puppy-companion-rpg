## world-m1 T7: CameraFraming pure math (bounds, pixel-rounded center, integer zoom validation,
## fitting with a margin, best integer zoom). Table-driven, no nodes.
## View sizes use the 480x270 base resolution, which is 480x270 / 240x135 / 160x90 at zoom 1/2/3.
extends "res://tests/test_case.gd"

const CameraFraming := preload("res://scripts/world/camera_framing.gd")

const VIEW: Vector2 = Vector2(480, 270)


func _pts(list: Array) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for p: Vector2 in list:
		out.append(p)
	return out


func test_bounds_of() -> void:
	# [points, expected Rect2, label]
	var cases: Array = [
		[[], Rect2(), "empty"],
		[[Vector2(5, 7)], Rect2(5, 7, 0, 0), "single point"],
		[[Vector2(0, 0), Vector2(3, 0)], Rect2(0, 0, 3, 0), "two on a row"],
		[[Vector2(10, -4), Vector2(-6, 8), Vector2(2, 2)], Rect2(-6, -4, 16, 12), "negative, unordered"],
	]
	for c: Array in cases:
		assert_eq(CameraFraming.bounds_of(_pts(c[0])), c[1], c[2])


func test_center_of() -> void:
	# [points, expected center, label]. Vector2.round() rounds halves away from zero.
	var cases: Array = [
		[[], Vector2.ZERO, "empty -> ZERO"],
		[[Vector2(12, 34)], Vector2(12, 34), "single point"],
		[[Vector2(12.4, 33.6)], Vector2(12, 34), "single point is rounded"],
		[[Vector2(0, 0), Vector2(3, 0)], Vector2(2, 0), "1.5 rounds up to 2"],
		[[Vector2(0, 0), Vector2(1, 1)], Vector2(1, 1), "0.5 rounds away from zero"],
		[[Vector2(-3, 0), Vector2(0, 0)], Vector2(-2, 0), "-1.5 rounds away from zero to -2"],
		[[Vector2(-10, -20), Vector2(10, 20)], Vector2(0, 0), "symmetric around origin"],
		[[Vector2(-40, 8), Vector2(-20, 24), Vector2(-30, 40)], Vector2(-30, 24), "negative bbox"],
		[[Vector2(0, 0), Vector2(100, 0), Vector2(1, 0)], Vector2(50, 0), "bbox center, not mean"],
	]
	for c: Array in cases:
		assert_eq(CameraFraming.center_of(_pts(c[0])), c[1], c[2])


func test_max_zoom_is_three() -> void:
	assert_eq(CameraFraming.MAX_ZOOM, 3)


func test_is_valid_zoom() -> void:
	# [value, expected, label]
	var cases: Array = [
		[1, true, "1"],
		[2, true, "2"],
		[3, true, "3 (MAX_ZOOM)"],
		[0, false, "0"],
		[4, false, "4 (above MAX_ZOOM)"],
		[-1, false, "-1"],
		[2.0, false, "float 2.0"],
		[1.0, false, "float 1.0"],
		["2", false, "string \"2\""],
		[null, false, "null"],
		[Vector2(2, 2), false, "Vector2"],
	]
	for c: Array in cases:
		assert_eq(CameraFraming.is_valid_zoom(c[0]), c[1], c[2])


func test_fits() -> void:
	# [points, view_size, zoom, margin, expected, label]
	var cases: Array = [
		[[], VIEW, 1, 0.0, true, "empty fits"],
		[[], VIEW, 3, 1000.0, true, "empty fits even with a huge margin"],
		[[Vector2(5, 5)], VIEW, 3, 0.0, true, "single point"],
		[[Vector2(0, 0), Vector2(480, 270)], VIEW, 1, 0.0, true, "box exactly the view fits"],
		[[Vector2(0, 0), Vector2(481, 270)], VIEW, 1, 0.0, false, "one px wider does not fit"],
		[[Vector2(0, 0), Vector2(480, 271)], VIEW, 1, 0.0, false, "one px taller does not fit"],
		[[Vector2(0, 0), Vector2(240, 135)], VIEW, 2, 0.0, true, "exact at zoom 2"],
		[[Vector2(0, 0), Vector2(241, 135)], VIEW, 2, 0.0, false, "one px over at zoom 2"],
		[[Vector2(0, 0), Vector2(160, 90)], VIEW, 3, 0.0, true, "exact at zoom 3"],
		[[Vector2(0, 0), Vector2(160, 91)], VIEW, 3, 0.0, false, "one px over at zoom 3"],
		[[Vector2(-80, -45), Vector2(80, 45)], VIEW, 3, 0.0, true, "negative coords, exact at zoom 3"],
		[[Vector2(0, 0), Vector2(140, 70)], VIEW, 3, 10.0, true, "margin 10 makes 160x90: fits"],
		[[Vector2(0, 0), Vector2(140, 70)], VIEW, 3, 10.5, false, "margin 10.5 makes 161x91: no"],
		[[Vector2(0, 0), Vector2(100, 50)], VIEW, 3, 0.0, true, "fits without margin"],
		[[Vector2(0, 0), Vector2(100, 50)], VIEW, 3, 30.0, false, "margin pushes it out"],
		[[Vector2(5, 5)], VIEW, 3, 45.0, true, "point with margin 45 is 90x90: fits 160x90"],
		[[Vector2(5, 5)], VIEW, 3, 46.0, false, "point with margin 46 is 92 tall: no"],
		[[Vector2(5, 5)], VIEW, 0, 0.0, false, "zoom 0 invalid"],
		[[Vector2(5, 5)], VIEW, 4, 0.0, false, "zoom 4 invalid"],
		[[Vector2(5, 5)], VIEW, -1, 0.0, false, "zoom -1 invalid"],
		[[], VIEW, 0, 0.0, false, "invalid zoom beats empty"],
	]
	for c: Array in cases:
		assert_eq(CameraFraming.fits(_pts(c[0]), c[1], c[2], c[3]), c[4], c[5])


func test_fits_default_margin_is_zero() -> void:
	assert_true(CameraFraming.fits(_pts([Vector2(0, 0), Vector2(160, 90)]), VIEW, 3))
	assert_false(CameraFraming.fits(_pts([Vector2(0, 0), Vector2(161, 90)]), VIEW, 3))


func test_best_zoom() -> void:
	# [points, view_size, max_zoom, margin, expected, label]
	var cases: Array = [
		[[], VIEW, 3, 0.0, 3, "empty -> MAX_ZOOM"],
		[[Vector2(10, 10)], VIEW, 3, 0.0, 3, "single point -> 3"],
		[[Vector2(0, 0), Vector2(100, 60)], VIEW, 3, 0.0, 3, "100x60 -> 3"],
		[[Vector2(0, 0), Vector2(160, 90)], VIEW, 3, 0.0, 3, "exactly 160x90 -> 3"],
		[[Vector2(0, 0), Vector2(161, 90)], VIEW, 3, 0.0, 2, "161x90 -> 2"],
		[[Vector2(0, 0), Vector2(200, 60)], VIEW, 3, 0.0, 2, "200x60 -> 2"],
		[[Vector2(0, 0), Vector2(240, 135)], VIEW, 3, 0.0, 2, "exactly 240x135 -> 2"],
		[[Vector2(0, 0), Vector2(300, 60)], VIEW, 3, 0.0, 1, "300x60 -> 1"],
		[[Vector2(0, 0), Vector2(100, 200)], VIEW, 3, 0.0, 1, "tall 100x200 -> 1"],
		[[Vector2(0, 0), Vector2(600, 60)], VIEW, 3, 0.0, 1, "nothing fits -> 1"],
		[[Vector2(-50, -30), Vector2(50, 30)], VIEW, 3, 0.0, 3, "negative coords -> 3"],
		[[Vector2(0, 0), Vector2(100, 60)], VIEW, 3, 20.0, 2, "margin 20 (140x100) -> 2"],
		[[Vector2(0, 0), Vector2(100, 60)], VIEW, 3, 80.0, 1, "margin 80 (260x220) -> 1"],
		[[Vector2(0, 0), Vector2(100, 60)], VIEW, 2, 0.0, 2, "max_zoom 2 caps"],
		[[Vector2(0, 0), Vector2(100, 60)], VIEW, 1, 0.0, 1, "max_zoom 1 caps"],
		[[Vector2(0, 0), Vector2(100, 60)], VIEW, 10, 0.0, 3, "max_zoom above MAX_ZOOM -> 3"],
		[[Vector2(0, 0), Vector2(100, 60)], VIEW, 0, 0.0, 1, "max_zoom 0 -> 1"],
		[[Vector2(0, 0), Vector2(100, 60)], VIEW, -2, 0.0, 1, "negative max_zoom -> 1"],
	]
	for c: Array in cases:
		assert_eq(CameraFraming.best_zoom(_pts(c[0]), c[1], c[2], c[3]), c[4], c[5])


func test_best_zoom_defaults() -> void:
	assert_eq(CameraFraming.best_zoom(_pts([Vector2(0, 0), Vector2(100, 60)]), VIEW), 3)
	assert_eq(CameraFraming.best_zoom(_pts([Vector2(0, 0), Vector2(200, 60)]), VIEW), 2)
	assert_eq(CameraFraming.best_zoom(_pts([Vector2(0, 0), Vector2(400, 60)]), VIEW), 1)

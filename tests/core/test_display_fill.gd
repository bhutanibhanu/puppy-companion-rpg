## display-fill (D-037): aspect "expand" with integer scaling, the boot window fit, and the camera
## following viewport size changes. Headless, so the resize cases drive a SubViewport, the same
## signal (Viewport.size_changed) the root window emits when it is resized or goes fullscreen.
extends "res://tests/test_case.gd"

const FollowCamera := preload("res://scripts/core/follow_camera.gd")
const WindowFit := preload("res://scripts/core/window_fit.gd")

const BASE := Vector2i(480, 270)
const HOUSE_PX := Rect2(0, 0, 224, 160)
const NEIGHBORHOOD_PX := Rect2(0, 0, 768, 448)  # world-m1's 48x28 map

var _host: SubViewport = null


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _frames(n: int) -> void:
	for i: int in n:
		await _tree().process_frame


## A SubViewport of `size` in the tree with a FollowCamera on a Node2D target inside it.
func _camera_in_viewport(size: Vector2i) -> FollowCamera:
	_host = SubViewport.new()
	_host.size = size
	_tree().root.add_child(_host)
	var target := Node2D.new()
	target.name = "Target"
	_host.add_child(target)
	var camera := FollowCamera.new()
	target.add_child(camera)
	camera.follow(target)
	return camera


func _cleanup() -> void:
	if is_instance_valid(_host):
		_host.queue_free()
	await _tree().process_frame


func _limits(camera: FollowCamera) -> Rect2i:
	return Rect2i(camera.limit_left, camera.limit_top,
			camera.limit_right - camera.limit_left, camera.limit_bottom - camera.limit_top)


# --- Project settings ---

func test_stretch_expands_and_keeps_integer_scaling_and_the_base() -> void:
	assert_eq(ProjectSettings.get_setting("display/window/stretch/aspect"), "expand")
	assert_eq(ProjectSettings.get_setting("display/window/stretch/scale_mode"), "integer")
	assert_eq(ProjectSettings.get_setting("display/window/stretch/mode"), "viewport")
	assert_eq(WindowFit.base_size(), BASE, "base resolution unchanged")


# --- WindowFit ---

func test_best_scale_table() -> void:
	var cases: Array = [
		# [usable, fraction, expected, why]
		[Vector2i(3024, 1754), 0.9, 5, "14-inch Retina usable area (2x): 2400x1350 px"],
		[Vector2i(1920, 1050), 0.9, 3, "1080p with a menu bar: 1440x810"],
		[Vector2i(3840, 2100), 0.9, 7, "4K at 1x: 3360x1890"],
		[Vector2i(2560, 1560), 0.9, 4, "16:10 1440p: height-limited"],
		[Vector2i(960, 540), 1.0, 2, "exact fit at fraction 1 counts"],
		[Vector2i(959, 540), 1.0, 1, "one pixel short drops a step"],
		[Vector2i(400, 200), 0.9, 1, "smaller than the base still returns 1"],
		[Vector2i(0, 0), 0.9, 1, "empty screen returns 1"],
	]
	for c: Array in cases:
		assert_eq(WindowFit.best_scale(BASE, c[0], c[1]), c[2], c[3])
	assert_eq(WindowFit.best_scale(Vector2i(0, 270), Vector2i(1920, 1080)), 1, "bad base returns 1")


func test_plan_leaves_chosen_sizes_and_tiny_screens_alone() -> void:
	var configured := Vector2i(1440, 810)
	assert_eq(WindowFit.configured_size(), configured, "project override")
	assert_eq(WindowFit.plan(configured, configured, Vector2i(3024, 1754), BASE), 5, "default launch on a 2x MacBook")
	assert_eq(WindowFit.plan(configured, configured, Vector2i(1920, 1050), BASE), 3, "default launch on 1080p")
	assert_eq(WindowFit.plan(Vector2i(960, 540), configured, Vector2i(3024, 1754), BASE), 0,
			"--resolution 960x540 is kept")
	assert_eq(WindowFit.plan(configured, configured, Vector2i(479, 900), BASE), 0, "too narrow for 1x")
	assert_eq(WindowFit.plan(configured, configured, Vector2i(900, 269), BASE), 0, "too short for 1x")
	assert_eq(WindowFit.plan(configured, configured, BASE, BASE), 1, "exactly 1x still fits")
	assert_eq(WindowFit.plan(configured, configured, Vector2i(1920, 1080), Vector2i(0, 270)), 0, "bad base")


func test_plan_lands_on_whole_real_pixels() -> void:
	var configured := Vector2i(1440, 810)
	# A 1x 1080p monitor beside a 2x MacBook reports 3840x2160 units (measured 2026-11-10).
	var ext_usable := Vector2i(3840, 2100)
	assert_eq(WindowFit.best_scale(BASE, ext_usable), 7, "7x in units would be 3.5 real pixels")
	assert_eq(WindowFit.plan(configured, configured, ext_usable, BASE, 2), 6, "rounded to 6x = 3 real pixels")
	assert_eq(WindowFit.plan(configured, configured, Vector2i(3024, 1754), BASE, 1), 5, "Retina screen unchanged")
	assert_eq(WindowFit.plan(configured, configured, Vector2i(1200, 700), BASE, 2), 2, "smallest whole step")
	assert_eq(WindowFit.plan(configured, configured, Vector2i(900, 600), BASE, 2), 0, "can't hold 1 real px per art px")
	assert_eq(WindowFit.plan(configured, configured, ext_usable, BASE, 0), 7, "a bad ratio counts as 1")


func test_opt_out_flag() -> void:
	assert_eq(WindowFit.NO_FIT_ARG, "--no-window-fit")
	assert_true(WindowFit.opted_out(PackedStringArray(["--no-window-fit"])), "flag alone")
	assert_true(WindowFit.opted_out(PackedStringArray(["tests/core", "--no-window-fit"])), "among other user args")
	assert_false(WindowFit.opted_out(PackedStringArray()), "no user args")
	assert_false(WindowFit.opted_out(PackedStringArray(["--no-window-fitx", "no-window-fit"])), "exact match only")


func test_fit_skips_headless_and_null() -> void:
	var before: Vector2i = _tree().root.size
	assert_eq(WindowFit.fit(null), 0, "null window")
	assert_eq(WindowFit.fit(_tree().root), 0, "headless display is skipped")
	assert_eq(_tree().root.size, before, "headless window untouched")


# --- FollowCamera on resize ---

func test_map_constants_match_the_real_maps() -> void:
	for pair: Array in [["res://data/maps/house.json", HOUSE_PX], ["res://data/maps/neighborhood.json", NEIGHBORHOOD_PX]]:
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(pair[0]))
		assert_true(data is Dictionary, "%s parses" % pair[0])
		if data is Dictionary:
			var rows: Array = data["rows"]
			var px := Rect2(0, 0, (rows[0] as String).length() * 16, rows.size() * 16)
			assert_eq(px, pair[1], "%s size in pixels" % pair[0])


func test_limits_for_a_16_10_view() -> void:
	var tall := Vector2(480, 311)  # 3024x1964 fullscreen at 6x, aspect expand
	assert_eq(FollowCamera.compute_limits(HOUSE_PX, tall), Rect2i(-128, -76, 480, 311), "house centered")
	assert_eq(FollowCamera.compute_limits(NEIGHBORHOOD_PX, tall), Rect2i(0, 0, 768, 448), "map edges")
	var wide := Vector2(483, 270)
	assert_eq(FollowCamera.compute_limits(HOUSE_PX, wide), Rect2i(-130, -55, 483, 270), "odd width")


func test_camera_limits_follow_viewport_resizes() -> void:
	var camera: FollowCamera = _camera_in_viewport(BASE)
	camera.set_map_rect(HOUSE_PX)
	assert_eq(_limits(camera), FollowCamera.compute_limits(HOUSE_PX, Vector2(BASE)), "base view")
	for size: Vector2i in [Vector2i(480, 311), Vector2i(480, 300), Vector2i(640, 270), BASE]:
		_host.size = size
		assert_eq(camera.get_view_size(), Vector2(size), "view size follows the viewport %s" % [size])
		assert_eq(_limits(camera), FollowCamera.compute_limits(HOUSE_PX, Vector2(size)),
				"limits recomputed for %s" % [size])
	camera.set_map_rect(NEIGHBORHOOD_PX)
	camera.get_parent().position = Vector2(760, 440)
	_host.size = Vector2i(480, 311)
	await _frames(2)
	# camera-fix (D-180): an odd view axis carries the 1/64 px snap offset on top of the clamp.
	assert_eq(camera.get_screen_center_position(),
			FollowCamera.compute_position(Vector2(760, 440), NEIGHBORHOOD_PX, Vector2(480, 311))
			+ FollowCamera.compute_snap_offset(Vector2(480, 311), Vector2.ONE),
			"engine clamps to the bottom-right corner of the taller view")
	await _cleanup()


func test_resize_respects_zoom() -> void:
	var camera: FollowCamera = _camera_in_viewport(BASE)
	camera.zoom = Vector2(2, 2)
	camera.set_map_rect(HOUSE_PX)
	# 240x135 zoomed: the 160 px tall house is taller than the view, so y uses the map edges.
	assert_eq(_limits(camera), FollowCamera.compute_limits(HOUSE_PX, Vector2(240, 135)), "zoomed base view")
	# 480x340 -> 240x170 zoomed: now the house is shorter than the view, so y is centered.
	_host.size = Vector2i(480, 340)
	assert_eq(_limits(camera), FollowCamera.compute_limits(HOUSE_PX, Vector2(240, 170)), "zoomed resized view")
	assert_eq(_limits(camera), Rect2i(-8, -5, 240, 170), "the zoomed numbers")
	await _cleanup()


func test_resize_never_steals_the_current_camera() -> void:
	var camera: FollowCamera = _camera_in_viewport(BASE)
	camera.set_map_rect(HOUSE_PX)
	var other := Camera2D.new()
	_host.add_child(other)
	other.make_current()
	assert_false(camera.is_current(), "other camera took over")
	_host.size = Vector2i(480, 311)
	assert_false(camera.is_current(), "resize did not make the follow camera current")
	assert_true(other.is_current(), "other camera still current")
	assert_eq(_limits(camera), FollowCamera.compute_limits(HOUSE_PX, Vector2(480, 311)), "limits still updated")
	await _cleanup()


func test_resize_before_a_map_is_a_no_op() -> void:
	var camera: FollowCamera = _camera_in_viewport(BASE)
	var before: Rect2i = _limits(camera)
	_host.size = Vector2i(480, 311)
	assert_eq(_limits(camera), before, "no map rect: limits untouched")
	await _cleanup()


func test_entering_a_differently_sized_viewport_recomputes_limits() -> void:
	var camera: FollowCamera = _camera_in_viewport(BASE)
	camera.set_map_rect(HOUSE_PX)
	assert_eq(_limits(camera), FollowCamera.compute_limits(HOUSE_PX, Vector2(BASE)), "first viewport")
	var other := SubViewport.new()
	other.size = Vector2i(480, 311)
	_tree().root.add_child(other)
	var target := Node2D.new()
	other.add_child(target)
	camera.follow(target)
	assert_eq(_limits(camera), FollowCamera.compute_limits(HOUSE_PX, Vector2(480, 311)),
			"limits match the new viewport at once, without a resize")
	other.queue_free()
	await _cleanup()


func test_reparenting_keeps_one_connection() -> void:
	var camera: FollowCamera = _camera_in_viewport(BASE)
	var second := Node2D.new()
	_host.add_child(second)
	camera.follow(second)
	camera.follow(_host.get_node("Target"))
	var count: int = 0
	for c: Dictionary in _host.size_changed.get_connections():
		if c["callable"].get_object() == camera:
			count += 1
	assert_eq(count, 1, "one size_changed connection after two reparents")
	camera.get_parent().remove_child(camera)
	count = 0
	for c: Dictionary in _host.size_changed.get_connections():
		if c["callable"].get_object() == camera:
			count += 1
	assert_eq(count, 0, "disconnected when out of the tree")
	camera.free()
	await _cleanup()

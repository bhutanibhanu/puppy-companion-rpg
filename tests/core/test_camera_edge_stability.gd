## camera-fix (spec 11 lane 1, D-180): the view must not jump when the camera is clamped at a map
## edge. Root cause (docs/features/camera-fix/root-cause.md): with an odd viewport dimension the
## renderer snaps the canvas origin with ceil(p) (renderer_viewport.cpp, _canvas_get_transform),
## and Camera2D's bottom/right clamp leaves float32 error around a whole pixel, so -146.999969
## (the fullscreen 480x301 view at the neighborhood's south edge) is drawn at -146 for one frame.
##
## The engine's snap is not observable headless, so `engine_snap()` models it from the source
## (checked against rendered frames by renderer_probe.gd). Every assertion is on the snapped
## canvas origin in viewport pixels (through the whole zoom transform) of a CLAMPED axis only.
extends "res://tests/test_case.gd"

const FollowCamera := preload("res://scripts/core/follow_camera.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

const NEIGHBORHOOD_PX := Rect2(0, 0, 768, 448)  # world-m1's 48x28 map
const HOUSE_PX := Rect2(0, 0, 224, 160)
## Views the game can get: the base window, a 16:10 window, fullscreen below the notch (480x301),
## fullscreen on the full 3024x1964 screen (480x311), an external display, an odd-width window.
const SIZES: Array[Vector2i] = [Vector2i(480, 270), Vector2i(480, 300), Vector2i(480, 301),
		Vector2i(480, 311), Vector2i(504, 327), Vector2i(481, 271)]
const ZOOMS: Array[int] = [1, 2, 3]
const STEP := 0.04
const WAIT_MS := 4000

var _host: SubViewport = null


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


## The renderer's pixel snap of a canvas origin coordinate (Godot 4.7.2 renderer_viewport.cpp
## lines 63-64 and 79): ceil(p) when the viewport dimension is odd, ceil(p - 0.5) when even.
static func engine_snap(origin: float, size_px: int) -> float:
	return ceil(origin + (0.0 if size_px % 2 == 1 else -0.5)) + 0.0  # + 0.0 turns -0.0 into 0.0


func _camera_in_viewport(size: Vector2i, zoom: int) -> FollowCamera:
	_host = SubViewport.new()
	_host.size = size
	_tree().root.add_child(_host)
	var target := Node2D.new()
	target.name = "Target"
	_host.add_child(target)
	var camera := FollowCamera.new()
	target.add_child(camera)
	camera.follow(target)
	camera.zoom = Vector2(zoom, zoom)
	camera.refresh()
	return camera


func _cleanup() -> void:
	if is_instance_valid(_host):
		_host.queue_free()
	_host = null
	await _tree().process_frame


## The snapped canvas origin (viewport px) after the camera has followed its target.
func _snapped_origin(camera: FollowCamera) -> Vector2:
	camera.force_update_scroll()
	var o: Vector2 = _host.canvas_transform.origin
	return Vector2(engine_snap(o.x, _host.size.x), engine_snap(o.y, _host.size.y))


## Target positions a step tween passes through between two cell centers (fractional, like
## GridMover's tween), on one axis, with the other coordinate fixed.
static func _sweep(from: float, to: float) -> Array[float]:
	var out: Array[float] = []
	for i: int in 257:
		out.append(lerpf(from, to, float(i) / 256.0))
	for k: int in 61:  # irregular fractions, like real frame times
		out.append(lerpf(from, to, fposmod(k * 0.6180339887, 1.0)))
	return out


# --- The engine's snap rule (the model the scene tests rely on) ---


func test_engine_snap_model_matches_the_measured_rule() -> void:
	# renderer_probe.gd (camera-fix T5): odd sizes round up from a whole pixel, even sizes round to nearest.
	assert_eq(engine_snap(-146.999969, 301), -146.0, "odd: one ulp above a whole pixel rounds up (the bug)")
	assert_eq(engine_snap(-147.0, 301), -147.0, "odd: a whole pixel stays")
	assert_eq(engine_snap(-147.000031, 301), -147.0, "odd: one ulp below stays")
	assert_eq(engine_snap(-147.49, 301), -147.0, "odd: up to half a pixel below stays")
	assert_eq(engine_snap(-146.999969, 270), -147.0, "even: rounds to nearest")
	assert_eq(engine_snap(-146.51, 270), -147.0, "even: rounds to nearest")
	assert_eq(engine_snap(-146.49, 270), -146.0, "even: rounds to nearest")
	assert_eq(engine_snap(-131.5, 301), -131.0, "odd: a following camera's half-pixel origin")


# --- The fix (pure): an odd axis gets a tiny offset past the rounding boundary ---


func test_snap_offset_only_on_odd_axes() -> void:
	var b: float = FollowCamera.SNAP_BIAS
	assert_eq(FollowCamera.compute_snap_offset(Vector2(480, 270), Vector2.ONE), Vector2.ZERO, "even view: none")
	assert_eq(FollowCamera.compute_snap_offset(Vector2(480, 300), Vector2(2, 2)), Vector2.ZERO, "even view zoom 2")
	assert_eq(FollowCamera.compute_snap_offset(Vector2(480, 301), Vector2.ONE), Vector2(0, b), "fullscreen below the notch")
	assert_eq(FollowCamera.compute_snap_offset(Vector2(480, 301), Vector2(2, 2)), Vector2(0, b / 2.0),
			"zoom 2: the same viewport-pixel bias")
	assert_eq(FollowCamera.compute_snap_offset(Vector2(481, 271), Vector2(3, 3)), Vector2(b / 3.0, b / 3.0), "both odd")
	assert_eq(FollowCamera.compute_snap_offset(Vector2(481, 271), Vector2.ZERO), Vector2.ZERO, "bad zoom: none")
	assert_true(b > 0.001 and b < 0.49, "above float error, below the half pixel the snap could cross")


func test_snap_bias_keeps_whole_pixel_origins_whole() -> void:
	# A clamped origin is a whole pixel n with float32 error of a few ulps; minus the bias it snaps to n.
	for size: int in [301, 311, 327, 271, 481]:
		for n: int in [0, -1, -147, -595, -1033, -1823, -4799]:
			var ulp: float = maxf(absf(n), 1.0) * 1.2e-7
			for e: float in [-4.0 * ulp, -ulp, 0.0, ulp, 4.0 * ulp]:
				assert_eq(engine_snap(n + e - FollowCamera.SNAP_BIAS, size), float(n), "size %d origin %d%+g" % [size, n, e])
	# A following camera's half-pixel origin on an odd axis keeps its rounding.
	assert_eq(engine_snap(-131.5 - FollowCamera.SNAP_BIAS, 301), -131.0, "half-pixel origin unchanged")


func test_camera_offset_tracks_resize_and_zoom() -> void:
	var camera: FollowCamera = _camera_in_viewport(Vector2i(480, 270), 1)
	camera.set_map_rect(NEIGHBORHOOD_PX)
	assert_eq(camera.offset, Vector2.ZERO, "base view")
	_host.size = Vector2i(480, 301)
	assert_eq(camera.offset, Vector2(0, FollowCamera.SNAP_BIAS), "fullscreen resize")
	camera.zoom = Vector2(2, 2)
	camera.refresh()
	assert_eq(camera.offset, Vector2(0, FollowCamera.SNAP_BIAS / 2.0), "zoom change + refresh")
	_host.size = Vector2i(481, 270)
	assert_eq(camera.offset, Vector2(FollowCamera.SNAP_BIAS / 2.0, 0), "odd width")
	_host.size = Vector2i(480, 270)
	assert_eq(camera.offset, Vector2.ZERO, "back to the base view")
	assert_false(camera.position_smoothing_enabled, "smoothing stays off")
	await _cleanup()


# --- Scene: a real Camera2D clamped at each edge ---


## Sweeps the target through fractional positions along `axis` between two cell centers near an
## edge (the other coordinate fixed at `other`) and returns the distinct snapped origins on
## `check_axis` (which must be clamped for every sample).
func _distinct_clamped(camera: FollowCamera, axis: int, from: float, to: float, other: float,
		check_axis: int) -> Dictionary:
	var seen: Dictionary = {}
	var target: Node2D = camera.get_parent()
	for v: float in _sweep(from, to):
		var p := Vector2.ZERO
		p[axis] = v
		p[1 - axis] = other
		target.position = p
		seen[_snapped_origin(camera)[check_axis]] = true
	return seen


func test_clamped_origin_never_changes_at_any_edge() -> void:
	for size: Vector2i in SIZES:
		for zoom: int in ZOOMS:
			var camera: FollowCamera = _camera_in_viewport(size, zoom)
			camera.set_map_rect(NEIGHBORHOOD_PX)
			var limits := Rect2i(camera.limit_left, camera.limit_top,
					camera.limit_right - camera.limit_left, camera.limit_bottom - camera.limit_top)
			var bottom: float = -(limits.end.y * zoom - size.y)
			var right: float = -(limits.end.x * zoom - size.x)
			var cases: Array = [
				# [moving axis, from, to, other coordinate, clamped axis, expected snapped origin, label]
				[Vector2.AXIS_Y, 424.0, 440.0, 384.0, Vector2.AXIS_Y, bottom, "south, walking down/up"],
				[Vector2.AXIS_X, 376.0, 392.0, 440.0, Vector2.AXIS_Y, bottom, "south, walking along"],
				[Vector2.AXIS_X, 744.0, 760.0, 224.0, Vector2.AXIS_X, right, "east, walking in/out"],
				[Vector2.AXIS_Y, 216.0, 232.0, 760.0, Vector2.AXIS_X, right, "east, walking along"],
				[Vector2.AXIS_Y, 8.0, 24.0, 384.0, Vector2.AXIS_Y, 0.0, "north, walking up/down"],
				[Vector2.AXIS_X, 8.0, 24.0, 224.0, Vector2.AXIS_X, 0.0, "west, walking in/out"],
			]
			for c: Array in cases:
				var seen: Dictionary = _distinct_clamped(camera, c[0], c[1], c[2], c[3], c[4])
				assert_eq(seen.keys(), [c[5]], "%s %s zoom %d: one snapped origin" % [c[6], size, zoom])
			await _cleanup()


func test_small_map_pinned_origin_never_changes() -> void:
	# A map smaller than the view is pinned by a view-sized limit window; the clamp runs there too.
	for size: Vector2i in SIZES:
		for zoom: int in [1, 2]:
			var camera: FollowCamera = _camera_in_viewport(size, zoom)
			camera.set_map_rect(HOUSE_PX)
			for axis: int in [Vector2.AXIS_X, Vector2.AXIS_Y]:
				var view: float = float(size[axis]) / zoom
				if HOUSE_PX.size[axis] >= view:
					continue  # not pinned on this axis at this zoom
				var start: float = HOUSE_PX.position[axis] + 8.0
				var seen: Dictionary = _distinct_clamped(camera, axis, start, start + 16.0, 72.0, axis)
				assert_eq(seen.size(), 1, "house %s zoom %d axis %d: one snapped origin %s"
						% [size, zoom, axis, seen.keys()])
			await _cleanup()


# --- Scene: the real walk (GridMover tween, camera a child of the walker, D-023) ---


func _wait_until(cond: Callable) -> bool:
	var start: int = Time.get_ticks_msec()
	while not cond.call() and Time.get_ticks_msec() - start < WAIT_MS:
		await _tree().process_frame
	return cond.call()


func test_walking_down_and_up_at_the_south_edge_never_moves_the_view() -> void:
	# The owner's reproduction: fullscreen (480x301), walking down and up at the south edge.
	for size: Vector2i in [Vector2i(480, 301), Vector2i(480, 270), Vector2i(481, 271)]:
		for zoom: int in [1, 2]:
			var camera: FollowCamera = _camera_in_viewport(size, zoom)
			var walker: Node2D = camera.get_parent()
			var mover := GridMover.new()
			mover.step_time = STEP
			walker.add_child(mover)
			var grid := WorldGrid.from_cells(Rect2i(0, 0, 48, 28))
			assert_true(mover.setup(grid, Vector2i(20, 25)), "walker placed")
			camera.set_map_rect(NEIGHBORHOOD_PX)
			var bottom: float = -(camera.limit_bottom * zoom - size.y)
			var seen: Dictionary = {}
			var worst_x: float = 0.0
			var samples: int = 0
			for dir: Vector2i in [Vector2i.DOWN, Vector2i.DOWN, Vector2i.UP, Vector2i.DOWN, Vector2i.UP,
					Vector2i.UP, Vector2i.DOWN, Vector2i.RIGHT, Vector2i.RIGHT, Vector2i.LEFT]:
				assert_true(mover.try_step(dir), "step %s %s zoom %d" % [dir, size, zoom])
				var start: int = Time.get_ticks_msec()
				while mover.is_moving() and Time.get_ticks_msec() - start < WAIT_MS:
					await _tree().process_frame
					var o: Vector2 = _host.canvas_transform.origin
					seen[engine_snap(o.y, size.y)] = true
					# No lag (D-023): the walker's screen x is the view's center on the free axis.
					worst_x = maxf(worst_x, absf(walker.position.x * zoom + o.x - size.x * 0.5))
					samples += 1
				assert_false(mover.is_moving(), "step finished in budget")
			assert_true(samples >= 10, "sampled the tween (%d frames)" % samples)
			assert_eq(seen.keys(), [bottom], "%s zoom %d: the clamped view never moved" % [size, zoom])
			# Within 1/32 px: the walker is drawn at the same whole pixel (a sub-pixel bias may shift the raw value).
			assert_true(worst_x <= 1.0 / 32.0, "%s zoom %d: the walker stays centered on the free axis (off by %f)"
					% [size, zoom, worst_x])
			await _cleanup()

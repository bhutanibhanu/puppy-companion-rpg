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


## What a frame does after the step tween moved the target (scene_tree.cpp 4.7.2: transform
## notifications are flushed right after the tweens): the camera gets NOTIFICATION_TRANSFORM_CHANGED
## (Camera2D updates its scroll, FollowCamera re-decides its bias). Sweeps set positions directly,
## with no frame in between, so they deliver it here.
static func _moved(camera: FollowCamera) -> void:
	camera.notification(CanvasItem.NOTIFICATION_TRANSFORM_CHANGED)
	camera.force_update_scroll()


## The snapped canvas origin (viewport px) after the camera has followed its target.
func _snapped_origin(camera: FollowCamera) -> Vector2:
	_moved(camera)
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


# --- QA round 1 (Codex): the bias must never change a FREE axis ---


## Where the engine draws a node at world coordinate `pos` on one axis: the snapped canvas origin
## plus zoom times the item snap floor(p + 0.5) (renderer_canvas_cull.cpp 4.7.2 lines 361-363).
static func drawn_at(origin: float, size_px: int, zoom: int, pos: float) -> float:
	return engine_snap(origin, size_px) + zoom * floor(pos + 0.5)


func test_bias_only_where_clamped() -> void:
	var b: float = FollowCamera.SNAP_BIAS
	var hood := Rect2i(0, 0, 768, 448)
	var vp := Vector2(480, 301)
	assert_eq(FollowCamera.compute_bias(Vector2(504, 440), vp, Vector2.ONE, hood), Vector2(0, b), "south edge: y clamped")
	assert_eq(FollowCamera.compute_bias(Vector2(504, 120), vp, Vector2.ONE, hood), Vector2(0, b), "north edge: y clamped")
	assert_eq(FollowCamera.compute_bias(Vector2(504, 224), vp, Vector2.ONE, hood), Vector2.ZERO, "free y: no bias")
	assert_eq(FollowCamera.compute_bias(Vector2(504, 297.49), vp, Vector2.ONE, hood), Vector2.ZERO,
			"just before the south clamp: free")
	assert_eq(FollowCamera.compute_bias(Vector2(504, 297.5), vp, Vector2.ONE, hood), Vector2(0, b), "exact threshold")
	assert_eq(FollowCamera.compute_bias(Vector2(760, 224), Vector2(481, 270), Vector2.ONE, hood), Vector2(b, 0),
			"odd width at the east edge")
	assert_eq(FollowCamera.compute_bias(Vector2(300, 224), Vector2(481, 271), Vector2.ONE, hood), Vector2.ZERO,
			"odd both, free both")
	var house: Rect2i = FollowCamera.compute_limits(Rect2(0, 0, 224, 160), Vector2(480, 301))
	assert_eq(FollowCamera.compute_bias(Vector2(100, 80), vp, Vector2.ONE, house), Vector2(0, b),
			"pinned on a small map (odd y)")
	assert_eq(FollowCamera.compute_bias(Vector2(504, 440), vp, Vector2(2, 2), hood), Vector2(0, b / 2.0), "zoom 2")


func test_free_odd_axis_draws_exactly_as_the_engine_would() -> void:
	# Sweep the target through a free stretch of the neighborhood, including positions just past
	# each rounding boundary of the canvas origin, and compare where the player is drawn with the
	# camera's offset and with none (what Godot draws without this fix).
	for size: Vector2i in [Vector2i(480, 301), Vector2i(481, 271), Vector2i(504, 327)]:
		for zoom: int in ZOOMS:
			var camera: FollowCamera = _camera_in_viewport(size, zoom)
			camera.set_map_rect(NEIGHBORHOOD_PX)
			var target: Node2D = camera.get_parent()
			var ys: Array[float] = _sweep(216.0, 232.0)
			# Positions across the whole free stretch, each moved so its canvas origin is just above a whole
			# pixel (m + 0.004): the window where a constant bias would round differently from the engine.
			var half: float = size.y * 0.5 / zoom
			for k: int in 64:
				var y0: float = lerpf(half + 1.0, NEIGHBORHOOD_PX.end.y - half - 1.0, k / 63.0)
				var m: float = floorf(size.y * 0.5 - zoom * y0)
				ys.append((size.y * 0.5 - (m + 0.004)) / zoom)
			var moved: int = 0
			var drawn: Dictionary = {}
			for y: float in ys:
				target.position = Vector2(300.0, y)
				_moved(camera)
				var o: Vector2 = _host.canvas_transform.origin
				if FollowCamera.compute_bias(target.global_position, Vector2(size), Vector2(zoom, zoom),
						Rect2i(camera.limit_left, camera.limit_top, camera.limit_right - camera.limit_left,
						camera.limit_bottom - camera.limit_top)).y != 0.0:
					continue  # clamped: covered by the edge tests
				var unbiased: float = o.y + camera.offset.y * zoom
				var got: float = drawn_at(o.y, size.y, zoom, y)
				var want: float = drawn_at(unbiased, size.y, zoom, y)
				if got != want:
					moved += 1
				drawn[got] = true
			assert_eq(moved, 0, "%s zoom %d: the player is drawn where the engine draws it" % [size, zoom])
			if zoom == 1:
				assert_eq(drawn.size(), 1, "%s zoom 1: the player stays on one screen row %s" % [size, drawn.keys()])
			await _cleanup()


func test_crossing_the_clamp_threshold_draws_the_exact_math_picture() -> void:
	# Walk the target through both vertical clamp thresholds (free -> clamped -> free) and compare
	# where the player is drawn with the exact-arithmetic picture: the origin from the clamped center
	# (compute_position, float64, no float32 error) snapped by the engine's rule, plus the item snap.
	# The bias switching on at the threshold must not move the player on either side of it.
	# Positions within 2 x CLAMP_EPS of a threshold are left out: that window is float error by design.
	# Teeth: without the bias the clamped side fails (float32 error above a whole-pixel origin); with
	# a constant bias the free side fails inside the 1/64 px window above each whole pixel.
	for size: Vector2i in [Vector2i(480, 301), Vector2i(481, 271), Vector2i(504, 327)]:
		for zoom: int in ZOOMS:
			var camera: FollowCamera = _camera_in_viewport(size, zoom)
			camera.set_map_rect(NEIGHBORHOOD_PX)
			var target: Node2D = camera.get_parent()
			var view := Vector2(size) / float(zoom)
			var wrong: Array[String] = []
			for threshold: float in [view.y * 0.5, NEIGHBORHOOD_PX.end.y - view.y * 0.5]:
				for y: float in _sweep(threshold - 2.0, threshold + 2.0):
					if absf(y - threshold) < 2.0 * FollowCamera.CLAMP_EPS:
						continue
					target.position = Vector2(300.0, y)
					_moved(camera)
					var c: Vector2 = FollowCamera.compute_position(target.position, NEIGHBORHOOD_PX, view)
					var exact_origin: float = size.y * 0.5 - zoom * c.y
					var free: bool = c.y == target.position.y  # compute_position left it unclamped
					if free and absf(exact_origin - roundf(exact_origin)) < 1.0e-3:
						# A free origin exactly on a whole pixel is the engine's own tie (float32 decides the
						# side). It is one point of a monotone step, not a pop: no bias is wanted there.
						continue
					var py: float = target.position.y  # the float32 value the engine draws
					var want: float = drawn_at(exact_origin, size.y, zoom, py)
					var got: float = drawn_at(_host.canvas_transform.origin.y, size.y, zoom, py)
					if got != want:
						wrong.append("%.4f: %s != %s" % [y, got, want])
			assert_eq(wrong.size(), 0, "%s zoom %d: drawn as exact math across the thresholds %s"
					% [size, zoom, wrong.slice(0, 4)])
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
			# Exact on the free axis: no bias there (QA round 1).
			assert_true(worst_x <= 1.0e-3, "%s zoom %d: the walker stays centered on the free axis (off by %f)"
					% [size, zoom, worst_x])
			await _cleanup()

## The world camera (foundation T9, DECISIONS D-023). Follows one target node, stays inside the
## current map, and centers a map that is smaller than the view on that axis.
## Owned by SceneRouter: it creates one, attaches it to the persistent player, and calls
## `set_map_rect()` after every scene swap. It survives swaps because the player does.
##
## How it follows: `follow(target)` makes the camera a child of the target at offset zero, so
## it moves with the target's transform. It is NOT a standalone camera copying the target's
## position in `_process`: GridMover's step tween runs after node `_process` in a frame, so a
## copying camera draws one frame behind the player (measured in Godot 4.7.2 headless: the
## copy lagged by one frame's movement, the child camera matched exactly), which reads as a
## 1-2 px jitter of the player at step start and stop.
##
## How it clamps: Camera2D's own limits. `compute_limits()` turns the map rect into limits:
## per axis, the map's edges when the map is at least as big as the view, or a window exactly
## one view wide centered on the map when it is smaller, which pins the camera to the map's
## center on that axis. `compute_position()` is the same rule stated as "where the view center
## ends up" (pure, used by tests to check the engine's result). Smoothing stays off and every
## `set_map_rect()` snaps (`reset_smoothing()` + `force_update_scroll()`), so a swap never pans
## from the old scene. Pixel snapping comes from project settings (D-006).
##
## Resize: the project stretches with aspect "expand" (D-037), so the visible size changes with the
## window (fullscreen, a 16:10 screen, a dragged edge). The camera listens to its viewport's
## `size_changed` and recomputes the limits for the new size without making itself current.
##
## Odd view sizes (camera-fix, D-180): with "snap 2D transforms to pixel" the renderer rounds the
## canvas origin UP (`ceil`) on a viewport axis whose pixel size is odd (round-to-nearest on even
## axes). A bottom/right clamp puts the origin on a whole pixel with float32 error, so a value one
## ulp above it was drawn one pixel off for a frame: the south-edge shake in fullscreen (480x301).
## While such an axis is CLAMPED (at a map edge, or pinned on a map smaller than the view), the
## camera gives it a 1/64 viewport-pixel `offset` (`compute_snap_offset()`; Camera2D adds it after
## the clamp), which keeps the origin below the rounding boundary without moving the picture. On a
## FREE odd axis (the view following the player) the offset is 0: there the engine's own rule keeps
## the view and the player's item snap (floor(p + 0.5)) in step, and a bias would break that for
## frames in a 1/64 px window. `compute_bias()` is the per-axis rule; the camera applies it when its
## transform changes (the player's step tween moves it: same frame, no `_process`), on `refresh()`
## and on resize. Even axes always get 0. So the screen center on a clamped odd axis is
## compute_position() + compute_snap_offset() (1/64 px, never visible), and exact on a free one.
##
## Zoom: the view size is the viewport's visible size divided by `zoom`. Spec 02 §2 allows a
## slight zoom during encounters later: whoever changes `zoom` must call `refresh()` so the
## limits are recomputed. Retargeting (`follow(other)`) reparents the camera, so an encounter
## that focuses on a temporary node must `follow()` the player again before freeing that node.
## Reference it as `const FollowCamera := preload("res://scripts/core/follow_camera.gd")` (D-017).
extends Camera2D

## Viewport pixels the clamped origin is pushed past the renderer's rounding boundary on an
## odd-sized axis (see the header). Far above float32 error, far below a visible pixel.
const SNAP_BIAS := 1.0 / 64.0
## World pixels within which the view counts as clamped (or pinned) in compute_bias(): float error
## only, far below SNAP_BIAS. At the exact clamp threshold the bias leaves the snapped origin as is.
## Known residual: a frame whose target lands within CLAMP_EPS before a threshold (still free) gets
## the bias and can draw one pixel off; a 1e-4 px window per edge approach (the float32 clamp
## decision is indistinguishable from it), against every frame at the edge before the fix.
const CLAMP_EPS := 1.0e-4

## The current map in global pixel coordinates (empty = no limits applied yet).
var map_rect: Rect2 = Rect2()


## Where the view center ends up for a target at `target`, a map at `map_px` and a view of
## `view_size` (all in the same pixel space). Per axis: a map smaller than the view is centered
## (the view center is the map center); otherwise the target is clamped so the view stays
## inside the map.
static func compute_position(target: Vector2, map_px: Rect2, view_size: Vector2) -> Vector2:
	var out: Vector2 = target
	for axis: int in [Vector2.AXIS_X, Vector2.AXIS_Y]:
		var start: float = map_px.position[axis]
		var size: float = map_px.size[axis]
		var half_view: float = view_size[axis] * 0.5
		if size < view_size[axis]:
			out[axis] = start + size * 0.5
		else:
			out[axis] = clampf(target[axis], start + half_view, start + size - half_view)
	return out


## Camera2D limits (left, top, right, bottom as a Rect2i from (left, top) to (right, bottom))
## that make the engine produce compute_position(): the map edges on an axis where the map is
## at least as big as the view, else a view-sized window centered on the map. Limits are whole
## pixels; the window start is rounded down, so an odd leftover splits 1 px toward the end.
static func compute_limits(map_px: Rect2, view_size: Vector2) -> Rect2i:
	var start: Vector2i = Vector2i.ZERO
	var end: Vector2i = Vector2i.ZERO
	for axis: int in [Vector2.AXIS_X, Vector2.AXIS_Y]:
		var map_start: float = map_px.position[axis]
		var size: float = map_px.size[axis]
		if size < view_size[axis]:
			start[axis] = floori(map_start + (size - view_size[axis]) * 0.5)
			end[axis] = start[axis] + roundi(view_size[axis])
		else:
			start[axis] = floori(map_start)
			end[axis] = ceili(map_start + size)
	return Rect2i(start, end - start)


## The Camera2D `offset` (world pixels) for a viewport of `viewport_px` pixels at `zoom`:
## SNAP_BIAS viewport pixels on each axis whose pixel size is odd, 0 on even axes (D-180).
static func compute_snap_offset(viewport_px: Vector2, zoom_v: Vector2) -> Vector2:
	var out := Vector2.ZERO
	for axis: int in [Vector2.AXIS_X, Vector2.AXIS_Y]:
		if roundi(viewport_px[axis]) % 2 == 1 and zoom_v[axis] > 0.0:
			out[axis] = SNAP_BIAS / zoom_v[axis]
	return out


## The `offset` (world pixels) for a camera centered at `center` (global pixels) with `limits`
## (left, top, right, bottom as a Rect2i from (left, top) to (right, bottom), like compute_limits()):
## compute_snap_offset() on each odd axis where the view is clamped to a limit or pinned (the limit
## window is no wider than the view), 0 where it follows freely and on even axes (D-180).
static func compute_bias(center: Vector2, viewport_px: Vector2, zoom_v: Vector2, limits: Rect2i) -> Vector2:
	var full: Vector2 = compute_snap_offset(viewport_px, zoom_v)
	var out := Vector2.ZERO
	for axis: int in [Vector2.AXIS_X, Vector2.AXIS_Y]:
		if full[axis] == 0.0:
			continue
		var view: float = viewport_px[axis] / zoom_v[axis]
		var lo: float = limits.position[axis]
		var hi: float = limits.end[axis]
		var pinned: bool = hi - lo <= view + CLAMP_EPS
		var at_low: bool = center[axis] - view * 0.5 <= lo + CLAMP_EPS
		var at_high: bool = center[axis] + view * 0.5 >= hi - CLAMP_EPS
		if pinned or at_low or at_high:
			out[axis] = full[axis]
	return out


## Makes the camera follow `target`: reparents it under the target at offset zero and makes it
## the current camera when it is in the tree.
func follow(target: Node2D) -> void:
	if target == null:
		push_warning("FollowCamera.follow: null target")
		return
	if get_parent() != target:
		if get_parent() != null:
			get_parent().remove_child(self)
		target.add_child(self)
	position = Vector2.ZERO
	_snap()


## The node being followed (the parent), or null.
func get_target() -> Node2D:
	return get_parent() as Node2D


## Sets the map the view must stay inside (global pixels) and snaps to the new limits.
func set_map_rect(rect: Rect2) -> void:
	map_rect = rect
	refresh()


## Recomputes the limits from map_rect and the current view size (call after changing zoom).
func refresh() -> void:
	if map_rect.has_area():
		var limits: Rect2i = compute_limits(map_rect, get_view_size())
		limit_left = limits.position.x
		limit_top = limits.position.y
		limit_right = limits.end.x
		limit_bottom = limits.end.y
	_apply_snap_offset()
	_snap()


## The visible world size in pixels: the viewport's visible rect divided by zoom.
func get_view_size() -> Vector2:
	if not is_inside_tree():
		return Vector2(ProjectSettings.get_setting("display/window/size/viewport_width"),
				ProjectSettings.get_setting("display/window/size/viewport_height")) / zoom
	return get_viewport_rect().size / zoom


func _ready() -> void:
	position_smoothing_enabled = false
	limit_smoothed = false


# The view grows and shrinks with the window (aspect "expand", D-037), so the limits follow the
# viewport's size. Connected per tree entry because follow() reparents the camera.
func _enter_tree() -> void:
	var vp: Viewport = get_viewport()
	if vp != null and not vp.size_changed.is_connected(_on_viewport_size_changed):
		vp.size_changed.connect(_on_viewport_size_changed)
	# A new parent can sit in a viewport of another size: match it now, not on the next resize.
	_on_viewport_size_changed()


func _exit_tree() -> void:
	var vp: Viewport = get_viewport()
	if vp != null and vp.size_changed.is_connected(_on_viewport_size_changed):
		vp.size_changed.disconnect(_on_viewport_size_changed)


# Recomputes the limits for the current view size (on resize and on tree entry). Unlike
# refresh(), it never makes this camera current, so a resize can't take the view from another
# camera.
func _on_viewport_size_changed() -> void:
	if not map_rect.has_area():
		_apply_snap_offset()
		return
	var limits: Rect2i = compute_limits(map_rect, get_view_size())
	limit_left = limits.position.x
	limit_top = limits.position.y
	limit_right = limits.end.x
	limit_bottom = limits.end.y
	_apply_snap_offset()
	if is_inside_tree():
		reset_smoothing()
		force_update_scroll()


func _snap() -> void:
	if not is_inside_tree():
		return
	enabled = true
	make_current()
	reset_smoothing()
	force_update_scroll()


# The player's step tween moves the camera (its parent moves): re-decide the bias in the same frame.
# Camera2D enables transform notifications itself and `offset` re-applies the scroll at once.
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED:
		_apply_snap_offset()


# The odd-axis bias for the current viewport, zoom, position and limits (see the header and
# compute_bias()).
func _apply_snap_offset() -> void:
	var px: Vector2 = get_viewport_rect().size if is_inside_tree() else Vector2(
			ProjectSettings.get_setting("display/window/size/viewport_width"),
			ProjectSettings.get_setting("display/window/size/viewport_height"))
	var limits := Rect2i(limit_left, limit_top, limit_right - limit_left, limit_bottom - limit_top)
	var center: Vector2 = global_position if is_inside_tree() else position
	var bias: Vector2 = compute_bias(center, px, zoom, limits)
	if offset != bias:
		offset = bias

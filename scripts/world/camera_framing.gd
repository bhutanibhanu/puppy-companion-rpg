## Pure framing math for the encounter camera focus helper (world-m1 T7, design item 5). Static
## functions only: never instantiated, no scene tree, no state, deterministic.
##
## Points are positions in one pixel space (global pixels for the focus helper). The view size is
## the same pixel space at zoom 1, i.e. the viewport's visible size, so at zoom `z` the camera
## shows `view_size / z` (FollowCamera's rule, D-023).
##
## - `bounds_of(points)`: the axis-aligned bounding box of the points (Rect2 from the minimum to
##   the maximum x and y; size zero for one point; `Rect2()` for no points).
## - `center_of(points)`: the bounding box center, rounded to whole pixels with `Vector2.round()`.
##   Godot rounds halves away from zero: 1.5 -> 2, -1.5 -> -2, 0.5 -> 1. One point -> that point
##   rounded. No points -> `Vector2.ZERO`.
## - `MAX_ZOOM` / `is_valid_zoom(z)`: zoom is an integer 1..MAX_ZOOM (3) only. A float such as
##   2.0, a string, or any other type is invalid. Integer zoom keeps pixels uniform
##   (docs/visual-direction.md); a non-integer zoom stays open as OQ-D7.
## - `fits(points, view_size, zoom, margin)`: true when the bounding box grown by `margin` on
##   every side (width + 2 * margin, height + 2 * margin) is <= `view_size / zoom` on both axes,
##   so a box exactly the view's size fits. No points -> true. Invalid zoom -> false.
## - `best_zoom(points, view_size, max_zoom, margin)`: the largest integer zoom in
##   1..min(max_zoom, MAX_ZOOM) for which `fits` is true, else 1 (also 1 when nothing fits at
##   zoom 1, or when max_zoom < 1).
##
## Fitting ignores the map: the camera's map limits may still shift the view near map edges.
## Reference it as `const CameraFraming := preload("res://scripts/world/camera_framing.gd")` (D-017).
extends RefCounted

const Self := preload("res://scripts/world/camera_framing.gd")

## The largest allowed integer zoom.
const MAX_ZOOM: int = 3


## The axis-aligned bounding box of `points` (Rect2() when empty, size zero for one point).
static func bounds_of(points: Array[Vector2]) -> Rect2:
	if points.is_empty():
		return Rect2()
	var lo: Vector2 = points[0]
	var hi: Vector2 = points[0]
	for p: Vector2 in points:
		lo = lo.min(p)
		hi = hi.max(p)
	return Rect2(lo, hi - lo)


## The bounding box center rounded with Vector2.round() (halves away from zero); ZERO when empty.
static func center_of(points: Array[Vector2]) -> Vector2:
	if points.is_empty():
		return Vector2.ZERO
	return Self.bounds_of(points).get_center().round()


## True only for an int (TYPE_INT) in 1..MAX_ZOOM.
static func is_valid_zoom(z: Variant) -> bool:
	if typeof(z) != TYPE_INT:
		return false
	var zi: int = z
	return zi >= 1 and zi <= MAX_ZOOM


## True when the bounding box plus `margin` on each side is <= view_size / zoom on both axes.
## Empty points -> true; invalid zoom -> false.
static func fits(points: Array[Vector2], view_size: Vector2, zoom: int, margin: float = 0.0) -> bool:
	if not Self.is_valid_zoom(zoom):
		return false
	if points.is_empty():
		return true
	var need: Vector2 = Self.bounds_of(points).size + Vector2(margin, margin) * 2.0
	var view: Vector2 = view_size / float(zoom)
	return need.x <= view.x and need.y <= view.y


## The largest zoom in 1..min(max_zoom, MAX_ZOOM) that fits, else 1.
static func best_zoom(points: Array[Vector2], view_size: Vector2, max_zoom: int = MAX_ZOOM,
		margin: float = 0.0) -> int:
	var cap: int = mini(max_zoom, MAX_ZOOM)
	for z: int in range(cap, 0, -1):
		if Self.fits(points, view_size, z, margin):
			return z
	return 1

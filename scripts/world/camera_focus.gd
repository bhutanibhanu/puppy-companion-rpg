## Encounter camera focus helper (world-m1 T8, design item 5). A thin Node that the encounter lane
## adds to its own nodes to frame several things at once (two dogs, a dog and an owner) with an
## optional integer zoom, then hand the camera back exactly as it was. The math lives in
## scripts/world/camera_framing.gd; the camera is the core FollowCamera (D-023), driven only through
## its public API (`follow`, `zoom`, `refresh`).
##
## Router: `router` is the SceneRouter to read the camera and player from (`get_world()`,
## `get_camera()`, `get_player()`). null = the `SceneRouter` autoload. Tests inject a fresh router.
##
## focus(targets: Array, zoom: Variant = 1) -> bool
##  - `targets`: Node2D nodes (tracked live: their global_position is read every frame, and a
##    freed one is dropped without error) and/or Vector2 global pixel points (fixed). Any other
##    entry (null, a freed node, a Vector2i, a String, a non-Node2D node) is skipped with a
##    warning.
##  - `zoom`: an int in 1..CameraFraming.MAX_ZOOM (3). The parameter is a Variant on purpose so a
##    float such as 2.0 or 2.5 is rejected instead of silently truncated (integer zoom only, OQ-D7).
##  - Refused (push_warning, returns false, nothing changes, a running focus stays as it was):
##    invalid zoom, empty `targets`, no valid entry in `targets`, or a router with no world loaded
##    (so the camera or the player is not in the tree). An idle router is only read, never driven:
##    no camera or player is created.
##  - First focus: saves the camera's current follow target (its parent) and zoom, creates a
##    `top_level` Node2D named "CameraFocusAnchor" as a child of the PLAYER (the player is
##    persistent, so the anchor survives scene swaps and is never freed with a world), puts it at
##    CameraFraming.center_of(points), calls camera.follow(anchor), sets
##    camera.zoom = Vector2(zoom, zoom) and calls camera.refresh() (limits for the zoomed view).
##  - Focus again while focused: reframes (new targets, center and zoom, follow + refresh) and
##    keeps the state saved by the first focus, so release() still restores the original.
##  - Every frame while focused (_process): the center is recomputed from the Node2D targets
##    still valid plus the fixed points and the anchor moves there. When no target is left at all
##    (every one was a node and all were freed), the last center is kept.
##  - The camera's own map limits still clamp the view near map edges, so the framed center is
##    not always the screen center (FollowCamera.compute_position gives where it ends up).
##
## release() -> void: when focused, restores the saved zoom, follow()s the saved target if it is
## still valid, in the tree and not queued for deletion (else the player, even while it is out of
## the tree mid-swap), calls refresh(), removes
## the anchor from the player and queue_free()s it, and clears the state. Idempotent: a second call
## (or a call when never focused) does nothing. Runs automatically on Events.scene_changed (any
## router's swap: the router already re-followed the player, release() restores the zoom and
## limits) and when this helper leaves the tree (_exit_tree), e.g. when its encounter is freed.
## Safe when the camera or player has been freed meanwhile (then it only clears the state).
##
## Getters: is_focused(); get_zoom() (the focus zoom, 1 when not focused); get_center() (the
## anchor's current center, Vector2.ZERO when not focused); get_anchor() (the anchor or null).
##
## Outside a focus nothing about the camera changes (zoom stays as the router set it, 1).
## Reference it as `const CameraFocus := preload("res://scripts/world/camera_focus.gd")` (D-017).
extends Node

const CameraFraming := preload("res://scripts/world/camera_framing.gd")
const FollowCamera := preload("res://scripts/core/follow_camera.gd")

const ANCHOR_NAME: String = "CameraFocusAnchor"

## The SceneRouter to read the camera and player from. null = the `SceneRouter` autoload.
var router: Node = null

var _focused: bool = false
var _camera: FollowCamera = null
var _player: Node2D = null
var _anchor: Node2D = null
var _saved_target: Node2D = null
var _saved_zoom: Vector2 = Vector2.ONE
var _zoom: int = 1
var _center: Vector2 = Vector2.ZERO
## Node2D targets (untyped so a freed entry can be checked with is_instance_valid).
var _nodes: Array = []
var _points: Array[Vector2] = []


## Frames `targets` (Node2D and/or Vector2) at integer `zoom`. Returns false (warning, nothing
## changed) on invalid input or when the router has no world. See the header.
func focus(targets: Array, zoom: Variant = 1) -> bool:
	if not CameraFraming.is_valid_zoom(zoom):
		push_warning("CameraFocus.focus: zoom must be an int in 1..%d, got %s" % [CameraFraming.MAX_ZOOM, zoom])
		return false
	if targets.is_empty():
		push_warning("CameraFocus.focus: no targets")
		return false
	var nodes: Array = []
	var points: Array[Vector2] = []
	for t: Variant in targets:
		if typeof(t) == TYPE_VECTOR2:
			points.append(t)
		elif typeof(t) == TYPE_OBJECT and is_instance_valid(t) and t is Node2D:
			nodes.append(t)
		else:
			push_warning("CameraFocus.focus: skipping invalid target %s" % [t])
	if nodes.is_empty() and points.is_empty():
		push_warning("CameraFocus.focus: no valid targets")
		return false
	var r: Node = _router()
	if r == null or r.call("get_world") == null:
		push_warning("CameraFocus.focus: the router has no world loaded")
		return false
	var camera: FollowCamera = r.call("get_camera") as FollowCamera
	var player: Node2D = r.call("get_player") as Node2D
	if camera == null or player == null or not camera.is_inside_tree() or not player.is_inside_tree():
		push_warning("CameraFocus.focus: the camera or the player is not in the tree")
		return false

	if not _focused or not is_instance_valid(_anchor):
		_camera = camera
		_player = player
		_saved_target = camera.get_target()
		_saved_zoom = camera.zoom
		_anchor = Node2D.new()
		_anchor.name = ANCHOR_NAME
		_anchor.top_level = true
		player.add_child(_anchor)
		_focused = true
	_nodes = nodes
	_points = points
	_zoom = zoom
	_center = CameraFraming.center_of(_current_points())
	_anchor.global_position = _center
	_camera.follow(_anchor)
	_camera.zoom = Vector2(_zoom, _zoom)
	_camera.refresh()
	return true


## Hands the camera back (saved zoom, saved target or the player, refresh) and frees the anchor.
## No-op when not focused.
func release() -> void:
	if not _focused:
		return
	_focused = false
	if is_instance_valid(_camera):
		_camera.zoom = _saved_zoom
		var target: Node2D = null
		if _usable(_saved_target) and _saved_target != _anchor:
			target = _saved_target
		elif is_instance_valid(_player):
			target = _player  # even out of the tree: the camera rides on the player as usual
		if target != null:
			_camera.follow(target)
		elif is_instance_valid(_anchor) and _camera.get_parent() == _anchor:
			_anchor.remove_child(_camera)  # never free the router's camera with the anchor
		_camera.refresh()
	if is_instance_valid(_anchor):
		if _anchor.get_parent() != null:
			_anchor.get_parent().remove_child(_anchor)
		_anchor.queue_free()
	_anchor = null
	_camera = null
	_player = null
	_saved_target = null
	_saved_zoom = Vector2.ONE
	_nodes = []
	_points = []
	_zoom = 1
	_center = Vector2.ZERO


func is_focused() -> bool:
	return _focused


## The focus zoom, 1 when not focused.
func get_zoom() -> int:
	return _zoom if _focused else 1


## The framed center (global pixels), Vector2.ZERO when not focused.
func get_center() -> Vector2:
	return _center if _focused else Vector2.ZERO


## The anchor the camera follows while focused, else null.
func get_anchor() -> Node2D:
	return _anchor if _focused and is_instance_valid(_anchor) else null


func _enter_tree() -> void:
	if not Events.scene_changed.is_connected(_on_scene_changed):
		Events.scene_changed.connect(_on_scene_changed)


func _exit_tree() -> void:
	release()
	if Events.scene_changed.is_connected(_on_scene_changed):
		Events.scene_changed.disconnect(_on_scene_changed)


func _process(_delta: float) -> void:
	if not _focused:
		return
	if not is_instance_valid(_anchor):
		release()  # the player (and the anchor with it) was freed
		return
	if _nodes.is_empty():
		return
	var points: Array[Vector2] = _current_points()
	if not points.is_empty():
		_center = CameraFraming.center_of(points)
		_anchor.global_position = _center


## Fixed points plus the global positions of the Node2D targets still valid (freed ones dropped).
func _current_points() -> Array[Vector2]:
	var alive: Array = []
	var out: Array[Vector2] = _points.duplicate()
	for n: Variant in _nodes:
		if is_instance_valid(n):
			alive.append(n)
			out.append((n as Node2D).global_position)
	_nodes = alive
	return out


func _on_scene_changed(_scene_id: String) -> void:
	release()


func _router() -> Node:
	if router != null and is_instance_valid(router):
		return router
	return SceneRouter


## Untyped on purpose: a typed Node2D parameter errors on a freed instance.
func _usable(node: Variant) -> bool:
	return is_instance_valid(node) and (node as Node).is_inside_tree() and not (node as Node).is_queued_for_deletion()

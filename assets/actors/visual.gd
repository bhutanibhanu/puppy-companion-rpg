## The art-owned picture of an actor (art-pass-1 T9, D-062; interface record in docs/lanes/art.md).
## A `Node2D` named `Visual`, a sibling of the actor's `GridMover` and of its hidden `ColorRect` `Body`.
## It owns sprite layers and nothing else, and it only READS existing state:
##  - `GridMover.facing_changed(dir)`   -> the sheet row (0 down, 1 left, 2 right, 3 up, the contract's row order);
##  - `GridMover.step_started`          -> the walk pose; the frame advances every `step_time / 2` seconds, where
##                                         `step_time` is read from that mover at that moment (two frames per step,
##                                         so a slower mover has a slower cycle: Emma's 0.30 s steps, npc-m2);
##  - `GridMover.step_finished`         -> the idle pose (unless the next step starts in the same moment);
##  - `Body.position`                   -> the hop: this node's position follows `Body.position - rest`, rounded to
##                                         whole pixels (`dog_controller.gd` moves `Body`, so the sprite hops with no edit there).
## It never writes `Body`, `FacingIndicator`, the grid or any gameplay state, and it never touches the actor root.
##
## Layers: `add_layer(id, sheets, tint)`; `sheets` maps a pose name to a sheet `Texture2D` (frames
## `frame_size`, one row per facing, as many columns as the pose has frames). Every layer shares one frame
## index and one row. A layer's `modulate` is its tint (clothing colours; no shader). A pose a layer has no
## sheet for falls back to its `idle` sheet.
##
## Time: `_process` calls `advance(delta)`. Tests turn `auto_advance` off and call `advance(dt)` themselves.
## Reference it as `const Visual := preload("res://assets/actors/visual.gd")`, no `class_name` (D-017).
extends Node2D

const Self := preload("res://assets/actors/visual.gd")

const POSE_WALK: String = "walk"
const POSE_IDLE: String = "idle"
## Sheet row per facing (the contract: down, left, right, up).
const ROW_OF: Dictionary = {
	Vector2i.DOWN: 0,
	Vector2i.LEFT: 1,
	Vector2i.RIGHT: 2,
	Vector2i.UP: 3,
}
## Walk frames shown per step (the cadence is step_time / FRAMES_PER_STEP per frame).
const FRAMES_PER_STEP: int = 2
## A step that started again within this many seconds of the last finish continues the walk cycle
## instead of restarting it (held keys and trail steps chain tile after tile).
const CHAIN_GRACE_S: float = 0.05
## A walk with no `step_finished` this long after `step_time` ran out (a mover released or re-placed
## mid-step emits none) goes back to idle.
const STEP_SLACK_S: float = 0.25
## Seconds per frame of a non-walk pose; any pose not listed uses DEFAULT_FRAME_S.
const DEFAULT_FRAME_S: float = 0.2

## Size of one frame in the sheets.
@export var frame_size: Vector2i = Vector2i(16, 32)
## Where the frame's top-left corner sits relative to the actor origin (the cell centre) at rest.
## A 16x32 person on a cell: (-8, -24), so the frame's bottom is at +8, the cell's bottom edge.
@export var anchor: Vector2i = Vector2i(-8, -24)
## When true, `_process` advances time. Tests set it to false and call advance().
@export var auto_advance: bool = true
## Seconds per frame for the poses that are not walking (see DEFAULT_FRAME_S).
var frame_times: Dictionary = {POSE_IDLE: 0.5}

var _layers: Array[Dictionary] = []  # {id: String, sprite: Sprite2D, sheets: Dictionary}
var _mover: Node = null
var _body: Control = null
var _body_rest: Vector2 = Vector2.ZERO
var _pose: String = POSE_IDLE
var _row: int = 0
var _col: int = 0
var _clock: float = 0.0  # time into the current frame
var _walking: bool = false
var _walk_frame_s: float = 0.075
var _step_left: float = 0.0  # time left before the step is assumed finished (see STEP_SLACK_S)
var _since_finish: float = INF
var _resume_col: int = 0  # where the last walk stopped, for a chained step
var _resume_clock: float = 0.0
var _forced_pose: String = ""  # a pose set by set_pose() that holds until the next step or clear_pose()


func _ready() -> void:
	var actor: Node = get_parent()
	if actor != null and _mover == null:
		bind(actor.get_node_or_null("GridMover"), actor.get_node_or_null("Body") as Control)


## Connects to `mover` (a GridMover) and reads `body`'s rest position (the hidden ColorRect). Either may be
## null (then that part does nothing). Calling it again rebinds.
func bind(mover: Node, body: Control) -> void:
	_unbind()
	_mover = mover
	_body = body
	if _body != null:
		_body_rest = _body.position
	if _mover != null:
		_mover.facing_changed.connect(_on_facing_changed)
		_mover.step_started.connect(_on_step_started)
		_mover.step_finished.connect(_on_step_finished)
		_row = ROW_OF.get(_mover.facing, 0)
		if _mover.is_moving():
			_start_walk()
	_follow_body()
	_apply()


func _unbind() -> void:
	if is_instance_valid(_mover):
		if _mover.facing_changed.is_connected(_on_facing_changed):
			_mover.facing_changed.disconnect(_on_facing_changed)
		if _mover.step_started.is_connected(_on_step_started):
			_mover.step_started.disconnect(_on_step_started)
		if _mover.step_finished.is_connected(_on_step_finished):
			_mover.step_finished.disconnect(_on_step_finished)
	_mover = null
	_body = null


func _exit_tree() -> void:
	_unbind()


func _enter_tree() -> void:
	# A Visual that left the tree and came back (an actor moved between worlds) binds again.
	if _mover == null and is_node_ready():
		var actor: Node = get_parent()
		if actor != null:
			bind(actor.get_node_or_null("GridMover"), actor.get_node_or_null("Body") as Control)


# --- Loading helpers (shared by the actor visuals) ---------------------------------------------

## Is `path` loadable? In a checkout the `.import` file names the imported file, which exists only after
## the import step (D-060); in an exported build there is no `.import` and the resource remap answers.
static func is_loadable(path: String) -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(path + ".import") != OK:
		return ResourceLoader.exists(path)
	var dest: Variant = cfg.get_value("remap", "path", "")
	return dest is String and not (dest as String).is_empty() and FileAccess.file_exists(dest as String)


## The texture at `path`, or null when it is not imported (no engine error; the caller reports once).
static func load_texture(path: String) -> Texture2D:
	return load(path) as Texture2D if is_loadable(path) else null


## The parsed JSON object at `path`, or {} with a push_error naming the file when it is missing or not an object.
static func read_json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if parsed is Dictionary:
		return parsed
	push_error("Visual: %s is missing or not a JSON object" % path)
	return {}


# --- Layers --------------------------------------------------------------------------------------

## Adds a sprite layer on top of the existing ones and returns it. `sheets` maps pose -> Texture2D.
func add_layer(id: String, sheets: Dictionary, tint: Color = Color.WHITE) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.name = "Layer_" + id
	sprite.centered = false
	sprite.region_enabled = true
	sprite.position = Vector2(anchor)
	sprite.modulate = tint
	add_child(sprite)
	_layers.append({"id": id, "sprite": sprite, "sheets": sheets})
	_apply()
	return sprite


## Removes every layer (the pose and the facing stay).
func clear_layers() -> void:
	for layer in _layers:
		var sprite: Sprite2D = layer["sprite"]
		remove_child(sprite)
		sprite.free()
	_layers.clear()


func get_layer_ids() -> Array[String]:
	var out: Array[String] = []
	for layer in _layers:
		out.append(layer["id"])
	return out


## The sprite of layer `id`, or null.
func get_layer(id: String) -> Sprite2D:
	for layer in _layers:
		if layer["id"] == id:
			return layer["sprite"]
	return null


func set_layer_tint(id: String, tint: Color) -> void:
	var sprite: Sprite2D = get_layer(id)
	if sprite != null:
		sprite.modulate = tint


# --- Reading the state ---------------------------------------------------------------------------

func get_pose() -> String:
	return _pose


## The sheet row: 0 down, 1 left, 2 right, 3 up.
func get_row() -> int:
	return _row


## The frame column within the current pose's sheet.
func get_col() -> int:
	return _col


## How many columns the current pose has (read from its first layer's sheet), 0 with no layers.
func get_frame_count() -> int:
	return _frame_count()


func is_walking() -> bool:
	return _walking


## The pixel rectangle of the whole visual relative to the actor origin, hop included: where the
## frame sits (`anchor`, `frame_size`) plus this node's whole-pixel offset.
func get_rect() -> Rect2:
	return Rect2(Vector2(anchor) + position, Vector2(frame_size))


## Shows `pose` (a key of the layers' sheets) until the next step starts or `clear_pose()`. Used by
## owners of extra poses (the dog's happy and sleep frames). A step still wins: walking shows walk.
func set_pose(pose: String) -> void:
	_forced_pose = pose
	if not _walking:
		_show_pose(pose)


func clear_pose() -> void:
	_forced_pose = ""
	if not _walking:
		_show_pose(POSE_IDLE)


# --- Time ----------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if auto_advance:
		advance(delta)


## Moves time forward by `dt` seconds: frames, the safety timeout of a walk, and the hop offset.
func advance(dt: float) -> void:
	if _since_finish < INF:
		_since_finish += dt
	if _walking:
		_step_left -= dt
		if _step_left < -STEP_SLACK_S:
			_stop_walk()  # no step_finished came (the mover was released or re-placed mid-step)
	var frame_s: float = _walk_frame_s if _walking else float(frame_times.get(_pose, DEFAULT_FRAME_S))
	var count: int = _frame_count()
	if count > 1 and frame_s > 0.0:
		_clock += dt
		var advanced: bool = false
		while _clock >= frame_s:
			_clock -= frame_s
			_col = (_col + 1) % count
			advanced = true
		if advanced:
			_apply()
	_follow_body()


# --- Mover signals -------------------------------------------------------------------------------

func _on_facing_changed(dir: Vector2i) -> void:
	_row = ROW_OF.get(dir, _row)
	_apply()


func _on_step_started(_from: Vector2i, _to: Vector2i) -> void:
	_start_walk()
	_apply()


func _on_step_finished(_cell: Vector2i) -> void:
	_stop_walk()


func _start_walk() -> void:
	var step_time: float = float(_mover.step_time) if _mover != null else 0.15
	_walk_frame_s = maxf(step_time / float(FRAMES_PER_STEP), 0.001)
	_step_left = step_time
	var chained: bool = _since_finish <= CHAIN_GRACE_S
	_since_finish = INF
	if _walking:
		return  # a step that starts while one runs (a swap) keeps the cycle
	_walking = true
	_show_pose(POSE_WALK)
	if chained:
		_col = mini(_resume_col, maxi(_frame_count() - 1, 0))
		_clock = _resume_clock
		_apply()


func _stop_walk() -> void:
	if not _walking:
		return
	_walking = false
	_since_finish = 0.0
	_resume_col = _col
	_resume_clock = _clock
	_show_pose(_forced_pose if not _forced_pose.is_empty() else POSE_IDLE)


## Switches the pose and restarts its cycle. Showing the pose that is already up changes nothing.
func _show_pose(pose: String) -> void:
	if pose == _pose:
		return
	_pose = pose
	_col = 0
	_clock = 0.0
	_apply()


# --- Drawing -------------------------------------------------------------------------------------

func _frame_count() -> int:
	if _layers.is_empty() or frame_size.x <= 0:
		return 0
	var sheet: Texture2D = _sheet_of(_layers[0], _pose)
	return sheet.get_width() / frame_size.x if sheet != null else 0


func _sheet_of(layer: Dictionary, pose: String) -> Texture2D:
	var sheets: Dictionary = layer["sheets"]
	var sheet: Variant = sheets.get(pose)
	if sheet == null:
		sheet = sheets.get(POSE_IDLE)
	return sheet as Texture2D


func _apply() -> void:
	var count: int = _frame_count()
	if count > 0 and _col >= count:
		_col = 0
	for layer in _layers:
		var sprite: Sprite2D = layer["sprite"]
		var sheet: Texture2D = _sheet_of(layer, _pose)
		if sprite.texture != sheet:
			sprite.texture = sheet
		sprite.region_rect = Rect2(_col * frame_size.x, _row * frame_size.y, frame_size.x, frame_size.y)


func _follow_body() -> void:
	if is_instance_valid(_body):
		position = (_body.position - _body_rest).round()

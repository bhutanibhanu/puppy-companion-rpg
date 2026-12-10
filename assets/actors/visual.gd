## The art-owned picture of an actor (art-pass-1 T9, D-062; interface record in docs/lanes/art.md).
## A `Node2D` named `Visual`, a sibling of the actor's `GridMover` and of its hidden `ColorRect` `Body`.
## It owns sprite layers and nothing else, and it only READS existing state:
##  - `GridMover.facing_changed(dir)`   -> the sheet row (0 down, 1 left, 2 right, 3 up, the contract's row order);
##  - `GridMover.step_started`          -> the walk pose. ONE WALK CYCLE SPANS TWO STEPS (art-quality T4, D-201): each
##                                         frame shows `2 * step_time / walk_frame_count` seconds, where `step_time` is
##                                         read from that mover at that moment (so a slower mover has a slower cycle:
##                                         Emma's 0.30 s steps, npc-m2). A 4-frame walk keeps the old `step_time / 2`
##                                         exactly; a 6-frame dog walk is `step_time / 3`; an 8-frame walk `step_time / 4`.
##                                         The cycle is PHASE-LOCKED to the steps (art-quality T7, D-201): the first step of
##                                         a walk starts at frame 0, every chained step at frame (k % 2) * frames / 2 with a
##                                         fresh frame clock, so a foot contact lands on each step start even when the mover
##                                         leaves a frame between steps (a real chained step lasts about 10 frames of 1/60 s
##                                         for a 0.15 s `step_time`, and an unlocked cycle drifted a frame every two steps).
##                                         A walk that resumes within STEP_MEMORY_S of a stop counts on too (the other foot);
##  - `GridMover.step_finished`         -> the idle pose, unless the next step has already started (a listener
##                                         connected before this node, such as a controller that rebinds after a scene
##                                         change, may start it inside the same signal; `is_moving()` is then true and
##                                         the walk goes on) or starts within STEP_MEMORY_S (the next step of the cycle);
##  - `Body.position`                   -> the hop: this node's position follows `Body.position - rest`, rounded to
##                                         whole pixels (`dog_controller.gd` moves `Body`, so the sprite hops with no edit there).
## It never writes `Body`, `FacingIndicator`, the grid or any gameplay state, and it never touches the actor root.
##
## Layers: `add_layer(id, sheets, tint)`; `sheets` maps a pose name to a sheet `Texture2D` (frames
## `frame_size`, one row per facing, as many columns as the pose has frames). Every layer shares one frame
## index and one row. A layer's `modulate` is its tint (clothing colours; no shader). A pose a layer has no
## sheet for falls back to its `idle` sheet.
##
## Holds: `frame_times[pose]` is either one number (seconds per frame) or an Array with one number per frame of that
## pose's sheet (art-quality T4: an idle that rests on one frame and blinks briefly). Every value must be finite and
## positive and an Array must have exactly the sheet's frame count; otherwise the pose uses DEFAULT_FRAME_S per frame
## (one warning per pose). A large `dt` advances deterministically: whole cycles are dropped first, so the loop runs at
## most one cycle of frames. Walking ignores `frame_times` (the walk rule above).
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
## One walk cycle (all the walk sheet's frames) spans this many steps (D-201); seconds per walk frame are
## STEPS_PER_CYCLE * step_time / walk_frame_count.
const STEPS_PER_CYCLE: int = 2
## The walk frame time used when a sheet has no frames to count (no layers yet): the old two-frames-per-step cadence.
const FALLBACK_WALK_FRAMES: int = 4
## The shortest frame time accepted, so no hold can make the frame loop spin.
const MIN_FRAME_S: float = 0.001
## A walk that starts again within this many seconds of the last finish counts on from the last step (a held key or a
## trail step chains tile after tile; art-quality T7 widened this from 0.05 s): it shows the other half of the cycle, so an actor that steps with pauses (Cooper trailing Emma steps every ~0.32 s
## at a 0.15 s step_time) alternates its legs instead of repeating the first half on every step. The stand still
## shows during the pause.
const STEP_MEMORY_S: float = 0.4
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
## Seconds per frame for the poses that are not walking: a number, or an Array of per-frame holds (see Holds above).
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
var _step_index: int = 0  # steps since the walk began (a step after a stop within STEP_MEMORY_S counts on)
var _forced_pose: String = ""  # a pose set by set_pose() that holds until the next step or clear_pose()
var _warned_holds: Dictionary = {}  # pose -> true once a malformed hold was reported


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
	var count: int = _frame_count()
	if count > 1 and dt > 0.0:
		var holds: PackedFloat64Array = _holds(count)
		var cycle: float = 0.0
		for h: float in holds:
			cycle += h
		_clock += dt
		var start_col: int = _col
		if _clock >= cycle:
			_clock = fmod(_clock, cycle)  # whole cycles end on the same column; at most one cycle is stepped below
		var advanced: bool = _col != start_col
		var guard: int = count + 1
		while _clock >= holds[_col] and guard > 0:
			_clock -= holds[_col]
			_col = (_col + 1) % count
			advanced = true
			guard -= 1
		if advanced or dt >= cycle:
			_apply()
	_follow_body()


## Seconds each frame of the current pose shows (`count` entries, each at least MIN_FRAME_S).
func _holds(count: int) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	out.resize(count)
	if _walking:
		out.fill(_walk_frame_s)
		return out
	var value: Variant = frame_times.get(_pose, DEFAULT_FRAME_S)
	if value is float or value is int:
		if _valid_hold(value):
			out.fill(float(value))
			return out
	elif value is Array or value is PackedFloat64Array or value is PackedFloat32Array:
		var list: Array = Array(value)
		var ok: bool = list.size() == count
		for v: Variant in list:
			ok = ok and (v is float or v is int) and _valid_hold(v)
		if ok:
			for i: int in count:
				out[i] = float(list[i])
			return out
	if not _warned_holds.has(_pose):
		_warned_holds[_pose] = true
		push_warning("Visual: frame_times[\"%s\"] is not a positive number or one per frame (%d); using %s s" % [_pose, count, DEFAULT_FRAME_S])
	out.fill(DEFAULT_FRAME_S)
	return out


static func _valid_hold(v: Variant) -> bool:
	var f: float = float(v)
	return is_finite(f) and f >= MIN_FRAME_S


# --- Mover signals -------------------------------------------------------------------------------

func _on_facing_changed(dir: Vector2i) -> void:
	_row = ROW_OF.get(dir, _row)
	_apply()


func _on_step_started(_from: Vector2i, _to: Vector2i) -> void:
	_start_walk()
	_apply()


func _on_step_finished(_cell: Vector2i) -> void:
	if is_instance_valid(_mover) and _mover.is_moving():
		return  # the next step already started inside this signal (an earlier listener): the walk goes on
	_stop_walk()


func _start_walk() -> void:
	var step_time: float = float(_mover.step_time) if _mover != null else 0.15
	var walk_frames: int = _count_of(POSE_WALK)
	if walk_frames <= 0:
		walk_frames = FALLBACK_WALK_FRAMES
	_walk_frame_s = maxf(float(STEPS_PER_CYCLE) * step_time / float(walk_frames), MIN_FRAME_S)
	_step_left = step_time
	var resumed: bool = _since_finish <= STEP_MEMORY_S  # a held key, a trail step, or a short pause between steps
	_since_finish = INF
	if _walking:
		# a step that starts while one runs (a swap, or a controller that started it inside step_finished) is the
		# next step of the same walk
		_step_index += 1
		_lock_phase()
		return
	_walking = true
	_show_pose(POSE_WALK)
	if resumed:
		_step_index += 1
		_lock_phase()
	else:
		_step_index = 0


## The walk frame for the current step: the first frame of the cycle's half that this step owns, with a fresh clock.
func _lock_phase() -> void:
	var count: int = _frame_count()
	_col = floori(float((_step_index % STEPS_PER_CYCLE) * count) / float(STEPS_PER_CYCLE)) if count > 0 else 0
	_clock = 0.0
	_apply()


func _stop_walk() -> void:
	if not _walking:
		return
	_walking = false
	_since_finish = 0.0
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
	return _count_of(_pose)


## Columns of `pose` in the first layer's sheet (0 with no layers or no sheet).
func _count_of(pose: String) -> int:
	if _layers.is_empty() or frame_size.x <= 0:
		return 0
	var sheet: Texture2D = _sheet_of(_layers[0], pose)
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

## The park-arrival moment (world-m2 T8, design §4 Park arrival, D-071): a plain Node in the
## neighborhood scene that plays a short neutral dialogue once, at a safe time, while the player
## is in the park. It does nothing else: no puppy contact of any kind (no reaction call, no
## persistent-actor lookup, no stat, no puppy signal) and it emits no signal of its own. Events is
## used only to listen to `player_moved`.
##
## Contract:
##  - Exports: `marker` (the gate cells, default "area:park_arrival"), `dialogue_id` (default
##    "neighborhood.park_arrival"), placeholder `lines` (the fallback when no handler is
##    registered), `entrance_marker` (a cell just inside the park, default "waypoint:park_entrance"),
##    `auto_tick` (tests turn it off and call tick(dt)).
##  - Injectables (null = the default): `state` (holds the flags: get_flag / set_flag; null = the
##    GameState autoload), `ui` (the UI facade; null = the UI autoload), `encounter_director` (a node
##    with `is_active()`).
##  - Listens to `Events.player_moved(cell)` (connected in _enter_tree, disconnected in _exit_tree).
##    It remembers the cell. If the flag `walk.arrived_park` is already set it does nothing, ever.
##    If it is not pending and the cell is one of the marker's cells it becomes PENDING. If it is
##    pending and the cell is outside the park (not a gate cell, not in the interior) it cancels,
##    without setting the flag. Then it tries to play.
##  - The park (design §4): `ParkRegion.interior(grid, <entrance marker cell>, <gate cells>)`, computed
##    once, lazily, from the world (the nearest ancestor with get_grid() and get_marker_cells()), so
##    nothing is hard-coded. No world, or a marker with no cells: never pending, no crash.
##  - While pending, `tick(dt)` (called from _process when `auto_tick`) re-checks every
##    CHECK_SECONDS: outside the tree or outside the park cancels, otherwise it tries to play. So a
##    player who walks in while a conversation or encounter is running gets the moment once it ends,
##    if still in the park, with no re-entry. Processing is off whenever the node is not pending.
##  - SAFE to play only when ALL of these are false: `GameState.is_input_locked()` (always the
##    autoload: the dialogue, choice, scene-transition and encounter locks live there), the UI's
##    `is_dialogue_open()`, and the encounter director's `is_active()`. The director is the injected
##    one, else the running main scene's `get_encounter_director()` (when it has one), else none.
##    None, null or no `is_active` method means not active.
##  - WHEN it plays it sets `walk.arrived_park` = true FIRST (so the moment happens at most once even
##    if the dialogue is interrupted), clears pending, then awaits
##    `ui.play_dialogue(dialogue_id, "", lines, dialogue_id, self)`. A `_playing` flag stops
##    re-entry while it runs.
## Reference it by path (no class_name, D-017).
extends Node

const ParkRegion := preload("res://scripts/world/park_region.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

const FLAG: String = "walk.arrived_park"
const CHECK_SECONDS: float = 0.25

## The gate cells' map marker.
@export var marker: String = "area:park_arrival"
## The dialogue this plays. Real text lives in data/dialogue/walk.json.
@export var dialogue_id: String = "neighborhood.park_arrival"
## Placeholder lines (the fallback when no dialogue handler is registered).
@export var lines: PackedStringArray = PackedStringArray([
	"Soft grass stretches out ahead, and a pond glimmers beyond the trees.",
	"A bench waits in the shade, and the gate is behind you.",
])
## A map marker for a cell just inside the park (the flood fill starts here).
@export var entrance_marker: String = "waypoint:park_entrance"
## Re-check while pending from _process. Tests turn this off and call tick(dt).
@export var auto_tick: bool = true

## Holds the flags (get_flag / set_flag). null = the `GameState` autoload.
var state: Object = null
## The UI facade. null = the `UI` autoload.
var ui: Node = null
## A node with is_active(). null = the running main scene's get_encounter_director(), else none.
var encounter_director: Node = null

var _pending: bool = false
var _playing: bool = false
var _elapsed: float = 0.0
var _last_cell: Vector2i = WorldGrid.NO_CELL
var _region_world: Node = null
var _interior: Array[Vector2i] = []
var _gate_cells: Array[Vector2i] = []
var _errors: PackedStringArray = PackedStringArray()


func _enter_tree() -> void:
	if not Events.player_moved.is_connected(_on_player_moved):
		Events.player_moved.connect(_on_player_moved)
	_update_processing()


func _ready() -> void:
	_update_processing()


func _exit_tree() -> void:
	if Events.player_moved.is_connected(_on_player_moved):
		Events.player_moved.disconnect(_on_player_moved)
	_set_pending(false)
	_region_world = null


func _process(delta: float) -> void:
	if auto_tick and _pending:
		tick(delta)


## True while the player stood on a gate cell (or in the park since) and the moment has not played.
func is_pending() -> bool:
	return _pending


## True while the dialogue is running.
func is_playing() -> bool:
	return _playing


## True when the arrival flag is set (it only ever turns true).
func has_arrived() -> bool:
	return _state().call("get_flag", FLAG, false) == true


## The problems this node noticed (a world with no cells for its marker, once). A copy.
func get_errors() -> PackedStringArray:
	return _errors.duplicate()


## Advances the re-check timer by `dt` seconds. Only does anything while pending: every
## CHECK_SECONDS it cancels (outside the tree or the park) or tries to play.
func tick(dt: float) -> void:
	if not _pending or dt <= 0.0:
		return
	_elapsed += dt
	if _elapsed + 0.000001 < CHECK_SECONDS:
		return
	_elapsed = 0.0
	if not is_inside_tree() or not _in_park(_last_cell):
		_set_pending(false)
		return
	_try_play()


func _on_player_moved(cell: Vector2i) -> void:
	_last_cell = cell
	if has_arrived():
		return
	if not _load_region():
		return
	if not _pending:
		if not _gate_cells.has(cell):
			return
		_set_pending(true)
	elif not _in_park(cell):
		_set_pending(false)
		return
	_try_play()


## Plays now if it is pending, safe and idle. A coroutine (it awaits the dialogue).
func _try_play() -> void:
	if not _pending or _playing or not is_safe():
		return
	_playing = true
	_state().call("set_flag", FLAG, true)
	_set_pending(false)
	await _ui().call("play_dialogue", dialogue_id, "", lines, dialogue_id, self)
	_playing = false


## True when no input lock is held, no dialogue is open and no encounter is active (header).
func is_safe() -> bool:
	if GameState.is_input_locked():
		return false
	if bool(_ui().call("is_dialogue_open")):
		return false
	return not _encounter_active()


func _encounter_active() -> bool:
	var director: Node = _director()
	if director == null or not director.has_method("is_active"):
		return false
	return bool(director.call("is_active"))


func _director() -> Node:
	if encounter_director != null and is_instance_valid(encounter_director):
		return encounter_director
	if not is_inside_tree():
		return null
	var main: Node = get_tree().current_scene
	if main != null and main.has_method("get_encounter_director"):
		return main.call("get_encounter_director") as Node
	return null


func _state() -> Object:
	return state if state != null and is_instance_valid(state) else GameState


func _ui() -> Node:
	return ui if ui != null and is_instance_valid(ui) else UI


func _set_pending(value: bool) -> void:
	_pending = value
	_elapsed = 0.0
	_update_processing()


func _update_processing() -> void:
	set_process(_pending and auto_tick)


func _in_park(cell: Vector2i) -> bool:
	return ParkRegion.contains(_interior, _gate_cells, cell)


## Finds the world and fills the gate cells and the interior (once per world). False when there
## is no world or the marker has no cells, so the node can never become pending.
func _load_region() -> bool:
	var world: Node = _world()
	if world == null:
		return false
	if world != _region_world:
		_region_world = world
		_gate_cells = world.call("get_marker_cells", marker)
		_interior = []
		if _gate_cells.is_empty():
			if _errors.is_empty():
				_errors.append("ParkArrival: world has no cells for marker '%s', it will not play" % marker)
		else:
			var entrance: Array[Vector2i] = world.call("get_marker_cells", entrance_marker)
			if not entrance.is_empty():
				_interior = ParkRegion.interior(world.call("get_grid"), entrance[0], _gate_cells)
	return not _gate_cells.is_empty()


func _world() -> Node:
	var n: Node = self
	while n != null:
		if n.has_method("get_grid") and n.has_method("get_marker_cells"):
			return n
		n = n.get_parent()
	return null

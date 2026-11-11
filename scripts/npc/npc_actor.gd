## The NPC actor (npc-m1 T5; design.md §4, owner clarifications 1-2; spec 03 §6-7). A thin
## Node2D that runs an NpcRoutine on its GridMover and is talkable through a follow_owner_cell
## Interactable. The routine decides; this node only carries its actions out. Logic lives in
## scripts/npc/npc_routine.gd (D-014).
## Script on the root Node2D "Npc" of scenes/actors/npc/npc.tscn. Children:
##   GridMover        scripts/core/grid_mover.gd (moves this root; step_time 0.15 s).
##   Body             16x32 placeholder ColorRect at (-8, -24), the player's footprint, in the
##                    def's color.
##   FacingIndicator  4x4 ColorRect, centred at BODY_CENTER + facing * INDICATOR_OFFSET (as the
##                    player's), following GridMover.facing_changed.
##   Interactable     scripts/core/interactable.gd with follow_owner_cell = true, so the player
##                    finds the NPC at its live mover cell (the step target mid-step).
## Like every GridMover actor, it must sit under a node at the world origin (the world's
## Actors), so its position is in world-root-local space.
## Reference it as `const NpcActor := preload("res://scripts/npc/npc_actor.gd")` (D-017).
##
## configure(def, waypoints, avoid = [], start_index = 0)
##   def        an NpcDB normalized def (NpcDB.get_def / list_for_scene).
##   waypoints  NpcDB.resolve_route(def, world)["waypoints"].
##   avoid      cells no path may cross (reserved_cells(world)).
##   start_index the waypoint the routine walks to first.
## Applies the def at once: Body color = def.color (NpcDB.DEFAULT_COLOR when missing or not a
## valid color), Interactable interaction_id = "npc.<id>", dialogue_id = def.dialogue_id,
## speaker = def.name, lines = def.lines, and Interactable.ui = `ui`. Stores the route for
## place_on(). Callable before or after entering the tree; it never moves or re-plans a placed
## NPC (the stored route takes effect on the next place_on()).
## static reserved_cells(world) -> Array[Vector2i]: every cell of the world's markers whose name
##   starts with one of NpcDB.RESERVED_PREFIXES ("door:", "spawn:"), in sorted marker-name order
##   then the marker's row-major order, without duplicates. [] for a world without get_markers().
## place_on(grid, cell, facing = DOWN) -> bool: validates first (a grid, a configured route, a
##   unit facing, a cell that isn't blocked for this NPC), then sets up a FRESH NpcRoutine with
##   (waypoints, def.routine, grid, avoid, start_index, def.notice_bubble) and GridMover.setup
##   (grid, cell, facing). On any failure it push_warnings / push_errors, returns false and
##   changes nothing: no grid registration, no position change, the previous routine is kept.
##   It snaps the NPC there (a spawn, not a step), so the director calls it while the screen is
##   black (design §3 Collisions: the one non-step move).
## watch(player_mover): the GridMover whose cell is the routine's player_cell. null stops
##   watching. get_player_cell() = that mover's cell when it is valid, set up, and on this NPC's
##   grid; otherwise NO_CELL (freed, off-grid, another world).
## ui: the UI facade (null = the `UI` autoload). Setting it (any time) also sets the
##   Interactable's ui, so the talk and the bubbles use the same facade.
## Ticking: with `auto_tick` (default true) _process calls tick(delta). Tests set it false and
##   call tick(dt). tick(dt) does nothing while the mover has no grid (not placed, or it left the
##   tree) or the routine isn't set up. Otherwise it calls routine.tick(dt, ctx) with
##     cell = mover.cell, moving = mover.is_moving(), facing = mover.facing,
##     player_cell = get_player_cell(), interacting = interactable.is_busy()
##   and carries out the returned actions in order:
##     {"step": dir}   mover.try_step(dir), then routine.step_result(started). A blocked step only
##                     turns the mover (D-020); nobody is pushed.
##     {"face": dir}   turn in place: GridMover.place(own cell, dir) (no grid move, no
##                     animation; GridMover has no other non-moving face API). Ignored mid-step.
##     {"bubble": s}   ui.bubble(self, s): non-blocking, no input lock (owner clarification 1).
## It never reads input, never pushes or pops an input lock and never starts a dialogue: only
## the player starts a talk, with E, through the Interactable (owner clarification 1). While a
## talk runs the Interactable is busy, which the routine turns into INTERACTING (stand still,
## face the player) until it ends.
## Queries: get_npc_id(), get_def() (a copy), get_waypoints() (a copy), get_avoid() (a copy),
## get_start_index(), get_state() (the routine's NpcRoutine.State), get_routine(), get_mover(),
## get_interactable(), get_body(), get_player_cell(), get_watched(), is_configured(),
## is_placed(), static indicator_center(dir).
extends Node2D

const Self := preload("res://scripts/npc/npc_actor.gd")
const NpcRoutine := preload("res://scripts/npc/npc_routine.gd")
const NpcDB := preload("res://scripts/npc/npc_db.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const Interactable := preload("res://scripts/core/interactable.gd")

const NO_CELL: Vector2i = WorldGrid.NO_CELL
const INTERACTION_PREFIX: String = "npc."
## Facing indicator center, relative to the actor origin (the cell center): the middle of the
## 16x32 body, pushed toward the facing side (the player's geometry).
const BODY_CENTER: Vector2 = Vector2(0, -8)
const INDICATOR_OFFSET: float = 6.0

## When true, _process ticks the routine with the frame delta. Tests turn it off and call tick().
@export var auto_tick: bool = true

## The UI facade for bubbles and the Interactable's talk (null = the `UI` autoload).
var ui: Node = null:
	set(value):
		ui = value
		_apply_ui()

## The routine FSM. Replaced by a fresh one on every successful place_on().
var routine: NpcRoutine = NpcRoutine.new()

var _def: Dictionary = {}
var _waypoints: Array[Dictionary] = []
var _avoid: Array[Vector2i] = []
var _start_index: int = 0
var _configured: bool = false
var _watched: GridMover = null


func _ready() -> void:
	var mover: GridMover = get_mover()
	if not mover.facing_changed.is_connected(_update_indicator):
		mover.facing_changed.connect(_update_indicator)
	_update_indicator(mover.facing)
	_apply_ui()


func _process(delta: float) -> void:
	if auto_tick:
		tick(delta)


# --- Setup -------------------------------------------------------------------------------------

## Applies `def` and stores the route (see the header).
func configure(def: Dictionary, waypoints: Array[Dictionary], avoid: Array[Vector2i] = [],
		start_index: int = 0) -> void:
	_def = def.duplicate(true)
	_waypoints = waypoints.duplicate(true)
	_avoid = avoid.duplicate()
	_start_index = start_index
	_configured = true
	var hex: String = str(def.get("color", NpcDB.DEFAULT_COLOR))
	if not Color.html_is_valid(hex):
		hex = NpcDB.DEFAULT_COLOR
	get_body().color = Color.html(hex)
	var it: Interactable = get_interactable()
	it.interaction_id = INTERACTION_PREFIX + get_npc_id()
	it.dialogue_id = str(def.get("dialogue_id", ""))
	it.speaker = str(def.get("name", ""))
	var lines := PackedStringArray()
	var raw: Variant = def.get("lines", [])
	if raw is Array or raw is PackedStringArray:
		for line: Variant in raw:
			lines.append(str(line))
	it.lines = lines
	_apply_ui()


## The world's door:* and spawn:* cells (see the header).
static func reserved_cells(world: Node) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if world == null or not world.has_method("get_markers"):
		return out
	var markers: Dictionary = world.call("get_markers")
	var names: Array = markers.keys()
	names.sort()
	for name: Variant in names:
		var marker_name: String = str(name)
		for prefix: String in NpcDB.RESERVED_PREFIXES:
			if marker_name.begins_with(prefix):
				for cell: Vector2i in markers[name]:
					if not cell in out:
						out.append(cell)
				break
	return out


## Puts the NPC on `grid` at `cell` with a fresh routine (see the header). Changes nothing on
## failure.
func place_on(grid: WorldGrid, cell: Vector2i, facing: Vector2i = Vector2i.DOWN) -> bool:
	if grid == null:
		push_warning("NpcActor.place_on: no grid")
		return false
	if not _configured:
		push_warning("NpcActor.place_on: configure() first")
		return false
	if not GridMover.is_direction(facing):
		push_warning("NpcActor.place_on: %s is not a unit direction" % [facing])
		return false
	if grid.is_blocked(cell, self):
		push_warning("NpcActor.place_on: npc '%s': cell %s is blocked" % [get_npc_id(), cell])
		return false
	var fresh: NpcRoutine = NpcRoutine.new()
	var settings: Variant = _def.get("routine", {})
	if not fresh.setup(_waypoints, settings if settings is Dictionary else {}, grid, _avoid,
			_start_index, str(_def.get("notice_bubble", ""))):
		return false  # NpcRoutine.setup push_errored
	if not get_mover().setup(grid, cell, facing):
		return false  # GridMover.setup warned
	routine = fresh
	return true


## Watches `player_mover` (a GridMover; null stops watching).
func watch(player_mover: Node) -> void:
	_watched = player_mover as GridMover
	if player_mover != null and _watched == null:
		push_warning("NpcActor.watch: %s is not a GridMover" % [player_mover])


# --- Ticking -----------------------------------------------------------------------------------

## Advances the routine by `dt` seconds and carries out its actions (see the header).
func tick(dt: float) -> void:
	var mover: GridMover = get_mover()
	if mover.get_grid() == null or routine.get_waypoint_count() == 0:
		return
	var ctx: Dictionary = {
		"cell": mover.cell,
		"moving": mover.is_moving(),
		"facing": mover.facing,
		"player_cell": get_player_cell(),
		"interacting": get_interactable().is_busy(),
	}
	for action: Dictionary in routine.tick(dt, ctx):
		if action.has("step"):
			routine.step_result(mover.try_step(action["step"]))
		elif action.has("face"):
			_turn(action["face"])
		elif action.has("bubble"):
			_ui().call("bubble", self, str(action["bubble"]))


# --- Queries -----------------------------------------------------------------------------------

func get_npc_id() -> String:
	return str(_def.get("id", ""))


func get_def() -> Dictionary:
	return _def.duplicate(true)


func get_waypoints() -> Array[Dictionary]:
	return _waypoints.duplicate(true)


func get_avoid() -> Array[Vector2i]:
	return _avoid.duplicate()


func get_start_index() -> int:
	return _start_index


## The routine's state (an NpcRoutine.State value).
func get_state() -> int:
	return routine.get_state()


func get_routine() -> NpcRoutine:
	return routine


func get_mover() -> GridMover:
	return get_node("GridMover") as GridMover


func get_interactable() -> Interactable:
	return get_node("Interactable") as Interactable


func get_body() -> ColorRect:
	return get_node("Body") as ColorRect


## The watched mover, or null (also once it has been freed).
func get_watched() -> GridMover:
	return _watched if is_instance_valid(_watched) else null


## The player cell the routine sees: the watched mover's cell when it is on this NPC's grid.
func get_player_cell() -> Vector2i:
	var watched: GridMover = get_watched()
	var grid: WorldGrid = get_mover().get_grid()
	if watched == null or grid == null or watched.get_grid() != grid:
		return NO_CELL
	return watched.cell


func is_configured() -> bool:
	return _configured


## True while the NPC stands on a grid (its mover is set up).
func is_placed() -> bool:
	return get_mover().get_grid() != null


## Where the facing indicator's center goes for `dir`.
static func indicator_center(dir: Vector2i) -> Vector2:
	return BODY_CENTER + Vector2(dir) * INDICATOR_OFFSET


# --- Internals ---------------------------------------------------------------------------------

## Turns in place (no grid move, no animation). Ignored mid-step or for a non-unit direction.
func _turn(dir: Vector2i) -> void:
	var mover: GridMover = get_mover()
	if not GridMover.is_direction(dir) or mover.is_moving():
		return
	mover.place(mover.cell, dir)


func _ui() -> Node:
	return ui if ui != null and is_instance_valid(ui) else UI


func _apply_ui() -> void:
	var it: Node = get_node_or_null("Interactable")
	if it != null:
		it.set("ui", ui)


func _update_indicator(dir: Vector2i) -> void:
	var indicator: Control = get_node("FacingIndicator") as Control
	indicator.position = indicator_center(dir) - indicator.size * 0.5

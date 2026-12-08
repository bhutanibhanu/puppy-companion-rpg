## The NPC actor (npc-m1 T5; design.md §4, owner clarifications 1-2; spec 03 §6-7). A thin
## Node2D that runs an NpcRoutine on its GridMover and is talkable through a follow_owner_cell
## Interactable. The routine decides; this node only carries its actions out. Logic lives in
## scripts/npc/npc_routine.gd (D-014).
## Script on the root Node2D "Npc" of scenes/actors/npc/npc.tscn. Children:
##   GridMover        scripts/core/grid_mover.gd (moves this root; step_time from def.step_time_s, 0.15 s default).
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
## speaker = def.name, lines = def.lines, and Interactable.ui = `ui`; the mover's step_time comes
## from def.step_time_s (npc-m2 T9). Stores the route for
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
##
## Re-entry re-placement (npc-m1 T6 + QA fix F1, D-038, resolves OQ-D13 without a SceneRouter
## change):
##  - place_on() remembers the grid (get_grid()), and the NPC remembers its last cell and facing
##    (get_last_cell(), get_last_facing(): set by place_on() and recorded on leaving the tree;
##    GridMover.release() keeps mover.cell / facing).
##  - Leaving the tree releases the mover (it vacates the grid, D-020), so a detached world's
##    NPC is off the grid. It re-registers when it enters the tree again, only if it was placed
##    before (has a grid), its mover is off the grid, and its world (Interactable.world_of) is the
##    world whose grid it was placed on. So a freshly instanced NPC entering the tree for the
##    first time, an NPC placed again meanwhile, or one moved into another world does nothing.
##  - Synchronous path (the normal case): when the last cell isn't blocked for this NPC, it
##    re-registers there inside _enter_tree (GridMover.setup with the last facing; GridMover has
##    no _enter_tree/_ready, so the child entering after its parent resets nothing). So when
##    SceneRouter's rollback (_swap) re-adds the old world, the NPC is back on the grid before
##    the router re-places the player and the persistent actors, and before go_to() returns
##    false: the failed transition is complete with no NPC missing from the grid. This can't
##    take the player's cell: just before the detach the NPC, the player and the persistent
##    actors were all on that grid on distinct cells, every mover released during the detach,
##    and nothing else registers on the old grid until the router re-places them.
##  - Deferred path (last cell taken: something claimed it while the world was out of the tree):
##    is_reentry_pending() turns true and it re-registers DEFERRED (call_deferred, run when the
##    engine flushes deferred calls after the current synchronous code, so after a rollback has
##    re-placed the player), on nearest_free_cell(grid, last cell, avoid, self). The deferred
##    call re-checks the conditions above (still in the tree, mover still off the grid, same
##    world); a freed NPC's pending call is dropped by the engine. Any entry that doesn't take
##    the synchronous path (also a first entry with a grid, or another world) goes through it.
##  - Either path sets the mover up with the last facing (GridMover.setup: a snap, not a step; a
##    rollback only happens while a failed transition has the screen black). Detached mid-step,
##    the last cell is the step's target. The routine is KEPT, so it continues. On a moved-to
##    cell the routine's displacement rules re-plan (a WALK path that doesn't continue from the
##    new cell is re-planned; a dwell finishes its wait and then walks from the new cell;
##    RETURNING re-plans its leg).
##  - Nothing free within RELOCATE_MAX_STEPS: push_error naming the NPC, and it stays off the
##    grid (tick() does nothing then). get_reentry_errors() keeps those messages.
## static nearest_free_cell(grid, from, avoid = [], actor = null, max_steps = RELOCATE_MAX_STEPS)
##   -> Vector2i: `from` when it isn't blocked for `actor`; else a BFS from `from` over in-bounds,
##   non-solid cells (actors don't stop the search, walls do) in WorldGrid.neighbors4 order
##   (up, down, left, right), at most max_steps steps out, returning the first cell found that
##   isn't blocked for `actor` and isn't in `avoid`. Deterministic. NO_CELL when there is none
##   (or no grid, or `from` out of bounds).
## Freed = vacated: freeing the NPC in the tree runs GridMover.release() on exit (D-020).
##
## Encounter control (encounter-emma-cooper T7; the S3 listed change, design §7, additive: nothing
## above changes for an NPC that is never taken under control). The encounter director can pause
## Emma's route, turn and step her by hand, and give the route back. Plain rules:
##  - take_control() -> bool: false (push_warning) when the NPC isn't placed (its mover has no
##    grid) or isn't configured. Otherwise it marks the NPC controlled and returns true. Calling
##    it again while controlled returns true and does nothing else.
##  - is_controlled() -> bool.
##  - While controlled, tick(dt) still runs the routine so its timers behave as in a talk, but it
##    feeds it interacting = true and DISCARDS every action it returns: no step, no face, no
##    bubble. So the routine sits in INTERACTING and the NPC moves only through control_step()
##    and control_face(). The Interactable and the talk are not touched here.
##  - control_step(dir) -> bool: only while controlled, for a unit direction, when the mover is
##    not mid-step. It calls GridMover.try_step(dir) and returns its result (true = a step
##    started; a blocked step only turns the mover and returns false, D-020; nobody is pushed).
##    In every other case it returns false and nothing happens.
##  - control_face(dir): the same conditions; turns in place (no grid move, no animation).
##  - release_control(): clears the flag; calling it when not controlled does nothing. When the
##    routine has a start_cooldown() method (npc-m2 adds it; it is called only if present), it
##    is called so she doesn't greet the player at once. Nothing else is done here: the next
##    tick feeds interacting = false, so the routine goes INTERACTING -> RETURNING_TO_ROUTINE
##    (after resume_delay_s) and continues, with a fresh leg from where she stands if she was
##    moved off her waypoint.
##  - Control holds no node references, so a freed or tree-exited controlled NPC can't leave a
##    dangling reference. Leaving the tree does NOT release control; the encounter owns that.
##
## Talk override (encounter-emma-cooper T8; the S4 listed change, design §7, additive: nothing
## above changes for an NPC that never has an override). It lets the encounter take E on Emma
## without touching Interactable, UI or the dialogue handler. Plain rules:
##  - set_talk_override(c: Callable): while c is a valid callable, the actor makes ITSELF the
##    `ui` of its own Interactable (any Node with a play_dialogue method works there). Setting a
##    new one replaces the old one.
##  - clear_talk_override(): removes it and puts the Interactable's ui back to exactly what the
##    normal wiring sets (the actor's `ui` property). Calling it with no override does nothing.
##  - has_talk_override() -> bool: true while the stored callable is valid.
##  - play_dialogue(dialogue_id, speaker, lines, fallback_id = "", source = null): what the
##    Interactable calls on its ui. With a valid override it awaits the override (no arguments;
##    it may be a coroutine) and returns, so her own dialogue is NOT played. Without one it
##    forwards to the real UI facade exactly as the Interactable would have.
##  - The Interactable's own busy flag stays set while the override runs, so a second E is ignored.
##  - Setting the actor's `ui` while an override is set keeps the override wiring: the
##    Interactable keeps pointing at the actor, and the new `ui` is used once it is cleared.
##  - Leaving the tree clears the override. The control state (T7) is not touched.
##
## Notice bubble override (art-pass-1 follow-up, additive; nothing above changes for an NPC that never
## has one). set_notice_bubble(text) replaces the def's notice_bubble for this actor: the running
## routine at once, and every routine place_on() builds later ("" = noticing with no bubble). The def
## and the data file are not touched. get_notice_bubble() = the override, else the def's text. The
## encounter lane sets it to "" once the encounter is completed, so Emma does not repeat the
## encounter's opening line to a player she has already met.
##
## Companion (npc-m3 T3, S6; additive: nothing above changes for an NPC without one). NpcCompanion.spawn
## (scripts/npc/npc_companion.gd) calls set_companion(dog) with the NPC-mode DogController it spawned from the
## def's `companion` data (Emma's Cooper). get_companion() returns him, or null when there is none or he was
## freed or queued for deletion. The actor only holds a reference: the world owns and frees the dog.
##
## Conversation gate (npc-m5 T3, D-191; additive: with `gate` null nothing here changes). `gate` is the director's NpcConversationGate
## (scripts/npc/npc_conversation_gate.gd). With one, tick() adds the ctx key "greeting_authorizer" (a Callable that runs
## gate.claim(npc id) at the instant the routine would greet), and the greeting bubble itself is emitted only after gate.confirm(npc id)
## answered true IMMEDIATELY before UI.bubble: a signal callback (the facing change, anything) that opened a conversation or an external hold
## after the claim makes confirm false, so the bubble is dropped, the routine's notice is revoked (routine.revoke_greeting) and the gate's grant is
## revoked (gate.revoke); nothing is consumed. greeting_snapshot() -> {id, near, dist, candidate, busy} is what the gate reads (see its header):
## {} when the NPC is not in a tree, not placed, or has no id. hush(): for a non-speaker (not busy, not controlled) ends a notice that is showing
## (routine.end_notice) and removes its own greeting bubble, ONLY when UI.get_bubble(self) is still the very Control it created for that greeting
## (a newer bubble on the same actor is another instance and is never touched; one that timed out is gone and nothing happens). The speaker is
## never hushed. get_greeting_bubble() is that remembered Control (null when none or freed).
##
## Queries: get_npc_id(), get_def() (a copy), get_waypoints() (a copy), get_avoid() (a copy),
## get_start_index(), get_state() (the routine's NpcRoutine.State), get_routine(), get_mover(),
## get_interactable(), get_body(), get_player_cell(), get_watched(), is_configured(),
## is_placed(), get_grid(), get_last_cell(), get_last_facing(), is_reentry_pending(),
## get_reentry_errors(), static indicator_center(dir).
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
## How far (BFS steps) re-entry looks for a free cell when the last one is taken.
const RELOCATE_MAX_STEPS: int = 8

## Emitted when the talk override is cleared or replaced (play_dialogue stops waiting on it). Internal.
signal talk_override_ended

## When true, _process ticks the routine with the frame delta. Tests turn it off and call tick().
@export var auto_tick: bool = true

## The UI facade for bubbles and the Interactable's talk (null = the `UI` autoload).
var ui: Node = null:
	set(value):
		ui = value
		_apply_ui()

## The routine FSM. Replaced by a fresh one on every successful place_on().
var routine: NpcRoutine = NpcRoutine.new()

## The director's conversation gate (null = no gating, the behavior before npc-m5). Set by NpcDirector.spawn_for.
var gate: RefCounted = null

var _def: Dictionary = {}
var _waypoints: Array[Dictionary] = []
var _avoid: Array[Vector2i] = []
var _start_index: int = 0
var _configured: bool = false
var _watched: GridMover = null
# Encounter control (T7): true between take_control() and release_control().
var _controlled: bool = false
# Talk override (T8): the callable the Interactable's talk runs instead of her dialogue.
var _talk_override: Callable = Callable()
# Notice bubble override: null = the def's text, else the String to use (also "").
var _notice_override: Variant = null
# The companion dog (T3): a plain reference, never owned.
var _companion: Node = null
# The Control UI.bubble made for this actor's last greeting (npc-m5): hush() removes only this instance.
var _greeting_bubble: Control = null
## True from the moment a tick's action list holds a granted greeting until its bubble is shown or dropped: a conversation that starts
## in between (a `facing_changed` listener) hushes by undoing the grant, so the NPC keeps its cooldown and stays armed.
var _greeting_pending: bool = false
# Re-entry (T6): the grid place_on() used, and where the NPC stood when it last left the tree.
var _grid: WorldGrid = null
var _last_cell: Vector2i = NO_CELL
var _last_facing: Vector2i = Vector2i.DOWN
var _reentry_pending: bool = false
var _reentry_errors: PackedStringArray = []


func _ready() -> void:
	var mover: GridMover = get_mover()
	if not mover.facing_changed.is_connected(_update_indicator):
		mover.facing_changed.connect(_update_indicator)
	_update_indicator(mover.facing)
	_apply_ui()


func _enter_tree() -> void:
	if _grid == null or _reenter_now():
		return
	if not _reentry_pending:
		_reentry_pending = true
		_reenter.call_deferred()


func _exit_tree() -> void:
	clear_talk_override()
	if _grid != null:
		var mover: GridMover = get_mover()
		_last_cell = mover.cell
		_last_facing = mover.facing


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
	# npc-m2 T9: the NPC's own pace; a missing, non-number or non-positive/non-finite value -> default.
	var pace: Variant = def.get("step_time_s", NpcDB.DEFAULT_STEP_TIME_S)
	get_mover().step_time = float(pace) if (pace is float or pace is int) and is_finite(float(pace)) and float(pace) > 0.0 else NpcDB.DEFAULT_STEP_TIME_S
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
			_start_index, get_notice_bubble()):
		return false  # NpcRoutine.setup push_errored
	if not get_mover().setup(grid, cell, facing):
		return false  # GridMover.setup warned
	routine = fresh
	_grid = grid
	_last_cell = cell
	_last_facing = facing
	return true


## The notice bubble text in force: the override when one is set, else the def's.
func get_notice_bubble() -> String:
	if _notice_override != null:
		return str(_notice_override)
	return str(_def.get("notice_bubble", ""))


## Replaces the notice bubble for this actor (see the header). "" = noticing without a bubble.
func set_notice_bubble(text: String) -> void:
	_notice_override = text
	routine.set_notice_bubble(text)


## Records the companion dog NpcCompanion.spawn made (see the header).
func set_companion(dog: Node) -> void:
	_companion = dog


## The companion dog, or null when there is none, he was freed, or he is queued for deletion.
func get_companion() -> Node:
	if _companion != null and is_instance_valid(_companion) and not _companion.is_queued_for_deletion():
		return _companion
	return null


## The nearest cell to `from` that `actor` may stand on (see the header).
static func nearest_free_cell(grid: WorldGrid, from: Vector2i, avoid: Array[Vector2i] = [],
		actor: Object = null, max_steps: int = RELOCATE_MAX_STEPS) -> Vector2i:
	if grid == null or not grid.in_bounds(from):
		return NO_CELL
	if not grid.is_blocked(from, actor):
		return from
	var depth: Dictionary = {from: 0}
	var queue: Array[Vector2i] = [from]
	var head: int = 0
	while head < queue.size():
		var cell: Vector2i = queue[head]
		head += 1
		if int(depth[cell]) >= max_steps:
			continue
		for next: Vector2i in WorldGrid.neighbors4(cell):
			if depth.has(next) or not grid.in_bounds(next) or grid.is_solid(next):
				continue
			depth[next] = int(depth[cell]) + 1
			if not grid.is_blocked(next, actor) and not next in avoid:
				return next
			queue.append(next)
	return NO_CELL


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
		"interacting": _controlled or get_interactable().is_busy(),
	}
	if gate != null:
		ctx[NpcRoutine.KEY_AUTHORIZER] = Callable(self, "_claim_greeting")
	if _controlled:
		routine.tick(dt, ctx)  # timers only: every action is discarded (T7)
		return
	var actions: Array[Dictionary] = routine.tick(dt, ctx)
	for action: Dictionary in actions:
		if action.has("bubble"):
			_greeting_pending = gate != null
	for action: Dictionary in actions:
		if action.has("step"):
			routine.step_result(mover.try_step(action["step"]))
		elif action.has("face"):
			_turn(action["face"])
		elif action.has("bubble"):
			_show_greeting(str(action["bubble"]))
	_greeting_pending = false


## The routine's authorizer: the gate's synchronous claim for this NPC. An unusable gate or NPC is a HOLD, never a grant.
func _claim_greeting() -> int:
	var npc_id: String = get_npc_id()
	if gate == null or npc_id.is_empty():
		return NpcRoutine.Greet.HOLD
	return int(gate.call("claim", npc_id))


## Shows the greeting bubble the routine asked for. With a gate, only after a live confirm made right now (see the header).
func _show_greeting(text: String) -> void:
	_greeting_pending = false
	if gate != null:
		var npc_id: String = get_npc_id()
		if not bool(gate.call("confirm", npc_id)):
			routine.revoke_greeting()
			gate.call("revoke", npc_id)
			return
	var ui_node: Node = _ui()
	ui_node.call("bubble", self, text)
	_greeting_bubble = ui_node.call("get_bubble", self) as Control if ui_node.has_method("get_bubble") else null


## The snapshot the gate reads (see the header).
func greeting_snapshot() -> Dictionary:
	var npc_id: String = get_npc_id()
	var mover: GridMover = get_mover()
	if npc_id.is_empty() or not is_inside_tree() or mover.get_grid() == null or routine.get_waypoint_count() == 0:
		return {}
	var player: Vector2i = get_player_cell()
	var cell: Vector2i = mover.cell
	var busy: bool = _controlled or get_interactable().is_busy()
	var dist: int = WorldGrid.manhattan(cell, player) if player != NO_CELL else 1000000
	return {
		"id": npc_id,
		"near": routine.is_player_near(cell, player),
		"dist": dist,
		"candidate": not busy and not mover.is_moving() and routine.wants_greeting(cell, player),
		"busy": busy,
	}


## Ends a showing notice and removes this actor's own greeting bubble (see the header). Never for the speaker.
func hush() -> void:
	if _controlled or get_interactable().is_busy():
		return
	if _greeting_pending:
		# The grant exists but its bubble does not yet (a conversation began inside this tick): undo the grant instead of
		# ending a notice that never showed, so the cooldown and the armed greeting are kept.
		routine.revoke_greeting()
		var gate_node: Object = gate
		if gate_node != null:
			gate_node.call("revoke", get_npc_id())
		return
	routine.end_notice()
	var mine: Control = get_greeting_bubble()
	_greeting_bubble = null
	if mine == null:
		return
	var ui_node: Node = _ui()
	if ui_node.has_method("get_bubble") and ui_node.call("get_bubble", self) == mine:
		remove_child(mine)
		mine.queue_free()


## The Control UI.bubble made for this actor's last greeting, or null (none, freed or queued for deletion).
func get_greeting_bubble() -> Control:
	if _greeting_bubble != null and is_instance_valid(_greeting_bubble) and not _greeting_bubble.is_queued_for_deletion():
		return _greeting_bubble
	return null


# --- Encounter control (T7) ---------------------------------------------------------------------

## Takes control of the NPC (see the header). False when not placed or not configured.
func take_control() -> bool:
	if _controlled:
		return true
	if not _configured:
		push_warning("NpcActor.take_control: configure() first")
		return false
	if get_mover().get_grid() == null:
		push_warning("NpcActor.take_control: npc '%s' is not placed" % [get_npc_id()])
		return false
	_controlled = true
	return true


## Gives the route back (see the header). Does nothing when not controlled.
func release_control() -> void:
	if not _controlled:
		return
	_controlled = false
	if routine.has_method("start_cooldown"):
		routine.call("start_cooldown")


func is_controlled() -> bool:
	return _controlled


# --- Talk override (T8) -------------------------------------------------------------------------

## Makes `c` run instead of her dialogue when the player talks to her (see the header).
func set_talk_override(c: Callable) -> void:
	_talk_override = c
	_apply_ui()
	talk_override_ended.emit()  # a talk still waiting on the old override stops waiting


## Removes the talk override and restores the normal wiring. Does nothing without one. A talk that
## is still waiting on the override returns (play_dialogue), so her Interactable is free again.
func clear_talk_override() -> void:
	var was_set: bool = not _talk_override.is_null()
	_talk_override = Callable()
	if was_set:
		_apply_ui()
		talk_override_ended.emit()


func has_talk_override() -> bool:
	return _talk_override.is_valid()


## What the Interactable calls on its ui while an override is set (see the header). A coroutine.
func play_dialogue(dialogue_id: String, speaker: String, lines: PackedStringArray,
		fallback_id: String = "", source: Node = null) -> void:
	if has_talk_override():
		# The Interactable stays busy until this returns, so it must return even when the override's
		# owner is freed or the override is cleared or replaced mid-talk (a coroutine whose object was
		# freed never resumes): that left her unable to talk after an F8 during a conversation.
		var current: Callable = _talk_override
		var run_state: Dictionary = {"done": false}
		var run := func() -> void:
			await current.call()
			run_state["done"] = true
			talk_override_ended.emit()
		run.call()
		while not run_state["done"] and has_talk_override() and _talk_override == current:
			await talk_override_ended
		return
	await _ui().call("play_dialogue", dialogue_id, speaker, lines, fallback_id, source)


## One controlled step (see the header). True when a step started.
func control_step(dir: Vector2i) -> bool:
	if not _controlled or not GridMover.is_direction(dir):
		return false
	var mover: GridMover = get_mover()
	if mover.get_grid() == null or mover.is_moving():
		return false
	return mover.try_step(dir)


## A controlled turn in place (see the header).
func control_face(dir: Vector2i) -> void:
	if _controlled:
		_turn(dir)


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


## The grid place_on() last put the NPC on (kept while it is off the tree), or null.
func get_grid() -> WorldGrid:
	return _grid


## Where the NPC stood when it was placed or last left the tree (NO_CELL before place_on()).
func get_last_cell() -> Vector2i:
	return _last_cell


func get_last_facing() -> Vector2i:
	return _last_facing


## True between entering the tree again and the deferred re-registration (only on the deferred
## path: the last cell was taken; see the header).
func is_reentry_pending() -> bool:
	return _reentry_pending


## Re-entries that found no free cell (also push_error'ed). A copy.
func get_reentry_errors() -> PackedStringArray:
	return _reentry_errors.duplicate()


## Where the facing indicator's center goes for `dir`.
static func indicator_center(dir: Vector2i) -> Vector2:
	return BODY_CENTER + Vector2(dir) * INDICATOR_OFFSET


# --- Internals ---------------------------------------------------------------------------------

## True when re-entry should re-register: placed before, the mover off the grid, and in the
## world whose grid it was placed on (see the header).
func _should_reenter() -> bool:
	if not is_inside_tree() or _grid == null or get_mover().get_grid() != null:
		return false
	var world: Node = Interactable.world_of(self)
	return world != null and world.call("get_grid") == _grid


## The synchronous re-registration in _enter_tree: only when the last cell is free. Returns true
## when the NPC is back on the grid.
func _reenter_now() -> bool:
	if not _should_reenter() or _grid.is_blocked(_last_cell, self):
		return false
	return get_mover().setup(_grid, _last_cell, _last_facing)


## The deferred re-registration after re-entering the tree with the last cell taken (see the
## header).
func _reenter() -> void:
	_reentry_pending = false
	if not _should_reenter():
		return
	var mover: GridMover = get_mover()
	var cell: Vector2i = nearest_free_cell(_grid, _last_cell, _avoid, self)
	if cell == NO_CELL or not mover.setup(_grid, cell, _last_facing):
		var message: String = "NpcActor: npc '%s' re-entered the tree but no cell within %d steps of %s is free; it stays off the grid" % [
				get_npc_id(), RELOCATE_MAX_STEPS, _last_cell]
		_reentry_errors.append(message)
		push_error(message)
		return
	_last_cell = cell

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
		it.set("ui", self if has_talk_override() else ui)


func _update_indicator(dir: Vector2i) -> void:
	var indicator: Control = get_node("FacingIndicator") as Control
	indicator.position = indicator_center(dir) - indicator.size * 0.5

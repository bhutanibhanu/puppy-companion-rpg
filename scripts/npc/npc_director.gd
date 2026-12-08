## The NPC spawner (npc-m1 T7; design.md §5, owner clarification 3; progress.md T7 and owner
## clarifications on plan approval item 4). A thin Node: on its router's scene swap it spawns
## every NPC whose def `scene` is the new scene id into the new world's `Actors`, on the first
## free valid cell of its route, watching the player. Not an autoload (D-004): T8 has Main
## install it. Reference it as `const NpcDirector := preload("res://scripts/npc/npc_director.gd")`
## (D-017).
##
## Injection (set before the first swap):
##   router  the SceneRouter whose swaps it follows (null = the `SceneRouter` autoload).
##           get_router() returns the one in use.
##   ui      the UI facade handed to every spawned NPC (npc.ui; null = the NPC falls back to the
##           `UI` autoload).
##   db      an NpcDB (scripts/npc/npc_db.gd). null = NpcDB.load_default(), loaded lazily on
##           first use; get_db() returns the one in use. Whenever a db is set (injected, or the
##           lazy default load), each of its load errors (NpcDB.get_errors()) is appended to this
##           director's get_errors() as "NpcDirector: NpcDB: <its error>", once per NpcDB
##           instance (setting the same one again adds nothing). They are not push_error'ed
##           again: NpcDB already did.
##
## Memory wiring (npc-m3, D-112): _ready adds an NpcMemoryWiring child (scripts/npc/npc_memory_wiring.gd) that registers
## the `npc` rules, fills the dialogue director's DB, records `met`, syncs the encounter to Emma's memory and sets her
## "Hi again!" bubble. It is safe when this director is standalone or injected (see that header).
##
## Signals: _enter_tree connects Events.scene_changed, _exit_tree disconnects it.
## _on_scene_changed(scene_id): acts only while get_router().is_transitioning() (SceneRouter emits
##   scene_changed during its own transition, after placing the player and before the fade-in),
##   so another router's swap (a fresh test router, or the autoload while a test router runs) is
##   ignored. It then calls spawn_for(scene_id, get_router().get_world()). A failed transition
##   emits nothing, so a rollback spawns nothing: the old world's NPCs re-register themselves
##   (NpcActor re-entry, T6, D-038).
##
## spawn_for(scene_id, world) -> Array: the NPCs spawned by THIS call (possibly empty). For each
## def in db.list_for_scene(scene_id), in id order:
##  1. Duplicate guard: if `world`'s Actors already has a live (valid, not queued for deletion)
##     NpcActor child with that npc id, it is skipped silently. The Actors children are scanned,
##     not this director's bookkeeping, so a repeated scene_changed, a second spawn_for or a
##     second director on the same world never makes a second instance.
##  2. NpcDB.resolve_route(def, world); not ok -> error, skipped.
##  3. avoid = NpcActor.reserved_cells(world) (the door:* / spawn:* cells).
##     Reachability check (a warning, not a skip): for each consecutive pair of resolved
##     waypoints, including the wrap from the last to the first, GridPath.find_path(grid, a, b,
##     avoid) on static solidity only (actors ignored). Pairs on the same cell are skipped. If any
##     pair has no path, ONE error names the NPC and every such pair (their resolved-route indexes,
##     markers and cells). The NPC is still spawned: the routine skips an unreachable waypoint at
##     runtime (STUCK, then skip). It catches a world map whose waypoint:* markers aren't
##     4-connected (the marker contract requires they are).
##  4. Spawn cell: the first resolved waypoint, in route order, whose cell is not blocked on the
##     world's grid (solid or occupied: the player is already placed when scene_changed fires, so
##     its cell counts) and not in `avoid` (resolve_route already drops those; checked again).
##     start_index = that waypoint's index in the resolved route. None free -> error, skipped
##     (nothing spawned for that NPC).
##  5. Instance res://scenes/actors/npc/npc.tscn, configure(def, waypoints, avoid, start_index),
##     set its ui, add it to the world's Actors, place_on(grid, cell, facing). Facing = the
##     waypoint's "face" (up/down/left/right) when set, else DOWN. place_on fails -> the instance
##     is freed (the one case the director frees an NPC), error, skipped.
##  5b. After step 6, a def with a `companion` (npc-m3, S6) gets him: NpcCompanion.spawn puts the NPC-mode dog beside her as
##     her bound follower (one per world) and tells her actor (NpcActor.get_companion()). A failed companion
##     spawn is one error here and she stays spawned without him.
##  6. watch(the player's GridMover) when `world` is the router's current world (its player
##     exists then; get_player() is never called otherwise, so no player is created). Otherwise
##     the NPC watches nothing.
## A world that is null or has no get_grid() / get_markers() / `Actors` is one error, nothing
## spawned. Every spawned NPC is remembered for get_npcs().
##
## Lifetime: NPCs live under the world and are freed with it on the next swap (freeing vacates
## their grid cells, D-020). Re-entering a scene spawns them again at their route start
## (spec 03 §6 off-screen repositioning; no routine memory across scenes in M1, A-017). The
## director never frees an NPC except after a failed place_on.
##
## Conversation gate (npc-m5 T3, D-191; published in docs/lanes/npc.md): the director owns one NpcConversationGate
## (get_conversation_gate()), created with itself, reading this director's `ui` (set whenever `ui` is set) and its live NPCs. Every spawned NPC gets it
## (`npc.gate`). _process ticks it once per frame (it never grants anything; NPCs claim at their own greeting instant). It is refreshed
## synchronously on Events.dialogue_started and Events.input_lock_changed(true) (the edge hushes every non-speaker's showing greeting bubble through
## NpcActor.hush), and reset() on every one of this router's scene swaps (a new world starts with no holds, no spent approaches, no grace), when its parent
## (Main) emits `returned_to_title` (a fresh session never inherits a hold, a spent approach or grace), and when the director leaves the tree. The director frees nothing because of the gate, and disconnects every connection it made on exit.
##
## Queries:
##   get_npcs() -> Array        the live NPCs this director spawned (freed or queued-for-deletion
##                              ones dropped), in spawn order.
##   get_npc(id) -> Node        the most recently spawned live one with that id, or null.
##   get_errors() -> PackedStringArray  every spawn problem, in order (also push_error'ed as
##                              "NpcDirector: npc '<id>' in scene '<scene>': <problem>"), plus
##                              the forwarded NpcDB load errors (see `db`; not pushed again).
## Deterministic: no RNG; the def order (id), the route order and the grid decide everything.
extends Node

const NpcDB := preload("res://scripts/npc/npc_db.gd")
const NpcActor := preload("res://scripts/npc/npc_actor.gd")
const GridPath := preload("res://scripts/npc/grid_path.gd")
const NpcCompanion := preload("res://scripts/npc/npc_companion.gd")
const NpcMemoryWiring := preload("res://scripts/npc/npc_memory_wiring.gd")
const NpcConversationGate := preload("res://scripts/npc/npc_conversation_gate.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

const NPC_SCENE_PATH: String = "res://scenes/actors/npc/npc.tscn"
const FACINGS: Dictionary[String, Vector2i] = {
	"up": Vector2i.UP, "down": Vector2i.DOWN, "left": Vector2i.LEFT, "right": Vector2i.RIGHT,
}

## The SceneRouter to follow (null = the `SceneRouter` autoload).
var router: Node = null
## The UI facade for every spawned NPC (null = each NPC uses the `UI` autoload). The conversation gate reads the same one.
var ui: Node = null:
	set(value):
		ui = value
		_gate.set_ui(value)
## The NPC data (null = NpcDB.load_default() on first use). Setting it forwards the new db's
## load errors into get_errors(), once per NpcDB instance.
var db: NpcDB = null:
	set(value):
		db = value
		_forward_db_errors(value)

var _gate: NpcConversationGate = NpcConversationGate.new()
var _npcs: Array = []  # every NPC spawned (pruned of freed ones by get_npcs())
var _errors: PackedStringArray = []
var _forwarded_dbs: Dictionary[int, bool] = {}  # instance ids of the NpcDBs already forwarded


func _init() -> void:
	_gate.setup(null, Callable(self, "get_npcs"))
	_gate.conversation_began.connect(_hush_all)


func _process(delta: float) -> void:
	_gate.tick(delta)


## The conversation gate (see the header). Never null.
func get_conversation_gate() -> NpcConversationGate:
	return _gate


func _ready() -> void:
	var host: Node = get_parent()
	if host != null and host.has_signal("returned_to_title") and not host.is_connected("returned_to_title", _on_returned_to_title):
		host.connect("returned_to_title", _on_returned_to_title)
	NpcMemoryWiring.attach(self)  # npc-m3: the dialogue DB, `met`, the encounter's memory record, "Hi again!"


func _enter_tree() -> void:
	if not Events.scene_changed.is_connected(_on_scene_changed):
		Events.scene_changed.connect(_on_scene_changed)
	if not Events.dialogue_started.is_connected(_on_dialogue_started):
		Events.dialogue_started.connect(_on_dialogue_started)
	if not Events.input_lock_changed.is_connected(_on_input_lock_changed):
		Events.input_lock_changed.connect(_on_input_lock_changed)


func _exit_tree() -> void:
	if Events.scene_changed.is_connected(_on_scene_changed):
		Events.scene_changed.disconnect(_on_scene_changed)
	if Events.dialogue_started.is_connected(_on_dialogue_started):
		Events.dialogue_started.disconnect(_on_dialogue_started)
	if Events.input_lock_changed.is_connected(_on_input_lock_changed):
		Events.input_lock_changed.disconnect(_on_input_lock_changed)
	var host: Node = get_parent()
	if host != null and host.has_signal("returned_to_title") and host.is_connected("returned_to_title", _on_returned_to_title):
		host.disconnect("returned_to_title", _on_returned_to_title)
	_gate.reset()


## The router in use: the injected one, else the `SceneRouter` autoload.
func get_router() -> Node:
	return router if router != null and is_instance_valid(router) else SceneRouter


## The NpcDB in use, loading the default data on first call when none was injected.
func get_db() -> NpcDB:
	if db == null:
		db = NpcDB.load_default()
	return db


func _on_scene_changed(scene_id: String) -> void:
	var r: Node = get_router()
	if not r.call("is_transitioning"):
		return  # another router's swap
	_gate.reset()  # a new world: no stale holds, spent approaches or grace
	spawn_for(scene_id, r.call("get_world"))


func _on_returned_to_title() -> void:
	_gate.reset()


func _on_dialogue_started(_dialogue_id: String) -> void:
	_gate.refresh()


func _on_input_lock_changed(locked: bool) -> void:
	if locked:
		_gate.refresh()


## A conversation began: every non-speaker's showing greeting is hushed (NpcActor.hush; the speaker is never touched).
func _hush_all() -> void:
	for npc: Variant in get_npcs():
		npc.call("hush")


## Spawns the NPCs of `scene_id` into `world` (see the header). Returns the ones spawned now.
func spawn_for(scene_id: String, world: Node) -> Array:
	var spawned: Array = []
	if world == null or not is_instance_valid(world) or not world.has_method("get_grid") \
			or not world.has_method("get_markers") or world.get_node_or_null("Actors") == null:
		_error("", scene_id, "no world with get_grid(), get_markers() and an Actors node; nothing spawned")
		return spawned
	var actors: Node = world.get_node("Actors")
	var grid: WorldGrid = world.call("get_grid")
	var watched: Node = _player_mover_for(world)
	for def: Dictionary in get_db().list_for_scene(scene_id):
		var npc_id: String = str(def.get("id", ""))
		if _has_live_npc(actors, npc_id):
			continue  # one live instance per id per world
		var route: Dictionary = NpcDB.resolve_route(def, world)
		if not route["ok"]:
			_error(npc_id, scene_id, "route not usable (%s); not spawned" % "; ".join(route["errors"]))
			continue
		var waypoints: Array[Dictionary] = route["waypoints"]
		var avoid: Array[Vector2i] = NpcActor.reserved_cells(world)
		var unreachable: PackedStringArray = _unreachable_pairs(waypoints, grid, avoid)
		if not unreachable.is_empty():
			_error(npc_id, scene_id, ("route has unreachable legs on the static grid (%s); spawned"
					+ " anyway, the routine skips unreachable waypoints") % "; ".join(unreachable))
		var start_index: int = _first_free_waypoint(waypoints, grid, avoid)
		if start_index < 0:
			_error(npc_id, scene_id, "no route cell is free (all blocked, occupied or reserved); not spawned")
			continue
		var wp: Dictionary = waypoints[start_index]
		var cell: Vector2i = wp["cell"]
		var facing: Vector2i = FACINGS.get(str(wp.get("face", "")), Vector2i.DOWN)
		var npc: NpcActor = (load(NPC_SCENE_PATH) as PackedScene).instantiate() as NpcActor
		npc.configure(def, waypoints, avoid, start_index)
		npc.ui = ui
		npc.gate = _gate
		actors.add_child(npc)
		if not npc.place_on(grid, cell, facing):
			actors.remove_child(npc)
			npc.free()
			_error(npc_id, scene_id, "place_on failed at cell %s; not spawned" % [cell])
			continue
		if watched != null:
			npc.watch(watched)
		var companion: Variant = def.get("companion")
		if companion is Dictionary and not (companion as Dictionary).is_empty():
			# S6: her dog, beside her, bound as her follower. A failure leaves her spawned without him.
			if NpcCompanion.spawn(world, npc, companion) == null:
				_error(npc_id, scene_id, "companion '%s' could not be spawned (see the log); spawned without him"
						% str((companion as Dictionary).get("name", "?")))
		_npcs.append(npc)
		spawned.append(npc)
	return spawned


## The live NPCs this director spawned, in spawn order.
func get_npcs() -> Array:
	var live: Array = []
	for npc: Variant in _npcs:
		if is_instance_valid(npc) and not (npc as Node).is_queued_for_deletion():
			live.append(npc)
	_npcs = live
	return live.duplicate()


## The most recently spawned live NPC with `npc_id`, or null.
func get_npc(npc_id: String) -> Node:
	var live: Array = get_npcs()
	for i: int in range(live.size() - 1, -1, -1):
		if live[i].call("get_npc_id") == npc_id:
			return live[i]
	return null


## Every spawn problem and forwarded NpcDB load error so far, in order.
func get_errors() -> PackedStringArray:
	return _errors.duplicate()


# --- Internals ---------------------------------------------------------------------------------

## True if `actors` has a live NpcActor child whose npc id is `npc_id`.
static func _has_live_npc(actors: Node, npc_id: String) -> bool:
	for child: Node in actors.get_children():
		if child.get_script() == NpcActor and not child.is_queued_for_deletion() \
				and child.call("get_npc_id") == npc_id:
			return true
	return false


## Each consecutive waypoint pair (with the wrap from last to first) that has no static path
## (GridPath.find_path with `avoid`), as "waypoint i <marker> <cell> -> waypoint j ...". Pairs
## on the same cell are skipped. Ignores actors.
static func _unreachable_pairs(waypoints: Array[Dictionary], grid: WorldGrid,
		avoid: Array[Vector2i]) -> PackedStringArray:
	var out: PackedStringArray = []
	var n: int = waypoints.size()
	if n < 2:
		return out
	for i: int in n:
		var j: int = (i + 1) % n
		var a: Vector2i = waypoints[i]["cell"]
		var b: Vector2i = waypoints[j]["cell"]
		if a == b or not GridPath.find_path(grid, a, b, avoid).is_empty():
			continue
		out.append("waypoint %s -> waypoint %s" % [_waypoint_str(waypoints, i), _waypoint_str(waypoints, j)])
	return out


## "<index> '<marker>' (x, y)", or "<index> (x, y)" for a waypoint without a marker.
static func _waypoint_str(waypoints: Array[Dictionary], index: int) -> String:
	var wp: Dictionary = waypoints[index]
	var cell: Vector2i = wp["cell"]
	var marker: String = str(wp.get("marker", ""))
	if marker.is_empty():
		return "%d (%d, %d)" % [index, cell.x, cell.y]
	return "%d '%s' (%d, %d)" % [index, marker, cell.x, cell.y]


## Appends `source`'s load errors to get_errors() once per NpcDB instance, without push_error
## (NpcDB already pushed them).
func _forward_db_errors(source: NpcDB) -> void:
	if source == null or _forwarded_dbs.has(source.get_instance_id()):
		return
	_forwarded_dbs[source.get_instance_id()] = true
	for message: String in source.get_errors():
		_errors.append("NpcDirector: NpcDB: %s" % message)


## The index of the first waypoint whose cell is free and not reserved, or -1.
static func _first_free_waypoint(waypoints: Array[Dictionary], grid: WorldGrid,
		avoid: Array[Vector2i]) -> int:
	for i: int in waypoints.size():
		var cell: Vector2i = waypoints[i]["cell"]
		if not grid.is_blocked(cell) and not cell in avoid:
			return i
	return -1


## The player's GridMover when `world` is the router's current world, else null.
func _player_mover_for(world: Node) -> Node:
	var r: Node = get_router()
	if r == null or r.call("get_world") != world:
		return null
	var player: Node = r.call("get_player")
	if player == null or not player.has_method("get_mover"):
		return null
	return player.call("get_mover")


func _error(npc_id: String, scene_id: String, problem: String) -> void:
	var who: String = "npc '%s' in scene '%s'" % [npc_id, scene_id] if not npc_id.is_empty() \
			else "scene '%s'" % scene_id
	var message: String = "NpcDirector: %s: %s" % [who, problem]
	_errors.append(message)
	push_error(message)

## SceneRouter autoload: world scene transitions, spawn points, doors and the world camera
## (foundation T9, DECISIONS D-023). One of the four autoloads (D-004).
##
## Registry: data/scenes.json maps scene_id -> {path, spawns: {spawn_id: {facing}}, doors: [...]}.
## Spawn cells come from the world's map markers `spawn:<spawn_id>`; the registry only adds the
## arrival facing. Loaded lazily on first use (or explicitly with load_registry()) and validated:
## scene paths exist, every spawn has its marker in the scene's map, facings are up/down/left/
## right, every door marker exists, every door target scene and spawn is registered, triggers are
## known. A field of the wrong JSON type (a number, bool, null or array where a string belongs)
## is reported as such and treated as empty, never thrown on, and every scene is still validated.
## Each problem is push_error'ed and kept in get_errors(). Invalid entries stay in the
## registry, and go_to() re-checks what it needs, so a bad entry fails at use, never half-swaps.
##
## go_to(scene_id, spawn_id) (a coroutine returning bool):
##  1. Validates FIRST: registered scene, registered spawn, scene loads with a world_map root and
##     an `Actors` node, the spawn marker resolves, and the spawn cell is inside the new world's
##     grid and not solid. The new world is instantiated (not in the tree) to resolve and check
##     the spawn; its grid is built on first use, so no tree is needed. Any failure: push_error +
##     get_errors(), the new world is freed, returns false, nothing changes (no fade, no lock:
##     current world, player, persistent actors and input locks as they were). Re-entry while a
##     transition runs: warning, returns false.
##  2. push_input_lock("scene_transition") and fade the overlay to black over `fade_time`.
##     First call (no current world): no fade-out, the overlay snaps to black.
##  3. Swap: save the player and persistent actors' cells and facings, then detach the old world
##     without freeing it. Their GridMovers release the old grid (D-021). Add the new world,
##     its doors and the player, and call `setup(new_grid, spawn_cell, facing)`. On success the
##     persistent actors join the new `Actors` (unplaced), the camera snaps to the new map,
##     and the old world is freed.
##  4. Events.scene_changed(scene_id) — after the player is placed and BEFORE the fade-in, so
##     listeners (T10's puppy) can place themselves while the screen is still black.
##  5. Fade in, pop the lock, return true.
##  If `setup` fails after the new world enters the tree, the new world is freed and the old
##  world is reattached. The player and persistent actors regain their old grid cells/facings,
##  doors reconnect and the camera follows the player with its old limits. The scene id stays
##  unchanged; scene_changed is not emitted. The overlay clears, the lock is popped and
##  go_to returns false with is_transitioning() false. On a first-call failure no world remains.
##  Only the player and the persistent actors are re-placed here. NPCs (scripts/npc/npc_actor.gd)
##  re-register on the old grid themselves when the old world re-enters the tree, before go_to
##  returns (D-038, OQ-D13 resolved). Any other GridMover under the old world is released on
##  detach and comes back off the grid.
##
## reset_session(while_black) (day-flow T15, additive): returns the router to its never-used state for a
## new game (frees the world, keeps the player and persistent actors, resets the camera, runs `while_black`
## while black). See its doc comment.
##
## Ownership:
##  - World parent: set_world_parent(node) (T12's main scene calls it). If none is set when the
##    first world loads, the router creates a `World` Node2D child of itself and uses that.
##  - Player: ONE persistent instance of scenes/actors/player/player.tscn, created on first use
##    (get_player()), or injected with set_player() (tests). It moves between worlds and is never
##    freed by a swap. Before its first swap it isn't in the tree; the router frees it if the
##    router is deleted first.
##  - Persistent actors (foundation T10, D-024): nodes registered with add_persistent_actor()
##    (the player's puppy) travel with the player. On every swap the router takes each one out
##    of wherever it is (its GridMover releases the old grid) BEFORE the old world is freed, and
##    adds it to the new world's `Actors` right after the player, in registration order. It does
##    NOT place them: each one places itself on Events.scene_changed (the player is already
##    placed then). The router never frees them; their owner does (remove_persistent_actor()
##    first, or free them while they sit in a world).
##  - Camera: one FollowCamera (scripts/core/follow_camera.gd), a child of the player (it follows
##    by being its child; see that script for why), retargeted to the map on every swap.
##  - Fade: a CanvasLayer (layer FADE_LAYER) + full-rect black ColorRect under the router, so it
##    survives swaps. mouse_filter ignore. Created on first go_to.
##  - Framing (art-pass-1 T19, the PD-1 trial; docs/lanes/art.md): a scene entry may carry two optional keys.
##    `zoom` (an integer 1 to 3, default 1) is the camera zoom while that scene is current; `frame` ({"margin":
##    [left, top, right, bottom] px, "backdrop": an image path, "room_origin": [x, y] px}) grows the camera rect
##    by the margins and hangs the backdrop image behind the world (positioned so `room_origin` of the image
##    sits on the world's origin). Neither changes a door, spawn, marker, cell or collision. A bad value is
##    recorded in get_errors() and ignored (the scene then behaves as if the key were absent).
## Idle at boot: no registry, world, player, camera or overlay exists until first used.
## Doors are scripts/world/door.gd nodes under the world; each holds a reference to this router
## (not the global), so a fresh router instance in tests drives its own doors.
## Scripts use the autoload `SceneRouter`; tests may `preload(...).new()` a fresh instance.
extends Node

const AsciiMap := preload("res://scripts/world/ascii_map.gd")
const Door := preload("res://scripts/world/door.gd")
const FollowCamera := preload("res://scripts/core/follow_camera.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

const DEFAULT_REGISTRY_PATH: String = "res://data/scenes.json"
const PLAYER_SCENE_PATH: String = "res://scenes/actors/player/player.tscn"
const LOCK_REASON: String = "scene_transition"
const SPAWN_PREFIX: String = "spawn:"
const FACINGS: Dictionary[String, Vector2i] = {
	"up": Vector2i.UP, "down": Vector2i.DOWN, "left": Vector2i.LEFT, "right": Vector2i.RIGHT,
}
## Above the dialogue UI and debug overlay.
const FADE_LAYER: int = 100
## Allowed per-scene camera zoom (integers only, as CameraFraming.is_valid_zoom).
const ZOOM_MIN: int = 1
const ZOOM_MAX: int = 3
## Largest frame margin in pixels, and the name of the backdrop sprite under a world.
const FRAME_MAX_MARGIN: int = 64
const BACKDROP_NAME: String = "FrameBackdrop"

## Seconds for each of the fade-out and the fade-in. Tests use a tiny value.
var fade_time: float = 0.25

var _registry: Dictionary = {}  # scene_id -> {path, spawns: {id: {facing}}, doors: [...]}
var _registry_loaded: bool = false
var _errors: PackedStringArray = []
var _world_parent: Node = null
var _world: Node = null
var _scene_id: String = ""
var _player: Node2D = null
var _camera: FollowCamera = null
var _fade_layer: CanvasLayer = null
var _fade_rect: ColorRect = null
var _transitioning: bool = false
var _persistent: Array[Node] = []  # see add_persistent_actor()


func _notification(what: int) -> void:
	# The player (and its camera) only belongs to the tree once a world holds it.
	if what == NOTIFICATION_PREDELETE and is_instance_valid(_player) and not _player.is_inside_tree():
		_player.free()


# --- Registry ---

## Loads and validates the registry at `path`, replacing any loaded one. Returns true when it
## has no problems. Problems are push_error'ed and recorded in get_errors().
func load_registry(path: String = DEFAULT_REGISTRY_PATH) -> bool:
	_registry = {}
	_registry_loaded = true
	var before: int = _errors.size()
	if not FileAccess.file_exists(path):
		_error("registry %s: file not found" % path)
		return false
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		_error("registry %s: invalid JSON at line %d: %s" % [path, json.get_error_line(), json.get_error_message()])
		return false
	var scenes: Variant = json.data.get("scenes") if json.data is Dictionary else null
	if not scenes is Dictionary:
		_error("registry %s: missing \"scenes\" object" % path)
		return false
	for scene_id: Variant in scenes:
		if not scene_id is String or (scene_id as String).begins_with("_"):
			continue
		var entry: Variant = scenes[scene_id]
		if not entry is Dictionary:
			_error("registry %s: scene \"%s\" is not an object" % [path, scene_id])
			continue
		_registry[scene_id] = _normalize_entry(path, scene_id, entry)
	for scene_id: String in _registry:
		_validate_scene(path, scene_id)
	return _errors.size() == before


## Every problem recorded so far (registry validation and failed go_to calls), in order.
func get_errors() -> PackedStringArray:
	return _errors.duplicate()


func get_scene_ids() -> PackedStringArray:
	_ensure_registry()
	return PackedStringArray(_registry.keys())


func has_scene(scene_id: String) -> bool:
	_ensure_registry()
	return _registry.has(scene_id)


## The scene file for `scene_id`, or "" if it isn't registered.
func get_scene_path(scene_id: String) -> String:
	_ensure_registry()
	return _registry[scene_id]["path"] if _registry.has(scene_id) else ""


func get_spawn_ids(scene_id: String) -> PackedStringArray:
	_ensure_registry()
	return PackedStringArray(_registry[scene_id]["spawns"].keys()) if _registry.has(scene_id) else PackedStringArray()


func has_spawn(scene_id: String, spawn_id: String) -> bool:
	_ensure_registry()
	return _registry.has(scene_id) and _registry[scene_id]["spawns"].has(spawn_id)


## The camera zoom of `scene_id` (an int 1 to 3; 1 for an unknown scene or an unset or rejected `zoom`).
func get_scene_zoom(scene_id: String) -> int:
	_ensure_registry()
	return int(_registry[scene_id]["zoom"]) if _registry.has(scene_id) else 1


## The valid `frame` of `scene_id` as {margin, backdrop, room_origin} (see _normalize_frame), or {}.
func get_scene_frame(scene_id: String) -> Dictionary:
	_ensure_registry()
	return (_registry[scene_id]["frame"] as Dictionary).duplicate(true) if _registry.has(scene_id) else {}


## The arrival facing for a spawn (Vector2i.ZERO if unknown or invalid).
func get_spawn_facing(scene_id: String, spawn_id: String) -> Vector2i:
	if not has_spawn(scene_id, spawn_id):
		return Vector2i.ZERO
	return FACINGS.get(_registry[scene_id]["spawns"][spawn_id]["facing"], Vector2i.ZERO)


## The door entries of a scene ({marker, to_scene, to_spawn, trigger}), copied.
func get_doors(scene_id: String) -> Array[Dictionary]:
	_ensure_registry()
	var out: Array[Dictionary] = []
	if _registry.has(scene_id):
		for door: Dictionary in _registry[scene_id]["doors"]:
			out.append(door.duplicate(true))
	return out


## Resolves a spawn to {cell: Vector2i, facing: Vector2i} from the scene's map markers, without
## loading the scene into the tree. Returns {} (with push_error + get_errors()) on failure.
func resolve_spawn(scene_id: String, spawn_id: String) -> Dictionary:
	var world: Node = _instantiate_world(scene_id, spawn_id)
	if world == null:
		return {}
	var spawn: Dictionary = _spawn_in(world, scene_id, spawn_id)
	world.free()
	return spawn


# --- Ownership ---

## The node world scenes are added under. Call before the first go_to (T12's main does).
func set_world_parent(node: Node) -> void:
	_world_parent = node


## The world parent, or null before one is set or created.
func get_world_parent() -> Node:
	return _world_parent if is_instance_valid(_world_parent) else null


## The current world scene's root (world_map.gd), or null before the first go_to.
func get_world() -> Node:
	return _world if is_instance_valid(_world) else null


## The current scene id, or "" before the first go_to.
func get_current_scene_id() -> String:
	return _scene_id


func is_transitioning() -> bool:
	return _transitioning


## The persistent player, created from player.tscn on first call.
func get_player() -> Node2D:
	if not is_instance_valid(_player):
		_player = (load(PLAYER_SCENE_PATH) as PackedScene).instantiate() as Node2D
	return _player


## Injects the player (tests). Only before the first go_to and outside a transition.
func set_player(player: Node2D) -> void:
	if _transitioning or get_world() != null:
		push_warning("SceneRouter.set_player: only before the first go_to")
		return
	_player = player


## Registers `actor` to travel with the player across swaps (see the header). Registering it
## again does nothing. It joins the current world's `Actors` on the NEXT swap, not now: a caller
## that wants it in the current world adds it itself.
func add_persistent_actor(actor: Node) -> void:
	if actor == null or actor == _player:
		push_warning("SceneRouter.add_persistent_actor: needs a node other than the player")
		return
	if not actor in _persistent:
		_persistent.append(actor)


## Stops `actor` travelling with the player. It stays where it is (and is freed with its world
## unless its owner moves it). Unknown actors are ignored.
func remove_persistent_actor(actor: Node) -> void:
	_persistent.erase(actor)


## The registered persistent actors that are still alive, in registration order.
func get_persistent_actors() -> Array[Node]:
	var out: Array[Node] = []
	for actor: Node in _persistent:
		if is_instance_valid(actor):
			out.append(actor)
	return out


## The world camera (a FollowCamera), created on first call.
func get_camera() -> FollowCamera:
	if not is_instance_valid(_camera):
		_camera = FollowCamera.new()
		_camera.name = "FollowCamera"
	return _camera


# --- Transitions ---

## Fades out, swaps to `scene_id`, puts the player on `spawn_id`, emits Events.scene_changed,
## fades in. A coroutine: `await SceneRouter.go_to("house", "start")`. Returns false (nothing
## changes) on an unknown scene or spawn, a scene that can't be loaded, a spawn cell that is out
## of the new world's bounds or solid there, or a transition already running. If setup fails
## after the new world enters the tree, it rolls back the world, actors, scene id, doors and
## camera before returning false. See the header for the exact order.
func go_to(scene_id: String, spawn_id: String) -> bool:
	if _transitioning:
		push_warning("SceneRouter.go_to(%s, %s): a transition is already running" % [scene_id, spawn_id])
		return false
	if not is_inside_tree():
		_error("go_to(%s, %s): the router is not in the scene tree" % [scene_id, spawn_id])
		return false
	var world: Node = _instantiate_world(scene_id, spawn_id)
	if world == null:
		return false
	var spawn: Dictionary = _spawn_in(world, scene_id, spawn_id)
	if spawn.is_empty() or not _spawn_cell_walkable(world, scene_id, spawn_id, spawn["cell"]):
		world.free()
		return false

	_transitioning = true
	GameState.push_input_lock(LOCK_REASON)
	_ensure_fade()
	if get_world() != null:
		await _fade_to(1.0)
	else:
		_fade_rect.color.a = 1.0
	if not _swap(world, scene_id, spawn["cell"], spawn["facing"]):
		_fade_rect.color.a = 0.0
		GameState.pop_input_lock(LOCK_REASON)
		_transitioning = false
		return false
	Events.scene_changed.emit(scene_id)
	_reapply_zoom(scene_id)  # a CameraFocus released by scene_changed must not leave the previous scene's zoom
	await _fade_to(0.0)
	GameState.pop_input_lock(LOCK_REASON)
	_transitioning = false
	return true


## Returns the router to its never-used state for a new game (day-flow T15, design §10). A coroutine:
## `await SceneRouter.reset_session(callable)`. Returns false and changes NOTHING (no fade, no free, no
## lock) when a transition is running or the router is not in the tree. Otherwise, with the transition
## flag set (so a concurrent go_to or reset is refused) and the `scene_transition` lock held:
##  1. fade to black (no fade-out, a snap, when no world is loaded: the same first-call rule as go_to);
##  2. take the player (its camera is its child) and every persistent actor out of the world WITHOUT
##     freeing them (they are not the world's; their GridMovers release the grid), then free the world
##     and its doors, and clear the scene id;
##  3. put the camera back at zoom 1 with no map rect (default limits) and refresh it (D-023), and clear
##     the player's held directions;
##  4. call `while_black` once, synchronously, with the screen black (an invalid Callable is skipped);
##  5. fade back, pop the lock (only if it is still held: `while_black` may have called GameState.new_game(), which
##     clears every lock), return true.
## Never touches GameState beyond popping its own lock, and never emits Events.scene_changed (a reset is not
## a scene change). The registry, errors, world parent, player, persistent actors and fade layer stay. After it
## the next go_to takes the existing no-world path, as the first go_to.
func reset_session(while_black: Callable = Callable()) -> bool:
	if _transitioning:
		push_warning("SceneRouter.reset_session: a transition is already running")
		return false
	if not is_inside_tree():
		_error("reset_session: the router is not in the scene tree")
		return false
	_transitioning = true
	GameState.push_input_lock(LOCK_REASON)
	_ensure_fade()
	if get_world() != null:
		await _fade_to(1.0)
	else:
		_fade_rect.color.a = 1.0
	_clear_world()
	_reset_camera()
	if is_instance_valid(_player):
		var directions: Variant = _player.get("directions")
		if directions is RefCounted:
			(directions as RefCounted).call("clear")
	if while_black.is_valid():
		while_black.call()
	await _fade_to(0.0)
	# `while_black` may have started a new game (GameState.new_game() clears every lock, ours included): pop only
	# what is still held, so the pop never warns about a lock that is not held.
	if GameState.get_input_lock_reasons().has(LOCK_REASON):
		GameState.pop_input_lock(LOCK_REASON)
	_transitioning = false
	return true


## Detaches the player and the persistent actors that sit inside the current world (not freeing them), then
## frees the world and its doors and clears the scene id. Nothing happens without a world.
func _clear_world() -> void:
	var world: Node = get_world()
	_world = null
	_scene_id = ""
	if world == null:
		return
	var carried: Array[Node] = [_player]
	carried.append_array(get_persistent_actors())
	for node: Node in carried:
		if is_instance_valid(node) and world.is_ancestor_of(node):
			node.get_parent().remove_child(node)  # GridMover releases the grid (D-021); not freed
	if world.get_parent() != null:
		world.get_parent().remove_child(world)
	world.free()


## The camera as a never-used router has it: zoom 1, no map rect, default limits, refreshed (D-023).
func _reset_camera() -> void:
	if not is_instance_valid(_camera):
		return
	_camera.zoom = Vector2.ONE
	_camera.map_rect = Rect2()
	_camera.limit_left = -10000000
	_camera.limit_top = -10000000
	_camera.limit_right = 10000000
	_camera.limit_bottom = 10000000
	_camera.refresh()


## Returns false (with an error) if player setup fails; restores the old world and actors.
func _swap(world: Node, scene_id: String, cell: Vector2i, facing: Vector2i) -> bool:
	var player: Node2D = get_player()
	var old: Node = get_world()
	var old_parent: Node = old.get_parent() if old != null else null
	var old_index: int = old.get_index() if old_parent != null else -1
	var player_place: Dictionary = _placement_of(player)
	_persistent = get_persistent_actors()  # drop freed ones
	var actor_places: Array[Dictionary] = []
	for actor: Node in _persistent:
		actor_places.append(_placement_of(actor))
	if player.get_parent() != null:
		player.get_parent().remove_child(player)  # GridMover releases the old grid (D-021)
	if old_parent != null:
		old_parent.remove_child(old)  # doors disconnect; keep the world for rollback
	_ensure_world_parent().add_child(world)
	_add_doors(world, scene_id)
	world.get_node("Actors").add_child(player)
	var placed: bool = player.call("setup", world.call("get_grid"), cell, facing)
	if not placed:
		_error("go_to(%s): player setup failed at cell %s" % [scene_id, cell])
		world.get_node("Actors").remove_child(player)
		world.get_parent().remove_child(world)
		world.free()
		if old_parent != null:
			old_parent.add_child(old)
			old_parent.move_child(old, old_index)
			old.get_node("Actors").add_child(player)
			_restore_placement(player, player_place, old.call("get_grid"))
			for i: int in _persistent.size():
				_restore_placement(_persistent[i], actor_places[i], old.call("get_grid"))
			if is_instance_valid(_camera):
				_camera.follow(player)
				_apply_framing(_scene_id, old, _camera)
		return false
	for actor: Node in _persistent:
		if actor.get_parent() != null:
			actor.get_parent().remove_child(actor)  # out before the old world is freed
		world.get_node("Actors").add_child(actor)  # placed by itself on scene_changed
	if old != null:
		old.queue_free()
	_world = world
	_scene_id = scene_id
	var camera: FollowCamera = get_camera()
	camera.follow(player)
	_apply_framing(scene_id, world, camera)
	return true


## The scene's zoom, its framed camera rect and its backdrop (see the header, "Framing"). Every swap now sets the
## camera zoom of the scene it enters (before art-pass-1 T19 a swap left the zoom alone); with no `zoom` and no
## `frame` that is zoom 1 and the map's own rect. A frame is applied whole or not at all: if its backdrop cannot be
## drawn, the margin is not applied either (an error is recorded, the camera rect stays the map's).
func _apply_framing(scene_id: String, world: Node, camera: FollowCamera) -> void:
	var world_2d: Node2D = world as Node2D
	var rect: Rect2 = world_2d.get_global_transform() * (world.call("get_map_pixel_rect") as Rect2)
	var frame: Dictionary = get_scene_frame(scene_id)
	if not frame.is_empty() and _attach_backdrop(world, frame):
		var m: Array = frame["margin"]
		rect = Rect2(rect.position - Vector2(m[0], m[1]), rect.size + Vector2(m[0] + m[2], m[1] + m[3]))
	var zoom: int = get_scene_zoom(scene_id)
	camera.zoom = Vector2(zoom, zoom)
	camera.set_map_rect(rect)  # recomputes the limits for the zoomed view


## Puts the current scene's zoom back on the camera (and recomputes the limits) when something changed it.
func _reapply_zoom(scene_id: String) -> void:
	if not is_instance_valid(_camera):
		return
	var zoom: int = get_scene_zoom(scene_id)
	if _camera.zoom != Vector2(zoom, zoom):
		_camera.zoom = Vector2(zoom, zoom)
		_camera.refresh()


## Hangs the frame's backdrop image behind `world` (once), its `room_origin` on the world's origin. True when the
## world has the backdrop afterwards, false (with an error) when the image cannot be loaded.
func _attach_backdrop(world: Node, frame: Dictionary) -> bool:
	var path: String = frame["backdrop"]
	if world.get_node_or_null(BACKDROP_NAME) != null:
		return true
	var texture: Texture2D = load(path) as Texture2D if ResourceLoader.exists(path) else null
	if texture == null:
		_error("frame backdrop %s cannot be loaded (run the import step once, docs/lanes/art.md)" % path)
		return false
	var sprite := Sprite2D.new()
	sprite.name = BACKDROP_NAME
	sprite.texture = texture
	sprite.centered = false
	sprite.position = -Vector2(frame["room_origin"])
	sprite.z_index = -100
	world.add_child(sprite)
	world.move_child(sprite, 0)
	return true


## A GridMover's placement before its world leaves the tree; {} for an unplaced actor.
func _placement_of(actor: Node) -> Dictionary:
	var mover: Node = actor.call("get_mover") if actor.has_method("get_mover") else actor.get_node_or_null("GridMover")
	if mover == null or mover.call("get_grid") == null:
		return {}
	return {"cell": mover.get("cell"), "facing": mover.get("facing")}


func _restore_placement(actor: Node, placement: Dictionary, grid: WorldGrid) -> void:
	if placement.is_empty():
		return
	var mover: Node = actor.call("get_mover") if actor.has_method("get_mover") else actor.get_node_or_null("GridMover")
	if not mover.call("setup", grid, placement["cell"], placement["facing"]):
		_error("go_to rollback: could not restore %s at cell %s" % [actor.name, placement["cell"]])


func _add_doors(world: Node, scene_id: String) -> void:
	for entry: Dictionary in _registry[scene_id]["doors"]:
		var cells: Array[Vector2i] = world.call("get_marker_cells", entry["marker"])
		if cells.is_empty():
			_error("%s: door marker \"%s\" not in the map, door skipped" % [scene_id, entry["marker"]])
			continue
		var door: Door = Door.new()
		door.name = "Door_" + String(entry["marker"]).validate_node_name()
		door.marker = entry["marker"]
		door.cells = cells
		door.to_scene = entry["to_scene"]
		door.to_spawn = entry["to_spawn"]
		door.trigger = entry["trigger"]
		door.router = self
		world.add_child(door)


func _ensure_world_parent() -> Node:
	if get_world_parent() == null:
		var host := Node2D.new()
		host.name = "World"
		add_child(host)
		_world_parent = host
	return _world_parent


func _ensure_fade() -> void:
	if is_instance_valid(_fade_layer):
		return
	_fade_layer = CanvasLayer.new()
	_fade_layer.name = "Fade"
	_fade_layer.layer = FADE_LAYER
	_fade_rect = ColorRect.new()
	_fade_rect.name = "Overlay"
	_fade_rect.color = Color(0, 0, 0, 0)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade_layer.add_child(_fade_rect)
	add_child(_fade_layer)


## Tweens the overlay alpha to `alpha` over fade_time (at least one frame passes either way).
func _fade_to(alpha: float) -> void:
	if fade_time <= 0.0:
		_fade_rect.color.a = alpha
		await get_tree().process_frame
		return
	var tween: Tween = create_tween()
	tween.tween_property(_fade_rect, "color:a", alpha, fade_time)
	await tween.finished


## The overlay's current alpha (0 = clear, 1 = black), or 0 before the first transition.
func get_fade_alpha() -> float:
	return _fade_rect.color.a if is_instance_valid(_fade_rect) else 0.0


# --- Validation helpers ---

## Instantiates the registered scene for `scene_id` (not added to the tree) after checking the
## spawn is registered. Returns null with an error on any problem.
func _instantiate_world(scene_id: String, spawn_id: String) -> Node:
	_ensure_registry()
	if not _registry.has(scene_id):
		_error("go_to(%s, %s): unknown scene_id \"%s\"" % [scene_id, spawn_id, scene_id])
		return null
	if not has_spawn(scene_id, spawn_id):
		_error("go_to(%s, %s): unknown spawn_id \"%s\" for scene \"%s\"" % [scene_id, spawn_id, spawn_id, scene_id])
		return null
	var world: Node = _load_world(_registry[scene_id]["path"])
	if world == null:
		_error("go_to(%s, %s): scene %s is not a loadable world scene" % [scene_id, spawn_id, _registry[scene_id]["path"]])
	return world


## {cell, facing} for a spawn in an instantiated world, or {} with an error.
func _spawn_in(world: Node, scene_id: String, spawn_id: String) -> Dictionary:
	var facing: Vector2i = get_spawn_facing(scene_id, spawn_id)
	var cells: Array[Vector2i] = world.call("get_marker_cells", SPAWN_PREFIX + spawn_id)
	if cells.is_empty() or facing == Vector2i.ZERO:
		_error("go_to(%s, %s): spawn has no \"%s%s\" map marker or an invalid facing" % [scene_id, spawn_id, SPAWN_PREFIX, spawn_id])
		return {}
	return {"cell": cells[0], "facing": facing}


## True if `cell` is inside the (not yet added) world's grid and not solid; else false with an
## error naming the scene, spawn and cell. Occupancy isn't checked: nothing occupies the grid
## of a world that hasn't entered the tree.
func _spawn_cell_walkable(world: Node, scene_id: String, spawn_id: String, cell: Vector2i) -> bool:
	var grid: WorldGrid = world.call("get_grid")
	var problem: String = ""
	if grid == null:
		problem = "has no grid"
	elif not grid.in_bounds(cell):
		problem = "is out of the map bounds %s" % [grid.get_bounds()]
	elif grid.is_solid(cell):
		problem = "is solid"
	if problem.is_empty():
		return true
	_error("go_to(%s, %s): spawn cell %s %s in scene \"%s\"" % [scene_id, spawn_id, cell, problem, scene_id])
	return false


## A world scene instance (world_map.gd root with an Actors node), or null (freed) if not one.
func _load_world(path: String) -> Node:
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	var packed: PackedScene = load(path) as PackedScene
	if packed == null:
		return null
	var world: Node = packed.instantiate()
	var ok: bool = world is Node2D and world.has_method("get_grid") \
			and world.has_method("get_marker_cells") and world.has_method("get_map_pixel_rect") \
			and world.get_node_or_null("Actors") != null
	if not ok:
		world.free()
		return null
	return world


func _ensure_registry() -> void:
	if not _registry_loaded:
		load_registry(DEFAULT_REGISTRY_PATH)


## Coerces a raw scene entry into {path, spawns, doors}, reporting shape problems.
func _normalize_entry(path: String, scene_id: String, entry: Dictionary) -> Dictionary:
	var where: String = "registry %s: scene \"%s\"" % [path, scene_id]
	var out: Dictionary = {"path": "", "spawns": {}, "doors": [], "zoom": 1, "frame": {}}
	if entry.has("zoom"):
		var zoom: Variant = _int_in_range(entry["zoom"], ZOOM_MIN, ZOOM_MAX)
		if zoom == null:
			_error("%s: \"zoom\" must be an integer from %d to %d, got %s; ignored (1)" % [where, ZOOM_MIN, ZOOM_MAX, str(entry["zoom"])])
		else:
			out["zoom"] = zoom
	if entry.has("frame"):
		var frame: Dictionary = _normalize_frame(entry["frame"])
		if frame.is_empty():
			_error("%s: \"frame\" must be {\"margin\": [left, top, right, bottom] (integers 0 to %d), \"backdrop\": a non-empty path, \"room_origin\": [x, y]}; ignored" % [where, FRAME_MAX_MARGIN])
		elif not ResourceLoader.exists(frame["backdrop"]):
			_error("%s: frame backdrop %s does not exist; the whole frame is ignored" % [where, frame["backdrop"]])
		else:
			out["frame"] = frame
	if entry.get("path") is String:
		out["path"] = entry["path"]
	else:
		_error("%s: \"path\" must be a string" % where)
	var spawns: Variant = entry.get("spawns", {})
	if spawns is Dictionary:
		for spawn_id: Variant in spawns:
			var id: String = str(spawn_id)  # JSON keys are strings; str() never throws anyway
			var spawn: Variant = spawns[spawn_id]
			var facing: Variant = spawn.get("facing", "") if spawn is Dictionary else ""
			if not facing is String:
				_error("%s: spawn \"%s\" \"facing\" must be a string, got %s" % [where, id, _type_label(facing)])
				facing = ""
			out["spawns"][id] = {"facing": facing}
	else:
		_error("%s: \"spawns\" must be an object" % where)
	var doors: Variant = entry.get("doors", [])
	if doors is Array:
		for i: int in (doors as Array).size():
			var door: Variant = doors[i]
			if not door is Dictionary:
				_error("%s: door %d is not an object" % [where, i])
				continue
			var normalized: Dictionary = {}
			for key: String in ["marker", "to_scene", "to_spawn", "trigger"]:
				var value: Variant = door.get(key, "")
				if value is String:
					normalized[key] = value
				else:
					_error("%s: door %d \"%s\" must be a string, got %s" % [where, i, key, _type_label(value)])
					normalized[key] = ""
			out["doors"].append(normalized)
	else:
		_error("%s: \"doors\" must be an array" % where)
	return out


## `value` as an int when it is a whole number within [low, high] (JSON numbers arrive as floats), else null.
static func _int_in_range(value: Variant, low: int, high: int) -> Variant:
	if value is int or (value is float and is_finite(value) and value == floorf(value)):
		var n: int = int(value)
		if n >= low and n <= high:
			return n
	return null


## A valid `frame` entry as {margin: Array[int] of 4, backdrop: String, room_origin: Vector2i}, or {} when invalid.
static func _normalize_frame(value: Variant) -> Dictionary:
	if not value is Dictionary:
		return {}
	var raw_margin: Variant = (value as Dictionary).get("margin")
	if not raw_margin is Array or (raw_margin as Array).size() != 4:
		return {}
	var margin: Array[int] = []
	for m: Variant in raw_margin:
		var n: Variant = _int_in_range(m, 0, FRAME_MAX_MARGIN)
		if n == null:
			return {}
		margin.append(n)
	var backdrop: Variant = (value as Dictionary).get("backdrop", "")
	if not backdrop is String or (backdrop as String).is_empty():
		return {}
	var origin := Vector2i.ZERO
	if (value as Dictionary).has("room_origin"):
		var raw_origin: Variant = value["room_origin"]
		if not raw_origin is Array or (raw_origin as Array).size() != 2:
			return {}
		var ox: Variant = _int_in_range(raw_origin[0], 0, 4096)
		var oy: Variant = _int_in_range(raw_origin[1], 0, 4096)
		if ox == null or oy == null:
			return {}
		origin = Vector2i(ox, oy)
	return {"margin": margin, "backdrop": backdrop, "room_origin": origin}


## A JSON value's type for error messages ("number", "bool", "null", "array", "object").
static func _type_label(value: Variant) -> String:
	match typeof(value):
		TYPE_NIL: return "null"
		TYPE_BOOL: return "bool"
		TYPE_INT, TYPE_FLOAT: return "number"
		TYPE_ARRAY: return "array"
		TYPE_DICTIONARY: return "object"
	return type_string(typeof(value))


func _validate_scene(path: String, scene_id: String) -> void:
	var where: String = "registry %s: scene \"%s\"" % [path, scene_id]
	var entry: Dictionary = _registry[scene_id]
	var map: AsciiMap = null
	var scene_path: String = entry["path"]
	if not scene_path.is_empty():
		if not ResourceLoader.exists(scene_path):
			_error("%s: path %s does not exist" % [where, scene_path])
		else:
			var world: Node = _load_world(scene_path)
			if world == null:
				_error("%s: %s is not a world scene (world_map.gd root with an Actors node)" % [where, scene_path])
			else:
				map = world.call("get_map")
				world.free()
	for spawn_id: String in entry["spawns"]:
		var facing: String = entry["spawns"][spawn_id]["facing"]
		if not FACINGS.has(facing):
			_error("%s: spawn \"%s\" facing \"%s\" is not one of %s" % [where, spawn_id, facing, FACINGS.keys()])
		if map != null and not map.has_marker(SPAWN_PREFIX + spawn_id):
			_error("%s: spawn \"%s\" has no \"%s%s\" marker in its map" % [where, spawn_id, SPAWN_PREFIX, spawn_id])
	var doors: Array = entry["doors"]
	for i: int in doors.size():
		var door: Dictionary = doors[i]
		var label: String = "%s: door %d (\"%s\")" % [where, i, door["marker"]]
		if door["marker"].is_empty():
			_error("%s: missing \"marker\"" % label)
		elif map != null and not map.has_marker(door["marker"]):
			_error("%s: marker not in the map" % label)
		if not _registry.has(door["to_scene"]):
			_error("%s: to_scene \"%s\" is not registered" % [label, door["to_scene"]])
		elif not _registry[door["to_scene"]]["spawns"].has(door["to_spawn"]):
			_error("%s: to_spawn \"%s\" is not a spawn of \"%s\"" % [label, door["to_spawn"], door["to_scene"]])
		if not door["trigger"] in Door.TRIGGERS:
			_error("%s: trigger \"%s\" is not one of %s" % [label, door["trigger"], Door.TRIGGERS])


func _error(message: String) -> void:
	var full: String = "SceneRouter: " + message
	_errors.append(full)
	push_error(full)

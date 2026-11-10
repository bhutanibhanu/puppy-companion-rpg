## Placeholder puppy (foundation T10, DECISIONS D-024): a 16x16 rectangle in the selected fur
## color that trail-follows the player. The puppy lane replaces the brain later. The follow logic
## is the generic scripts/puppy/trail_follow.gd; this script only wires it to the player, the
## SceneRouter and the fur color.
## Script on the root Node2D of scenes/actors/dog/placeholder_puppy.tscn (children: GridMover,
## Body = 16x16 ColorRect at (-8, -8) filling the cell, FacingIndicator).
##
## Use:
##  - attach_to_player(router = SceneRouter): registers the puppy as a persistent actor of the
##    router (it travels with the player across swaps, D-024) and, if a world is loaded, joins
##    its Actors next to the player now. After every swap (Events.scene_changed, emitted while
##    the router is still transitioning and the screen is black) it re-binds to the player's
##    mover, which was set up on the new grid, and appears on a free cell next to the player's
##    spawn: preferring the cell behind the player, never a door cell (nodes in group `doors`).
##    T12 calls this once after creating the puppy.
##  - setup_follow(leader_mover, grid, cell): follows any leader directly (tests, T12).
##  - refresh_color(): re-reads GameState.puppy's breed/fur (call after GameState.new_game).
## Nothing happens until one of those is called: an unattached puppy ignores scene changes, and a
## puppy without a leader stands still. Its leash comes from data/balance/puppy.json
## (`follow.leash_max`, provisional, A-002).
## Reference it as `const PlaceholderPuppy := preload("res://scripts/puppy/placeholder_puppy.gd")`.
extends Node2D

const TrailFollow := preload("res://scripts/puppy/trail_follow.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const ContentDB := preload("res://scripts/core/content_db.gd")

const BALANCE_PATH: String = "res://data/balance/puppy.json"
const DOOR_GROUP: StringName = &"doors"
## Body color while no valid fur is selected (before new_game). A placeholder, not a fur.
const PLACEHOLDER_COLOR: Color = Color(0.6, 0.6, 0.6, 1.0)
## Facing indicator center offset from the body center, toward the facing side.
const INDICATOR_OFFSET: float = 5.0

## The trail-follow logic (leader = the player's mover once attached).
var follow: TrailFollow = TrailFollow.new()

var _router: Node = null  # set by attach_to_player()


func _init() -> void:
	follow.leash_max = read_leash_max(BALANCE_PATH)


func _ready() -> void:
	get_mover().facing_changed.connect(_update_indicator)
	_update_indicator(get_mover().facing)
	refresh_color()


func _enter_tree() -> void:
	if not Events.scene_changed.is_connected(_on_scene_changed):
		Events.scene_changed.connect(_on_scene_changed)


func _exit_tree() -> void:
	# Leaving during a swap is normal: the binding stays, scene_changed re-places the puppy.
	if Events.scene_changed.is_connected(_on_scene_changed):
		Events.scene_changed.disconnect(_on_scene_changed)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		follow.unbind()
		if is_instance_valid(_router):
			_router.call("remove_persistent_actor", self)


func get_mover() -> GridMover:
	return get_node("GridMover") as GridMover


## `follow.leash_max` from the balance file at `path`, or TrailFollow.DEFAULT_LEASH_MAX with a
## warning if it is missing or not a whole number >= 1.
static func read_leash_max(path: String) -> int:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	var section: Variant = data.get("follow") if data is Dictionary else null
	var value: Variant = section.get("leash_max") if section is Dictionary else null
	if (value is int or value is float) and value >= 1 and float(value) == floorf(value):
		return int(value)
	push_warning("PlaceholderPuppy: no valid follow.leash_max in %s, using %d" % [path, TrailFollow.DEFAULT_LEASH_MAX])
	return TrailFollow.DEFAULT_LEASH_MAX


## The body color for a fur: its ContentDB color, or PLACEHOLDER_COLOR when the ids are empty
## (before new_game, no warning) or the fur is unknown (ContentDB warns).
static func fur_color(db: ContentDB, breed_id: String, fur_id: String) -> Color:
	if db == null or breed_id.is_empty() or fur_id.is_empty():
		return PLACEHOLDER_COLOR
	var hex: String = str(db.get_fur(breed_id, fur_id).get("color", ""))
	return Color.html(hex) if Color.html_is_valid(hex) else PLACEHOLDER_COLOR


## Colors the body from GameState.puppy's breed/fur (ContentDB.load_default() unless `db` is
## given) and returns the color. Call after GameState.new_game sets the puppy (T12).
func refresh_color(db: ContentDB = null) -> Color:
	var breed_id: String = GameState.puppy.breed_id
	var fur_id: String = GameState.puppy.fur_id
	if db == null and not breed_id.is_empty() and not fur_id.is_empty():
		db = ContentDB.load_default()
	var color: Color = fur_color(db, breed_id, fur_id)
	(get_node("Body") as ColorRect).color = color
	return color


## Follows `leader_mover`. With a `grid`, the puppy is set up on it at `cell` facing `facing`;
## without one it is placed next to the leader on the leader's grid (follow.place_near_leader()).
## Returns false (with a warning) if the leader is null or the placement fails.
func setup_follow(leader_mover: GridMover, grid: WorldGrid = null, cell: Vector2i = WorldGrid.NO_CELL,
		facing: Vector2i = Vector2i.DOWN) -> bool:
	if leader_mover == null:
		push_warning("PlaceholderPuppy.setup_follow: no leader")
		return false
	if not follow.bind(leader_mover, get_mover()):
		return false
	if grid == null:
		return follow.place_near_leader()
	var placed: bool = get_mover().setup(grid, cell, facing)
	follow.reset()
	return placed


## Makes the puppy the player's follower through `router` (the SceneRouter autoload by default):
## registers it as a persistent actor and, if a world is loaded, follows the player there now.
## Returns true if it is now following in a world (false before the first go_to: it then joins
## on the first swap).
func attach_to_player(router: Node = null) -> bool:
	_router = router if router != null else SceneRouter
	_router.call("add_persistent_actor", self)
	return follow_player()


## Stops travelling with the player and following it. The puppy stays where it is.
func detach_from_player() -> void:
	if is_instance_valid(_router):
		_router.call("remove_persistent_actor", self)
	_router = null
	follow.unbind()


## Moves the puppy into the current world's Actors (if it isn't there), re-binds it to the
## router's player and places it next to the player, skipping door cells. Returns false if not
## attached, no world is loaded, or no cell is free.
func follow_player() -> bool:
	if not is_instance_valid(_router):
		return false
	var world: Node = _router.call("get_world")
	if world == null:
		return false
	var actors: Node = world.get_node("Actors")
	if get_parent() != actors:
		if get_parent() != null:
			get_parent().remove_child(self)
		actors.add_child(self)
	var player: Node = _router.call("get_player")
	follow.excluded_cells = door_cells(world)
	return setup_follow(player.call("get_mover") as GridMover)


## The cells of every door (group `doors`) under `world`.
static func door_cells(world: Node) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if not world.is_inside_tree():
		return out
	for door: Node in world.get_tree().get_nodes_in_group(DOOR_GROUP):
		if world.is_ancestor_of(door):
			out.append_array(door.get("cells"))
	return out


func _on_scene_changed(_scene_id: String) -> void:
	# Only our router's swap (it is still transitioning when it emits).
	if is_instance_valid(_router) and _router.call("is_transitioning"):
		follow_player()  # re-binding resets the trail


func _update_indicator(dir: Vector2i) -> void:
	var indicator: Control = get_node("FacingIndicator") as Control
	indicator.position = Vector2(dir) * INDICATOR_OFFSET - indicator.size * 0.5

## A discovery on the walk (world-m2 T5, design §2, D-070): an Interactable that plays its
## dialogue and records that the player has seen it. It does nothing else. Still an Interactable,
## so `get_cells()`, `has_cell()`, `find_at()` and `get_dialogue_key()` behave as the base class
## (`scripts/core/interactable.gd`) and the scene adds its groups (this script joins none).
##
## Contract:
##  - `discovery_id` (e.g. "hedgehog") names the flag: flag_name() = "walk.discovered." + id.
##    is_discovered() is true only when that flag's value is exactly `true`.
##  - interact() (a coroutine): ignored while busy. It notes whether the flag was unset, plays the
##    dialogue through the base class (`await super.interact()`, the usual UI seam, data dialogue
##    or placeholder `lines`), and only then, if it was the first visit AND the flag is still
##    unset (re-checked after the await), sets it to `true`. So the flag is unset while the
##    dialogue plays and true only after play_dialogue returns. A repeat visit plays the dialogue
##    again and writes nothing.
##  - An empty `discovery_id` writes no flag and records one error (push_error, also kept in
##    get_errors()) the first time it is used. The dialogue still plays. Never crashes.
##  - `state` is the object that holds the flags (get_flag / set_flag), injectable for tests;
##    null = the `GameState` autoload.
##  - The sprite (world-m2 T7, design §2): with `sheet_name` (e.g. "hedgehog-brown") the node adds two
##    Sprite2D children to its world's `Actors` node, the shadow first and then the body, centred on
##    the marker's first cell (`WorldGrid.cell_to_world`, whole pixels, so the 16x16 frame covers the
##    cell). Textures: res://assets/discoveries/<sheet_name>_16px_scroller_outline_lit.png (body) and
##    _16px_scroller_shadow.png (shadow), same layout. Both show `Idle_South`: row y = 64, frames at
##    x = 0, 16 .. 112, each 83 ms. `tick(dt)` advances them (accumulates, any dt, wraps);
##    `_process` calls it only while `auto_tick` is true and the sprites exist.
##    TIMING: a child's _ready runs before its world root's _ready, so nothing here reads the world
##    in _enter_tree or _ready. _enter_tree only queues one deferred build, which runs after the
##    whole scene has been readied (the world's map and grid exist then). Entering the tree again
##    (a router rollback) finds the sprites already there and builds nothing more.
##    The sprites never touch the grid (no occupy, vacate or solidity change). They live under
##    Actors, so they go with the world; they are freed with the node only when the node itself
##    is deleted (NOTIFICATION_PREDELETE or queued for deletion), never merely on leaving the tree.
##    A sheet that cannot be loaded (empty name, missing file) is reported once (push_error, kept in
##    get_errors()), shows no sprite, leaves no half-built pair, and changes nothing else. No world
##    or no marker cell: no sprites and no error.
##  - That is ALL the behaviour. The puppy side (notice, reaction, reward) belongs to the puppy
##    lane. This node looks up no puppy, makes no reaction call, changes no stat, emits no signal
##    and touches no router or persistent actor.
## Reference it by path (no class_name, D-017).
extends "res://scripts/core/interactable.gd"

const FLAG_PREFIX: String = "walk.discovered."
const SHEET_DIR: String = "res://assets/discoveries/"
const BODY_SUFFIX: String = "_16px_scroller_outline_lit.png"
const SHADOW_SUFFIX: String = "_16px_scroller_shadow.png"
## Idle_South: the sheet row and the number of 16 px frames in it.
const FRAME_SIZE: int = 16
const IDLE_ROW_Y: int = 64
const IDLE_FRAMES: int = 8
## Seconds per frame (83 ms).
const FRAME_SECONDS: float = 0.083

## Which discovery this is (e.g. "hedgehog"). Names the flag (see the header).
@export var discovery_id: String = ""

## Holds the flags (get_flag / set_flag). null = the `GameState` autoload.
var state: Object = null

## Which sheet to show (e.g. "hedgehog-brown"). Empty or unknown = no sprite and one error.
@export var sheet_name: String = ""
## Advance the animation from _process. Tests turn this off and call tick(dt).
@export var auto_tick: bool = true

var _frame: int = 0
var _elapsed: float = 0.0
var _shadow: Sprite2D = null
var _body: Sprite2D = null
var _build_queued: bool = false
var _sheet_failed: bool = false
var _warned: bool = false

var _errors: PackedStringArray = PackedStringArray()


func _enter_tree() -> void:
	super._enter_tree()
	_queue_build()


func _exit_tree() -> void:
	super._exit_tree()
	# Leaving the tree is not deleting: a world kept by a router rollback keeps its sprites.
	if is_queued_for_deletion():
		_free_sprites()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_free_sprites()


func _process(delta: float) -> void:
	if auto_tick and has_sprites():
		tick(delta)


## True while the shadow and the body both exist.
func has_sprites() -> bool:
	return is_instance_valid(_shadow) and is_instance_valid(_body)


## The body sprite, or null.
func get_body_sprite() -> Sprite2D:
	return _body if is_instance_valid(_body) else null


## The shadow sprite, or null.
func get_shadow_sprite() -> Sprite2D:
	return _shadow if is_instance_valid(_shadow) else null


## Which Idle_South frame (0..7) is showing.
func get_frame_index() -> int:
	return _frame


## Advances the animation by `dt` seconds (accumulated; any size, wraps through the 8 frames).
func tick(dt: float) -> void:
	if dt <= 0.0:
		return
	_elapsed += dt
	var steps: int = int(floor(_elapsed / FRAME_SECONDS + 0.000001))
	if steps <= 0:
		return
	_elapsed = maxf(0.0, _elapsed - steps * FRAME_SECONDS)
	_frame = (_frame + steps) % IDLE_FRAMES
	_show_frame()


## "walk.discovered.<discovery_id>".
func flag_name() -> String:
	return FLAG_PREFIX + discovery_id


## True only when the flag's value is exactly `true`.
func is_discovered() -> bool:
	var value: Variant = _state().call("get_flag", flag_name(), false)
	return typeof(value) == TYPE_BOOL and value == true


## The errors this node has reported (an empty `discovery_id`, once). A copy.
func get_errors() -> PackedStringArray:
	return _errors.duplicate()


func interact() -> void:
	if is_busy():
		return
	var valid: bool = not discovery_id.is_empty()
	if not valid:
		_report_empty_id()
	var first: bool = valid and not is_discovered()
	await super.interact()
	if first and not is_discovered():
		_state().call("set_flag", flag_name(), true)


func _state() -> Object:
	return state if state != null and is_instance_valid(state) else GameState


func _report_empty_id() -> void:
	if not _errors.is_empty():
		return
	var msg: String = "Discovery '%s': empty discovery_id, no flag will be set" % interaction_id
	_errors.append(msg)
	push_error(msg)


# --- Sprite ---------------------------------------------------------------------------------

func _queue_build() -> void:
	if _build_queued or has_sprites():
		return
	_build_queued = true
	_build_sprites.call_deferred()


## Runs one deferred step after entering the tree, when the world's _ready has happened.
func _build_sprites() -> void:
	_build_queued = false
	if has_sprites() or _sheet_failed or not is_inside_tree():
		return
	var world: Node = world_of(self)
	if world == null:
		return
	var found: Array[Vector2i] = get_cells()
	if found.is_empty():
		_warn_once("Discovery '%s': no cell for marker '%s', no sprite" % [interaction_id, marker])
		return
	var actors: Node = world.get_node_or_null("Actors")
	if actors == null:
		_warn_once("Discovery '%s': its world has no Actors node, no sprite" % interaction_id)
		return
	var body_tex: Texture2D = _load_sheet(SHEET_DIR + sheet_name + BODY_SUFFIX)
	var shadow_tex: Texture2D = _load_sheet(SHEET_DIR + sheet_name + SHADOW_SUFFIX)
	if body_tex == null or shadow_tex == null:
		_sheet_failed = true
		return
	var pos: Vector2 = WorldGrid.cell_to_world(found[0]).round()
	var shadow := Sprite2D.new()
	shadow.name = "DiscoveryShadow"
	var body := Sprite2D.new()
	body.name = "DiscoveryBody"
	for pair: Array in [[shadow, shadow_tex], [body, body_tex]]:
		var sprite: Sprite2D = pair[0]
		sprite.texture = pair[1]
		sprite.region_enabled = true
		sprite.position = pos
	_shadow = shadow
	_body = body
	_show_frame()
	actors.add_child(shadow)
	actors.add_child(body)


## The texture at `path`, or null with one error for the whole sheet (see the header).
func _load_sheet(path: String) -> Texture2D:
	var tex: Texture2D = null
	if not sheet_name.is_empty() and ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	if tex == null and not _sheet_failed:
		var msg: String = "Discovery '%s' (%s): cannot load sprite sheet file %s" % [
			interaction_id, discovery_id, path if not sheet_name.is_empty() else "(empty sheet_name)"]
		_errors.append(msg)
		push_error(msg)
		_sheet_failed = true
	return tex


func _show_frame() -> void:
	var rect := Rect2(_frame * FRAME_SIZE, IDLE_ROW_Y, FRAME_SIZE, FRAME_SIZE)
	if is_instance_valid(_shadow):
		_shadow.region_rect = rect
	if is_instance_valid(_body):
		_body.region_rect = rect


func _free_sprites() -> void:
	if is_instance_valid(_shadow):
		_shadow.free()
	if is_instance_valid(_body):
		_body.free()
	_shadow = null
	_body = null


func _warn_once(msg: String) -> void:
	if _warned:
		return
	_warned = true
	push_warning(msg)

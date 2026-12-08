## The dog's `Visual` (art-pass-1 T11), shared by the player's puppy and the NPC dog Cooper (both are
## scenes/actors/dog/dog.tscn driven by `dog_controller.gd`, which this node only READS).
## One 16x16 layer with the pose sheets of a dog: walk, idle, happy, sleep (and sit, uneasy once T12 draws them).
## Which sheets: `assets/dogs/sheets.json`. The puppy uses `GameState.puppy.fur_id`; an NPC dog (`npc_mode`)
## uses its lower-cased name (Cooper -> "cooper"). An unknown id shows the labelled neutral `fallback`
## and warns once; an empty fur id (no puppy yet) shows the fallback silently. Art not imported:
## one push_error, nothing is drawn. All sheets today are PLACEHOLDERS (recoloured Shiba, CREDITS.md).
##
## Pose table (docs/lanes/art.md). The player's puppy publishes its pose (puppy-m2): `DogController.get_pose()` is
## "stand", "sit" or "lie_down" (a tired puppy, the homecoming's rest and sit). Those win, then `brain.describe_key()`
## names what the dog visibly does. A step in progress always shows walk (the base class). A pose with no sheet
## shows the idle sheet:
##   get_pose() == "lie_down"                                                               -> lie (the sleep frames)
##   get_pose() == "sit"                                                                    -> sit
##   follow, idle, idle_*, held*, react_curious                                             -> idle (stand)
##   react_excited                                                                          -> happy
##   react_uneasy                                                                           -> uneasy
##   `lying = true` (an explicit override, kept for tests and other owners)                 -> lie
## PoseCue (the controller's graybox bar for sit and lie down): this node sets `pose_cue_enabled = false` on the puppy
## while its sheets are real pose art (sit and sleep sheets that are not PLACEHOLDER files), and gives it back (true)
## only if it was the one that turned it off, when a fur that still shows placeholders replaces the art. So the cue never
## doubles real art, never leaves a placeholder pose unmarked, and never overrides a switch another owner set.
## `leash_line_enabled` is left alone: the outdoor leash stays visible.
## Bed rest (`get_rest_toward()`, the direction to the bed while the puppy rests beside it): a lying puppy's picture is
## nudged REST_NUDGE_PX toward the bed (the grid cell and `Body` never move; the controller already faces it that way,
## so the sheet row is the bed side). Actors draw above the tile layer, so it lies over the bed's edge.
## The hop is `Body.position`, which the base class follows. Facing, cadence and the rest: visual.gd.
##
## Peek (art-completion, OQ-D31, D-140): a dog standing BEHIND a taller actor whose picture overlaps it slides its picture sideways
## by `peek_px` whole pixels, eased at PEEK_RATE_PX_S, and slides back when the overlap ends. The case it exists for: the following
## puppy one cell above a player who walks down, which the y-sorted `Actors` draws under the player (hidden). Cooper (`z_index` 1, so
## he already draws above every person) is left alone: nothing draws over him, so nothing hides him (design §3). 12 px was measured in the real game: about 93% of the puppy shows beside the player's head (8 px left 59%).
## "Taller actor" = a sibling of this dog's actor with a `Visual` whose `frame_size.y` is larger than the dog's (the player, Emma,
## Mrs. Wilson). "Behind and overlapping" = that sibling draws after the dog: a higher `z_index`, or the same `z_index` and lower on
## the screen (a larger y, the y-sort's depth), and its picture rectangle overlaps the dog's resting picture by at least PEEK_MIN_OVERLAP of the dog's frame.
## Positions are where each actor is settling (the GridMover's target cell), so the peek starts with the step that leads behind the
## person. The side is away from that actor's centre (fixed while a peek lasts; PEEK_DEFAULT_SIDE when exactly centred). Only the
## layer sprite moves (like the bed-rest nudge, with which it adds up): this node's `position`, `get_rect()` (the bubble anchor),
## `Body`, the grid, occupancy, facing, the trail, the leash line and every `z_index` are untouched. `peek_enabled` switches it off.
extends "res://assets/actors/visual.gd"

const WorldGrid := preload("res://scripts/core/world_grid.gd")

const SHEETS_PATH: String = "res://assets/dogs/sheets.json"
const LAYER_ID: String = "dog"
const POSE_OF_KEY: Dictionary = {
	"follow": "idle",
	"idle": "idle",
	"idle_stay_close": "idle",
	"idle_sniff": "idle",
	"idle_sniff_in_place": "idle",
	"idle_hop": "idle",
	"react_curious": "idle",
	"react_excited": "happy",
	"react_uneasy": "uneasy",
	"held": "idle",
	"held_approach": "idle",
	"held_retreat": "idle",
}
## How far (px) a lying puppy's picture is nudged toward the bed it rests beside.
const REST_NUDGE_PX: int = 4
## Peek (OQ-D31): how far (px) a covered dog's picture slides sideways, how fast (px per second), the share of the dog's frame a
## taller picture must overlap to count as covering it, and the side used when the two are exactly centred (+1 east, -1 west).
const PEEK_PX: int = 12
const PEEK_RATE_PX_S: float = 96.0
const PEEK_MIN_OVERLAP: float = 0.25
const PEEK_DEFAULT_SIDE: int = 1

static var _data: Dictionary = {}
static var _warned: Dictionary = {}

## True while the dog lies down (the sleep frames). Set by whoever owns that behaviour.
var lying: bool = false

## Peek switch and distance (see the header).
var peek_enabled: bool = true
var peek_px: int = PEEK_PX

var _peek: float = 0.0  # the current sideways offset of the picture, px (signed)
var _peek_side: int = PEEK_DEFAULT_SIDE
var _applied_key: String = "<none>"
var _cue_retired_by_art: bool = false  # true while the PoseCue is off because of this node
var _controller: Node = null


func _init() -> void:
	frame_size = Vector2i(16, 16)
	anchor = Vector2i(-8, -8)
	frame_times = {"idle": 0.2, "sit": 0.2, "uneasy": 0.2, "happy": 0.1, "sleep": 0.3, "lie": 0.3}


func _ready() -> void:
	super._ready()
	_controller = get_parent()
	if _controller != null and _controller.has_signal("behavior_changed"):
		_controller.behavior_changed.connect(_on_behavior_changed)
	_sync()


func advance(dt: float) -> void:
	_update_peek(dt)
	_sync()
	super.advance(dt)


## The parsed `sheets.json` (loaded once).
static func sheets_data() -> Dictionary:
	if _data.is_empty():
		_data = read_json(SHEETS_PATH)
	return _data


## The sheet entry for a dog: an NPC dog by lower-cased name, a puppy by fur id. The fallback entry (and
## one warning per id) when there is none. `kind` is "npc" or "fur".
static func resolve_entry(kind: String, id: String) -> Dictionary:
	var data: Dictionary = sheets_data()
	var table: Dictionary = data.get("npc_dogs" if kind == "npc" else "furs", {})
	if table.has(id):
		return table[id]
	if not id.is_empty() and not _warned.has(kind + ":" + id):
		_warned[kind + ":" + id] = true
		push_warning("DogVisual: no sheets for %s \"%s\", showing the labelled placeholder fallback" % [kind, id])
	return data.get("fallback", {})


## "npc:cooper" / "fur:retriever_golden" / "fur:" for the controller this Visual belongs to.
func appearance_key() -> String:
	var c: Node = get_parent()
	if c == null:
		return "fur:"
	if c.get("npc_mode") == true:
		return "npc:" + str(c.get("dog_name")).to_lower()
	var puppy: Object = GameState.puppy
	return "fur:" + (str(puppy.fur_id) if puppy != null else "")


func _sync() -> void:
	var key: String = appearance_key()
	if key != _applied_key:
		_applied_key = key
		_build_layer(key)
	var pose: String = _pose_wanted()
	if not pose.is_empty():
		set_pose(pose)
	_apply_rest_nudge()


## A lying puppy resting beside the bed leans REST_NUDGE_PX toward it (the picture only).
func _apply_rest_nudge() -> void:
	var sprite: Sprite2D = get_layer(LAYER_ID)
	if sprite == null:
		return
	var toward := Vector2i.ZERO
	if _pose == "lie" and _controller != null and _controller.has_method("get_rest_toward"):
		toward = _controller.call("get_rest_toward")
	sprite.position = Vector2(anchor) + Vector2(toward * REST_NUDGE_PX) + Vector2(get_peek_offset(), 0)


# --- Peek (OQ-D31) -------------------------------------------------------------------------------

## The picture's current sideways peek offset in whole pixels (0 when nothing covers the dog).
func get_peek_offset() -> int:
	return int(roundf(_peek))


## The sibling actor whose taller picture covers this dog, or null (see the header). Positions are where each actor is
## settling: the cell its GridMover is stepping to (so a peek starts with the step that leads under the cover, not after it),
## or its position when it has no placed mover. All in the shared parent's space.
func get_covering_actor() -> Node2D:
	var actor := get_parent() as Node2D
	if actor == null or actor.get_parent() == null or not actor.is_inside_tree():
		return null
	var at: Vector2 = settled_position(actor)
	var mine := Rect2(at + Vector2(anchor), Vector2(frame_size))
	var need: float = PEEK_MIN_OVERLAP * float(frame_size.x * frame_size.y)
	var best: Node2D = null
	var best_area: float = 0.0
	for sibling in actor.get_parent().get_children():
		var other := sibling as Node2D
		if other == null or other == actor or not other.visible:
			continue
		var other_visual: Node = other.get_node_or_null("Visual")
		if other_visual == null or not (other_visual.get("frame_size") is Vector2i):
			continue
		var other_size: Vector2i = other_visual.get("frame_size")
		var other_at: Vector2 = settled_position(other)
		if other_size.y <= frame_size.y or not stands_in_front(other, actor, other_at.y, at.y):
			continue
		var theirs := Rect2(other_at + Vector2(other_visual.get("anchor")), Vector2(other_size))
		var area: float = mine.intersection(theirs).get_area()
		if area >= need and area > best_area:
			best = other
			best_area = area
	return best


## True when `other` is drawn after `actor` (in front of it): a higher `z_index`, or the same `z_index` and a larger y (`other_y`
## and `actor_y` in the shared parent's space, the y-sort's depth). A dog at a higher `z_index` than `other` is never covered by it.
static func stands_in_front(other: Node2D, actor: Node2D, other_y: float, actor_y: float) -> bool:
	if other.z_index != actor.z_index:
		return other.z_index > actor.z_index
	return other_y > actor_y


## Where `node` is settling in its parent's space: the centre of the cell its placed GridMover holds (the step target while it
## moves), else its position.
static func settled_position(node: Node2D) -> Vector2:
	var mover: Node = node.get_node_or_null("GridMover")
	if mover != null and mover.has_method("get_grid") and mover.call("get_grid") != null:
		return WorldGrid.cell_to_world(mover.get("cell"))
	return node.position


func _update_peek(dt: float) -> void:
	var cover: Node2D = get_covering_actor() if peek_enabled else null
	var target: float = 0.0
	if cover != null:
		if is_zero_approx(_peek):
			var dx: float = settled_position(get_parent() as Node2D).x - settled_position(cover).x
			_peek_side = PEEK_DEFAULT_SIDE if absf(dx) < 1.0 else int(signf(dx))
		target = float(_peek_side * peek_px)
	_peek = move_toward(_peek, target, PEEK_RATE_PX_S * maxf(dt, 0.0))


## The pose the controller's state calls for (see the table in the header), "" when there is no controller.
func _pose_wanted() -> String:
	if lying:
		return "lie"
	if _controller != null and _controller.has_method("get_pose"):
		match str(_controller.call("get_pose")):
			"lie_down":
				return "lie"
			"sit":
				return "sit"
	var brain: Object = _controller.get("brain") if _controller != null else null
	if brain == null:
		return ""
	return POSE_OF_KEY.get(brain.describe_key(), "idle")


func _build_layer(key: String) -> void:
	clear_layers()
	var parts: PackedStringArray = key.split(":", true, 1)
	var entry: Dictionary = resolve_entry(parts[0], parts[1])
	var sheets: Dictionary = {}
	var missing: Array[String] = []
	for pose: String in entry:
		if pose == "label":
			continue
		var path: String = str(entry[pose])
		var texture: Texture2D = load_texture(path)
		if texture == null:
			missing.append(path)
		else:
			sheets[pose] = texture
	if sheets.has("sleep"):
		sheets["lie"] = sheets["sleep"]  # lying down shows the sleep frames
	add_layer(LAYER_ID, sheets)
	_set_pose_cue(entry)
	if not missing.is_empty() and not _warned.has("missing"):
		_warned["missing"] = true
		push_error("DogVisual: art not imported yet: %s. Run `godot --headless --path . --import` once in this checkout (see docs/lanes/art.md)." % ", ".join(missing))


## True when `entry` has its own sit and sleep sheets that are real art, not PLACEHOLDER files.
static func has_real_pose_art(entry: Dictionary) -> bool:
	for pose in ["sit", "sleep"]:
		if not entry.has(pose) or "PLACEHOLDER" in str(entry[pose]):
			return false
	return true


## Retires the controller's graybox PoseCue while this puppy's sheets are real pose art, and restores it only if art
## itself retired it.
func _set_pose_cue(entry: Dictionary) -> void:
	if _controller == null or _controller.get("pose_cue_enabled") == null:
		return
	if _controller.get("npc_mode") == true:
		# An NPC dog is never touched. If this node switched the cue off while the dog still looked like the player's
		# puppy (the encounter's spawner adds the dog to the tree and configures it afterwards), give it back.
		if _cue_retired_by_art:
			_controller.set("pose_cue_enabled", true)
			_cue_retired_by_art = false
		return
	if has_real_pose_art(entry):
		if _controller.get("pose_cue_enabled") == true:
			_controller.set("pose_cue_enabled", false)
			_cue_retired_by_art = true
	elif _cue_retired_by_art:
		_controller.set("pose_cue_enabled", true)
		_cue_retired_by_art = false


func _on_behavior_changed(_old_state: int, _new_state: int) -> void:
	_sync()

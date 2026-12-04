## The dog's `Visual` (art-pass-1 T11), shared by the player's puppy and the NPC dog Cooper (both are
## scenes/actors/dog/dog.tscn driven by `dog_controller.gd`, which this node only READS).
## One 16x16 layer with the pose sheets of a dog: walk, idle, happy, sleep (and sit, uneasy once T12 draws them).
## Which sheets: `assets/dogs/sheets.json`. The puppy uses `GameState.puppy.fur_id`; an NPC dog (`npc_mode`)
## uses its lower-cased name (Cooper -> "cooper"). An unknown id shows the labelled neutral `fallback`
## and warns once; an empty fur id (no puppy yet) shows the fallback silently. Art not imported:
## one push_error, nothing is drawn. All sheets today are PLACEHOLDERS (recoloured Shiba, CREDITS.md).
##
## Pose table (docs/lanes/art.md), chosen from `brain.describe_key()`, which already names what the dog
## visibly does. A step in progress always shows walk (the base class). A pose with no sheet
## shows the idle sheet:
##   follow, idle_stay_close, idle_sniff, idle_sniff_in_place, idle_hop, react_curious -> idle
##   idle (nothing in progress), held, held_approach, held_retreat                       -> sit  (idle sheet until T12)
##   react_excited                                                                         -> happy
##   react_uneasy                                                                          -> uneasy (idle sheet until T12)
##   `lying = true` (low Energy, homecoming: set by puppy-m2 / day-flow, not by this lane) -> lie (the sleep frames)
## The hop is `Body.position`, which the base class follows. Facing, cadence and the rest: visual.gd.
extends "res://assets/actors/visual.gd"

const SHEETS_PATH: String = "res://assets/dogs/sheets.json"
const LAYER_ID: String = "dog"
const POSE_OF_KEY: Dictionary = {
	"follow": "idle",
	"idle": "sit",
	"idle_stay_close": "idle",
	"idle_sniff": "idle",
	"idle_sniff_in_place": "idle",
	"idle_hop": "idle",
	"react_curious": "idle",
	"react_excited": "happy",
	"react_uneasy": "uneasy",
	"held": "sit",
	"held_approach": "sit",
	"held_retreat": "sit",
}

static var _data: Dictionary = {}
static var _warned: Dictionary = {}

## True while the dog lies down (the sleep frames). Set by whoever owns that behaviour.
var lying: bool = false

var _applied_key: String = "<none>"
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


## The pose the controller's state calls for (see the table in the header), "" when there is no controller.
func _pose_wanted() -> String:
	if lying:
		return "lie"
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
	if not missing.is_empty() and not _warned.has("missing"):
		_warned["missing"] = true
		push_error("DogVisual: art not imported yet: %s. Run `godot --headless --path . --import` once in this checkout (see docs/lanes/art.md)." % ", ".join(missing))


func _on_behavior_changed(_old_state: int, _new_state: int) -> void:
	_sync()

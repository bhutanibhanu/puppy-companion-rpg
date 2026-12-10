## The NPC's `Visual` (art-pass-1 T14): one baked 16x32 layer chosen by the actor's NPC id.
## Reads `get_npc_id()` on the actor (`scripts/npc/npc_actor.gd`, public on every branch) and the sibling
## `GridMover` through the base class, nothing else; `npc_actor.gd` is not edited. The id-to-sheet mapping is the
## art-owned `assets/characters/npcs.json`.
## Cadence: the base class advances the walk every `step_time / 2` seconds with `step_time` read from the NPC's own
## mover at each step (Emma walks 0.30 s per tile, so her cycle is half as fast as the player's 0.15 s). No constant.
## `NpcActor.configure()` runs after `_ready()`, so the id is checked every frame (a string compare) and the sheets
## swap when it changes. An unknown non-empty id shows the labelled grey `fallback` sheets and warns once; an empty id
## (not configured yet) shows the fallback silently. Art not imported: one push_error, nothing is drawn.
extends "res://assets/actors/visual.gd"

const SHEETS_PATH: String = "res://assets/characters/npcs.json"
const LAYER_ID: String = "npc"

static var _data: Dictionary = {}
static var _warned: Dictionary = {}

## Tests inject an id here. Empty reads the actor's `get_npc_id()`.
var npc_id_override: String = ""

var _applied_id: String = "<none>"


func _ready() -> void:
	super._ready()
	refresh_appearance()


func _process(delta: float) -> void:
	refresh_appearance()
	super._process(delta)


## The parsed `npcs.json` (loaded once).
static func sheets_data() -> Dictionary:
	if _data.is_empty():
		_data = read_json(SHEETS_PATH)
	return _data


## The sheet prefix for `npc_id`: its own, or the fallback (one warning per unknown non-empty id).
static func resolve_prefix(npc_id: String) -> String:
	var data: Dictionary = sheets_data()
	var npcs: Dictionary = data.get("npcs", {})
	if npcs.has(npc_id):
		return str(npcs[npc_id])
	if not npc_id.is_empty() and not _warned.has(npc_id):
		_warned[npc_id] = true
		push_warning("NpcVisual: no sheets for npc \"%s\", showing the labelled placeholder" % npc_id)
	return str(data.get("fallback", ""))


## The frame timings of an NPC id: {"idle": 0.5} plus its `npcs.json` `frame_times` entry (per-frame idle holds,
## D-205), the fallback's own entry for an unknown id.
static func npc_frame_times(npc_id: String) -> Dictionary:
	var times: Dictionary = {POSE_IDLE: 0.5}
	var data: Dictionary = sheets_data()
	var all: Variant = data.get("frame_times", {})
	if not (all is Dictionary):
		return times
	var key: String = npc_id if (data.get("npcs", {}) as Dictionary).has(npc_id) else "fallback"
	var own: Variant = (all as Dictionary).get(key, {})
	if own is Dictionary:
		for pose: Variant in own:
			times[str(pose)] = own[pose]
	return times


## `res://` path of the sheet of `pose` for a resolved prefix.
static func sheet_path(prefix: String, pose: String) -> String:
	return "%s_%s.png" % [prefix, pose]


## The id of the NPC this visual belongs to ("" before the actor is configured).
func current_id() -> String:
	if not npc_id_override.is_empty():
		return npc_id_override
	var actor: Node = get_parent()
	if actor != null and actor.has_method("get_npc_id"):
		return str(actor.get_npc_id())
	return ""


## Brings the sheets in line with the actor's id. Cheap when nothing changed.
func refresh_appearance() -> void:
	var id: String = current_id()
	if id == _applied_id:
		return
	_applied_id = id
	clear_layers()
	var prefix: String = resolve_prefix(id)
	var sheets: Dictionary = {}
	var missing: Array[String] = []
	for pose: String in sheets_data().get("poses", []):
		var path: String = sheet_path(prefix, pose)
		var texture: Texture2D = load_texture(path)
		if texture == null:
			missing.append(path)
		else:
			sheets[pose] = texture
	add_layer(LAYER_ID, sheets)
	frame_times = npc_frame_times(id)
	if not missing.is_empty() and not _warned.has("missing"):
		_warned["missing"] = true
		push_error("NpcVisual: art not imported yet: %s. Run `godot --headless --path . --import` once in this checkout (see docs/lanes/art.md)." % ", ".join(missing))

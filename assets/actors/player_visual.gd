## The player's `Visual` (art-pass-1 T10): the sheet set of the profile's preset, drawn as layers
## (body, bottom, shoes, top, hair), with the clothing colours as per-layer tints (no shader).
## Reads `GameState.player` (preset_id, top_color, bottom_color) and nothing else; the preset to sheet
## mapping is the art-owned `assets/characters/players.json` (`data/player/presets.json` is unchanged).
## Only the layers whose entry names a `tint` (bottom, top) take a profile colour. Body, shoes and hair keep
## `Color.WHITE`. The profile is checked each frame (a few string compares), so a colour changed by the
## opening flow shows at once and a preset change swaps the sheets.
## Feet: the frame is 16x32 at `anchor` (-8, -24), so its bottom is at +8, the cell's bottom edge.
## An unknown non-empty preset id warns once and shows the fallback preset; an empty id (no new_game yet)
## shows the fallback without a warning. Art not imported: one push_error, nothing is drawn.
## Frame counts come from each sheet (every layer of a preset and pose has the same width). Idle timing: the class
## default (0.5 s per frame) unless `players.json` `frame_times.<preset>` names per-pose timings, for example the
## art-quality sample's per-frame idle holds (D-202). Those are applied when the preset's layers are built and are
## validated by the base class (a malformed value falls back to its default seconds).
extends "res://assets/actors/visual.gd"

const SHEETS_PATH: String = "res://assets/characters/players.json"

static var _data: Dictionary = {}
static var _warned: Dictionary = {}

## Tests inject a profile here (any object with preset_id, top_color, bottom_color). null reads GameState.player.
var profile: Object = null

var _built_preset: String = ""
var _applied_key: String = ""


func _ready() -> void:
	super._ready()
	refresh_appearance()


func _process(delta: float) -> void:
	refresh_appearance()
	super._process(delta)


## The parsed `players.json` (loaded once).
static func sheets_data() -> Dictionary:
	if _data.is_empty():
		_data = read_json(SHEETS_PATH)
	return _data


## The preset id whose sheets are drawn for `preset_id` ("" and unknown ids give the fallback).
static func resolve_preset(preset_id: String) -> String:
	var data: Dictionary = sheets_data()
	var presets: Dictionary = data.get("presets", {})
	if presets.has(preset_id):
		return preset_id
	if not preset_id.is_empty() and not _warned.has(preset_id):
		_warned[preset_id] = true
		push_warning("PlayerVisual: no sheets for preset \"%s\", showing \"%s\"" % [preset_id, data.get("fallback", "")])
	return str(data.get("fallback", ""))


## The frame timings of `preset` (a resolved preset id): {"idle": 0.5} plus the preset's `frame_times` entry.
static func preset_frame_times(preset: String) -> Dictionary:
	var times: Dictionary = {POSE_IDLE: 0.5}
	var all: Variant = sheets_data().get("frame_times", {})
	var own: Variant = (all as Dictionary).get(preset, {}) if all is Dictionary else {}
	if own is Dictionary:
		for pose: Variant in own:
			times[str(pose)] = own[pose]
	return times


## The `res://` path of `layer` for `pose` of `preset` (a resolved preset id).
static func sheet_path(preset: String, layer: String, pose: String) -> String:
	var presets: Dictionary = sheets_data().get("presets", {})
	return "%s_%s_%s.png" % [presets.get(preset, ""), layer, pose]


## Reads the profile and brings the layers and tints in line with it. Cheap when nothing changed.
func refresh_appearance() -> void:
	var source: Object = profile if profile != null else GameState.player
	if source == null:
		return
	var key: String = "%s|%s|%s" % [source.preset_id, source.top_color, source.bottom_color]
	if key == _applied_key:
		return
	_applied_key = key
	var preset: String = resolve_preset(source.preset_id)
	if preset != _built_preset or get_layer_ids().is_empty():
		_build_layers(preset)
	var data: Dictionary = sheets_data()
	for entry: Dictionary in data.get("layers", []):
		var tint_key: String = str(entry.get("tint", ""))
		if tint_key.is_empty():
			continue
		var hex: Variant = source.get(tint_key)
		if hex is String:
			set_layer_tint(str(entry["id"]), Color.from_string(hex, Color.WHITE))


func _build_layers(preset: String) -> void:
	clear_layers()
	_built_preset = preset
	var data: Dictionary = sheets_data()
	var missing: Array[String] = []
	for entry: Dictionary in data.get("layers", []):
		var id: String = str(entry["id"])
		var sheets: Dictionary = {}
		for pose: String in data.get("poses", []):
			var path: String = sheet_path(preset, id, pose)
			var texture: Texture2D = load_texture(path)
			if texture == null:
				missing.append(path)
			else:
				sheets[pose] = texture
		add_layer(id, sheets)
	frame_times = preset_frame_times(preset)
	if not missing.is_empty() and not _warned.has("missing"):
		_warned["missing"] = true
		push_error("PlayerVisual: art not imported yet: %s. Run `godot --headless --path . --import` once in this checkout (see docs/lanes/art.md)." % ", ".join(missing))

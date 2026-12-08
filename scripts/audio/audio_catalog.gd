## AudioCatalog (audio-m1 T4): the validated audio data, `data/audio/audio.json`.
##
## A D-027 loader: it validates everything before it keeps anything, `push_error`s naming the file and
## the record, keeps every message in `get_errors()`, and skips only the invalid part (a bad music or
## sfx record is dropped, the rest still loads). A missing or unparsable file, or a wrong top-level
## shape, gives an EMPTY catalog and a message, never a crash. A file a record names must exist.
##
## Shape: `version` (1), `default_music` (a music id), `crossfade_s`, `cue_voices`, `step_voices`,
## `rules` {good_cooldown_s, encounter_window_s}, `music` {id: {path, volume_db, scenes[]}},
## `surfaces` {scene_id: sfx id of a `step` voice}, `sfx` {id: {paths[], volume_db, pitch_jitter,
## kind: menu|gameplay, voice: cue|step}}.
## Pure data: no nodes, no audio playback, no randomness (variants are chosen by the caller).
## Reference it as `const AudioCatalog := preload("res://scripts/audio/audio_catalog.gd")` (D-017).
extends RefCounted

const Self := preload("res://scripts/audio/audio_catalog.gd")

const DEFAULT_PATH: String = "res://data/audio/audio.json"
const VERSION: int = 1
const KINDS: Array[String] = ["menu", "gameplay"]
const VOICES: Array[String] = ["cue", "step"]
const MIN_DB: float = -40.0
const MAX_DB: float = 6.0
const MAX_PITCH_JITTER: float = 0.2
const MAX_CROSSFADE_S: float = 10.0
const DEFAULT_CROSSFADE_S: float = 1.2
const DEFAULT_CUE_VOICES: int = 4
const DEFAULT_STEP_VOICES: int = 2
const MAX_VOICES: int = 8

var _music: Dictionary = {}
var _sfx: Dictionary = {}
var _surfaces: Dictionary = {}
var _scene_music: Dictionary = {}
var _default_music: String = ""
var _crossfade_s: float = DEFAULT_CROSSFADE_S
var _cue_voices: int = DEFAULT_CUE_VOICES
var _step_voices: int = DEFAULT_STEP_VOICES
var _good_cooldown_s: float = 0.6
var _encounter_window_s: float = 2.0
var _errors: PackedStringArray = PackedStringArray()
var _source: String = ""


static func load_default() -> Self:
	return load_file(DEFAULT_PATH)


static func load_file(path: String) -> Self:
	var catalog := Self.new()
	catalog._source = path
	if not FileAccess.file_exists(path):
		catalog._report("%s: file not found" % path)
		return catalog
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		catalog._report("%s: not a JSON object" % path)
		return catalog
	catalog._build(parsed, path)
	return catalog


## Builds a catalog from already-parsed data (tests use this for bad records).
static func from_data(data: Variant, source: String = "<data>") -> Self:
	var catalog := Self.new()
	catalog._source = source
	if typeof(data) != TYPE_DICTIONARY:
		catalog._report("%s: not a JSON object" % source)
		return catalog
	catalog._build(data, source)
	return catalog


func get_errors() -> PackedStringArray:
	return _errors


func list_music_ids() -> Array[String]:
	var ids: Array[String] = []
	for id: String in _music:
		ids.append(id)
	ids.sort()
	return ids


func has_music(id: String) -> bool:
	return _music.has(id)


## {path, volume_db, scenes} or {} for an unknown id (a copy).
func get_music(id: String) -> Dictionary:
	return (_music[id] as Dictionary).duplicate(true) if _music.has(id) else {}


func list_sfx_ids() -> Array[String]:
	var ids: Array[String] = []
	for id: String in _sfx:
		ids.append(id)
	ids.sort()
	return ids


func has_sfx(id: String) -> bool:
	return _sfx.has(id)


## {paths, volume_db, pitch_jitter, kind, voice} or {} for an unknown id (a copy).
func get_sfx(id: String) -> Dictionary:
	return (_sfx[id] as Dictionary).duplicate(true) if _sfx.has(id) else {}


func get_default_music() -> String:
	return _default_music


## The music id claimed by a scene id, or "" when no music claims it.
func music_for_scene(scene_id: String) -> String:
	return _scene_music.get(scene_id, "")


## The step sfx id for a scene id, or "" when the scene has none.
func surface_for_scene(scene_id: String) -> String:
	return _surfaces.get(scene_id, "")


func get_crossfade_s() -> float:
	return _crossfade_s


func get_cue_voices() -> int:
	return _cue_voices


func get_step_voices() -> int:
	return _step_voices


func get_good_cooldown_s() -> float:
	return _good_cooldown_s


func get_encounter_window_s() -> float:
	return _encounter_window_s


func is_empty() -> bool:
	return _music.is_empty() and _sfx.is_empty()


func _build(data: Dictionary, source: String) -> void:
	var version: Variant = data.get("version", 0)
	if typeof(version) not in [TYPE_INT, TYPE_FLOAT] or int(version) != VERSION:  # the type first: int({}) is a script error
		_report("%s: version must be %d" % [source, VERSION])
		return
	_crossfade_s = _read_number(data, "crossfade_s", DEFAULT_CROSSFADE_S, 0.0, MAX_CROSSFADE_S, source)
	_cue_voices = int(_read_number(data, "cue_voices", DEFAULT_CUE_VOICES, 1.0, MAX_VOICES, source))
	_step_voices = int(_read_number(data, "step_voices", DEFAULT_STEP_VOICES, 1.0, MAX_VOICES, source))
	var rules: Variant = data.get("rules", {})
	if typeof(rules) == TYPE_DICTIONARY:
		_good_cooldown_s = _read_number(rules, "good_cooldown_s", 0.6, 0.0, 30.0, source + " rules")
		_encounter_window_s = _read_number(rules, "encounter_window_s", 2.0, 0.0, 30.0, source + " rules")
	else:
		_report("%s: \"rules\" must be an object" % source)
	_build_music(data.get("music", {}), source)
	_build_sfx(data.get("sfx", {}), source)
	_build_surfaces(data.get("surfaces", {}), source)
	var wanted: Variant = data.get("default_music", "")
	if typeof(wanted) == TYPE_STRING and _music.has(wanted):
		_default_music = wanted
	else:
		_report("%s: default_music %s is not a valid music id" % [source, str(wanted)])
		if not _music.is_empty():
			var ids: Array[String] = list_music_ids()
			_default_music = ids[0]


func _build_music(block: Variant, source: String) -> void:
	if typeof(block) != TYPE_DICTIONARY:
		_report("%s: \"music\" must be an object" % source)
		return
	for id: Variant in block:
		var where: String = "%s music \"%s\"" % [source, str(id)]
		var rec: Variant = block[id]
		if typeof(id) != TYPE_STRING or typeof(rec) != TYPE_DICTIONARY:
			_report("%s: must be an object keyed by a string id" % where)
			continue
		var path: String = str(rec.get("path", ""))
		if not _stream_exists(path):
			_report("%s: path \"%s\" does not exist or is not an audio resource" % [where, path])
			continue
		var db: float = _read_number(rec, "volume_db", 0.0, MIN_DB, MAX_DB, where)
		var scenes: Variant = rec.get("scenes", [])
		if typeof(scenes) != TYPE_ARRAY:
			_report("%s: scenes must be a list of scene ids" % where)
			continue
		var scene_ids: Array[String] = []
		var clash: bool = false
		for scene: Variant in scenes:
			if typeof(scene) != TYPE_STRING or str(scene).is_empty():
				_report("%s: a scene id must be a non-empty string" % where)
				clash = true
				break
			if _scene_music.has(scene) and _scene_music[scene] != id:
				_report("%s: scene \"%s\" is already claimed by music \"%s\"" % [where, scene, _scene_music[scene]])
				clash = true
				break
			scene_ids.append(scene)
		if clash:
			continue
		_music[id] = {"path": path, "volume_db": db, "scenes": scene_ids}
		for scene_id: String in scene_ids:
			_scene_music[scene_id] = id


func _build_sfx(block: Variant, source: String) -> void:
	if typeof(block) != TYPE_DICTIONARY:
		_report("%s: \"sfx\" must be an object" % source)
		return
	for id: Variant in block:
		var where: String = "%s sfx \"%s\"" % [source, str(id)]
		var rec: Variant = block[id]
		if typeof(id) != TYPE_STRING or typeof(rec) != TYPE_DICTIONARY:
			_report("%s: must be an object keyed by a string id" % where)
			continue
		var paths_in: Variant = rec.get("paths", [])
		if typeof(paths_in) != TYPE_ARRAY or (paths_in as Array).is_empty():
			_report("%s: paths must be a non-empty list" % where)
			continue
		var paths: Array[String] = []
		var missing: String = ""
		for p: Variant in paths_in:
			if typeof(p) != TYPE_STRING or not _stream_exists(p):
				missing = str(p)
				break
			paths.append(p)
		if missing != "":
			_report("%s: path \"%s\" does not exist or is not an audio resource" % [where, missing])
			continue
		var kind: String = str(rec.get("kind", ""))
		var voice: String = str(rec.get("voice", ""))
		if kind not in KINDS:
			_report("%s: kind must be one of %s, got \"%s\"" % [where, str(KINDS), kind])
			continue
		if voice not in VOICES:
			_report("%s: voice must be one of %s, got \"%s\"" % [where, str(VOICES), voice])
			continue
		var before: int = _errors.size()
		var db: float = _read_number(rec, "volume_db", 0.0, MIN_DB, MAX_DB, where)
		var jitter: float = _read_number(rec, "pitch_jitter", 0.0, 0.0, MAX_PITCH_JITTER, where)
		if _errors.size() != before:
			continue
		_sfx[id] = {"paths": paths, "volume_db": db, "pitch_jitter": jitter, "kind": kind, "voice": voice}


func _build_surfaces(block: Variant, source: String) -> void:
	if typeof(block) != TYPE_DICTIONARY:
		_report("%s: \"surfaces\" must be an object" % source)
		return
	for scene: Variant in block:
		var sfx_id: Variant = block[scene]
		var where: String = "%s surface \"%s\"" % [source, str(scene)]
		if typeof(scene) != TYPE_STRING or typeof(sfx_id) != TYPE_STRING or not _sfx.has(sfx_id):
			_report("%s: must name a known sfx id" % where)
			continue
		if _sfx[sfx_id]["voice"] != "step":
			_report("%s: sfx \"%s\" is not a step voice" % [where, sfx_id])
			continue
		_surfaces[scene] = sfx_id


## A number `key` of `rec` inside [lo, hi], else `fallback` and a message.
func _read_number(rec: Dictionary, key: String, fallback: float, lo: float, hi: float, where: String) -> float:
	if not rec.has(key):
		return fallback
	var value: Variant = rec[key]
	if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or float(value) < lo or float(value) > hi:
		_report("%s: %s must be a number in %s..%s, got %s" % [where, key, str(lo), str(hi), str(value)])
		return fallback
	return float(value)


static func _stream_exists(path: String) -> bool:
	return path.begins_with("res://") and ResourceLoader.exists(path, "AudioStream")


func _report(message: String) -> void:
	_errors.append(message)
	push_error("AudioCatalog: " + message)

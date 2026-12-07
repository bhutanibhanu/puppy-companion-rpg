## Presentational data for the puppy behavior FSM (puppy-m1): timings, emote text and describe
## text, loaded from data/puppy/behavior.json. All of it is provisional placeholder content
## (spec 01 §8: personality content is the design team's). Describe texts are short observations
## of visible behavior with "{name}" filled in, never numbers, odds or safety labels (spec 02 §7).
## A RefCounted, not an autoload (D-004). Reference it as
## `const BehaviorData := preload("res://scripts/puppy/behavior_data.gd")` (D-017).
##
## File shape: an object with four sections, each an object:
##   "timing":   {idle_delay_s, react_s, sniff_s, hop_px}  numbers, all > 0 (seconds; hop_px pixels)
##   "emotes":   {<every DOG_EMOTE_KINDS kind>}           non-empty strings (the emote text)
##   "describe": {<every DESCRIBE_KEYS key>}              non-empty strings, "{name}" templates
##   "kneel":    {"text": {...}, "cooling": {...}}        each an object keyed curious, cautious,
##               playful and default (KNEEL_KEYS): non-empty strings that contain "{name}". `text`
##               is the toast when the player kneels to reassure the puppy, `cooling` the toast
##               while the kneel is cooling down (puppy-m2, design §4.5).
## Keys starting with "_" (comments such as "_note", "_provisional") are allowed anywhere.
##
## Loading never crashes or half-applies (D-027). Each value is validated before it is used. A
## missing file, invalid JSON or a root that isn't an object, a missing or non-object section, a
## missing key, a wrong-typed value, a timing <= 0 or an empty string is push_error'ed naming the
## file and the key (e.g. "timing.react_s"), recorded in get_errors(), and only that key (or
## every key of a bad section, or everything for a bad file) keeps its built-in DEFAULTS value.
## The other keys from the file still load. Unknown keys are reported the same way and ignored.
##
## Accessors return copies of plain values. Unknown timing keys, emote kinds or describe keys
## push_warning and return 0.0 / "". The kneel accessors take a temperament id and fall back to the
## "default" entry for an unknown one. The static helpers validate temperament flavor values
## (`flavor.idle_action`, `flavor.reaction_emote` in data/puppy/temperaments.json) and fall back
## to FALLBACK_IDLE_ACTION / FALLBACK_REACTION_EMOTE when a value is missing or invalid. A
## temperament's reaction emote is one of FLAVOR_EMOTE_KINDS only: `happy` and `sleepy` are emote
## kinds (react(), get_emote(), is_dog_emote_kind()), not encounter cue emotes (is_emote_kind())
## and not temperament flavor (spec 08: no new temperament content).
## Deterministic: no RNG.
extends RefCounted

const Self := preload("res://scripts/puppy/behavior_data.gd")

const DEFAULT_PATH: String = "res://data/puppy/behavior.json"

## Valid `flavor.idle_action` values, and the one used when a temperament has none or a bad one.
const IDLE_ACTIONS: Array[String] = ["sniff", "stay_close", "hop"]
const FALLBACK_IDLE_ACTION: String = "stay_close"
## The original three emote kinds: what an encounter cue may name (EncounterDB validates its cue
## emotes through is_emote_kind(), so this stays the three).
const EMOTE_KINDS: Array[String] = ["curious", "excited", "uneasy"]
## Every emote kind the dog itself shows: react(), get_emote() and the "emotes" section. Adds
## `happy` and `sleepy` (puppy-m2).
const DOG_EMOTE_KINDS: Array[String] = ["curious", "excited", "uneasy", "happy", "sleepy"]
## The kinds a temperament's `flavor.reaction_emote` may name (the original three), and its fallback.
const FLAVOR_EMOTE_KINDS: Array[String] = ["curious", "excited", "uneasy"]
const FALLBACK_REACTION_EMOTE: String = "curious"
const TIMING_KEYS: Array[String] = ["idle_delay_s", "react_s", "sniff_s", "hop_px"]
const DESCRIBE_KEYS: Array[String] = [
	"follow", "idle_sniff", "idle_sniff_in_place", "idle_stay_close", "idle_hop", "idle",
	"react_curious", "react_excited", "react_uneasy", "held", "held_approach", "held_retreat",
	"idle_lie_down", "react_happy", "react_sleepy", "pose_lie_down", "pose_sit",
]
const SECTIONS: Array[String] = ["timing", "emotes", "describe", "kneel"]
## The two kneel lists, and the keys each holds: the three temperament ids plus the fallback entry.
const KNEEL_LISTS: Array[String] = ["text", "cooling"]
const KNEEL_KEYS: Array[String] = ["curious", "cautious", "playful", "default"]
const KNEEL_DEFAULT_KEY: String = "default"

## Built-in values for every key, the same as the shipped file. Used for any key the file
## doesn't provide validly.
const DEFAULTS: Dictionary = {
	"timing": {"idle_delay_s": 0.5, "react_s": 1.2, "sniff_s": 0.8, "hop_px": 3.0},
	"emotes": {"curious": "?", "excited": "!", "uneasy": "...", "happy": "<3", "sleepy": "z"},
	"describe": {
		"follow": "{name} trots along right behind you.",
		"idle_sniff": "{name} wanders a step away, nose to the ground.",
		"idle_sniff_in_place": "{name} sniffs the ground right where it stands.",
		"idle_stay_close": "{name} stays close by your feet, watching.",
		"idle_hop": "{name} bounces in place, tail wagging.",
		"idle": "{name} sits nearby, looking around.",
		"react_curious": "{name} tilts its head, ears perked.",
		"react_excited": "{name} perks up, tail going fast.",
		"react_uneasy": "{name} pauses, ears back, glancing at you.",
		"held": "{name} stays put.",
		"held_approach": "{name} takes a step forward.",
		"held_retreat": "{name} backs up a step.",
		"idle_lie_down": "{name} lies down, head on its paws.",
		"react_happy": "{name} wiggles happily, looking up at you.",
		"react_sleepy": "{name} yawns and blinks slowly.",
		"pose_lie_down": "{name} is lying down, resting.",
		"pose_sit": "{name} is sitting calmly, looking at you.",
	},
	"kneel": {
		"text": {
			"curious": "{name} sniffs your hand, then leans in.",
			"cautious": "{name} settles against your knee.",
			"playful": "{name} wiggles all over and licks your chin.",
			"default": "{name} leans against you.",
		},
		"cooling": {
			"curious": "{name} is calm and content for now.",
			"cautious": "{name} is calm and content for now.",
			"playful": "{name} is calm and content for now.",
			"default": "{name} is calm and content for now.",
		},
	},
}

var _values: Dictionary = DEFAULTS.duplicate(true)
var _errors: Array[String] = []


## Loads data/puppy/behavior.json.
static func load_default() -> Self:
	return load_file(DEFAULT_PATH)


## Loads the file at `path` (tests point this at fixtures). Never fails: problems are reported
## through push_error and get_errors(), and the affected keys keep their DEFAULTS values.
static func load_file(path: String) -> Self:
	var data: Self = new()
	data._load(path)
	return data


## Every validation message from loading, in order. Empty when the file is fully valid.
func get_errors() -> Array[String]:
	return _errors.duplicate()


## The timing `key` (one of TIMING_KEYS) as a float > 0, or 0.0 (with a warning) if unknown.
func get_timing(key: String) -> float:
	if not key in TIMING_KEYS:
		push_warning("BehaviorData: unknown timing \"%s\"" % key)
		return 0.0
	return _values["timing"][key]


## The emote text for `kind` (one of DOG_EMOTE_KINDS), or "" (with a warning) if unknown.
func get_emote(kind: String) -> String:
	if not is_dog_emote_kind(kind):
		push_warning("BehaviorData: unknown emote kind \"%s\"" % kind)
		return ""
	return _values["emotes"][kind]


## The raw describe template for `key` (one of DESCRIBE_KEYS), or "" (with a warning) if unknown.
func get_describe(key: String) -> String:
	if not key in DESCRIBE_KEYS:
		push_warning("BehaviorData: unknown describe key \"%s\"" % key)
		return ""
	return _values["describe"][key]


## The describe text for `key` with every "{name}" replaced by `dog_name`. "" if `key` is unknown.
func describe(key: String, dog_name: String) -> String:
	return get_describe(key).replace("{name}", dog_name)


## The kneel toast for the temperament `temperament_id` with "{name}" replaced by `dog_name`. An
## unknown or empty id gets the "default" entry.
func get_kneel_text(temperament_id: String, dog_name: String) -> String:
	return _kneel_line("text", temperament_id, dog_name)


## The toast for a kneel pressed during the cooldown (short, no numbers), by temperament as above.
func get_kneel_cooling(temperament_id: String, dog_name: String) -> String:
	return _kneel_line("cooling", temperament_id, dog_name)


func _kneel_line(list: String, temperament_id: String, dog_name: String) -> String:
	var lines: Dictionary = _values["kneel"][list]
	var key: String = temperament_id if temperament_id in KNEEL_KEYS else KNEEL_DEFAULT_KEY
	return String(lines[key]).replace("{name}", dog_name)


static func is_idle_action(value: Variant) -> bool:
	return value is String and value in IDLE_ACTIONS


## True for the original three kinds (EMOTE_KINDS), the ones an encounter cue may name.
static func is_emote_kind(value: Variant) -> bool:
	return value is String and value in EMOTE_KINDS


## True for every kind the dog can show (DOG_EMOTE_KINDS): the original three plus happy, sleepy.
static func is_dog_emote_kind(value: Variant) -> bool:
	return value is String and value in DOG_EMOTE_KINDS


## True for the kinds a temperament's `flavor.reaction_emote` may name (FLAVOR_EMOTE_KINDS).
static func is_flavor_emote_kind(value: Variant) -> bool:
	return value is String and value in FLAVOR_EMOTE_KINDS


## `flavor.idle_action` if it is a valid idle action, else FALLBACK_IDLE_ACTION.
static func flavor_idle_action(flavor: Dictionary) -> String:
	var value: Variant = flavor.get("idle_action")
	if is_idle_action(value):
		return value
	return FALLBACK_IDLE_ACTION


## `flavor.reaction_emote` if it is one of FLAVOR_EMOTE_KINDS, else FALLBACK_REACTION_EMOTE.
static func flavor_reaction_emote(flavor: Dictionary) -> String:
	var value: Variant = flavor.get("reaction_emote")
	if is_flavor_emote_kind(value):
		return value
	return FALLBACK_REACTION_EMOTE


func _load(path: String) -> void:
	var root: Variant = _read_root(path)
	if not root is Dictionary:
		return
	_check_unknown_keys(root, SECTIONS, path, "")
	_load_section(root, "timing", TIMING_KEYS, path)
	_load_section(root, "emotes", DOG_EMOTE_KINDS, path)
	_load_section(root, "describe", DESCRIBE_KEYS, path)
	_load_kneel(root, path)


## The parsed root object, or null after reporting why there is none.
func _read_root(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		_error(path, "(file)", "file not found")
		return null
	var json: JSON = JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		_error(path, "(file)", "invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()])
		return null
	if not json.data is Dictionary:
		_error(path, "(file)", "root is not a JSON object")
		return null
	return json.data


## Copies each valid value of `root[section]` over its default. Invalid, missing and unknown
## keys are reported. A missing or non-object section keeps all its defaults.
func _load_section(root: Dictionary, section: String, keys: Array[String], path: String) -> void:
	if not root.has(section):
		_error(path, section, "missing section (expected an object)")
		return
	var source: Variant = root[section]
	if not source is Dictionary:
		_error(path, section, "section has the wrong type (expected an object)")
		return
	_check_unknown_keys(source, keys, path, section + ".")
	for key: String in keys:
		var where: String = "%s.%s" % [section, key]
		if not source.has(key):
			_error(path, where, "missing key")
			continue
		var value: Variant = source[key]
		var is_timing: bool = section == "timing"
		var problem: String = _timing_problem(value) if is_timing else _text_problem(value)
		if not problem.is_empty():
			_error(path, where, problem)
			continue
		if is_timing:
			value = float(value)
		_values[section][key] = value


## Loads root["kneel"]: an object with a "text" and a "cooling" object, each keyed KNEEL_KEYS. A
## missing or non-object kneel, list or key is reported and keeps its default, the rest still load.
func _load_kneel(root: Dictionary, path: String) -> void:
	if not root.has("kneel"):
		_error(path, "kneel", "missing section (expected an object)")
		return
	var kneel: Variant = root["kneel"]
	if not kneel is Dictionary:
		_error(path, "kneel", "section has the wrong type (expected an object)")
		return
	_check_unknown_keys(kneel, KNEEL_LISTS, path, "kneel.")
	for list: String in KNEEL_LISTS:
		var list_where: String = "kneel." + list
		if not kneel.has(list):
			_error(path, list_where, "missing list (expected an object)")
			continue
		var source: Variant = kneel[list]
		if not source is Dictionary:
			_error(path, list_where, "has the wrong type (expected an object)")
			continue
		_check_unknown_keys(source, KNEEL_KEYS, path, list_where + ".")
		for key: String in KNEEL_KEYS:
			var where: String = "%s.%s" % [list_where, key]
			if not source.has(key):
				_error(path, where, "missing key")
				continue
			var problem: String = _text_problem(source[key])
			if problem.is_empty() and not String(source[key]).contains("{name}"):
				problem = "must contain \"{name}\""
			if not problem.is_empty():
				_error(path, where, problem)
				continue
			_values["kneel"][list][key] = source[key]


static func _timing_problem(value: Variant) -> String:
	if not (value is float or value is int):
		return "has the wrong type (expected a number)"
	if float(value) <= 0.0:
		return "must be > 0 (got %s)" % value
	return ""


static func _text_problem(value: Variant) -> String:
	if not value is String:
		return "has the wrong type (expected a string)"
	if value.strip_edges().is_empty():
		return "is an empty string"
	return ""


func _check_unknown_keys(source: Dictionary, allowed: Array[String], path: String, prefix: String) -> void:
	for key: Variant in source:
		var key_name: String = str(key)
		if not (key_name in allowed or key_name.begins_with("_")):
			_error(path, prefix + key_name, "unknown key (ignored)")


func _error(path: String, where: String, problem: String) -> void:
	var message: String = "BehaviorData: %s: %s: %s" % [path, where, problem]
	_errors.append(message)
	push_error(message)

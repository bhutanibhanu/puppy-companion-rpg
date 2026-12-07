## Tuning data for the puppy's needs rules (puppy-m2): stress and energy thresholds, the walking
## energy cost, discovery, kneel, recognition and homecoming numbers, loaded from
## data/puppy/needs.json. Every number is provisional (A-002, spec 04 §5) and nothing here is ever
## shown to the player as a number. A RefCounted, not an autoload (D-004). Reference it as
## `const NeedsData := preload("res://scripts/puppy/needs_data.gd")` (D-017). Modeled on
## BehaviorData (D-027). The pure rules that read it are PuppyNeeds (scripts/puppy/puppy_needs.gd).
##
## File shape: an object with six sections, each an object (design §4.1):
##   "thresholds":  {stress_high, stress_clear, energy_low, energy_clear}   numbers in 0..100
##                  stress_clear <= stress_high and energy_clear >= energy_low (hysteresis)
##   "energy":      {walk_cost_per_step, outdoor_scenes, lie_down_after_s}
##                  walk_cost_per_step number in 0..100, outdoor_scenes an array of non-empty
##                  strings (may be empty), lie_down_after_s number > 0 (seconds)
##   "discovery":   {go_confidence_min, confidence_gain, watch_s, max_total_s}
##                  go_confidence_min and confidence_gain numbers in 0..100, max_total_s > 0,
##                  watch_s an object {<temperament id>: number >= 0 (seconds)}
##   "kneel":       {stress_relief, bond_scale, cooldown_s, range_cells, feedback_every_s}
##                  stress_relief in 0..100, bond_scale >= 0, cooldown_s and feedback_every_s > 0,
##                  range_cells an integer >= 1
##   "recognition": {radius_cells, rearm_s, scan_every_s}   integer >= 1, then numbers > 0
##   "homecoming":  {max_steps}                              integer >= 1
## Keys starting with "_" (comments such as "_note", "_provisional") are allowed anywhere.
## Temperament ids in watch_s are snake_case (a-z, 0-9, single underscores, starting with a
## letter). The built-in ids are curious, playful and cautious. A file may add other valid ids.
## Whole-number values may be written as 8 or 8.0 in JSON, and integer keys read back as ints.
##
## Loading never crashes or half-applies (D-027). Each value is validated before it is used. A
## missing file, invalid JSON or a root that isn't an object is push_error'ed naming the file and
## everything keeps its built-in DEFAULTS value. Otherwise a missing or non-object section, a
## missing key, a wrong-typed value or an out-of-range value is push_error'ed naming the file and
## the dotted key (e.g. "thresholds.stress_high"), recorded in get_errors(), and only that key (or
## every key of a bad section) keeps its DEFAULTS value. The other keys still load. A
## watch_s entry with a bad id or value is reported and skipped (a built-in id keeps its default).
## Two cross-key rules: if stress_clear > stress_high, stress_clear falls back to its default, and
## if that still breaks the rule, stress_high falls back too. energy_clear < energy_low works the
## same way (energy_clear first, then energy_low). Unknown keys are reported and ignored.
## Deterministic: no RNG.
##
## API (accessors return copies of plain values; an unknown key push_warns and returns 0.0, or
## [] / {} / "" for the other shapes):
##   NeedsData.load_default() / load_file(path) / from_data(dict, source) / get_errors()
##   get_threshold(key) -> float            key in THRESHOLD_KEYS
##   get_energy(key) -> float               key in ENERGY_NUMBER_KEYS (walk_cost_per_step, lie_down_after_s)
##   get_outdoor_scenes() -> Array[String]
##   get_discovery(key) -> float            key in DISCOVERY_NUMBER_KEYS (go_confidence_min, confidence_gain, max_total_s)
##   get_watch_s(temperament_id) -> float   -1.0 (with a warning) for an id with no entry
##   has_watch_s(temperament_id) -> bool
##   get_watch_s_all() -> Dictionary        {id: float}
##   get_kneel(key) -> Variant              key in KNEEL_KEYS (float, range_cells is an int)
##   get_recognition(key) -> Variant        key in RECOGNITION_KEYS (radius_cells is an int, the rest floats)
##   get_homecoming(key) -> int             key "max_steps"
extends RefCounted

const Self := preload("res://scripts/puppy/needs_data.gd")

const DEFAULT_PATH: String = "res://data/puppy/needs.json"

const THRESHOLD_KEYS: Array[String] = ["stress_high", "stress_clear", "energy_low", "energy_clear"]
const ENERGY_NUMBER_KEYS: Array[String] = ["walk_cost_per_step", "lie_down_after_s"]
const DISCOVERY_NUMBER_KEYS: Array[String] = ["go_confidence_min", "confidence_gain", "max_total_s"]
const KNEEL_KEYS: Array[String] = ["stress_relief", "bond_scale", "cooldown_s", "range_cells", "feedback_every_s"]
const RECOGNITION_KEYS: Array[String] = ["radius_cells", "rearm_s", "scan_every_s"]
const HOMECOMING_KEYS: Array[String] = ["max_steps"]
const SECTIONS: Array[String] = ["thresholds", "energy", "discovery", "kneel", "recognition", "homecoming"]

## Per-section key lists the loader walks (watch_s and outdoor_scenes have their own handling).
const SECTION_KEYS: Dictionary = {
	"thresholds": ["stress_high", "stress_clear", "energy_low", "energy_clear"],
	"energy": ["walk_cost_per_step", "outdoor_scenes", "lie_down_after_s"],
	"discovery": ["go_confidence_min", "confidence_gain", "watch_s", "max_total_s"],
	"kneel": ["stress_relief", "bond_scale", "cooldown_s", "range_cells", "feedback_every_s"],
	"recognition": ["radius_cells", "rearm_s", "scan_every_s"],
	"homecoming": ["max_steps"],
}

## How each numeric key is validated. "pct" is a number in 0..100, "pos" a number > 0, "nonneg"
## a number >= 0, "posint" an integer >= 1. Keys not listed (outdoor_scenes, watch_s) are special.
const KINDS: Dictionary = {
	"thresholds.stress_high": "pct",
	"thresholds.stress_clear": "pct",
	"thresholds.energy_low": "pct",
	"thresholds.energy_clear": "pct",
	"energy.walk_cost_per_step": "pct",
	"energy.lie_down_after_s": "pos",
	"discovery.go_confidence_min": "pct",
	"discovery.confidence_gain": "pct",
	"discovery.max_total_s": "pos",
	"kneel.stress_relief": "pct",
	"kneel.bond_scale": "nonneg",
	"kneel.cooldown_s": "pos",
	"kneel.range_cells": "posint",
	"kneel.feedback_every_s": "pos",
	"recognition.radius_cells": "posint",
	"recognition.rearm_s": "pos",
	"recognition.scan_every_s": "pos",
	"homecoming.max_steps": "posint",
}

## Built-in values for every key, the same as the shipped file. Used for any key the file
## doesn't provide validly.
const DEFAULTS: Dictionary = {
	"thresholds": {"stress_high": 50.0, "stress_clear": 40.0, "energy_low": 30.0, "energy_clear": 40.0},
	"energy": {"walk_cost_per_step": 0.15, "outdoor_scenes": ["neighborhood"], "lie_down_after_s": 2.5},
	"discovery": {
		"go_confidence_min": 40.0,
		"confidence_gain": 2.0,
		"watch_s": {"curious": 0.0, "playful": 0.4, "cautious": 1.5},
		"max_total_s": 6.0,
	},
	"kneel": {
		"stress_relief": 8.0,
		"bond_scale": 1.0,
		"cooldown_s": 20.0,
		"range_cells": 2,
		"feedback_every_s": 4.0,
	},
	"recognition": {"radius_cells": 3, "rearm_s": 30.0, "scan_every_s": 0.5},
	"homecoming": {"max_steps": 8},
}

var _values: Dictionary = DEFAULTS.duplicate(true)
var _errors: Array[String] = []


## Loads data/puppy/needs.json.
static func load_default() -> Self:
	return load_file(DEFAULT_PATH)


## Loads the file at `path` (tests point this at fixtures). Never fails: problems are reported
## through push_error and get_errors(), and the affected keys keep their DEFAULTS values.
static func load_file(path: String) -> Self:
	var data: Self = new()
	var root: Variant = data._read_root(path)
	if root is Dictionary:
		data._apply(root, path)
	return data


## Validates an already parsed root object. `source` names it in error messages (a path, or a
## label such as "test fixture"). Same rules and fallbacks as load_file.
static func from_data(root: Dictionary, source: String) -> Self:
	var data: Self = new()
	data._apply(root, source)
	return data


## Every validation message from loading, in order. Empty when the file is fully valid.
func get_errors() -> Array[String]:
	return _errors.duplicate()


## The thresholds value for `key` (one of THRESHOLD_KEYS), 0..100.
func get_threshold(key: String) -> float:
	return _number("thresholds", THRESHOLD_KEYS, key)


## The energy number for `key` (one of ENERGY_NUMBER_KEYS).
func get_energy(key: String) -> float:
	return _number("energy", ENERGY_NUMBER_KEYS, key)


## The scene ids where walking costs Energy, a fresh array.
func get_outdoor_scenes() -> Array[String]:
	var scenes: Array[String] = []
	for scene: String in _values["energy"]["outdoor_scenes"]:
		scenes.append(scene)
	return scenes


## The discovery number for `key` (one of DISCOVERY_NUMBER_KEYS).
func get_discovery(key: String) -> float:
	return _number("discovery", DISCOVERY_NUMBER_KEYS, key)


## Seconds the puppy watches before going, for `temperament_id`. -1.0 (with a warning) if the id
## has no entry; use has_watch_s to test first.
func get_watch_s(temperament_id: String) -> float:
	var table: Dictionary = _values["discovery"]["watch_s"]
	if not table.has(temperament_id):
		push_warning("NeedsData: no discovery.watch_s entry for temperament \"%s\"" % temperament_id)
		return -1.0
	return table[temperament_id]


func has_watch_s(temperament_id: String) -> bool:
	return _values["discovery"]["watch_s"].has(temperament_id)


## A copy of the whole watch_s table, {temperament id: seconds}.
func get_watch_s_all() -> Dictionary:
	return _values["discovery"]["watch_s"].duplicate()


## The kneel value for `key` (one of KNEEL_KEYS). `range_cells` is an int, the rest are floats.
func get_kneel(key: String) -> Variant:
	return _number("kneel", KNEEL_KEYS, key)


## The recognition value for `key` (one of RECOGNITION_KEYS). `radius_cells` is an int.
func get_recognition(key: String) -> Variant:
	return _number("recognition", RECOGNITION_KEYS, key)


## The homecoming value for `key` (only "max_steps"), an int >= 1.
func get_homecoming(key: String) -> int:
	return int(_number("homecoming", HOMECOMING_KEYS, key))


## True for a snake_case id: a-z start, then a-z, 0-9, and single underscores between parts.
static func is_snake_case(value: Variant) -> bool:
	if not value is String or value.is_empty():
		return false
	var re: RegEx = RegEx.new()
	re.compile("^[a-z][a-z0-9]*(_[a-z0-9]+)*$")
	return re.search(value) != null


func _number(section: String, keys: Array[String], key: String) -> Variant:
	if not key in keys:
		push_warning("NeedsData: unknown %s key \"%s\"" % [section, key])
		return 0.0
	return _values[section][key]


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


func _apply(root: Dictionary, source: String) -> void:
	_check_unknown_keys(root, SECTIONS, source, "")
	for section: String in SECTIONS:
		_load_section(root, section, source)
	_check_pair(source, "stress_clear", "stress_high", "stress_clear")
	_check_pair(source, "energy_low", "energy_clear", "energy_clear")


## Copies each valid value of `root[section]` over its default. Invalid, missing and unknown keys
## are reported. A missing or non-object section keeps all its defaults.
func _load_section(root: Dictionary, section: String, source: String) -> void:
	if not root.has(section):
		_error(source, section, "missing section (expected an object)")
		return
	var table: Variant = root[section]
	if not table is Dictionary:
		_error(source, section, "section has the wrong type (expected an object)")
		return
	var keys: Array = SECTION_KEYS[section]
	_check_unknown_keys(table, keys, source, section + ".")
	for key: String in keys:
		var where: String = "%s.%s" % [section, key]
		if not table.has(key):
			_error(source, where, "missing key")
			continue
		var value: Variant = table[key]
		if key == "outdoor_scenes":
			_load_outdoor_scenes(value, source, where)
		elif key == "watch_s":
			_load_watch_s(value, source, where)
		else:
			var problem: String = _number_problem(value, KINDS[where])
			if not problem.is_empty():
				_error(source, where, problem)
				continue
			_values[section][key] = int(value) if KINDS[where] == "posint" else float(value)


func _load_outdoor_scenes(value: Variant, source: String, where: String) -> void:
	if not value is Array:
		_error(source, where, "has the wrong type (expected an array of scene ids)")
		return
	var scenes: Array[String] = []
	for i: int in range(value.size()):
		var scene: Variant = value[i]
		if not scene is String or scene.strip_edges().is_empty():
			_error(source, where, "entry %d must be a non-empty string; ignoring the whole list" % i)
			return
		scenes.append(scene)
	_values["energy"]["outdoor_scenes"] = scenes


## Valid entries replace or add to the defaults. A bad entry is reported and skipped, so a
## built-in id keeps its default.
func _load_watch_s(value: Variant, source: String, where: String) -> void:
	if not value is Dictionary:
		_error(source, where, "has the wrong type (expected an object of temperament id to seconds)")
		return
	var table: Dictionary = _values["discovery"]["watch_s"]
	for id: Variant in value:
		var id_name: String = str(id)
		if id_name.begins_with("_"):
			continue
		var entry: String = "%s.%s" % [where, id_name]
		if not is_snake_case(id):
			_error(source, entry, "temperament id must be snake_case")
			continue
		var problem: String = _number_problem(value[id], "nonneg")
		if not problem.is_empty():
			_error(source, entry, problem)
			continue
		table[id_name] = float(value[id])
	for id: String in DEFAULTS["discovery"]["watch_s"]:
		if not value.has(id):
			_error(source, "%s.%s" % [where, id], "missing key")


## "" when `value` fits `kind`, else the problem text.
static func _number_problem(value: Variant, kind: String) -> String:
	if not (value is float or value is int):
		return "has the wrong type (expected a number)"
	var n: float = float(value)
	match kind:
		"pct":
			if n < 0.0 or n > 100.0:
				return "must be within 0..100 (got %s)" % value
		"pos":
			if n <= 0.0:
				return "must be > 0 (got %s)" % value
		"nonneg":
			if n < 0.0:
				return "must be >= 0 (got %s)" % value
		"posint":
			if n < 1.0 or n != floorf(n):
				return "must be a whole number >= 1 (got %s)" % value
	return ""


## Hysteresis ordering: `low` must be <= `high` in thresholds (stress_clear <= stress_high, and
## energy_low <= energy_clear). On a violation `dependent` (stress_clear, energy_clear) is
## reported and reset to its default, then `other` too if the pair is still broken.
func _check_pair(source: String, low: String, high: String, dependent: String) -> void:
	var table: Dictionary = _values["thresholds"]
	if table[low] <= table[high]:
		return
	_error(source, "thresholds." + dependent, "breaks hysteresis (%s must be <= %s)" % [low, high])
	table[dependent] = DEFAULTS["thresholds"][dependent]
	if table[low] > table[high]:
		var other: String = high if dependent == low else low
		_error(source, "thresholds." + other, "still breaks hysteresis with the default %s; using its default" % dependent)
		table[other] = DEFAULTS["thresholds"][other]


func _check_unknown_keys(table: Dictionary, allowed: Array, source: String, prefix: String) -> void:
	for key: Variant in table:
		var key_name: String = str(key)
		if not (key_name in allowed or key_name.begins_with("_")):
			_error(source, prefix + key_name, "unknown key (ignored)")


func _error(source: String, where: String, problem: String) -> void:
	var message: String = "NeedsData: %s: %s: %s" % [source, where, problem]
	_errors.append(message)
	push_error(message)

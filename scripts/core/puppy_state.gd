## Central puppy state (spec 01 §2C, spec 02 §11): identity, five float stats, and health.
## RefCounted with no autoload or scene-tree dependency, so it runs headless (DECISIONS D-014).
## GameState (T4) owns one instance and forwards `stat_changed`.
## Stat start values and min/max bounds come from data/balance/puppy.json, which is provisional
## (DECISIONS A-002, OPEN_QUESTIONS OQ-G1). Deterministic: no RNG.
## Reference it as `const PuppyState := preload("res://scripts/core/puppy_state.gd")`, not by a
## class_name (DECISIONS D-017).
extends RefCounted

const Self := preload("res://scripts/core/puppy_state.gd")

## Emitted once per stat whose value actually changed (never for a change of 0, e.g. a delta
## fully absorbed by clamping). Not emitted by from_dict().
signal stat_changed(stat: String, old_value: float, new_value: float)

enum Health { HEALTHY, INJURED }

const BALANCE_PATH: String = "res://data/balance/puppy.json"
## Stat ids, in a fixed order.
const STATS: Array[String] = ["bond", "confidence", "social_comfort", "energy", "stress"]
## Per-stat values used when the balance file or a stat entry is missing or invalid.
const FALLBACK_STAT: Dictionary = {"start": 0.0, "min": 0.0, "max": 100.0}

var name: String = ""
var breed_id: String = ""
var fur_id: String = ""
var temperament_id: String = ""
var health: Health = Health.HEALTHY

## Stat properties. Assigning one goes through set_stat(), so it clamps and emits stat_changed.
var bond: float:
	get: return _values["bond"]
	set(value): set_stat("bond", value)
var confidence: float:
	get: return _values["confidence"]
	set(value): set_stat("confidence", value)
var social_comfort: float:
	get: return _values["social_comfort"]
	set(value): set_stat("social_comfort", value)
var energy: float:
	get: return _values["energy"]
	set(value): set_stat("energy", value)
var stress: float:
	get: return _values["stress"]
	set(value): set_stat("stress", value)

var _values: Dictionary = {}  # stat -> current value
var _start: Dictionary = {}  # stat -> start value (from balance)
var _min: Dictionary = {}
var _max: Dictionary = {}


func _init() -> void:
	for stat in STATS:
		_set_bounds(stat, FALLBACK_STAT["start"], FALLBACK_STAT["min"], FALLBACK_STAT["max"])


## Creates a puppy whose stats start and are bounded by the balance file at `path`.
## A missing or invalid file (or stat entry) logs an error naming the path and falls back to
## FALLBACK_STAT for the affected stats.
static func from_balance(path: String = BALANCE_PATH) -> Self:
	var puppy: Self = new()
	var parsed: Variant = null
	if FileAccess.file_exists(path):
		parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	var section: Variant = parsed.get("stats") if parsed is Dictionary else null
	if not section is Dictionary:
		push_error("PuppyState: cannot read a \"stats\" object from %s, using fallback stats" % path)
		return puppy
	for stat in STATS:
		var entry: Variant = section.get(stat)
		if not (entry is Dictionary and _is_number(entry.get("start")) and _is_number(entry.get("min"))
				and _is_number(entry.get("max")) and entry["min"] <= entry["max"]):
			push_error("PuppyState: invalid or missing stat \"%s\" in %s, using fallback" % [stat, path])
			continue
		puppy._set_bounds(stat, entry["start"], entry["min"], entry["max"])
	return puppy


func get_stat(stat: String) -> float:
	return _values.get(stat, 0.0)


func get_min(stat: String) -> float:
	return _min.get(stat, 0.0)


func get_max(stat: String) -> float:
	return _max.get(stat, 0.0)


## Adds each delta to its stat, clamped to the stat's bounds. Returns {stat: actual change} for
## stats that actually changed. A stat whose change is 0 (e.g. fully clamped) is absent.
## Unknown stat keys and non-numeric deltas are ignored with a warning.
func apply(deltas: Dictionary) -> Dictionary:
	var changes: Dictionary = {}
	for key: Variant in deltas:
		var stat: String = str(key)
		if not _values.has(stat):
			push_warning("PuppyState.apply: unknown stat \"%s\" ignored" % stat)
			continue
		var delta: Variant = deltas[key]
		if not _is_number(delta):
			push_warning("PuppyState.apply: non-numeric delta %s for \"%s\" ignored" % [var_to_str(delta), stat])
			continue
		var actual: float = set_stat(stat, _values[stat] + float(delta))
		if actual != 0.0:
			changes[stat] = changes.get(stat, 0.0) + actual
	return changes


## Sets `stat` to `value` clamped to its bounds, emits stat_changed if it changed, and returns
## the actual change. Unknown stats are ignored with a warning and return 0.
func set_stat(stat: String, value: float) -> float:
	if not _values.has(stat):
		push_warning("PuppyState.set_stat: unknown stat \"%s\" ignored" % stat)
		return 0.0
	var old_value: float = _values[stat]
	var new_value: float = clampf(value, _min[stat], _max[stat])
	if new_value == old_value:
		return 0.0
	_values[stat] = new_value
	stat_changed.emit(stat, old_value, new_value)
	return new_value - old_value


## Save shape: identity strings, "health" as "HEALTHY"/"INJURED", "stats" {stat: float}.
## Bounds are balance data, not state, so they are not included.
func to_dict() -> Dictionary:
	return {
		"name": name,
		"breed_id": breed_id,
		"fur_id": fur_id,
		"temperament_id": temperament_id,
		"health": Health.keys()[health],
		"stats": _values.duplicate(),
	}


## Restores state from a to_dict() dictionary. Starts from defaults (empty identity, HEALTHY,
## balance start values), so missing keys keep those defaults. Stats are clamped to the current
## bounds. Wrong-typed values, unknown stats and unknown health log a warning and keep the
## default. Does not emit stat_changed: listeners re-read after a load.
func from_dict(data: Dictionary) -> void:
	name = _read_string(data, "name")
	breed_id = _read_string(data, "breed_id")
	fur_id = _read_string(data, "fur_id")
	temperament_id = _read_string(data, "temperament_id")
	health = Health.HEALTHY
	if data.has("health"):
		var health_name: Variant = data["health"]
		if health_name is String and Health.has(health_name):
			health = Health[health_name]
		else:
			push_warning("PuppyState.from_dict: unknown health %s, using HEALTHY" % var_to_str(health_name))
	for stat in STATS:
		_values[stat] = _start[stat]
	var stats: Variant = data.get("stats", {})
	if not stats is Dictionary:
		push_warning("PuppyState.from_dict: \"stats\" is not a dictionary, using start values")
		return
	for key: Variant in stats:
		var stat: String = str(key)
		if not _values.has(stat) or not _is_number(stats[key]):
			push_warning("PuppyState.from_dict: ignoring stat \"%s\" = %s" % [stat, var_to_str(stats[key])])
			continue
		_values[stat] = clampf(float(stats[key]), _min[stat], _max[stat])


func _set_bounds(stat: String, start: float, lo: float, hi: float) -> void:
	_min[stat] = lo
	_max[stat] = hi
	_start[stat] = clampf(start, lo, hi)
	_values[stat] = _start[stat]


func _read_string(data: Dictionary, key: String) -> String:
	var value: Variant = data.get(key, "")
	if value is String:
		return value
	push_warning("PuppyState.from_dict: \"%s\" is not a string, using \"\"" % key)
	return ""


static func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT

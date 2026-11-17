## Encounter data loader and validator (encounter-emma-cooper T2; design §5.1, §5.8; DECISIONS
## D-027, A-022). Reads data/encounters/emma_cooper/encounter.json (ids, Cooper, the cue and
## observation table, menus) and tuning.json (every number). A RefCounted, not an autoload (D-004).
## Reference it as `const EncounterDB := preload("res://scripts/encounter/encounter_db.gd")` (D-017).
##
## Constructors (static, all return an EncounterDB, none ever fails):
##   load_default()                           the two shipped files (DEFAULT_ENCOUNTER, DEFAULT_TUNING)
##   load_files(encounter_path, tuning_path)  the given files
##   from_data(encounter, tuning, source = "<data>")  two parsed objects. `source` stands in for
##                                            the file name in messages.
## Keys starting with "_" are comments at every level and are ignored.
##
## encounter.json:
##   encounter_id      "emma_cooper" (ENCOUNTER_ID)
##   npc               non-empty String (the npc record id, "emma")
##   dog               {name: non-empty String, temperament: a temperaments.json id, color: "#rrggbb"}
##   outcomes          exactly OUTCOMES (S1), in that order
##   tags              exactly TAGS (S9), in that order
##   cooper_states     {CALM, EXCITED, PULLING, SETTLED, GREETING: {emote, move}}
##   puppy_tiers       {tier_0, tier_1, tier_2: {emote, move}}. emote is an emote kind, "" or (a
##                     tier with temperament styles) {<temperament id or "default">: kind}, with
##                     "default" required. move is "none" or "retreat".
##   distance_phrases  {observation, approach, close: non-empty String, no digit}
##   observations      Array of {id, who: "puppy"|"cooper", state, zone?, cue: {emote, move}, line}.
##                     state is a Cooper state (who cooper) or a puppy tier key (who puppy).
##                     zone is observation, approach or close. Ids are unique. The line is a
##                     non-empty String with no digit (spec 02 §7).
##   menus             {continue, give_room, ask_owner, end, keep_watching, say_hi, watch_here,
##                     goodbye: {label: non-empty String}}
## An emote is a BehaviorData emote kind ("curious", "excited", "uneasy") or "". A cue move is one
## of MOVES: none, approach, retreat, still.
## There is NO word filter (owner decision, checkpoint 2): text is never rejected for the words it
## contains, only observation lines and distance phrases for a digit.
##
## tuning.json: the sections and keys in TUNING_SCHEMA (zones, staging, leave_radius,
## observe_range, tiers, pressure, timings, camera) plus `consequences`: one {stat: number} per outcome
## id and OUTCOME_RECOVERED, with stat names from PuppyState.STATS. Ints stay ints, timings are
## floats. Zones must satisfy observation_min > approach_max >= approach_min > close_max >= 1, and
## the pressure limits min_limit <= overwhelm_limit_tier2 <= overwhelm_limit.
##
## Validation (D-027): every problem is push_error'ed and recorded in get_errors() as
## "<file>: <record>: <problem>". A missing file, invalid JSON, a wrong root type, an unknown or
## missing key all count. Only the invalid part is skipped:
##  - encounter: each header field, each Cooper state, each puppy tier, each distance phrase, each
##    menu entry and each observation row stands alone. An invalid one is not loaded and its
##    accessor leaves it out (a bad id field reads as "", a bad list as []).
##  - tuning: the numbers are read together, so ANY problem drops the whole tuning (get_tuning
##    finds nothing, never a half-applied set).
## is_valid() is true only when there was no error at all.
##
## Queries (all return copies): get_encounter_id(), get_npc_id(), get_dog(), get_outcomes(),
## get_tags(), get_tuning(name) (a section, or a scalar such as "leave_radius"; null with a
## warning when unknown), has_tuning(name), get_consequence(outcome_id), get_observations(),
## get_cooper_states(), get_puppy_tiers(), get_distance_phrases(), get_menus(), get_errors(),
## is_valid().
## Deterministic: no RNG, no autoload or UI access.
extends RefCounted

const Self := preload("res://scripts/encounter/encounter_db.gd")
const PuppyState := preload("res://scripts/core/puppy_state.gd")
const BehaviorData := preload("res://scripts/puppy/behavior_data.gd")
const ContentDB := preload("res://scripts/core/content_db.gd")

const DEFAULT_ENCOUNTER: String = "res://data/encounters/emma_cooper/encounter.json"
const DEFAULT_TUNING: String = "res://data/encounters/emma_cooper/tuning.json"

const ENCOUNTER_ID: String = "emma_cooper"
const OUTCOMES: Array[String] = ["POSITIVE_GREETING", "CALM_OBSERVATION", "SUCCESSFUL_INTERVENTION",
		"OVERWHELMED", "DECLINED"]
## The consequence key used instead of OVERWHELMED when the player recovered.
const OUTCOME_RECOVERED: String = "OVERWHELMED_RECOVERED"
const TAGS: Array[String] = ["asked_questions", "observed_first", "declined_politely",
		"watched_from_distance", "approached_gradually", "noticed_discomfort", "stepped_back",
		"asked_owner", "ended_early", "pushed_past_discomfort", "recovered", "greeted", "walked_away"]
const COOPER_STATES: Array[String] = ["CALM", "EXCITED", "PULLING", "SETTLED", "GREETING"]
const PUPPY_TIERS: Array[String] = ["tier_0", "tier_1", "tier_2"]
const ZONES: Array[String] = ["observation", "approach", "close"]
const MOVES: Array[String] = ["none", "approach", "retreat", "still"]
const PUPPY_MOVES: Array[String] = ["none", "retreat"]
const WHO: Array[String] = ["puppy", "cooper"]
const MENU_IDS: Array[String] = ["continue", "give_room", "ask_owner", "end", "keep_watching",
		"say_hi", "watch_here", "goodbye"]
const DEFAULT_TEMPERAMENT_KEY: String = "default"
const ENCOUNTER_KEYS: Array[String] = ["encounter_id", "npc", "dog", "outcomes", "tags",
		"cooper_states", "puppy_tiers", "distance_phrases", "observations", "menus"]
const OBSERVATION_KEYS: Array[String] = ["id", "who", "state", "zone", "cue", "line"]
const CUE_KEYS: Array[String] = ["emote", "move"]
const DOG_KEYS: Array[String] = ["name", "temperament", "color"]

## [kind, min, max]. kind "int" needs a whole number, "float" any number, both within min..max
## (float timings must be > 0, see _number).
const TUNING_SCHEMA: Dictionary = {
	"zones": {
		"observation_min": ["int", 2, 100], "approach_min": ["int", 2, 100],
		"approach_max": ["int", 2, 100], "close_max": ["int", 1, 100],
	},
	"staging": {
		"walk_max": ["int", 1, 100], "observe_min": ["int", 1, 100], "staging_margin": ["int", 0, 100],
		"lead_reach": ["int", 1, 100], "back_room": ["int", 1, 100],
		"step_back_cells": ["int", 1, 100], "retreat_steps": ["int", 1, 100],
	},
	"leave_radius": ["int", 1, 1000],
	"observe_range": ["int", 1, 1000],
	"tiers": {
		"stress_gte": ["float", 0, 100], "confidence_lte": ["float", 0, 100],
		"social_comfort_lte": ["float", 0, 100], "energy_lte": ["float", 0, 100],
		"tier_cap": ["int", 1, 2],
	},
	"pressure": {
		"overwhelm_limit": ["int", 1, 100], "overwhelm_limit_tier2": ["int", 1, 100],
		"min_limit": ["int", 1, 100], "continue_pressure": ["int", 1, 100],
		"give_room_relief": ["int", 0, 100], "ask_owner_relief": ["int", 0, 100],
	},
	"timings": {
		"retry_s": ["float", 0.0, 3600.0], "step_retry_max": ["int", 1, 100],
		"settle_timeout_s": ["float", 0.0, 3600.0], "cooper_start_steps": ["int", 1, 100],
		"react_repeat_s": ["float", 0.0, 3600.0], "lock_budget_s": ["float", 0.0, 3600.0],
		"cooper_surge_steps": ["int", 0, 100],
	},
	"camera": {
		"fit_margin_px": ["int", 0, 1000],
	},
}
const TUNING_KEYS: Array[String] = ["zones", "staging", "leave_radius", "observe_range", "tiers",
		"pressure", "timings", "camera", "consequences"]
const STAT_DELTA_LIMIT: float = 100.0

var _encounter_id: String = ""
var _npc_id: String = ""
var _dog: Dictionary = {}
var _outcomes: Array[String] = []
var _tags: Array[String] = []
var _cooper_states: Dictionary = {}
var _puppy_tiers: Dictionary = {}
var _distance_phrases: Dictionary = {}
var _observations: Array[Dictionary] = []
var _menus: Dictionary = {}
var _tuning: Dictionary = {}
var _errors: PackedStringArray = []
var _temperament_ids: Array[String] = []
var _temperaments_read: bool = false


# --- Constructors ---

static func load_default() -> Self:
	return load_files(DEFAULT_ENCOUNTER, DEFAULT_TUNING)


static func load_files(encounter_path: String, tuning_path: String) -> Self:
	var db: Self = new()
	var encounter: Variant = db._read_json(encounter_path)
	if encounter != null:
		db._load_encounter(encounter, encounter_path)
	var tuning: Variant = db._read_json(tuning_path)
	if tuning != null:
		db._load_tuning(tuning, tuning_path)
	return db


static func from_data(encounter: Variant, tuning: Variant, source: String = "<data>") -> Self:
	var db: Self = new()
	db._load_encounter(encounter, source)
	db._load_tuning(tuning, source)
	return db


# --- Queries ---

func is_valid() -> bool:
	return _errors.is_empty()


func get_errors() -> PackedStringArray:
	return _errors.duplicate()


func get_encounter_id() -> String:
	return _encounter_id


func get_npc_id() -> String:
	return _npc_id


func get_dog() -> Dictionary:
	return _dog.duplicate(true)


func get_outcomes() -> Array[String]:
	return _outcomes.duplicate()


func get_tags() -> Array[String]:
	return _tags.duplicate()


## True when the tuning loaded and has this section or scalar.
func has_tuning(name: String) -> bool:
	return _tuning.has(name)


## A copy of a tuning section (Dictionary) or scalar (int), or null (with a warning) if the
## tuning has no such name, including when the whole tuning was dropped.
func get_tuning(name: String) -> Variant:
	if not _tuning.has(name):
		push_warning("EncounterDB: no tuning \"%s\"" % name)
		return null
	var value: Variant = _tuning[name]
	return value.duplicate(true) if value is Dictionary else value


## The {stat: delta} for an outcome id or OUTCOME_RECOVERED. {} when there is none (also for
## DECLINED, which has no penalty).
func get_consequence(outcome_id: String) -> Dictionary:
	if not _tuning.has("consequences"):
		return {}
	return _tuning["consequences"].get(outcome_id, {}).duplicate(true)


func get_observations() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for row: Dictionary in _observations:
		out.append(row.duplicate(true))
	return out


func get_cooper_states() -> Dictionary:
	return _cooper_states.duplicate(true)


func get_puppy_tiers() -> Dictionary:
	return _puppy_tiers.duplicate(true)


func get_distance_phrases() -> Dictionary:
	return _distance_phrases.duplicate(true)


func get_menus() -> Dictionary:
	return _menus.duplicate(true)


# --- Loading ---

func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		_error("%s: file not found" % path)
		return null
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		_error("%s: invalid JSON at line %d: %s" % [path, json.get_error_line(), json.get_error_message()])
		return null
	if json.data == null:
		_error("%s: the file holds null, expected a JSON object" % path)
		return null
	return json.data


func _error(message: String) -> void:
	_errors.append(message)
	push_error("EncounterDB: " + message)


func _problem(source: String, record: String, message: String) -> void:
	_error("%s: %s: %s" % [source, record, message])


# --- Encounter file ---

func _load_encounter(data: Variant, source: String) -> void:
	if not data is Dictionary:
		_error("%s: encounter data is not a JSON object, got %s" % [source, _fmt(data)])
		return
	var d: Dictionary = data
	var errs := PackedStringArray()
	_check_keys(d, ENCOUNTER_KEYS, "", errs)
	_flush(errs, source, "encounter")
	_load_header(d, source)
	_load_cooper_states(d, source)
	_load_puppy_tiers(d, source)
	_load_distance_phrases(d, source)
	_load_menus(d, source)
	_load_observations(d, source)


## Reports and clears the messages in errs, as "<source>: <record>: <problem>".
func _flush(errs: PackedStringArray, source: String, record: String) -> void:
	for message: String in errs:
		_problem(source, record, message)
	errs.clear()


func _load_header(d: Dictionary, source: String) -> void:
	var errs := PackedStringArray()
	if not d.has("encounter_id"):
		errs.append("missing \"encounter_id\"")
	elif d["encounter_id"] != ENCOUNTER_ID:
		errs.append("encounter_id must be \"%s\", got %s" % [ENCOUNTER_ID, _fmt(d["encounter_id"])])
	else:
		_encounter_id = ENCOUNTER_ID
	_flush(errs, source, "encounter 'encounter_id'")
	if not d.has("npc"):
		errs.append("missing \"npc\"")
	elif d["npc"] is String and not d["npc"].strip_edges().is_empty():
		_npc_id = d["npc"]
	else:
		errs.append("npc must be a non-empty string, got %s" % _fmt(d["npc"]))
	_flush(errs, source, "encounter 'npc'")
	_load_dog(d, source)
	_load_id_list(d, "outcomes", OUTCOMES, _outcomes, source)
	_load_id_list(d, "tags", TAGS, _tags, source)


func _load_dog(d: Dictionary, source: String) -> void:
	var errs := PackedStringArray()
	var dog: Variant = d.get("dog")
	if not dog is Dictionary:
		errs.append("dog must be an object, got %s" % _fmt(dog) if d.has("dog") else "missing \"dog\"")
	else:
		_check_keys(dog, DOG_KEYS, "", errs)
		var out: Dictionary = {}
		var name: Variant = dog.get("name")
		if name is String and not name.strip_edges().is_empty():
			out["name"] = name
		else:
			errs.append("name must be a non-empty string, got %s" % _fmt(name))
		var temperament: Variant = dog.get("temperament")
		if temperament is String and temperament in _get_temperament_ids():
			out["temperament"] = temperament
		else:
			errs.append("unknown temperament %s (known: %s)" % [_fmt(temperament), ", ".join(_get_temperament_ids())])
		var color: Variant = dog.get("color")
		if color is String and _is_hex_color(color):
			out["color"] = color.to_lower()
		else:
			errs.append("color must be \"#rrggbb\", got %s" % _fmt(color))
		if errs.is_empty():
			_dog = out
	_flush(errs, source, "encounter 'dog'")


## Loads a list that must equal `expected` exactly (S1 outcomes, S9 tags).
func _load_id_list(d: Dictionary, key: String, expected: Array[String], target: Array[String],
		source: String) -> void:
	var errs := PackedStringArray()
	var value: Variant = d.get(key)
	if not d.has(key):
		errs.append("missing \"%s\"" % key)
	elif not value is Array:
		errs.append("%s must be a list, got %s" % [key, _fmt(value)])
	else:
		for id: Variant in value:
			if not (id is String and id in expected):
				errs.append("unknown id %s (known: %s)" % [_fmt(id), ", ".join(expected)])
		for id: String in expected:
			if not id in value:
				errs.append("missing id \"%s\"" % id)
		if errs.is_empty() and value.size() != expected.size():
			errs.append("has a duplicate id, expected exactly %s" % ", ".join(expected))
		if errs.is_empty() and not _same_list(value, expected):
			errs.append("ids are out of order, expected exactly %s" % ", ".join(expected))
	if errs.is_empty():
		target.assign(expected)
	_flush(errs, source, "encounter '%s'" % key)


func _load_cooper_states(d: Dictionary, source: String) -> void:
	var table: Variant = _table(d, "cooper_states", COOPER_STATES, source)
	if table == null:
		return
	for state: String in COOPER_STATES:
		if not table.has(state):
			_problem(source, "encounter 'cooper_states'", "missing state \"%s\"" % state)
			continue
		var errs := PackedStringArray()
		var cue: Dictionary = _check_cue(table[state], MOVES, errs)
		if errs.is_empty():
			_cooper_states[state] = cue
		_flush(errs, source, "encounter cooper state '%s'" % state)


func _load_puppy_tiers(d: Dictionary, source: String) -> void:
	var table: Variant = _table(d, "puppy_tiers", PUPPY_TIERS, source)
	if table == null:
		return
	for tier: String in PUPPY_TIERS:
		if not table.has(tier):
			_problem(source, "encounter 'puppy_tiers'", "missing tier \"%s\"" % tier)
			continue
		var errs := PackedStringArray()
		var cue: Dictionary = _check_cue(table[tier], PUPPY_MOVES, errs, true)
		if errs.is_empty():
			_puppy_tiers[tier] = cue
		_flush(errs, source, "encounter puppy tier '%s'" % tier)


func _load_distance_phrases(d: Dictionary, source: String) -> void:
	var table: Variant = _table(d, "distance_phrases", ZONES, source)
	if table == null:
		return
	for zone: String in ZONES:
		var phrase: Variant = table.get(zone)
		if not table.has(zone):
			_problem(source, "encounter 'distance_phrases'", "missing zone \"%s\"" % zone)
		elif not phrase is String or phrase.strip_edges().is_empty():
			_problem(source, "encounter distance phrase '%s'" % zone,
					"must be a non-empty string, got %s" % _fmt(phrase))
		elif _has_digit(phrase):
			_problem(source, "encounter distance phrase '%s'" % zone,
					"contains a digit, which spec 02 §7 forbids: %s" % _fmt(phrase))
		else:
			_distance_phrases[zone] = phrase


func _load_menus(d: Dictionary, source: String) -> void:
	var table: Variant = _table(d, "menus", MENU_IDS, source)
	if table == null:
		return
	for id: String in MENU_IDS:
		var entry: Variant = table.get(id)
		var loc: String = "encounter menu '%s'" % id
		if not table.has(id):
			_problem(source, "encounter 'menus'", "missing action \"%s\"" % id)
		elif not entry is Dictionary:
			_problem(source, loc, "must be an object with a label, got %s" % _fmt(entry))
		else:
			var errs := PackedStringArray()
			_check_keys(entry, ["label"], "", errs)
			var label: Variant = entry.get("label")
			if not label is String or label.strip_edges().is_empty():
				errs.append("label must be a non-empty string, got %s" % _fmt(label))
			if errs.is_empty():
				_menus[id] = {"label": label}
			_flush(errs, source, loc)


func _load_observations(d: Dictionary, source: String) -> void:
	if not d.has("observations"):
		_problem(source, "encounter 'observations'", "missing \"observations\"")
		return
	var rows: Variant = d["observations"]
	if not rows is Array:
		_problem(source, "encounter 'observations'", "must be a list, got %s" % _fmt(rows))
		return
	var seen: Dictionary = {}
	for i in rows.size():
		var errs := PackedStringArray()
		var row: Dictionary = _check_observation(rows[i], seen, errs)
		var id: Variant = rows[i].get("id") if rows[i] is Dictionary else null
		var loc: String = "observation '%s'" % id if id is String else "observation[%d]" % i
		if errs.is_empty():
			seen[row["id"]] = true
			_observations.append(row)
		_flush(errs, source, loc)


## Validates one observation row. Returns the normalized row (meaningful when errs stays empty).
func _check_observation(value: Variant, seen: Dictionary, errs: PackedStringArray) -> Dictionary:
	var row: Dictionary = {"id": "", "who": "", "state": "", "zone": "", "line": "",
			"cue": {"emote": "", "move": "none"}}
	if not value is Dictionary:
		errs.append("is not an object, got %s" % _fmt(value))
		return row
	var d: Dictionary = value
	_check_keys(d, OBSERVATION_KEYS, "", errs)
	var id: Variant = d.get("id")
	if not id is String or id.strip_edges().is_empty():
		errs.append("id must be a non-empty string, got %s" % _fmt(id))
	elif seen.has(id):
		errs.append("duplicate id")
	else:
		row["id"] = id
	var who: Variant = d.get("who")
	var states: Array[String] = []
	if who is String and who in WHO:
		row["who"] = who
		states = COOPER_STATES if who == "cooper" else PUPPY_TIERS
	else:
		errs.append("who must be one of %s, got %s" % [", ".join(WHO), _fmt(who)])
	var state: Variant = d.get("state")
	if not states.is_empty():
		if state is String and state in states:
			row["state"] = state
		else:
			errs.append("unknown state %s for %s (known: %s)" % [_fmt(state), who, ", ".join(states)])
	if d.has("zone"):
		var zone: Variant = d["zone"]
		if zone is String and zone in ZONES:
			row["zone"] = zone
		else:
			errs.append("unknown zone %s (known: %s)" % [_fmt(zone), ", ".join(ZONES)])
	var cue_errs := PackedStringArray()
	row["cue"] = _check_cue(d.get("cue"), MOVES, cue_errs)
	for message: String in cue_errs:
		errs.append("cue: " + message)
	var line: Variant = d.get("line")
	if not line is String or line.strip_edges().is_empty():
		errs.append("line must be a non-empty string, got %s" % _fmt(line))
	elif _has_digit(line):
		errs.append("line contains a digit, which spec 02 §7 forbids: %s" % _fmt(line))
	else:
		row["line"] = line
	return row


## Returns the {key: value} object at d[key] if it is an object. Reports unknown keys (those not
## in `allowed`) and returns null, with an error, when it is missing or not an object. A state
## the table lacks is reported by the caller.
func _table(d: Dictionary, key: String, allowed: Array[String], source: String) -> Variant:
	if not d.has(key):
		_problem(source, "encounter '%s'" % key, "missing \"%s\"" % key)
		return null
	var value: Variant = d[key]
	if not value is Dictionary:
		_problem(source, "encounter '%s'" % key, "must be an object, got %s" % _fmt(value))
		return null
	var errs := PackedStringArray()
	_check_keys(value, allowed, "", errs)
	_flush(errs, source, "encounter '%s'" % key)
	return value


## Validates {emote, move} and returns it normalized. `styled` allows a temperament map for the
## emote (puppy tiers). A map is kept as {temperament_or_default: kind}.
func _check_cue(value: Variant, moves: Array[String], errs: PackedStringArray,
		styled: bool = false) -> Dictionary:
	var cue: Dictionary = {"emote": "", "move": "none"}
	if not value is Dictionary:
		errs.append("must be an object with emote and move, got %s" % _fmt(value))
		return cue
	_check_keys(value, CUE_KEYS, "", errs)
	if not value.has("emote"):
		errs.append("missing \"emote\"")
	elif styled and value["emote"] is Dictionary:
		var styles: Dictionary = {}
		var map: Dictionary = value["emote"]
		if not map.has(DEFAULT_TEMPERAMENT_KEY):
			errs.append("emote map needs a \"%s\" entry" % DEFAULT_TEMPERAMENT_KEY)
		for key: Variant in map:
			if str(key).begins_with("_"):
				continue
			if not (key is String and (key == DEFAULT_TEMPERAMENT_KEY or key in _get_temperament_ids())):
				errs.append("emote map key %s is not a temperament id or \"%s\"" % [_fmt(key), DEFAULT_TEMPERAMENT_KEY])
			elif not _is_emote(map[key]) or map[key] == "":
				errs.append("emote map value for %s must be an emote kind, got %s" % [_fmt(key), _fmt(map[key])])
			else:
				styles[key] = map[key]
		cue["emote"] = styles
	elif _is_emote(value["emote"]):
		cue["emote"] = value["emote"]
	else:
		errs.append("unknown emote kind %s (known: %s, or \"\")" % [_fmt(value["emote"]),
				", ".join(BehaviorData.EMOTE_KINDS)])
	if not value.has("move"):
		errs.append("missing \"move\"")
	elif value["move"] is String and value["move"] in moves:
		cue["move"] = value["move"]
	else:
		errs.append("unknown move %s (known: %s)" % [_fmt(value["move"]), ", ".join(moves)])
	return cue


func _is_emote(value: Variant) -> bool:
	return value is String and (value == "" or BehaviorData.is_emote_kind(value))


func _get_temperament_ids() -> Array[String]:
	if not _temperaments_read:
		_temperaments_read = true
		for t: Dictionary in ContentDB.load_default().list_temperaments():
			_temperament_ids.append(str(t.get("id", "")))
	return _temperament_ids


# --- Tuning file ---

func _load_tuning(data: Variant, source: String) -> void:
	if not data is Dictionary:
		_error("%s: tuning data is not a JSON object, got %s" % [source, _fmt(data)])
		return
	var d: Dictionary = data
	var errs := PackedStringArray()
	var out: Dictionary = {}
	_check_keys(d, TUNING_KEYS, "tuning", errs)
	for name: String in TUNING_SCHEMA:
		var spec: Variant = TUNING_SCHEMA[name]
		if spec is Array:
			_scalar(d, name, spec, "tuning.%s" % name, out, errs)
			continue
		if not d.has(name):
			errs.append("tuning.%s: missing section" % name)
			continue
		if not d[name] is Dictionary:
			errs.append("tuning.%s: must be an object, got %s" % [name, _fmt(d[name])])
			continue
		var section: Dictionary = d[name]
		var values: Dictionary = {}
		_check_keys(section, spec.keys(), "tuning.%s" % name, errs)
		for key: String in spec:
			_scalar(section, key, spec[key], "tuning.%s.%s" % [name, key], values, errs)
		out[name] = values
	out["consequences"] = _check_consequences(d, errs)
	if errs.is_empty():
		_check_tuning_order(out, errs)
	if not errs.is_empty():
		for message: String in errs:
			_error("%s: %s" % [source, message])
		_error("%s: tuning: not applied because of the problems above" % source)
		return
	_tuning = out


## Reads d[key] as a number by spec. On success stores it in `into`, else appends to errs.
func _scalar(d: Dictionary, key: String, spec: Array, loc: String, into: Dictionary,
		errs: PackedStringArray) -> void:
	if not d.has(key):
		errs.append("%s: missing" % loc)
		return
	var value: Variant = d[key]
	var kind: String = spec[0]
	var lo: float = float(spec[1])
	var hi: float = float(spec[2])
	if not _is_number(value) or not is_finite(float(value)):
		errs.append("%s: must be a number, got %s" % [loc, _fmt(value)])
	elif kind == "int" and not _is_whole(value):
		errs.append("%s: must be a whole number, got %s" % [loc, _fmt(value)])
	elif float(value) < lo or float(value) > hi:
		errs.append("%s: out of range %s..%s, got %s" % [loc, _num(lo), _num(hi), _fmt(value)])
	elif kind == "float" and loc.contains("timings.") and not float(value) > 0.0:
		errs.append("%s: must be a number > 0, got %s" % [loc, _fmt(value)])
	else:
		into[key] = int(value) if kind == "int" else float(value)


func _check_consequences(d: Dictionary, errs: PackedStringArray) -> Dictionary:
	var out: Dictionary = {}
	if not d.has("consequences"):
		errs.append("tuning.consequences: missing section")
		return out
	if not d["consequences"] is Dictionary:
		errs.append("tuning.consequences: must be an object, got %s" % _fmt(d["consequences"]))
		return out
	var table: Dictionary = d["consequences"]
	var ids: Array[String] = OUTCOMES.duplicate()
	ids.append(OUTCOME_RECOVERED)
	_check_keys(table, ids, "tuning.consequences", errs)
	for id: String in ids:
		var loc: String = "tuning.consequences.%s" % id
		if not table.has(id):
			errs.append("%s: missing, every outcome needs a consequences entry" % loc)
		elif not table[id] is Dictionary:
			errs.append("%s: must be an object of stat changes, got %s" % [loc, _fmt(table[id])])
		else:
			var deltas: Dictionary = {}
			for stat: Variant in table[id]:
				var delta: Variant = table[id][stat]
				if str(stat).begins_with("_"):
					continue
				if not (stat is String and stat in PuppyState.STATS):
					errs.append("%s: unknown stat %s (known: %s)" % [loc, _fmt(stat), ", ".join(PuppyState.STATS)])
				elif not _is_number(delta) or not is_finite(float(delta)) or absf(float(delta)) > STAT_DELTA_LIMIT:
					errs.append("%s.%s: must be a number within -%s..%s, got %s" % [
							loc, stat, _num(STAT_DELTA_LIMIT), _num(STAT_DELTA_LIMIT), _fmt(delta)])
				else:
					deltas[stat] = int(delta) if _is_whole(delta) else float(delta)
			out[id] = deltas
	return out


## Cross-checks between values, run only when every number is valid.
func _check_tuning_order(t: Dictionary, errs: PackedStringArray) -> void:
	var z: Dictionary = t["zones"]
	if not (z["observation_min"] > z["approach_max"] and z["approach_max"] >= z["approach_min"]
			and z["approach_min"] > z["close_max"] and z["close_max"] >= 1):
		errs.append("tuning.zones: must satisfy observation_min > approach_max >= approach_min > close_max >= 1, got %s" % _fmt(z))
	var p: Dictionary = t["pressure"]
	if not (p["min_limit"] <= p["overwhelm_limit_tier2"] and p["overwhelm_limit_tier2"] <= p["overwhelm_limit"]):
		errs.append("tuning.pressure: must satisfy min_limit <= overwhelm_limit_tier2 <= overwhelm_limit, got %s" % _fmt(p))


# --- Helpers ---

func _check_keys(dict: Dictionary, allowed: Array, loc: String, errs: PackedStringArray) -> void:
	var prefix: String = "" if loc.is_empty() else loc + ": "
	for key: Variant in dict:
		if not key is String:
			errs.append("%skey %s is not a string" % [prefix, _fmt(key)])
		elif not (key in allowed or key.begins_with("_")):
			errs.append("%sunknown key \"%s\"" % [prefix, key])


static func _same_list(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for i in a.size():
		if a[i] != b[i]:
			return false
	return true


static func _has_digit(text: String) -> bool:
	for ch: String in text:
		if ch >= "0" and ch <= "9":
			return true
	return false


static func _is_number(value: Variant) -> bool:
	return value is int or value is float


## A whole number: an int, or a float with no fractional part (JSON numbers parse as floats).
static func _is_whole(value: Variant) -> bool:
	return value is int or (value is float and is_finite(value) and value == floorf(value))


static func _is_hex_color(text: String) -> bool:
	if text.length() != 7 or not text.begins_with("#"):
		return false
	for ch: String in text.substr(1):
		if not ch in "0123456789abcdefABCDEF":
			return false
	return true


static func _num(value: float) -> String:
	return str(int(value)) if value == floorf(value) else str(value)


## One-line rendering of a value for messages (JSON-like).
static func _fmt(value: Variant) -> String:
	if value is Object:
		return str(value)
	return JSON.stringify(value)

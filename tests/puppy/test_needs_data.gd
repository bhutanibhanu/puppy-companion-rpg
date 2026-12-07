## puppy-m2 T1: data/puppy/needs.json and its loader (scripts/puppy/needs_data.gd, D-027).
## Bad-key cases mutate a parsed copy of the shipped file and load it with from_data. The
## whole-file failures reuse the generic fixtures in tests/fixtures/puppy/. Every push_error these
## cases provoke is expected output.
extends "res://tests/test_case.gd"

const NeedsData := preload("res://scripts/puppy/needs_data.gd")

const FIXTURES: String = "res://tests/fixtures/puppy/"
const MISSING: String = FIXTURES + "does_not_exist.json"
const NOT_JSON: String = FIXTURES + "behavior_not_json.json"
const ROOT_ARRAY: String = FIXTURES + "behavior_root_array.json"
const SRC: String = "test.json"


func _shipped() -> Dictionary:
	var root: Variant = JSON.parse_string(FileAccess.get_file_as_string(NeedsData.DEFAULT_PATH))
	assert_true(root is Dictionary, "shipped needs.json parses to an object")
	return root if root is Dictionary else {}


## A copy of the shipped file with `section.key` replaced by `value`.
func _load_with(section: String, key: String, value: Variant) -> NeedsData:
	var root: Dictionary = _shipped()
	root[section][key] = value
	return NeedsData.from_data(root, SRC)


## A copy of the shipped file with `section.key` removed.
func _load_without(section: String, key: String) -> NeedsData:
	var root: Dictionary = _shipped()
	(root[section] as Dictionary).erase(key)
	return NeedsData.from_data(root, SRC)


func _has_error(errors: Array[String], parts: Array[String]) -> bool:
	for e in errors:
		var all: bool = true
		for p in parts:
			if not e.contains(p):
				all = false
				break
		if all:
			return true
	return false


func _assert_error(errors: Array[String], parts: Array[String]) -> void:
	assert_true(_has_error(errors, parts), "an error mentions %s; errors: %s" % [parts, errors])


## Every accessor value equals the built-in default.
func _assert_all_defaults(data: NeedsData, what: String) -> void:
	for key in NeedsData.THRESHOLD_KEYS:
		assert_eq(data.get_threshold(key), NeedsData.DEFAULTS["thresholds"][key], "%s: thresholds.%s" % [what, key])
	for key in NeedsData.ENERGY_NUMBER_KEYS:
		assert_eq(data.get_energy(key), NeedsData.DEFAULTS["energy"][key], "%s: energy.%s" % [what, key])
	assert_eq(data.get_outdoor_scenes(), ["neighborhood"] as Array[String], "%s: outdoor_scenes" % what)
	for key in NeedsData.DISCOVERY_NUMBER_KEYS:
		assert_eq(data.get_discovery(key), NeedsData.DEFAULTS["discovery"][key], "%s: discovery.%s" % [what, key])
	assert_eq(data.get_watch_s_all(), NeedsData.DEFAULTS["discovery"]["watch_s"], "%s: watch_s" % what)
	for key in NeedsData.KNEEL_KEYS:
		assert_eq(data.get_kneel(key), NeedsData.DEFAULTS["kneel"][key], "%s: kneel.%s" % [what, key])
	for key in NeedsData.RECOGNITION_KEYS:
		assert_eq(data.get_recognition(key), NeedsData.DEFAULTS["recognition"][key], "%s: recognition.%s" % [what, key])
	assert_eq(data.get_homecoming("max_steps"), 8, "%s: homecoming.max_steps" % what)


# --- the shipped file -------------------------------------------------------------------------

func test_shipped_file_loads_without_errors() -> void:
	assert_eq(NeedsData.load_default().get_errors(), [] as Array[String], "shipped needs.json is valid")


func test_shipped_file_values() -> void:
	var data: NeedsData = NeedsData.load_default()
	assert_eq(data.get_threshold("stress_high"), 50.0, "stress_high")
	assert_eq(data.get_threshold("stress_clear"), 40.0, "stress_clear")
	assert_eq(data.get_threshold("energy_low"), 30.0, "energy_low")
	assert_eq(data.get_threshold("energy_clear"), 40.0, "energy_clear")
	assert_eq(data.get_energy("walk_cost_per_step"), 0.15, "walk_cost_per_step")
	assert_eq(data.get_outdoor_scenes(), ["neighborhood"] as Array[String], "outdoor_scenes")
	assert_eq(data.get_energy("lie_down_after_s"), 2.5, "lie_down_after_s")
	assert_eq(data.get_discovery("go_confidence_min"), 40.0, "go_confidence_min")
	assert_eq(data.get_discovery("confidence_gain"), 2.0, "confidence_gain")
	assert_eq(data.get_discovery("max_total_s"), 6.0, "max_total_s")
	assert_eq(data.get_watch_s("curious"), 0.0, "watch curious")
	assert_eq(data.get_watch_s("playful"), 0.4, "watch playful")
	assert_eq(data.get_watch_s("cautious"), 1.5, "watch cautious")
	assert_eq(data.get_kneel("stress_relief"), 8.0, "stress_relief")
	assert_eq(data.get_kneel("bond_scale"), 1.0, "bond_scale")
	assert_eq(data.get_kneel("cooldown_s"), 20.0, "cooldown_s")
	assert_eq(data.get_kneel("range_cells"), 2, "range_cells is an int")
	assert_eq(data.get_kneel("feedback_every_s"), 4.0, "feedback_every_s")
	assert_eq(data.get_recognition("radius_cells"), 3, "radius_cells is an int")
	assert_eq(data.get_recognition("rearm_s"), 30.0, "rearm_s")
	assert_eq(data.get_recognition("scan_every_s"), 0.5, "scan_every_s")
	assert_eq(data.get_homecoming("max_steps"), 8, "max_steps is an int")


func test_built_in_defaults_match_the_shipped_file() -> void:
	_assert_all_defaults(NeedsData.load_default(), "shipped file")


func test_shipped_file_is_provisional() -> void:
	var root: Dictionary = _shipped()
	assert_eq(root.get("_provisional"), true, "file marked provisional")
	assert_true(root.get("_note", "") is String and not String(root.get("_note", "")).is_empty(), "has a _note")


func test_comment_keys_are_allowed_anywhere() -> void:
	var root: Dictionary = _shipped()
	root["_extra"] = "top"
	root["energy"]["_why"] = "section"
	root["discovery"]["watch_s"]["_hint"] = "inside watch_s"
	var data: NeedsData = NeedsData.from_data(root, SRC)
	assert_eq(data.get_errors(), [] as Array[String], "_ keys raise no errors")
	_assert_all_defaults(data, "with comments")


# --- whole-file failures ----------------------------------------------------------------------

func test_missing_file_falls_back_to_all_defaults() -> void:
	var data: NeedsData = NeedsData.load_file(MISSING)
	assert_eq(data.get_errors().size(), 1, "one error")
	_assert_error(data.get_errors(), [MISSING, "(file)", "not found"])
	_assert_all_defaults(data, "missing file")


func test_non_json_file_falls_back_to_all_defaults() -> void:
	var data: NeedsData = NeedsData.load_file(NOT_JSON)
	assert_eq(data.get_errors().size(), 1, "one error")
	_assert_error(data.get_errors(), [NOT_JSON, "(file)", "invalid JSON"])
	_assert_all_defaults(data, "not JSON")


func test_non_object_root_falls_back_to_all_defaults() -> void:
	var data: NeedsData = NeedsData.load_file(ROOT_ARRAY)
	assert_eq(data.get_errors().size(), 1, "one error")
	_assert_error(data.get_errors(), [ROOT_ARRAY, "(file)", "not a JSON object"])
	_assert_all_defaults(data, "array root")


func test_missing_and_wrong_type_sections_fall_back_to_their_defaults() -> void:
	var root: Dictionary = _shipped()
	root.erase("kneel")
	root["recognition"] = [1, 2]
	root["thresholds"]["stress_high"] = 60
	root["thresholds"]["stress_clear"] = 45
	var data: NeedsData = NeedsData.from_data(root, SRC)
	assert_eq(data.get_errors().size(), 2, "one error per bad section")
	_assert_error(data.get_errors(), [SRC, "kneel", "missing section"])
	_assert_error(data.get_errors(), [SRC, "recognition", "wrong type"])
	assert_eq(data.get_kneel("cooldown_s"), 20.0, "missing section keeps defaults")
	assert_eq(data.get_recognition("radius_cells"), 3, "wrong-typed section keeps defaults")
	assert_eq(data.get_threshold("stress_high"), 60.0, "a good section still loads")
	assert_eq(data.get_threshold("stress_clear"), 45.0, "a good section still loads")


# --- one key at a time ------------------------------------------------------------------------

func test_valid_values_load() -> void:
	var root: Dictionary = _shipped()
	root["thresholds"]["stress_high"] = 70
	root["thresholds"]["stress_clear"] = 55.5
	root["energy"]["walk_cost_per_step"] = 0
	root["energy"]["outdoor_scenes"] = ["neighborhood", "park"]
	root["discovery"]["watch_s"]["playful"] = 0.9
	root["discovery"]["watch_s"]["bold_one"] = 2
	root["kneel"]["range_cells"] = 3.0
	root["homecoming"]["max_steps"] = 12
	var data: NeedsData = NeedsData.from_data(root, SRC)
	assert_eq(data.get_errors(), [] as Array[String], "all valid")
	assert_eq(data.get_threshold("stress_high"), 70.0, "int reads as float")
	assert_eq(data.get_threshold("stress_clear"), 55.5, "float")
	assert_eq(data.get_energy("walk_cost_per_step"), 0.0, "zero cost is allowed")
	assert_eq(data.get_outdoor_scenes(), ["neighborhood", "park"] as Array[String], "scenes")
	assert_eq(data.get_watch_s("playful"), 0.9, "watch_s override")
	assert_eq(data.get_watch_s("bold_one"), 2.0, "a new valid temperament id is kept")
	assert_true(data.has_watch_s("bold_one"), "has_watch_s")
	assert_eq(data.get_kneel("range_cells"), 3, "whole-number float reads as an int")
	assert_eq(data.get_homecoming("max_steps"), 12, "max_steps")


## Each case: [section, key, bad value, expected error fragment]. Alone, only that key falls back.
func test_each_bad_key_alone_falls_back_to_its_default_only() -> void:
	var cases: Array = [
		["thresholds", "stress_high", 101, "0..100"],
		["thresholds", "stress_high", -1, "0..100"],
		["thresholds", "stress_high", "50", "wrong type"],
		["thresholds", "stress_clear", 51, "hysteresis"],
		["thresholds", "stress_clear", true, "wrong type"],
		["thresholds", "energy_low", 150, "0..100"],
		["thresholds", "energy_clear", 20, "hysteresis"],
		["energy", "walk_cost_per_step", -0.1, "0..100"],
		["energy", "walk_cost_per_step", null, "wrong type"],
		["energy", "outdoor_scenes", "neighborhood", "wrong type"],
		["energy", "outdoor_scenes", ["neighborhood", ""], "non-empty string"],
		["energy", "outdoor_scenes", ["neighborhood", 3], "non-empty string"],
		["energy", "lie_down_after_s", 0, "> 0"],
		["energy", "lie_down_after_s", -2, "> 0"],
		["discovery", "go_confidence_min", 120, "0..100"],
		["discovery", "confidence_gain", -2, "0..100"],
		["discovery", "max_total_s", 0, "> 0"],
		["discovery", "watch_s", [0, 1], "wrong type"],
		["kneel", "stress_relief", 500, "0..100"],
		["kneel", "bond_scale", -1, ">= 0"],
		["kneel", "cooldown_s", 0, "> 0"],
		["kneel", "cooldown_s", -20, "> 0"],
		["kneel", "range_cells", 0, "whole number"],
		["kneel", "range_cells", 1.5, "whole number"],
		["kneel", "feedback_every_s", 0, "> 0"],
		["recognition", "radius_cells", 0, "whole number"],
		["recognition", "rearm_s", -1, "> 0"],
		["recognition", "scan_every_s", 0, "> 0"],
		["homecoming", "max_steps", 0, "whole number"],
		["homecoming", "max_steps", 2.5, "whole number"],
		["homecoming", "max_steps", "8", "wrong type"],
	]
	for c: Array in cases:
		var data: NeedsData = _load_with(c[0], c[1], c[2])
		var what: String = "%s.%s = %s" % [c[0], c[1], var_to_str(c[2])]
		assert_eq(data.get_errors().size(), 1, "%s: exactly one error; errors: %s" % [what, data.get_errors()])
		_assert_error(data.get_errors(), [SRC, "%s.%s" % [c[0], c[1]], c[3]])
		_assert_all_defaults(data, what)


func test_each_missing_key_alone_falls_back_to_its_default_only() -> void:
	for section: String in NeedsData.SECTIONS:
		for key: String in NeedsData.SECTION_KEYS[section]:
			var data: NeedsData = _load_without(section, key)
			var what: String = "%s.%s missing" % [section, key]
			assert_eq(data.get_errors().size(), 1, "%s: exactly one error" % what)
			_assert_error(data.get_errors(), [SRC, "%s.%s" % [section, key], "missing key"])
			_assert_all_defaults(data, what)


func test_bad_watch_s_entries_are_reported_and_skipped() -> void:
	var root: Dictionary = _shipped()
	root["discovery"]["watch_s"] = {"curious": -1, "playful": "fast", "Cautious": 3, "two-words": 1, "cautious": 2.0, "shy": 0.5}
	var data: NeedsData = NeedsData.from_data(root, SRC)
	_assert_error(data.get_errors(), [SRC, "discovery.watch_s.curious", ">= 0"])
	_assert_error(data.get_errors(), [SRC, "discovery.watch_s.playful", "wrong type"])
	_assert_error(data.get_errors(), [SRC, "discovery.watch_s.Cautious", "snake_case"])
	_assert_error(data.get_errors(), [SRC, "discovery.watch_s.two-words", "snake_case"])
	assert_eq(data.get_errors().size(), 4, "four bad entries; errors: %s" % [data.get_errors()])
	assert_eq(data.get_watch_s("curious"), 0.0, "bad value keeps the built-in")
	assert_eq(data.get_watch_s("playful"), 0.4, "bad value keeps the built-in")
	assert_eq(data.get_watch_s("cautious"), 2.0, "good entry loads")
	assert_eq(data.get_watch_s("shy"), 0.5, "a new valid id loads")
	assert_false(data.has_watch_s("Cautious"), "a bad id is not kept")
	assert_false(data.has_watch_s("two-words"), "a bad id is not kept")


func test_snake_case_check() -> void:
	for ok: String in ["curious", "a", "bold_one", "p2", "a_b_c"]:
		assert_true(NeedsData.is_snake_case(ok), "%s is snake_case" % ok)
	for bad: String in ["", "Curious", "_x", "x_", "a__b", "a-b", "a b", "2a"]:
		assert_false(NeedsData.is_snake_case(bad), "\"%s\" is not snake_case" % bad)
	assert_false(NeedsData.is_snake_case(5), "a non-string is not snake_case")


# --- two keys at once -------------------------------------------------------------------------

func test_two_bad_keys_each_fall_back_and_the_rest_load() -> void:
	var root: Dictionary = _shipped()
	root["kneel"]["cooldown_s"] = 0
	root["recognition"]["radius_cells"] = "wide"
	root["homecoming"]["max_steps"] = 5
	root["energy"]["lie_down_after_s"] = 4.0
	var data: NeedsData = NeedsData.from_data(root, SRC)
	assert_eq(data.get_errors().size(), 2, "two errors; errors: %s" % [data.get_errors()])
	_assert_error(data.get_errors(), [SRC, "kneel.cooldown_s"])
	_assert_error(data.get_errors(), [SRC, "recognition.radius_cells"])
	assert_eq(data.get_kneel("cooldown_s"), 20.0, "first bad key: default")
	assert_eq(data.get_recognition("radius_cells"), 3, "second bad key: default")
	assert_eq(data.get_homecoming("max_steps"), 5, "a good key still loads")
	assert_eq(data.get_energy("lie_down_after_s"), 4.0, "a good key still loads")


func test_bad_key_and_bad_section_together() -> void:
	var root: Dictionary = _shipped()
	root["thresholds"] = "nope"
	root["kneel"]["range_cells"] = -3
	root["discovery"]["max_total_s"] = 9
	var data: NeedsData = NeedsData.from_data(root, SRC)
	assert_eq(data.get_errors().size(), 2, "two errors")
	assert_eq(data.get_threshold("stress_high"), 50.0, "bad section: defaults")
	assert_eq(data.get_kneel("range_cells"), 2, "bad key: default")
	assert_eq(data.get_discovery("max_total_s"), 9.0, "good key still loads")


# --- hysteresis ordering ----------------------------------------------------------------------

func test_stress_clear_equal_to_stress_high_is_allowed() -> void:
	var root: Dictionary = _shipped()
	root["thresholds"]["stress_clear"] = 50
	var data: NeedsData = NeedsData.from_data(root, SRC)
	assert_eq(data.get_errors(), [] as Array[String], "equal is allowed")
	assert_eq(data.get_threshold("stress_clear"), 50.0, "kept")


func test_energy_clear_equal_to_energy_low_is_allowed() -> void:
	var root: Dictionary = _shipped()
	root["thresholds"]["energy_clear"] = 30
	var data: NeedsData = NeedsData.from_data(root, SRC)
	assert_eq(data.get_errors(), [] as Array[String], "equal is allowed")
	assert_eq(data.get_threshold("energy_clear"), 30.0, "kept")


func test_stress_clear_above_stress_high_resets_only_stress_clear() -> void:
	var data: NeedsData = _load_with("thresholds", "stress_clear", 51)
	_assert_error(data.get_errors(), [SRC, "thresholds.stress_clear", "stress_clear", "stress_high"])
	assert_eq(data.get_threshold("stress_clear"), 40.0, "stress_clear back to its default")
	assert_eq(data.get_threshold("stress_high"), 50.0, "stress_high untouched")


func test_energy_clear_below_energy_low_resets_only_energy_clear() -> void:
	var data: NeedsData = _load_with("thresholds", "energy_clear", 29)
	_assert_error(data.get_errors(), [SRC, "thresholds.energy_clear", "energy_low", "energy_clear"])
	assert_eq(data.get_threshold("energy_clear"), 40.0, "energy_clear back to its default")
	assert_eq(data.get_threshold("energy_low"), 30.0, "energy_low untouched")


## A valid stress_high of 30 with the default stress_clear (40) can't satisfy the rule, so
## stress_high falls back as well.
func test_a_low_stress_high_with_default_clear_resets_both() -> void:
	var root: Dictionary = _shipped()
	root["thresholds"]["stress_high"] = 30
	root["thresholds"]["stress_clear"] = 35
	var data: NeedsData = NeedsData.from_data(root, SRC)
	assert_eq(data.get_errors().size(), 2, "both named; errors: %s" % [data.get_errors()])
	_assert_error(data.get_errors(), [SRC, "thresholds.stress_clear"])
	_assert_error(data.get_errors(), [SRC, "thresholds.stress_high"])
	assert_eq(data.get_threshold("stress_high"), 50.0, "default")
	assert_eq(data.get_threshold("stress_clear"), 40.0, "default")


func test_a_high_energy_low_with_default_clear_resets_both() -> void:
	var root: Dictionary = _shipped()
	root["thresholds"]["energy_low"] = 60
	root["thresholds"]["energy_clear"] = 55
	var data: NeedsData = NeedsData.from_data(root, SRC)
	assert_eq(data.get_errors().size(), 2, "both named; errors: %s" % [data.get_errors()])
	assert_eq(data.get_threshold("energy_low"), 30.0, "default")
	assert_eq(data.get_threshold("energy_clear"), 40.0, "default")


func test_a_loaded_pair_always_satisfies_the_ordering() -> void:
	for high: int in [0, 20, 40, 50, 80, 100]:
		for clear: int in [0, 20, 40, 50, 80, 100]:
			var root: Dictionary = _shipped()
			root["thresholds"]["stress_high"] = high
			root["thresholds"]["stress_clear"] = clear
			root["thresholds"]["energy_low"] = high
			root["thresholds"]["energy_clear"] = clear
			var data: NeedsData = NeedsData.from_data(root, SRC)
			assert_true(data.get_threshold("stress_clear") <= data.get_threshold("stress_high"),
				"stress pair (%d, %d)" % [high, clear])
			assert_true(data.get_threshold("energy_clear") >= data.get_threshold("energy_low"),
				"energy pair (%d, %d)" % [high, clear])


# --- unknown keys -----------------------------------------------------------------------------

func test_unknown_keys_are_reported_and_ignored() -> void:
	var root: Dictionary = _shipped()
	root["bonus"] = {"x": 1}
	root["kneel"]["mystery"] = 5
	var data: NeedsData = NeedsData.from_data(root, SRC)
	assert_eq(data.get_errors().size(), 2, "two unknown keys; errors: %s" % [data.get_errors()])
	_assert_error(data.get_errors(), [SRC, "bonus", "unknown key"])
	_assert_error(data.get_errors(), [SRC, "kneel.mystery", "unknown key"])
	_assert_all_defaults(data, "unknown keys ignored")


# --- accessors --------------------------------------------------------------------------------

func test_unknown_accessor_keys_return_neutral_values() -> void:
	var data: NeedsData = NeedsData.load_default()
	assert_eq(data.get_threshold("nope"), 0.0, "threshold")
	assert_eq(data.get_energy("outdoor_scenes"), 0.0, "outdoor_scenes is not a number key")
	assert_eq(data.get_discovery("watch_s"), 0.0, "watch_s is not a number key")
	assert_eq(data.get_kneel("nope"), 0.0, "kneel")
	assert_eq(data.get_recognition("nope"), 0.0, "recognition")
	assert_eq(data.get_homecoming("nope"), 0, "homecoming")
	assert_eq(data.get_watch_s("unknown_temperament"), -1.0, "no watch_s entry")
	assert_false(data.has_watch_s("unknown_temperament"), "has_watch_s")


func test_accessors_return_copies() -> void:
	var data: NeedsData = NeedsData.load_default()
	var scenes: Array[String] = data.get_outdoor_scenes()
	scenes.append("park")
	scenes[0] = "changed"
	assert_eq(data.get_outdoor_scenes(), ["neighborhood"] as Array[String], "outdoor_scenes is a copy")
	var table: Dictionary = data.get_watch_s_all()
	table["curious"] = 99.0
	table["extra"] = 1.0
	assert_eq(data.get_watch_s("curious"), 0.0, "watch_s table is a copy")
	assert_false(data.has_watch_s("extra"), "watch_s table is a copy")
	var errors: Array[String] = data.get_errors()
	errors.append("x")
	assert_eq(data.get_errors(), [] as Array[String], "get_errors is a copy")
	assert_eq(NeedsData.DEFAULTS["energy"]["outdoor_scenes"], ["neighborhood"], "DEFAULTS never mutated")
	var other: NeedsData = NeedsData.load_default()
	assert_eq(other.get_outdoor_scenes(), ["neighborhood"] as Array[String], "a second load is unaffected")


func test_the_loader_does_not_mutate_the_dictionary_it_is_given() -> void:
	var root: Dictionary = _shipped()
	root["discovery"]["watch_s"]["playful"] = 0.9
	var snapshot: Dictionary = root.duplicate(true)
	var data: NeedsData = NeedsData.from_data(root, SRC)
	assert_eq(root, snapshot, "input untouched")
	root["discovery"]["watch_s"]["playful"] = 5.0
	root["energy"]["outdoor_scenes"].append("zzz")
	assert_eq(data.get_watch_s("playful"), 0.9, "loaded values don't alias the input")
	assert_eq(data.get_outdoor_scenes(), ["neighborhood"] as Array[String], "scenes don't alias the input")

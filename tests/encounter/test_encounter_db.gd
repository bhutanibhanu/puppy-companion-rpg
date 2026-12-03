## encounter-emma-cooper T2: EncounterDB loading and validation (D-027). The shipped files load
## with no error. Each broken-piece case breaks one thing in an otherwise valid copy of the shipped
## data (from_data, source "bad.json") and checks that the message names the file and the record
## and that only the broken part is skipped. File-level cases write temp files under user://.
extends "res://tests/test_case.gd"

const EncounterDB := preload("res://scripts/encounter/encounter_db.gd")
const PuppyState := preload("res://scripts/core/puppy_state.gd")
const BehaviorData := preload("res://scripts/puppy/behavior_data.gd")

const SRC: String = "bad.json"
const PUBLISHED_OUTCOMES: Array = ["POSITIVE_GREETING", "CALM_OBSERVATION", "SUCCESSFUL_INTERVENTION",
		"OVERWHELMED", "DECLINED"]
const PUBLISHED_TAGS: Array = ["asked_questions", "observed_first", "declined_politely",
		"watched_from_distance", "approached_gradually", "noticed_discomfort", "stepped_back",
		"asked_owner", "ended_early", "pushed_past_discomfort", "recovered", "greeted", "walked_away"]


# --- Helpers ---

func _read(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert_true(parsed is Dictionary, "%s parses to an object" % path)
	return parsed if parsed is Dictionary else {}


func _encounter() -> Dictionary:
	return _read(EncounterDB.DEFAULT_ENCOUNTER)


func _tuning() -> Dictionary:
	return _read(EncounterDB.DEFAULT_TUNING)


func _db(encounter: Dictionary, tuning: Dictionary) -> EncounterDB:
	return EncounterDB.from_data(encounter, tuning, SRC)


func _has_error(errors: PackedStringArray, parts: Array) -> bool:
	for e in errors:
		var all: bool = true
		for p: String in parts:
			if not e.contains(p):
				all = false
				break
		if all:
			return true
	return false


func _assert_error(db: EncounterDB, parts: Array, msg: String = "") -> void:
	assert_true(_has_error(db.get_errors(), parts), "%san error mentions %s; errors: %s" % [
			"" if msg.is_empty() else msg + ": ", parts, db.get_errors()])
	assert_false(db.is_valid(), "%sis_valid is false" % msg)


func _row_ids(db: EncounterDB) -> Array:
	var ids: Array = []
	for row: Dictionary in db.get_observations():
		ids.append(row["id"])
	return ids


func _write_temp(name: String, data: Variant) -> String:
	var path: String = "user://%s" % name
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(data if data is String else JSON.stringify(data))
	file.close()
	return path


# --- Shipped files ---

func test_shipped_files_load_without_errors() -> void:
	var db := EncounterDB.load_default()
	assert_eq(db.get_errors(), PackedStringArray([]))
	assert_true(db.is_valid())
	assert_eq(db.get_encounter_id(), "emma_cooper")
	assert_eq(db.get_npc_id(), "emma")
	assert_eq(db.get_dog(), {"name": "Cooper", "temperament": "playful", "color": "#c8a064"})
	assert_eq(db.get_cooper_states().size(), 5)
	assert_eq(db.get_puppy_tiers().size(), 3)
	assert_eq(db.get_distance_phrases().size(), 3)
	assert_eq(db.get_menus().size(), 8)
	assert_eq(db.get_menus()["continue"]["label"], "Continue slowly")
	assert_eq(db.get_menus()["give_room"]["label"], "Give them more room")


func test_shipped_ids_equal_published_lists() -> void:
	var db := EncounterDB.load_default()
	assert_eq(db.get_outcomes(), Array(PUBLISHED_OUTCOMES, TYPE_STRING, "", null))
	assert_eq(db.get_tags(), Array(PUBLISHED_TAGS, TYPE_STRING, "", null))
	assert_eq(db.get_tags().size(), 13)
	assert_eq(EncounterDB.OUTCOMES, Array(PUBLISHED_OUTCOMES, TYPE_STRING, "", null))
	assert_eq(EncounterDB.TAGS, Array(PUBLISHED_TAGS, TYPE_STRING, "", null))


func test_shipped_tuning_holds_the_designed_numbers() -> void:
	var raw := _tuning()
	assert_eq(raw.get("_provisional"), true, "tuning is marked provisional")
	var db := EncounterDB.load_default()
	assert_eq(db.get_tuning("zones"), {"observation_min": 5, "approach_min": 3, "approach_max": 4, "close_max": 2})
	var staging: Dictionary = db.get_tuning("staging")
	assert_eq(staging["walk_max"], 8)
	assert_eq(staging["observe_min"], 5)
	assert_eq(staging["lead_reach"], 2)
	assert_eq(staging["back_room"], 2)
	assert_eq(staging["step_back_cells"], 2)
	assert_eq(db.get_tuning("leave_radius"), 9)
	assert_eq(db.get_tuning("tiers")["stress_gte"], 50.0)
	assert_eq(db.get_tuning("tiers")["tier_cap"], 2)
	assert_eq(db.get_tuning("pressure")["overwhelm_limit"], 3)
	assert_eq(db.get_tuning("pressure")["overwhelm_limit_tier2"], 2)
	assert_eq(db.get_tuning("timings")["retry_s"], 0.3)
	assert_eq(db.get_tuning("timings")["cooper_surge_steps"], 2)
	assert_eq(db.get_tuning("camera"), {"fit_margin_px": 32})
	assert_eq(db.get_consequence("DECLINED"), {})
	assert_eq(db.get_consequence("POSITIVE_GREETING"), {"confidence": 4, "social_comfort": 5, "bond": 1, "energy": -4})
	assert_eq(db.get_consequence("OVERWHELMED_RECOVERED")["stress"], 3)
	for id: String in EncounterDB.OUTCOMES:
		assert_true(db.get_tuning("consequences").has(id), "consequences has %s" % id)
		for stat: String in db.get_consequence(id):
			assert_has(PuppyState.STATS, stat)


func test_shipped_observations_match_the_cue_rules() -> void:
	var db := EncounterDB.load_default()
	assert_true(db.get_observations().size() >= 9)
	for row: Dictionary in db.get_observations():
		var emote: String = row["cue"]["emote"]
		assert_true(emote == "" or BehaviorData.is_emote_kind(emote), "%s emote" % row["id"])
		assert_has(EncounterDB.MOVES, row["cue"]["move"])
		assert_false(row["line"].is_empty(), "%s has a line" % row["id"])
		for ch: String in row["line"]:
			assert_false(ch >= "0" and ch <= "9", "%s has no digit" % row["id"])
	for phrase: String in db.get_distance_phrases().values():
		for ch: String in phrase:
			assert_false(ch >= "0" and ch <= "9", "distance phrase has no digit")


func test_accessors_return_copies() -> void:
	var db := EncounterDB.load_default()
	var zones: Dictionary = db.get_tuning("zones")
	zones["observation_min"] = 99
	assert_eq(db.get_tuning("zones")["observation_min"], 5)
	var tags := db.get_tags()
	tags.clear()
	assert_eq(db.get_tags().size(), 13)
	var rows := db.get_observations()
	rows[0]["line"] = "changed"
	assert_true(db.get_observations()[0]["line"] != "changed")
	assert_eq(db.get_tuning("nope"), null, "an unknown tuning name is null")


# --- Encounter: one broken piece per test ---

func test_bad_encounter_id() -> void:
	var enc := _encounter()
	enc["encounter_id"] = "emma_and_cooper"
	var db := _db(enc, _tuning())
	_assert_error(db, [SRC, "encounter_id", "emma_and_cooper"])
	assert_eq(db.get_encounter_id(), "")
	assert_eq(db.get_outcomes().size(), 5, "the other parts still load")


func test_unknown_outcome_id() -> void:
	var enc := _encounter()
	enc["outcomes"] = ["POSITIVE_GREETING", "CALM_OBSERVATION", "SUCCESSFUL_INTERVENTION", "OVERWHELMED", "WON"]
	var db := _db(enc, _tuning())
	_assert_error(db, [SRC, "outcomes", "WON"])
	assert_eq(db.get_outcomes().size(), 0)
	assert_eq(db.get_tags().size(), 13)


func test_unknown_tag_id() -> void:
	var enc := _encounter()
	enc["tags"][3] = "watched_from_far"
	var db := _db(enc, _tuning())
	_assert_error(db, [SRC, "tags", "watched_from_far"])
	assert_eq(db.get_tags().size(), 0)
	assert_eq(db.get_outcomes().size(), 5)


func test_missing_and_out_of_order_tag_lists() -> void:
	var enc := _encounter()
	enc["tags"].remove_at(0)
	_assert_error(_db(enc, _tuning()), [SRC, "tags", "missing id", "asked_questions"])
	enc = _encounter()
	var first: String = enc["tags"][0]
	enc["tags"][0] = enc["tags"][1]
	enc["tags"][1] = first
	_assert_error(_db(enc, _tuning()), [SRC, "tags", "out of order"])


func test_unknown_emote_kind_in_a_cue() -> void:
	var enc := _encounter()
	enc["observations"][0]["cue"]["emote"] = "happy"
	var db := _db(enc, _tuning())
	_assert_error(db, [SRC, "observation 'puppy_tier0_playful'", "happy"])
	assert_false("puppy_tier0_playful" in _row_ids(db), "the bad row is skipped")
	assert_true("puppy_tier1" in _row_ids(db), "the other rows load")
	assert_eq(db.get_observations().size(), enc["observations"].size() - 1)


func test_unknown_emote_kind_in_a_cooper_state() -> void:
	var enc := _encounter()
	enc["cooper_states"]["EXCITED"]["emote"] = "barking"
	var db := _db(enc, _tuning())
	_assert_error(db, [SRC, "cooper state 'EXCITED'", "barking"])
	assert_false(db.get_cooper_states().has("EXCITED"))
	assert_true(db.get_cooper_states().has("CALM"))


func test_unknown_move_in_a_cue() -> void:
	var enc := _encounter()
	enc["observations"][1]["cue"]["move"] = "jump"
	var db := _db(enc, _tuning())
	_assert_error(db, [SRC, "observation 'puppy_tier0_default'", "jump"])
	assert_false("puppy_tier0_default" in _row_ids(db))
	enc = _encounter()
	enc["puppy_tiers"]["tier_1"]["move"] = "approach"
	var db2 := _db(enc, _tuning())
	_assert_error(db2, [SRC, "puppy tier 'tier_1'", "approach"])
	assert_false(db2.get_puppy_tiers().has("tier_1"))


func test_unknown_state_who_and_zone_in_an_observation() -> void:
	var enc := _encounter()
	enc["observations"][4]["state"] = "SLEEPY"
	enc["observations"][5]["who"] = "emma"
	enc["observations"][8]["zone"] = "far"
	var db := _db(enc, _tuning())
	_assert_error(db, [SRC, "observation 'cooper_calm'", "SLEEPY"])
	_assert_error(db, [SRC, "observation 'cooper_excited'", "emma"])
	_assert_error(db, [SRC, "observation 'cooper_greeting'", "far"])
	assert_eq(db.get_observations().size(), enc["observations"].size() - 3)


func test_duplicate_observation_id_keeps_the_first() -> void:
	var enc := _encounter()
	enc["observations"][1]["id"] = enc["observations"][0]["id"]
	var db := _db(enc, _tuning())
	_assert_error(db, [SRC, "observation 'puppy_tier0_playful'", "duplicate"])
	assert_eq(db.get_observations().size(), enc["observations"].size() - 1)


func test_digit_in_an_observation_line_rejects_the_row() -> void:
	var enc := _encounter()
	enc["observations"][2]["line"] = "Your puppy looks uneasy, 3 steps from Cooper."
	var db := _db(enc, _tuning())
	_assert_error(db, [SRC, "observation 'puppy_tier1'", "digit"])
	assert_false("puppy_tier1" in _row_ids(db), "the row with a number is not loaded")
	assert_eq(db.get_observations().size(), enc["observations"].size() - 1)


func test_digit_in_a_distance_phrase() -> void:
	var enc := _encounter()
	enc["distance_phrases"]["approach"] = "3 steps apart"
	var db := _db(enc, _tuning())
	_assert_error(db, [SRC, "distance phrase 'approach'", "digit"])
	assert_false(db.get_distance_phrases().has("approach"))
	assert_true(db.get_distance_phrases().has("close"))


func test_empty_line_and_bad_menu() -> void:
	var enc := _encounter()
	enc["observations"][0]["line"] = "  "
	enc["menus"]["end"] = {"label": ""}
	enc["menus"]["wave"] = {"label": "Wave"}
	var db := _db(enc, _tuning())
	_assert_error(db, [SRC, "observation 'puppy_tier0_playful'", "line"])
	_assert_error(db, [SRC, "menu 'end'", "label"])
	_assert_error(db, [SRC, "'menus'", "wave"])
	assert_false(db.get_menus().has("end"))
	assert_true(db.get_menus().has("continue"))


func test_bad_dog() -> void:
	var enc := _encounter()
	enc["dog"]["temperament"] = "grumpy"
	var db := _db(enc, _tuning())
	_assert_error(db, [SRC, "'dog'", "temperament", "grumpy"])
	assert_eq(db.get_dog(), {}, "a bad dog record is not half loaded")
	enc = _encounter()
	enc["dog"]["color"] = "tan"
	_assert_error(_db(enc, _tuning()), [SRC, "'dog'", "color"])


func test_missing_encounter_keys_and_unknown_key() -> void:
	var enc := _encounter()
	enc.erase("observations")
	enc.erase("menus")
	enc["surprise"] = 1
	var db := _db(enc, _tuning())
	_assert_error(db, [SRC, "'observations'", "missing"])
	_assert_error(db, [SRC, "'menus'", "missing"])
	_assert_error(db, [SRC, "surprise"])
	assert_eq(db.get_observations().size(), 0)
	assert_eq(db.get_cooper_states().size(), 5, "unrelated parts still load")


# --- Tuning: one broken piece per test ---

func test_non_numeric_tuning_drops_the_whole_tuning() -> void:
	var tun := _tuning()
	tun["leave_radius"] = "nine"
	var db := _db(_encounter(), tun)
	_assert_error(db, [SRC, "tuning.leave_radius", "number"])
	assert_false(db.has_tuning("leave_radius"))
	assert_false(db.has_tuning("zones"), "no half-applied tuning")
	assert_eq(db.get_tuning("zones"), null)
	assert_eq(db.get_encounter_id(), "emma_cooper", "the encounter content is unaffected")


func test_missing_tuning_value() -> void:
	var tun := _tuning()
	tun["staging"].erase("walk_max")
	var db := _db(_encounter(), tun)
	_assert_error(db, [SRC, "tuning.staging.walk_max", "missing"])
	assert_false(db.has_tuning("staging"))


func test_missing_tuning_section() -> void:
	var tun := _tuning()
	tun.erase("pressure")
	_assert_error(_db(_encounter(), tun), [SRC, "tuning.pressure", "missing"])


func test_tuning_value_out_of_range() -> void:
	var tun := _tuning()
	tun["timings"]["retry_s"] = 0.0
	tun["tiers"]["stress_gte"] = 150
	tun["staging"]["lead_reach"] = 2.5
	var db := _db(_encounter(), tun)
	_assert_error(db, [SRC, "tuning.timings.retry_s", "> 0"])
	_assert_error(db, [SRC, "tuning.tiers.stress_gte", "range"])
	_assert_error(db, [SRC, "tuning.staging.lead_reach", "whole"])
	var neg := _tuning()
	neg["timings"]["lock_budget_s"] = -1
	_assert_error(_db(_encounter(), neg), [SRC, "tuning.timings.lock_budget_s"])


func test_cooper_surge_steps_is_validated() -> void:
	var missing := _tuning()
	missing["timings"].erase("cooper_surge_steps")
	_assert_error(_db(_encounter(), missing), [SRC, "tuning.timings.cooper_surge_steps", "missing"])
	var bad := _tuning()
	bad["timings"]["cooper_surge_steps"] = 1.5
	_assert_error(_db(_encounter(), bad), [SRC, "tuning.timings.cooper_surge_steps", "whole"])
	var neg := _tuning()
	neg["timings"]["cooper_surge_steps"] = -1
	_assert_error(_db(_encounter(), neg), [SRC, "tuning.timings.cooper_surge_steps", "range"])
	var zero := _tuning()
	zero["timings"]["cooper_surge_steps"] = 0
	assert_eq(_db(_encounter(), zero).get_tuning("timings")["cooper_surge_steps"], 0)


func test_camera_fit_margin_is_validated() -> void:
	var missing_section := _tuning()
	missing_section.erase("camera")
	_assert_error(_db(_encounter(), missing_section), [SRC, "tuning.camera", "missing section"])
	var missing := _tuning()
	missing["camera"].erase("fit_margin_px")
	_assert_error(_db(_encounter(), missing), [SRC, "tuning.camera.fit_margin_px", "missing"])
	var bad := _tuning()
	bad["camera"]["fit_margin_px"] = 1.5
	_assert_error(_db(_encounter(), bad), [SRC, "tuning.camera.fit_margin_px", "whole"])
	var neg := _tuning()
	neg["camera"]["fit_margin_px"] = -1
	_assert_error(_db(_encounter(), neg), [SRC, "tuning.camera.fit_margin_px", "range"])
	var zero := _tuning()
	zero["camera"]["fit_margin_px"] = 0
	assert_eq(_db(_encounter(), zero).get_tuning("camera")["fit_margin_px"], 0)


func test_zone_ordering_broken() -> void:
	var tun := _tuning()
	tun["zones"]["approach_max"] = 5
	var db := _db(_encounter(), tun)
	_assert_error(db, [SRC, "tuning.zones", "observation_min > approach_max"])
	assert_false(db.has_tuning("zones"))
	tun = _tuning()
	tun["zones"]["close_max"] = 3
	_assert_error(_db(_encounter(), tun), [SRC, "tuning.zones", "close_max"])


func test_pressure_ordering_broken() -> void:
	var tun := _tuning()
	tun["pressure"]["overwhelm_limit_tier2"] = 4
	_assert_error(_db(_encounter(), tun), [SRC, "tuning.pressure", "overwhelm_limit_tier2"])


func test_missing_outcome_consequence() -> void:
	var tun := _tuning()
	tun["consequences"].erase("SUCCESSFUL_INTERVENTION")
	var db := _db(_encounter(), tun)
	_assert_error(db, [SRC, "tuning.consequences.SUCCESSFUL_INTERVENTION", "missing"])
	assert_false(db.has_tuning("consequences"))
	tun = _tuning()
	tun["consequences"].erase("OVERWHELMED_RECOVERED")
	_assert_error(_db(_encounter(), tun), [SRC, "tuning.consequences.OVERWHELMED_RECOVERED", "missing"])


func test_bad_consequence_stat_and_value() -> void:
	var tun := _tuning()
	tun["consequences"]["POSITIVE_GREETING"]["happiness"] = 3
	tun["consequences"]["CALM_OBSERVATION"]["stress"] = "less"
	var db := _db(_encounter(), tun)
	_assert_error(db, [SRC, "tuning.consequences.POSITIVE_GREETING", "happiness"])
	_assert_error(db, [SRC, "tuning.consequences.CALM_OBSERVATION.stress", "number"])


func test_unknown_tuning_key() -> void:
	var tun := _tuning()
	tun["zones"]["observation_max"] = 9
	_assert_error(_db(_encounter(), tun), [SRC, "tuning.zones", "observation_max"])


# --- Files and roots ---

func test_a_missing_file_is_an_error_naming_it() -> void:
	var db := EncounterDB.load_files("res://data/encounters/nope/encounter.json", EncounterDB.DEFAULT_TUNING)
	_assert_error(db, ["res://data/encounters/nope/encounter.json", "file not found"])
	assert_eq(db.get_encounter_id(), "")
	assert_true(db.has_tuning("zones"), "the other file still loads")
	var db2 := EncounterDB.load_files(EncounterDB.DEFAULT_ENCOUNTER, "res://data/encounters/nope/tuning.json")
	_assert_error(db2, ["res://data/encounters/nope/tuning.json", "file not found"])
	assert_eq(db2.get_encounter_id(), "emma_cooper")
	assert_false(db2.has_tuning("zones"))


func test_invalid_json_file_is_an_error_naming_it() -> void:
	var path := _write_temp("bad_encounter.json", "{ not json")
	var db := EncounterDB.load_files(path, EncounterDB.DEFAULT_TUNING)
	_assert_error(db, [path, "invalid JSON"])
	assert_eq(db.get_observations().size(), 0)


func test_roots_that_are_not_objects() -> void:
	var db := EncounterDB.from_data([], 5, SRC)
	_assert_error(db, [SRC, "encounter data is not a JSON object"])
	_assert_error(db, [SRC, "tuning data is not a JSON object"])
	assert_eq(db.get_tags().size(), 0)
	assert_eq(db.get_tuning("zones"), null)


func test_load_files_round_trips_a_copy_of_the_shipped_data() -> void:
	var enc_path := _write_temp("copy_encounter.json", _encounter())
	var tun_path := _write_temp("copy_tuning.json", _tuning())
	var db := EncounterDB.load_files(enc_path, tun_path)
	assert_eq(db.get_errors(), PackedStringArray([]))
	assert_eq(db.get_observations().size(), EncounterDB.load_default().get_observations().size())


# --- No word filter (owner adjustment 2) ---

func test_ordinary_words_load_without_error() -> void:
	var enc := _encounter()
	enc["observations"][0]["line"] = "Your puppy looks tired, its ears are down and its tail is still."
	enc["observations"][4]["line"] = "Cooper's tail is up and his ears are perked."
	enc["distance_phrases"]["close"] = "nose to tail, ears up"
	enc["menus"]["end"] = {"label": "Say a tired goodbye"}
	enc["dog"]["name"] = "Tail"
	var db := _db(enc, _tuning())
	assert_eq(db.get_errors(), PackedStringArray([]))
	assert_true(db.is_valid())
	assert_eq(db.get_observations()[0]["line"], "Your puppy looks tired, its ears are down and its tail is still.")
	assert_eq(db.get_distance_phrases()["close"], "nose to tail, ears up")
	assert_eq(db.get_menus()["end"]["label"], "Say a tired goodbye")

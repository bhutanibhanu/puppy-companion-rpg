## puppy-m1 T2: data/puppy/behavior.json, its loader (scripts/puppy/behavior_data.gd, D-027) and
## the temperament flavor keys `idle_action` / `reaction_emote`. Bad-data fixtures live in
## tests/fixtures/puppy/.
extends "res://tests/test_case.gd"

const BehaviorData := preload("res://scripts/puppy/behavior_data.gd")
const ContentDB := preload("res://scripts/core/content_db.gd")
const PuppyBrain := preload("res://scripts/puppy/puppy_brain.gd")

const FIXTURES: String = "res://tests/fixtures/puppy/"
const MISSING: String = FIXTURES + "does_not_exist.json"
const NOT_JSON: String = FIXTURES + "behavior_not_json.json"
const ROOT_ARRAY: String = FIXTURES + "behavior_root_array.json"
const BAD_VALUES: String = FIXTURES + "behavior_bad_values.json"
const BAD_SECTIONS: String = FIXTURES + "behavior_bad_sections.json"
const KNEEL_MISSING: String = FIXTURES + "behavior_kneel_missing.json"
const KNEEL_WRONG_TYPE: String = FIXTURES + "behavior_kneel_wrong_type.json"
const BAD_KNEEL: String = FIXTURES + "behavior_bad_kneel.json"
## Words a describe text must not use: it reports visible behavior, never ratings, odds or
## safety labels (spec 02 §7).
const RATING_WORDS: Array[String] = ["safe", "danger", "success", "fail", "chance", "risk",
	"percent", "%", "score", "stat"]


## True if some error message contains every one of `parts`.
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


## Every value equals the built-in default.
func _assert_all_defaults(data: BehaviorData, what: String) -> void:
	for key in BehaviorData.TIMING_KEYS:
		assert_eq(data.get_timing(key), BehaviorData.DEFAULTS["timing"][key], "%s: timing %s" % [what, key])
	for kind in BehaviorData.DOG_EMOTE_KINDS:
		assert_eq(data.get_emote(kind), BehaviorData.DEFAULTS["emotes"][kind], "%s: emote %s" % [what, kind])
	for key in BehaviorData.DESCRIBE_KEYS:
		assert_eq(data.get_describe(key), BehaviorData.DEFAULTS["describe"][key], "%s: describe %s" % [what, key])
	_assert_kneel_defaults(data, what)


func _assert_kneel_defaults(data: BehaviorData, what: String) -> void:
	for id in BehaviorData.KNEEL_KEYS:
		assert_eq(data.get_kneel_text(id, "{name}"), BehaviorData.DEFAULTS["kneel"]["text"][id],
			"%s: kneel text %s" % [what, id])
		assert_eq(data.get_kneel_cooling(id, "{name}"), BehaviorData.DEFAULTS["kneel"]["cooling"][id],
			"%s: kneel cooling %s" % [what, id])


func test_default_file_loads_without_errors() -> void:
	var data: BehaviorData = BehaviorData.load_default()
	assert_eq(data.get_errors(), [] as Array[String], "shipped behavior.json is valid")
	for key in BehaviorData.TIMING_KEYS:
		assert_true(data.get_timing(key) > 0.0, "timing %s > 0" % key)
	for kind in BehaviorData.DOG_EMOTE_KINDS:
		assert_false(data.get_emote(kind).is_empty(), "emote %s present" % kind)
	for key in BehaviorData.DESCRIBE_KEYS:
		assert_true(data.get_describe(key).contains("{name}"), "describe %s uses {name}" % key)
	for list in BehaviorData.KNEEL_LISTS:
		for id in BehaviorData.KNEEL_KEYS:
			var line: String = BehaviorData.DEFAULTS["kneel"][list][id]
			assert_true(line.contains("{name}"), "kneel %s %s uses {name}" % [list, id])


func test_default_file_values() -> void:
	var data: BehaviorData = BehaviorData.load_default()
	assert_eq(data.get_timing("idle_delay_s"), 0.5, "idle_delay_s")
	assert_eq(data.get_timing("react_s"), 1.2, "react_s")
	assert_eq(data.get_timing("sniff_s"), 0.8, "sniff_s")
	assert_eq(data.get_timing("hop_px"), 3.0, "hop_px (an int in JSON) reads as a float")
	assert_eq(data.get_emote("curious"), "?", "curious emote")
	assert_eq(data.get_emote("excited"), "!", "excited emote")
	assert_eq(data.get_emote("uneasy"), "...", "uneasy emote")
	assert_eq(data.get_emote("happy"), "<3", "happy emote")
	assert_eq(data.get_emote("sleepy"), "z", "sleepy emote")


func test_dog_emote_kinds_are_the_old_three_plus_happy_and_sleepy() -> void:
	# EMOTE_KINDS stays the original three (encounter cues validate through it).
	assert_eq(BehaviorData.EMOTE_KINDS, ["curious", "excited", "uneasy"] as Array[String], "cue kinds")
	assert_eq(BehaviorData.DOG_EMOTE_KINDS, ["curious", "excited", "uneasy", "happy", "sleepy"] as Array[String], "dog kinds")
	var emotes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BehaviorData.DEFAULT_PATH))["emotes"]
	for kind in BehaviorData.DOG_EMOTE_KINDS:
		assert_true(emotes.has(kind), "shipped file has emote %s" % kind)
	assert_eq(BehaviorData.DEFAULTS["emotes"]["curious"], "?", "old default unchanged")
	assert_eq(BehaviorData.DEFAULTS["emotes"]["excited"], "!", "old default unchanged")
	assert_eq(BehaviorData.DEFAULTS["emotes"]["uneasy"], "...", "old default unchanged")


func test_new_describe_keys_are_observations() -> void:
	var data: BehaviorData = BehaviorData.load_default()
	for key: String in ["idle_lie_down", "react_happy", "react_sleepy", "pose_lie_down", "pose_sit"]:
		assert_true(key in BehaviorData.DESCRIBE_KEYS, "%s is a describe key" % key)
		assert_true(data.get_describe(key).contains("{name}"), "%s has {name}" % key)
		assert_true(data.describe(key, "Biscuit").begins_with("Biscuit "), "%s starts with the name" % key)
		assert_eq(data.get_describe(key), BehaviorData.DEFAULTS["describe"][key], "%s default matches file" % key)


func test_kneel_section_of_the_shipped_file() -> void:
	var data: BehaviorData = BehaviorData.load_default()
	assert_eq(data.get_kneel_text("curious", "Biscuit"), "Biscuit sniffs your hand, then leans in.", "curious")
	assert_eq(data.get_kneel_text("cautious", "Biscuit"), "Biscuit settles against your knee.", "cautious")
	assert_eq(data.get_kneel_text("playful", "Biscuit"), "Biscuit wiggles all over and licks your chin.", "playful")
	assert_eq(data.get_kneel_cooling("curious", "Biscuit"), "Biscuit is calm and content for now.", "cooling")
	_assert_kneel_defaults(data, "shipped file")
	var digits: RegEx = RegEx.create_from_string("[0-9]")
	for list in BehaviorData.KNEEL_LISTS:
		for id in BehaviorData.KNEEL_KEYS:
			var line: String = BehaviorData.DEFAULTS["kneel"][list][id]
			assert_true(digits.search(line) == null, "kneel %s %s has no digits" % [list, id])
			for word in RATING_WORDS:
				assert_false(line.to_lower().contains(word), "kneel %s %s has no \"%s\"" % [list, id, word])


func test_kneel_unknown_temperament_uses_the_default_entry() -> void:
	var data: BehaviorData = BehaviorData.load_default()
	for id: String in ["", "grumpy", "Curious", "default"]:
		assert_eq(data.get_kneel_text(id, "Rex"), "Rex leans against you.", "text for '%s'" % id)
		assert_eq(data.get_kneel_cooling(id, "Rex"), "Rex is calm and content for now.", "cooling for '%s'" % id)
	assert_false(data.get_kneel_text("curious", "Rex").contains("{name}"), "{name} is filled in")


func test_kneel_section_missing_wrong_type_and_bad_values() -> void:
	var missing: BehaviorData = BehaviorData.load_file(KNEEL_MISSING)
	assert_eq(missing.get_errors().size(), 1, "one error: %s" % [missing.get_errors()])
	_assert_error(missing.get_errors(), [KNEEL_MISSING, "kneel", "missing section"])
	_assert_kneel_defaults(missing, "missing kneel")
	assert_eq(missing.get_emote("happy"), "<3", "other sections still load")

	var wrong: BehaviorData = BehaviorData.load_file(KNEEL_WRONG_TYPE)
	assert_eq(wrong.get_errors().size(), 1, "one error: %s" % [wrong.get_errors()])
	_assert_error(wrong.get_errors(), [KNEEL_WRONG_TYPE, "kneel", "wrong type"])
	_assert_kneel_defaults(wrong, "wrong-type kneel")

	var bad: BehaviorData = BehaviorData.load_file(BAD_KNEEL)
	var errors: Array[String] = bad.get_errors()
	_assert_error(errors, [BAD_KNEEL, "kneel.text.curious", "empty string"])
	_assert_error(errors, [BAD_KNEEL, "kneel.text.cautious", "{name}"])
	_assert_error(errors, [BAD_KNEEL, "kneel.text.default", "missing key"])
	_assert_error(errors, [BAD_KNEEL, "kneel.text.zzz", "unknown key"])
	_assert_error(errors, [BAD_KNEEL, "kneel.cooling", "wrong type"])
	_assert_error(errors, [BAD_KNEEL, "kneel.zzz_list", "unknown key"])
	assert_eq(errors.size(), 6, "exactly the listed problems: %s" % [errors])
	# Bad entries keep their defaults, the valid one still loads.
	assert_eq(bad.get_kneel_text("curious", "{name}"), BehaviorData.DEFAULTS["kneel"]["text"]["curious"], "curious default")
	assert_eq(bad.get_kneel_text("cautious", "{name}"), BehaviorData.DEFAULTS["kneel"]["text"]["cautious"], "cautious default")
	assert_eq(bad.get_kneel_text("playful", "Rex"), "Fixture Rex playful.", "valid playful loads")
	assert_eq(bad.get_kneel_text("default", "{name}"), BehaviorData.DEFAULTS["kneel"]["text"]["default"], "default default")
	for id in BehaviorData.KNEEL_KEYS:
		assert_eq(bad.get_kneel_cooling(id, "{name}"), BehaviorData.DEFAULTS["kneel"]["cooling"][id], "cooling %s default" % id)
	assert_eq(bad.get_emote("sleepy"), "z", "other sections still load")


func test_built_in_defaults_match_the_shipped_file() -> void:
	_assert_all_defaults(BehaviorData.load_default(), "shipped file")


func test_shipped_file_is_provisional() -> void:
	var root: Variant = JSON.parse_string(FileAccess.get_file_as_string(BehaviorData.DEFAULT_PATH))
	assert_true(root is Dictionary, "root is an object")
	assert_eq(root.get("_provisional") if root is Dictionary else null, true, "file marked provisional")
	assert_true(root.get("_note", "") is String and not root.get("_note", "").is_empty(), "has a _note")


func test_describe_fills_in_the_name() -> void:
	var data: BehaviorData = BehaviorData.load_default()
	assert_eq(data.describe("follow", "Biscuit"), "Biscuit trots along right behind you.", "follow")
	assert_eq(data.describe("held", "Cooper"), "Cooper stays put.", "held")
	for key in BehaviorData.DESCRIBE_KEYS:
		var text: String = data.describe(key, "Biscuit")
		assert_false(text.contains("{name}"), "%s has no placeholder left" % key)
		assert_true(text.contains("Biscuit"), "%s names the dog" % key)


func test_describe_texts_have_no_digits_or_rating_words() -> void:
	var digits: RegEx = RegEx.create_from_string("[0-9]")
	var texts: Dictionary = {}
	var data: BehaviorData = BehaviorData.load_default()
	for key in BehaviorData.DESCRIBE_KEYS:
		texts["file " + key] = data.get_describe(key)
		texts["default " + key] = BehaviorData.DEFAULTS["describe"][key]
	for where: String in texts:
		var text: String = texts[where]
		assert_true(digits.search(text) == null, "%s has no digits: \"%s\"" % [where, text])
		for word in RATING_WORDS:
			assert_false(text.to_lower().contains(word), "%s has no \"%s\"" % [where, word])


func test_unknown_keys_return_empty_values() -> void:
	var data: BehaviorData = BehaviorData.load_default()
	assert_eq(data.get_emote("angry"), "", "unknown emote kind")
	assert_eq(data.get_describe("flying"), "", "unknown describe key")
	assert_eq(data.describe("flying", "Biscuit"), "", "unknown describe key, filled")
	assert_eq(data.get_timing("nap_s"), 0.0, "unknown timing")


func test_get_errors_returns_a_copy() -> void:
	var data: BehaviorData = BehaviorData.load_file(MISSING)
	data.get_errors().clear()
	assert_eq(data.get_errors().size(), 1, "internal list unchanged")


func test_missing_file_reports_and_uses_defaults() -> void:
	var data: BehaviorData = BehaviorData.load_file(MISSING)
	var errors: Array[String] = data.get_errors()
	assert_eq(errors.size(), 1, "one error")
	_assert_error(errors, [MISSING, "file not found"])
	_assert_all_defaults(data, "missing file")


func test_invalid_json_reports_and_uses_defaults() -> void:
	var data: BehaviorData = BehaviorData.load_file(NOT_JSON)
	var errors: Array[String] = data.get_errors()
	assert_eq(errors.size(), 1, "one error")
	_assert_error(errors, [NOT_JSON, "invalid JSON"])
	_assert_all_defaults(data, "invalid JSON")


func test_root_not_an_object_reports_and_uses_defaults() -> void:
	var data: BehaviorData = BehaviorData.load_file(ROOT_ARRAY)
	var errors: Array[String] = data.get_errors()
	assert_eq(errors.size(), 1, "one error")
	_assert_error(errors, [ROOT_ARRAY, "not a JSON object"])
	_assert_all_defaults(data, "root array")


func test_bad_values_fall_back_per_key() -> void:
	var data: BehaviorData = BehaviorData.load_file(BAD_VALUES)
	var errors: Array[String] = data.get_errors()
	_assert_error(errors, [BAD_VALUES, "timing.idle_delay_s", "wrong type"])
	_assert_error(errors, [BAD_VALUES, "timing.react_s", "must be > 0"])
	_assert_error(errors, [BAD_VALUES, "timing.sniff_s", "must be > 0"])
	_assert_error(errors, [BAD_VALUES, "emotes.curious", "empty string"])
	_assert_error(errors, [BAD_VALUES, "emotes.uneasy", "wrong type"])
	_assert_error(errors, [BAD_VALUES, "describe.follow", "empty string"])
	_assert_error(errors, [BAD_VALUES, "describe.held", "wrong type"])
	_assert_error(errors, [BAD_VALUES, "describe.idle_hop", "missing key"])
	_assert_error(errors, [BAD_VALUES, "describe.zzz_unknown", "unknown key"])
	_assert_error(errors, [BAD_VALUES, "extra_section", "unknown key"])
	assert_eq(errors.size(), 10, "exactly the listed problems; \"_note\" keys are allowed: %s" % [errors])
	# Bad keys keep their defaults.
	for key: String in ["idle_delay_s", "react_s", "sniff_s"]:
		assert_eq(data.get_timing(key), BehaviorData.DEFAULTS["timing"][key], "timing %s default" % key)
	assert_eq(data.get_emote("curious"), "?", "emote curious default")
	assert_eq(data.get_emote("uneasy"), "...", "emote uneasy default")
	for key: String in ["follow", "held", "idle_hop"]:
		assert_eq(data.get_describe(key), BehaviorData.DEFAULTS["describe"][key], "describe %s default" % key)
	# Valid keys from the same sections still load.
	assert_eq(data.get_timing("hop_px"), 5.0, "valid timing loads")
	assert_eq(data.get_emote("excited"), "!!", "valid emote loads")
	for key in BehaviorData.DESCRIBE_KEYS:
		if key in ["follow", "held", "idle_hop"]:
			continue
		assert_eq(data.get_describe(key), "Fixture {name} %s." % key, "valid describe %s loads" % key)
	assert_eq(data.get_describe("zzz_unknown"), "", "unknown describe key is ignored")


func test_missing_or_wrong_type_section_keeps_its_defaults() -> void:
	var data: BehaviorData = BehaviorData.load_file(BAD_SECTIONS)
	var errors: Array[String] = data.get_errors()
	_assert_error(errors, [BAD_SECTIONS, "emotes", "missing section"])
	_assert_error(errors, [BAD_SECTIONS, "describe", "wrong type"])
	assert_eq(errors.size(), 2, "only the two section errors: %s" % [errors])
	for kind in BehaviorData.DOG_EMOTE_KINDS:
		assert_eq(data.get_emote(kind), BehaviorData.DEFAULTS["emotes"][kind], "emote %s default" % kind)
	for key in BehaviorData.DESCRIBE_KEYS:
		assert_eq(data.get_describe(key), BehaviorData.DEFAULTS["describe"][key], "describe %s default" % key)
	assert_eq(data.get_timing("idle_delay_s"), 2.5, "timing section still loads")
	assert_eq(data.get_timing("react_s"), 0.25, "react_s")
	assert_eq(data.get_timing("sniff_s"), 1.5, "sniff_s")
	assert_eq(data.get_timing("hop_px"), 6.0, "hop_px")


func test_loads_do_not_share_state() -> void:
	var bad: BehaviorData = BehaviorData.load_file(BAD_SECTIONS)
	var fresh: BehaviorData = BehaviorData.load_file(MISSING)
	assert_eq(bad.get_timing("idle_delay_s"), 2.5, "fixture value")
	assert_eq(fresh.get_timing("idle_delay_s"), BehaviorData.DEFAULTS["timing"]["idle_delay_s"],
		"another instance still has the default")


func test_temperaments_have_valid_idle_action_and_reaction_emote() -> void:
	var db: ContentDB = ContentDB.load_default()
	assert_eq(db.get_errors(), PackedStringArray(), "temperaments.json still valid")
	var temperaments: Array[Dictionary] = db.list_temperaments()
	assert_eq(temperaments.size(), 3, "three temperaments")
	for t in temperaments:
		var flavor: Dictionary = t["flavor"]
		assert_true(BehaviorData.is_idle_action(flavor.get("idle_action")), "%s idle_action valid" % t["id"])
		assert_true(BehaviorData.is_emote_kind(flavor.get("reaction_emote")), "%s reaction_emote valid" % t["id"])
	var expected: Dictionary = {
		"curious": ["sniff", "curious"],
		"cautious": ["stay_close", "uneasy"],
		"playful": ["hop", "excited"],
	}
	for id: String in expected:
		var flavor: Dictionary = db.get_temperament(id).get("flavor", {})
		assert_eq(BehaviorData.flavor_idle_action(flavor), expected[id][0], "%s idle_action" % id)
		assert_eq(BehaviorData.flavor_reaction_emote(flavor), expected[id][1], "%s reaction_emote" % id)
		assert_eq(flavor.get("idle_action"), expected[id][0], "%s raw idle_action" % id)
		assert_eq(flavor.get("reaction_emote"), expected[id][1], "%s raw reaction_emote" % id)


func test_flavor_helpers_fall_back_on_bad_input() -> void:
	for flavor: Dictionary in [{}, {"idle_action": "fly", "reaction_emote": "angry"},
			{"idle_action": 3, "reaction_emote": null}, {"idle_action": "", "reaction_emote": ""},
			{"idle_action": ["sniff"], "reaction_emote": {"kind": "curious"}}]:
		assert_eq(BehaviorData.flavor_idle_action(flavor), "stay_close", "idle fallback for %s" % [flavor])
		assert_eq(BehaviorData.flavor_reaction_emote(flavor), "curious", "emote fallback for %s" % [flavor])
	assert_eq(BehaviorData.flavor_idle_action({"idle_action": "hop"}), "hop", "valid idle action kept")
	assert_eq(BehaviorData.flavor_reaction_emote({"reaction_emote": "uneasy"}), "uneasy", "valid emote kept")
	# happy and sleepy are emote kinds, not temperament flavor: they fall back.
	for kind: String in ["happy", "sleepy"]:
		assert_eq(BehaviorData.flavor_reaction_emote({"reaction_emote": kind}), "curious", "%s is not a flavor emote" % kind)
	assert_eq(BehaviorData.FALLBACK_IDLE_ACTION, "stay_close", "fallback idle action")
	assert_eq(BehaviorData.FALLBACK_REACTION_EMOTE, "curious", "fallback emote")


func test_flavor_emote_kinds_stay_the_old_three() -> void:
	assert_eq(BehaviorData.FLAVOR_EMOTE_KINDS, ["curious", "excited", "uneasy"] as Array[String], "flavor kinds")
	for kind: String in ["curious", "excited", "uneasy"]:
		assert_true(BehaviorData.is_flavor_emote_kind(kind), "%s is a flavor emote" % kind)
		assert_true(BehaviorData.is_emote_kind(kind), "%s is an emote kind" % kind)
	for kind: String in ["happy", "sleepy"]:
		assert_false(BehaviorData.is_flavor_emote_kind(kind), "%s is not a flavor emote" % kind)
		assert_false(BehaviorData.is_emote_kind(kind), "%s is not a cue emote kind" % kind)
		assert_true(BehaviorData.is_dog_emote_kind(kind), "%s is a dog emote kind" % kind)
	for bad: Variant in ["", "Curious", null, 1]:
		assert_false(BehaviorData.is_flavor_emote_kind(bad), "%s is not a flavor emote" % [bad])


func test_brain_accepts_happy_and_sleepy_reactions() -> void:
	var brain: PuppyBrain = PuppyBrain.new()
	brain.configure({})
	for kind: String in ["happy", "sleepy"]:
		assert_true(brain.react(kind), "react(%s) is accepted" % kind)
		assert_eq(brain.get_emote_kind(), kind, "%s is the visible emote" % kind)
		assert_eq(brain.describe_key(), "react_" + kind, "%s describes itself" % kind)
	assert_false(brain.react("angry"), "an unknown kind is still refused")
	assert_eq(brain.get_emote_kind(), "sleepy", "an unknown kind changes nothing")


func test_kind_checks() -> void:
	for action in BehaviorData.IDLE_ACTIONS:
		assert_true(BehaviorData.is_idle_action(action), "%s is an idle action" % action)
	for kind in BehaviorData.EMOTE_KINDS:
		assert_true(BehaviorData.is_emote_kind(kind), "%s is an emote kind" % kind)
		assert_true(BehaviorData.is_dog_emote_kind(kind), "%s is a dog emote kind" % kind)
	for kind in BehaviorData.DOG_EMOTE_KINDS:
		assert_true(BehaviorData.is_dog_emote_kind(kind), "%s is a dog emote kind" % kind)
	assert_false(BehaviorData.is_emote_kind("happy"), "happy is not a cue emote kind")
	assert_true(BehaviorData.is_dog_emote_kind("happy"), "happy is a dog emote kind")
	assert_false(BehaviorData.is_emote_kind("sleepy"), "sleepy is not a cue emote kind")
	assert_true(BehaviorData.is_dog_emote_kind("sleepy"), "sleepy is a dog emote kind")
	for bad: Variant in ["", "angry", "Happy", null, 2.0]:
		assert_false(BehaviorData.is_dog_emote_kind(bad), "%s is not a dog emote kind" % [bad])
	for bad: Variant in ["", "SNIFF", "curious", null, 1, &"sniff"]:
		assert_false(BehaviorData.is_idle_action(bad), "%s is not an idle action" % [bad])
	for bad: Variant in ["", "Curious", "sniff", null, 2.0]:
		assert_false(BehaviorData.is_emote_kind(bad), "%s is not an emote kind" % [bad])

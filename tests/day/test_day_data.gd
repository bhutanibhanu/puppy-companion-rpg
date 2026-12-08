## DayData (day-flow T3): the shipped data/day/day.json loads clean and exposes every part, and each
## bad-data case (D-027) reports the exact problem through get_errors(), falls back, and never
## half-applies. push_error lines in the log are expected for the error-path tests; assertions go
## through get_errors(). Bad files live in tests/fixtures/day/.
extends "res://tests/test_case.gd"

const DayData := preload("res://scripts/day/day_data.gd")
const PuppyState := preload("res://scripts/core/puppy_state.gd")

const FIXTURES: String = "res://tests/fixtures/day/"
const MISSING: String = FIXTURES + "does_not_exist.json"
const NOT_JSON: String = FIXTURES + "day_not_json.json"
const ROOT_ARRAY: String = FIXTURES + "day_root_array.json"
const BAD_SECTIONS: String = FIXTURES + "day_bad_sections.json"
const BAD_RULES: String = FIXTURES + "day_bad_rules.json"
const LIST_LAST_BAD: String = FIXTURES + "day_list_last_bad.json"
const BAD_ENTRIES: String = FIXTURES + "day_bad_entries.json"


# --- helpers -------------------------------------------------------------------------------------


## The shipped file parsed into a plain Dictionary, for from_data cases built by editing it.
func _shipped() -> Dictionary:
	var json: JSON = JSON.new()
	assert_eq(json.parse(FileAccess.get_file_as_string(DayData.DEFAULT_PATH)), OK, "shipped file parses")
	return json.data


func _has_error(data: DayData, fragment: String) -> bool:
	for message: String in data.get_errors():
		if fragment in message:
			return true
	return false


func _assert_error(data: DayData, fragment: String) -> void:
	if not _has_error(data, fragment):
		assert_true(false, "expected an error containing \"%s\", got %s" % [fragment, str(data.get_errors())])


func _texts(data: DayData, line: String) -> Array[String]:
	var out: Array[String] = []
	for rule: Dictionary in data.get_rules(line):
		out.append(rule["text"])
	return out


## Every list ends with an empty-when rule and the four lines yield something.
func _assert_lists_end_open(data: DayData) -> void:
	for line: String in DayData.LINES:
		var rules: Array[Dictionary] = data.get_rules(line)
		assert_true(rules.size() >= 1, line + " has a rule")
		assert_eq(rules[-1]["when"], {}, line + " ends with an empty when")
		assert_false(String(rules[-1]["text"]).strip_edges().is_empty(), line + " last text is not empty")


func _assert_all_fallbacks(data: DayData) -> void:
	assert_eq(data.get_prompt(), DayData.FALLBACK_PROMPT)
	for home: String in DayData.HOMES:
		assert_eq(data.get_homecoming_line(home), DayData.FALLBACK_HOMECOMING[home])
	assert_eq(data.get_card(), DayData.FALLBACK_CARD)
	for stat: String in PuppyState.STATS:
		assert_eq(data.get_thresholds()[stat], 3.0)
	assert_eq(data.get_discoveries().size(), 0)
	assert_eq(data.get_npc_ids().size(), 0)
	for line: String in DayData.LINES:
		var rules: Array[Dictionary] = data.get_rules(line)
		assert_eq(rules.size(), 1)
		assert_eq(rules[0], {"when": {}, "text": DayData.FALLBACK_TEXTS[line]})


# --- the shipped file ----------------------------------------------------------------------------


func test_shipped_file_loads_with_no_errors() -> void:
	var data: DayData = DayData.load_default()
	assert_eq(data.get_errors().size(), 0, str(data.get_errors()))
	_assert_lists_end_open(data)


func test_shipped_file_exposes_every_part() -> void:
	var data: DayData = DayData.load_default()
	assert_eq(data.get_prompt(), {"question": "Done with the walk for today?", "yes": "Yes", "not_yet": "Not yet"})
	assert_eq(data.get_homecoming_line("bed"), "{puppy} wanders over to its bed and settles in to rest.")
	assert_eq(data.get_homecoming_line("beside"), "{puppy} curls up near you.")
	assert_eq(data.get_homecoming_line("sit"), "{puppy} sits down beside you, happy to be home.")
	assert_eq(data.get_homecoming_line("none"), "{puppy} is home with you.")
	assert_eq(data.get_card(), {
		"title": "{puppy}'s first walk",
		"continue": "Continue",
		"thanks": "Thanks for playing",
		"back": "Back to the menu",
		"quit": "Quit",
	})
	var thresholds: Dictionary = data.get_thresholds()
	assert_eq(thresholds.size(), 5)
	for stat: String in PuppyState.STATS:
		assert_eq(thresholds[stat], 3.0, stat)
	var ids: Array[String] = []
	var names: Array[String] = []
	for entry: Dictionary in data.get_discoveries():
		ids.append(entry["id"])
		names.append(entry["name"])
		assert_false(String(entry["hint"]).is_empty(), "hint for " + entry["id"])
		assert_false(entry["id"] in String(entry["hint"]), "the hint does not name the id " + entry["id"])
	assert_eq(ids, ["hedgehog", "cat", "duckling", "frog", "bunny"] as Array[String])
	assert_eq(names, ["a hedgehog", "a cat", "a duckling", "a frog", "a bunny"] as Array[String])
	assert_eq(data.get_npc_ids(), ["emma", "mrs_wilson"] as Array[String])
	for line: String in DayData.LINES:
		var rules: Array[Dictionary] = data.get_rules(line)
		assert_true(rules.size() > 1, line + " holds the authored rules (T6) before its fallback")
		assert_eq(rules[-1]["when"], {}, line + " ends in an empty-when rule")
		assert_false(String(rules[-1]["text"]).is_empty(), line + " fallback has text")


func test_shipped_hints_have_no_digits() -> void:
	var regex: RegEx = RegEx.new()
	regex.compile("[0-9]")
	for entry: Dictionary in DayData.load_default().get_discoveries():
		assert_true(regex.search(entry["hint"]) == null, "no digit in the hint of " + entry["id"])


func test_shipped_discovery_ids_match_the_world() -> void:
	# Each id is a real walk discovery: walk.json has a dialogue neighborhood.discovery.<id>.
	var text: String = FileAccess.get_file_as_string("res://data/dialogue/walk.json")
	for entry: Dictionary in DayData.load_default().get_discoveries():
		assert_true(("neighborhood.discovery." + entry["id"]) in text, entry["id"])


# --- file level problems -------------------------------------------------------------------------


func test_missing_file_uses_every_fallback() -> void:
	var data: DayData = DayData.load_file(MISSING)
	assert_eq(data.get_errors().size(), 1)
	_assert_error(data, "DayData: %s: (file): file not found" % MISSING)
	_assert_all_fallbacks(data)


func test_non_json_file_uses_every_fallback() -> void:
	var data: DayData = DayData.load_file(NOT_JSON)
	assert_eq(data.get_errors().size(), 1)
	_assert_error(data, "DayData: %s: (file): invalid JSON" % NOT_JSON)
	_assert_all_fallbacks(data)


func test_wrong_top_level_type_uses_every_fallback() -> void:
	var data: DayData = DayData.load_file(ROOT_ARRAY)
	assert_eq(data.get_errors().size(), 1)
	_assert_error(data, "DayData: %s: (file): root is not a JSON object" % ROOT_ARRAY)
	_assert_all_fallbacks(data)


func test_new_without_data_is_all_fallbacks_and_has_no_errors() -> void:
	var data: DayData = DayData.new()
	assert_eq(data.get_errors().size(), 0)
	_assert_all_fallbacks(data)
	_assert_lists_end_open(data)


func test_fallback_texts_use_only_known_slots_and_claim_nothing() -> void:
	for line: String in DayData.LINES:
		var text: String = DayData.FALLBACK_TEXTS[line]
		assert_eq(DayData._text_problem(text, DayData.SLOTS), "", line)
	assert_eq(DayData.FALLBACK_TEXTS["responded"], "{puppy} came home with you.")


# --- bad sections --------------------------------------------------------------------------------


func test_bad_sections_name_the_file_and_the_section_and_fall_back() -> void:
	var data: DayData = DayData.load_file(BAD_SECTIONS)
	_assert_error(data, "DayData: %s: prompt.yes: is empty; section prompt falls back" % BAD_SECTIONS)
	_assert_error(data, "DayData: %s: homecoming: section has the wrong type (expected an object)" % BAD_SECTIONS)
	_assert_error(data, "DayData: %s: card.title: uses unknown slot {dog}; section card falls back" % BAD_SECTIONS)
	_assert_error(data, "DayData: %s: card.quit: missing key; section card falls back" % BAD_SECTIONS)
	_assert_error(data, "DayData: %s: thresholds.stress: must be > 0 (got 0" % BAD_SECTIONS)
	_assert_error(data, "DayData: %s: npcs: missing section (expected an array)" % BAD_SECTIONS)
	# The bad sections fall back as wholes, even the good keys of the prompt and card.
	assert_eq(data.get_prompt(), DayData.FALLBACK_PROMPT)
	assert_eq(data.get_card(), DayData.FALLBACK_CARD)
	for home: String in DayData.HOMES:
		assert_eq(data.get_homecoming_line(home), DayData.FALLBACK_HOMECOMING[home])
	for stat: String in PuppyState.STATS:
		assert_eq(data.get_thresholds()[stat], 3.0, "thresholds fell back as a whole")
	assert_eq(data.get_npc_ids().size(), 0)
	# The good sections still load.
	assert_eq(data.get_discoveries().size(), 1)
	assert_eq(data.get_discoveries()[0]["hint"], "Custom hint.")
	assert_eq(_texts(data, "did"), ["Custom did."] as Array[String])
	assert_eq(_texts(data, "next"), ["Custom next."] as Array[String])


func test_bad_thresholds_fall_back_as_a_whole() -> void:
	var raw: Dictionary = _shipped()
	raw["thresholds"] = {"bond": 9.0, "confidence": 9.0, "social_comfort": "lots", "energy": 9.0, "stress": 9.0}
	var data: DayData = DayData.from_data(raw, "bad thresholds")
	_assert_error(data, "DayData: bad thresholds: thresholds.social_comfort: has the wrong type (expected a number)")
	for stat: String in PuppyState.STATS:
		assert_eq(data.get_thresholds()[stat], 3.0, stat)


func test_thresholds_load_as_floats() -> void:
	var raw: Dictionary = _shipped()
	raw["thresholds"] = {"bond": 4, "confidence": 2.5, "social_comfort": 1, "energy": 6.0, "stress": 0.5}
	var data: DayData = DayData.from_data(raw)
	assert_eq(data.get_errors().size(), 0)
	assert_eq(data.get_thresholds()["bond"], 4.0)
	assert_eq(data.get_thresholds()["social_comfort"], 1.0)
	assert_eq(data.get_thresholds()["stress"], 0.5)


func test_missing_section_is_reported_and_falls_back() -> void:
	var raw: Dictionary = _shipped()
	raw.erase("card")
	raw.erase("reflection")
	var data: DayData = DayData.from_data(raw, "no card")
	_assert_error(data, "DayData: no card: card: missing section")
	_assert_error(data, "DayData: no card: reflection: missing section")
	assert_eq(data.get_card(), DayData.FALLBACK_CARD)
	_assert_lists_end_open(data)
	assert_eq(_texts(data, "did"), [DayData.FALLBACK_TEXTS["did"]] as Array[String])
	# Other sections are unaffected.
	assert_eq(data.get_discoveries().size(), 5)


func test_unknown_top_level_and_section_keys_are_reported_and_ignored() -> void:
	var raw: Dictionary = _shipped()
	raw["extras"] = 1
	raw["prompt"]["extra"] = "x"
	var data: DayData = DayData.from_data(raw, "extra keys")
	assert_eq(data.get_errors().size(), 2, str(data.get_errors()))
	_assert_error(data, "DayData: extra keys: extras: unknown key (ignored)")
	_assert_error(data, "DayData: extra keys: prompt.extra: unknown key (ignored)")
	assert_eq(data.get_prompt(), {"question": "Done with the walk for today?", "yes": "Yes", "not_yet": "Not yet"})


func test_underscore_keys_are_comments_everywhere() -> void:
	var raw: Dictionary = _shipped()
	raw["_extra"] = {"anything": 1}
	raw["prompt"]["_why"] = 5
	raw["discoveries"][0]["_x"] = true
	raw["reflection"]["_y"] = []
	raw["reflection"]["did"][-1]["_z"] = "note"
	raw["reflection"]["did"][-1]["when"]["_w"] = "note"
	var data: DayData = DayData.from_data(raw)
	assert_eq(data.get_errors().size(), 0, str(data.get_errors()))
	assert_eq(data.get_rules("did")[-1]["when"], {}, "a comment key inside when is dropped, so the rule still counts as empty")


func test_bad_discovery_and_npc_entries_skip_only_themselves() -> void:
	var data: DayData = DayData.load_file(BAD_ENTRIES)
	_assert_error(data, "DayData: %s: discoveries[1]: id must be a snake_case string (entry skipped)" % BAD_ENTRIES)
	_assert_error(data, "DayData: %s: discoveries[2]: duplicate id \"hedgehog\" (entry skipped)" % BAD_ENTRIES)
	_assert_error(data, "DayData: %s: discoveries[3]: missing key \"hint\" (entry skipped)" % BAD_ENTRIES)
	_assert_error(data, "DayData: %s: discoveries[4]: entry is not an object (entry skipped)" % BAD_ENTRIES)
	_assert_error(data, "DayData: %s: npcs[1]: npc id must be a snake_case string (entry skipped)" % BAD_ENTRIES)
	_assert_error(data, "DayData: %s: npcs[2]: duplicate npc id \"emma\" (entry skipped)" % BAD_ENTRIES)
	_assert_error(data, "DayData: %s: npcs[3]: npc id must be a snake_case string (entry skipped)" % BAD_ENTRIES)
	assert_eq(data.get_errors().size(), 7, str(data.get_errors()))
	var ids: Array[String] = []
	for entry: Dictionary in data.get_discoveries():
		ids.append(entry["id"])
	assert_eq(ids, ["hedgehog", "frog"] as Array[String], "good entries stay, in file order")
	assert_eq(data.get_discoveries()[0]["hint"], "Hint one.", "the first duplicate wins")
	assert_eq(data.get_npc_ids(), ["emma", "mrs_wilson"] as Array[String])


# --- bad rules -----------------------------------------------------------------------------------


func test_bad_rules_are_skipped_one_by_one_and_the_good_ones_stay() -> void:
	var data: DayData = DayData.load_file(BAD_RULES)
	_assert_error(data, "DayData: %s: reflection.did[1]: unknown when key \"temperament\" (rule skipped)" % BAD_RULES)
	_assert_error(data, "DayData: %s: reflection.did[2]: bad when value for \"discoveries\"" % BAD_RULES)
	_assert_error(data, "DayData: %s: reflection.did[3]: text uses unknown slot {pet} (rule skipped)" % BAD_RULES)
	_assert_error(data, "DayData: %s: reflection.did[4]: text is empty (rule skipped)" % BAD_RULES)
	_assert_error(data, "DayData: %s: reflection.did[5]: rule is not an object (rule skipped)" % BAD_RULES)
	_assert_error(data, "DayData: %s: reflection.did[8]: bad when value for \"delta\"" % BAD_RULES)
	assert_eq(_texts(data, "did"), [
		"Good rule one for {puppy}.",
		"Good rule two with {found}.",
		"Final catch-all.",
	] as Array[String], "no half-apply: the good rules keep their order and nothing else changed")
	assert_eq(data.get_rules("did")[0]["when"], {"outcome": "DECLINED"})
	assert_eq(data.get_rules("did")[1]["when"], {"park": true})
	assert_eq(data.get_rules("did")[2]["when"], {})
	# The surviving list already ends open, so no fallback is appended to it.
	assert_false(DayData.FALLBACK_TEXTS["did"] in _texts(data, "did"))


func test_list_not_ending_in_an_empty_when_gets_the_fallback_appended() -> void:
	var data: DayData = DayData.load_file(BAD_RULES)
	_assert_error(data, "DayData: %s: reflection.responded: does not end with a rule whose when is empty" % BAD_RULES)
	assert_eq(_texts(data, "responded"), ["Only a bed rule.", DayData.FALLBACK_TEXTS["responded"]] as Array[String])
	assert_eq(data.get_rules("responded")[0]["when"], {"home": "bed"})
	assert_eq(data.get_rules("responded")[1]["when"], {})


func test_missing_list_falls_back_to_the_builtin_rule() -> void:
	var data: DayData = DayData.load_file(BAD_RULES)
	_assert_error(data, "DayData: %s: reflection.changed: missing list" % BAD_RULES)
	assert_eq(_texts(data, "changed"), [DayData.FALLBACK_TEXTS["changed"]] as Array[String])


func test_list_of_the_wrong_type_falls_back_to_the_builtin_rule() -> void:
	var data: DayData = DayData.load_file(BAD_RULES)
	_assert_error(data, "DayData: %s: reflection.next: has the wrong type (expected an array of rules)" % BAD_RULES)
	assert_eq(_texts(data, "next"), [DayData.FALLBACK_TEXTS["next"]] as Array[String])
	_assert_lists_end_open(data)


func test_list_whose_final_rule_is_bad_gets_the_fallback_after_the_good_rules() -> void:
	var data: DayData = DayData.load_file(LIST_LAST_BAD)
	_assert_error(data, "DayData: %s: reflection.did[1]: text uses unknown slot {nope} (rule skipped)" % LIST_LAST_BAD)
	_assert_error(data, "DayData: %s: reflection.did: does not end with a rule whose when is empty" % LIST_LAST_BAD)
	assert_eq(_texts(data, "did"), ["Park rule.", DayData.FALLBACK_TEXTS["did"]] as Array[String])
	assert_eq(_texts(data, "responded"), ["Custom responded."] as Array[String], "other lists untouched")
	assert_eq(data.get_errors().size(), 2)


func test_empty_list_gets_the_fallback_rule() -> void:
	var raw: Dictionary = _shipped()
	raw["reflection"]["did"] = []
	var data: DayData = DayData.from_data(raw, "empty list")
	_assert_error(data, "DayData: empty list: reflection.did: does not end with a rule whose when is empty")
	assert_eq(_texts(data, "did"), [DayData.FALLBACK_TEXTS["did"]] as Array[String])


func test_each_when_key_accepts_a_valid_value() -> void:
	var when: Dictionary = {
		"outcome": ["POSITIVE_GREETING", "DECLINED"],
		"tags_all": ["asked_questions"],
		"tags_any": ["observed_first", "noticed_discomfort"],
		"tags_none": ["pushed_past_discomfort"],
		"encounter": "completed",
		"park": false,
		"discoveries": "some",
		"home": ["bed", "sit"],
		"delta": {"bond": "up", "stress": "down", "energy": "same"},
		"familiarity": {"emma": "met", "cooper": "comfortable"},
		"npc": {"mrs_wilson": {"exists": true, "met": false, "tone": "calm", "tags_any": ["greeted"]}, "emma": {}},
	}
	var raw: Dictionary = _shipped()
	raw["reflection"]["did"] = [{"when": when, "text": "{puppy}, {found}, {missing_hint}."}, {"when": {}, "text": "Last."}]
	var data: DayData = DayData.from_data(raw)
	assert_eq(data.get_errors().size(), 0, str(data.get_errors()))
	assert_eq(data.get_rules("did")[0]["when"], when)
	var single: Dictionary = _shipped()
	single["reflection"]["did"] = [{"when": {"outcome": "DECLINED", "home": "none", "discoveries": "all", "encounter": "not_completed"}, "text": "x"}, {"when": {}, "text": "y"}]
	assert_eq(DayData.from_data(single).get_errors().size(), 0)


func test_bad_when_values_are_each_rejected_with_the_key_named() -> void:
	var bad: Dictionary = {
		"outcome": 5,
		"tags_all": "asked_questions",
		"tags_any": [],
		"tags_none": ["Not Snake"],
		"encounter": "done",
		"park": "yes",
		"discoveries": "many",
		"home": ["bed", "garage"],
		"delta": {"stamina": "up"},
		"familiarity": {"emma": "adored"},
		"npc": {"emma": {"tone": "grumpy"}},
	}
	for key: String in bad:
		var raw: Dictionary = _shipped()
		raw["reflection"]["did"] = [{"when": {key: bad[key]}, "text": "x"}, {"when": {}, "text": "Last."}]
		var data: DayData = DayData.from_data(raw, "case " + key)
		_assert_error(data, "DayData: case %s: reflection.did[0]: bad when value for \"%s\"" % [key, key])
		assert_eq(_texts(data, "did"), ["Last."] as Array[String], key + ": only that rule is skipped")
	# More shapes inside delta, familiarity and npc.
	var more: Array[Dictionary] = [
		{"delta": {"bond": "sideways"}},
		{"delta": "up"},
		{"familiarity": {"Emma": "met"}},
		{"npc": {"emma": {"seen": true}}},
		{"npc": {"emma": {"exists": "yes"}}},
		{"npc": {"emma": {"tags_any": [3]}}},
		{"npc": {"emma": "met"}},
		{"home": 3},
		{"outcome": ""},
	]
	for when: Dictionary in more:
		var raw: Dictionary = _shipped()
		raw["reflection"]["next"] = [{"when": when, "text": "x"}, {"when": {}, "text": "Last."}]
		var data: DayData = DayData.from_data(raw, "more")
		assert_eq(data.get_errors().size(), 1, str(when) + " -> " + str(data.get_errors()))
		_assert_error(data, "DayData: more: reflection.next[0]: bad when value")


func test_every_slot_in_a_rule_text_is_accepted_and_others_are_not() -> void:
	for slot: String in DayData.SLOTS:
		var raw: Dictionary = _shipped()
		raw["reflection"]["did"] = [{"when": {}, "text": "A {%s} here." % slot}]
		assert_eq(DayData.from_data(raw).get_errors().size(), 0, slot)
	for bad: String in ["{name}", "{}", "{PUPPY}", "{puppy }"]:
		var raw: Dictionary = _shipped()
		raw["reflection"]["did"] = [{"when": {}, "text": "A %s here." % bad}]
		var data: DayData = DayData.from_data(raw, "slot")
		_assert_error(data, "DayData: slot: reflection.did[0]: text uses unknown slot")
		assert_eq(_texts(data, "did"), [DayData.FALLBACK_TEXTS["did"]] as Array[String], bad)


func test_slots_outside_their_allowed_places_are_rejected() -> void:
	var raw: Dictionary = _shipped()
	raw["prompt"]["question"] = "How was it for {puppy}?"
	raw["homecoming"]["sit"] = "{puppy} sits near {found}."
	raw["card"]["thanks"] = "Thanks, {puppy}"
	var data: DayData = DayData.from_data(raw, "slots")
	_assert_error(data, "DayData: slots: prompt.question: uses unknown slot {puppy}")
	_assert_error(data, "DayData: slots: homecoming.sit: uses unknown slot {found}")
	_assert_error(data, "DayData: slots: card.thanks: uses unknown slot {puppy}")
	assert_eq(data.get_prompt(), DayData.FALLBACK_PROMPT)
	assert_eq(data.get_card(), DayData.FALLBACK_CARD)


func test_rule_with_a_wrong_shape_is_rejected() -> void:
	var cases: Array = [
		[{"text": "no when"}, "missing \"when\""],
		[{"when": {}}, "missing \"text\""],
		[{"when": [], "text": "x"}, "\"when\" is not an object"],
		[{"when": {}, "text": 5}, "text has the wrong type"],
		[{"when": {}, "text": "   "}, "text is empty"],
		[{"when": {}, "text": "x", "extra": 1}, "unknown rule key \"extra\""],
	]
	for case: Array in cases:
		var raw: Dictionary = _shipped()
		raw["reflection"]["did"] = [case[0], {"when": {}, "text": "Last."}]
		var data: DayData = DayData.from_data(raw, "shape")
		_assert_error(data, "DayData: shape: reflection.did[0]: " + case[1])
		assert_eq(_texts(data, "did"), ["Last."] as Array[String])


# --- copies --------------------------------------------------------------------------------------


func test_accessors_return_copies() -> void:
	var data: DayData = DayData.load_default()
	var prompt: Dictionary = data.get_prompt()
	prompt["question"] = "changed"
	assert_eq(data.get_prompt()["question"], "Done with the walk for today?")
	var card: Dictionary = data.get_card()
	card["title"] = "changed"
	assert_eq(data.get_card()["title"], "{puppy}'s first walk")
	var thresholds: Dictionary = data.get_thresholds()
	thresholds["bond"] = 99.0
	assert_eq(data.get_thresholds()["bond"], 3.0)
	var discoveries: Array[Dictionary] = data.get_discoveries()
	discoveries[0]["name"] = "changed"
	discoveries.pop_back()
	assert_eq(data.get_discoveries().size(), 5)
	assert_eq(data.get_discoveries()[0]["name"], "a hedgehog")
	var npcs: Array[String] = data.get_npc_ids()
	npcs.append("zed")
	assert_eq(data.get_npc_ids(), ["emma", "mrs_wilson"] as Array[String])
	var rules: Array[Dictionary] = data.get_rules("did")
	var count: int = rules.size()
	var first_text: String = rules[0]["text"]
	var first_when: Dictionary = rules[0]["when"].duplicate(true)
	rules[0]["text"] = "changed"
	rules[0]["when"]["park"] = true
	rules.clear()
	assert_eq(data.get_rules("did").size(), count)
	assert_eq(data.get_rules("did")[0]["text"], first_text)
	assert_eq(data.get_rules("did")[0]["when"], first_when)
	var errors: PackedStringArray = data.get_errors()
	errors.append("x")
	assert_eq(data.get_errors().size(), 0)


func test_accessors_return_copies_of_the_builtin_fallbacks_too() -> void:
	var first: DayData = DayData.new()
	first.get_prompt()["question"] = "changed"
	first.get_rules("did")[0]["text"] = "changed"
	first.get_rules("did")[0]["when"]["park"] = true
	var second: DayData = DayData.new()
	assert_eq(second.get_prompt(), DayData.FALLBACK_PROMPT)
	assert_eq(second.get_rules("did")[0]["text"], DayData.FALLBACK_TEXTS["did"])
	assert_eq(DayData.FALLBACK_PROMPT["question"], "Done with the walk for today?")


func test_loaded_rules_do_not_alias_the_source_dictionary() -> void:
	var raw: Dictionary = _shipped()
	var data: DayData = DayData.from_data(raw)
	var before: String = data.get_rules("did")[0]["text"]
	raw["reflection"]["did"][0]["text"] = "mutated after load"
	raw["discoveries"][0]["name"] = "mutated after load"
	assert_eq(data.get_rules("did")[0]["text"], before)
	assert_true(before != "mutated after load")
	assert_eq(data.get_discoveries()[0]["name"], "a hedgehog")


# --- small API edges -----------------------------------------------------------------------------


func test_unknown_home_and_line_are_safe() -> void:
	var data: DayData = DayData.load_default()
	assert_eq(data.get_homecoming_line("garage"), data.get_homecoming_line("none"))
	assert_eq(data.get_rules("sideways").size(), 0)


func test_constants_match_the_contract() -> void:
	assert_eq(DayData.LINES, ["did", "responded", "changed", "next"] as Array[String])
	assert_eq(DayData.HOMES, ["bed", "beside", "sit", "none"] as Array[String])
	assert_eq(DayData.SLOTS, ["puppy", "found", "missing_hint"] as Array[String])
	assert_eq(DayData.DEFAULT_PATH, "res://data/day/day.json")
	assert_eq(DayData.WHEN_KEYS.size(), 11)
	for key: String in ["outcome", "tags_all", "tags_any", "tags_none", "encounter", "park", "discoveries", "home", "delta", "familiarity", "npc"]:
		assert_has(DayData.WHEN_KEYS, key)

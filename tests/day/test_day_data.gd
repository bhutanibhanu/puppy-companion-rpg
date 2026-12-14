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


## Every list ends with an empty-when rule; a required line's last text is not empty, an optional line's is empty
## and marked optional (it says nothing).
func _assert_lists_end_open(data: DayData) -> void:
	for line: String in DayData.LINES:
		var rules: Array[Dictionary] = data.get_rules(line)
		assert_true(rules.size() >= 1, line + " has a rule")
		assert_eq(rules[-1]["when"], {}, line + " ends with an empty when")
		var empty_text: bool = String(rules[-1]["text"]).strip_edges().is_empty()
		if line in DayData.REQUIRED_LINES:
			assert_false(empty_text, line + " is a required line: its last text says something")
		else:
			assert_true(not empty_text or rules[-1].get("optional", false) == true, line + " last text is empty only when optional")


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
		if line in DayData.REQUIRED_LINES:
			assert_eq(rules[0], {"when": {}, "text": DayData.FALLBACK_TEXTS[line]})
		else:
			assert_eq(rules[0], {"when": {}, "text": "", "optional": true}, line + " falls back to silence")
	for page_id: String in DayData.PAGE_IDS:
		assert_eq(data.get_page_title(page_id), DayData.FALLBACK_PAGE_TITLES[page_id], page_id)
	assert_eq(data.get_next_max(), DayData.NEXT_MAX_DEFAULT)
	assert_eq(data.get_home_items(), DayData.FALLBACK_HOME_ITEMS)
	for key: String in DayData.PHRASE_KEYS:
		assert_eq(data.get_phrase(key), DayData.FALLBACK_PHRASES[key], key)


# --- the shipped file ----------------------------------------------------------------------------


func test_shipped_file_loads_with_no_errors() -> void:
	var data: DayData = DayData.load_default()
	assert_eq(data.get_errors().size(), 0, str(data.get_errors()))
	_assert_lists_end_open(data)


func test_shipped_file_exposes_every_part() -> void:
	var data: DayData = DayData.load_default()
	assert_eq(data.get_prompt(), {"question": "Done with the walk for today?", "yes": "Yes", "not_yet": "Not yet"})
	assert_eq(data.get_homecoming_line("bed"), "{puppy} wanders over to its bed and lies down beside it.")
	assert_eq(data.get_homecoming_line("beside"), "{puppy} lies down beside you.")
	assert_eq(data.get_homecoming_line("sit"), "{puppy} sits down beside you, home again.")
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
		assert_true(rules.size() >= 1, line + " has rules")
		assert_eq(rules[-1]["when"], {}, line + " ends in an empty-when rule")
		if line in DayData.REQUIRED_LINES:
			assert_false(String(rules[-1]["text"]).is_empty(), line + " fallback has text")
		else:
			assert_eq(rules[-1].get("optional", false), true, line + " ends in optional silence")
	assert_eq(data.get_next_max(), 2)
	assert_eq(data.get_page_title("emma"), "{emma_and_cooper}")
	assert_eq(data.get_page_title("looking"), "Looking back")
	var item_ids: Array[String] = []
	for item: Dictionary in data.get_home_items():
		item_ids.append(item["id"])
	assert_eq(item_ids, ["met", "fed", "played", "rested", "leash"] as Array[String])
	for key: String in DayData.PHRASE_KEYS:
		assert_false(data.get_phrase(key).is_empty(), key)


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
	assert_eq(DayData.FALLBACK_TEXTS.keys(), DayData.REQUIRED_LINES, "only the required lines have a fallback sentence")
	for line: String in DayData.REQUIRED_LINES:
		var text: String = DayData.FALLBACK_TEXTS[line]
		assert_eq(DayData._text_problem(text, DayData.SLOTS), "", line)
	assert_eq(DayData.FALLBACK_TEXTS["home_end"], "{puppy} came home with you.")
	assert_eq(DayData.FALLBACK_TEXTS["changed"], "That was your first walk together.", "neutral, claims no calm and no change")
	for slot: String in DayData.LEGACY_LINES:
		assert_eq(DayData._text_problem(DayData.FALLBACK_SUMMARY[slot], DayData.SLOTS), "", slot)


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
	assert_eq(_texts(data, "changed"), ["Custom changed."] as Array[String])
	assert_eq(_texts(data, "home_next"), ["Custom home_next."] as Array[String])
	assert_eq(data.get_next_max(), 2, "the pages section is fine")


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
	assert_eq(_texts(data, "changed"), [DayData.FALLBACK_TEXTS["changed"]] as Array[String])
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
	raw["reflection"]["changed"][-1]["_z"] = "note"
	raw["reflection"]["changed"][-1]["when"]["_w"] = "note"
	var data: DayData = DayData.from_data(raw)
	assert_eq(data.get_errors().size(), 0, str(data.get_errors()))
	assert_eq(data.get_rules("changed")[-1]["when"], {}, "a comment key inside when is dropped, so the rule still counts as empty")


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
	_assert_error(data, "DayData: %s: reflection.changed[1]: unknown when key \"temperament\" (rule skipped)" % BAD_RULES)
	_assert_error(data, "DayData: %s: reflection.changed[2]: bad when value for \"discoveries\"" % BAD_RULES)
	_assert_error(data, "DayData: %s: reflection.changed[3]: text uses unknown slot {pet} (rule skipped)" % BAD_RULES)
	_assert_error(data, "DayData: %s: reflection.changed[4]: text is empty (rule skipped)" % BAD_RULES)
	_assert_error(data, "DayData: %s: reflection.changed[5]: rule is not an object (rule skipped)" % BAD_RULES)
	_assert_error(data, "DayData: %s: reflection.changed[8]: bad when value for \"delta\"" % BAD_RULES)
	_assert_error(data, "DayData: %s: reflection.changed[9]: bad when value for \"home_fact\"" % BAD_RULES)
	_assert_error(data, "DayData: %s: reflection.changed[10]: line changed always says something: its rules cannot be optional" % BAD_RULES)
	assert_eq(_texts(data, "changed"), [
		"Good rule one for {puppy}.",
		"Good rule two with {found}.",
		"Final catch-all.",
	] as Array[String], "no half-apply: the good rules keep their order and nothing else changed")
	assert_eq(data.get_rules("changed")[0]["when"], {"outcome": "DECLINED"})
	assert_eq(data.get_rules("changed")[1]["when"], {"park": true})
	assert_eq(data.get_rules("changed")[2]["when"], {})
	# The surviving list already ends open, so no fallback is appended to it.
	assert_false(DayData.FALLBACK_TEXTS["changed"] in _texts(data, "changed"))


func test_list_not_ending_in_an_empty_when_gets_the_fallback_appended() -> void:
	var data: DayData = DayData.load_file(BAD_RULES)
	_assert_error(data, "DayData: %s: reflection.home_end: does not end with a rule whose when is empty" % BAD_RULES)
	assert_eq(_texts(data, "home_end"), ["Only a bed rule.", DayData.FALLBACK_TEXTS["home_end"]] as Array[String])
	assert_eq(data.get_rules("home_end")[0]["when"], {"home": "bed"})
	assert_eq(data.get_rules("home_end")[1]["when"], {})


func test_missing_list_falls_back_to_the_builtin_rule() -> void:
	var data: DayData = DayData.load_file(BAD_RULES)
	_assert_error(data, "DayData: %s: reflection.emma_chose: missing list" % BAD_RULES)
	assert_eq(_texts(data, "emma_chose"), [""] as Array[String], "an optional line falls back to saying nothing")
	assert_eq(data.get_rules("emma_chose")[0].get("optional", false), true)


func test_list_of_the_wrong_type_falls_back_to_the_builtin_rule() -> void:
	var data: DayData = DayData.load_file(BAD_RULES)
	_assert_error(data, "DayData: %s: reflection.home_next: has the wrong type (expected an array of rules)" % BAD_RULES)
	assert_eq(_texts(data, "home_next"), [""] as Array[String], "an optional line falls back to silence")
	_assert_lists_end_open(data)


func test_list_whose_final_rule_is_bad_gets_the_fallback_after_the_good_rules() -> void:
	var data: DayData = DayData.load_file(LIST_LAST_BAD)
	_assert_error(data, "DayData: %s: reflection.changed[1]: text uses unknown slot {nope} (rule skipped)" % LIST_LAST_BAD)
	_assert_error(data, "DayData: %s: reflection.changed: does not end with a rule whose when is empty" % LIST_LAST_BAD)
	assert_eq(_texts(data, "changed"), ["Park rule.", DayData.FALLBACK_TEXTS["changed"]] as Array[String])
	assert_eq(_texts(data, "home_end"), ["Custom home_end."] as Array[String], "other lists untouched")
	assert_eq(data.get_errors().size(), 2)


func test_empty_list_gets_the_fallback_rule() -> void:
	var raw: Dictionary = _shipped()
	raw["reflection"]["changed"] = []
	var data: DayData = DayData.from_data(raw, "empty list")
	_assert_error(data, "DayData: empty list: reflection.changed: does not end with a rule whose when is empty")
	assert_eq(_texts(data, "changed"), [DayData.FALLBACK_TEXTS["changed"]] as Array[String])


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
		"npc": {"mrs_wilson": {"exists": true, "met": false, "tone": "calm", "tags_any": ["greeted"],
				"tags_all": ["a_tag"], "tags_none": ["b_tag"], "outcome_id": ["petted_slowly", "petted_after_sniff"],
				"familiarity": {"mrs_wilson": "met"}}, "emma": {}},
		"home_fact": {"met": true, "fed": false, "any": true},
	}
	var raw: Dictionary = _shipped()
	raw["reflection"]["changed"] = [{"when": when, "text": "{puppy}, {found}, {missing_hint}."}, {"when": {}, "text": "Last."}]
	var data: DayData = DayData.from_data(raw)
	assert_eq(data.get_errors().size(), 0, str(data.get_errors()))
	assert_eq(data.get_rules("changed")[0]["when"], when)
	var single: Dictionary = _shipped()
	single["reflection"]["changed"] = [{"when": {"outcome": "DECLINED", "home": "none", "discoveries": "all", "encounter": "not_completed"}, "text": "x"}, {"when": {}, "text": "y"}]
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
		"home_fact": {"nap": true},
	}
	for key: String in bad:
		var raw: Dictionary = _shipped()
		raw["reflection"]["changed"] = [{"when": {key: bad[key]}, "text": "x"}, {"when": {}, "text": "Last."}]
		var data: DayData = DayData.from_data(raw, "case " + key)
		_assert_error(data, "DayData: case %s: reflection.changed[0]: bad when value for \"%s\"" % [key, key])
		assert_eq(_texts(data, "changed"), ["Last."] as Array[String], key + ": only that rule is skipped")
	# More shapes inside delta, familiarity and npc.
	var more: Array[Dictionary] = [
		{"delta": {"bond": "sideways"}},
		{"delta": "up"},
		{"familiarity": {"Emma": "met"}},
		{"npc": {"emma": {"seen": true}}},
		{"npc": {"emma": {"exists": "yes"}}},
		{"npc": {"emma": {"tags_any": [3]}}},
		{"npc": {"emma": "met"}},
		{"npc": {"emma": {"outcome_id": 4}}},
		{"npc": {"emma": {"familiarity": {"emma": "adored"}}}},
		{"npc": {"emma": {"tags_none": []}}},
		{"home_fact": {"met": "yes"}},
		{"home_fact": {}},
		{"home_fact": "met"},
		{"home": 3},
		{"outcome": ""},
	]
	for when: Dictionary in more:
		var raw: Dictionary = _shipped()
		raw["reflection"]["home_next"] = [{"when": when, "text": "x"}, {"when": {}, "text": "Last."}]
		var data: DayData = DayData.from_data(raw, "more")
		assert_eq(data.get_errors().size(), 1, str(when) + " -> " + str(data.get_errors()))
		_assert_error(data, "DayData: more: reflection.home_next[0]: bad when value")


func test_every_slot_in_a_rule_text_is_accepted_and_others_are_not() -> void:
	for slot: String in DayData.SLOTS:
		var raw: Dictionary = _shipped()
		raw["reflection"]["changed"] = [{"when": {}, "text": "A {%s} here." % slot}]
		assert_eq(DayData.from_data(raw).get_errors().size(), 0, slot)
	for bad: String in ["{name}", "{}", "{PUPPY}", "{puppy }"]:
		var raw: Dictionary = _shipped()
		raw["reflection"]["changed"] = [{"when": {}, "text": "A %s here." % bad}]
		var data: DayData = DayData.from_data(raw, "slot")
		_assert_error(data, "DayData: slot: reflection.changed[0]: text uses unknown slot")
		assert_eq(_texts(data, "changed"), [DayData.FALLBACK_TEXTS["changed"]] as Array[String], bad)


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
		[{"when": {}, "text": "x", "optional": "yes"}, "\"optional\" must be true or false"],
		[{"when": {}, "text": "", "optional": false}, "text is empty"],
		[{"when": {}, "text": "", "optional": true}, "line changed always says something"],
	]
	for case: Array in cases:
		var raw: Dictionary = _shipped()
		raw["reflection"]["changed"] = [case[0], {"when": {}, "text": "Last."}]
		var data: DayData = DayData.from_data(raw, "shape")
		_assert_error(data, "DayData: shape: reflection.changed[0]: " + case[1])
		assert_eq(_texts(data, "changed"), ["Last."] as Array[String])


# --- pages, home items, phrases --------------------------------------------------------------------


func test_bad_pages_section_falls_back_as_a_whole() -> void:
	var cases: Array = [
		[{"titles": {"home": "A", "emma": "B", "along": "C"}, "next_max": 2}, "pages.titles.looking: missing key"],
		[{"titles": {"home": "A", "emma": "B", "along": "C", "looking": "{found}"}, "next_max": 2}, "uses unknown slot {found}"],
		[{"titles": {"home": "A", "emma": "B", "along": "C", "looking": "D"}, "next_max": 0}, "pages.next_max: must be a whole number from 1 to 3"],
		[{"titles": {"home": "A", "emma": "B", "along": "C", "looking": "D"}, "next_max": 4}, "pages.next_max: must be a whole number from 1 to 3"],
		[{"titles": {"home": "A", "emma": "B", "along": "C", "looking": "D"}, "next_max": 1.5}, "pages.next_max: must be a whole number from 1 to 3"],
		[{"titles": {"home": "A", "emma": "B", "along": "C", "looking": "D"}, "next_max": "two"}, "pages.next_max: must be a whole number from 1 to 3"],
		[{"next_max": 2}, "pages.titles: missing or not an object"],
	]
	for case: Array in cases:
		var raw: Dictionary = _shipped()
		raw["pages"] = case[0]
		var data: DayData = DayData.from_data(raw, "pages")
		_assert_error(data, case[1])
		assert_eq(data.get_next_max(), DayData.NEXT_MAX_DEFAULT, str(case[0]))
		assert_eq(data.get_page_title("looking"), DayData.FALLBACK_PAGE_TITLES["looking"], str(case[0]))
	var good: Dictionary = _shipped()
	good["pages"] = {"titles": {"home": "A", "emma": "{cooper}", "along": "C", "looking": "D"}, "next_max": 3}
	var loaded: DayData = DayData.from_data(good)
	assert_eq(loaded.get_errors().size(), 0, str(loaded.get_errors()))
	assert_eq(loaded.get_next_max(), 3)
	assert_eq(loaded.get_page_title("emma"), "{cooper}")


func test_bad_home_items_fall_back_as_a_whole() -> void:
	var cases: Array = [
		[[{"id": "met", "phrase": "x"}], "must list every id"],
		[[{"id": "met", "phrase": "x"}, {"id": "met", "phrase": "y"}], "duplicate id \"met\""],
		[[{"id": "nap", "phrase": "x"}], "id must be one of"],
		[[{"id": "met", "phrase": ""}], "is empty"],
		[[{"id": "met", "phrase": "{found}"}], "uses unknown slot {found}"],
		[["met"], "entry is not an object"],
		[[{"id": "met", "phrase": "x", "first": ""}], "is empty"],
		[[{"id": "met", "phrase": "x", "first": 5}], "home_items[0].first"],
		[[{"id": "met", "phrase": "x", "first": "{found}"}], "uses unknown slot {found}"],
		[[{"id": "met", "phrase": "x", "later": "y"}], "home_items[0]"],
	]
	for case: Array in cases:
		var raw: Dictionary = _shipped()
		raw["home_items"] = case[0]
		var data: DayData = DayData.from_data(raw, "items")
		_assert_error(data, case[1])
		assert_eq(data.get_home_items(), DayData.FALLBACK_HOME_ITEMS, str(case[0]))
	var reordered: Dictionary = _shipped()
	reordered["home_items"] = [
		{"id": "leash", "phrase": "a"}, {"id": "rested", "phrase": "b"}, {"id": "played", "phrase": "c"},
		{"id": "fed", "phrase": "d"}, {"id": "met", "phrase": "e {puppy}"},
	]
	var loaded: DayData = DayData.from_data(reordered)
	assert_eq(loaded.get_errors().size(), 0, str(loaded.get_errors()))
	assert_eq(loaded.get_home_items()[0], {"id": "leash", "phrase": "a", "first": "a", "variants": []}, "the file's order is kept; a missing first is the phrase")
	var with_first: Dictionary = _shipped()
	with_first["home_items"][1]["first"] = "filled {puppy}'s dish"
	var kept: DayData = DayData.from_data(with_first)
	assert_eq(kept.get_errors().size(), 0, str(kept.get_errors()))
	assert_eq(kept.get_home_items()[1]["first"], "filled {puppy}'s dish", "an explicit first is kept")


func test_bad_phrases_fall_back_as_a_whole() -> void:
	var raw: Dictionary = _shipped()
	raw["phrases"] = {"asked": "x", "observed": "y", "unvisited_emma": "{prep}", "unvisited_wilson": "z"}
	var data: DayData = DayData.from_data(raw, "phrases")
	_assert_error(data, "phrases.unvisited_emma: uses unknown slot {prep}")
	for key: String in DayData.PHRASE_KEYS:
		assert_eq(data.get_phrase(key), DayData.FALLBACK_PHRASES[key], key)
	var missing: Dictionary = _shipped()
	missing.erase("phrases")
	missing.erase("pages")
	missing.erase("home_items")
	var gone: DayData = DayData.from_data(missing, "gone")
	_assert_error(gone, "gone: phrases: missing section")
	_assert_error(gone, "gone: pages: missing section")
	_assert_error(gone, "gone: home_items: missing section")
	assert_eq(gone.get_home_items(), DayData.FALLBACK_HOME_ITEMS)


func test_an_optional_rule_may_be_silent_only_in_a_non_required_line() -> void:
	var raw: Dictionary = _shipped()
	raw["reflection"]["emma_next"] = [
		{"when": {"outcome": "DECLINED"}, "text": "", "optional": true},
		{"when": {}, "text": "", "optional": true},
	]
	var data: DayData = DayData.from_data(raw)
	assert_eq(data.get_errors().size(), 0, str(data.get_errors()))
	assert_eq(data.get_rules("emma_next")[0], {"when": {"outcome": "DECLINED"}, "text": "", "optional": true})
	assert_eq(data.get_rules("emma_next")[1]["optional"], true)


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
	var items: Array[Dictionary] = data.get_home_items()
	items[0]["phrase"] = "changed"
	items.clear()
	assert_eq(data.get_home_items().size(), 5)
	assert_eq(data.get_home_items()[0]["id"], "met")
	var npcs: Array[String] = data.get_npc_ids()
	npcs.append("zed")
	assert_eq(data.get_npc_ids(), ["emma", "mrs_wilson"] as Array[String])
	var rules: Array[Dictionary] = data.get_rules("changed")
	var count: int = rules.size()
	var first_text: String = rules[0]["text"]
	var first_when: Dictionary = rules[0]["when"].duplicate(true)
	rules[0]["text"] = "changed"
	rules[0]["when"]["park"] = true
	rules.clear()
	assert_eq(data.get_rules("changed").size(), count)
	assert_eq(data.get_rules("changed")[0]["text"], first_text)
	assert_eq(data.get_rules("changed")[0]["when"], first_when)
	var errors: PackedStringArray = data.get_errors()
	errors.append("x")
	assert_eq(data.get_errors().size(), 0)


func test_accessors_return_copies_of_the_builtin_fallbacks_too() -> void:
	var first: DayData = DayData.new()
	first.get_prompt()["question"] = "changed"
	first.get_rules("changed")[0]["text"] = "changed"
	first.get_rules("changed")[0]["when"]["park"] = true
	var second: DayData = DayData.new()
	assert_eq(second.get_prompt(), DayData.FALLBACK_PROMPT)
	assert_eq(second.get_rules("changed")[0]["text"], DayData.FALLBACK_TEXTS["changed"])
	assert_eq(DayData.FALLBACK_PROMPT["question"], "Done with the walk for today?")


func test_loaded_rules_do_not_alias_the_source_dictionary() -> void:
	var raw: Dictionary = _shipped()
	var data: DayData = DayData.from_data(raw)
	var before: String = data.get_rules("changed")[0]["text"]
	raw["reflection"]["changed"][0]["text"] = "mutated after load"
	raw["discoveries"][0]["name"] = "mutated after load"
	assert_eq(data.get_rules("changed")[0]["text"], before)
	assert_true(before != "mutated after load")
	assert_eq(data.get_discoveries()[0]["name"], "a hedgehog")


# --- small API edges -----------------------------------------------------------------------------


func test_unknown_home_and_line_are_safe() -> void:
	var data: DayData = DayData.load_default()
	assert_eq(data.get_homecoming_line("garage"), data.get_homecoming_line("none"))
	assert_eq(data.get_rules("sideways").size(), 0)
	for legacy: String in ["did", "responded", "next"]:
		assert_eq(data.get_rules(legacy).size(), 0, legacy + " is a summary slot, not a data list")
	assert_eq(data.get_page_title("sideways"), "")
	assert_eq(data.get_phrase("sideways"), "")


func test_constants_match_the_contract() -> void:
	assert_eq(DayData.LINES.size(), 12)
	var page_lines: Array[String] = []
	for page: Dictionary in DayData.PAGES:
		page_lines.append_array(page["lines"])
	assert_eq(page_lines, DayData.LINES, "PAGES and LINES are one schema")
	assert_eq(DayData.PAGE_IDS, ["home", "emma", "along", "looking"] as Array[String])
	assert_eq(DayData.REQUIRED_LINES, ["changed", "home_end"] as Array[String])
	assert_eq(DayData.LEGACY_LINES, ["did", "responded", "changed", "next"] as Array[String])
	assert_eq(DayData.NEXT_LINES, ["emma_next", "wilson_next", "still_out", "home_next"] as Array[String])
	for line: String in DayData.NEXT_LINES:
		assert_has(DayData.LINES, line)
	for slot: String in DayData.LEGACY_LINES:
		for source_line: String in DayData.SUMMARY_SOURCES[slot]:
			assert_has(DayData.LINES, source_line)
	assert_eq(DayData.HOMES, ["bed", "beside", "sit", "none"] as Array[String])
	assert_eq(DayData.SLOTS, ["puppy", "found", "missing_hint", "prep", "checked", "cooper", "emma_and_cooper", "unvisited"] as Array[String])
	assert_eq(DayData.DEFAULT_PATH, "res://data/day/day.json")
	assert_eq(DayData.WHEN_KEYS.size(), 12)
	for key: String in ["outcome", "tags_all", "tags_any", "tags_none", "encounter", "park", "discoveries", "home", "delta", "familiarity", "npc", "home_fact"]:
		assert_has(DayData.WHEN_KEYS, key)

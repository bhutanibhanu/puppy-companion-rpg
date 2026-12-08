## ReflectionRules (day-flow T5): the engine that picks the four lines (design §5). Uses small synthetic
## rule files built through DayData.from_data (never the shipped wording, that is T6) and hand-made
## sources dictionaries in the shape ReflectionSources produces. Covers every `when` key (match,
## non-match, wrong-type or missing source), the delta words and the no-snapshot case, some / all / none,
## familiarity at-least and the highest level across npcs, the npc sub-keys with an absent id, every slot,
## both slot guards, first-match order, the four fallbacks, exactly four lines, determinism and malformed
## sources.
extends "res://tests/test_case.gd"

const ReflectionRules := preload("res://scripts/day/reflection_rules.gd")
const DayData := preload("res://scripts/day/day_data.gd")

const RULES_PATH: String = "res://scripts/day/reflection_rules.gd"
const STATS: Array[String] = ["bond", "confidence", "social_comfort", "energy", "stress"]
const IDS: Array[String] = ["hedgehog", "cat", "duckling", "frog", "bunny"]


# --- fixtures ------------------------------------------------------------------------------------


func _discoveries() -> Array:
	var out: Array = []
	for id: String in IDS:
		out.append({"id": id, "name": "a " + id, "hint": "hint of the %s" % id})
	return out


## A complete valid root. `lists` maps a line to its rules; a line without rules gets only its fallback,
## and every list ends with {when: {}, text: "fb <line>"}.
func _root(lists: Dictionary = {}, thresholds: Dictionary = {}) -> Dictionary:
	var reflection: Dictionary = {}
	for line: String in DayData.LINES:
		var rules: Array = []
		if lists.has(line):
			rules.append_array(lists[line])
		rules.append({"when": {}, "text": "fb " + line})
		reflection[line] = rules
	var limits: Dictionary = {}
	for stat: String in STATS:
		limits[stat] = thresholds.get(stat, 3)
	return {
		"prompt": {"question": "Done?", "yes": "Yes", "not_yet": "Not yet"},
		"homecoming": {"bed": "bed", "beside": "beside", "sit": "sit", "none": "none"},
		"card": {"title": "{puppy}'s walk", "continue": "Go on", "thanks": "Thanks", "back": "Back", "quit": "Quit"},
		"thresholds": limits,
		"discoveries": _discoveries(),
		"npcs": ["emma", "mrs_wilson"],
		"reflection": reflection,
	}


func _data(lists: Dictionary = {}, thresholds: Dictionary = {}) -> DayData:
	var data: DayData = DayData.from_data(_root(lists, thresholds), "<test>")
	assert_eq(data.get_errors().size(), 0, "the synthetic file must be valid: %s" % str(data.get_errors()))
	return data


## A full sources dictionary of no-ops; `over` replaces keys inside each section it names.
func _src(over: Dictionary = {}) -> Dictionary:
	var deltas: Dictionary = {}
	for stat: String in STATS:
		deltas[stat] = 0.0
	var out: Dictionary = {
		"puppy": {"name": "Biscuit", "has_snapshot": true, "deltas": deltas, "home": "none"},
		"encounter": {"completed": false, "outcome": "", "tags": []},
		"walk": {"discovered": [], "arrived_park": false},
		"npcs": {},
	}
	for section: String in over:
		if over[section] is Dictionary and out.get(section) is Dictionary:
			out[section].merge(over[section], true)
		else:
			out[section] = over[section]
	return out


func _npc(over: Dictionary = {}) -> Dictionary:
	var out: Dictionary = {
		"exists": true,
		"met": false,
		"relationship": "stranger",
		"tags": [],
		"last_outcome": {"id": "", "tone": ""},
		"familiarity": {},
	}
	out.merge(over, true)
	return out


func _four(a: String, b: String, c: String, d: String) -> Array[String]:
	return [a, b, c, d]


func _hit(when: Dictionary, sources: Dictionary, data: DayData = null) -> bool:
	return ReflectionRules.matches(when, sources, data if data != null else _data())


func _found(ids: Array) -> Dictionary:
	return _src({"walk": {"discovered": ids}})


func _delta(stat: String, value: Variant, snapshot: bool = true) -> Dictionary:
	return _src({"puppy": {"has_snapshot": snapshot, "deltas": {stat: value}}})


# --- shape ---------------------------------------------------------------------------------------


func test_build_returns_exactly_four_strings_in_line_order() -> void:
	var lists: Dictionary = {}
	for line: String in DayData.LINES:
		lists[line] = [{"when": {}, "text": "text of " + line}]
	var out: Array[String] = ReflectionRules.build(_src(), _data(lists))
	assert_eq(out.size(), 4)
	for i: int in range(4):
		assert_eq(out[i], "text of " + DayData.LINES[i])


func test_each_line_uses_its_own_list() -> void:
	var data: DayData = _data({
		"did": [{"when": {"outcome": "a"}, "text": "did a"}],
		"responded": [{"when": {"outcome": "b"}, "text": "responded b"}],
	})
	var out: Array[String] = ReflectionRules.build(_src({"encounter": {"outcome": "b"}}), data)
	assert_eq(out, _four("fb did", "responded b", "fb changed", "fb next"))


func test_empty_when_matches_anything() -> void:
	assert_true(_hit({}, _src()))
	assert_true(_hit({}, {}))
	assert_true(_hit({"_note": "a comment key is ignored"}, {}))


func test_unknown_when_key_never_matches() -> void:
	assert_false(_hit({"temperament": "calm"}, _src()))


func test_all_keys_are_anded() -> void:
	var sources: Dictionary = _src({"encounter": {"outcome": "greeted", "tags": ["asked"]}, "walk": {"arrived_park": true}})
	assert_true(_hit({"outcome": "greeted", "tags_any": ["asked"], "park": true}, sources))
	assert_false(_hit({"outcome": "greeted", "tags_any": ["asked"], "park": false}, sources))
	assert_false(_hit({"outcome": "other", "tags_any": ["asked"], "park": true}, sources))
	assert_false(_hit({"outcome": "greeted", "tags_any": ["nope"], "park": true}, sources))


# --- outcome -------------------------------------------------------------------------------------


func test_outcome_string_and_list() -> void:
	var sources: Dictionary = _src({"encounter": {"outcome": "calm_observation"}})
	assert_true(_hit({"outcome": "calm_observation"}, sources))
	assert_false(_hit({"outcome": "declined"}, sources))
	assert_true(_hit({"outcome": ["declined", "calm_observation"]}, sources))
	assert_false(_hit({"outcome": ["declined", "overwhelmed"]}, sources))


func test_empty_or_missing_outcome_never_matches_a_given_outcome() -> void:
	assert_false(_hit({"outcome": "declined"}, _src()))
	assert_false(_hit({"outcome": ["declined", ""]}, _src()))
	assert_false(_hit({"outcome": ""}, _src()))
	assert_false(_hit({"outcome": "declined"}, {}))
	assert_false(_hit({"outcome": "declined"}, {"encounter": "declined"}))
	assert_false(_hit({"outcome": "declined"}, {"encounter": {"outcome": 5}}))


func test_outcome_with_a_wrong_typed_when_value_does_not_match() -> void:
	assert_false(_hit({"outcome": 5}, _src({"encounter": {"outcome": "declined"}})))


# --- tags ----------------------------------------------------------------------------------------


func test_tags_all() -> void:
	var sources: Dictionary = _src({"encounter": {"tags": ["asked", "watched", "gave_room"]}})
	assert_true(_hit({"tags_all": ["asked", "watched"]}, sources))
	assert_true(_hit({"tags_all": ["gave_room"]}, sources))
	assert_false(_hit({"tags_all": ["asked", "ended_early"]}, sources))


func test_tags_any() -> void:
	var sources: Dictionary = _src({"encounter": {"tags": ["asked"]}})
	assert_true(_hit({"tags_any": ["watched", "asked"]}, sources))
	assert_false(_hit({"tags_any": ["watched", "gave_room"]}, sources))


func test_tags_none() -> void:
	var sources: Dictionary = _src({"encounter": {"tags": ["asked"]}})
	assert_true(_hit({"tags_none": ["watched", "gave_room"]}, sources))
	assert_false(_hit({"tags_none": ["watched", "asked"]}, sources))


func test_tags_with_missing_or_malformed_source() -> void:
	for sources: Dictionary in [{}, {"encounter": 3}, {"encounter": {"tags": "asked"}}, {"encounter": {"tags": null}}]:
		assert_false(_hit({"tags_all": ["asked"]}, sources))
		assert_false(_hit({"tags_any": ["asked"]}, sources))
		assert_true(_hit({"tags_none": ["asked"]}, sources), "no readable tags means none is present")
	# Non-String entries are ignored, the Strings still count.
	var mixed: Dictionary = _src({"encounter": {"tags": [1, null, "asked"]}})
	assert_true(_hit({"tags_all": ["asked"]}, mixed))


func test_tags_with_a_wrong_typed_when_value_do_not_match() -> void:
	var sources: Dictionary = _src({"encounter": {"tags": ["asked"]}})
	assert_false(_hit({"tags_all": "asked"}, sources))
	assert_false(_hit({"tags_any": "asked"}, sources))
	assert_false(_hit({"tags_none": "watched"}, sources))


# --- encounter / park ----------------------------------------------------------------------------


func test_encounter_completed_and_not_completed() -> void:
	var done: Dictionary = _src({"encounter": {"completed": true}})
	var not_done: Dictionary = _src()
	assert_true(_hit({"encounter": "completed"}, done))
	assert_false(_hit({"encounter": "not_completed"}, done))
	assert_false(_hit({"encounter": "completed"}, not_done))
	assert_true(_hit({"encounter": "not_completed"}, not_done))


func test_encounter_with_missing_or_wrong_typed_source() -> void:
	for sources: Dictionary in [{}, {"encounter": "x"}, {"encounter": {"completed": "true"}}, {"encounter": {"completed": 1}}]:
		assert_false(_hit({"encounter": "completed"}, sources), "only Bool true is completed")
		assert_true(_hit({"encounter": "not_completed"}, sources))


func test_park() -> void:
	var at_park: Dictionary = _src({"walk": {"arrived_park": true}})
	assert_true(_hit({"park": true}, at_park))
	assert_false(_hit({"park": false}, at_park))
	assert_false(_hit({"park": true}, _src()))
	assert_true(_hit({"park": false}, _src()))


func test_park_with_missing_or_wrong_typed_source() -> void:
	for sources: Dictionary in [{}, {"walk": []}, {"walk": {"arrived_park": "true"}}, {"walk": {"arrived_park": 1}}]:
		assert_false(_hit({"park": true}, sources))
		assert_true(_hit({"park": false}, sources))
	assert_false(_hit({"park": "true"}, _src({"walk": {"arrived_park": true}})), "a wrong-typed when value never matches")


# --- discoveries ---------------------------------------------------------------------------------


func test_discoveries_none() -> void:
	assert_true(_hit({"discoveries": "none"}, _found([])))
	assert_false(_hit({"discoveries": "none"}, _found(["cat"])))
	assert_false(_hit({"discoveries": "none"}, _found(IDS)))


func test_discoveries_some_includes_all_of_them() -> void:
	assert_false(_hit({"discoveries": "some"}, _found([])))
	assert_true(_hit({"discoveries": "some"}, _found(["cat"])))
	assert_true(_hit({"discoveries": "some"}, _found(["hedgehog", "frog", "bunny"])))
	assert_true(_hit({"discoveries": "some"}, _found(IDS)), "some means at least one, so all counts")


func test_discoveries_all_needs_every_id() -> void:
	assert_true(_hit({"discoveries": "all"}, _found(IDS)))
	assert_false(_hit({"discoveries": "all"}, _found(["hedgehog", "cat", "duckling", "frog"])))
	assert_false(_hit({"discoveries": "all"}, _found([])))


func test_discoveries_all_is_false_when_the_data_lists_none() -> void:
	var root: Dictionary = _root()
	root["discoveries"] = []
	var data: DayData = DayData.from_data(root, "<test>")
	assert_false(_hit({"discoveries": "all"}, _found([]), data), "an empty list is never all")
	assert_true(_hit({"discoveries": "none"}, _found([]), data))
	assert_false(_hit({"discoveries": "some"}, _found(["cat"]), data), "an id the data does not know is ignored")


func test_discoveries_ignore_unknown_ids_and_duplicates() -> void:
	assert_true(_hit({"discoveries": "none"}, _found(["dragon"])))
	assert_true(_hit({"discoveries": "some"}, _found(["dragon", "cat"])))
	assert_false(_hit({"discoveries": "all"}, _found(["cat", "cat", "cat", "cat", "cat"])))


func test_discoveries_with_missing_or_wrong_typed_source() -> void:
	for sources: Dictionary in [{}, {"walk": 4}, {"walk": {"discovered": "cat"}}, {"walk": {"discovered": [1, null]}}]:
		assert_true(_hit({"discoveries": "none"}, sources))
		assert_false(_hit({"discoveries": "some"}, sources))
		assert_false(_hit({"discoveries": "all"}, sources))


# --- home ----------------------------------------------------------------------------------------


func test_home_string_and_list() -> void:
	var sources: Dictionary = _src({"puppy": {"home": "bed"}})
	assert_true(_hit({"home": "bed"}, sources))
	assert_false(_hit({"home": "sit"}, sources))
	assert_true(_hit({"home": ["sit", "bed"]}, sources))
	assert_false(_hit({"home": ["sit", "beside"]}, sources))


func test_home_none_is_a_real_value() -> void:
	var sources: Dictionary = _src({"puppy": {"home": "none"}})
	assert_true(_hit({"home": "none"}, sources))
	assert_false(_hit({"home": ["bed", "beside", "sit"]}, sources))


func test_home_with_missing_or_wrong_typed_source() -> void:
	for sources: Dictionary in [{}, {"puppy": "x"}, {"puppy": {"home": 3}}, {"puppy": {"home": ""}}]:
		for home: String in DayData.HOMES:
			assert_false(_hit({"home": home}, sources))
		assert_false(_hit({"home": DayData.HOMES}, sources))


# --- delta ---------------------------------------------------------------------------------------


func test_delta_words_at_the_threshold() -> void:
	# threshold 3 for every stat in the fixture
	assert_true(_hit({"delta": {"bond": "up"}}, _delta("bond", 3.0)), "delta == threshold is up")
	assert_true(_hit({"delta": {"bond": "up"}}, _delta("bond", 7.5)))
	assert_false(_hit({"delta": {"bond": "up"}}, _delta("bond", 2.9)))
	assert_true(_hit({"delta": {"bond": "down"}}, _delta("bond", -3.0)), "delta == -threshold is down")
	assert_true(_hit({"delta": {"bond": "down"}}, _delta("bond", -9.0)))
	assert_false(_hit({"delta": {"bond": "down"}}, _delta("bond", -2.9)))


func test_delta_same_is_strictly_inside_the_band() -> void:
	for value: float in [0.0, 2.99, -2.99, 1.5]:
		assert_true(_hit({"delta": {"stress": "same"}}, _delta("stress", value)), "same at %s" % value)
	for value: float in [3.0, -3.0, 10.0, -10.0]:
		assert_false(_hit({"delta": {"stress": "same"}}, _delta("stress", value)), "not same at %s" % value)


func test_delta_each_word_excludes_the_others() -> void:
	var up: Dictionary = _delta("energy", 4.0)
	assert_true(_hit({"delta": {"energy": "up"}}, up))
	assert_false(_hit({"delta": {"energy": "down"}}, up))
	assert_false(_hit({"delta": {"energy": "same"}}, up))
	var down: Dictionary = _delta("energy", -4.0)
	assert_false(_hit({"delta": {"energy": "up"}}, down))
	assert_true(_hit({"delta": {"energy": "down"}}, down))
	assert_false(_hit({"delta": {"energy": "same"}}, down))


func test_delta_uses_the_threshold_of_each_stat() -> void:
	var data: DayData = _data({}, {"bond": 1, "confidence": 2.5, "social_comfort": 5, "energy": 3, "stress": 10})
	var deltas: Dictionary = {"bond": 1.0, "confidence": 2.0, "social_comfort": 4.0, "energy": 3.0, "stress": -10.0}
	var sources: Dictionary = _src({"puppy": {"deltas": deltas}})
	assert_true(_hit({"delta": {"bond": "up"}}, sources, data))
	assert_true(_hit({"delta": {"confidence": "same"}}, sources, data))
	assert_true(_hit({"delta": {"social_comfort": "same"}}, sources, data))
	assert_true(_hit({"delta": {"energy": "up"}}, sources, data))
	assert_true(_hit({"delta": {"stress": "down"}}, sources, data))
	assert_false(_hit({"delta": {"social_comfort": "up"}}, sources, data))


func test_delta_stats_are_anded_and_integers_count() -> void:
	var sources: Dictionary = _src({"puppy": {"deltas": {"bond": 4, "stress": -4.0}}})
	assert_true(_hit({"delta": {"bond": "up", "stress": "down"}}, sources))
	assert_false(_hit({"delta": {"bond": "up", "stress": "up"}}, sources))
	assert_true(_hit({"delta": {}}, sources), "an empty delta map asks nothing")


func test_delta_without_a_snapshot_never_matches() -> void:
	for word: String in ["up", "down", "same"]:
		for value: float in [0.0, 5.0, -5.0]:
			assert_false(_hit({"delta": {"bond": word}}, _delta("bond", value, false)), "no snapshot, %s, %s" % [word, value])
	assert_false(_hit({"delta": {"bond": "same"}}, _src({"puppy": {"has_snapshot": "true"}})), "only Bool true is a snapshot")
	assert_false(_hit({"delta": {"bond": "same"}}, {}))


func test_delta_with_a_missing_or_wrong_typed_stat_never_matches() -> void:
	var sources: Dictionary = _src({"puppy": {"deltas": {"bond": 5.0}}})
	assert_false(_hit({"delta": {"stress": "same"}}, sources), "stress is not in deltas")
	assert_false(_hit({"delta": {"bond": "up", "stress": "same"}}, sources))
	assert_false(_hit({"delta": {"bond": "same"}}, _delta("bond", "5")))
	assert_false(_hit({"delta": {"bond": "same"}}, _delta("bond", null)))
	assert_false(_hit({"delta": {"bond": "same"}}, _src({"puppy": {"deltas": []}})))
	assert_false(_hit({"delta": "up"}, sources), "a wrong-typed when value never matches")


# --- familiarity ---------------------------------------------------------------------------------


func _fam(levels: Dictionary) -> Dictionary:
	return _src({"npcs": {"emma": _npc({"familiarity": levels})}})


func test_familiarity_is_at_least_the_asked_level() -> void:
	var met: Dictionary = _fam({"emma": "met"})
	assert_true(_hit({"familiarity": {"emma": "met"}}, met))
	assert_false(_hit({"familiarity": {"emma": "comfortable"}}, met))
	var comfortable: Dictionary = _fam({"emma": "comfortable"})
	assert_true(_hit({"familiarity": {"emma": "met"}}, comfortable), "comfortable is at least met")
	assert_true(_hit({"familiarity": {"emma": "comfortable"}}, comfortable))


func test_familiarity_subjects_are_anded() -> void:
	var sources: Dictionary = _fam({"emma": "comfortable", "cooper": "met"})
	assert_true(_hit({"familiarity": {"emma": "comfortable", "cooper": "met"}}, sources))
	assert_false(_hit({"familiarity": {"emma": "comfortable", "cooper": "comfortable"}}, sources))
	assert_false(_hit({"familiarity": {"emma": "met", "rex": "met"}}, sources), "an unknown subject is unfamiliar")


func test_familiarity_takes_the_highest_level_across_all_npcs() -> void:
	var sources: Dictionary = _src({"npcs": {
		"emma": _npc({"familiarity": {"cooper": "met"}}),
		"mrs_wilson": _npc({"familiarity": {"cooper": "comfortable"}}),
		"zed": _npc({"familiarity": {"cooper": "unfamiliar"}}),
	}})
	assert_true(_hit({"familiarity": {"cooper": "comfortable"}}, sources))
	# Order of the npcs does not matter.
	var reversed: Dictionary = _src({"npcs": {
		"zed": _npc({"familiarity": {"cooper": "unfamiliar"}}),
		"mrs_wilson": _npc({"familiarity": {"cooper": "comfortable"}}),
		"emma": _npc({"familiarity": {"cooper": "met"}}),
	}})
	assert_true(_hit({"familiarity": {"cooper": "comfortable"}}, reversed))
	var lower_second: Dictionary = _src({"npcs": {
		"a": _npc({"familiarity": {"cooper": "comfortable"}}),
		"b": _npc({"familiarity": {"cooper": "met"}}),
	}})
	assert_true(_hit({"familiarity": {"cooper": "comfortable"}}, lower_second), "a later lower level must not win")


func test_familiarity_unknown_level_counts_as_unfamiliar() -> void:
	var sources: Dictionary = _fam({"emma": "best_friends"})
	assert_false(_hit({"familiarity": {"emma": "met"}}, sources))
	assert_false(_hit({"familiarity": {"emma": "comfortable"}}, sources))
	# ... and does not lower another npc's real level.
	var mixed: Dictionary = _src({"npcs": {
		"a": _npc({"familiarity": {"emma": "best_friends"}}),
		"b": _npc({"familiarity": {"emma": "met"}}),
	}})
	assert_true(_hit({"familiarity": {"emma": "met"}}, mixed))


func test_familiarity_with_missing_or_wrong_typed_source() -> void:
	var sources_list: Array = [
		{}, {"npcs": 3}, {"npcs": {"emma": 5}}, {"npcs": {"emma": {"familiarity": "met"}}},
		{"npcs": {"emma": {"familiarity": {"emma": 3}}}}, {"npcs": {"emma": {}}},
	]
	for sources: Dictionary in sources_list:
		assert_false(_hit({"familiarity": {"emma": "met"}}, sources))
	assert_false(_hit({"familiarity": "met"}, _fam({"emma": "met"})), "a wrong-typed when value never matches")
	assert_false(_hit({"familiarity": {"emma": "bff"}}, _fam({"emma": "met"})), "an unknown asked level never matches")


# --- npc -----------------------------------------------------------------------------------------


func test_npc_exists_and_met() -> void:
	var sources: Dictionary = _src({"npcs": {"emma": _npc({"exists": true, "met": true})}})
	assert_true(_hit({"npc": {"emma": {"exists": true}}}, sources))
	assert_false(_hit({"npc": {"emma": {"exists": false}}}, sources))
	assert_true(_hit({"npc": {"emma": {"met": true}}}, sources))
	assert_false(_hit({"npc": {"emma": {"met": false}}}, sources))
	var not_met: Dictionary = _src({"npcs": {"emma": _npc({"met": false})}})
	assert_true(_hit({"npc": {"emma": {"met": false}}}, not_met))
	assert_false(_hit({"npc": {"emma": {"met": true}}}, not_met))


func test_npc_tone() -> void:
	var sources: Dictionary = _src({"npcs": {"emma": _npc({"last_outcome": {"id": "declined", "tone": "calm"}})}})
	assert_true(_hit({"npc": {"emma": {"tone": "calm"}}}, sources))
	assert_false(_hit({"npc": {"emma": {"tone": "positive"}}}, sources))
	var no_outcome: Dictionary = _src({"npcs": {"emma": _npc()}})
	assert_false(_hit({"npc": {"emma": {"tone": "calm"}}}, no_outcome))


func test_npc_tags_any() -> void:
	var sources: Dictionary = _src({"npcs": {"mrs_wilson": _npc({"tags": ["greeted", "let_sniff_first"]})}})
	assert_true(_hit({"npc": {"mrs_wilson": {"tags_any": ["let_sniff_first", "x"]}}}, sources))
	assert_false(_hit({"npc": {"mrs_wilson": {"tags_any": ["x", "y"]}}}, sources))


func test_npc_sub_keys_are_anded_and_optional() -> void:
	var sources: Dictionary = _src({"npcs": {"emma": _npc({
		"met": true, "tags": ["greeted"], "last_outcome": {"id": "g", "tone": "positive"},
	})}})
	assert_true(_hit({"npc": {"emma": {}}}, sources), "no sub-key asks nothing")
	assert_true(_hit({"npc": {"emma": {"exists": true, "met": true, "tone": "positive", "tags_any": ["greeted"]}}}, sources))
	assert_false(_hit({"npc": {"emma": {"exists": true, "met": true, "tone": "calm", "tags_any": ["greeted"]}}}, sources))
	assert_false(_hit({"npc": {"emma": {"exists": true, "met": true, "tone": "positive", "tags_any": ["nope"]}}}, sources))


func test_npc_ids_are_anded() -> void:
	var sources: Dictionary = _src({"npcs": {"emma": _npc({"met": true}), "mrs_wilson": _npc({"met": false})}})
	assert_true(_hit({"npc": {"emma": {"met": true}, "mrs_wilson": {"met": false}}}, sources))
	assert_false(_hit({"npc": {"emma": {"met": true}, "mrs_wilson": {"met": true}}}, sources))


func test_an_absent_npc_id_reads_as_not_existing_not_met_no_tone_no_tags() -> void:
	var sources: Dictionary = _src({"npcs": {"emma": _npc({"met": true})}})
	var absent: String = "mrs_wilson"
	assert_true(_hit({"npc": {absent: {"exists": false}}}, sources))
	assert_false(_hit({"npc": {absent: {"exists": true}}}, sources))
	assert_true(_hit({"npc": {absent: {"met": false}}}, sources))
	assert_false(_hit({"npc": {absent: {"met": true}}}, sources))
	assert_false(_hit({"npc": {absent: {"tone": "positive"}}}, sources))
	assert_false(_hit({"npc": {absent: {"tags_any": ["greeted"]}}}, sources))
	assert_true(_hit({"npc": {absent: {"exists": false, "met": false}}}, sources))
	# The same holds when sources has no npcs section at all.
	assert_true(_hit({"npc": {absent: {"exists": false, "met": false}}}, {}))
	assert_false(_hit({"npc": {absent: {"exists": true}}}, {}))


func test_npc_with_malformed_entries() -> void:
	var broken: Dictionary = _src({"npcs": {
		"emma": {"exists": "yes", "met": 1, "tags": "greeted", "last_outcome": "calm"},
	}})
	assert_false(_hit({"npc": {"emma": {"exists": true}}}, broken), "only Bool true is true")
	assert_true(_hit({"npc": {"emma": {"exists": false}}}, broken))
	assert_true(_hit({"npc": {"emma": {"met": false}}}, broken))
	assert_false(_hit({"npc": {"emma": {"tags_any": ["greeted"]}}}, broken))
	assert_false(_hit({"npc": {"emma": {"tone": "calm"}}}, broken))
	assert_false(_hit({"npc": {"emma": {"met": true}}}, _src({"npcs": {"emma": 5}})))
	assert_false(_hit({"npc": "emma"}, _src()), "a wrong-typed when value never matches")
	assert_false(_hit({"npc": {"emma": "met"}}, _src()), "a wrong-typed condition never matches")
	assert_false(_hit({"npc": {"emma": {"mood": "x"}}}, _src()), "an unknown sub-key never matches")


# --- slots ---------------------------------------------------------------------------------------


func _x(text: String, sources: Dictionary, data: DayData = null) -> String:
	return ReflectionRules.expand(text, sources, data if data != null else _data())


func test_slot_puppy_is_the_name() -> void:
	assert_eq(_x("{puppy} had fun.", _src({"puppy": {"name": "Biscuit"}})), "Biscuit had fun.")
	assert_eq(_x("{puppy} and {puppy}", _src({"puppy": {"name": "Pip"}})), "Pip and Pip")


func test_slot_puppy_falls_back_to_your_puppy() -> void:
	for sources: Dictionary in [_src({"puppy": {"name": ""}}), _src({"puppy": {"name": "   "}}), _src({"puppy": {"name": 5}}), {}, {"puppy": "x"}]:
		assert_eq(_x("{puppy} had fun.", sources), "your puppy had fun.")


func test_slot_found_joins_one_two_three_and_five_names() -> void:
	assert_eq(_x("{found}", _found(["hedgehog"])), "a hedgehog")
	assert_eq(_x("{found}", _found(["hedgehog", "cat"])), "a hedgehog and a cat")
	assert_eq(_x("{found}", _found(["hedgehog", "cat", "duckling"])), "a hedgehog, a cat and a duckling")
	assert_eq(_x("{found}", _found(IDS)), "a hedgehog, a cat, a duckling, a frog and a bunny")


func test_slot_found_uses_the_data_order_and_only_found_ids() -> void:
	assert_eq(_x("{found}", _found(["duckling", "hedgehog", "cat"])), "a hedgehog, a cat and a duckling")
	assert_eq(_x("{found}", _found(["bunny", "dragon", "frog"])), "a frog and a bunny")
	assert_eq(_x("{found}", _found(["cat", "cat"])), "a cat")


func test_slot_found_in_a_sentence() -> void:
	assert_eq(_x("You found {found} on the way.", _found(["frog", "cat"])), "You found a cat and a frog on the way.")


func test_slot_missing_hint_is_the_first_undiscovered_in_data_order() -> void:
	assert_eq(_x("{missing_hint}", _found([])), "hint of the hedgehog")
	assert_eq(_x("{missing_hint}", _found(["hedgehog"])), "hint of the cat")
	assert_eq(_x("{missing_hint}", _found(["hedgehog", "duckling"])), "hint of the cat", "the first missing, not the last")
	assert_eq(_x("{missing_hint}", _found(["cat", "duckling", "frog", "bunny"])), "hint of the hedgehog")
	assert_eq(_x("{missing_hint}", _found(["hedgehog", "cat", "duckling", "frog"])), "hint of the bunny")
	assert_eq(_x("{missing_hint}", _found(["bunny", "frog", "duckling", "cat"])), "hint of the hedgehog", "sources order is irrelevant")


func test_several_slots_in_one_text() -> void:
	var sources: Dictionary = _src({"puppy": {"name": "Pip"}, "walk": {"discovered": ["cat"]}})
	assert_eq(_x("{puppy} found {found}; {missing_hint}.", sources), "Pip found a cat; hint of the hedgehog.")


func test_expand_leaves_text_without_slots_alone() -> void:
	assert_eq(_x("Nothing to fill in.", _src()), "Nothing to fill in.")
	assert_eq(_x("", _src()), "")


func test_an_unknown_slot_is_left_out_without_a_crash() -> void:
	assert_eq(_x("Hello {mood}world", _src()), "Hello world")
	assert_eq(_x("{}x{puppy}", _src({"puppy": {"name": "Pip"}})), "xPip")


# --- slot guards ---------------------------------------------------------------------------------


func test_slots_ok_for_found_and_missing_hint() -> void:
	var data: DayData = _data()
	assert_false(ReflectionRules.slots_ok("Found {found}.", _found([]), data))
	assert_true(ReflectionRules.slots_ok("Found {found}.", _found(["cat"]), data))
	assert_true(ReflectionRules.slots_ok("{missing_hint}", _found(["hedgehog"]), data))
	assert_false(ReflectionRules.slots_ok("{missing_hint}", _found(IDS), data))
	assert_true(ReflectionRules.slots_ok("Plain {puppy} text.", _found([]), data))
	assert_true(ReflectionRules.slots_ok("Plain {puppy} text.", _found(IDS), data))


func test_a_found_rule_is_skipped_when_nothing_is_discovered() -> void:
	var data: DayData = _data({"did": [
		{"when": {}, "text": "You found {found}."},
		{"when": {}, "text": "A quiet walk."},
	]})
	assert_eq(ReflectionRules.build(_found([]), data)[0], "A quiet walk.")
	assert_eq(ReflectionRules.build(_found(["cat", "frog"]), data)[0], "You found a cat and a frog.")
	# Even a rule that asks for nothing is guarded.
	assert_eq(ReflectionRules.build({}, data)[0], "A quiet walk.")


func test_a_missing_hint_rule_is_skipped_when_everything_is_found() -> void:
	var data: DayData = _data({"next": [
		{"when": {}, "text": "Look for this: {missing_hint}"},
		{"when": {}, "text": "Walk again soon."},
	]})
	assert_eq(ReflectionRules.build(_found(IDS), data)[3], "Walk again soon.")
	assert_eq(ReflectionRules.build(_found(["hedgehog"]), data)[3], "Look for this: hint of the cat")
	assert_eq(ReflectionRules.build(_found([]), data)[3], "Look for this: hint of the hedgehog")


func test_a_missing_hint_rule_is_skipped_when_the_data_has_no_discovery() -> void:
	var root: Dictionary = _root({"next": [{"when": {}, "text": "Try: {missing_hint}"}]})
	root["discoveries"] = []
	var data: DayData = DayData.from_data(root, "<test>")
	assert_eq(ReflectionRules.build(_src(), data)[3], "fb next")


func test_the_guard_applies_after_the_when_match_and_the_next_rule_still_gets_its_chance() -> void:
	var data: DayData = _data({"did": [
		{"when": {"outcome": "declined"}, "text": "Declined, found {found}."},
		{"when": {"outcome": "declined"}, "text": "Declined politely."},
		{"when": {}, "text": "Walked."},
	]})
	var sources: Dictionary = _src({"encounter": {"outcome": "declined"}})
	assert_eq(ReflectionRules.build(sources, data)[0], "Declined politely.")
	sources["walk"]["discovered"] = ["cat"]
	assert_eq(ReflectionRules.build(sources, data)[0], "Declined, found a cat.")


func test_no_output_line_is_ever_empty_or_holds_a_raw_slot() -> void:
	var lists: Dictionary = {}
	for line: String in DayData.LINES:
		lists[line] = [{"when": {}, "text": "{found}{missing_hint}"}]
	for sources: Dictionary in [_src(), _found(IDS), _found(["cat"]), {}]:
		for text: String in ReflectionRules.build(sources, _data(lists)):
			assert_false(text.is_empty())
			assert_false(text.contains("{"))


# --- order and fallbacks -------------------------------------------------------------------------


func test_the_first_matching_rule_wins_and_order_matters() -> void:
	var specific: Dictionary = {"when": {"outcome": "declined", "tags_any": ["gave_room"]}, "text": "specific"}
	var general: Dictionary = {"when": {"outcome": "declined"}, "text": "general"}
	var sources: Dictionary = _src({"encounter": {"outcome": "declined", "tags": ["gave_room"]}})
	assert_eq(ReflectionRules.build(sources, _data({"did": [specific, general]}))[0], "specific")
	assert_eq(ReflectionRules.build(sources, _data({"did": [general, specific]}))[0], "general")
	var plain: Dictionary = _src({"encounter": {"outcome": "declined"}})
	assert_eq(ReflectionRules.build(plain, _data({"did": [specific, general]}))[0], "general", "falls through to the next match")


func test_some_before_all_and_all_before_some() -> void:
	var all_rule: Dictionary = {"when": {"discoveries": "all"}, "text": "everything"}
	var some_rule: Dictionary = {"when": {"discoveries": "some"}, "text": "a few"}
	var good_order: DayData = _data({"did": [all_rule, some_rule]})
	assert_eq(ReflectionRules.build(_found(IDS), good_order)[0], "everything")
	assert_eq(ReflectionRules.build(_found(["cat"]), good_order)[0], "a few")
	var bad_order: DayData = _data({"did": [some_rule, all_rule]})
	assert_eq(ReflectionRules.build(_found(IDS), bad_order)[0], "a few", "some includes all, so the author puts all first")


func test_the_empty_when_rule_matches_anything_including_empty_sources() -> void:
	var data: DayData = _data({"did": [{"when": {"outcome": "declined"}, "text": "declined"}]})
	assert_eq(ReflectionRules.build({}, data)[0], "fb did")
	assert_eq(ReflectionRules.build(_src(), data)[0], "fb did")


func test_all_four_fallbacks_when_the_sources_match_nothing_specific() -> void:
	var impossible: Dictionary = {"outcome": "never_happens"}
	var lists: Dictionary = {}
	for line: String in DayData.LINES:
		lists[line] = [{"when": impossible, "text": "specific " + line}]
	var out: Array[String] = ReflectionRules.build(_src(), _data(lists))
	assert_eq(out, _four("fb did", "fb responded", "fb changed", "fb next"))


func test_builtin_fallbacks_are_used_for_a_null_or_default_data() -> void:
	var sources: Dictionary = _src({"puppy": {"name": "Pip"}})
	var from_null: Array[String] = ReflectionRules.build(sources)
	var from_default: Array[String] = ReflectionRules.build(sources, DayData.new())
	assert_eq(from_null, from_default)
	assert_eq(from_null.size(), 4)
	var expected_texts: Array[String] = []
	for line: String in DayData.LINES:
		var rules: Array[Dictionary] = DayData.new().get_rules(line)
		expected_texts.append(ReflectionRules.expand(str(rules[-1]["text"]), sources, DayData.new()))
	assert_eq(from_null, expected_texts)
	assert_eq(from_null[1], "Pip came home with you.")


func test_the_builtin_fallbacks_claim_nothing_even_with_empty_sources() -> void:
	for text: String in ReflectionRules.build({}):
		assert_false(text.is_empty())
		assert_false(text.contains("{"))
	assert_eq(ReflectionRules.build({})[1], "your puppy came home with you.")


# --- homecoming and snapshot scenarios -----------------------------------------------------------


func test_a_none_homecoming_gets_the_neutral_rule_and_no_bed_claim() -> void:
	var data: DayData = _data({"responded": [
		{"when": {"home": "bed"}, "text": "settled at its bed"},
		{"when": {"home": ["beside", "sit"]}, "text": "curled up near you"},
		{"when": {"home": "none"}, "text": "{puppy} came home with you."},
	]})
	var none_home: Array[String] = ReflectionRules.build(_src({"puppy": {"home": "none"}}), data)
	assert_eq(none_home[1], "Biscuit came home with you.")
	assert_eq(ReflectionRules.build(_src({"puppy": {"home": "bed"}}), data)[1], "settled at its bed")
	assert_eq(ReflectionRules.build(_src({"puppy": {"home": "sit"}}), data)[1], "curled up near you")
	assert_eq(ReflectionRules.build(_src({"puppy": {"home": "beside"}}), data)[1], "curled up near you")
	# An unreadable home matches no home rule, so the fallback carries the line.
	assert_eq(ReflectionRules.build({}, data)[1], "fb responded")


func test_no_snapshot_skips_every_delta_rule() -> void:
	var data: DayData = _data({"changed": [
		{"when": {"delta": {"bond": "up"}}, "text": "closer"},
		{"when": {"delta": {"bond": "down"}}, "text": "further"},
		{"when": {"delta": {"bond": "same"}}, "text": "unchanged"},
	]})
	assert_eq(ReflectionRules.build(_delta("bond", 5.0), data)[2], "closer")
	assert_eq(ReflectionRules.build(_delta("bond", -5.0), data)[2], "further")
	assert_eq(ReflectionRules.build(_delta("bond", 0.0), data)[2], "unchanged")
	for value: float in [5.0, -5.0, 0.0]:
		assert_eq(ReflectionRules.build(_delta("bond", value, false), data)[2], "fb changed", "no snapshot: %s" % value)


func test_no_encounter_no_npc_and_no_discovery_still_give_four_lines() -> void:
	var data: DayData = _data({
		"did": [{"when": {"encounter": "completed"}, "text": "met Emma"}],
		"next": [{"when": {"npc": {"mrs_wilson": {"exists": true, "met": false}}}, "text": "say hi to her"}],
	})
	var out: Array[String] = ReflectionRules.build(_src(), data)
	assert_eq(out, _four("fb did", "fb responded", "fb changed", "fb next"))


# --- determinism and robustness ------------------------------------------------------------------


func test_the_same_input_gives_identical_output_and_sources_are_not_changed() -> void:
	var data: DayData = _data({
		"did": [{"when": {"discoveries": "some"}, "text": "{puppy} found {found}. {missing_hint}"}],
		"changed": [{"when": {"delta": {"bond": "up"}}, "text": "closer"}],
	})
	var sources: Dictionary = _src({
		"puppy": {"deltas": {"bond": 5.0}},
		"walk": {"discovered": ["frog", "cat"]},
		"npcs": {"emma": _npc({"familiarity": {"emma": "met"}})},
	})
	var before: Dictionary = sources.duplicate(true)
	var first: Array[String] = ReflectionRules.build(sources, data)
	var second: Array[String] = ReflectionRules.build(sources, data)
	assert_eq(first, second)
	assert_eq(first[0], "Biscuit found a cat and a frog. hint of the hedgehog")
	assert_eq(first[2], "closer")
	assert_eq(sources, before, "build must not write to its sources")


func test_an_empty_sources_dictionary_gives_four_lines() -> void:
	var out: Array[String] = ReflectionRules.build({}, _data())
	assert_eq(out, _four("fb did", "fb responded", "fb changed", "fb next"))
	assert_eq(ReflectionRules.build({}).size(), 4)


func test_malformed_sources_never_raise_and_still_give_four_lines() -> void:
	var every_key: Dictionary = {
		"outcome": "declined", "tags_all": ["a"], "tags_any": ["a"], "tags_none": ["a"], "encounter": "completed",
		"park": true, "discoveries": "all", "home": "bed", "delta": {"bond": "up"},
		"familiarity": {"emma": "met"}, "npc": {"emma": {"exists": true, "met": true, "tone": "calm", "tags_any": ["a"]}},
	}
	var data: DayData = _data()
	var bad: Array = [
		{"puppy": 5, "encounter": "x", "walk": [], "npcs": 3},
		{"puppy": null, "encounter": null, "walk": null, "npcs": null},
		{"puppy": {"name": [], "has_snapshot": {}, "deltas": 7, "home": 9}},
		{"encounter": {"completed": [], "outcome": {}, "tags": 4}},
		{"walk": {"discovered": {"cat": true}, "arrived_park": []}},
		{"npcs": {"emma": {"exists": [], "met": {}, "tags": {}, "last_outcome": [], "familiarity": 1}, "x": null}},
		{"npcs": [1, 2, 3]},
		{"unrelated": 1},
	]
	for sources: Dictionary in bad:
		for key: String in every_key:
			if key == "tags_none":
				continue  # no readable tags means none is present, so it legitimately matches
			assert_false(ReflectionRules.matches({key: every_key[key]}, sources, data), "%s over %s" % [key, str(sources)])
		var out: Array[String] = ReflectionRules.build(sources, data)
		assert_eq(out.size(), 4)
		for text: String in out:
			assert_false(text.is_empty())


func test_expand_and_slots_survive_malformed_sources() -> void:
	var data: DayData = _data()
	assert_eq(ReflectionRules.expand("{puppy}|{found}|{missing_hint}", {"puppy": 1, "walk": 2}, data), "your puppy||hint of the hedgehog")
	assert_false(ReflectionRules.slots_ok("{found}", {"walk": 5}, data))
	assert_true(ReflectionRules.slots_ok("{missing_hint}", {"walk": 5}, data))


func test_a_null_data_means_the_builtins_everywhere() -> void:
	assert_true(ReflectionRules.matches({}, _src(), null))
	assert_false(ReflectionRules.matches({"discoveries": "some"}, _found(IDS), null), "the built-in data lists no discoveries")
	assert_true(ReflectionRules.matches({"discoveries": "none"}, _found(IDS), null))
	assert_eq(ReflectionRules.expand("{puppy}", _src({"puppy": {"name": "Pip"}}), null), "Pip")
	assert_true(ReflectionRules.matches({"delta": {"bond": "up"}}, _delta("bond", 3.0), null), "the built-in threshold is 3")
	assert_false(ReflectionRules.matches({"delta": {"bond": "up"}}, _delta("bond", 2.9), null))


func test_the_engine_source_is_pure() -> void:
	var text: String = FileAccess.get_file_as_string(RULES_PATH)
	assert_false(text.is_empty())
	for banned: String in ["GameState", "randi", "randf", "RandomNumberGenerator", "shuffle", "pick_random", "get_tree", "Events."]:
		assert_false(text.contains(banned), "reflection_rules.gd must not use %s" % banned)
	assert_true(text.contains("extends RefCounted"))

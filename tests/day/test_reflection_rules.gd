## ReflectionRules (day-flow T5, reflection-m2 T2): the engine that picks the lines of every id of DayData.LINES
## and the bounded legacy four-line summary (design §3, §5). Uses small synthetic rule files built through
## DayData.from_data (never the shipped wording: that is tests/day/test_reflection_claims.gd and the content tests)
## and hand-made sources dictionaries in the shape ReflectionSources produces. Covers every `when` key (match,
## non-match, wrong-type or missing source), the delta words and the no-snapshot case, some / all / none,
## familiarity at-least and the highest level across npcs, the npc sub-keys (including the per-npc ones) with an
## absent id, every slot, all slot guards, first-match order, the fallbacks, optional silence, the next-step cap,
## the pages, the legacy summary, determinism and malformed sources. Migration table: docs/features/reflection-m2/
## verification.md (the old "did / responded / changed / next" lists are now emma_chose / home_end / changed /
## home_next here: the tests only need four distinct lists).
extends "res://tests/test_case.gd"

const ReflectionRules := preload("res://scripts/day/reflection_rules.gd")
const DayData := preload("res://scripts/day/day_data.gd")

const RULES_PATH: String = "res://scripts/day/reflection_rules.gd"
const STATS: Array[String] = ["bond", "confidence", "social_comfort", "energy", "stress"]
const IDS: Array[String] = ["hedgehog", "cat", "duckling", "frog", "bunny"]
## The "try next" lines whose synthetic fallback says nothing, so the cap of two never hides home_next (the
## cap has its own tests below).
const SILENT_NEXT: Array[String] = ["emma_next", "wilson_next", "still_out"]


# --- fixtures ------------------------------------------------------------------------------------


func _discoveries() -> Array:
	var out: Array = []
	for id: String in IDS:
		out.append({"id": id, "name": "a " + id, "hint": "hint of the %s" % id})
	return out


## A complete valid root. `lists` maps a line to its rules; a line without rules gets only its fallback,
## and every list ends with {when: {}, text: "fb <line>"}.
func _root(lists: Dictionary = {}, thresholds: Dictionary = {}, next_max: int = 2) -> Dictionary:
	var reflection: Dictionary = {}
	for line: String in DayData.LINES:
		var rules: Array = []
		if lists.has(line):
			rules.append_array(lists[line])
		if line in SILENT_NEXT:
			rules.append({"when": {}, "text": "", "optional": true})
		else:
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
		"pages": {"titles": {"home": "Home of {puppy}", "emma": "{emma_and_cooper}", "along": "Along", "looking": "Back"}, "next_max": next_max},
		"home_items": [
			{"id": "met", "phrase": "said hello to {puppy}"}, {"id": "fed", "phrase": "filled its bowl"},
			{"id": "played", "phrase": "played with it"}, {"id": "rested", "phrase": "let it nap"},
			{"id": "leash", "phrase": "took the leash"},
		],
		"phrases": {"asked": "asked Emma about {cooper}", "observed": "watched for a while", "unvisited_emma": "{emma_and_cooper}", "unvisited_wilson": "Mrs. Wilson"},
	}


func _data(lists: Dictionary = {}, thresholds: Dictionary = {}, next_max: int = 2) -> DayData:
	var data: DayData = DayData.from_data(_root(lists, thresholds, next_max), "<test>")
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
		"home_facts": {"met": false, "fed": false, "played": false, "rested": false, "leash": false},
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


## The text the engine picks for one line id ("" when the line says nothing), through build_pages.
func _line(line: String, sources: Dictionary, data: DayData = null) -> String:
	var d: DayData = data if data != null else _data()
	for page: Dictionary in ReflectionRules.build_pages(sources, d, true):
		for i: int in range(page["explain"].size()):
			if page["explain"][i]["line"] == line:
				return page["lines"][i]
	return ""


func _all_lines(sources: Dictionary, data: DayData = null) -> Array[String]:
	var out: Array[String] = []
	for page: Dictionary in ReflectionRules.build_pages(sources, data if data != null else _data()):
		out.append_array(page["lines"])
	return out


func _hit(when: Dictionary, sources: Dictionary, data: DayData = null) -> bool:
	return ReflectionRules.matches(when, sources, data if data != null else _data())


func _found(ids: Array) -> Dictionary:
	return _src({"walk": {"discovered": ids}})


func _delta(stat: String, value: Variant, snapshot: bool = true) -> Dictionary:
	return _src({"puppy": {"has_snapshot": snapshot, "deltas": {stat: value}}})


# --- shape ---------------------------------------------------------------------------------------


func test_build_returns_exactly_four_summary_strings_in_legacy_order() -> void:
	var lists: Dictionary = {}
	for line: String in DayData.LINES:
		lists[line] = [{"when": {}, "text": "text of " + line}]
	var out: Array[String] = ReflectionRules.build(_src(), _data(lists))
	assert_eq(out, ["text of emma_chose", "text of emma_result", "text of changed", "text of emma_next"] as Array[String])
	assert_eq(DayData.LEGACY_LINES.size(), 4)


func test_each_line_uses_its_own_list() -> void:
	var data: DayData = _data({
		"emma_chose": [{"when": {"outcome": "a"}, "text": "emma_chose a"}],
		"home_end": [{"when": {"outcome": "b"}, "text": "home_end b"}],
	})
	var sources: Dictionary = _src({"encounter": {"outcome": "b"}})
	assert_eq(_line("emma_chose", sources, data), "fb emma_chose")
	assert_eq(_line("home_end", sources, data), "home_end b")
	assert_eq(_line("changed", sources, data), "fb changed")
	assert_eq(_line("home_next", sources, data), "fb home_next")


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
		assert_eq(_x("{puppy} had fun.", sources), "Your puppy had fun.", "capitalized at the start of a sentence")
		assert_eq(_x("Back home, {puppy} had fun.", sources), "Back home, your puppy had fun.")
		assert_eq(_x("It was fun. {puppy} agreed.", sources), "It was fun. Your puppy agreed.")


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
	var data: DayData = _data({"emma_chose": [
		{"when": {}, "text": "You found {found}."},
		{"when": {}, "text": "A quiet walk."},
	]})
	assert_eq(_line("emma_chose", _found([]), data), "A quiet walk.")
	assert_eq(_line("emma_chose", _found(["cat", "frog"]), data), "You found a cat and a frog.")
	# Even a rule that asks for nothing is guarded.
	assert_eq(_line("emma_chose", {}, data), "A quiet walk.")


func test_a_missing_hint_rule_is_skipped_when_everything_is_found() -> void:
	var data: DayData = _data({"home_next": [
		{"when": {}, "text": "Look for this: {missing_hint}"},
		{"when": {}, "text": "Walk again soon."},
	]})
	assert_eq(_line("home_next", _found(IDS), data), "Walk again soon.")
	assert_eq(_line("home_next", _found(["hedgehog"]), data), "Look for this: hint of the cat")
	assert_eq(_line("home_next", _found([]), data), "Look for this: hint of the hedgehog")


func test_a_missing_hint_rule_is_skipped_when_the_data_has_no_discovery() -> void:
	var root: Dictionary = _root({"home_next": [{"when": {}, "text": "Try: {missing_hint}"}]})
	root["discoveries"] = []
	var data: DayData = DayData.from_data(root, "<test>")
	assert_eq(_line("home_next", _src(), data), "fb home_next")


func test_the_guard_applies_after_the_when_match_and_the_next_rule_still_gets_its_chance() -> void:
	var data: DayData = _data({"emma_chose": [
		{"when": {"outcome": "declined"}, "text": "Declined, found {found}."},
		{"when": {"outcome": "declined"}, "text": "Declined politely."},
		{"when": {}, "text": "Walked."},
	]})
	var sources: Dictionary = _src({"encounter": {"outcome": "declined"}})
	assert_eq(_line("emma_chose", sources, data), "Declined politely.")
	sources["walk"]["discovered"] = ["cat"]
	assert_eq(_line("emma_chose", sources, data), "Declined, found a cat.")


func test_no_output_line_is_ever_empty_or_holds_a_raw_slot() -> void:
	var lists: Dictionary = {}
	for line: String in DayData.LINES:
		lists[line] = [{"when": {}, "text": "{found}{missing_hint}"}]
	for sources: Dictionary in [_src(), _found(IDS), _found(["cat"]), {}]:
		for text: String in ReflectionRules.build(sources, _data(lists)):
			assert_false(text.is_empty())
			assert_false(text.contains("{"))
		for text: String in _all_lines(sources, _data(lists)):
			assert_false(text.is_empty())
			assert_false(text.contains("{"))


# --- order and fallbacks -------------------------------------------------------------------------


func test_the_first_matching_rule_wins_and_order_matters() -> void:
	var specific: Dictionary = {"when": {"outcome": "declined", "tags_any": ["gave_room"]}, "text": "specific"}
	var general: Dictionary = {"when": {"outcome": "declined"}, "text": "general"}
	var sources: Dictionary = _src({"encounter": {"outcome": "declined", "tags": ["gave_room"]}})
	assert_eq(_line("emma_chose", sources, _data({"emma_chose": [specific, general]})), "specific")
	assert_eq(_line("emma_chose", sources, _data({"emma_chose": [general, specific]})), "general")
	var plain: Dictionary = _src({"encounter": {"outcome": "declined"}})
	assert_eq(_line("emma_chose", plain, _data({"emma_chose": [specific, general]})), "general", "falls through to the next match")


func test_some_before_all_and_all_before_some() -> void:
	var all_rule: Dictionary = {"when": {"discoveries": "all"}, "text": "everything"}
	var some_rule: Dictionary = {"when": {"discoveries": "some"}, "text": "a few"}
	var good_order: DayData = _data({"emma_chose": [all_rule, some_rule]})
	assert_eq(_line("emma_chose", _found(IDS), good_order), "everything")
	assert_eq(_line("emma_chose", _found(["cat"]), good_order), "a few")
	var bad_order: DayData = _data({"emma_chose": [some_rule, all_rule]})
	assert_eq(_line("emma_chose", _found(IDS), bad_order), "a few", "some includes all, so the author puts all first")


func test_the_empty_when_rule_matches_anything_including_empty_sources() -> void:
	var data: DayData = _data({"emma_chose": [{"when": {"outcome": "declined"}, "text": "declined"}]})
	assert_eq(_line("emma_chose", {}, data), "fb emma_chose")
	assert_eq(_line("emma_chose", _src(), data), "fb emma_chose")


func test_every_fallback_when_the_sources_match_nothing_specific() -> void:
	var impossible: Dictionary = {"outcome": "never_happens"}
	var lists: Dictionary = {}
	for line: String in DayData.LINES:
		lists[line] = [{"when": impossible, "text": "specific " + line}]
	var data: DayData = _data(lists)
	for line: String in DayData.LINES:
		assert_eq(_line(line, _src(), data), "" if line in SILENT_NEXT else "fb " + line, line)


func test_builtin_fallbacks_are_used_for_a_null_or_default_data() -> void:
	var sources: Dictionary = _src({"puppy": {"name": "Pip"}})
	var from_null: Array[String] = ReflectionRules.build(sources)
	var from_default: Array[String] = ReflectionRules.build(sources, DayData.new())
	assert_eq(from_null, from_default)
	assert_eq(from_null, [
		"You took Pip out for a walk around the neighborhood.",
		"Pip came home with you.",
		"That was your first walk together.",
		"Next time, take Pip out again and see what the walk brings.",
	] as Array[String], "every optional line is silent, so the neutral summary slots carry the card")
	assert_eq(_all_lines(sources, DayData.new()), ["That was your first walk together.", "Pip came home with you."] as Array[String])


func test_the_builtin_fallbacks_claim_nothing_even_with_empty_sources() -> void:
	for text: String in ReflectionRules.build({}):
		assert_false(text.is_empty())
		assert_false(text.contains("{"))
	assert_eq(ReflectionRules.build({})[1], "Your puppy came home with you.")
	assert_eq(ReflectionRules.build({})[2], "That was your first walk together.", "no snapshot, no claim of a calm or a change")


# --- homecoming and snapshot scenarios -----------------------------------------------------------


func test_a_none_homecoming_gets_the_neutral_rule_and_no_bed_claim() -> void:
	var data: DayData = _data({"home_end": [
		{"when": {"home": "bed"}, "text": "settled at its bed"},
		{"when": {"home": ["beside", "sit"]}, "text": "curled up near you"},
		{"when": {"home": "none"}, "text": "{puppy} came home with you."},
	]})
	assert_eq(_line("home_end", _src({"puppy": {"home": "none"}}), data), "Biscuit came home with you.")
	assert_eq(_line("home_end", _src({"puppy": {"home": "bed"}}), data), "settled at its bed")
	assert_eq(_line("home_end", _src({"puppy": {"home": "sit"}}), data), "curled up near you")
	assert_eq(_line("home_end", _src({"puppy": {"home": "beside"}}), data), "curled up near you")
	# An unreadable home matches no home rule, so the fallback carries the line.
	assert_eq(_line("home_end", {}, data), "fb home_end")


func test_no_snapshot_skips_every_delta_rule() -> void:
	var data: DayData = _data({"changed": [
		{"when": {"delta": {"bond": "up"}}, "text": "closer"},
		{"when": {"delta": {"bond": "down"}}, "text": "further"},
		{"when": {"delta": {"bond": "same"}}, "text": "unchanged"},
	]})
	assert_eq(_line("changed", _delta("bond", 5.0), data), "closer")
	assert_eq(_line("changed", _delta("bond", -5.0), data), "further")
	assert_eq(_line("changed", _delta("bond", 0.0), data), "unchanged")
	for value: float in [5.0, -5.0, 0.0]:
		assert_eq(_line("changed", _delta("bond", value, false), data), "fb changed", "no snapshot: %s" % value)


func test_no_encounter_no_npc_and_no_discovery_still_fall_back() -> void:
	var data: DayData = _data({
		"emma_chose": [{"when": {"encounter": "completed"}, "text": "met Emma"}],
		"home_next": [{"when": {"npc": {"mrs_wilson": {"exists": true, "met": false}}}, "text": "say hi to her"}],
	})
	assert_eq(_line("emma_chose", _src(), data), "fb emma_chose")
	assert_eq(_line("home_next", _src(), data), "fb home_next")


# --- determinism and robustness ------------------------------------------------------------------


func test_the_same_input_gives_identical_output_and_sources_are_not_changed() -> void:
	var data: DayData = _data({
		"emma_chose": [{"when": {"discoveries": "some"}, "text": "{puppy} found {found}. {missing_hint}"}],
		"changed": [{"when": {"delta": {"bond": "up"}}, "text": "closer"}],
	})
	var sources: Dictionary = _src({
		"puppy": {"deltas": {"bond": 5.0}},
		"walk": {"discovered": ["frog", "cat"]},
		"npcs": {"emma": _npc({"familiarity": {"emma": "met"}})},
	})
	var before: Dictionary = sources.duplicate(true)
	var first: Array[Dictionary] = ReflectionRules.build_pages(sources, data, true)
	var second: Array[Dictionary] = ReflectionRules.build_pages(sources, data, true)
	assert_eq(first, second)
	assert_eq(ReflectionRules.build(sources, data), ReflectionRules.build(sources, data))
	assert_eq(_line("emma_chose", sources, data), "Biscuit found a cat and a frog. hint of the hedgehog")
	assert_eq(_line("changed", sources, data), "closer")
	assert_eq(sources, before, "build must not write to its sources")


func test_an_empty_sources_dictionary_gives_four_lines() -> void:
	var out: Array[String] = ReflectionRules.build({}, _data())
	assert_eq(out, ["fb emma_chose", "fb emma_result", "fb changed", "fb home_next"] as Array[String])
	assert_eq(ReflectionRules.build({}).size(), 4)
	assert_true(ReflectionRules.build_pages({}, _data()).size() >= 1)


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
		for text: String in _all_lines(sources, data):
			assert_false(text.is_empty())
			assert_false(text.contains("{"))


func test_expand_and_slots_survive_malformed_sources() -> void:
	var data: DayData = _data()
	assert_eq(ReflectionRules.expand("{puppy}|{found}|{missing_hint}", {"puppy": 1, "walk": 2}, data), "Your puppy||hint of the hedgehog")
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


# --- reflection-m2 T2: new keys, slots, optional lines, the cap, the pages and the summary --------------


func _facts(on: Array) -> Dictionary:
	var facts: Dictionary = {"met": false, "fed": false, "played": false, "rested": false, "leash": false}
	for id: String in on:
		facts[id] = true
	return {"home_facts": facts}


func test_home_fact_matches_each_fact_and_any() -> void:
	var some: Dictionary = _src(_facts(["fed", "leash"]))
	assert_true(_hit({"home_fact": {"fed": true}}, some))
	assert_true(_hit({"home_fact": {"fed": true, "leash": true, "played": false}}, some))
	assert_false(_hit({"home_fact": {"played": true}}, some))
	assert_false(_hit({"home_fact": {"fed": false}}, some))
	assert_true(_hit({"home_fact": {"any": true}}, some))
	assert_false(_hit({"home_fact": {"any": false}}, some))
	var none: Dictionary = _src(_facts([]))
	assert_true(_hit({"home_fact": {"any": false}}, none))
	assert_false(_hit({"home_fact": {"any": true}}, none))


func test_home_fact_with_missing_or_malformed_values_never_matches() -> void:
	for sources: Dictionary in [{}, {"home_facts": 3}, {"home_facts": {"fed": "true"}}, {"home_facts": {"fed": 1}}, {"home_facts": []}]:
		assert_false(_hit({"home_fact": {"fed": true}}, sources), str(sources))
		assert_false(_hit({"home_fact": {"any": true}}, sources), str(sources))
	for bad: Variant in [{}, "fed", [], {"nap": true}, {"fed": "yes"}, {"fed": null}]:
		assert_false(_hit({"home_fact": bad}, _src(_facts(["fed"]))), str(bad))


func test_npc_outcome_id_and_the_per_npc_tag_keys() -> void:
	var sources: Dictionary = _src({"npcs": {"mrs_wilson": _npc({
		"met": true, "tags": ["puppy_avoided_petting", "asked_to_go_slowly"],
		"last_outcome": {"id": "puppy_avoided_petting", "tone": "calm"},
	})}})
	assert_true(_hit({"npc": {"mrs_wilson": {"outcome_id": "puppy_avoided_petting"}}}, sources))
	assert_true(_hit({"npc": {"mrs_wilson": {"outcome_id": ["petted_slowly", "puppy_avoided_petting"]}}}, sources))
	assert_false(_hit({"npc": {"mrs_wilson": {"outcome_id": "petted_slowly"}}}, sources))
	assert_true(_hit({"npc": {"mrs_wilson": {"tags_all": ["puppy_avoided_petting", "asked_to_go_slowly"]}}}, sources))
	assert_false(_hit({"npc": {"mrs_wilson": {"tags_all": ["puppy_avoided_petting", "let_puppy_sniff_first"]}}}, sources))
	assert_true(_hit({"npc": {"mrs_wilson": {"tags_none": ["let_puppy_sniff_first"]}}}, sources))
	assert_false(_hit({"npc": {"mrs_wilson": {"tags_none": ["asked_to_go_slowly"]}}}, sources))
	# An empty or missing outcome id never matches a wanted id.
	var blank: Dictionary = _src({"npcs": {"mrs_wilson": _npc({"met": true})}})
	assert_false(_hit({"npc": {"mrs_wilson": {"outcome_id": "petted_slowly"}}}, blank))
	assert_false(_hit({"npc": {"mrs_wilson": {"outcome_id": ""}}}, blank))
	assert_false(_hit({"npc": {"nobody": {"outcome_id": "petted_slowly"}}}, blank))
	assert_false(_hit({"npc": {"mrs_wilson": {"outcome_id": 5}}}, sources))


func test_npc_familiarity_reads_that_npcs_own_record_not_the_best_of_all() -> void:
	var sources: Dictionary = _src({"npcs": {
		"emma": _npc({"familiarity": {"emma": "comfortable", "cooper": "comfortable"}}),
		"mrs_wilson": _npc({"met": true}),
	}})
	assert_true(_hit({"familiarity": {"emma": "comfortable"}}, sources), "the old key is the best over all npcs")
	assert_true(_hit({"npc": {"emma": {"familiarity": {"emma": "met", "cooper": "comfortable"}}}}, sources))
	assert_false(_hit({"npc": {"mrs_wilson": {"familiarity": {"emma": "met"}}}}, sources), "Mrs. Wilson's own record has none")
	assert_false(_hit({"npc": {"mrs_wilson": {"familiarity": {"mrs_wilson": "met"}}}}, sources), "another npc's level never counts for her")
	var wilson: Dictionary = _src({"npcs": {"mrs_wilson": _npc({"met": true, "familiarity": {"mrs_wilson": "met"}})}})
	assert_true(_hit({"npc": {"mrs_wilson": {"familiarity": {"mrs_wilson": "met"}}}}, wilson))
	assert_false(_hit({"npc": {"mrs_wilson": {"familiarity": {"mrs_wilson": "comfortable"}}}}, wilson))
	for bad: Variant in [{}, "met", {"mrs_wilson": "adored"}, {"mrs_wilson": "unfamiliar"}, {"mrs_wilson": 3}]:
		assert_false(_hit({"npc": {"mrs_wilson": {"familiarity": bad}}}, wilson), str(bad))


func test_slot_cooper_and_emma_and_cooper_tell_the_dogs_apart() -> void:
	var normal: Dictionary = _src()
	assert_eq(_x("{cooper}|{emma_and_cooper}", normal), "Cooper|Emma and Cooper")
	for name: String in ["Cooper", "cooper", "COOPER", " Cooper "]:
		var named: Dictionary = _src({"puppy": {"name": name}})
		assert_eq(_x("{cooper}|{emma_and_cooper}", named), "Emma's dog|Emma and her dog", name)
	for name: String in ["Cooper2", "Coop", "Bond", "Calm", "R2D2", "Stress"]:
		assert_eq(_x("{cooper}", _src({"puppy": {"name": name}})), "Cooper", name)


func test_slot_prep_joins_what_the_flags_prove_in_the_data_order() -> void:
	assert_eq(_x("{prep}", _src(_facts(["met", "fed", "played", "rested", "leash"]))),
			"said hello to Biscuit, filled its bowl, played with it, let it nap and took the leash")
	assert_eq(_x("{prep}", _src(_facts(["leash", "fed"]))), "filled its bowl and took the leash")
	assert_eq(_x("{prep}", _src(_facts(["rested"]))), "let it nap")
	assert_eq(_x("{prep}", _src(_facts([]))), "")
	assert_eq(_x("{prep}", {}), "")
	assert_false(ReflectionRules.slots_ok("You {prep}.", _src(_facts([])), _data()))
	assert_true(ReflectionRules.slots_ok("You {prep}.", _src(_facts(["met"])), _data()))
	var data: DayData = _data({"home_did": [{"when": {}, "text": "You {prep}."}, {"when": {}, "text": "Nothing yet."}]})
	assert_eq(_line("home_did", _src(_facts([])), data), "Nothing yet.")
	assert_eq(_line("home_did", _src(_facts(["met"])), data), "You said hello to Biscuit.")


func test_slot_checked_comes_only_from_the_two_recorded_tags() -> void:
	assert_eq(_x("{checked}", _src({"encounter": {"tags": ["asked_questions", "observed_first"]}})), "asked Emma about Cooper and watched for a while")
	assert_eq(_x("{checked}", _src({"encounter": {"tags": ["observed_first"]}})), "watched for a while")
	assert_eq(_x("{checked}", _src({"encounter": {"tags": ["asked_questions"]}})), "asked Emma about Cooper")
	assert_eq(_x("{checked}", _src({"encounter": {"tags": ["watched_from_distance", "greeted"]}})), "")
	assert_eq(_x("{checked}", _src({"puppy": {"name": "Cooper"}, "encounter": {"tags": ["asked_questions"]}})), "asked Emma about Emma's dog")
	assert_false(ReflectionRules.slots_ok("You {checked}.", _src(), _data()))
	assert_true(ReflectionRules.slots_ok("You {checked}.", _src({"encounter": {"tags": ["observed_first"]}}), _data()))


func test_slot_unvisited_names_the_scenes_without_a_record() -> void:
	var neither: Dictionary = _src({"npcs": {"mrs_wilson": _npc()}})
	assert_eq(_x("{unvisited}", neither), "Emma and Cooper and Mrs. Wilson")
	var emma_only: Dictionary = _src({"encounter": {"completed": true}, "npcs": {"mrs_wilson": _npc()}})
	assert_eq(_x("{unvisited}", emma_only), "Mrs. Wilson")
	var wilson_only: Dictionary = _src({"npcs": {"mrs_wilson": _npc({"met": true})}})
	assert_eq(_x("{unvisited}", wilson_only), "Emma and Cooper")
	var both: Dictionary = _src({"encounter": {"completed": true}, "npcs": {"mrs_wilson": _npc({"met": true})}})
	assert_eq(_x("{unvisited}", both), "")
	assert_false(ReflectionRules.slots_ok("Another time: {unvisited}.", both, _data()))
	assert_eq(_x("{unvisited}", _src({"puppy": {"name": "Cooper"}, "npcs": {"mrs_wilson": _npc()}})), "Emma and her dog and Mrs. Wilson")
	assert_eq(_x("{unvisited}", {}), "Emma and Cooper and Mrs. Wilson", "an unreadable source claims no visit")


func test_an_optional_silent_rule_leaves_the_line_and_an_empty_page_out() -> void:
	var lists: Dictionary = {}
	for line: String in ["emma_chose", "emma_result", "emma_next"]:
		lists[line] = [{"when": {}, "text": "", "optional": true}]
	var data: DayData = _data(lists)
	var pages: Array[Dictionary] = ReflectionRules.build_pages(_src(), data)
	var ids: Array[String] = []
	for page: Dictionary in pages:
		ids.append(page["id"])
	assert_false("emma" in ids, "a page whose lines are all silent is left out")
	assert_has(ids, "looking")
	assert_eq(_line("emma_chose", _src(), data), "")


func test_the_try_next_cap_keeps_the_first_lines_with_text_in_priority_order() -> void:
	var lists: Dictionary = {}
	for line: String in DayData.NEXT_LINES:
		lists[line] = [{"when": {}, "text": "next " + line}]
	var sources: Dictionary = _src()
	var two: DayData = _data(lists, {}, 2)
	assert_eq(_line("emma_next", sources, two), "next emma_next")
	assert_eq(_line("wilson_next", sources, two), "next wilson_next")
	assert_eq(_line("still_out", sources, two), "")
	assert_eq(_line("home_next", sources, two), "")
	var three: DayData = _data(lists, {}, 3)
	assert_eq(_line("still_out", sources, three), "next still_out")
	assert_eq(_line("home_next", sources, three), "")
	var one: DayData = _data(lists, {}, 1)
	assert_eq(_line("emma_next", sources, one), "next emma_next")
	assert_eq(_line("wilson_next", sources, one), "")
	# A silent candidate does not use up the cap.
	lists["emma_next"] = [{"when": {}, "text": "", "optional": true}]
	var gap: DayData = _data(lists, {}, 2)
	assert_eq(_line("wilson_next", sources, gap), "next wilson_next")
	assert_eq(_line("still_out", sources, gap), "next still_out")
	assert_eq(_line("home_next", sources, gap), "")
	# The legacy summary's next slot follows the cap too.
	assert_eq(ReflectionRules.build(sources, gap)[3], "next wilson_next")


func test_build_pages_shape_titles_and_explain() -> void:
	var lists: Dictionary = {
		"home_did": [{"when": {"home_fact": {"any": true}}, "text": "You {prep}."}],
		"emma_chose": [{"when": {"encounter": "completed"}, "text": "emma {puppy}"}],
	}
	var data: DayData = _data(lists)
	var sources: Dictionary = _src(_facts(["met"]))
	sources["encounter"]["completed"] = true
	var pages: Array[Dictionary] = ReflectionRules.build_pages(sources, data, true)
	assert_eq(pages[0]["id"], "home")
	assert_eq(pages[0]["title"], "Home of Biscuit")
	assert_eq(pages[0]["lines"][0], "You said hello to Biscuit.")
	assert_eq(pages[0]["explain"][0], {"line": "home_did", "rule": 0})
	assert_eq(pages[1]["id"], "emma")
	assert_eq(pages[1]["title"], "Emma and Cooper")
	assert_eq(pages[1]["lines"][0], "emma Biscuit")
	var plain: Array[Dictionary] = ReflectionRules.build_pages(sources, data)
	assert_false(plain[0].has("explain"), "explain is only added when asked for")
	for page: Dictionary in pages:
		assert_eq(page["lines"].size(), page["explain"].size())
		assert_true(page["lines"].size() >= 1 and page["lines"].size() <= 4)
		for entry: Dictionary in page["explain"]:
			assert_true(entry["rule"] >= 0, "the synthetic lists end open, so no fallback is needed")
	var cooper: Dictionary = _src({"puppy": {"name": "Cooper"}, "encounter": {"completed": true}})
	var titled: Array[Dictionary] = ReflectionRules.build_pages(cooper, _data({"emma_chose": [{"when": {}, "text": "x"}]}))
	for page: Dictionary in titled:
		if page["id"] == "emma":
			assert_eq(page["title"], "Emma and her dog", "the page title tells Emma's dog apart from the puppy named Cooper")


func test_the_legacy_summary_is_bounded_to_whole_sentences() -> void:
	var long_text: String = "One short sentence. " + "A second sentence that is quite a bit longer than the first one and keeps going on. ".repeat(3) + "End."
	assert_true(long_text.length() > DayData.SUMMARY_MAX_CHARS)
	var data: DayData = _data({"emma_chose": [{"when": {}, "text": long_text}]})
	var line: String = ReflectionRules.build(_src(), data)[0]
	assert_true(line.length() <= DayData.SUMMARY_MAX_CHARS, str(line.length()))
	assert_true(line.ends_with("."))
	assert_true(line.begins_with("One short sentence."))
	# A single over-long sentence is cut at a word boundary and closed.
	var single: String = "word ".repeat(80).strip_edges()
	var cut: String = ReflectionRules.build(_src(), _data({"emma_chose": [{"when": {}, "text": single}]}))[0]
	assert_true(cut.length() <= DayData.SUMMARY_MAX_CHARS, str(cut.length()))
	assert_true(cut.ends_with("word."), cut)
	# Short text is left alone.
	assert_eq(ReflectionRules.build(_src(), _data({"emma_chose": [{"when": {}, "text": "Short."}]}))[0], "Short.")


func test_the_legacy_summary_takes_the_first_source_with_text() -> void:
	var lists: Dictionary = {
		"emma_chose": [{"when": {}, "text": "", "optional": true}],
		"wilson_chose": [{"when": {}, "text": "from wilson"}],
		"home_did": [{"when": {}, "text": "from home"}],
		"emma_result": [{"when": {}, "text": "", "optional": true}],
		"wilson_result": [{"when": {}, "text": "", "optional": true}],
	}
	var out: Array[String] = ReflectionRules.build(_src(), _data(lists))
	assert_eq(out[0], "from wilson", "did: emma_chose, then wilson_chose, then home_did")
	assert_eq(out[1], "fb home_end", "responded falls to home_end")
	for text: String in ReflectionRules.build(_src(), DayData.new()):
		assert_false(text.is_empty())

## encounter-emma-cooper T4: EncounterRules outcome, tags, consequences, menu availability and the
## once-only completion block, against the shipped data (EncounterDB.load_default()).
extends "res://tests/test_case.gd"

const EncounterRules := preload("res://scripts/encounter/encounter_rules.gd")
const EncounterDB := preload("res://scripts/encounter/encounter_db.gd")
const GameStateScript := preload("res://scripts/core/game_state.gd")

const TAGS_FLAG: String = "encounter.emma_cooper.tags"
const STATS: Array[String] = ["bond", "confidence", "social_comfort", "energy", "stress"]


func _db() -> EncounterDB:
	var db: EncounterDB = EncounterDB.load_default()
	assert_eq(db.get_errors().size(), 0, "shipped data loads clean")
	return db


## Checks the outcome and the exact tag set (compared in vocabulary order) for a history.
func _check(history: Dictionary, outcome: String, expected_tags: Array, label: String) -> void:
	var vocab: Array[String] = _db().get_tags()
	assert_eq(EncounterRules.decide_outcome(history), outcome, label + ": outcome")
	var tags: Array[String] = EncounterRules.derive_tags(history, vocab)
	var wanted: Array[String] = []
	for tag in vocab:
		if expected_tags.has(tag):
			wanted.append(tag)
	assert_eq(wanted.size(), expected_tags.size(), label + ": expected tags are all in the vocabulary")
	assert_eq(tags, wanted, label + ": tags")


# --- Outcome and tags per branch ---

func test_decline() -> void:
	_check({"decision": "decline", "asked_experience": true, "observed_before_decision": true},
			"DECLINED", ["asked_questions", "observed_first", "declined_politely"], "decline")


func test_decline_wins_over_everything() -> void:
	assert_eq(EncounterRules.decide_outcome({"decision": "decline", "limit_reached": true,
			"contact": true}), "DECLINED")


func test_watch_and_end() -> void:
	_check({"decision": "watch", "ended": true},
			"CALM_OBSERVATION", ["watched_from_distance", "ended_early"], "watch and end")


func test_watch_only_branch() -> void:
	_check({"watch_only": true, "ended": true},
			"CALM_OBSERVATION", ["watched_from_distance", "ended_early"], "watch_only")


func test_greet_ended_calm() -> void:
	_check({"decision": "greet", "staged": true, "ended": true},
			"CALM_OBSERVATION", ["approached_gradually", "ended_early"], "greet ended calm")


func test_greet_gave_room_calm_no_unease() -> void:
	_check({"decision": "greet", "staged": true, "gave_room": true, "ended": true},
			"CALM_OBSERVATION", ["approached_gradually", "stepped_back", "ended_early"],
			"greet gave room no unease")


func test_greet_contact() -> void:
	_check({"decision": "greet", "staged": true, "contact": true, "asked_excited": true},
			"POSITIVE_GREETING", ["asked_questions", "approached_gradually", "greeted"],
			"greet contact")


func test_contact_after_end_is_not_ended_early() -> void:
	var tags: Array[String] = EncounterRules.derive_tags(
			{"decision": "greet", "staged": true, "contact": true, "ended": true}, _db().get_tags())
	assert_false(tags.has("ended_early"), "ended after contact is not early")


func test_give_room_intervention() -> void:
	_check({"decision": "greet", "staged": true, "unease_shown": true, "acted_before_limit": true,
			"gave_room": true, "observed_before_decision": true},
			"SUCCESSFUL_INTERVENTION",
			["observed_first", "approached_gradually", "noticed_discomfort", "stepped_back"],
			"give room intervention")


func test_ask_owner_intervention() -> void:
	_check({"decision": "greet", "staged": true, "unease_shown": true, "acted_before_limit": true,
			"asked_owner": true},
			"SUCCESSFUL_INTERVENTION",
			["approached_gradually", "noticed_discomfort", "asked_owner"], "ask owner intervention")


func test_end_early_with_unease() -> void:
	_check({"decision": "greet", "staged": true, "unease_shown": true, "acted_before_limit": true,
			"ended": true},
			"SUCCESSFUL_INTERVENTION",
			["approached_gradually", "noticed_discomfort", "ended_early"], "end early with unease")


func test_unease_without_acting_is_calm() -> void:
	assert_eq(EncounterRules.decide_outcome({"decision": "greet", "unease_shown": true}),
			"CALM_OBSERVATION", "unease alone is not an intervention")
	assert_eq(EncounterRules.decide_outcome({"decision": "greet", "acted_before_limit": true}),
			"CALM_OBSERVATION", "acting without unease is not an intervention")


func test_overwhelmed() -> void:
	_check({"decision": "greet", "staged": true, "unease_shown": true,
			"continued_while_uneasy": true, "limit_reached": true},
			"OVERWHELMED", ["pushed_past_discomfort"], "overwhelmed")


func test_overwhelmed_recovered() -> void:
	_check({"decision": "greet", "staged": true, "unease_shown": true,
			"continued_while_uneasy": true, "limit_reached": true, "recovered": true,
			"gave_room": true},
			"OVERWHELMED", ["stepped_back", "pushed_past_discomfort", "recovered"],
			"overwhelmed recovered")


func test_recovered_flag_without_limit_gives_no_recovered_tag() -> void:
	var tags: Array[String] = EncounterRules.derive_tags({"recovered": true}, _db().get_tags())
	assert_false(tags.has("recovered"), "recovered needs the limit")


func test_walked_away_from_calm() -> void:
	_check({"decision": "greet", "staged": true, "walked_away": true},
			"CALM_OBSERVATION", ["approached_gradually", "walked_away"], "walked away calm")


func test_walked_away_keeps_the_state_they_left_in() -> void:
	assert_eq(EncounterRules.decide_outcome({"decision": "greet", "limit_reached": true,
			"walked_away": true}), "OVERWHELMED")
	assert_eq(EncounterRules.decide_outcome({"decision": "greet", "contact": true,
			"walked_away": true}), "POSITIVE_GREETING")


func test_continue_while_uneasy_blocks_approached_gradually() -> void:
	var tags: Array[String] = EncounterRules.derive_tags(
			{"decision": "greet", "staged": true, "continued_while_uneasy": true}, _db().get_tags())
	assert_false(tags.has("approached_gradually"))


func test_greet_without_staging_is_not_gradual() -> void:
	var tags: Array[String] = EncounterRules.derive_tags({"decision": "greet"}, _db().get_tags())
	assert_false(tags.has("approached_gradually"))


func test_empty_history() -> void:
	_check({}, "CALM_OBSERVATION", [], "empty history")


func test_both_questions_give_one_tag() -> void:
	var tags: Array[String] = EncounterRules.derive_tags(
			{"asked_experience": true, "asked_excited": true}, _db().get_tags())
	assert_eq(tags, ["asked_questions"] as Array[String])


func test_tags_follow_vocabulary_order_without_duplicates_or_strangers() -> void:
	var vocab: Array[String] = _db().get_tags()
	var everything: Dictionary = {"decision": "watch", "asked_experience": true, "asked_excited": true,
			"observed_before_decision": true, "watch_only": true, "staged": true, "unease_shown": true,
			"gave_room": true, "asked_owner": true, "ended": true, "limit_reached": true,
			"recovered": true, "acted_before_limit": true, "walked_away": true}
	var tags: Array[String] = EncounterRules.derive_tags(everything, vocab)
	var last: int = -1
	for tag in tags:
		assert_true(vocab.has(tag), "%s is in the vocabulary" % tag)
		var at: int = vocab.find(tag)
		assert_true(at > last, "%s keeps vocabulary order" % tag)
		last = at
	var seen: Dictionary = {}
	for tag in tags:
		assert_false(seen.has(tag), "no duplicate %s" % tag)
		seen[tag] = true
	# A trimmed vocabulary filters the result, an empty one gives nothing.
	var small: Array[String] = ["recovered", "greeted", "asked_owner"]
	assert_eq(EncounterRules.derive_tags(everything, small),
			["recovered", "asked_owner"] as Array[String], "result follows the given vocabulary")
	assert_eq(EncounterRules.derive_tags(everything, []), [] as Array[String])


func test_temperament_never_changes_outcome_or_tags() -> void:
	# No function here takes a temperament: a stray key in the history changes nothing.
	var vocab: Array[String] = _db().get_tags()
	var cfg: Dictionary = _db().get_tuning("consequences")
	var base: Dictionary = {"decision": "greet", "staged": true, "unease_shown": true,
			"acted_before_limit": true, "gave_room": true}
	var expected_outcome: String = EncounterRules.decide_outcome(base)
	var expected_tags: Array[String] = EncounterRules.derive_tags(base, vocab)
	var expected_deltas: Dictionary = EncounterRules.consequences(expected_outcome, false, cfg)
	for temperament in ["curious", "cautious", "playful"]:
		var h: Dictionary = base.duplicate()
		h["temperament"] = temperament
		var outcome: String = EncounterRules.decide_outcome(h)
		assert_eq(outcome, expected_outcome, temperament)
		assert_eq(EncounterRules.derive_tags(h, vocab), expected_tags, temperament)
		assert_eq(EncounterRules.consequences(outcome, false, cfg), expected_deltas, temperament)


# --- Consequences ---

func test_consequences_for_all_outcomes() -> void:
	var db: EncounterDB = _db()
	var cfg: Dictionary = db.get_tuning("consequences")
	assert_eq(db.get_outcomes().size(), 5, "five outcomes")
	for outcome in db.get_outcomes():
		var got: Dictionary = EncounterRules.consequences(outcome, false, cfg)
		assert_eq(got, db.get_consequence(outcome), outcome + " matches the tuning")
	assert_eq(EncounterRules.consequences("DECLINED", false, cfg), {}, "DECLINED has no penalty")
	assert_eq(EncounterRules.consequences("DECLINED", true, cfg), {}, "DECLINED stays empty")
	assert_eq(EncounterRules.consequences("POSITIVE_GREETING", false, cfg),
			{"confidence": 4, "social_comfort": 5, "bond": 1, "energy": -4})
	assert_eq(EncounterRules.consequences("CALM_OBSERVATION", false, cfg),
			{"confidence": 2, "social_comfort": 1, "stress": -2})
	assert_eq(EncounterRules.consequences("SUCCESSFUL_INTERVENTION", false, cfg),
			{"bond": 4, "stress": -3, "confidence": 1})


func test_consequences_overwhelmed_recovered_is_softer() -> void:
	var cfg: Dictionary = _db().get_tuning("consequences")
	var hard: Dictionary = EncounterRules.consequences("OVERWHELMED", false, cfg)
	var soft: Dictionary = EncounterRules.consequences("OVERWHELMED", true, cfg)
	assert_eq(hard, {"stress": 8, "confidence": -3, "social_comfort": -3})
	assert_eq(soft, {"stress": 3, "confidence": -1, "social_comfort": -1, "bond": 1})
	assert_true(float(soft["stress"]) < float(hard["stress"]), "less stress when recovered")


func test_recovered_does_not_soften_other_outcomes() -> void:
	var cfg: Dictionary = _db().get_tuning("consequences")
	assert_eq(EncounterRules.consequences("POSITIVE_GREETING", true, cfg),
			EncounterRules.consequences("POSITIVE_GREETING", false, cfg))


func test_consequences_returns_a_copy() -> void:
	var cfg: Dictionary = _db().get_tuning("consequences")
	var got: Dictionary = EncounterRules.consequences("POSITIVE_GREETING", false, cfg)
	got["bond"] = 99
	got["extra"] = 1
	assert_eq(cfg["POSITIVE_GREETING"]["bond"], 1, "the config is untouched")
	assert_eq(EncounterRules.consequences("POSITIVE_GREETING", false, cfg)["bond"], 1)


func test_consequences_unknown_outcome_is_empty() -> void:
	assert_eq(EncounterRules.consequences("NOPE", false, _db().get_tuning("consequences")), {})


# --- Menu ---

func _menu(phase: String, cooper: String = "CALM", room: bool = false, staged: bool = false,
		checkpoint: bool = false) -> Array[String]:
	return EncounterRules.menu({"phase": phase, "cooper_state": cooper, "has_room_behind": room,
			"staged": staged, "checkpoint": checkpoint})


func test_menu_greeting_everything() -> void:
	assert_eq(_menu("GREETING", "EXCITED", true, true, true),
			["continue", "give_room", "ask_owner", "end"] as Array[String])


func test_menu_greeting_end_is_always_there() -> void:
	for cooper in ["CALM", "EXCITED", "PULLING", "SETTLED", "GREETING"]:
		for room in [false, true]:
			for checkpoint in [false, true]:
				assert_true(_menu("GREETING", cooper, room, false, checkpoint).has("end"),
						"end in GREETING (%s %s %s)" % [cooper, room, checkpoint])


func test_menu_greeting_give_room_needs_room() -> void:
	assert_false(_menu("GREETING", "EXCITED", false).has("give_room"))
	assert_true(_menu("GREETING", "EXCITED", true).has("give_room"))


func test_menu_greeting_ask_owner_only_when_excited_or_pulling() -> void:
	for cooper in ["CALM", "EXCITED", "PULLING", "SETTLED", "GREETING"]:
		var want: bool = cooper == "EXCITED" or cooper == "PULLING"
		assert_eq(_menu("GREETING", cooper, true).has("ask_owner"), want, "ask_owner at " + cooper)


func test_menu_greeting_continue_only_at_a_checkpoint() -> void:
	assert_false(_menu("GREETING", "CALM", true, true, false).has("continue"))
	assert_true(_menu("GREETING", "CALM", false, false, true).has("continue"))
	assert_eq(_menu("GREETING", "CALM", false, false, false), ["end"] as Array[String])
	assert_eq(_menu("GREETING", "SETTLED", false, false, true),
			["continue", "end"] as Array[String])


func test_menu_observing() -> void:
	assert_eq(_menu("OBSERVING", "CALM", false, false), ["keep_watching", "end"] as Array[String])
	assert_eq(_menu("OBSERVING", "CALM", false, true),
			["keep_watching", "say_hi", "end"] as Array[String])
	# Room, Cooper's state and the checkpoint flag do not matter while observing.
	assert_eq(_menu("OBSERVING", "PULLING", true, true, true),
			["keep_watching", "say_hi", "end"] as Array[String])


func test_menu_recovery() -> void:
	assert_eq(_menu("RECOVERY", "SETTLED", true), ["give_room", "ask_owner", "end"] as Array[String])
	assert_eq(_menu("RECOVERY", "CALM", false), ["ask_owner", "end"] as Array[String])


func test_menu_no_stage_offers_only_watch_here_and_goodbye() -> void:
	for room in [false, true]:
		for staged in [false, true]:
			for checkpoint in [false, true]:
				var ids: Array[String] = _menu("NO_STAGE", "EXCITED", room, staged, checkpoint)
				assert_eq(ids, ["watch_here", "goodbye"] as Array[String])
				assert_false(ids.has("say_hi"), "never says hi")
				assert_false(ids.has("continue"), "never contact")


func test_menu_ids_are_known_menu_ids() -> void:
	var known: Array = EncounterDB.MENU_IDS
	for phase in ["OBSERVING", "GREETING", "RECOVERY", "NO_STAGE"]:
		for cooper in ["CALM", "EXCITED", "PULLING", "SETTLED", "GREETING"]:
			for bits in 8:
				for id in _menu(phase, cooper, bits & 1 != 0, bits & 2 != 0, bits & 4 != 0):
					assert_true(known.has(id), "%s is a known menu id" % id)


func test_menu_unknown_phase_and_missing_keys() -> void:
	assert_eq(EncounterRules.menu({}), [] as Array[String])
	assert_eq(EncounterRules.menu({"phase": "NOPE"}), [] as Array[String])
	assert_eq(EncounterRules.menu({"phase": "GREETING"}), ["end"] as Array[String])


# --- complete() ---

func _fresh() -> Object:
	return GameStateScript.new()


func _contact_parts() -> Dictionary:
	var db: EncounterDB = _db()
	var history: Dictionary = {"decision": "greet", "staged": true, "contact": true}
	var outcome: String = EncounterRules.decide_outcome(history)
	return {
		"outcome": outcome,
		"tags": EncounterRules.derive_tags(history, db.get_tags()),
		"deltas": EncounterRules.consequences(outcome, false, db.get_tuning("consequences")),
	}


func test_complete_first_call_records_tags_and_stats() -> void:
	var gs: Object = _fresh()
	var before: Dictionary = {}
	for stat in STATS:
		before[stat] = gs.puppy.get_stat(stat)
	var parts: Dictionary = _contact_parts()
	assert_eq(parts["outcome"], "POSITIVE_GREETING")
	assert_true(EncounterRules.complete(gs, "emma_cooper", parts["outcome"], TAGS_FLAG,
			parts["tags"], parts["deltas"]), "first completion returns true")
	assert_true(gs.is_encounter_completed("emma_cooper"))
	assert_eq(gs.get_encounter("emma_cooper")["outcome"], "POSITIVE_GREETING")
	var flag: Variant = gs.get_flag(TAGS_FLAG)
	assert_true(flag is Array, "the flag is an Array")
	assert_eq(flag, ["approached_gradually", "greeted"])
	for item in flag:
		assert_true(item is String, "each tag is a String")
	for stat in STATS:
		var delta: float = float(parts["deltas"].get(stat, 0))
		var expected: float = clampf(before[stat] + delta, gs.puppy.get_min(stat),
				gs.puppy.get_max(stat))
		assert_eq(gs.puppy.get_stat(stat), expected, "stat %s after" % stat)
	assert_true(gs.puppy.get_stat("confidence") != before["confidence"], "confidence moved")
	gs.free()


func test_complete_second_call_changes_nothing() -> void:
	var gs: Object = _fresh()
	var parts: Dictionary = _contact_parts()
	assert_true(EncounterRules.complete(gs, "emma_cooper", parts["outcome"], TAGS_FLAG,
			parts["tags"], parts["deltas"]))
	var before: Dictionary = gs.to_dict()
	# A different outcome, other tags and other deltas on the repeat must change nothing either.
	assert_false(EncounterRules.complete(gs, "emma_cooper", "OVERWHELMED", TAGS_FLAG,
			["pushed_past_discomfort"], {"stress": 8, "bond": 50}), "repeat returns false")
	assert_false(EncounterRules.complete(gs, "emma_cooper", parts["outcome"], TAGS_FLAG,
			parts["tags"], parts["deltas"]), "identical repeat returns false")
	assert_eq(gs.to_dict(), before, "to_dict is identical after the repeats")
	gs.free()


func test_complete_declined_changes_no_stat() -> void:
	var gs: Object = _fresh()
	var stats_before: Dictionary = gs.puppy.to_dict()
	var history: Dictionary = {"decision": "decline"}
	var db: EncounterDB = _db()
	var outcome: String = EncounterRules.decide_outcome(history)
	var deltas: Dictionary = EncounterRules.consequences(outcome, false,
			db.get_tuning("consequences"))
	assert_true(EncounterRules.complete(gs, "emma_cooper", outcome, TAGS_FLAG,
			EncounterRules.derive_tags(history, db.get_tags()), deltas))
	assert_eq(gs.puppy.to_dict(), stats_before, "no stat moved")
	assert_eq(gs.get_encounter("emma_cooper")["outcome"], "DECLINED")
	assert_eq(gs.get_flag(TAGS_FLAG), ["declined_politely"])
	gs.free()


func test_complete_with_empty_tags_still_writes_the_flag() -> void:
	var gs: Object = _fresh()
	assert_true(EncounterRules.complete(gs, "emma_cooper", "CALM_OBSERVATION", TAGS_FLAG, [], {}))
	assert_eq(gs.get_flag(TAGS_FLAG), [])
	assert_true(gs.get_flag(TAGS_FLAG) is Array)
	gs.free()


func test_complete_flag_does_not_alias_the_callers_array() -> void:
	var gs: Object = _fresh()
	var typed: Array[String] = ["greeted"]
	EncounterRules.complete(gs, "emma_cooper", "POSITIVE_GREETING", TAGS_FLAG, typed, {})
	typed.append("walked_away")
	assert_eq(gs.get_flag(TAGS_FLAG), ["greeted"], "the flag keeps its own copy")
	gs.free()


func test_complete_overwhelmed_recovered_applies_the_softer_deltas() -> void:
	var gs: Object = _fresh()
	var stress_before: float = gs.puppy.get_stat("stress")
	var deltas: Dictionary = EncounterRules.consequences("OVERWHELMED", true,
			_db().get_tuning("consequences"))
	assert_true(EncounterRules.complete(gs, "emma_cooper", "OVERWHELMED", TAGS_FLAG,
			["pushed_past_discomfort", "recovered"], deltas))
	assert_eq(gs.puppy.get_stat("stress"), clampf(stress_before + 3.0,
			gs.puppy.get_min("stress"), gs.puppy.get_max("stress")))
	gs.free()


func test_complete_flag_survives_a_save_round_trip() -> void:
	var gs: Object = _fresh()
	var parts: Dictionary = _contact_parts()
	EncounterRules.complete(gs, "emma_cooper", parts["outcome"], TAGS_FLAG, parts["tags"],
			parts["deltas"])
	var other: Object = _fresh()
	other.from_dict(gs.to_dict())
	assert_eq(other.get_flag(TAGS_FLAG), ["approached_gradually", "greeted"])
	assert_true(other.get_flag(TAGS_FLAG) is Array)
	assert_true(other.is_encounter_completed("emma_cooper"))
	assert_eq(other.to_dict(), gs.to_dict(), "round trip keeps everything")
	assert_false(EncounterRules.complete(other, "emma_cooper", "DECLINED", TAGS_FLAG, [], {}),
			"a loaded game cannot complete it again")
	other.free()
	gs.free()

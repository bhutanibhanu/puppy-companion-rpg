## encounter-emma-cooper T6: the pure EncounterSession state machine, driven with scripted event
## sequences against the shipped tuning (EncounterDB.load_default()). One test per branch of design
## §6.3, the illegal-event table over every state, the second resolution, zone once per entry, the
## tier read once, no_stage, the recovery path, cancel.
extends "res://tests/test_case.gd"

const EncounterSession := preload("res://scripts/encounter/encounter_session.gd")
const EncounterRules := preload("res://scripts/encounter/encounter_rules.gd")
const EncounterDB := preload("res://scripts/encounter/encounter_db.gd")

const S := EncounterSession
const CALM: Dictionary = {"stress": 10, "confidence": 80, "social_comfort": 80, "energy": 80}
## One tier point (stress high): tier 1.
const UNEASY: Dictionary = {"stress": 60, "confidence": 80, "social_comfort": 80, "energy": 80}
## Two tier points: tier 2.
const SHAKEN: Dictionary = {"stress": 60, "confidence": 30, "social_comfort": 80, "energy": 80}

var _db: EncounterDB = null


func _database() -> EncounterDB:
	if _db == null:
		_db = EncounterDB.load_default()
		assert_eq(_db.get_errors().size(), 0, "shipped data loads clean")
	return _db


func _new(temperament: String = "curious") -> EncounterSession:
	var db: EncounterDB = _database()
	var tuning: Dictionary = {
		"zones": db.get_tuning("zones"),
		"tiers": db.get_tuning("tiers"),
		"pressure": db.get_tuning("pressure"),
		"puppy_tiers": db.get_puppy_tiers(),
	}
	var session: EncounterSession = EncounterSession.new()
	assert_true(session.setup(tuning, db.get_tags(), db.get_tuning("consequences"), temperament))
	return session


# --- Drivers ---

func _send(s: EncounterSession, event: Dictionary) -> Array[Dictionary]:
	return s.handle(event)


func _types(commands: Array[Dictionary]) -> Array[String]:
	var out: Array[String] = []
	for cmd: Dictionary in commands:
		out.append(str(cmd.get("type", "")))
	return out


func _zone(s: EncounterSession, zone: String, stats: Dictionary = CALM,
		room: bool = true) -> Array[Dictionary]:
	return s.handle({"type": "zone", "zone": zone, "stats": stats, "has_room_behind": room})


func _action(s: EncounterSession, id: String, room: bool = true) -> Array[Dictionary]:
	return s.handle({"type": "action", "id": id, "has_room_behind": room})


func _decide(s: EncounterSession, choice: String) -> Array[Dictionary]:
	s.handle({"type": "talk_started"})
	return s.handle({"type": "decision", "choice": choice})


## AVAILABLE -> CONVERSATION -> SETUP -> OBSERVING.
func _to_observing(s: EncounterSession) -> void:
	_decide(s, "watch")
	s.handle({"type": "staged"})


## AVAILABLE -> ... -> GREETING (free movement, nothing entered yet).
func _to_greeting(s: EncounterSession) -> void:
	_decide(s, "greet")
	s.handle({"type": "staged"})


## GREETING, then the approach checkpoint for the given stats.
func _to_checkpoint(s: EncounterSession, stats: Dictionary) -> Array[Dictionary]:
	_to_greeting(s)
	return _zone(s, "approach", stats)


## From a checkpoint (after Continue): leave and come back to the approach zone for a new checkpoint.
func _reenter_approach(s: EncounterSession, stats: Dictionary) -> Array[Dictionary]:
	_zone(s, "observation", stats)
	return _zone(s, "approach", stats)


## The last command of a list, which for a resolving event is the "resolve" command.
func _resolve_cmd(commands: Array[Dictionary]) -> Dictionary:
	assert_true(not commands.is_empty(), "there are commands")
	if commands.is_empty():
		return {}
	var last: Dictionary = commands[commands.size() - 1]
	assert_eq(last.get("type"), "resolve", "the last command resolves")
	return last


## Checks the outcome and the exact tag set (compared in vocabulary order) of a finished session.
func _check_result(s: EncounterSession, commands: Array[Dictionary], outcome: String,
		expected_tags: Array, label: String) -> void:
	var cmd: Dictionary = _resolve_cmd(commands)
	var vocab: Array[String] = _database().get_tags()
	var wanted: Array[String] = []
	for tag in vocab:
		if expected_tags.has(tag):
			wanted.append(tag)
	assert_eq(wanted.size(), expected_tags.size(), label + ": expected tags are in the vocabulary")
	assert_eq(cmd.get("outcome"), outcome, label + ": outcome")
	assert_eq(cmd.get("tags"), wanted, label + ": tags")
	assert_eq(s.get_outcome(), outcome, label + ": get_outcome")
	assert_eq(s.get_tags(), wanted, label + ": get_tags")
	assert_eq(s.get_state(), S.RESOLUTION, label + ": state RESOLUTION")
	assert_true(s.is_resolved(), label + ": resolved")
	assert_eq(cmd.get("history"), s.get_history(), label + ": resolve history equals get_history()")


# --- Basics ---

func test_state_names() -> void:
	assert_eq(S.state_name(S.AVAILABLE), "AVAILABLE")
	assert_eq(S.state_name(S.CONVERSATION), "CONVERSATION")
	assert_eq(S.state_name(S.SETUP), "SETUP")
	assert_eq(S.state_name(S.OBSERVING), "OBSERVING")
	assert_eq(S.state_name(S.GREETING), "GREETING")
	assert_eq(S.state_name(S.CONTEXT_DECISION), "CONTEXT_DECISION")
	assert_eq(S.state_name(S.RESOLUTION), "RESOLUTION")
	assert_eq(S.state_name(S.COMPLETE), "COMPLETE")
	assert_eq(S.state_name(99), "UNKNOWN")
	var ids: Array = [S.AVAILABLE, S.CONVERSATION, S.SETUP, S.OBSERVING, S.GREETING,
			S.CONTEXT_DECISION, S.RESOLUTION, S.COMPLETE]
	for i in ids.size():
		assert_eq(ids[i], i, "states are distinct ints in the drawn order")


func test_fresh_session() -> void:
	var s: EncounterSession = _new()
	assert_eq(s.get_state(), S.AVAILABLE)
	assert_eq(s.get_pressure(), 0)
	assert_eq(s.get_cooper_state(), "CALM")
	assert_eq(s.get_tier(), -1)
	assert_eq(s.get_last_zone(), "")
	assert_eq(s.get_outcome(), "")
	assert_eq(s.get_tags(), [] as Array[String])
	assert_false(s.is_recovering())
	assert_false(s.is_resolved())
	assert_eq(s.get_history().get("decision"), "")
	assert_eq(s.get_history().get("staged"), false)
	# get_history is a copy
	var h: Dictionary = s.get_history()
	h["ended"] = true
	assert_eq(s.get_history().get("ended"), false)


func test_setup_rejects_missing_sections() -> void:
	var s: EncounterSession = EncounterSession.new()
	assert_false(s.setup({"tiers": {}, "pressure": {}}, [], {}, "curious"))
	assert_eq(s.handle({"type": "talk_started"}), [] as Array[Dictionary], "unconfigured ignores events")
	assert_eq(s.get_state(), S.AVAILABLE)


func test_talk_and_questions() -> void:
	var s: EncounterSession = _new()
	assert_eq(_types(_send(s, {"type": "talk_started"})), ["run_talk"] as Array[String])
	assert_eq(s.get_state(), S.CONVERSATION)
	assert_eq(_send(s, {"type": "asked", "which": "experience"}), [] as Array[Dictionary])
	assert_eq(_send(s, {"type": "asked", "which": "excited"}), [] as Array[Dictionary])
	assert_eq(_send(s, {"type": "asked", "which": "nonsense"}), [] as Array[Dictionary])
	assert_eq(s.get_history().get("asked_experience"), true)
	assert_eq(s.get_history().get("asked_excited"), true)
	assert_eq(s.get_state(), S.CONVERSATION)


func test_observed_only_before_the_decision() -> void:
	var s: EncounterSession = _new()
	assert_eq(_send(s, {"type": "observed"}), [] as Array[Dictionary])
	assert_eq(s.get_history().get("observed_before_decision"), true, "in AVAILABLE")
	var late: EncounterSession = _new()
	_to_observing(late)
	late.handle({"type": "observed"})
	assert_eq(late.get_history().get("observed_before_decision"), false, "after the decision")
	var talking: EncounterSession = _new()
	talking.handle({"type": "talk_started"})
	talking.handle({"type": "observed"})
	assert_eq(talking.get_history().get("observed_before_decision"), true, "in CONVERSATION")


# --- Every branch of design §6.3 ---

func test_decline() -> void:
	var s: EncounterSession = _new()
	s.handle({"type": "observed"})
	s.handle({"type": "talk_started"})
	s.handle({"type": "asked", "which": "experience"})
	var cmds: Array[Dictionary] = _send(s, {"type": "decision", "choice": "decline"})
	assert_eq(_types(cmds), ["resolve"] as Array[String])
	_check_result(s, cmds, "DECLINED",
			["asked_questions", "observed_first", "declined_politely"], "decline")
	assert_eq(s.get_consequences(), {}, "declining has no stat penalty")
	assert_eq(_send(s, {"type": "completed"}), [] as Array[Dictionary])
	assert_eq(s.get_state(), S.COMPLETE)
	assert_true(s.is_resolved(), "still resolved after COMPLETE")


func test_watch_then_end() -> void:
	var s: EncounterSession = _new()
	s.handle({"type": "talk_started"})
	var stage: Array[Dictionary] = _send(s, {"type": "decision", "choice": "watch"})
	assert_eq(stage, [{"type": "stage", "mode": "watch"}] as Array[Dictionary])
	assert_eq(s.get_state(), S.SETUP)
	assert_eq(s.get_history().get("decision"), "watch")
	assert_eq(_types(_send(s, {"type": "staged"})), ["movement_free"] as Array[String])
	assert_eq(s.get_state(), S.OBSERVING)
	assert_eq(s.get_history().get("staged"), true)
	var menu: Array[Dictionary] = _send(s, {"type": "menu_requested", "has_room_behind": true})
	assert_eq(menu, [{"type": "show_menu", "phase": "OBSERVING",
			"actions": ["keep_watching", "say_hi", "end"]}] as Array[Dictionary])
	assert_eq(s.get_state(), S.OBSERVING, "the OBSERVING menu keeps the state")
	assert_eq(_types(_action(s, "keep_watching")), ["movement_free"] as Array[String])
	# the menu was consumed by that action
	assert_eq(_action(s, "end"), [] as Array[Dictionary], "no menu open, no action")
	_send(s, {"type": "menu_requested"})
	var cmds: Array[Dictionary] = _action(s, "end")
	_check_result(s, cmds, "CALM_OBSERVATION", ["watched_from_distance", "ended_early"],
			"watch then end")


func test_watch_only_via_no_stage_then_goodbye() -> void:
	var s: EncounterSession = _new()
	_decide(s, "watch")
	var menu: Array[Dictionary] = _send(s, {"type": "no_stage"})
	assert_eq(menu, [{"type": "show_menu", "phase": "NO_STAGE",
			"actions": ["watch_here", "goodbye"]}] as Array[Dictionary])
	assert_eq(s.get_state(), S.SETUP)
	assert_eq(s.get_history().get("staged"), false)
	var cmds: Array[Dictionary] = _action(s, "goodbye")
	assert_eq(_types(cmds), ["resolve"] as Array[String])
	_check_result(s, cmds, "CALM_OBSERVATION", ["watched_from_distance", "ended_early"],
			"no stage, goodbye")


func test_watch_only_via_no_stage_then_watch_here() -> void:
	var s: EncounterSession = _new()
	_decide(s, "greet")
	_send(s, {"type": "no_stage"})
	assert_eq(_types(_action(s, "watch_here")), ["movement_free"] as Array[String])
	assert_eq(s.get_state(), S.OBSERVING)
	assert_eq(s.get_history().get("watch_only"), true)
	assert_eq(s.get_history().get("staged"), false)
	# never staged, so there is no way to say hi
	var menu: Array[Dictionary] = _send(s, {"type": "menu_requested", "has_room_behind": true})
	assert_eq(menu[0].get("actions"), ["keep_watching", "end"] as Array[String])
	assert_eq(_action(s, "say_hi"), [] as Array[Dictionary], "say_hi is not offered")
	var cmds: Array[Dictionary] = _action(s, "end")
	_check_result(s, cmds, "CALM_OBSERVATION", ["watched_from_distance", "ended_early"],
			"watch here then end")


func test_greet_no_unease_then_end() -> void:
	var s: EncounterSession = _new()
	var cp: Array[Dictionary] = _to_checkpoint(s, CALM)
	assert_eq(_types(cp), ["checkpoint"] as Array[String])
	assert_eq(cp[0].get("zone"), "approach")
	assert_eq(cp[0].get("tier"), 0)
	assert_eq(cp[0].get("unease_shown"), false)
	assert_eq(cp[0].get("cooper_state"), "EXCITED")
	assert_eq(cp[0].get("actions"), ["continue", "give_room", "ask_owner", "end"] as Array[String])
	assert_eq(s.get_state(), S.CONTEXT_DECISION)
	var cmds: Array[Dictionary] = _action(s, "end")
	_check_result(s, cmds, "CALM_OBSERVATION", ["approached_gradually", "ended_early"],
			"greet, no unease, end")


func test_greet_contact_at_tier_0() -> void:
	var s: EncounterSession = _new()
	_to_checkpoint(s, CALM)
	assert_eq(_types(_action(s, "continue")), ["movement_free"] as Array[String])
	assert_eq(s.get_state(), S.GREETING)
	assert_eq(s.get_pressure(), 0, "tier 0 adds no pressure")
	var cp: Array[Dictionary] = _zone(s, "close")
	assert_eq(_types(cp), ["checkpoint"] as Array[String])
	assert_eq(cp[0].get("zone"), "close")
	var cmds: Array[Dictionary] = _action(s, "continue")
	assert_eq(_types(cmds), ["contact", "resolve"] as Array[String])
	_check_result(s, cmds, "POSITIVE_GREETING", ["approached_gradually", "greeted"],
			"greet, contact at tier 0")
	assert_eq(s.get_cooper_state(), "GREETING")


func test_contact_at_tier_1_after_give_room() -> void:
	var s: EncounterSession = _new()
	_to_checkpoint(s, UNEASY)
	_action(s, "give_room")
	assert_eq(s.get_cooper_state(), "SETTLED")
	var cp: Array[Dictionary] = _zone(s, "close", UNEASY)
	assert_eq(_types(cp), ["checkpoint"] as Array[String])
	var cmds: Array[Dictionary] = _action(s, "continue")
	assert_eq(_types(cmds), ["contact", "resolve"] as Array[String])
	_check_result(s, cmds, "POSITIVE_GREETING",
			["approached_gradually", "noticed_discomfort", "stepped_back", "greeted"],
			"tier 1, settled, contact")


func test_tier_1_give_room_intervention() -> void:
	var s: EncounterSession = _new()
	var cp: Array[Dictionary] = _to_checkpoint(s, UNEASY)
	assert_eq(cp[0].get("tier"), 1)
	assert_eq(cp[0].get("unease_shown"), true)
	var want: Dictionary = EncounterRules.puppy_reaction(1, "curious",
			_database().get_puppy_tiers())
	assert_eq(cp[0].get("reaction"), want)
	var cmds: Array[Dictionary] = _action(s, "give_room")
	assert_eq(cmds, [{"type": "give_room"}, {"type": "movement_free"}] as Array[Dictionary])
	assert_eq(s.get_state(), S.GREETING)
	assert_eq(s.get_cooper_state(), "SETTLED")
	assert_eq(s.get_history().get("acted_before_limit"), true)
	_zone(s, "observation", UNEASY)
	_zone(s, "approach", UNEASY)
	var end: Array[Dictionary] = _action(s, "end")
	_check_result(s, end, "SUCCESSFUL_INTERVENTION",
			["approached_gradually", "noticed_discomfort", "stepped_back", "ended_early"],
			"tier 1 give room then end")


func test_tier_1_ask_owner_intervention() -> void:
	var s: EncounterSession = _new()
	_to_checkpoint(s, UNEASY)
	var cmds: Array[Dictionary] = _action(s, "ask_owner")
	assert_eq(cmds, [{"type": "ask_owner"}, {"type": "movement_free"}] as Array[Dictionary])
	assert_eq(s.get_cooper_state(), "SETTLED")
	assert_eq(s.get_history().get("asked_owner"), true)
	var away: Array[Dictionary] = s.handle({"type": "walked_away"})
	_check_result(s, away, "SUCCESSFUL_INTERVENTION",
			["approached_gradually", "noticed_discomfort", "asked_owner", "walked_away"],
			"ask owner then walk away")


func test_end_early_with_unease() -> void:
	var s: EncounterSession = _new()
	_to_checkpoint(s, UNEASY)
	var cmds: Array[Dictionary] = _action(s, "end")
	_check_result(s, cmds, "SUCCESSFUL_INTERVENTION",
			["approached_gradually", "noticed_discomfort", "ended_early"], "end early with unease")


func test_give_room_without_unease_stays_calm() -> void:
	var s: EncounterSession = _new()
	_to_checkpoint(s, CALM)
	_action(s, "give_room")
	assert_eq(s.get_history().get("acted_before_limit"), false)
	var cmds: Array[Dictionary] = _action_after_menu(s, "end")
	_check_result(s, cmds, "CALM_OBSERVATION",
			["approached_gradually", "stepped_back", "ended_early"], "give room, no unease")


## Opens the Space menu in GREETING and picks an action from it.
func _action_after_menu(s: EncounterSession, id: String) -> Array[Dictionary]:
	s.handle({"type": "menu_requested", "has_room_behind": true})
	return _action(s, id)


# --- Pressure, overwhelm, recovery ---

func test_tier_1_continue_adds_pressure_and_pulls() -> void:
	var s: EncounterSession = _new()
	_to_checkpoint(s, UNEASY)
	var cmds: Array[Dictionary] = _action(s, "continue")
	assert_eq(cmds, [{"type": "movement_free"}] as Array[Dictionary])
	assert_eq(s.get_pressure(), 1)
	assert_eq(s.get_cooper_state(), "PULLING")
	assert_eq(s.get_history().get("continued_while_uneasy"), true)
	assert_false(s.is_recovering())


func test_contact_possible_false_gets_no_contact_even_at_tier_0() -> void:
	var s: EncounterSession = _new()
	_to_checkpoint(s, CALM)
	_action(s, "continue")
	_zone(s, "close")
	var cooper_before: String = s.get_cooper_state()
	var cmds: Array[Dictionary] = s.handle({"type": "action", "id": "continue", "has_room_behind": true,
			"contact_possible": false})
	assert_eq(cmds, [{"type": "movement_free"}] as Array[Dictionary], "the puppy could not meet Cooper")
	assert_false(s.get_history().get("contact"), "history.contact stays false")
	assert_false(s.is_resolved(), "nothing resolved")
	assert_eq(s.get_state(), S.GREETING)
	assert_eq(s.get_cooper_state(), cooper_before, "Cooper stays as he is")
	# The player can still End (Space, then End): calm observation, no greeted tag.
	assert_eq(_types(s.handle({"type": "menu_requested", "has_room_behind": true})), ["show_menu"] as Array[String])
	assert_eq(_types(_action(s, "end")), ["resolve"] as Array[String])
	assert_eq(s.get_outcome(), "CALM_OBSERVATION")
	assert_false(s.get_tags().has("greeted"), "no greeted tag")


func test_contact_possible_true_or_missing_key_keeps_the_contact() -> void:
	var s: EncounterSession = _new()
	_to_checkpoint(s, CALM)
	_action(s, "continue")
	_zone(s, "close")
	var cmds: Array[Dictionary] = s.handle({"type": "action", "id": "continue", "has_room_behind": true,
			"contact_possible": true})
	assert_eq(_types(cmds), ["contact", "resolve"] as Array[String], "explicit true")
	# The key missing (the pure session tests): the same as true. _action sends no contact_possible.
	var t: EncounterSession = _new()
	_to_checkpoint(t, CALM)
	_action(t, "continue")
	_zone(t, "close")
	var event: Dictionary = {"type": "action", "id": "continue", "has_room_behind": true}
	assert_false(event.has("contact_possible"), "the key is missing")
	assert_eq(_types(t.handle(event)), ["contact", "resolve"] as Array[String], "missing key counts as possible")
	assert_true(t.get_history().get("contact"))


## To the close checkpoint at tier 0 with Continue just sent: state RESOLUTION from a contact.
func _to_contact_resolution(s: EncounterSession) -> Array[Dictionary]:
	_to_checkpoint(s, CALM)
	_action(s, "continue")
	_zone(s, "close")
	return _action(s, "continue")


func test_contact_failed_reverts_the_contact_resolution_to_greeting() -> void:
	var s: EncounterSession = _new()
	var cmds: Array[Dictionary] = _to_contact_resolution(s)
	assert_eq(_types(cmds), ["contact", "resolve"] as Array[String])
	assert_eq(s.get_state(), S.RESOLUTION)
	assert_true(s.is_resolved())
	var out: Array[Dictionary] = s.handle({"type": "contact_failed"})
	assert_eq(out, [{"type": "movement_free"}] as Array[Dictionary], "movement_free only")
	assert_eq(s.get_state(), S.GREETING, "back to GREETING")
	assert_false(s.get_history()["contact"], "contact false")
	assert_false(s.is_resolved(), "not resolved")
	assert_eq(s.get_outcome(), "", "no outcome")
	assert_eq(s.get_tags(), [] as Array[String], "no tags")
	assert_eq(s.get_consequences(), {}, "no consequences")
	assert_eq(s.get_cooper_state(), "EXCITED", "Cooper is back to the state he had before the contact")
	# A second contact_failed is ignored (nothing pending any more).
	assert_eq(s.handle({"type": "contact_failed"}), [] as Array[Dictionary], "second one ignored")
	assert_eq(s.get_state(), S.GREETING)


func test_end_after_contact_failed_resolves_normally_without_greeted() -> void:
	var s: EncounterSession = _new()
	_to_contact_resolution(s)
	s.handle({"type": "contact_failed"})
	var menu: Array[Dictionary] = s.handle({"type": "menu_requested", "has_room_behind": true})
	assert_eq(_types(menu), ["show_menu"] as Array[String], "the Space menu opens again")
	var cmds: Array[Dictionary] = _action(s, "end")
	assert_eq(_types(cmds), ["resolve"] as Array[String])
	assert_eq(s.get_outcome(), "CALM_OBSERVATION")
	assert_false(s.get_tags().has("greeted"), "no greeted tag")
	assert_false(s.get_history()["contact"])
	# A late contact_failed does not touch this resolution (it did not come from a contact).
	assert_eq(s.handle({"type": "contact_failed"}), [] as Array[Dictionary])
	assert_true(s.is_resolved())
	assert_eq(s.get_outcome(), "CALM_OBSERVATION")


func test_contact_failed_is_ignored_in_every_other_state_and_after_completed() -> void:
	var event: Dictionary = {"type": "contact_failed"}
	var a: EncounterSession = _new()
	assert_eq(a.handle(event), [] as Array[Dictionary], "AVAILABLE")
	a.handle({"type": "talk_started"})
	assert_eq(a.handle(event), [] as Array[Dictionary], "CONVERSATION")
	a.handle({"type": "decision", "choice": "greet"})
	assert_eq(a.handle(event), [] as Array[Dictionary], "SETUP")
	a.handle({"type": "staged"})
	assert_eq(a.handle(event), [] as Array[Dictionary], "GREETING")
	assert_eq(a.get_state(), S.GREETING)
	_zone(a, "approach")
	assert_eq(a.handle(event), [] as Array[Dictionary], "CONTEXT_DECISION")
	assert_eq(a.get_state(), S.CONTEXT_DECISION)
	var b: EncounterSession = _new()
	_to_observing(b)
	assert_eq(b.handle(event), [] as Array[Dictionary], "OBSERVING")
	assert_eq(b.get_state(), S.OBSERVING)
	# After completed: RESOLUTION -> COMPLETE, then the revert is gone.
	var c: EncounterSession = _new()
	_to_contact_resolution(c)
	c.handle({"type": "completed"})
	assert_eq(c.get_state(), S.COMPLETE)
	assert_eq(c.handle(event), [] as Array[Dictionary], "COMPLETE")
	assert_eq(c.get_state(), S.COMPLETE)
	assert_true(c.is_resolved())
	assert_eq(c.get_outcome(), "POSITIVE_GREETING", "the recorded outcome is untouched")
	assert_true(c.get_history()["contact"])
	# A resolution that is not a contact (decline) ignores it too.
	var d: EncounterSession = _new()
	_decide(d, "decline")
	assert_eq(d.get_state(), S.RESOLUTION)
	assert_eq(d.handle(event), [] as Array[Dictionary], "decline resolution")
	assert_eq(d.get_state(), S.RESOLUTION)
	assert_eq(d.get_outcome(), "DECLINED")


func test_tier_1_close_continue_with_pressure_gets_no_contact() -> void:
	var s: EncounterSession = _new()
	_to_checkpoint(s, UNEASY)
	_action(s, "continue")
	_zone(s, "close", UNEASY)
	var cmds: Array[Dictionary] = _action(s, "continue")
	assert_eq(cmds, [{"type": "movement_free"}] as Array[Dictionary], "no contact at tier 1 not settled")
	assert_eq(s.get_pressure(), 2)
	assert_eq(s.get_cooper_state(), "PULLING")
	assert_eq(s.get_state(), S.GREETING)
	assert_false(s.get_history().get("contact"))


func test_tier_2_never_gets_contact() -> void:
	var s: EncounterSession = _new()
	_to_checkpoint(s, SHAKEN)
	assert_eq(s.get_tier(), 2)
	_action(s, "ask_owner")
	assert_eq(s.get_cooper_state(), "SETTLED")
	_zone(s, "close", SHAKEN)
	var cmds: Array[Dictionary] = _action(s, "continue")
	assert_eq(cmds, [{"type": "movement_free"}] as Array[Dictionary], "tier 2 close, even settled")
	assert_eq(s.get_cooper_state(), "SETTLED")
	assert_eq(s.get_pressure(), 0, "settled Cooper adds no pressure")
	assert_false(s.get_history().get("contact"))


func test_overwhelmed_at_tier_1_then_give_room_recovers() -> void:
	var s: EncounterSession = _new()
	_to_checkpoint(s, UNEASY)
	_action(s, "continue")
	_reenter_approach(s, UNEASY)
	_action(s, "continue")
	assert_eq(s.get_pressure(), 2)
	_reenter_approach(s, UNEASY)
	var cmds: Array[Dictionary] = _action(s, "continue", true)
	assert_eq(_types(cmds), ["overwhelmed", "show_menu"] as Array[String])
	assert_eq(cmds[1], {"type": "show_menu", "phase": "RECOVERY",
			"actions": ["give_room", "ask_owner", "end"]})
	assert_eq(s.get_state(), S.CONTEXT_DECISION)
	assert_true(s.is_recovering())
	assert_eq(s.get_pressure(), 3)
	assert_true(s.get_history().get("limit_reached"))
	var rec: Array[Dictionary] = _action(s, "give_room")
	assert_eq(rec, [{"type": "give_room"}, {"type": "movement_free"}] as Array[Dictionary])
	assert_eq(s.get_state(), S.GREETING)
	assert_false(s.is_recovering())
	assert_eq(s.get_pressure(), 0)
	assert_eq(s.get_history().get("recovered"), true)
	assert_eq(s.get_history().get("acted_before_limit"), false, "after the limit, so not an intervention")
	var cmds_end: Array[Dictionary] = _action_after_menu(s, "end")
	_check_result(s, cmds_end, "OVERWHELMED",
			["stepped_back", "ended_early", "pushed_past_discomfort", "recovered"],
			"overwhelmed, recovered, end")
	assert_true(_resolve_cmd(cmds_end).get("recovered"))
	assert_eq(s.get_consequences(), _database().get_tuning("consequences")["OVERWHELMED_RECOVERED"])


func test_overwhelmed_at_tier_2_then_end_from_recovery() -> void:
	var s: EncounterSession = _new()
	_to_checkpoint(s, SHAKEN)
	assert_eq(_types(_action(s, "continue")), ["movement_free"] as Array[String])
	assert_eq(s.get_pressure(), 1)
	_zone(s, "close", SHAKEN)
	var cmds: Array[Dictionary] = _action(s, "continue", false)
	assert_eq(_types(cmds), ["overwhelmed", "show_menu"] as Array[String])
	assert_eq(cmds[1].get("actions"), ["ask_owner", "end"] as Array[String], "no room behind Emma")
	assert_eq(s.get_pressure(), 2, "the tier 2 limit is 2")
	var end: Array[Dictionary] = _action(s, "end")
	_check_result(s, end, "OVERWHELMED", ["ended_early", "pushed_past_discomfort", "recovered"],
			"overwhelmed, end from recovery")
	assert_eq(s.get_consequences(), _database().get_tuning("consequences")["OVERWHELMED_RECOVERED"])


func test_recovery_ask_owner() -> void:
	var s: EncounterSession = _new()
	_to_checkpoint(s, SHAKEN)
	_action(s, "continue")
	_zone(s, "close", SHAKEN)
	_action(s, "continue")
	assert_true(s.is_recovering())
	assert_eq(s.get_cooper_state(), "PULLING")
	var cmds: Array[Dictionary] = _action(s, "ask_owner")
	assert_eq(cmds, [{"type": "ask_owner"}, {"type": "movement_free"}] as Array[Dictionary])
	assert_eq(s.get_cooper_state(), "SETTLED")
	assert_eq(s.get_pressure(), 0)
	assert_eq(s.get_history().get("recovered"), true)
	assert_false(s.is_recovering())
	assert_eq(s.get_state(), S.GREETING)


func test_overwhelmed_then_walk_away_is_not_recovered() -> void:
	var s: EncounterSession = _new()
	_to_checkpoint(s, SHAKEN)
	_action(s, "continue")
	_zone(s, "close", SHAKEN)
	_action(s, "continue")
	var cmds: Array[Dictionary] = s.handle({"type": "walked_away"})
	_check_result(s, cmds, "OVERWHELMED", ["pushed_past_discomfort", "walked_away"],
			"overwhelmed, walked away")
	assert_false(_resolve_cmd(cmds).get("recovered"))
	assert_eq(s.get_consequences(), _database().get_tuning("consequences")["OVERWHELMED"])


func test_recovery_menu_has_no_continue() -> void:
	var s: EncounterSession = _new()
	_to_checkpoint(s, SHAKEN)
	_action(s, "continue")
	_zone(s, "close", SHAKEN)
	_action(s, "continue")
	assert_eq(_action(s, "continue"), [] as Array[Dictionary])
	assert_true(s.is_recovering(), "still recovering after the illegal id")


# --- Walking away ---

func test_walked_away_from_calm_greeting() -> void:
	var s: EncounterSession = _new()
	_to_greeting(s)
	var cmds: Array[Dictionary] = s.handle({"type": "walked_away"})
	_check_result(s, cmds, "CALM_OBSERVATION", ["approached_gradually", "walked_away"],
			"walked away from a calm greeting")


func test_walked_away_while_observing() -> void:
	var s: EncounterSession = _new()
	_to_observing(s)
	var cmds: Array[Dictionary] = s.handle({"type": "walked_away"})
	_check_result(s, cmds, "CALM_OBSERVATION", ["watched_from_distance", "walked_away"],
			"walked away while observing")


func test_walked_away_during_setup() -> void:
	var s: EncounterSession = _new()
	_decide(s, "greet")
	var cmds: Array[Dictionary] = s.handle({"type": "walked_away"})
	_check_result(s, cmds, "CALM_OBSERVATION", ["walked_away"], "walked away during setup")


# --- OBSERVING ---

func test_observing_reacts_without_a_pause() -> void:
	var s: EncounterSession = _new("playful")
	_to_observing(s)
	var far: Array[Dictionary] = _zone(s, "observation", UNEASY)
	assert_eq(far, [{"type": "react", "zone": "observation", "tier": -1, "cooper_state": "CALM",
			"reaction": {"emote": "", "move": "none"}}] as Array[Dictionary])
	var near: Array[Dictionary] = _zone(s, "approach", UNEASY)
	assert_eq(_types(near), ["react"] as Array[String])
	assert_eq(near[0].get("tier"), 1)
	assert_eq(near[0].get("cooper_state"), "EXCITED")
	assert_eq(near[0].get("reaction"), EncounterRules.puppy_reaction(1, "playful",
			_database().get_puppy_tiers()))
	assert_eq(s.get_state(), S.OBSERVING, "no pause")
	assert_false(s.get_history().get("unease_shown"), "unease is a GREETING fact")
	var close: Array[Dictionary] = _zone(s, "close", UNEASY)
	assert_eq(_types(close), ["react"] as Array[String])
	assert_eq(s.get_state(), S.OBSERVING)


func test_watching_with_a_stressed_puppy_still_ends_calm() -> void:
	var s: EncounterSession = _new()
	_to_observing(s)
	_zone(s, "approach", SHAKEN)
	_send(s, {"type": "menu_requested", "has_room_behind": true})
	var cmds: Array[Dictionary] = _action(s, "end")
	_check_result(s, cmds, "CALM_OBSERVATION", ["watched_from_distance", "ended_early"],
			"watching with a stressed puppy")


func test_say_hi_after_watching() -> void:
	var s: EncounterSession = _new()
	_to_observing(s)
	_zone(s, "observation")
	_send(s, {"type": "menu_requested", "has_room_behind": true})
	assert_eq(_types(_action(s, "say_hi")), ["movement_free"] as Array[String])
	assert_eq(s.get_state(), S.GREETING)
	assert_eq(s.get_history().get("decision"), "watch", "the decision is not changed")
	assert_eq(s.get_last_zone(), "", "the zone starts fresh in GREETING")
	var cp: Array[Dictionary] = _zone(s, "approach", UNEASY)
	assert_eq(_types(cp), ["checkpoint"] as Array[String])
	var end: Array[Dictionary] = _action(s, "end")
	_check_result(s, end, "SUCCESSFUL_INTERVENTION",
			["watched_from_distance", "noticed_discomfort", "ended_early"], "watch, say hi, end")


func test_say_hi_while_standing_in_the_approach_zone_opens_a_checkpoint() -> void:
	var s: EncounterSession = _new()
	_to_observing(s)
	_zone(s, "approach", CALM)
	_send(s, {"type": "menu_requested", "has_room_behind": true})
	_action(s, "say_hi")
	assert_eq(_types(_zone(s, "approach", CALM)), ["checkpoint"] as Array[String],
			"the same zone is a fresh entry in GREETING")


# --- Zones ---

func test_zone_fires_once_per_entry_in_observing() -> void:
	var s: EncounterSession = _new()
	_to_observing(s)
	assert_eq(_types(_zone(s, "observation")), ["react"] as Array[String])
	assert_eq(_zone(s, "observation"), [] as Array[Dictionary], "same zone, no event")
	assert_eq(_types(_zone(s, "approach")), ["react"] as Array[String])
	assert_eq(_zone(s, "approach"), [] as Array[Dictionary])
	assert_eq(_types(_zone(s, "observation")), ["react"] as Array[String], "leaving")
	assert_eq(_types(_zone(s, "approach")), ["react"] as Array[String], "re-entering fires again")
	assert_eq(s.get_last_zone(), "approach")


func test_zone_fires_once_per_entry_in_greeting() -> void:
	var s: EncounterSession = _new()
	_to_greeting(s)
	assert_eq(_zone(s, "observation"), [{"type": "zone_changed", "zone": "observation"}] as Array[Dictionary])
	assert_eq(s.get_state(), S.GREETING, "observation pauses nothing")
	assert_eq(_types(_zone(s, "approach")), ["checkpoint"] as Array[String])
	_action(s, "continue")
	assert_eq(_zone(s, "approach"), [] as Array[Dictionary], "still the approach zone")
	assert_eq(_types(_zone(s, "observation")), ["zone_changed"] as Array[String])
	assert_eq(_types(_zone(s, "approach")), ["checkpoint"] as Array[String], "re-entry: a new checkpoint")
	assert_eq(s.get_state(), S.CONTEXT_DECISION)


func test_zone_is_ignored_in_a_checkpoint() -> void:
	var s: EncounterSession = _new()
	_to_checkpoint(s, CALM)
	assert_eq(_zone(s, "close"), [] as Array[Dictionary])
	assert_eq(s.get_last_zone(), "approach", "an ignored zone does not update last_zone")
	assert_eq(s.get_state(), S.CONTEXT_DECISION)


func test_entering_close_first_still_opens_a_checkpoint_and_reads_the_tier() -> void:
	var s: EncounterSession = _new()
	_to_greeting(s)
	var cp: Array[Dictionary] = _zone(s, "close", UNEASY)
	assert_eq(_types(cp), ["checkpoint"] as Array[String])
	assert_eq(cp[0].get("tier"), 1)
	assert_eq(s.get_cooper_state(), "EXCITED")


func test_tier_is_read_once() -> void:
	var s: EncounterSession = _new()
	_to_checkpoint(s, UNEASY)
	assert_eq(s.get_tier(), 1)
	_action(s, "give_room")
	_zone(s, "observation", CALM)
	var cp: Array[Dictionary] = _zone(s, "approach", CALM)
	assert_eq(s.get_tier(), 1, "later stats do not change it")
	assert_eq(cp[0].get("tier"), 1)
	assert_eq(cp[0].get("unease_shown"), true)
	var calm_first: EncounterSession = _new()
	_to_checkpoint(calm_first, CALM)
	_action(calm_first, "continue")
	_zone(calm_first, "observation", SHAKEN)
	_zone(calm_first, "approach", SHAKEN)
	assert_eq(calm_first.get_tier(), 0)
	assert_eq(calm_first.get_history().get("unease_shown"), false)
	# the tier read in OBSERVING carries over to GREETING
	var carried: EncounterSession = _new()
	_to_observing(carried)
	_zone(carried, "approach", SHAKEN)
	_send(carried, {"type": "menu_requested"})
	_action(carried, "say_hi")
	var cp2: Array[Dictionary] = _zone(carried, "approach", CALM)
	assert_eq(cp2[0].get("tier"), 2)


func test_temperament_changes_only_the_emote() -> void:
	var tiers: Dictionary = _database().get_puppy_tiers()
	for name in ["curious", "cautious", "playful"]:
		var s: EncounterSession = _new(name)
		var cp: Array[Dictionary] = _to_checkpoint(s, CALM)
		assert_eq(cp[0].get("reaction"), EncounterRules.puppy_reaction(0, name, tiers), name)
		assert_eq(cp[0].get("actions"), ["continue", "give_room", "ask_owner", "end"] as Array[String], name)


# --- Menus come from EncounterRules.menu ---

func test_menus_match_encounter_rules() -> void:
	var s: EncounterSession = _new()
	_to_checkpoint(s, CALM)
	var expected_cp: Array[String] = EncounterRules.menu({"phase": "GREETING",
			"cooper_state": "EXCITED", "has_room_behind": true, "staged": true, "checkpoint": true})
	assert_eq(s.get_menu(), expected_cp)
	_action(s, "continue")
	var space: Array[Dictionary] = _send(s, {"type": "menu_requested", "has_room_behind": false})
	var expected_space: Array[String] = EncounterRules.menu({"phase": "GREETING",
			"cooper_state": "EXCITED", "has_room_behind": false, "staged": true, "checkpoint": false})
	assert_eq(space[0].get("actions"), expected_space)
	assert_eq(expected_space, ["ask_owner", "end"] as Array[String], "no continue, no room")
	assert_eq(s.get_state(), S.CONTEXT_DECISION)
	assert_eq(_action(s, "continue"), [] as Array[Dictionary], "continue is not in the Space menu")
	assert_eq(_action(s, "give_room"), [] as Array[Dictionary], "no room behind Emma")
	assert_eq(s.get_state(), S.CONTEXT_DECISION, "illegal ids change nothing")
	assert_eq(_types(_action(s, "ask_owner")), ["ask_owner", "movement_free"] as Array[String])


func test_space_menu_in_greeting_before_any_zone() -> void:
	var s: EncounterSession = _new()
	_to_greeting(s)
	var cmds: Array[Dictionary] = _send(s, {"type": "menu_requested", "has_room_behind": true})
	assert_eq(cmds, [{"type": "show_menu", "phase": "GREETING",
			"actions": ["give_room", "end"]}] as Array[Dictionary], "Cooper is calm: no ask_owner")
	assert_eq(s.get_state(), S.CONTEXT_DECISION)
	# a repeated Space while the menu is open does nothing
	assert_eq(_send(s, {"type": "menu_requested"}), [] as Array[Dictionary])
	# give_room from a calm Cooper does not move his state
	_action(s, "give_room")
	assert_eq(s.get_cooper_state(), "CALM")
	assert_eq(s.get_state(), S.GREETING)


func test_no_stage_offers_exactly_watch_here_and_goodbye() -> void:
	var s: EncounterSession = _new()
	_decide(s, "greet")
	var cmds: Array[Dictionary] = _send(s, {"type": "no_stage"})
	assert_eq(cmds[0].get("actions"), ["watch_here", "goodbye"] as Array[String])
	assert_eq(cmds[0].get("actions"), EncounterRules.menu({"phase": "NO_STAGE"}))
	assert_false("continue" in cmds[0].get("actions"))
	assert_eq(_action(s, "continue"), [] as Array[Dictionary])
	assert_eq(_action(s, "end"), [] as Array[Dictionary])
	assert_eq(_action(s, "say_hi"), [] as Array[Dictionary])
	assert_eq(_zone(s, "close"), [] as Array[Dictionary], "no zones in SETUP")
	assert_eq(s.get_state(), S.SETUP)
	assert_eq(s.get_history().get("staged"), false)
	assert_false(s.get_history().get("contact"))


# --- Resolution is once only ---

func test_second_resolution_is_ignored() -> void:
	var s: EncounterSession = _new()
	_to_checkpoint(s, UNEASY)
	var first: Array[Dictionary] = _action(s, "end")
	_check_result(s, first, "SUCCESSFUL_INTERVENTION",
			["approached_gradually", "noticed_discomfort", "ended_early"], "first end")
	var history: Dictionary = s.get_history()
	assert_eq(_action(s, "end"), [] as Array[Dictionary], "end again")
	assert_eq(s.handle({"type": "walked_away"}), [] as Array[Dictionary], "walked_away after end")
	assert_eq(s.handle({"type": "decision", "choice": "decline"}), [] as Array[Dictionary])
	assert_eq(_action(s, "goodbye"), [] as Array[Dictionary])
	assert_eq(s.get_outcome(), "SUCCESSFUL_INTERVENTION", "the outcome is unchanged")
	assert_eq(s.get_history(), history, "the history is unchanged")
	assert_eq(s.get_state(), S.RESOLUTION)
	# the same after COMPLETE
	s.handle({"type": "completed"})
	assert_eq(s.get_state(), S.COMPLETE)
	assert_eq(_action(s, "end"), [] as Array[Dictionary])
	assert_eq(s.handle({"type": "walked_away"}), [] as Array[Dictionary])
	assert_eq(s.get_outcome(), "SUCCESSFUL_INTERVENTION")


func test_decline_twice() -> void:
	var s: EncounterSession = _new()
	s.handle({"type": "talk_started"})
	assert_eq(_types(s.handle({"type": "decision", "choice": "decline"})), ["resolve"] as Array[String])
	assert_eq(s.handle({"type": "decision", "choice": "decline"}), [] as Array[Dictionary])
	assert_eq(s.get_outcome(), "DECLINED")


func test_resolve_command_matches_the_getters() -> void:
	var s: EncounterSession = _new()
	_to_checkpoint(s, SHAKEN)
	_action(s, "continue")
	_zone(s, "close", SHAKEN)
	_action(s, "continue")
	var cmds: Array[Dictionary] = _action(s, "end")
	var cmd: Dictionary = _resolve_cmd(cmds)
	assert_eq(cmd.get("history"), s.get_history())
	assert_eq(cmd.get("tags"), s.get_tags())
	assert_eq(cmd.get("outcome"), s.get_outcome())
	# the command carries copies
	(cmd.get("history") as Dictionary)["ended"] = false
	assert_eq(s.get_history().get("ended"), true)


# --- Cancel ---

func test_cancel_resolves_nothing_in_every_state() -> void:
	for state in [S.AVAILABLE, S.CONVERSATION, S.SETUP, S.OBSERVING, S.GREETING, S.CONTEXT_DECISION]:
		var s: EncounterSession = _in_state(state)
		var cmds: Array[Dictionary] = s.handle({"type": "cancel"})
		var label: String = S.state_name(state)
		assert_eq(cmds, [{"type": "teardown", "reason": "cancelled"}] as Array[Dictionary], label)
		assert_eq(s.get_state(), S.COMPLETE, label)
		assert_false(s.is_resolved(), label + ": not resolved")
		assert_eq(s.get_outcome(), "", label + ": no outcome")
		assert_eq(s.get_tags(), [] as Array[String], label + ": no tags")
		assert_eq(s.get_consequences(), {}, label + ": no consequences")
		assert_eq(_action(s, "end"), [] as Array[Dictionary], label + ": nothing resolves afterwards")
		assert_eq(s.handle({"type": "walked_away"}), [] as Array[Dictionary], label)
		assert_false(s.is_resolved(), label + ": still not resolved")


func test_cancel_after_resolution_is_ignored() -> void:
	var s: EncounterSession = _in_state(S.RESOLUTION)
	assert_eq(s.handle({"type": "cancel"}), [] as Array[Dictionary])
	assert_eq(s.get_state(), S.RESOLUTION)
	assert_true(s.is_resolved())


# --- Illegal events in every state ---

## A session driven into the given state.
func _in_state(state: int) -> EncounterSession:
	var s: EncounterSession = _new()
	match state:
		S.CONVERSATION:
			s.handle({"type": "talk_started"})
		S.SETUP:
			_decide(s, "greet")
		S.OBSERVING:
			_to_observing(s)
		S.GREETING:
			_to_greeting(s)
		S.CONTEXT_DECISION:
			_to_checkpoint(s, UNEASY)
		S.RESOLUTION:
			_decide(s, "decline")
		S.COMPLETE:
			_decide(s, "decline")
			s.handle({"type": "completed"})
	assert_eq(s.get_state(), state, "driven into " + S.state_name(state))
	return s


## One sample of each event type, each carrying valid fields (so only the state makes it illegal).
func _sample_events() -> Array[Dictionary]:
	return [
		{"type": "observed"},
		{"type": "talk_started"},
		{"type": "asked", "which": "experience"},
		{"type": "decision", "choice": "decline"},
		{"type": "decision", "choice": "watch"},
		{"type": "decision", "choice": "greet"},
		{"type": "staged"},
		{"type": "no_stage"},
		{"type": "zone", "zone": "approach", "stats": CALM, "has_room_behind": true},
		{"type": "zone", "zone": "close", "stats": CALM, "has_room_behind": true},
		{"type": "menu_requested", "has_room_behind": true},
		{"type": "action", "id": "continue", "has_room_behind": true},
		{"type": "action", "id": "give_room", "has_room_behind": true},
		{"type": "action", "id": "ask_owner", "has_room_behind": true},
		{"type": "action", "id": "end", "has_room_behind": true},
		{"type": "action", "id": "keep_watching", "has_room_behind": true},
		{"type": "action", "id": "say_hi", "has_room_behind": true},
		{"type": "action", "id": "watch_here", "has_room_behind": true},
		{"type": "action", "id": "goodbye", "has_room_behind": true},
		{"type": "action", "id": "bogus", "has_room_behind": true},
		{"type": "walked_away"},
		{"type": "completed"},
		{"type": "cancel"},
		{"type": "bogus"},
		{},
	]


## Events that are legal in a state (so the table skips them). Where legality also depends on the
## open menu, the entry lists the (type, id) pairs. "observed" is legal (a no-op) in AVAILABLE and
## CONVERSATION; "action" is skipped where a menu is open.
func _is_legal(state: int, event: Dictionary) -> bool:
	var type: String = str(event.get("type", ""))
	match state:
		S.AVAILABLE:
			return type == "observed" or type == "talk_started" or type == "cancel"
		S.CONVERSATION:
			return type == "observed" or type == "asked" or type == "decision" \
					or type == "cancel"
		S.SETUP:
			return type == "staged" or type == "no_stage" or type == "walked_away" \
					or type == "cancel"
		S.OBSERVING:
			return type == "zone" or type == "menu_requested" or type == "walked_away" \
					or type == "cancel"
		S.GREETING:
			return type == "zone" or type == "menu_requested" or type == "walked_away" \
					or type == "cancel"
		S.CONTEXT_DECISION:
			if type == "action":
				return _menu_has(event)
			return type == "walked_away" or type == "cancel"
		S.RESOLUTION:
			return type == "completed"
	return false


func _menu_has(event: Dictionary) -> bool:
	return event.get("id") in ["continue", "give_room", "ask_owner", "end"]


func test_illegal_events_are_ignored_in_every_state() -> void:
	var checked: int = 0
	for state in [S.AVAILABLE, S.CONVERSATION, S.SETUP, S.OBSERVING, S.GREETING,
			S.CONTEXT_DECISION, S.RESOLUTION, S.COMPLETE]:
		for event: Dictionary in _sample_events():
			if _is_legal(state, event):
				continue
			var s: EncounterSession = _in_state(state)
			var history: Dictionary = s.get_history()
			var pressure: int = s.get_pressure()
			var cooper: String = s.get_cooper_state()
			var zone: String = s.get_last_zone()
			var menu: Array[String] = s.get_menu()
			var label: String = "%s ignores %s" % [S.state_name(state), event]
			assert_eq(s.handle(event), [] as Array[Dictionary], label)
			assert_eq(s.get_state(), state, label + ": state")
			assert_eq(s.get_history(), history, label + ": history")
			assert_eq(s.get_pressure(), pressure, label + ": pressure")
			assert_eq(s.get_cooper_state(), cooper, label + ": cooper")
			assert_eq(s.get_last_zone(), zone, label + ": last zone")
			assert_eq(s.get_menu(), menu, label + ": menu")
			checked += 1
	assert_true(checked > 150, "the table covered %d cases" % checked)


func test_events_with_bad_fields_are_ignored() -> void:
	var s: EncounterSession = _in_state(S.CONVERSATION)
	assert_eq(s.handle({"type": "decision"}), [] as Array[Dictionary], "no choice")
	assert_eq(s.handle({"type": "decision", "choice": "shout"}), [] as Array[Dictionary])
	assert_eq(s.handle({"type": 5}), [] as Array[Dictionary], "type is not a string")
	assert_eq(s.get_state(), S.CONVERSATION)
	var o: EncounterSession = _in_state(S.OBSERVING)
	assert_eq(o.handle({"type": "zone"}), [] as Array[Dictionary], "no zone")
	assert_eq(o.handle({"type": "zone", "zone": "far away"}), [] as Array[Dictionary])
	assert_eq(o.get_last_zone(), "")
	assert_eq(o.handle({"type": "action"}), [] as Array[Dictionary], "no id")
	# a zone event without stats reads the tier as neutral
	var cmds: Array[Dictionary] = o.handle({"type": "zone", "zone": "approach"})
	assert_eq(cmds[0].get("tier"), 0)


func test_legal_pairs_in_the_table_are_not_vacuous() -> void:
	# The events the table skips for each state really do something (or at least are accepted).
	assert_eq(_types(_in_state(S.AVAILABLE).handle({"type": "talk_started"})), ["run_talk"] as Array[String])
	assert_eq(_types(_in_state(S.CONVERSATION).handle({"type": "decision", "choice": "decline"})),
			["resolve"] as Array[String])
	assert_eq(_types(_in_state(S.SETUP).handle({"type": "staged"})), ["movement_free"] as Array[String])
	assert_eq(_types(_in_state(S.OBSERVING).handle({"type": "menu_requested"})), ["show_menu"] as Array[String])
	assert_eq(_types(_in_state(S.GREETING).handle({"type": "menu_requested"})), ["show_menu"] as Array[String])
	assert_eq(_types(_in_state(S.CONTEXT_DECISION).handle(
			{"type": "action", "id": "give_room", "has_room_behind": true})),
			["give_room", "movement_free"] as Array[String])
	assert_eq(_in_state(S.RESOLUTION).handle({"type": "completed"}), [] as Array[Dictionary])

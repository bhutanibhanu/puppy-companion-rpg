## encounter-emma-cooper T15: completion (design §6.4, S2/S9) with the REAL controllers through the
## shared fixture (tests/encounter/encounter_fixture.gd). The controller records the outcome, writes
## the tags flag, applies the stat table and only then emits `completed`, once, in one synchronous
## block. These tests drive `_complete` with synthetic `resolve` commands built from real tags
## (EncounterRules.derive_tags), and the DECLINED path through the real conversation. The expected
## stat table is written out here on purpose (not read from the data file). The autoload GameState
## is restored by EncounterFixture.dispose. No word filters. Every await has a frame or time budget.
extends "res://tests/test_case.gd"

const EncounterController := preload("res://scripts/encounter/encounter_controller.gd")
const EncounterRules := preload("res://scripts/encounter/encounter_rules.gd")
const EncounterDB := preload("res://scripts/encounter/encounter_db.gd")
const EncounterFixture := preload("res://tests/encounter/encounter_fixture.gd")
const GameStateScript := preload("res://scripts/core/game_state.gd")

const ID: String = "emma_cooper"
const FLAG: String = "encounter.emma_cooper.tags"
const DECLINE: String = "No thanks, let's give them space"
const NORMAL_LINE: String = "Oh, hello there! Cooper and I are just out for a walk."
const STATS: Array[String] = ["bond", "confidence", "social_comfort", "energy", "stress"]

## The outcome table of design §6.4 (provisional numbers).
const TABLE: Dictionary = {
	"POSITIVE_GREETING": {"confidence": 4, "social_comfort": 5, "bond": 1, "energy": -4},
	"CALM_OBSERVATION": {"confidence": 2, "social_comfort": 1, "stress": -2},
	"SUCCESSFUL_INTERVENTION": {"bond": 4, "stress": -3, "confidence": 1},
	"OVERWHELMED": {"stress": 8, "confidence": -3, "social_comfort": -3},
	"OVERWHELMED_RECOVERED": {"stress": 3, "confidence": -1, "social_comfort": -1, "bond": 1},
	"DECLINED": {},
}

## The session history that decides each outcome and its tags.
const HISTORIES: Dictionary = {
	"POSITIVE_GREETING": {"decision": "greet", "staged": true, "contact": true},
	"CALM_OBSERVATION": {"decision": "watch", "watch_only": true},
	"SUCCESSFUL_INTERVENTION": {"decision": "greet", "staged": true, "unease_shown": true,
			"acted_before_limit": true, "gave_room": true},
	"OVERWHELMED": {"decision": "greet", "staged": true, "limit_reached": true},
	"OVERWHELMED_RECOVERED": {"decision": "greet", "staged": true, "limit_reached": true,
			"recovered": true},
	"DECLINED": {"decision": "decline"},
}


func _controller(f: Dictionary, extra: Dictionary = {}) -> EncounterController:
	var c: EncounterController = EncounterController.new()
	c.name = "TestCompletionController"
	(Engine.get_main_loop() as SceneTree).root.add_child(c)
	var args: Dictionary = {
		"world": f["world"], "emma": f["emma"], "cooper": f["cooper"], "puppy": f["puppy"],
		"player": f["player"], "router": f["router"], "ui": f["ui"],
	}
	args.merge(extra, true)
	assert_true(c.setup(args), "the controller set up")
	return c


func _end(f: Dictionary, c: Variant) -> void:
	if is_instance_valid(c):
		(c as Node).free()
	await EncounterFixture.dispose(f)


## The resolve command the session would return for `key` of HISTORIES, with real derived tags.
func _cmd(key: String) -> Dictionary:
	var history: Dictionary = HISTORIES[key].duplicate(true)
	var outcome: String = EncounterRules.decide_outcome(history)
	var recovered: bool = history.get("recovered", false) == true and history.get("limit_reached", false) == true
	return {
		"type": "resolve", "outcome": outcome,
		"tags": EncounterRules.derive_tags(history, EncounterDB.load_default().get_tags()),
		"recovered": recovered, "history": history,
	}


func _stats() -> Dictionary:
	var out: Dictionary = {}
	for stat: String in STATS:
		out[stat] = GameState.puppy.get_stat(stat)
	return out


## before + table delta, clamped to the stat's bounds.
func _expected(before: Dictionary, table_key: String) -> Dictionary:
	var out: Dictionary = {}
	var deltas: Dictionary = TABLE[table_key]
	for stat: String in STATS:
		out[stat] = clampf(float(before[stat]) + float(deltas.get(stat, 0)),
				GameState.puppy.get_min(stat), GameState.puppy.get_max(stat))
	return out


## Collects the controller's `completed` emissions; the handler snapshots the state AT emission.
func _watch(c: EncounterController) -> Array[Dictionary]:
	var seen: Array[Dictionary] = []
	c.completed.connect(func(id: String, outcome: String, tags: PackedStringArray) -> void:
		seen.append({
			"id": id, "outcome": outcome, "tags": tags,
			"recorded": GameState.is_encounter_completed(id),
			"record_outcome": GameState.get_encounter(id).get("outcome", ""),
			"flag": GameState.get_flag(FLAG),
			"stats": _stats(),
		}))
	return seen


## Starts _complete (a coroutine, not awaited) and dismisses the closing dialogue until the
## controller is torn down.
func _run(f: Dictionary, c: EncounterController, cmd: Dictionary) -> void:
	c._complete(cmd)
	await EncounterFixture.drive_ui(self, f["ui"], [], func() -> bool: return c.is_torn_down())
	assert_true(c.is_torn_down(), "the encounter ended")


func _assert_no_lock() -> void:
	assert_false(GameState.get_input_lock_reasons().has("encounter"), "no encounter lock")
	assert_eq(GameState.get_input_lock_reasons(), PackedStringArray(), "no lock at all")


# --- Each outcome ----------------------------------------------------------------------------------

func test_every_outcome_records_tags_stats_and_emits_once_after_all_three() -> void:
	for key: String in HISTORIES:
		var f: Dictionary = await EncounterFixture.build(self)
		assert_true(f["ok"], key + ": fixture built")
		var c: EncounterController = _controller(f)
		var seen: Array[Dictionary] = _watch(c)
		var cmd: Dictionary = _cmd(key)
		var outcome: String = cmd["outcome"]
		var expected_outcome: String = "OVERWHELMED" if key.begins_with("OVERWHELMED") else key
		assert_eq(outcome, expected_outcome, key + ": the synthetic history decides the outcome")
		var before: Dictionary = _stats()
		var expected: Dictionary = _expected(before, key)
		assert_false(GameState.is_encounter_completed(ID), key + ": not completed before")
		await _run(f, c, cmd)
		assert_true(GameState.is_encounter_completed(ID), key + ": recorded")
		assert_eq(GameState.get_encounter(ID)["outcome"], outcome, key + ": the recorded outcome")
		var flag: Variant = GameState.get_flag(FLAG)
		assert_true(flag is Array, key + ": the flag is an Array")
		if flag is Array:
			for item: Variant in flag:
				assert_true(item is String, key + ": each tag is a String")
		assert_eq(flag, Array(cmd["tags"]), key + ": the flag holds the tags in vocabulary order")
		assert_false((cmd["tags"] as Array).is_empty(), key + ": the tags are not empty")
		assert_eq(_stats(), expected, key + ": the stats changed by exactly the table (clamped)")
		assert_eq(c.get_teardown_reason(), "completed", key + ": torn down as completed")
		# The signal: once, same outcome and tags, and the state was complete inside the handler.
		assert_eq(seen.size(), 1, key + ": `completed` emitted exactly once")
		if seen.size() == 1:
			var s: Dictionary = seen[0]
			assert_eq(s["id"], ID, key + ": the signal's id")
			assert_eq(s["outcome"], outcome, key + ": the signal's outcome")
			assert_eq(Array(s["tags"]), Array(cmd["tags"]), key + ": the signal's tags")
			assert_true(s["recorded"], key + ": the record was present inside the handler")
			assert_eq(s["record_outcome"], outcome, key + ": the record's outcome inside the handler")
			assert_eq(s["flag"], Array(cmd["tags"]), key + ": the flag was present inside the handler")
			assert_eq(s["stats"], expected, key + ": the stats were applied inside the handler")
		_assert_no_lock()
		await _end(f, c)


func test_overwhelmed_recovered_and_not_recovered_use_different_rows() -> void:
	var results: Dictionary = {}
	for key: String in ["OVERWHELMED", "OVERWHELMED_RECOVERED"]:
		var f: Dictionary = await EncounterFixture.build(self)
		var c: EncounterController = _controller(f)
		var before: Dictionary = _stats()
		var cmd: Dictionary = _cmd(key)
		assert_eq(cmd["recovered"], key == "OVERWHELMED_RECOVERED", key + ": the recovered flag")
		await _run(f, c, cmd)
		var after: Dictionary = _stats()
		results[key] = {}
		for stat: String in STATS:
			results[key][stat] = after[stat] - before[stat]
		assert_eq(GameState.get_encounter(ID)["outcome"], "OVERWHELMED", key + ": still OVERWHELMED")
		await _end(f, c)
	assert_true(results["OVERWHELMED"]["stress"] > results["OVERWHELMED_RECOVERED"]["stress"],
			"recovering softens the stress rise")
	assert_true(results["OVERWHELMED_RECOVERED"]["bond"] > results["OVERWHELMED"]["bond"],
			"recovering adds the bond point")


func test_the_closing_line_plays_after_the_signal_and_the_state_is_whole_meanwhile() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var ui: Node = f["ui"]
	var c: EncounterController = _controller(f)
	var seen: Array[Dictionary] = _watch(c)
	c._complete(_cmd("CALM_OBSERVATION"))
	assert_eq(seen.size(), 1, "emitted before the closing line even finishes")
	assert_true(ui.is_dialogue_open(), "Emma's closing line is on screen")
	assert_false(c.is_torn_down(), "not torn down until the closing line ends")
	assert_true(GameState.is_encounter_completed(ID), "already recorded while the closing line plays")
	await _run_ui_until_torn_down(f, c)
	assert_eq(seen.size(), 1, "still once")
	await _end(f, c)


func _run_ui_until_torn_down(f: Dictionary, c: EncounterController) -> void:
	await EncounterFixture.drive_ui(self, f["ui"], [], func() -> bool: return c.is_torn_down())
	assert_true(c.is_torn_down(), "ended")


func test_teardown_during_the_closing_line_stops_quietly_and_changes_nothing_more() -> void:
	for reason: String in ["scene_changed", "world_detached", "cancelled", "controller_freed"]:
		var f: Dictionary = await EncounterFixture.build(self)
		var ui: Node = f["ui"]
		var c: EncounterController = _controller(f)
		var seen: Array[Dictionary] = _watch(c)
		var expected: Dictionary = _expected(_stats(), "POSITIVE_GREETING")
		c._complete(_cmd("POSITIVE_GREETING"))
		assert_true(ui.is_dialogue_open(), reason + ": the closing line is playing")
		var tags: Array = Array(_cmd("POSITIVE_GREETING")["tags"])
		c.teardown(reason)
		var snapshot: Dictionary = GameState.to_dict()
		if ui.is_dialogue_open():
			await EncounterFixture.drive_ui(self, ui, [], func() -> bool: return not ui.is_dialogue_open())
		await EncounterFixture.wait_frames(self, 3)
		assert_eq(GameState.to_dict(), snapshot, reason + ": nothing changed after the teardown")
		assert_true(GameState.is_encounter_completed(ID), reason + ": the record stays")
		assert_eq(GameState.get_flag(FLAG), tags, reason + ": the flag stays")
		assert_eq(_stats(), expected, reason + ": stats applied exactly once")
		assert_eq(seen.size(), 1, reason + ": one signal in all")
		assert_eq(c.get_teardown_reason(), reason, reason + ": the first reason stays")
		_assert_no_lock()
		await _end(f, c)


# --- Once only ---------------------------------------------------------------------------------------

func test_a_second_complete_changes_nothing_and_emits_nothing() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var c: EncounterController = _controller(f)
	var seen: Array[Dictionary] = _watch(c)
	await _run(f, c, _cmd("POSITIVE_GREETING"))
	assert_eq(seen.size(), 1, "one signal")
	var snapshot: Dictionary = GameState.to_dict()
	# The same controller (torn down) and a different outcome.
	await c._complete(_cmd("OVERWHELMED"))
	assert_eq(GameState.to_dict(), snapshot, "the whole state is identical after a second call")
	assert_eq(seen.size(), 1, "no second signal")
	# A second controller on the same game: it resolves into an already completed encounter.
	var c2: EncounterController = _controller(f)
	var seen2: Array[Dictionary] = _watch(c2)
	c2._complete(_cmd("OVERWHELMED"))  # no closing line is shown: nothing to wait for
	assert_false(f["ui"].is_dialogue_open(), "no closing line for a repeat")
	assert_true(c2.is_torn_down(), "the repeat ends at once")
	assert_eq(c2.get_teardown_reason(), "completed")
	assert_eq(GameState.to_dict(), snapshot, "a second controller leaves the whole state identical")
	assert_eq(seen2.size(), 0, "and emits no signal")
	assert_eq(seen.size(), 1, "the first controller's count is unchanged")
	assert_eq(GameState.get_encounter(ID)["outcome"], "POSITIVE_GREETING", "the first outcome stands")
	_assert_no_lock()
	if is_instance_valid(c2):
		c2.free()
	await _end(f, c)


func test_a_repeat_through_the_conversation_is_ignored_cleanly() -> void:
	# Completed already (as when a saved game loads): a new controller's E talk may still run its
	# conversation, but nothing is written twice.
	var f: Dictionary = await EncounterFixture.build(self)
	GameState.record_encounter(ID, "CALM_OBSERVATION")
	GameState.set_flag(FLAG, ["watched_from_distance"])
	var snapshot: Dictionary = GameState.to_dict()
	var c: EncounterController = _controller(f)
	var seen: Array[Dictionary] = _watch(c)
	EncounterFixture.press_e(f)
	await EncounterFixture.drive_ui(self, f["ui"], [DECLINE] as Array[String],
			func() -> bool: return c.is_torn_down())
	assert_true(c.is_torn_down(), "ended")
	assert_eq(GameState.to_dict(), snapshot, "nothing written the second time")
	assert_eq(seen.size(), 0, "no signal")
	_assert_no_lock()
	await _end(f, c)


func test_a_fresh_game_state_loaded_from_to_dict_reads_the_same_with_no_signal() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var c: EncounterController = _controller(f)
	var cmd: Dictionary = _cmd("SUCCESSFUL_INTERVENTION")
	await _run(f, c, cmd)
	var other: Node = GameStateScript.new()
	var emitted: Array[String] = []
	c.completed.connect(func(_id: String, _o: String, _t: PackedStringArray) -> void: emitted.append("c"))
	other.from_dict(GameState.to_dict())
	assert_true(other.is_encounter_completed(ID), "the loaded game has the completed record")
	assert_eq(other.get_encounter(ID)["outcome"], "SUCCESSFUL_INTERVENTION")
	assert_eq(other.get_flag(FLAG), Array(cmd["tags"]), "and reads the same tags")
	assert_true(other.get_flag(FLAG) is Array, "as an Array")
	assert_eq(emitted.size(), 0, "no signal was ever emitted to it")
	assert_eq(other.to_dict(), GameState.to_dict(), "an identical state")
	other.free()
	await _end(f, c)


# --- The real conversation: DECLINED -----------------------------------------------------------------

func test_declined_through_the_conversation_changes_no_stat_and_sets_the_tag() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var ui: Node = f["ui"]
	var c: EncounterController = _controller(f)
	var seen: Array[Dictionary] = _watch(c)
	var before: Dictionary = _stats()
	EncounterFixture.press_e(f)
	var left: Array[String] = await EncounterFixture.drive_ui(self, ui, [DECLINE] as Array[String],
			func() -> bool: return c.is_torn_down())
	assert_eq(left, [] as Array[String], "the decline pick was used")
	assert_eq(c.get_teardown_reason(), "completed")
	assert_eq(GameState.get_encounter(ID).get("outcome"), "DECLINED", "recorded as DECLINED")
	assert_eq(GameState.get_flag(FLAG), ["declined_politely"], "the tag declined_politely")
	assert_eq(_stats(), before, "no stat changed")
	assert_eq(seen.size(), 1, "one signal")
	if seen.size() == 1:
		assert_eq(seen[0]["outcome"], "DECLINED")
		assert_eq(Array(seen[0]["tags"]), ["declined_politely"])
		assert_eq(seen[0]["stats"], before, "no stat changed inside the handler either")
	_assert_no_lock()
	await _end(f, c)


func test_emma_talks_normally_after_completion_and_no_stat_changes() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var ui: Node = f["ui"]
	var c: EncounterController = _controller(f)
	EncounterFixture.press_e(f)
	await EncounterFixture.drive_ui(self, ui, [DECLINE] as Array[String],
			func() -> bool: return c.is_torn_down())
	assert_true(c.is_torn_down())
	assert_false(f["emma"].has_talk_override(), "the talk override is cleared")
	var snapshot: Dictionary = GameState.to_dict()
	snapshot.erase("npcs")  # npc-m3: the NpcDirector's wiring records `met` in Emma's memory when a talk ends
	EncounterFixture.press_e(f)
	assert_true(ui.is_dialogue_open(), "E opened her dialogue")
	assert_eq(ui.get_current_line().get("text"), NORMAL_LINE, "her normal line")
	await EncounterFixture.drive_ui(self, ui, [], func() -> bool: return not ui.is_dialogue_open())
	assert_false(ui.is_dialogue_open(), "the normal talk closed")
	var after: Dictionary = GameState.to_dict()
	after.erase("npcs")
	assert_eq(after, snapshot, "the repeat talk changed nothing but her memory (no stat, flag or encounter)")
	assert_false(f["emma"].is_controlled(), "Emma is free")
	_assert_no_lock()
	await _end(f, c)


# --- Nothing before resolution -----------------------------------------------------------------------

func test_nothing_is_recorded_when_torn_down_before_resolution() -> void:
	for reason: String in ["cancelled", "scene_changed", "world_freed", "controller_freed"]:
		var f: Dictionary = await EncounterFixture.build(self)
		var c: EncounterController = _controller(f)
		var seen: Array[Dictionary] = _watch(c)
		var snapshot: Dictionary = GameState.to_dict()
		var before: Dictionary = _stats()
		# Take part in a conversation first, so this is a real in-progress encounter.
		EncounterFixture.press_e(f)
		await EncounterFixture.drive_ui(self, f["ui"], [], func() -> bool: return f["ui"].is_choice_open())
		match reason:
			"cancelled":
				c.teardown("cancelled")
			"scene_changed":
				await EncounterFixture.go_to(self, f["router"], "house", "from_outside")
			"world_freed":
				f["emma"].queue_free()
				await EncounterFixture.wait_frames(self, 2)
			"controller_freed":
				c.free()
		await EncounterFixture.wait_frames(self, 3)
		if reason != "controller_freed":
			assert_true(c.is_torn_down(), reason + ": torn down")
		assert_false(GameState.is_encounter_completed(ID), reason + ": nothing recorded")
		assert_eq(GameState.get_flag(FLAG), null, reason + ": no tags flag")
		assert_eq(_stats(), before, reason + ": no stat changed")
		assert_eq(GameState.to_dict(), snapshot, reason + ": the whole state is unchanged")
		assert_eq(seen.size(), 0, reason + ": no signal")
		# (The open menu still holds the UI's own "dialogue"/"choice" locks: only ours must be gone.)
		assert_false(GameState.get_input_lock_reasons().has("encounter"), reason + ": no encounter lock")
		await _end(f, c)

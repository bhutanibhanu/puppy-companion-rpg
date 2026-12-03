## encounter-emma-cooper T20: the BRANCH MATRIX. Every spec branch is played from E on Emma to its
## outcome with scripted REAL input (the real UI facade's key actions, real player steps, the real
## staging) on the real neighborhood through the shared fixture (tests/encounter/encounter_fixture.gd)
## and the shared flow helpers (tests/encounter/encounter_flow.gd). For each branch the test asserts the
## outcome of design §6.3, the exact tag list (vocabulary order, derived from what happened), that the
## puppy's stats changed by EXACTLY the §6.4 table once (the table is written out in the flow helper on
## purpose, not read from the data file), that the record and the tags flag agree, exactly one
## `completed` signal, and no leftover lock. Then the TEMPERAMENT GRID: three temperaments x two stat
## sets, the same inputs, give the same outcome, tags and stat change (temperament changes only emotes).
##
## Acceptance line (progress.md T20) -> test:
##   decline                          -> test_branch_decline
##   watch (then end)                 -> test_branch_watch_then_end
##   greeting with no unease (End)    -> test_branch_greet_no_unease_end
##   greeting with contact            -> test_branch_greet_contact
##   give-room intervention           -> test_branch_give_room_intervention
##   ask-owner                        -> test_branch_ask_owner_intervention
##   end early with unease            -> test_branch_end_early_with_unease
##   overwhelmed + recovered          -> test_branch_overwhelmed_recovered_by_giving_room,
##                                       test_branch_overwhelmed_then_end (recovered by ending)
##   no-stage fallback                -> test_branch_no_stage_watch_here_then_end, test_branch_no_stage_goodbye
##   walked away                      -> test_branch_walked_away
##   the stats change by exactly the table once -> _check_branch (every test above)
##   temperament never changes an outcome (3 x stat grid) -> test_temperament_grid_never_changes_the_outcome
## The scene-change, rollback and per-reason cleanup acceptance lines are in test_rollback.gd and
## test_cleanup.gd. The real boot path (Main's own director) is in test_cleanup.gd.
## GameState is restored by EncounterFixture.dispose. Every await has a frame or time budget.
extends "res://tests/test_case.gd"

const EncounterController := preload("res://scripts/encounter/encounter_controller.gd")
const EncounterFixture := preload("res://tests/encounter/encounter_fixture.gd")
const Flow := preload("res://tests/encounter/encounter_flow.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

const NO_LOCKS: PackedStringArray = []

## One row per branch: the conversation pick, where the pick leaves the session ("until"), the puppy's
## stats, the script played from there, and what must come out. Tags are in the vocabulary order of
## docs/lanes/encounter.md. `recovered` selects the softened OVERWHELMED row of the stat table.
const BRANCHES: Dictionary = {
	"decline": {
		"pick": Flow.DECLINE, "until": "end", "stats": Flow.TIER_0, "play": "none",
		"outcome": "DECLINED", "tags": ["declined_politely"],
	},
	"watch_then_end": {
		"pick": Flow.WATCH, "until": "OBSERVING", "stats": Flow.TIER_0, "play": "end",
		"outcome": "CALM_OBSERVATION", "tags": ["watched_from_distance", "ended_early"],
	},
	"greet_no_unease_end": {
		"pick": Flow.GREET, "until": "GREETING", "stats": Flow.TIER_0, "play": "end",
		"outcome": "CALM_OBSERVATION", "tags": ["approached_gradually", "ended_early"],
	},
	"greet_contact": {
		"pick": Flow.GREET, "until": "GREETING", "stats": Flow.TIER_0, "play": "contact", "open": true,
		"outcome": "POSITIVE_GREETING", "tags": ["approached_gradually", "greeted"],
	},
	"give_room_intervention": {
		"pick": Flow.GREET, "until": "GREETING", "stats": Flow.TIER_1, "play": "give_room",
		"outcome": "SUCCESSFUL_INTERVENTION",
		"tags": ["approached_gradually", "noticed_discomfort", "stepped_back", "ended_early"],
	},
	"ask_owner_intervention": {
		"pick": Flow.GREET, "until": "GREETING", "stats": Flow.TIER_1, "play": "ask_owner",
		"outcome": "SUCCESSFUL_INTERVENTION",
		"tags": ["noticed_discomfort", "asked_owner", "ended_early"],
	},
	"end_early_with_unease": {
		"pick": Flow.GREET, "until": "GREETING", "stats": Flow.TIER_1, "play": "end_at_menu",
		"outcome": "SUCCESSFUL_INTERVENTION",
		"tags": ["approached_gradually", "noticed_discomfort", "ended_early"],
	},
	"overwhelmed_recovered_by_giving_room": {
		"pick": Flow.GREET, "until": "GREETING", "stats": Flow.TIER_1, "play": "overwhelmed_give_room",
		"outcome": "OVERWHELMED", "recovered": true,
		"tags": ["stepped_back", "ended_early", "pushed_past_discomfort", "recovered"],
	},
	"overwhelmed_then_end": {
		"pick": Flow.GREET, "until": "GREETING", "stats": Flow.TIER_1, "play": "overwhelmed_end",
		"outcome": "OVERWHELMED", "recovered": true,
		"tags": ["ended_early", "pushed_past_discomfort", "recovered"],
	},
	"no_stage_watch_here_then_end": {
		"pick": Flow.GREET, "until": "no_stage", "stats": Flow.TIER_0, "play": "watch_here_end",
		"outcome": "CALM_OBSERVATION", "tags": ["watched_from_distance", "ended_early"],
		"no_stage": true,
	},
	"no_stage_goodbye": {
		"pick": Flow.GREET, "until": "no_stage", "stats": Flow.TIER_0, "play": "goodbye",
		"outcome": "CALM_OBSERVATION", "tags": ["ended_early"], "no_stage": true,
	},
	"walked_away": {
		"pick": Flow.GREET, "until": "GREETING", "stats": Flow.TIER_0, "play": "walk_away",
		"outcome": "CALM_OBSERVATION", "tags": ["approached_gradually", "walked_away"],
	},
}


func _no_stage_menu(f: Dictionary) -> Callable:
	return func() -> bool:
		return f["ui"].is_choice_open() and f["ui"].get_choice_options().has(Flow.WATCH_HERE)


## Plays `play` after the pick has left the session in its `until` state. The play ends the encounter.
func _play(play: String, f: Dictionary, c: EncounterController) -> void:
	match play:
		"none":
			pass
		"end":
			await Flow.finish(self, f, c)
		"contact":
			await Flow.greet_to_contact(self, f, c)
		"give_room":
			assert_true(await Flow.walk_to_menu(self, f, c), "a checkpoint opened")
			assert_true(await Flow.pick(self, f, Flow.GIVE_ROOM), "Give them more room was offered")
			await Flow.dismiss_until_free(self, f, c)
			assert_true(await Flow.resumed(self, f, c), "movement resumed")
			assert_false(c.get_session().get_history()["limit_reached"], "still before the limit")
			await Flow.finish(self, f, c)
		"ask_owner":
			assert_true(await Flow.walk_to_menu(self, f, c), "the approach checkpoint opened")
			assert_true(await Flow.pick(self, f, Flow.CONTINUE), "Continue at the approach")
			assert_true(await Flow.resumed(self, f, c), "movement resumed")
			assert_true(await Flow.walk_to_menu(self, f, c), "the close checkpoint opened")
			assert_true(await Flow.pick(self, f, Flow.ASK), "Ask Emma was offered (Cooper is pulling)")
			await Flow.dismiss_until_free(self, f, c)
			assert_true(await Flow.resumed(self, f, c), "movement resumed")
			await Flow.finish(self, f, c)
		"end_at_menu":
			assert_true(await Flow.walk_to_menu(self, f, c), "a checkpoint opened")
			assert_true(await Flow.pick(self, f, Flow.END), "End was offered")
			await EncounterFixture.drive_ui(self, f["ui"], [] as Array[String],
					func() -> bool: return c.is_torn_down(), Flow.BUDGET_S)
		"overwhelmed_give_room", "overwhelmed_end":
			assert_true(await Flow.overwhelm(self, f, c, 3), "the recovery menu opened")
			var answer: String = Flow.GIVE_ROOM if play == "overwhelmed_give_room" else Flow.END
			assert_true(await Flow.pick(self, f, answer), "the recovery menu offered " + answer)
			if answer == Flow.END:
				await EncounterFixture.drive_ui(self, f["ui"], [] as Array[String],
						func() -> bool: return c.is_torn_down(), Flow.BUDGET_S)
			else:
				await Flow.dismiss_until_free(self, f, c)
				assert_true(await Flow.resumed(self, f, c), "movement resumed")
				await Flow.finish(self, f, c)
		"watch_here_end":
			await EncounterFixture.drive_ui(self, f["ui"], [Flow.WATCH_HERE] as Array[String],
					Flow.phase_is(c, "OBSERVING"))
			assert_eq(c.get_phase_name(), "OBSERVING", "watch here -> OBSERVING")
			await EncounterFixture.drive_ui(self, f["ui"], [] as Array[String],
					func() -> bool: return not f["ui"].is_dialogue_open())
			await Flow.finish(self, f, c)
		"goodbye":
			await EncounterFixture.drive_ui(self, f["ui"], [Flow.GOODBYE] as Array[String],
					func() -> bool: return c.is_torn_down(), Flow.BUDGET_S)
		"walk_away":
			var steps: int = 0
			while steps < 14 and not c.is_torn_down() and not c.get_session().is_resolved():
				await EncounterFixture.step_player(f, Vector2i.DOWN)
				await EncounterFixture.wait_frames(self, 2)
				steps += 1
			assert_true(c.get_session().is_resolved(), "walking away resolved the encounter")
			await EncounterFixture.wait_until(self, func() -> bool: return c.is_torn_down(), 4.0)
		_:
			assert_true(false, "unknown play " + play)


## Runs one row of BRANCHES from E on Emma and checks everything the table says.
func _check_branch(key: String) -> void:
	var row: Dictionary = BRANCHES[key]
	var build: Dictionary = {"dogs_tick": true}
	if row.get("open", false):
		build.merge(Flow.OPEN, true)  # open ground: the puppy can really reach Cooper
	var f: Dictionary = await EncounterFixture.build(self, build)
	assert_true(f["ok"], key + ": fixture built")
	GameState.puppy.temperament_id = "curious"
	for stat: String in row["stats"]:
		GameState.puppy.set_stat(stat, float(row["stats"][stat]))
	var extra: Dictionary = {}
	if row.get("no_stage", false):
		extra["db"] = Flow.db_with(self, {"observe_min": 60})
	var c: EncounterController = Flow.controller(self, f, extra)
	var completions: Array = Flow.watch_completed(c)
	var before: Dictionary = Flow.stats()
	# E on Emma, the conversation pick, and whatever follows it up to the branch's own start.
	EncounterFixture.press_e(f)
	var until: String = row["until"]
	var done: Callable
	if until == "end":
		done = func() -> bool: return c.is_torn_down()
	elif until == "no_stage":
		done = _no_stage_menu(f)
	else:
		done = Flow.phase_is(c, until)
	var left: Array[String] = await EncounterFixture.drive_ui(self, f["ui"], [row["pick"]] as Array[String],
			done, Flow.BUDGET_S)
	assert_eq(left, [] as Array[String], key + ": the conversation pick was used")
	await _play(row["play"], f, c)
	assert_true(c.is_torn_down(), key + ": the encounter ended")
	assert_eq(c.get_teardown_reason(), "completed", key + ": ... by completing")
	# Outcome, tags, once.
	var outcome: String = row["outcome"]
	assert_eq(completions.size(), 1, key + ": exactly one completed signal")
	if completions.size() == 1:
		assert_eq(completions[0][0], Flow.ID, key + ": the encounter id")
		assert_eq(completions[0][1], outcome, key + ": the outcome of design §6.3")
		assert_eq(completions[0][2], row["tags"], key + ": the tags, in vocabulary order")
	assert_true(GameState.is_encounter_completed(Flow.ID), key + ": recorded")
	assert_eq(GameState.get_encounter(Flow.ID).get("outcome", ""), outcome, key + ": the recorded outcome")
	assert_eq(GameState.get_flag(Flow.FLAG), row["tags"], key + ": the tags flag equals the signal's tags")
	# The stats changed by exactly the table, once.
	var table_key: String = "OVERWHELMED_RECOVERED" if row.get("recovered", false) else outcome
	assert_eq(Flow.stats(), Flow.expected_stats(before, table_key), key + ": the stats changed by exactly the table, once")
	# Nothing left behind.
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, key + ": no lock at all")
	assert_false(f["emma"].is_controlled(), key + ": Emma is free")
	assert_false(f["puppy"].is_held() or f["cooper"].is_held(), key + ": nobody is held")
	await EncounterFixture.wait_frames(self, 3)
	assert_eq(completions.size(), 1, key + ": still one signal a moment later")
	await Flow.end(f, c)


func test_branch_decline() -> void:
	await _check_branch("decline")


func test_branch_watch_then_end() -> void:
	await _check_branch("watch_then_end")


func test_branch_greet_no_unease_end() -> void:
	await _check_branch("greet_no_unease_end")


func test_branch_greet_contact() -> void:
	await _check_branch("greet_contact")


func test_branch_give_room_intervention() -> void:
	await _check_branch("give_room_intervention")


func test_branch_ask_owner_intervention() -> void:
	await _check_branch("ask_owner_intervention")


func test_branch_end_early_with_unease() -> void:
	await _check_branch("end_early_with_unease")


func test_branch_overwhelmed_recovered_by_giving_room() -> void:
	await _check_branch("overwhelmed_recovered_by_giving_room")


func test_branch_overwhelmed_then_end() -> void:
	await _check_branch("overwhelmed_then_end")


func test_branch_no_stage_watch_here_then_end() -> void:
	await _check_branch("no_stage_watch_here_then_end")


func test_branch_no_stage_goodbye() -> void:
	await _check_branch("no_stage_goodbye")


func test_branch_walked_away() -> void:
	await _check_branch("walked_away")


# --- Temperament never changes an outcome --------------------------------------------------------

## The same inputs for three temperaments and two stat sets: give them more room at the first
## checkpoint, then End. Within a stat set the outcome, the tags and the stat change are identical.
func test_temperament_grid_never_changes_the_outcome() -> void:
	var sets: Dictionary = {
		"tier_0": {"stats": Flow.TIER_0, "outcome": "CALM_OBSERVATION",
				"tags": ["approached_gradually", "stepped_back", "ended_early"]},
		"tier_1": {"stats": Flow.TIER_1, "outcome": "SUCCESSFUL_INTERVENTION",
				"tags": ["approached_gradually", "noticed_discomfort", "stepped_back", "ended_early"]},
	}
	for set_key: String in sets:
		var want: Dictionary = sets[set_key]
		for temperament: String in ["curious", "cautious", "playful"]:
			var label: String = "%s/%s" % [set_key, temperament]
			var s: Dictionary = await Flow.staged(self, want["stats"], temperament)
			var f: Dictionary = s["f"]
			var c: EncounterController = s["c"]
			var completions: Array = Flow.watch_completed(c)
			var before: Dictionary = Flow.stats()
			assert_true(await Flow.walk_to_menu(self, f, c), label + ": a checkpoint opened")
			assert_true(await Flow.pick(self, f, Flow.GIVE_ROOM), label + ": Give them more room was offered")
			await Flow.dismiss_until_free(self, f, c)
			assert_true(await Flow.resumed(self, f, c), label + ": movement resumed")
			await Flow.finish(self, f, c)
			assert_eq(completions.size(), 1, label + ": one signal")
			if completions.size() == 1:
				assert_eq(completions[0][1], want["outcome"], label + ": the outcome")
				assert_eq(completions[0][2], want["tags"], label + ": the tags")
			assert_eq(Flow.stats(), Flow.expected_stats(before, want["outcome"]), label + ": the stat change")
			await Flow.end(f, c)

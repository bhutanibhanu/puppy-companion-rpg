## day-flow T13 (part 3), the owner amendment of 2026-12-08: re-entering the house with `day1.walk_finished` UNSET (the default in
## these runs; no test here sets it) on the REAL Main (tests/day/day_env.gd, real keys and held-key movement through the real
## door). The prompt appears on every entry until "Yes"; "Not yet" (the number key) and Esc preserve the outing (no flag, phase,
## leash or puppy change, the player is free, the next entry asks again); "Yes" finishes it exactly once: one sequence, one card,
## one playtime line, and a later house entry asks nothing. The card is closed by the test setup (freed, which pops its lock)
## so the player can walk again for that last entry.
extends "res://tests/test_case.gd"

const DayEnv := preload("res://tests/day/day_env.gd")


func _state_copy() -> Dictionary:
	return {
		"flags": GameState.flags.duplicate(true),
		"phase": GameState.world_phase,
		"attached": GameState.get_flag("leash.attached", false),
	}


## The outing is untouched: the same flags (including the unset walk_finished), the same phase, the leash still on, the
## puppy not held, no card, no confirmation pending, no lock.
func _assert_preserved(d: DayEnv, before: Dictionary, label: String) -> void:
	assert_false(d.prompt_open(), label + ": the prompt is gone")
	assert_false(d.ui().is_dialogue_open() or d.ui().is_choice_open(), label + ": nothing is open")
	assert_eq(GameState.flags, before["flags"], label + ": no flag changed")
	assert_false(GameState.flags.has("day1.walk_finished"), label + ": walk_finished is still unset")
	assert_eq(GameState.world_phase, before["phase"], label + ": the phase did not change")
	assert_eq(GameState.get_flag("leash.attached", false), true, label + ": the leash is still on")
	assert_false(d.puppy().is_held(), label + ": the puppy is not held")
	assert_eq(d.cards.size(), 0, label + ": no card")
	assert_false(d.day().is_finish_pending(), label + ": nothing is pending")
	assert_false(d.day().is_finish_running(), label + ": no sequence ran")
	assert_eq(GameState.get_input_lock_reasons(), PackedStringArray(), label + ": no lock is held")
	d.assert_no_pause(self, label)


## The player is free: a real held key moves them one cell inside the house.
func _assert_player_free(d: DayEnv, label: String) -> void:
	var from: Vector2i = d.env.player_cell()
	var moved: bool = await d.env.hold(&"move_right", func() -> bool: return d.env.player_cell() != from, 1500)
	assert_true(moved, label + ": a held key moves the player (free)")


## Back out of the door and in again with real keys (the next entry).
func _out_and_in(d: DayEnv, label: String) -> void:
	assert_true(await d.env.walk_to(d.HOUSE_ABOVE_DOOR), label + ": to the door")
	assert_true(await d.step_out_again(), label + ": out through the door")
	assert_true(await d.enter_house(), label + ": in through the door")


func test_not_yet_and_esc_keep_the_outing_and_yes_finishes_it_exactly_once() -> void:
	var label: String = "re-entry"
	var d := DayEnv.new()
	assert_true(await d.start(0), label + ": the game started")
	assert_true(await d.play_opening(), label + ": the opening ran")
	assert_true(await d.leave_house(), label + ": the first exit")
	assert_false(GameState.flags.has("day1.walk_finished"), label + ": walk_finished starts unset")
	var prompts: Array[int] = [0]
	var finished: Array[int] = [0]
	d.day().finish_prompted.connect(func() -> void: prompts[0] += 1)
	d.day().walk_finished.connect(func() -> void: finished[0] += 1)
	var before: Dictionary = _state_copy()

	# Entry 1: "Not yet", the number key.
	assert_true(await d.enter_house(), label + ": entry 1")
	assert_true(await d.wait_prompt(), label + ": entry 1: the prompt appears with walk_finished unset")
	await d.answer_prompt(1)
	await d.env.frames(6)
	_assert_preserved(d, before, label + " after Not yet")
	await _assert_player_free(d, label + " after Not yet")

	# Entry 2: asked again, Esc.
	await _out_and_in(d, label + " entry 2")
	assert_true(await d.wait_prompt(), label + ": entry 2: the prompt appears again")
	assert_eq(prompts[0], 2, label + ": asked twice so far")
	await d.env.press_real(KEY_ESCAPE)
	await d.env.frames(6)
	_assert_preserved(d, before, label + " after Esc")
	await _assert_player_free(d, label + " after Esc")

	# Entry 3: asked again, Yes.
	await _out_and_in(d, label + " entry 3")
	assert_true(await d.wait_prompt(), label + ": entry 3: the prompt appears a third time")
	assert_eq(prompts[0], 3, label + ": asked three times")
	await d.answer_prompt(0)
	assert_true(await d.wait_card(), label + ": Yes: the card appears")
	assert_eq(GameState.get_flag("day1.walk_finished", false), true, label + ": finished")
	assert_eq(GameState.get_flag("leash.attached", false), false, label + ": the leash is off")
	assert_eq(GameState.world_phase, "RETURN_HOME", label + ": RETURN_HOME")
	assert_eq(d.cards.size(), 1, label + ": one card")
	assert_eq(finished[0], 1, label + ": the sequence finished once")
	assert_eq(d.read_log().count("\n"), 1, label + ": one playtime line")

	# Entry 4: nothing is asked. The card is closed by the test setup (it holds the player's lock).
	var card: Node = d.card()
	card.free()
	await d.env.frames(3)
	assert_eq(GameState.get_input_lock_reasons(), PackedStringArray(), label + ": the card's lock is gone with it")
	await _out_and_in(d, label + " entry 4")
	await d.env.frames(60)
	assert_false(d.prompt_open() or d.day().is_prompt_active(), label + ": a later entry asks nothing")
	assert_false(d.ui().is_dialogue_open() or d.ui().is_choice_open(), label + ": nothing opened")
	assert_eq(prompts[0], 3, label + ": still three prompts in all")
	assert_eq(d.cards.size(), 1, label + ": still one card")
	assert_eq(finished[0], 1, label + ": still one finish")
	assert_eq(d.read_log().count("\n"), 1, label + ": still one playtime line")
	assert_eq(GameState.get_input_lock_reasons(), PackedStringArray(), label + ": no lock")
	assert_eq(d.errors.errors, [] as Array[String], label + ": no push_error and no SCRIPT ERROR")
	assert_eq(d.quit_calls, 0, label + ": nothing quit")
	await d.finish()

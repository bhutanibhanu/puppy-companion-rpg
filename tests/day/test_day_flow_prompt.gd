## DayFlow prompt (day-flow T9): the end-of-walk question on a return to the house. Entry conditions (none at the
## start of the game or after the walk finished, one after it started), the waits (a scene swap, an input lock,
## the 5 s abandon driven by calling `_process(delta)` on the node), "Yes" reported through `finish_confirmed`
## and nothing else, "Not yet" and Esc changing nothing and asking again, no stacking, lock accounting
## (UI-owned locks "dialogue" and "choice", all popped, also on reset and tree exit mid-prompt), the pause
## (the wait does not advance while the tree is paused, the pause menu cannot open over the prompt) and the
## recorded index base of UI.choose. Fakes: state, router. A fresh ui.gd instance (not the autoload) is the real
## UI, so the lock and index facts are the real ones; a fresh Events instance is the bus.
extends "res://tests/test_case.gd"

const DayFlow := preload("res://scripts/day/day_flow.gd")
const DayData := preload("res://scripts/day/day_data.gd")
const Outing := preload("res://scripts/day/outing.gd")
const WorldPhase := preload("res://scripts/npc/world_phase.gd")
const UIScript := preload("res://scripts/core/ui.gd")
const EventsScript := preload("res://scripts/core/events.gd")
const PauseMenu := preload("res://scripts/menus/pause_menu.gd")

const HOUSE: String = "house"
const OUTSIDE: String = "neighborhood"
const FRAME_BUDGET: int = 30


class FakeState:
	extends RefCounted
	const WORLD_PHASES: Array[String] = ["FIRST_EXIT", "EXPLORING", "LATER_WALK", "RETURN_HOME"]
	var flags: Dictionary = {}
	var completed: Dictionary = {}
	var world_phase: String = "FIRST_EXIT"
	var writes: Array = []

	func get_flag(id: String, default: Variant = null) -> Variant:
		return flags.get(id, default)

	func set_flag(id: String, value: Variant = true) -> void:
		writes.append(id)
		flags[id] = value

	func is_encounter_completed(id: String) -> bool:
		return completed.get(id, false) == true


class FakeRouter:
	extends RefCounted
	var transitioning: bool = false

	func is_transitioning() -> bool:
		return transitioning


class Rig:
	extends RefCounted
	var flow: Node = null
	var events: Node = null
	var ui: Node = null
	var state: FakeState = null
	var router: FakeRouter = null
	var prompted: int = 0
	var confirmed: int = 0

	func free_all() -> void:
		if flow != null and is_instance_valid(flow):
			if flow.is_inside_tree():
				flow.get_parent().remove_child(flow)
			flow.free()
		if ui != null and is_instance_valid(ui):
			if ui.is_inside_tree():
				ui.get_parent().remove_child(ui)
			ui.free()
		if events != null and is_instance_valid(events):
			events.free()


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _frames(n: int) -> void:
	for i: int in n:
		await _tree().process_frame


## DayFlow with fakes, a fresh bus and a fresh real UI, in the tree. The walk is started unless `started` is false.
func _rig(started: bool = true) -> Rig:
	var r := Rig.new()
	r.events = EventsScript.new()
	r.state = FakeState.new()
	r.router = FakeRouter.new()
	r.ui = UIScript.new()
	r.ui.name = "TestUI"
	_tree().root.add_child(r.ui)
	if started:
		r.state.flags[Outing.WALK_STARTED_FLAG] = true
	r.flow = DayFlow.new()
	r.flow.events = r.events
	r.flow.state = r.state
	r.flow.router = r.router
	r.flow.ui = r.ui
	r.flow.finish_sequence_enabled = false  # these tests are about the prompt; the sequence has its own file
	r.flow.world_phase = WorldPhase.new(r.state, r.events)
	r.flow.finish_prompted.connect(func() -> void: r.prompted += 1)
	r.flow.finish_confirmed.connect(func() -> void: r.confirmed += 1)
	_tree().root.add_child(r.flow)
	return r


func _enter_house(r: Rig) -> void:
	r.events.scene_changed.emit(HOUSE)


## Ticks the node by hand, like the engine would, in `steps` steps of `delta` seconds.
func _drive(r: Rig, delta: float = 0.1, steps: int = 1) -> void:
	for i: int in steps:
		r.flow._process(delta)


func _prompt() -> Dictionary:
	return DayData.load_default().get_prompt()


## Enters the house and ticks until the question is up. The UI ignores input in the frame its choice opened,
## so one frame passes before the caller answers.
func _open_prompt(r: Rig) -> void:
	_enter_house(r)
	_drive(r)
	assert_true(r.ui.is_choice_open(), "the choice is open")
	await _frames(1)


func _lock_reasons() -> Array:
	return Array(GameState.get_input_lock_reasons())


# --- The index base of UI.choose (recorded) -------------------------------------------------------------

func _start(c: Callable) -> Dictionary:
	var out: Dictionary = {"done": false, "value": null}
	var run := func() -> void:
		out["value"] = await c.call()
		out["done"] = true
	run.call()
	return out


## Recorded fact: UI.choose returns the 0-BASED index (the first option is 0), and -1 on cancel with
## allow_cancel. DayFlow.CHOICE_YES (0) rests on it.
func test_ui_choose_returns_a_zero_based_index_and_minus_one_on_cancel() -> void:
	var r := _rig()
	var options := PackedStringArray(["Yes", "Not yet"])
	var first: Dictionary = _start(r.ui.choose.bind(options, true))
	await _frames(1)
	r.ui.handle_action(&"choice_1")
	assert_true(first["done"], "choice_1 answered")
	assert_eq(first["value"], 0, "the first option is index 0")
	var second: Dictionary = _start(r.ui.choose.bind(options, true))
	await _frames(1)
	r.ui.handle_action(&"choice_2")
	assert_eq(second["value"], 1, "the second option is index 1")
	var third: Dictionary = _start(r.ui.choose.bind(options, true))
	await _frames(1)
	r.ui.handle_action(&"cancel")
	assert_true(third["done"], "cancel answered")
	assert_eq(third["value"], -1, "cancel is -1")
	assert_eq(DayFlow.CHOICE_YES, 0, "DayFlow reads Yes as index 0")
	r.free_all()


# --- Entry conditions -----------------------------------------------------------------------------------

func test_no_prompt_on_a_house_entry_before_the_walk_started() -> void:
	var r := _rig(false)
	_enter_house(r)
	_drive(r, 0.5, 4)
	await _frames(2)
	assert_false(r.flow.is_prompt_active(), "no wait began")
	assert_false(r.ui.is_choice_open(), "no choice")
	assert_false(r.ui.is_dialogue_open(), "no question line")
	assert_eq(r.prompted, 0, "never prompted")
	assert_eq(_lock_reasons(), [], "no lock")
	r.free_all()


func test_no_prompt_after_the_walk_was_finished() -> void:
	var r := _rig()
	r.state.flags[Outing.WALK_FINISHED_FLAG] = true
	_enter_house(r)
	_drive(r, 0.5, 4)
	await _frames(2)
	assert_false(r.flow.is_prompt_active(), "no wait began")
	assert_false(r.ui.is_choice_open(), "no choice")
	assert_eq(r.prompted, 0, "never prompted")
	r.free_all()


func test_a_scene_that_is_not_the_house_never_prompts() -> void:
	var r := _rig()
	r.events.scene_changed.emit("park")
	_drive(r, 0.5, 2)
	assert_false(r.flow.is_prompt_active(), "no wait")
	assert_eq(r.prompted, 0, "no prompt")
	r.free_all()


func test_a_house_entry_after_the_walk_started_shows_the_question_and_both_choices() -> void:
	var r := _rig()
	_enter_house(r)
	assert_true(r.flow.is_prompt_active(), "the wait began")
	assert_false(r.ui.is_choice_open(), "nothing shows before a tick")
	_drive(r)
	var texts: Dictionary = _prompt()
	assert_eq(texts["question"], "Done with the walk for today?", "the data's question")
	assert_true(r.ui.is_choice_open(), "the choice is open")
	assert_eq(r.ui.get_choice_options(), PackedStringArray([texts["yes"], texts["not_yet"]]), "Yes, then Not yet")
	assert_eq(r.ui.get_current_line()["text"], texts["question"], "the question is on screen")
	assert_eq(r.ui.get_dialogue_id(), DayFlow.PROMPT_DIALOGUE_ID, "as one held line")
	assert_eq(r.prompted, 1, "finish_prompted once")
	assert_eq(r.confirmed, 0, "nothing is confirmed yet")
	r.free_all()


# --- Waiting --------------------------------------------------------------------------------------------

func test_it_waits_for_the_scene_swap_to_end() -> void:
	var r := _rig()
	r.router.transitioning = true
	_enter_house(r)
	_drive(r, 0.5, 4)
	assert_false(r.ui.is_choice_open(), "not while the router is transitioning")
	assert_true(r.flow.is_prompt_active(), "still waiting")
	r.router.transitioning = false
	_drive(r)
	assert_true(r.ui.is_choice_open(), "the swap ended: the question opens")
	r.free_all()


func test_it_waits_for_every_input_lock_to_clear() -> void:
	var r := _rig()
	GameState.push_input_lock("test_other")
	_enter_house(r)
	_drive(r, 0.5, 4)
	assert_false(r.ui.is_choice_open(), "not while another lock is held")
	assert_true(r.flow.is_prompt_active(), "still waiting")
	GameState.pop_input_lock("test_other")
	_drive(r)
	assert_true(r.ui.is_choice_open(), "the lock cleared: the question opens")
	r.free_all()
	assert_eq(_lock_reasons(), [], "no lock left behind")


func test_the_pause_menu_lock_is_waited_out_too() -> void:
	var r := _rig()
	GameState.push_input_lock(PauseMenu.LOCK_PAUSE)
	_enter_house(r)
	_drive(r, 0.5, 4)
	assert_false(r.ui.is_choice_open(), "no prompt over the pause menu")
	GameState.pop_input_lock(PauseMenu.LOCK_PAUSE)
	_drive(r)
	assert_true(r.ui.is_choice_open(), "it opens once the menu closed")
	r.free_all()


func test_a_wait_that_cannot_start_in_five_unpaused_seconds_is_abandoned_and_asked_again_next_time() -> void:
	var r := _rig()
	GameState.push_input_lock("test_other")
	_enter_house(r)
	_drive(r, 2.0, 2)  # 4.0 s
	assert_true(r.flow.is_prompt_active(), "still waiting at 4 s")
	_drive(r, 0.9)  # 4.9 s
	assert_true(r.flow.is_prompt_active(), "still waiting at 4.9 s")
	_drive(r, 0.2)  # 5.1 s
	assert_false(r.flow.is_prompt_active(), "abandoned after 5 s")
	GameState.pop_input_lock("test_other")
	_drive(r, 0.5, 4)
	assert_false(r.ui.is_choice_open(), "an abandoned entry never opens later by itself")
	assert_eq(r.prompted, 0, "never prompted")
	_enter_house(r)
	_drive(r)
	assert_true(r.ui.is_choice_open(), "the next house entry asks")
	assert_eq(r.state.writes, [], "the abandon wrote nothing")
	r.free_all()


func test_leaving_the_house_before_the_question_opens_cancels_the_wait() -> void:
	var r := _rig()
	r.router.transitioning = true
	_enter_house(r)
	r.events.scene_changed.emit(OUTSIDE)
	r.router.transitioning = false
	_drive(r, 0.5, 2)
	assert_false(r.flow.is_prompt_active(), "the wait is gone")
	assert_false(r.ui.is_choice_open(), "no question outside")
	r.free_all()


# --- Answers --------------------------------------------------------------------------------------------

func test_yes_is_reported_once_through_the_signal_and_nothing_else_happens() -> void:
	var r := _rig()
	r.state.flags[Outing.SNAPSHOT_FLAG] = {"stress": 1.0}
	var flags_before: Dictionary = r.state.flags.duplicate(true)
	var phase_before: String = r.state.world_phase
	await _open_prompt(r)
	assert_has(_lock_reasons(), "choice")
	r.ui.handle_action(&"choice_1")
	assert_eq(r.confirmed, 1, "finish_confirmed fired once")
	assert_false(r.ui.is_choice_open(), "the choice closed")
	assert_false(r.ui.is_dialogue_open(), "the question line was dismissed")
	assert_eq(_lock_reasons(), [], "every lock is popped")
	assert_eq(r.state.flags, flags_before, "no flag changed (walk_finished is T10's)")
	assert_eq(r.state.writes, [], "nothing was written")
	assert_eq(r.state.world_phase, phase_before, "no phase change")
	assert_true(r.flow.is_finish_pending(), "a confirmation is pending")
	assert_false(r.flow.is_prompt_active(), "the prompt is over")
	_enter_house(r)
	_drive(r, 0.5, 2)
	assert_false(r.ui.is_choice_open(), "no second prompt while the confirmation is pending")
	assert_eq(r.prompted, 1, "prompted once")
	assert_eq(r.confirmed, 1, "still confirmed once")
	r.flow.clear_finish_pending()
	_enter_house(r)
	_drive(r)
	assert_true(r.ui.is_choice_open(), "asks again once T10 clears the pending state (walk not finished)")
	r.free_all()


func test_yes_by_the_confirm_key_on_the_first_option() -> void:
	var r := _rig()
	await _open_prompt(r)
	assert_eq(r.ui.get_choice_cursor(), 0, "the cursor starts on Yes")
	r.ui.handle_action(&"confirm")
	assert_eq(r.confirmed, 1, "confirm on the first option is Yes")
	r.free_all()


func test_not_yet_changes_nothing_and_the_next_entry_asks_again() -> void:
	var r := _rig()
	r.state.flags[Outing.SNAPSHOT_FLAG] = {"stress": 1.0}
	var flags_before: Dictionary = r.state.flags.duplicate(true)
	var phase_before: String = r.state.world_phase
	await _open_prompt(r)
	r.ui.handle_action(&"choice_2")
	assert_eq(r.confirmed, 0, "not confirmed")
	assert_false(r.ui.is_choice_open(), "closed")
	assert_false(r.ui.is_dialogue_open(), "the question line is dismissed")
	assert_eq(_lock_reasons(), [], "no lock left")
	assert_eq(r.state.flags, flags_before, "no flag")
	assert_eq(r.state.writes, [], "no write")
	assert_eq(r.state.world_phase, phase_before, "no phase change")
	assert_false(r.flow.is_prompt_active(), "idle")
	assert_false(r.flow.is_finish_pending(), "nothing pending")
	await _open_prompt(r)
	assert_eq(r.prompted, 2, "asked again on the next entry")
	r.free_all()


func test_escape_changes_nothing_and_the_next_entry_asks_again() -> void:
	var r := _rig()
	var flags_before: Dictionary = r.state.flags.duplicate(true)
	await _open_prompt(r)
	r.ui.handle_action(&"cancel")
	assert_eq(r.confirmed, 0, "Esc is not Yes")
	assert_false(r.ui.is_choice_open(), "closed")
	assert_false(r.ui.is_dialogue_open(), "line dismissed")
	assert_eq(_lock_reasons(), [], "no lock left")
	assert_eq(r.state.flags, flags_before, "no flag")
	assert_eq(r.state.writes, [], "no write")
	assert_false(r.flow.is_finish_pending(), "nothing pending")
	await _open_prompt(r)
	assert_eq(r.prompted, 2, "asked again")
	r.free_all()


# --- No stacking ----------------------------------------------------------------------------------------

func test_a_second_house_entry_never_stacks_a_second_prompt() -> void:
	var r := _rig()
	r.router.transitioning = true
	_enter_house(r)
	_enter_house(r)  # a second entry during the wait
	r.router.transitioning = false
	_drive(r)
	assert_eq(r.prompted, 1, "one prompt from two entries")
	_enter_house(r)  # a third while the prompt is open
	_drive(r, 0.5, 2)
	assert_eq(r.prompted, 1, "still one")
	assert_true(r.ui.is_choice_open(), "the one choice is still open")
	assert_eq(r.ui.get_queue_size(), 1, "one question line, not two")
	await _frames(1)
	r.ui.handle_action(&"choice_2")
	assert_false(r.ui.is_choice_open(), "one answer closes it")
	assert_eq(_lock_reasons(), [], "no lock left")
	assert_eq(r.confirmed, 0, "nothing confirmed")
	r.free_all()


# --- Locks ----------------------------------------------------------------------------------------------

func test_the_open_prompt_holds_locks_and_every_path_pops_them() -> void:
	var r := _rig()
	assert_eq(_lock_reasons(), [], "none before")
	await _open_prompt(r)
	var held: Array = _lock_reasons()
	assert_has(held, "choice", "the choice holds its lock")
	assert_has(held, "dialogue", "the held question line holds its lock")
	assert_eq(held.size(), 2, "and nothing else")
	r.ui.handle_action(&"choice_2")
	assert_eq(_lock_reasons(), [], "popped after Not yet")
	await _open_prompt(r)
	r.ui.handle_action(&"cancel")
	assert_eq(_lock_reasons(), [], "popped after Esc")
	await _open_prompt(r)
	r.ui.handle_action(&"choice_1")
	assert_eq(_lock_reasons(), [], "popped after Yes")
	r.free_all()


func test_a_tree_exit_mid_prompt_closes_it_and_pops_every_lock_without_confirming() -> void:
	var r := _rig()
	await _open_prompt(r)
	assert_true(GameState.is_input_locked(), "locked while the prompt is open")
	_tree().root.remove_child(r.flow)
	assert_false(r.ui.is_choice_open(), "the choice was closed")
	assert_false(r.ui.is_dialogue_open(), "the question line was dismissed")
	assert_eq(_lock_reasons(), [], "every lock popped, exactly once")
	assert_eq(r.confirmed, 0, "an exit is not a Yes")
	assert_false(r.flow.is_prompt_active(), "idle")
	await _frames(2)
	assert_eq(_lock_reasons(), [], "and nothing resumed to push or pop more")
	r.free_all()


func test_a_tree_exit_while_waiting_leaves_no_lock_and_no_prompt() -> void:
	var r := _rig()
	r.router.transitioning = true
	_enter_house(r)
	_tree().root.remove_child(r.flow)
	assert_false(r.flow.is_prompt_active(), "the wait is dropped")
	assert_eq(_lock_reasons(), [], "no lock")
	r.free_all()


func test_a_reset_mid_prompt_closes_it_and_the_old_coroutine_does_nothing() -> void:
	var r := _rig()
	await _open_prompt(r)
	r.flow.reset()
	assert_false(r.ui.is_choice_open(), "the choice was closed")
	assert_false(r.ui.is_dialogue_open(), "the line was dismissed")
	assert_eq(_lock_reasons(), [], "locks popped")
	assert_eq(r.confirmed, 0, "the stale coroutine confirmed nothing")
	assert_false(r.flow.is_prompt_active(), "idle")
	_enter_house(r)
	_drive(r)
	assert_true(r.ui.is_choice_open(), "a new session asks again")
	r.free_all()


func test_a_reset_while_waiting_drops_the_wait() -> void:
	var r := _rig()
	r.router.transitioning = true
	_enter_house(r)
	r.flow.reset()
	r.router.transitioning = false
	_drive(r, 0.5, 2)
	assert_false(r.ui.is_choice_open(), "the wait did not survive the reset")
	r.free_all()


# --- Pause ----------------------------------------------------------------------------------------------

func test_a_paused_tree_advances_no_prompt_wait() -> void:
	var r := _rig()
	r.router.transitioning = true
	_enter_house(r)
	await _frames(2)
	var seconds: float = r.flow.get_session_seconds()
	_tree().paused = true
	await _frames(6)
	var paused_seconds: float = r.flow.get_session_seconds()
	var active: bool = r.flow.is_prompt_active()
	_tree().paused = false
	assert_eq(paused_seconds, seconds, "no tick reached the wait while paused")
	assert_true(active, "the wait is still alive")
	r.router.transitioning = false
	var opened: bool = false
	for i: int in FRAME_BUDGET:
		await _frames(1)
		if r.ui.is_choice_open():
			opened = true
			break
	assert_true(opened, "unpaused, the real tick opens the question")
	r.free_all()


func test_the_pause_menu_cannot_open_while_the_prompt_is_open() -> void:
	var r := _rig()
	var pause: PauseMenu = PauseMenu.new()
	pause.enabled = true
	assert_true(pause.can_open(), "it could open before the prompt")
	await _open_prompt(r)
	assert_false(pause.can_open(), "not over the prompt")
	assert_false(pause.open(), "open() refuses")
	assert_false(pause.is_open(), "still closed")
	assert_false(_tree().paused, "the tree is not paused")
	r.ui.handle_action(&"choice_2")
	assert_true(pause.can_open(), "it can open again once the prompt closed")
	pause.free()
	r.free_all()

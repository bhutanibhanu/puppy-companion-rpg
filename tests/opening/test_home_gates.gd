## T15: the front-door gate proven with ACTUAL movement: the real PlayerController polling real
## Input actions, a held key toward the door, the real router and the real Door. No transition before the
## prerequisites, one hint per approach, no overlapping hints, no stuck lock, and leaving and re-entering.
extends "res://tests/test_case.gd"

const Env := preload("res://tests/opening/opening_env.gd")
const Main := preload("res://scripts/core/main.gd")
const DogController := preload("res://scripts/puppy/dog_controller.gd")
const HomeGates := preload("res://scripts/menus/home_gates.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")

const NO_LOCKS: PackedStringArray = []
const ABOVE_DOOR: Vector2i = Vector2i(6, 8)
const DOOR: Vector2i = Vector2i(6, 9)
const HINT_MEET: String = "opening.front_door.meet_first"
const HINT_ITEMS: String = "house.front_door.hint"


func _set_flags(meet: bool, food: bool, leash: bool) -> void:
	GameState.set_flag("day1.met_puppy", meet)
	GameState.set_flag("day1.fed_puppy", food)
	GameState.set_flag("day1.has_leash", leash)


## Test precondition (day-flow): these tests check HomeGates only, and walk out of the house and back in.
## With the real DayFlow installed (MENU mode) a re-entry after the first exit asks "Done with the walk
## for today?", which holds the dialogue and choice locks. Marking the walk as finished keeps that prompt
## out of what is being tested; it changes nothing HomeGates reads. day-flow's own tests cover the prompt.
func _isolate_from_day_flow() -> void:
	GameState.set_flag("day1.walk_finished", true)


func _hold_to(env: Env, action: StringName, cell: Vector2i) -> bool:
	return await env.hold(action, func() -> bool: return env.player_cell() == cell)


## From spawn:start (5,5) to the cell above the door, on real held keys.
func _to_above_door(env: Env) -> void:
	assert_true(await _hold_to(env, &"move_down", Vector2i(5, 8)), "down to the doormat row")
	assert_true(await _hold_to(env, &"move_right", ABOVE_DOOR), "right to the cell above the door")


func _gates(env: Env) -> HomeGates:
	return env.main.get_opening().get_gates()


func _record_hints(gates: HomeGates) -> Array:
	var hints: Array = []
	gates.hint_started.connect(func(id: String) -> void: hints.append(id))
	return hints


## Holds `down` for `frames` frames of real polling.
func _hold_down_frames(env: Env, frames: int) -> void:
	Input.action_press(&"move_down")
	await env.frames(frames)
	Input.action_release(&"move_down")


func _settle(env: Env) -> void:
	await env.wait_until(func() -> bool: return not env.player.get_mover().is_moving() and not _gates(env).is_active())
	await env.frames(3)


# --- The matrix: each missing combination ---------------------------------------------------------

func _check_blocked_case(label: String, meet: bool, food: bool, leash: bool, expected_hint: String, expected_text: String) -> void:
	var env := Env.new()
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"], "%s: started" % label)
	_set_flags(meet, food, leash)
	var gates: HomeGates = _gates(env)
	var hints: Array = _record_hints(gates)
	await _to_above_door(env)
	Input.action_press(&"move_down")  # the key stays held through the hint and the quiet bumps
	assert_true(await env.wait_until(func() -> bool: return env.ui.is_dialogue_open()), "%s: a hint opened" % label)
	assert_eq(env.scene_id(), "house", "%s: still inside while the hint shows" % label)
	assert_eq(env.ui.get_dialogue_id(), expected_hint, "%s: the right hint" % label)
	assert_has(str(env.ui.get_current_line().get("text")), expected_text, "%s: the right variant text" % label)
	assert_has(GameState.get_input_lock_reasons(), HomeGates.LOCK_GATE, "%s: the gate holds its lock" % label)
	await env.frames(12)
	assert_eq(hints, [expected_hint], "%s: one hint, none overlapping, while the key is still held" % label)
	assert_true(await env.finish_dialogue(), "%s: the hint closed" % label)
	# Key still held: the player bumps quietly, no second hint, no transition.
	await env.frames(60)
	assert_eq(env.scene_id(), "house", "%s: no transition after the hint with the key held" % label)
	assert_eq(hints, [expected_hint], "%s: no second hint while the key stays held" % label)
	assert_false(env.ui.is_dialogue_open(), "%s: no dialogue reopened" % label)
	Input.action_release(&"move_down")
	await _settle(env)
	assert_eq(env.player_cell(), ABOVE_DOOR, "%s: ended on the cell above the door" % label)
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "%s: no stuck lock" % label)
	assert_true(gates.is_armed(), "%s: re-armed once the key was released" % label)
	# A fresh approach gets one hint again.
	await _hold_down_frames(env, 20)
	assert_true(await env.wait_until(func() -> bool: return env.ui.is_dialogue_open()), "%s: a new approach shows the hint again" % label)
	assert_eq(hints.size(), 2, "%s: exactly one more" % label)
	assert_true(await env.finish_dialogue())
	await _settle(env)
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "%s: no stuck lock at the end" % label)
	assert_eq(env.scene_id(), "house", "%s: never left" % label)
	await env.free_all()


func test_food_missing_gives_the_food_hint_and_never_leaves() -> void:
	await _check_blocked_case("food", true, false, true, HINT_ITEMS, "food bowl")


func test_leash_missing_gives_the_leash_hint_and_never_leaves() -> void:
	await _check_blocked_case("leash", true, true, false, HINT_ITEMS, "leash")


func test_both_missing_gives_the_both_hint_and_never_leaves() -> void:
	await _check_blocked_case("both", true, false, false, HINT_ITEMS, "looks from the door")


func test_the_meeting_missing_gives_its_own_hint_first_whatever_else_is_missing() -> void:
	await _check_blocked_case("meet only", false, true, true, HINT_MEET, "proper hello")
	await _check_blocked_case("meet and food", false, false, true, HINT_MEET, "proper hello")
	await _check_blocked_case("nothing done", false, false, false, HINT_MEET, "proper hello")


# --- Everything done: the same held key leaves; leaving and re-entering ------------------------------------

func test_with_everything_done_the_held_key_leaves_and_walking_back_in_and_out_works() -> void:
	var env := Env.new()
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"])
	_set_flags(true, true, true)
	var hints: Array = _record_hints(_gates(env))
	await _to_above_door(env)
	Input.action_press(&"move_down")
	var left: bool = await env.wait_until(func() -> bool:
		return env.scene_id() == "neighborhood" and not env.router.is_transitioning())
	Input.action_release(&"move_down")
	assert_true(left, "nothing missing: the held key walked out")
	assert_eq(hints, [], "no hint")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	# Back inside: hold up onto the neighborhood door at (5,5).
	assert_eq(env.player_cell(), Vector2i(5, 6))
	_isolate_from_day_flow()
	Input.action_press(&"move_up")
	var back_in: bool = await env.wait_until(func() -> bool:
		return env.scene_id() == "house" and not env.router.is_transitioning())
	Input.action_release(&"move_up")
	assert_true(back_in, "re-entered the house")
	assert_eq(env.player_cell(), ABOVE_DOOR, "on spawn:from_outside")
	await env.frames(5)
	assert_false(_gates(env).is_active(), "no gate on arrival")
	assert_eq(hints, [], "and no hint on arrival")
	# And out again: the second exit fires.
	Input.action_press(&"move_down")
	var left_again: bool = await env.wait_until(func() -> bool:
		return env.scene_id() == "neighborhood" and not env.router.is_transitioning())
	Input.action_release(&"move_down")
	assert_true(left_again, "the second exit fires")
	assert_eq(hints, [])
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	await env.free_all()


func test_the_gate_still_works_after_leaving_and_coming_back_if_something_is_missing_again() -> void:
	var env := Env.new()
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"])
	_set_flags(true, true, true)
	assert_true(await env.router.go_to("neighborhood", "from_house"))
	_isolate_from_day_flow()
	assert_true(await env.router.go_to("house", "from_outside"))
	await env.frames(3)
	_set_flags(true, false, true)  # the food flag is gone again (a later day would do this)
	var hints: Array = _record_hints(_gates(env))
	await _hold_down_frames(env, 40)
	assert_true(await env.wait_until(func() -> bool: return env.ui.is_dialogue_open()), "the gate works on the second visit too")
	assert_eq(hints, [HINT_ITEMS])
	assert_true(await env.finish_dialogue())
	await _settle(env)
	assert_eq(env.scene_id(), "house")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	await env.free_all()


func test_a_following_puppy_does_not_stop_the_step_back_or_leave_a_lock() -> void:
	var env := Env.new()
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"])
	var dog: DogController = env.puppy()
	dog.release()  # the real follower, trailing the player
	_set_flags(true, false, false)
	await _to_above_door(env)
	await env.frames(8)
	var hints: Array = _record_hints(_gates(env))
	Input.action_press(&"move_down")
	assert_true(await env.wait_until(func() -> bool: return env.ui.is_dialogue_open()), "the hint opened")
	assert_true(await env.finish_dialogue())
	await env.frames(40)
	Input.action_release(&"move_down")
	await _settle(env)
	assert_eq(env.scene_id(), "house")
	assert_eq(hints.size(), 1, "one hint")
	assert_eq(env.player_cell(), ABOVE_DOOR, "back inside, the puppy swapped out of the way")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	await env.free_all()


# --- The lock is popped on every path ----------------------------------------------------------------

func test_a_refused_step_back_places_or_leaves_the_player_and_pops_the_lock() -> void:
	var env := Env.new()
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"])
	_set_flags(true, false, false)
	await _to_above_door(env)
	var world: Node = env.router.get_world()
	var grid: Object = world.call("get_grid")
	var blocker := Node.new()
	var mover: GridMover = env.player.get_mover()
	var on_start := func(from: Vector2i, _to: Vector2i) -> void:
		if from == ABOVE_DOOR and not grid.call("has_actor", blocker):
			grid.call("occupy", blocker, ABOVE_DOOR)  # something stands on the cell the player must step back to
	mover.step_started.connect(on_start)
	var hints: Array = _record_hints(_gates(env))
	await _hold_down_frames(env, 4)
	assert_true(await env.wait_until(func() -> bool: return env.ui.is_dialogue_open()), "the hint opened")
	assert_true(await env.finish_dialogue())
	assert_true(await env.wait_until(func() -> bool: return not _gates(env).is_active()), "the gate gave up and released")
	assert_eq(env.scene_id(), "house", "still no transition")
	assert_eq(env.player_cell(), DOOR, "left on the door cell: the step back was refused")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "the lock was still popped")
	assert_eq(hints.size(), 1)
	mover.step_started.disconnect(on_start)
	grid.call("vacate", blocker)
	blocker.free()
	await env.free_all()


func test_a_dialogue_that_returns_at_once_still_steps_back_and_pops_the_lock() -> void:
	var env := Env.new()
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"])
	_set_flags(true, false, false)
	var stub_script := GDScript.new()
	stub_script.source_code = "extends Node\nfunc play_dialogue(_a, _b, _c, _d, _e):\n\treturn null\n"
	assert_eq(stub_script.reload(), OK)
	var stub: Node = stub_script.new()
	_gates(env).ui = stub
	var hints: Array = _record_hints(_gates(env))
	await _to_above_door(env)
	await _hold_down_frames(env, 6)
	await _settle(env)
	assert_eq(hints.size(), 1, "the hint was attempted")
	assert_eq(env.player_cell(), ABOVE_DOOR, "stepped back")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "no stuck lock")
	assert_eq(env.scene_id(), "house")
	stub.free()
	await env.free_all()


func test_a_scene_change_during_the_hint_releases_the_gate() -> void:
	var env := Env.new()
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"])
	_set_flags(true, false, false)
	await _to_above_door(env)
	await _hold_down_frames(env, 6)
	assert_true(await env.wait_until(func() -> bool: return env.ui.is_dialogue_open()), "the hint opened")
	assert_true(_gates(env).is_active())
	assert_true(await env.router.go_to("neighborhood", "from_house"), "something else swaps the scene mid-hint")
	assert_false(_gates(env).is_active(), "the gate let go")
	assert_false(GameState.get_input_lock_reasons().has(HomeGates.LOCK_GATE), "its lock is gone")
	assert_true(await env.finish_dialogue(), "the open hint can still be dismissed")
	await env.frames(5)
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	await env.free_all()


func test_the_gate_leaving_the_tree_mid_hint_pops_its_lock() -> void:
	var env := Env.new()
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"])
	_set_flags(true, false, false)
	await _to_above_door(env)
	await _hold_down_frames(env, 6)
	assert_true(await env.wait_until(func() -> bool: return env.ui.is_dialogue_open()))
	var gates: HomeGates = _gates(env)
	assert_has(GameState.get_input_lock_reasons(), HomeGates.LOCK_GATE)
	env.main.get_opening().remove_child(gates)
	assert_false(GameState.get_input_lock_reasons().has(HomeGates.LOCK_GATE), "leaving the tree released it")
	gates.free()
	assert_true(await env.finish_dialogue())
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	await env.free_all()


func test_one_block_at_a_time_a_second_step_onto_the_door_is_ignored() -> void:
	var env := Env.new()
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"])
	_set_flags(true, false, false)
	await _to_above_door(env)
	var gates: HomeGates = _gates(env)
	var blocks: Array = []
	gates.blocked.connect(func(missing: Array) -> void: blocks.append(missing))
	await _hold_down_frames(env, 6)
	assert_true(await env.wait_until(func() -> bool: return env.ui.is_dialogue_open()))
	Events.player_moved.emit(DOOR)  # a stray second report while the first block is running
	Events.player_moved.emit(DOOR)
	assert_eq(blocks.size(), 1, "still the one block")
	assert_eq(blocks[0], ["food", "leash"])
	assert_true(await env.finish_dialogue())
	await _settle(env)
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	await env.free_all()


func test_quick_start_has_no_gate() -> void:
	var env := Env.new()
	assert_true(await env.boot(func(m: Main) -> void: m.start_mode = Main.StartMode.QUICK))
	assert_true(env.main.get_opening() == null, "no opening flow, so no gate")
	assert_true(await _hold_to(env, &"move_down", Vector2i(5, 8)))
	assert_true(await _hold_to(env, &"move_right", ABOVE_DOOR))
	Input.action_press(&"move_down")
	var left: bool = await env.wait_until(func() -> bool:
		return env.scene_id() == "neighborhood" and not env.router.is_transitioning())
	Input.action_release(&"move_down")
	assert_true(left, "QUICK leaves freely, as before")
	await env.free_all()


## Found in the real-keyboard capture: the bottom dialogue box covered the player at the door. The player is now the
## dialogue's `source`, so art's PD-1 anchor rule puts the box at the TOP while the player is in the lower half.
func test_the_hint_box_is_at_the_top_so_it_never_covers_the_player_at_the_door() -> void:
	var env := Env.new()
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"])
	_set_flags(true, false, false)
	env.ui.top_anchor_enabled = true  # what the router does for a scene with house.zoom (tests set it directly, art's note)
	await _to_above_door(env)
	await _hold_down_frames(env, 6)
	assert_true(await env.wait_until(func() -> bool: return env.ui.is_dialogue_open()), "the hint opened")
	assert_true(env.ui.get_dialogue_box().is_top_anchored(), "the box is at the top, off the player standing at the bottom")
	assert_true(await env.finish_dialogue())
	await _settle(env)
	assert_false(env.ui.get_dialogue_box().is_top_anchored(), "and back at the bottom afterwards")
	await env.free_all()

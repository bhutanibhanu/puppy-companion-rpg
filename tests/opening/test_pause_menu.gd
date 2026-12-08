## T16: the pause menu really suspends gameplay (NPCs, the puppy's brain and timers, movement), keeps Resume and
## Credits operable, takes and gives back exactly its own lock, and restores the pause state it found.
extends "res://tests/test_case.gd"

const Env := preload("res://tests/opening/opening_env.gd")
const Main := preload("res://scripts/core/main.gd")
const PauseMenu := preload("res://scripts/menus/pause_menu.gd")
const DogController := preload("res://scripts/puppy/dog_controller.gd")

const NO_LOCKS: PackedStringArray = []


func _pause(env: Env) -> PauseMenu:
	return env.main.get_opening().get_pause_menu()


func _real_seconds(env: Env, seconds: float) -> void:
	# A timer that keeps running while the tree is paused, so the wait is real time either way.
	await env.tree().create_timer(seconds, true).timeout


func test_esc_opens_resume_credits_quit_with_no_settings_and_pauses_the_tree() -> void:
	var env := Env.new()
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"])
	var pause: PauseMenu = _pause(env)
	assert_false(env.tree().paused)
	await env.press(KEY_ESCAPE)
	assert_true(pause.is_open(), "Esc opened it")
	assert_true(env.tree().paused, "the tree is paused")
	assert_has(GameState.get_input_lock_reasons(), "pause")
	assert_eq(pause.get_list().get_row_texts(), PackedStringArray(["> Resume", "  Credits", "  Quit"]))
	assert_false("settings" in " ".join(pause.get_list().get_row_texts()).to_lower(), "no Settings")
	assert_true(pause.get_list().can_process(), "the menu keeps running while the tree is paused")
	await env.free_all()


func test_it_never_opens_before_a_game_runs_or_while_any_lock_is_held() -> void:
	var env := Env.new()
	assert_true(await env.boot(func(m: Main) -> void: m.start_mode = Main.StartMode.MENU))
	var pause: PauseMenu = _pause(env)
	await env.frames(1)
	await env.press(KEY_ESCAPE)  # on the title: Esc is not the pause menu
	assert_false(pause.is_open(), "not before a game runs")
	assert_false(env.tree().paused)
	await env.free_all()
	var env2 := Env.new()
	var log: Dictionary = await env2.start_game(0)
	assert_true(log["ok"])
	for reason: String in ["dialogue", "choice", "opening_gate", "encounter", "credits", "scene_transition"]:
		GameState.push_input_lock(reason)
		await env2.press(KEY_ESCAPE)
		assert_false(_pause(env2).is_open(), "a held `%s` lock keeps Esc for itself" % reason)
		GameState.pop_input_lock(reason)
	assert_false(env2.tree().paused)
	await env2.free_all()


func test_resume_by_esc_or_by_enter_closes_pops_pause_once_and_restores_the_tree() -> void:
	var env := Env.new()
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"])
	var pause: PauseMenu = _pause(env)
	await env.press(KEY_ESCAPE)
	assert_true(pause.is_open())
	await env.press(KEY_ESCAPE)  # Esc inside the menu = Resume
	assert_false(pause.is_open(), "Esc closed it")
	assert_false(env.tree().paused, "unpaused")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	await env.press(KEY_ESCAPE)
	assert_true(pause.is_open(), "it opens again")
	await env.press(KEY_ENTER)  # the cursor is on Resume
	assert_false(pause.is_open(), "Enter on Resume closed it")
	assert_false(env.tree().paused)
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "pause popped exactly once")
	await env.free_all()


func test_a_pause_state_that_was_already_set_is_restored_not_cleared() -> void:
	var env := Env.new()
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"])
	var pause: PauseMenu = _pause(env)
	env.tree().paused = true  # something else had the tree paused
	assert_true(pause.open())
	pause.close()
	assert_true(env.tree().paused, "closing gave back the state it found")
	env.tree().paused = false
	await env.free_all()


func test_pause_suspends_npcs_the_puppy_and_its_timers_and_resume_restores_them() -> void:
	var env := Env.new()
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"])
	env.puppy().ui = env.ui
	# Meet the puppy so the kneel works, then kneel to start its real-time cooldown.
	GameState.set_flag("day1.met_puppy", true)
	env.puppy().release()
	env.player.get_mover().place(Vector2i(7, 5), Vector2i.RIGHT)
	env.puppy().get_mover().place(Vector2i(8, 5), Vector2i.LEFT)
	await env.frames(3)
	assert_true(env.puppy().kneel(), "the puppy kneels (its cooldown starts)")
	var cooldown: float = env.puppy().get_kneel_cooldown()
	assert_true(cooldown > 0.0)
	# An NPC in the neighborhood.
	assert_true(await env.router.go_to("neighborhood", "from_house"))
	await env.frames(3)
	var emma: Node = env.main.get_npc_director().get_npc("emma")
	assert_true(emma != null, "Emma is in the neighborhood")
	var pause: PauseMenu = _pause(env)
	assert_true(emma.can_process() and env.puppy().can_process() and env.player.can_process(), "all run before the pause")
	await env.press(KEY_ESCAPE)
	assert_true(pause.is_open())
	assert_false(emma.can_process(), "the NPC does not process while paused")
	assert_false(env.puppy().can_process(), "the puppy does not process while paused")
	assert_false(env.player.can_process(), "the player does not process while paused")
	var frozen: float = env.puppy().get_kneel_cooldown()
	var emma_cell: Vector2i = emma.get_mover().cell
	await _real_seconds(env, 0.6)
	assert_eq(env.puppy().get_kneel_cooldown(), frozen, "the puppy's cooldown timer is frozen")
	assert_eq(emma.get_mover().cell, emma_cell, "Emma did not move")
	await env.press(KEY_ESCAPE)
	assert_false(env.tree().paused)
	assert_true(emma.can_process() and env.puppy().can_process() and env.player.can_process(), "all run again")
	await _real_seconds(env, 0.6)
	assert_true(env.puppy().get_kneel_cooldown() < frozen, "the cooldown counts down again after Resume")
	await env.free_all()


func test_credits_and_resume_stay_operable_while_paused() -> void:
	var env := Env.new()
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"])
	var pause: PauseMenu = _pause(env)
	var requested: Array = []
	env.main.get_opening().credits_requested.connect(func() -> void: requested.append(true))
	await env.press(KEY_ESCAPE)
	assert_true(env.tree().paused)
	await env.press(KEY_DOWN)
	await env.press(KEY_ENTER)  # Credits
	assert_eq(requested, [true], "Credits reached the flow while the tree is paused")
	assert_true(pause.is_open(), "the menu stays open under it")
	assert_true(env.tree().paused, "and the tree stays paused")
	pause.set_list_active(false)
	await env.press(KEY_ESCAPE)
	assert_true(pause.is_open(), "an inactive list ignores keys (something is on top of it)")
	pause.set_list_active(true)
	await env.press(KEY_UP)
	await env.press(KEY_ENTER)  # Resume
	assert_false(pause.is_open(), "Resume still works afterwards")
	assert_false(env.tree().paused)
	await env.free_all()


func test_quit_calls_the_callable_after_restoring_the_tree() -> void:
	var env := Env.new()
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"])
	var quits: Array = []
	var seen_paused: Array = []
	env.main.get_opening().quit = func() -> void:
		quits.append(true)
		seen_paused.append(env.tree().paused)
	var pause: PauseMenu = _pause(env)
	pause.quit = Callable(env.main.get_opening(), "_quit")
	await env.press(KEY_ESCAPE)
	await env.press(KEY_UP)  # wraps to Quit
	assert_eq(pause.get_list().get_current_id(), "quit")
	await env.press(KEY_ENTER)
	assert_eq(quits, [true], "the callable ran once")
	assert_eq(seen_paused, [false], "the tree was already unpaused when it ran")
	assert_false(pause.is_open())
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	await env.free_all()


func test_freed_while_open_pops_its_lock_and_restores_the_tree() -> void:
	var env := Env.new()
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"])
	var pause: PauseMenu = _pause(env)
	await env.press(KEY_ESCAPE)
	assert_true(env.tree().paused)
	env.main.get_opening().remove_child(pause)
	pause.free()
	assert_false(env.tree().paused, "unpaused")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "its lock is gone and no other was touched")
	await env.free_all()


func test_esc_during_a_dialogue_choice_is_left_to_the_dialogue() -> void:
	var env := Env.new()
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"])
	var pause: PauseMenu = _pause(env)
	# The bowl's "Not yet" menu allows Esc: it must get the key, not the pause menu.
	GameState.set_flag("day1.met_puppy", true)
	env.puppy().release()
	assert_true(await env.router.get_player().get_mover().get_grid() != null)
	env.player.get_mover().place(Vector2i(10, 2), Vector2i.UP)
	await env.frames(2)
	await env.press(KEY_E)  # the food bowl
	assert_true(env.ui.is_dialogue_open())
	var guard: int = 0
	while not env.ui.is_choice_open() and guard < 6:
		await env.press(KEY_E)
		guard += 1
	assert_true(env.ui.is_choice_open(), "the bowl's menu is open")
	await env.press(KEY_ESCAPE)
	assert_false(pause.is_open(), "the pause menu did not take the key")
	assert_false(env.tree().paused)
	assert_true(await env.finish_dialogue(), "the dialogue closed on its own Esc")
	await env.free_all()

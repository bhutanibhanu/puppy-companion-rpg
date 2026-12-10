## home-actions T4: HomeActions wired by the REAL Main in both modes (production paths, real driver). The fixture dialogues and sequences of
## tests/fixtures/opening/home_lifecycle_*.json are loaded into the booted Main's own director and executor, so the proof is about the wiring
## (one executor, one set of listeners, the opening bound in MENU, the puppy rebound after a return to the title), not about production data.
##  - QUICK: the executor exists and runs a request with the real driver (`fixture_instant` stays false).
##  - MENU: the opening is bound; a run on the opening-held puppy BORROWS the hold and the opening still holds the puppy afterwards.
##  - Title return: the new puppy is rebound, the session moved, no stale lock or listener; a second New Game runs a request too.
## Tests use the fresh router and UI of tests/opening/opening_env.gd; GameState is restored by free_all().
extends "res://tests/test_case.gd"

const Env := preload("res://tests/opening/opening_env.gd")
const Main := preload("res://scripts/core/main.gd")
const HomeActions := preload("res://scripts/menus/home_actions.gd")
const DialogueDB := preload("res://scripts/dialogue/dialogue_db.gd")
const DogController := preload("res://scripts/puppy/dog_controller.gd")

const DIALOGUES: String = "res://tests/fixtures/opening/home_lifecycle_dialogues.json"
const ACTIONS: String = "res://tests/fixtures/opening/home_lifecycle_actions.json"
const LOCK: String = "home_action"


## The booted Main's own director and executor get the fixture content.
func _load_fixtures(env: Env) -> HomeActions:
	env.main.get_dialogue_director().db = DialogueDB.load_files(PackedStringArray([DIALOGUES]))
	var actions: HomeActions = env.main.get_home_actions()
	assert_true(actions.get_sequences().load_file(ACTIONS), "the fixture sequences loaded")
	return actions


## Plays t.ask, picks the first option and dismisses the acknowledgement.
func _ask(env: Env) -> void:
	assert_true(await env.wait_until(func() -> bool: return not env.main.get_dialogue_director().is_running() and not env.ui.is_dialogue_open()), "idle")
	env.ui.play_dialogue("t.ask", "", PackedStringArray(["x"]), "t.ask", env.player)
	assert_true(await env.wait_until(func() -> bool: return env.ui.is_choice_open()), "the menu opened")
	await env.frames(1)
	env.ui.handle_action(&"choice_1")
	await env.frames(1)
	env.ui.advance()
	assert_true(await env.wait_until(func() -> bool: return not env.ui.is_dialogue_open() or env.ui.get_dialogue_id() != "t.ask"))


func _finish_run(env: Env, actions: HomeActions) -> void:
	assert_true(await env.wait_until(func() -> bool: return actions.get_phase() == HomeActions.COMMITTED), "committed")
	var guard: int = 0
	while env.ui.is_dialogue_open() and guard < 12:
		await env.frames(2)
		env.ui.advance()
		guard += 1
	await env.frames(2)
	assert_eq(actions.get_phase(), HomeActions.IDLE)


func _own_listeners(actions: HomeActions) -> int:
	var count: int = 0
	for signal_name: String in ["dialogue_started", "dialogue_ended", "scene_changed"]:
		for c: Dictionary in (Events.get(signal_name) as Signal).get_connections():
			if (c["callable"] as Callable).get_object() == actions:
				count += 1
	return count


func test_quick_mode_has_one_executor_and_runs_a_request_with_the_real_driver() -> void:
	var env := Env.new()
	env.home_instant = false  # production path: the real driver
	assert_true(await env.boot(func(m: Main) -> void: m.start_mode = Main.StartMode.QUICK), "QUICK booted")
	var actions: HomeActions = _load_fixtures(env)
	assert_true(actions != null and env.main.get_opening() == null, "an executor without an opening")
	assert_false(actions.fixture_instant, "production never sets the test switch")
	assert_eq(_own_listeners(actions), 3, "one set of listeners")
	var puppy: DogController = env.puppy()
	await _ask(env)
	assert_eq(actions.get_phase(), HomeActions.ACTING)
	assert_true(GameState.get_input_lock_reasons().has(LOCK))
	await _finish_run(env, actions)
	assert_eq(actions.get_last_driver_kind(), "real", "the real driver ran")
	assert_eq(actions.get_started_count(), 1)
	assert_eq(actions.get_last_outcome(), "committed")
	assert_eq(GameState.get_flag("day1.t_done", null), true)
	assert_false(puppy.is_held(), "the lease's hold is released in QUICK")
	assert_false(GameState.get_input_lock_reasons().has(LOCK))
	await env.free_all()


func test_menu_mode_binds_the_opening_and_a_run_borrows_its_hold() -> void:
	var env := Env.new()
	env.home_instant = false  # production path: the real driver
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"], "the game started")
	var actions: HomeActions = _load_fixtures(env)
	var opening: Node = env.main.get_opening()
	assert_true(actions.opening == opening, "the opening is bound to the executor")
	assert_true(actions.leash_committer.is_valid(), "and so is its leash commit")
	assert_eq(_own_listeners(actions), 3, "one set of listeners")
	assert_true(opening.is_holding_puppy(), "the opening holds the puppy (the meeting is pending)")
	var generation: int = opening.get_borrow_generation()
	assert_true(generation >= 0, "and offers a borrowable generation")
	await _ask(env)
	await _finish_run(env, actions)
	assert_eq(actions.get_last_driver_kind(), "real", "production MENU path: the real driver ran")
	assert_eq(GameState.get_flag("day1.t_done", null), true)
	assert_true(opening.is_holding_puppy(), "the opening still holds the puppy after the run")
	assert_eq(opening.get_borrow_generation(), generation, "at the generation it recorded: nothing moved it")
	await env.free_all()


func test_a_return_to_the_title_rebinds_the_new_puppy_and_a_second_new_game_runs_a_request() -> void:
	var env := Env.new()
	env.home_instant = false  # production path: the real driver
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"], "the game started")
	var actions: HomeActions = _load_fixtures(env)
	var first_puppy: DogController = env.puppy()
	var session: int = actions.get_session()
	assert_true(await env.main.return_to_title(), "returned to the title")
	var second_puppy: DogController = env.puppy()
	assert_true(second_puppy != first_puppy, "a new puppy node")
	assert_true(actions.dog == second_puppy, "the executor was rebound to it")
	assert_true(actions.get_session() > session, "a new session")
	assert_eq(actions.get_phase(), HomeActions.IDLE)
	assert_false(GameState.get_input_lock_reasons().has(LOCK))
	assert_eq(_own_listeners(actions), 3, "still one set of listeners")
	assert_true(env.main.get_home_actions() == actions, "the same single executor")
	# A second New Game with the new puppy (the same real keys as the first).
	await env.press(KEY_ENTER)  # New Game
	await env.press(KEY_UP)
	await env.press(KEY_ENTER)
	await env.press(KEY_UP)
	await env.press(KEY_ENTER)
	assert_true(await env.wait_until(func() -> bool: return env.ui.is_dialogue_open()), "the intro of the second game")
	await env.finish_dialogue()
	assert_true(await env.wait_until(func() -> bool: return env.main.get_opening().is_holding_puppy()), "the new opening hold")
	_load_fixtures(env)  # the sequences are re-read from the same fixture (the director's DB is still the fixture DB)
	await _ask(env)
	await _finish_run(env, actions)
	assert_eq(actions.get_last_outcome(), "committed")
	assert_true(actions.dog == env.puppy(), "the run used the new puppy")
	assert_true(env.main.get_opening().is_holding_puppy(), "the new opening hold survived the run")
	assert_eq(GameState.get_flag("day1.t_done", null), true, "written into the second game")
	await env.free_all()

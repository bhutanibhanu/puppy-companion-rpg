## home-actions T4: the lifecycle of HomeActions (design 3, 3.3 and 11), with a FIXTURE sequence set (tests/fixtures/opening/home_lifecycle_*.json) so
## nothing here depends on the production data: the pre-armed `home_action` lock in both listener orders, the commit block (proof by read-back,
## run-scoped rollback, duplicate and stale entry), the hold lease (foreign holds, a borrowed opening hold), blocked and cancelled runs (scene change,
## reset, new_game), pause, and the explicit `fixture_instant` switch. Each test builds a FRESH SceneRouter, UI facade, dialogue director and
## HomeActions on the real house, so the autoloads stay idle; GameState is restored. Every wait has a time budget.
extends "res://tests/test_case.gd"

const HomeActions := preload("res://scripts/menus/home_actions.gd")
const HomeSequence := preload("res://scripts/menus/home_sequence.gd")
const LeashCommit := preload("res://scripts/menus/leash_commit.gd")
const PuppyState := preload("res://scripts/core/puppy_state.gd")
const Leash := preload("res://scripts/puppy/leash.gd")
const PauseMenu := preload("res://scripts/menus/pause_menu.gd")
const DialogueDirector := preload("res://scripts/dialogue/dialogue_director.gd")
const DialogueDB := preload("res://scripts/dialogue/dialogue_db.gd")
const SceneRouterScript := preload("res://scripts/core/scene_router.gd")
const UIScript := preload("res://scripts/core/ui.gd")
const PlayerScene := preload("res://scenes/actors/player/player.tscn")
const PlayerController := preload("res://scripts/core/player_controller.gd")
const DogScene := preload("res://scenes/actors/dog/dog.tscn")
const DogController := preload("res://scripts/puppy/dog_controller.gd")

const DIALOGUES: String = "res://tests/fixtures/opening/home_lifecycle_dialogues.json"
const ACTIONS: String = "res://tests/fixtures/opening/home_lifecycle_actions.json"
const STEP: float = 0.02
const FADE: float = 0.01
const WAIT_MS: int = 4000
const LOCK: String = "home_action"


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _until(cond: Callable, ms: int = WAIT_MS) -> bool:
	var deadline: int = Time.get_ticks_msec() + ms
	while not cond.call() and Time.get_ticks_msec() < deadline:
		await _tree().process_frame
	return cond.call()


func _frames(n: int) -> void:
	for i in n:
		await _tree().process_frame


## A fresh game on the real house: router, UI, player, dog, DB, director and HomeActions. Returns the environment dictionary.
func _env(instant: bool = false, before_executor: Callable = Callable()) -> Dictionary:
	var env: Dictionary = {"saved": GameState.to_dict()}
	GameState.new_game()
	var router: SceneRouterScript = SceneRouterScript.new()
	router.fade_time = FADE
	_tree().root.add_child(router)
	router.load_registry()
	var host := Node2D.new()
	_tree().root.add_child(host)
	router.set_world_parent(host)
	var player: PlayerController = PlayerScene.instantiate()
	player.get_mover().step_time = STEP
	router.set_player(player)
	var ui: UIScript = UIScript.new()
	_tree().root.add_child(ui)
	var dog: DogController = DogScene.instantiate()
	dog.get_mover().step_time = STEP
	dog.attach_to_player(router)
	var director: DialogueDirector = DialogueDirector.new()
	director.ui = ui
	director.db = DialogueDB.load_files(PackedStringArray([DIALOGUES]))
	_tree().root.add_child(director)
	var actions: HomeActions = HomeActions.new()
	actions.router = router
	actions.ui = ui
	actions.dog = dog
	actions.director = director
	actions.sequences_path = ACTIONS
	actions.fixture_instant = instant
	if before_executor.is_valid():
		before_executor.call(actions)  # a probe connected to Events here runs BEFORE the executor's own listener
	_tree().root.add_child(actions)
	env.merge({"router": router, "host": host, "player": player, "ui": ui, "dog": dog, "director": director, "actions": actions}, true)
	assert_true(await _go(router, "house", "start"), "entered the house")
	return env


func _go(router: SceneRouterScript, scene_id: String, spawn_id: String) -> bool:
	var state: Dictionary = {"done": false, "ok": false}
	var run := func() -> void:
		state["ok"] = await router.go_to(scene_id, spawn_id)
		state["done"] = true
	run.call()
	assert_true(await _until(func() -> bool: return state["done"]), "go_to finished in time")
	return state["ok"]


func _drop(env: Dictionary) -> void:
	for key: String in ["actions", "director"]:
		if is_instance_valid(env[key]):
			(env[key] as Node).free()
	(env["dog"] as DogController).detach_from_player()
	for key: String in ["host", "router", "ui"]:
		if is_instance_valid(env[key]):
			(env[key] as Node).queue_free()
	await _frames(2)
	GameState.new_game()
	GameState.from_dict(env["saved"])


## Plays the ask, picks `option` (1 based) and dismisses the acknowledgement line. Returns once the ask dialogue closed.
func _ask(env: Dictionary, option: int, ask_id: String = "t.ask") -> void:
	var ui: UIScript = env["ui"]
	assert_true(await _until(func() -> bool: return not (env["director"] as DialogueDirector).is_running() and not ui.is_dialogue_open()), "idle before asking")
	ui.play_dialogue(ask_id, "", PackedStringArray(["fallback"]), ask_id, env["player"])
	assert_true(await _until(func() -> bool: return ui.is_choice_open()), "the menu opened")
	await _frames(1)
	ui.handle_action(StringName("choice_%d" % option))
	if ui.is_dialogue_open() and not ui.is_choice_open():
		await _frames(1)
		ui.advance()  # the acknowledgement line
	assert_true(await _until(func() -> bool: return not ui.is_dialogue_open() or ui.get_dialogue_id() != ask_id), "the ask closed")


## Reads the result text to its end.
func _read_result(env: Dictionary) -> void:
	var ui: UIScript = env["ui"]
	var guard: int = 0
	while ui.is_dialogue_open() and guard < 12:
		await _frames(2)
		ui.advance()
		guard += 1
	await _frames(2)


func _actions(env: Dictionary) -> HomeActions:
	return env["actions"]


func _flag(id: String) -> Variant:
	return GameState.get_flag(id, null)


# --- the pre-armed lock --------------------------------------------------------------------------

func test_an_ask_pre_arms_the_lock_and_a_cancelled_ask_pops_it_once_without_a_run() -> void:
	var env: Dictionary = await _env()
	var ui: UIScript = env["ui"]
	ui.play_dialogue("t.ask", "", PackedStringArray(["x"]), "t.ask", env["player"])
	assert_true(await _until(func() -> bool: return ui.is_choice_open()))
	assert_true(GameState.get_input_lock_reasons().has(LOCK), "armed at dialogue_started, before any choice")
	assert_eq(_actions(env).get_phase(), HomeActions.IDLE)
	await _frames(1)
	ui.handle_action(&"choice_3")  # Not now
	assert_true(await _until(func() -> bool: return not ui.is_dialogue_open()))
	assert_false(GameState.get_input_lock_reasons().has(LOCK), "popped at dialogue_ended: no request")
	assert_eq(_actions(env).get_started_count(), 0, "no run")
	await _drop(env)


func test_a_dialogue_that_is_not_an_ask_arms_nothing() -> void:
	var env: Dictionary = await _env()
	var ui: UIScript = env["ui"]
	ui.play_dialogue("t.result_leash", "", PackedStringArray(["x"]), "t.result_leash", env["player"])
	assert_true(await _until(func() -> bool: return ui.is_dialogue_open()))
	assert_false(GameState.get_input_lock_reasons().has(LOCK))
	ui.advance()
	await _frames(3)
	assert_eq(_actions(env).get_started_count(), 0)
	await _drop(env)


func test_a_request_starts_exactly_one_run_in_both_listener_orders() -> void:
	var env: Dictionary = await _env()
	# Probes connected AFTER the executor (it is already in the tree) and BEFORE a second executor is not meaningful: one executor exists, so the
	# order is tested by connecting a probe first (to the same signal, ahead of the executor's own connection) through a fresh executor below.
	var seen: Array[Dictionary] = []
	var after: Callable = func(id: String) -> void:
		if id == "t.ask":
			seen.append({"who": "after", "lock": GameState.get_input_lock_reasons().has(LOCK), "started": _actions(env).get_started_count(),
					"moving": (env["player"] as PlayerController).get_mover().is_moving()})
	Events.dialogue_ended.connect(after)
	await _ask(env, 1)
	Events.dialogue_ended.disconnect(after)
	assert_eq(seen.size(), 1)
	assert_true(seen[0]["lock"], "after the emission the lock set contains home_action (after)")
	assert_eq(seen[0]["started"], 1, "the run started exactly once (after)")
	assert_false(seen[0]["moving"], "no player step began during the emission (after)")
	# Re-entrant noise while the run is going: neither starts nor commits a second time.
	Events.dialogue_ended.emit("t.ask")
	Events.dialogue_ended.emit("t.result")
	Events.dialogue_started.emit("t.ask")
	assert_eq(_actions(env).get_started_count(), 1, "a re-entrant dialogue_ended of an ask or the result id starts nothing")
	assert_eq(_actions(env).get_phase(), HomeActions.ACTING)
	assert_true(await _until(func() -> bool: return _actions(env).get_phase() == HomeActions.COMMITTED))
	await _read_result(env)
	assert_eq(_actions(env).get_started_count(), 1)
	await _drop(env)

	# The probe connected BEFORE the executor: it is connected before HomeActions enters the tree.
	var before_seen: Array[Dictionary] = []
	var holder: Dictionary = {}
	var probe: Callable = func(id: String) -> void:
		if id == "t.ask":
			before_seen.append({"lock": GameState.get_input_lock_reasons().has(LOCK), "started": (holder["actions"] as HomeActions).get_started_count()})
	var env2: Dictionary = await _env(false, func(executor: HomeActions) -> void:
		holder["actions"] = executor
		Events.dialogue_ended.connect(probe))
	var actions: HomeActions = _actions(env2)
	await _ask(env2, 1)
	Events.dialogue_ended.disconnect(probe)
	assert_eq(before_seen.size(), 1)
	assert_true(before_seen[0]["lock"], "the lock was already armed when an earlier listener ran (before)")
	assert_eq(before_seen[0]["started"], 0, "and the run had not started yet")
	assert_eq(actions.get_started_count(), 1, "then it started exactly once (before)")
	assert_true(GameState.get_input_lock_reasons().has(LOCK))
	assert_true(await _until(func() -> bool: return actions.get_phase() == HomeActions.COMMITTED))
	await _read_result(env2)
	assert_eq(actions.get_phase(), HomeActions.IDLE)
	await _drop(env2)


# --- the commit block ----------------------------------------------------------------------------

func test_a_completed_run_writes_nothing_until_the_commit_and_then_writes_once() -> void:
	var env: Dictionary = await _env()
	var puppy: Object = GameState.puppy
	puppy.energy = 40.0
	puppy.bond = 20.0
	var energy_before: float = puppy.energy
	var bond_before: float = puppy.bond
	await _ask(env, 1)
	var actions: HomeActions = _actions(env)
	assert_eq(actions.get_phase(), HomeActions.ACTING)
	assert_eq(actions.get_current_sequence(), "t.fake")
	assert_eq(_flag("home.request"), null, "the request is transient: cleared when read")
	assert_eq(_flag("day1.t_done"), null, "nothing written while the sequence runs")
	assert_eq(puppy.energy, energy_before)
	assert_false((env["ui"] as UIScript).is_dialogue_open(), "no result text while acting")
	assert_true(await _until(func() -> bool: return actions.get_phase() == HomeActions.COMMITTED))
	assert_eq(_flag("day1.t_done"), true, "the done flag, read back")
	assert_eq(_flag("home.t.result"), "ok", "the published fact")
	assert_true(puppy.energy > energy_before, "the stat effects of the first result node")
	assert_true(puppy.bond > bond_before)
	assert_eq((env["ui"] as UIScript).get_dialogue_id(), "t.result", "and only now the result text")
	var energy_after: float = puppy.energy
	await _read_result(env)
	assert_eq(actions.get_phase(), HomeActions.IDLE)
	assert_eq(actions.get_last_outcome(), "committed")
	assert_eq(puppy.energy, energy_after, "no second application")
	assert_false(GameState.get_input_lock_reasons().has(LOCK), "the lock is popped at the end of cleanup")
	assert_false((env["dog"] as DogController).is_held(), "the lease's hold is released")
	assert_eq(actions.get_last_driver_kind(), "real", "production defaults run the real driver")
	assert_false(actions.fixture_instant)
	await _drop(env)


func test_a_failed_proof_rolls_back_only_what_the_run_changed_and_is_blocked() -> void:
	var env: Dictionary = await _env()
	GameState.set_flag("keep.me", "yes")
	var puppy: Object = GameState.puppy
	puppy.energy = 40.0
	var energy_before: float = puppy.energy
	# t.bad: while the effects apply, a competing writer undoes the done flag (its stat effect fires `stat_changed`), so the read-back proof fails.
	var clobber := func(_stat: String, _old: float, _new: float) -> void:
		GameState.flags.erase("day1.t_bad_done")
	puppy.stat_changed.connect(clobber)
	await _ask(env, 2)
	var actions: HomeActions = _actions(env)
	assert_true(await _until(func() -> bool: return actions.get_phase() == HomeActions.IDLE))
	puppy.stat_changed.disconnect(clobber)
	assert_eq(actions.get_last_outcome(), "blocked")
	assert_eq(_flag("home.t.bad.result"), null, "the fact this run wrote is rolled back too")
	assert_eq(_flag("day1.t_bad_done"), null, "the flag this run set is rolled back")
	assert_eq(puppy.energy, energy_before, "the actual stat delta is reverted")
	assert_eq(_flag("keep.me"), "yes", "an unrelated flag is untouched")
	assert_false((env["ui"] as UIScript).is_dialogue_open(), "the result text did not survive")
	assert_true((env["ui"] as UIScript).is_toast_visible())
	assert_eq((env["ui"] as UIScript).get_toast_text(), "Not right now.")
	assert_false(GameState.get_input_lock_reasons().has(LOCK))
	assert_false((env["dog"] as DogController).is_held())
	await _ask(env, 1)  # the player can retry with another request
	assert_true(await _until(func() -> bool: return actions.get_phase() == HomeActions.COMMITTED))
	await _read_result(env)
	assert_eq(_flag("day1.t_done"), true)
	await _drop(env)


func test_a_duplicate_commit_and_a_stale_callback_are_inert() -> void:
	var env: Dictionary = await _env()
	var actions: HomeActions = _actions(env)
	var puppy: Object = GameState.puppy
	await _ask(env, 1)
	assert_true(await _until(func() -> bool: return actions.get_phase() == HomeActions.COMMITTED))
	var energy: float = puppy.energy
	actions.call("_commit")  # duplicate while COMMITTED
	assert_eq(puppy.energy, energy, "a duplicate commit writes nothing")
	await _read_result(env)
	actions.call("_commit")  # after the run: IDLE
	actions.call("_tick", 5.0)
	assert_eq(puppy.energy, energy, "a stale commit or tick writes nothing")
	Events.dialogue_ended.emit("t.result")  # a stale end of the result
	assert_eq(actions.get_phase(), HomeActions.IDLE)
	assert_eq(actions.get_started_count(), 1)
	await _drop(env)


func test_fixture_instant_skips_the_walking_and_names_itself() -> void:
	var env: Dictionary = await _env(true)
	var actions: HomeActions = _actions(env)
	await _ask(env, 1)
	assert_true(await _until(func() -> bool: return actions.get_phase() == HomeActions.COMMITTED), "no walking: it commits within a few frames")
	assert_eq(actions.get_last_driver_kind(), "fixture")
	assert_eq(_flag("day1.t_done"), true)
	await _read_result(env)
	assert_eq(actions.get_phase(), HomeActions.IDLE)
	await _drop(env)


# --- the lease -----------------------------------------------------------------------------------

func test_a_foreign_hold_before_the_start_blocks_the_run_and_is_not_released() -> void:
	var env: Dictionary = await _env()
	var dog: DogController = env["dog"]
	dog.hold()
	await _ask(env, 1)
	var actions: HomeActions = _actions(env)
	assert_eq(actions.get_phase(), HomeActions.IDLE)
	assert_eq(actions.get_last_outcome(), "blocked")
	assert_true(dog.is_held(), "the foreign hold is untouched")
	assert_eq(_flag("day1.t_done"), null)
	assert_true((env["ui"] as UIScript).is_toast_visible())
	assert_false(GameState.get_input_lock_reasons().has(LOCK))
	dog.release()
	await _drop(env)


func test_a_foreign_touch_during_the_run_cancels_it_and_keeps_the_foreign_hold() -> void:
	var env: Dictionary = await _env()
	var dog: DogController = env["dog"]
	var actions: HomeActions = _actions(env)
	var flags_before: Dictionary = GameState.flags.duplicate(true)
	await _ask(env, 1)
	assert_eq(actions.get_phase(), HomeActions.ACTING)
	dog.hold()  # a second hold() while the lease holds the puppy: the generation moves, the hold transfers
	assert_true(await _until(func() -> bool: return actions.get_phase() == HomeActions.IDLE))
	assert_eq(actions.get_last_outcome(), "cancelled")
	assert_true(dog.is_held(), "the new owner keeps the hold")
	assert_eq(GameState.flags, flags_before, "nothing written")
	assert_false(GameState.get_input_lock_reasons().has(LOCK))
	dog.release()
	await _drop(env)


func test_a_foreign_touch_immediately_before_the_commit_refuses_it() -> void:
	var env: Dictionary = await _env()
	var dog: DogController = env["dog"]
	var actions: HomeActions = _actions(env)
	var flags_before: Dictionary = GameState.flags.duplicate(true)
	await _ask(env, 1)
	dog.hold()
	actions.call("_commit")  # the re-validation sees the invalid lease
	assert_eq(actions.get_phase(), HomeActions.IDLE)
	assert_eq(actions.get_last_outcome(), "blocked")
	assert_eq(GameState.flags, flags_before, "all or nothing")
	assert_true(dog.is_held())
	dog.release()
	await _drop(env)


func test_an_opening_held_puppy_is_borrowed_and_stays_held_by_the_opening() -> void:
	var env: Dictionary = await _env()
	var dog: DogController = env["dog"]
	var actions: HomeActions = _actions(env)
	var fake := FakeOpening.new()
	fake.dog = dog
	dog.hold()  # the opening's own hold
	fake.generation = dog.get_hold_generation()
	actions.opening = fake
	await _ask(env, 1)
	assert_true(await _until(func() -> bool: return actions.get_phase() == HomeActions.COMMITTED))
	assert_true(dog.is_held(), "borrowed: the action never takes or releases the hold")
	assert_eq(dog.get_hold_generation(), fake.generation, "and moved nothing")
	await _read_result(env)
	assert_true(dog.is_held(), "still held by the opening after the run")
	assert_eq(fake.restored, [fake.generation], "the opening was asked to restore its waiting pose at its generation")
	assert_eq(_flag("day1.t_done"), true)
	dog.release()
	fake.free()
	await _drop(env)


func test_a_touched_opening_hold_is_not_borrowable_and_the_run_does_not_start() -> void:
	var env: Dictionary = await _env()
	var dog: DogController = env["dog"]
	var fake := FakeOpening.new()
	fake.dog = dog
	dog.hold()
	fake.generation = dog.get_hold_generation()
	dog.hold()  # a foreign touch after the opening recorded its generation
	_actions(env).opening = fake
	await _ask(env, 1)
	assert_eq(_actions(env).get_started_count(), 0)
	assert_eq(_actions(env).get_last_outcome(), "blocked")
	assert_true(dog.is_held())
	dog.release()
	fake.free()
	await _drop(env)


# --- cancelled and dead runs ---------------------------------------------------------------------

func test_a_scene_change_cancels_the_run_and_cleans_up_everything() -> void:
	var env: Dictionary = await _env()
	var dog: DogController = env["dog"]
	var actions: HomeActions = _actions(env)
	var before: Dictionary = GameState.to_dict()
	await _ask(env, 1)
	assert_eq(actions.get_phase(), HomeActions.ACTING)
	assert_true(await _go(env["router"], "neighborhood", "from_house"))
	assert_eq(actions.get_phase(), HomeActions.IDLE)
	assert_eq(actions.get_last_outcome(), "cancelled")
	assert_eq(GameState.to_dict(), before, "GameState identical to before the ask (the transient request is gone)")
	assert_false(dog.is_held())
	assert_false(GameState.get_input_lock_reasons().has(LOCK))
	await _drop(env)


func test_reset_and_a_new_game_mid_run_leave_no_trace_in_the_new_game() -> void:
	var env: Dictionary = await _env()
	var actions: HomeActions = _actions(env)
	await _ask(env, 1)
	assert_eq(actions.get_phase(), HomeActions.ACTING)
	GameState.new_game()  # clears every lock and replaces puppy and flags
	GameState.push_input_lock("other")  # a lock of the NEW game: never ours to pop
	assert_true(await _until(func() -> bool: return actions.get_phase() == HomeActions.IDLE))
	assert_eq(actions.get_last_outcome(), "dead")
	assert_eq(_flag("day1.t_done"), null, "nothing written into the new game")
	assert_eq(_flag("home.t.result"), null)
	assert_true(GameState.get_input_lock_reasons().has("other"), "a lock of the new game is not popped")
	assert_false((env["dog"] as DogController).is_held(), "the dead run still releases its own lease")
	GameState.pop_input_lock("other")
	await _drop(env)


## While the effects of a completed run apply, the OLD puppy's first stat change starts a new game with a valid replacement puppy, its own flags and its OWN
## `home_action` lock (the same reason): the regression of round 3 (R10e points 1 and 2). `state` records what the new game looked like at that moment.
func _reset_on_first_stat_change(state: Dictionary) -> void:
	var old: Object = GameState.puppy
	var handler := func(_stat: String, _old: float, _new: float) -> void:
		if state.get("fired", false):
			return
		state["fired"] = true
		GameState.new_game(null, PuppyState.from_balance())
		GameState.set_flag("new.keep", "session-two")
		GameState.push_input_lock(LOCK)
		state["new_puppy"] = GameState.puppy
		state["new_stats"] = GameState.puppy.to_dict()
	old.stat_changed.connect(handler)


func test_a_reset_during_an_actual_result_effect_gives_the_new_game_nothing_of_the_old_run() -> void:
	var env: Dictionary = await _env()
	var actions: HomeActions = _actions(env)
	var ui: UIScript = env["ui"]
	var state: Dictionary = {}
	_reset_on_first_stat_change(state)
	await _ask(env, 1)
	assert_true(await _until(func() -> bool: return state.get("fired", false)), "the reset fired from inside the stat effect")
	assert_true(await _until(func() -> bool: return actions.get_phase() == HomeActions.IDLE))
	assert_eq(actions.get_last_outcome(), "dead")
	assert_eq(_flag("day1.t_done"), null, "no done flag reached the new game (the effect after the reset was never applied)")
	assert_eq(_flag("home.t.result"), null, "no published fact reached the new game")
	assert_eq(_flag("new.keep"), "session-two", "the new game's own flag is untouched")
	assert_eq(GameState.puppy, state["new_puppy"], "the replacement puppy is still the game's puppy")
	assert_eq(GameState.puppy.to_dict(), state["new_stats"], "no old reward or rollback reached the new puppy")
	assert_false(ui.is_dialogue_open(), "no old result text over the new game")
	assert_true(ui.get_dialogue_id() != "t.result", "and it is not the old result")
	assert_true(GameState.get_input_lock_reasons().has(LOCK), "the new game's own home_action lock is not popped by the old run")
	assert_false((env["dog"] as DogController).is_held(), "the dead run still released its lease")
	GameState.pop_input_lock(LOCK)
	await _drop(env)


## Round 4, blocker 1: the run is ENDED (a scene change reaching HomeActions' own listener) from inside the stat effect while its game is still the current one:
## nothing of the commit stays (no done flag, no fact, no stat), and the action can be played again.
func test_a_cancel_from_inside_an_effect_leaves_no_partial_commit_and_the_action_can_be_retried() -> void:
	var env: Dictionary = await _env()
	var actions: HomeActions = _actions(env)
	var ui: UIScript = env["ui"]
	var puppy: Object = GameState.puppy
	puppy.energy = 40.0
	puppy.bond = 20.0
	var energy_before: float = puppy.energy
	var bond_before: float = puppy.bond
	var fired: Dictionary = {"n": 0}
	var handler := func(_stat: String, _old: float, _new: float) -> void:
		if fired["n"] == 0:
			fired["n"] = 1
			Events.scene_changed.emit("neighborhood")  # the executor's own scene_changed listener cancels the run synchronously
	puppy.stat_changed.connect(handler)
	await _ask(env, 1)
	assert_true(await _until(func() -> bool: return fired["n"] == 1), "the cancel fired from inside the stat effect")
	assert_true(await _until(func() -> bool: return actions.get_phase() == HomeActions.IDLE))
	puppy.stat_changed.disconnect(handler)
	assert_eq(actions.get_last_outcome(), "cancelled")
	assert_eq(_flag("day1.t_done"), null, "the done flag the run set is rolled back")
	assert_eq(_flag("home.t.result"), null, "and the fact")
	assert_eq(puppy.energy, energy_before, "the stat deltas are reverted")
	assert_eq(puppy.bond, bond_before)
	assert_false(ui.is_dialogue_open(), "no result text")
	assert_false(GameState.get_input_lock_reasons().has(LOCK))
	assert_false((env["dog"] as DogController).is_held())
	await _ask(env, 1)  # the done flag is gone, so the action can be retried
	assert_true(await _until(func() -> bool: return actions.get_phase() == HomeActions.COMMITTED))
	assert_eq(_flag("day1.t_done"), true, "the retry commits")
	assert_true(puppy.energy > energy_before)
	await _read_result(env)
	await _drop(env)


## Round 4, blocker 2: a listener of the result text's own start replaces the game and resets the executor: the old text must not stay open over the new game.
func test_a_reset_from_the_result_texts_own_start_closes_the_old_text() -> void:
	var env: Dictionary = await _env()
	var actions: HomeActions = _actions(env)
	var ui: UIScript = env["ui"]
	var state: Dictionary = {}
	var listener := func(id: String) -> void:
		if id == "t.result" and not state.get("fired", false):
			state["fired"] = true
			GameState.new_game(null, PuppyState.from_balance())
			GameState.set_flag("new.keep", "session-two")
			actions.reset()
	Events.dialogue_started.connect(listener)
	await _ask(env, 1)
	assert_true(await _until(func() -> bool: return state.get("fired", false)), "the reset fired from the result text's start")
	assert_true(await _until(func() -> bool: return actions.get_phase() == HomeActions.IDLE))
	Events.dialogue_started.disconnect(listener)
	await _frames(3)
	assert_eq(actions.get_last_outcome(), "dead")
	assert_false(ui.is_dialogue_open(), "the old result text is not open over the new game")
	assert_true(ui.get_dialogue_id() != "t.result")
	assert_eq(_flag("day1.t_done"), null, "no old fact reached the new game")
	assert_eq(_flag("new.keep"), "session-two")
	assert_false(GameState.get_input_lock_reasons().has(LOCK))
	await _drop(env)


## Round 4, blocker 2: closing the stale run's UI is by id, so a dialogue the NEW game opened stays open.
func test_a_dead_run_never_closes_a_dialogue_of_the_new_game() -> void:
	var env: Dictionary = await _env()
	var actions: HomeActions = _actions(env)
	var ui: UIScript = env["ui"]
	var state: Dictionary = {}
	var old: Object = GameState.puppy
	var handler := func(_stat: String, _old: float, _new: float) -> void:
		if state.get("fired", false):
			return
		state["fired"] = true
		GameState.new_game(null, PuppyState.from_balance())
		ui.play_dialogue("t.ask", "", PackedStringArray(["fallback"]), "t.ask", env["player"])  # the new game's own menu
	old.stat_changed.connect(handler)
	await _ask(env, 1)
	assert_true(await _until(func() -> bool: return state.get("fired", false)))
	assert_true(await _until(func() -> bool: return ui.is_choice_open()), "the new game's menu opened")
	await _frames(3)
	assert_eq(actions.get_phase(), HomeActions.IDLE, "the old run is over")
	assert_true(ui.is_choice_open() and ui.get_dialogue_id() == "t.ask", "the new game's dialogue is still open")
	assert_eq(_flag("day1.t_done"), null, "no old fact reached the new game")
	ui.handle_action(StringName("choice_3"))  # Not now
	assert_true(await _until(func() -> bool: return not ui.is_dialogue_open()))
	assert_false(GameState.get_input_lock_reasons().has(LOCK), "the new game's ask popped its own lock")
	await _drop(env)


func test_a_dead_run_never_pops_a_home_action_lock_of_the_new_game() -> void:
	var env: Dictionary = await _env()
	var actions: HomeActions = _actions(env)
	await _ask(env, 1)
	assert_eq(actions.get_phase(), HomeActions.ACTING)
	GameState.new_game(null, PuppyState.from_balance())  # clears every lock and replaces puppy and flags
	GameState.push_input_lock(LOCK)  # the new game's own lock, the SAME reason the old run pre-armed
	assert_true(await _until(func() -> bool: return actions.get_phase() == HomeActions.IDLE))
	assert_eq(actions.get_last_outcome(), "dead")
	assert_true(GameState.get_input_lock_reasons().has(LOCK), "the same-named lock of the new game stays held")
	GameState.pop_input_lock(LOCK)
	assert_false((env["dog"] as DogController).is_held())
	await _drop(env)


func test_an_interrupted_result_text_keeps_the_committed_result_of_its_own_game() -> void:
	var env: Dictionary = await _env()
	var actions: HomeActions = _actions(env)
	var puppy: Object = GameState.puppy
	puppy.energy = 40.0
	var energy_before: float = puppy.energy
	await _ask(env, 1)
	assert_true(await _until(func() -> bool: return actions.get_phase() == HomeActions.COMMITTED))
	assert_eq((env["ui"] as UIScript).get_dialogue_id(), "t.result", "the result text is open")
	var energy_after: float = puppy.energy
	assert_true(energy_after > energy_before)
	assert_true(await _go(env["router"], "neighborhood", "from_house"))  # the text is interrupted by leaving the house
	assert_true(await _until(func() -> bool: return actions.get_phase() == HomeActions.IDLE))
	assert_eq(actions.get_last_outcome(), "committed")
	assert_eq(_flag("day1.t_done"), true, "the committed done flag stays")
	assert_eq(_flag("home.t.result"), "ok", "the committed fact stays")
	assert_eq(puppy.energy, energy_after, "the committed stats stay and are not applied twice")
	assert_false(GameState.get_input_lock_reasons().has(LOCK))
	await _drop(env)


func test_a_new_game_while_the_ask_menu_is_open_starts_no_run_in_the_new_game() -> void:
	var env: Dictionary = await _env()
	var actions: HomeActions = _actions(env)
	var ui: UIScript = env["ui"]
	ui.play_dialogue("t.ask", "", PackedStringArray(["fallback"]), "t.ask", env["player"])
	assert_true(await _until(func() -> bool: return ui.is_choice_open()), "the menu opened")
	assert_true(GameState.get_input_lock_reasons().has(LOCK), "pre-armed at the ask's start")
	GameState.new_game()  # unsupported while a dialogue is open, but it must not crash or start a run in the new game (the new game has no puppy)
	GameState.push_input_lock("other")  # a lock of the NEW game: never ours to pop
	await _frames(1)
	ui.handle_action(StringName("choice_1"))  # the stale menu still answers: it writes the request into the new game's flags
	if ui.is_dialogue_open() and not ui.is_choice_open():
		await _frames(1)
		ui.advance()
	assert_true(await _until(func() -> bool: return not ui.is_dialogue_open()), "the ask closed")
	assert_eq(actions.get_phase(), HomeActions.IDLE, "no run started")
	assert_eq(actions.get_started_count(), 0)
	assert_eq(_flag("home.request"), null, "the stale request is consumed")
	assert_eq(_flag("day1.t_done"), null, "nothing written into the new game")
	assert_true(GameState.get_input_lock_reasons().has("other"), "a lock of the new game is not popped")
	assert_false(GameState.get_input_lock_reasons().has(LOCK))
	GameState.pop_input_lock("other")
	await _drop(env)


func test_reset_mid_run_ends_it_dead_and_rebind_takes_the_new_puppy() -> void:
	var env: Dictionary = await _env()
	var actions: HomeActions = _actions(env)
	await _ask(env, 1)
	var session: int = actions.get_session()
	actions.rebind_puppy(null)
	assert_eq(actions.get_phase(), HomeActions.IDLE)
	assert_eq(actions.get_last_outcome(), "dead")
	assert_true(actions.get_session() > session, "a new session")
	assert_true(actions.dog == null)
	assert_false(GameState.get_input_lock_reasons().has(LOCK))
	actions.call("_commit")
	actions.call("_tick", 1.0)
	assert_eq(_flag("day1.t_done"), null, "a callback after a reset is inert")
	actions.dog = env["dog"]
	await _drop(env)


func test_a_freed_dog_mid_run_ends_it_without_a_call_on_the_freed_node() -> void:
	var env: Dictionary = await _env()
	var actions: HomeActions = _actions(env)
	await _ask(env, 1)
	var dog: DogController = env["dog"]
	dog.detach_from_player()
	if dog.get_parent() != null:
		dog.get_parent().remove_child(dog)
	dog.free()
	assert_true(await _until(func() -> bool: return actions.get_phase() == HomeActions.IDLE))
	assert_true(actions.get_last_outcome() != "committed")
	assert_eq(_flag("day1.t_done"), null)
	assert_false(GameState.get_input_lock_reasons().has(LOCK))
	env["dog"] = DogScene.instantiate()  # _drop detaches it; it was never attached
	await _drop(env)
	(env["dog"] as Node).free()


func test_freeing_the_executor_mid_run_pops_its_lock_and_frees_the_lease() -> void:
	var env: Dictionary = await _env()
	var dog: DogController = env["dog"]
	await _ask(env, 1)
	assert_true(dog.is_held())
	(env["actions"] as Node).free()
	assert_false(GameState.get_input_lock_reasons().has(LOCK))
	assert_false(dog.is_held())
	await _drop(env)


# --- pause ---------------------------------------------------------------------------------------

func test_pause_freezes_the_run_and_the_pause_menu_cannot_open_during_it() -> void:
	var env: Dictionary = await _env()
	var actions: HomeActions = _actions(env)
	var menu: PauseMenu = PauseMenu.new()
	menu.enabled = true
	_tree().root.add_child(menu)
	assert_true(menu.can_open(), "can open when idle")
	await _ask(env, 1)
	assert_false(menu.can_open(), "not while the action lock is held")
	var seq: Variant = actions.get("_seq")
	await _frames(2)
	var elapsed: float = (seq as HomeSequence).get_elapsed()
	_tree().paused = true
	var until: int = Time.get_ticks_msec() + 400
	while Time.get_ticks_msec() < until:
		await _tree().process_frame
	assert_eq((seq as HomeSequence).get_elapsed(), elapsed, "the sequence did not advance while paused")
	assert_eq(actions.get_phase(), HomeActions.ACTING)
	_tree().paused = false
	assert_true(await _until(func() -> bool: return actions.get_phase() == HomeActions.COMMITTED), "resumes and finishes")
	await _read_result(env)
	menu.free()
	await _drop(env)


# --- the leash block -----------------------------------------------------------------------------

func test_the_leash_sequence_commits_through_the_guarded_helper_and_only_then_shows_text() -> void:
	var env: Dictionary = await _env()
	var actions: HomeActions = _actions(env)
	await _ask(env, 1, "t.ask_leash")
	assert_eq(actions.get_current_sequence(), "leash")
	assert_false(Leash.is_attached(), "nothing attached while it runs")
	assert_true(await _until(func() -> bool: return actions.get_phase() == HomeActions.COMMITTED))
	assert_true(Leash.is_attached())
	assert_eq(_flag("day1.has_leash"), true)
	assert_eq(_flag("home.leash.result"), "clipped")
	await _read_result(env)
	assert_eq(actions.get_last_outcome(), "committed")
	await _drop(env)


func test_a_failing_leash_commit_is_blocked_and_writes_nothing() -> void:
	var env: Dictionary = await _env()
	var actions: HomeActions = _actions(env)
	actions.leash_committer = func() -> bool: return false
	var before: Dictionary = GameState.flags.duplicate(true)
	await _ask(env, 1, "t.ask_leash")
	assert_true(await _until(func() -> bool: return actions.get_phase() == HomeActions.IDLE))
	assert_eq(actions.get_last_outcome(), "blocked")
	assert_eq(GameState.flags, before)
	assert_false((env["ui"] as UIScript).is_dialogue_open(), "no result text")
	await _drop(env)


# --- LeashCommit on its own ----------------------------------------------------------------------

class FakeState extends RefCounted:
	var flags: Dictionary = {}
	var drop_attach: bool = false

	func get_flag(id: String, default: Variant = null) -> Variant:
		return flags.get(id, default)

	func set_flag(id: String, value: Variant = true) -> void:
		if drop_attach and id == "leash.attached":
			return  # the write is lost
		flags[id] = value


class FakeOpening extends Node:
	var dog: Node = null
	var generation: int = -1
	var restored: Array[int] = []

	func get_borrow_generation() -> int:
		return generation if is_instance_valid(dog) and bool(dog.call("is_held")) and int(dog.call("get_hold_generation")) == generation else -1

	func restore_waiting_pose(gen: int) -> void:
		restored.append(gen)

	func commit_leash_clip() -> bool:
		return true


func test_leash_commit_sets_collected_attaches_and_publishes_the_fact() -> void:
	var s := FakeState.new()
	assert_true(LeashCommit.commit_clip(s))
	assert_eq(s.flags["day1.has_leash"], true)
	assert_eq(s.flags["leash.attached"], true)
	assert_eq(s.flags["home.leash.result"], "clipped")


func test_leash_commit_leaves_an_already_attached_leash_alone() -> void:
	var s := FakeState.new()
	s.flags = {"day1.has_leash": true, "leash.attached": true}
	assert_false(LeashCommit.commit_clip(s), "nothing new to commit")
	assert_eq(s.flags, {"day1.has_leash": true, "leash.attached": true}, "nothing written")


func test_leash_commit_restores_what_it_set_when_the_attach_does_not_stick() -> void:
	var s := FakeState.new()
	s.drop_attach = true
	assert_false(LeashCommit.commit_clip(s))
	assert_eq(s.flags, {}, "collected flag and fact are restored (erased): never collected but unattached")
	var t := FakeState.new()
	t.flags = {"day1.has_leash": true, "keep": 1}
	t.drop_attach = true
	assert_false(LeashCommit.commit_clip(t))
	assert_eq(t.flags, {"day1.has_leash": true, "keep": 1}, "a collected flag that was already true stays")

## T12: from the confirmed creation screens to the first moment of control in the house, through the real
## MENU boot, real key events and the real dialogue director. The temperament is the one NewGame drew.
extends "res://tests/test_case.gd"

const Env := preload("res://tests/opening/opening_env.gd")
const Main := preload("res://scripts/core/main.gd")
const ContentDB := preload("res://scripts/core/content_db.gd")
const DogController := preload("res://scripts/puppy/dog_controller.gd")

const NO_LOCKS: PackedStringArray = []


## Drives the title -> character (default name) -> puppy (default name) screens with real keys.
## Returns {"started": Array (game_started results), "picks": Array (picker calls)}.
func _create(env: Env, pick: int, configure: Callable = Callable()) -> Dictionary:
	var log: Dictionary = {"started": [], "picks": []}
	assert_true(await env.boot(func(m: Main) -> void:
		m.start_mode = Main.StartMode.MENU
		m.game_started.connect(func(ok: bool) -> void: log["started"].append(ok))
		if configure.is_valid():
			configure.call(m)), "booted")
	var opening: Node = env.main.get_opening()
	opening.picker = func(count: int) -> int:
		log["picks"].append(count)
		return pick
	await env.frames(1)
	await env.press(KEY_ENTER)  # New Game
	await env.press(KEY_UP)  # to the name row
	await env.press(KEY_ENTER)  # "Sam"
	await env.press(KEY_UP)
	await env.press(KEY_ENTER)  # "Biscuit": the puppy is drawn and begin_game runs
	return log


func _wait_started(env: Env, log: Dictionary) -> bool:
	return await env.wait_until(func() -> bool: return not log["started"].is_empty())


func test_each_temperament_arrives_with_its_one_draw_and_the_game_starts() -> void:
	var db: ContentDB = ContentDB.load_default()
	for pick: int in 3:
		var env := Env.new()
		var log: Dictionary = await _create(env, pick)
		assert_true(await env.wait_until(func() -> bool: return env.ui.is_dialogue_open()), "the intro opened (pick %d)" % pick)
		assert_eq(env.ui.get_dialogue_id(), "opening.intro")
		assert_true(await env.finish_dialogue(), "the three intro panels were dismissed")
		assert_true(await _wait_started(env, log), "game_started fired")
		assert_eq(log["started"], [true])
		assert_eq(GameState.puppy.temperament_id, db.list_temperaments()[pick]["id"], "pick %d -> temperament" % pick)
		assert_eq(log["picks"], [3], "drawn exactly once, by the puppy screen, never by begin_game")
		assert_eq(GameState.player.name, "Sam")
		assert_eq(GameState.puppy.name, "Biscuit")
		assert_eq(env.puppy().dog_name, "Biscuit", "the dog was refreshed from the new puppy")
		assert_eq(env.scene_id(), "house")
		await env.free_all()


func test_at_the_moment_control_returns_the_puppy_is_across_the_room_held_and_nothing_is_locked() -> void:
	var env := Env.new()
	var log: Dictionary = await _create(env, 1)
	assert_true(await env.wait_until(func() -> bool: return env.ui.is_dialogue_open()))
	assert_true(await env.finish_dialogue())
	assert_true(await _wait_started(env, log))
	assert_eq(env.player_cell(), Vector2i(5, 5), "spawn:start")
	var puppy: DogController = env.puppy()
	var cell: Vector2i = puppy.get_mover().cell
	assert_eq(cell, Vector2i(8, 5), "three cells east of the player")
	assert_true(cell != env.player_cell() and cell != env.player_cell() + Vector2i.UP, "never hidden behind the player")
	assert_true(puppy.is_held(), "held until the first meeting")
	assert_true(env.main.get_opening().is_holding_puppy(), "and the hold is the opening's own")
	assert_eq(puppy.get_mover().facing, Vector2i.LEFT, "facing the player")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "the player can act")
	assert_true(env.puppy().get_parent() == env.router.get_world().get_node("Actors"), "in the house's Actors")
	await env.free_all()


func test_the_openings_own_lock_is_held_through_the_intro_and_gone_after_it() -> void:
	var env := Env.new()
	var log: Dictionary = await _create(env, 0)
	assert_true(await env.wait_until(func() -> bool: return env.ui.is_dialogue_open()))
	assert_has(GameState.get_input_lock_reasons(), "opening", "new_game clears every lock, so the opening's lock must be taken after it (QA round 1)")
	assert_has(GameState.get_input_lock_reasons(), "dialogue")
	assert_true(await env.finish_dialogue())
	assert_true(await _wait_started(env, log))
	assert_false(GameState.get_input_lock_reasons().has("opening"), "released when control returns")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	await env.free_all()


func test_the_player_cannot_act_during_the_intro() -> void:
	var env := Env.new()
	var log: Dictionary = await _create(env, 0)
	assert_true(await env.wait_until(func() -> bool: return env.ui.is_dialogue_open()))
	assert_has(GameState.get_input_lock_reasons(), "dialogue", "the intro holds the dialogue lock")
	Input.action_press(&"move_right")
	await env.frames(6)
	Input.action_release(&"move_right")
	assert_eq(env.player_cell(), Vector2i(5, 5), "no walking while the intro plays")
	assert_true(await env.finish_dialogue())
	assert_true(await _wait_started(env, log))
	await env.free_all()


func test_calling_begin_game_again_with_the_same_puppy_never_redraws() -> void:
	var env := Env.new()
	var log: Dictionary = await _create(env, 2)
	assert_true(await env.wait_until(func() -> bool: return env.ui.is_dialogue_open()))
	assert_true(await env.finish_dialogue())
	assert_true(await _wait_started(env, log))
	var puppy_state: Variant = GameState.puppy
	var first: String = puppy_state.temperament_id
	var profile: Variant = GameState.player
	log["started"].clear()
	env.main.get_opening().begin_game(profile, puppy_state)
	assert_true(await env.wait_until(func() -> bool: return env.ui.is_dialogue_open()))
	assert_true(await env.finish_dialogue())
	assert_true(await _wait_started(env, log))
	assert_eq(GameState.puppy.temperament_id, first, "the same draw")
	assert_eq(log["picks"], [3], "the picker was not called again")
	await env.free_all()


func test_a_failed_swap_is_reported_unlocks_and_brings_the_title_back() -> void:
	var env := Env.new()
	var log: Dictionary = await _create(env, 0, func(m: Main) -> void:
		# A router with an empty registry cannot enter the house.
		m.router.load_registry("res://tests/fixtures/opening/no_such_registry.json"))
	assert_true(await _wait_started(env, log), "game_started fired")
	assert_eq(log["started"], [false], "with ok = false")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "no lock left behind")
	await env.frames(2)
	var opening: Node = env.main.get_opening()
	assert_true(opening.get_title() != null and opening.get_title().is_visible_in_tree(), "the title is back")
	assert_true(opening.get_title().list.active, "with the keyboard")
	await env.free_all()


func test_no_debug_overlay_and_no_stat_ui_exist_in_menu_mode() -> void:
	var env := Env.new()
	var log: Dictionary = await _create(env, 0)
	assert_true(await env.wait_until(func() -> bool: return env.ui.is_dialogue_open()))
	assert_true(await env.finish_dialogue())
	assert_true(await _wait_started(env, log))
	assert_true(env.main.get_overlay() == null)
	var banned: Array[String] = ["stress", "bond", "confidence", "social", "energy", "temperament"]
	for node: Node in env.tree().root.find_children("*", "Label", true, false):
		var text: String = (node as Label).text.to_lower()
		for word: String in banned:
			assert_false(word in text, "no Label shows `%s` (found: %s)" % [word, text])
	for node: Node in env.tree().root.find_children("DebugOverlay*", "", true, false):
		assert_true(false, "a debug overlay node exists: %s" % node.get_path())
	await env.free_all()


func test_main_freed_during_the_intro_leaves_no_lock_and_no_late_game_started() -> void:
	var env := Env.new()
	var log: Dictionary = await _create(env, 0)
	assert_true(await env.wait_until(func() -> bool: return env.ui.is_dialogue_open()), "the intro is open")
	assert_has(GameState.get_input_lock_reasons(), "opening")
	env.main.queue_free()
	await env.frames(4)
	assert_false(GameState.get_input_lock_reasons().has("opening"), "the opening's lock went with the flow")
	await env.finish_dialogue(10)
	await env.frames(4)
	assert_eq(log["started"], [], "no game_started after Main was freed")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	await env.free_all()

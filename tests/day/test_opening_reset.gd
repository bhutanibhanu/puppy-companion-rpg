## day-flow T16: `OpeningFlow.reset_for_title(new_dog)` and `HomeGates.reset()` on the REAL Main (MENU mode, a fresh router and UI,
## real key events), the way the return to the title (T17) will call them. The situations are built through real calls and real keys
## (the title, the creation screens, the intro, the pause menu and its Credits, the front door); private fields are read with `get()`
## only to assert. Test-setup shortcuts, each named where it is used:
##   - `_return_to_title` stands in for Main.return_to_title (T17): the router's real `reset_session`, and in its black-screen
##     callable the old puppy is detached and freed, a fresh one attached (as `_ready()` does), `GameState.new_game()` and
##     `reset_for_title(fresh)` run, in that order. Main's private `_puppy` is pointed at the fresh node the way T17 will.
##   - the goal test emits `Events.dialogue_ended("house.food_bowl")` after the day-1 flags are set, the same signal the real
##     last home dialogue ends with.
## A Logger records every push_error, SCRIPT ERROR and every "input lock" warning (a pop of a lock that is not held is one), and
## each test asserts there were none. Audio is checked by bus volume, mute and the director's levels, which must not change.
extends "res://tests/test_case.gd"

const DayEnv := preload("res://tests/day/day_env.gd")
const Env := preload("res://tests/opening/opening_env.gd")
const Main := preload("res://scripts/core/main.gd")
const DogController := preload("res://scripts/puppy/dog_controller.gd")
const HomeGates := preload("res://scripts/menus/home_gates.gd")
const HomeProgress := preload("res://scripts/menus/home_progress.gd")
const FirstMeeting := preload("res://scripts/menus/first_meeting.gd")
const Leash := preload("res://scripts/puppy/leash.gd")
const ContentDB := preload("res://scripts/core/content_db.gd")

const NO_LOCKS: PackedStringArray = []
const DOOR: Vector2i = Vector2i(6, 9)
const HINT_MEET: String = "opening.front_door.meet_first"
const FLOW_LOCKS: Array[String] = ["opening", "opening_goal", "opening_gate", "credits", "settings", "pause"]


## Records push_error, SCRIPT ERROR and input-lock warnings.
class Watch extends Logger:
	var problems: Array[String] = []

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		var text: String = rationale if not rationale.is_empty() else code
		if error_type == ERROR_TYPE_ERROR or error_type == ERROR_TYPE_SCRIPT \
				or (error_type == ERROR_TYPE_WARNING and "input_lock" in function + text):
			problems.append("%s (%s:%d %s)" % [text, file, line, function])


var _watch: Watch = Watch.new()
var _orphans: Array[Node] = []


func _begin_watch() -> void:
	OS.add_logger(_watch)


func _end_watch(label: String) -> void:
	OS.remove_logger(_watch)
	assert_eq(_watch.problems, [] as Array[String], label + ": no push_error, no SCRIPT ERROR and no pop of a lock that is not held")


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _make_dog(env: Env) -> DogController:
	var fresh: DogController = (load(Main.PUPPY_SCENE_PATH) as PackedScene).instantiate() as DogController
	fresh.get_mover().step_time = Env.STEP
	return fresh


func _free_orphan(node: Node) -> void:
	if is_instance_valid(node) and node.get_parent() == null:
		node.free()


## What Main._reset_for_return does for the executor (home-actions): the new puppy replaces the freed one before any new interaction.
func _rebind_home_actions(env: Env, fresh: DogController) -> void:
	if env.main.get_home_actions() != null:
		env.main.get_home_actions().rebind_puppy(fresh)


## What Main.return_to_title (T17) does between the fades, in its order. Returns {ok, fresh, held_after, old_valid_after}.
func _return_to_title(env: Env) -> Dictionary:
	var out: Dictionary = {}
	var opening: Node = env.main.get_opening()
	var old: DogController = env.main.get_puppy()
	out["ok"] = await env.router.reset_session(func() -> void:
		old.detach_from_player()
		if old.get_parent() != null:
			old.get_parent().remove_child(old)
		var fresh: DogController = _make_dog(env)
		fresh.attach_to_player(env.router)
		env.main.set("_puppy", fresh)
		_rebind_home_actions(env, fresh)
		GameState.new_game()
		# new_game cleared every lock, including the router's own `scene_transition`, which reset_session pops after this
		# callable (a warning, not an error). T17 has to handle that; this helper puts the lock back so its pop is clean.
		GameState.push_input_lock("scene_transition")
		opening.reset_for_title(fresh)
		out["held_after"] = old.is_held()  # still valid here: reset_for_title ran with the old puppy alive
		old.free()
		out["fresh"] = fresh)
	return out


func _title_is_the_active_screen(opening: Node, label: String) -> void:
	var title: Node = opening.get_title()
	assert_true(title != null, label + ": the title exists")
	if title == null:
		return
	assert_true((title.get_parent().get_parent() as CanvasLayer).visible, label + ": the title layer is visible")
	assert_true(title.list.active, label + ": the title reads keys")
	assert_true(opening.get_screen() == null, label + ": no creation screen is up")
	assert_true(opening.get_credits_panel() == null and opening.get_settings_panel() == null, label + ": no panel is open")


func _flow_locks_held() -> Array[String]:
	var held: Array[String] = []
	for reason: String in GameState.get_input_lock_reasons():
		if reason in FLOW_LOCKS:
			held.append(reason)
	return held


func _bus_state() -> Dictionary:
	var out: Dictionary = {}
	for i: int in AudioServer.bus_count:
		out[AudioServer.get_bus_name(i)] = [AudioServer.get_bus_volume_db(i), AudioServer.is_bus_mute(i)]
	return out


func _counter(sig: Signal) -> Array:
	var count: Array = [0]
	sig.connect(func(..._args: Array) -> void: count[0] += 1)
	return count


# --- HomeGates.reset -------------------------------------------------------------------------------------------------------

func test_gates_reset_releases_the_lock_bumps_the_serial_rearms_and_a_resumed_hint_does_nothing() -> void:
	_begin_watch()
	var d := DayEnv.new()
	assert_true(await d.start(0), "started")
	var env: Env = d.env
	var gates: HomeGates = env.main.get_opening().get_gates()
	assert_true(await env.walk_to(DayEnv.HOUSE_ABOVE_DOOR), "to the cell above the door")
	var hints: Array = _counter(gates.hint_started)
	var blocks: Array = _counter(gates.blocked)
	Input.action_press(&"move_down")
	assert_true(await env.wait_until(func() -> bool: return env.ui.is_dialogue_open()), "the meeting hint opened")
	Input.action_release(&"move_down")
	assert_eq(env.ui.get_dialogue_id(), HINT_MEET)
	assert_true(gates.is_active(), "a block is being handled")
	assert_false(gates.is_armed(), "and the hint disarmed the gate")
	assert_has(GameState.get_input_lock_reasons(), HomeGates.LOCK_GATE, "the gate holds its lock")
	var serial: int = gates.get("_serial")
	var hints_before: int = hints[0]
	var blocks_before: int = blocks[0]
	gates.reset()
	assert_eq(gates.get("_serial"), serial + 1, "the serial was bumped")
	assert_false(gates.is_active(), "no block is active")
	assert_true(gates.is_armed(), "re-armed")
	assert_eq(gates.get("_back_cell"), HomeGates.NO_CELL, "the step-back cell is cleared")
	assert_false(GameState.get_input_lock_reasons().has(HomeGates.LOCK_GATE), "the lock was released")
	assert_eq([hints[0], blocks[0]], [hints_before, blocks_before], "reset emits neither hint_started nor blocked")
	# The hint's coroutine resumes when its dialogue ends: with a stale serial it must do nothing (no step back, no lock).
	assert_true(await env.finish_dialogue(), "the hint closed")
	await env.frames(40)
	assert_eq(env.player_cell(), DOOR, "no step back: the resumed coroutine did nothing")
	assert_eq(env.scene_id(), "house", "still in the house")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "no lock came back")
	assert_eq([hints[0], blocks[0]], [hints_before, blocks_before], "nothing was emitted late")
	gates.reset()  # repeatedly, with nothing to release
	assert_eq(gates.get("_serial"), serial + 2, "a second reset bumps again")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	_end_watch("gates")
	await d.finish()


# --- OpeningFlow.reset_for_title: fields -----------------------------------------------------------------------------------

func test_reset_after_the_first_dialogue_clears_every_field_releases_the_hold_and_shows_the_title() -> void:
	_begin_watch()
	var d := DayEnv.new()
	assert_true(await d.start(0), "started")
	var env: Env = d.env
	var opening: Node = env.main.get_opening()
	var old: DogController = env.puppy()
	assert_true(opening.get("_own_hold"), "the opening holds the puppy")
	assert_true(FirstMeeting.find_on(old) != null, "the first-meeting target is on the old puppy")
	assert_true(old.is_held())
	assert_true(opening.get("_profile") != null and opening.get("_creation") != null, "creation state exists in a running game")
	assert_true(opening.get_pause_menu().enabled, "the pause menu is enabled in play")
	var titles: Array = _counter(opening.title_shown)
	var started: Array = _counter(opening.game_started)
	var fresh: DogController = _make_dog(env)
	_orphans.append(fresh)
	opening.reset_for_title(fresh)
	assert_eq(titles[0], 1, "title_shown was emitted exactly once")
	assert_eq(started[0], 0, "game_started was not emitted")
	assert_false(opening.get("_beginning"), "_beginning")
	assert_false(opening.get("_own_hold"), "_own_hold")
	assert_false(opening.get("_goal_running"), "_goal_running")
	assert_true(opening.get("_creation") == null, "_creation")
	assert_true(opening.get("_profile") == null, "_profile")
	assert_true(opening.get("_screen") == null, "_screen")
	assert_false(old.is_held(), "the hold the flow took on the OLD puppy was released")
	assert_true(FirstMeeting.find_on(old) == null, "its target is gone")
	assert_true(opening.dog == fresh, "the flow took the new puppy")
	assert_true(FirstMeeting.find_on(fresh) == null and not fresh.is_held(), "nothing was attached to or held on the new puppy")
	assert_false(opening.is_holding_puppy())
	assert_eq(_flow_locks_held(), [] as Array[String], "no lock of this flow is held")
	_title_is_the_active_screen(opening, "after the reset")
	var pause: Node = opening.get_pause_menu()
	assert_false(pause.enabled, "the pause menu is disabled")
	assert_false(pause.can_open(), "and cannot open")
	await env.press(KEY_ESCAPE)
	assert_false(pause.is_open(), "Esc opens nothing over the title")
	assert_false(_tree().paused, "the tree is not paused")
	_free_orphan(fresh)
	_end_watch("mid-game reset")
	await d.finish()


func test_reset_after_the_meeting_when_the_flow_no_longer_holds_the_puppy() -> void:
	_begin_watch()
	var d := DayEnv.new()
	assert_true(await d.start(0), "started")
	var env: Env = d.env
	var opening: Node = env.main.get_opening()
	var old: DogController = env.puppy()
	assert_true(await env.walk_to(DayEnv.MEET_FRONT))
	await env.turn_toward(Vector2i.RIGHT)
	await env.talk(2)
	assert_true(await env.wait_until(func() -> bool: return not opening.get("_own_hold")), "the meeting gave the puppy back")
	assert_false(old.is_held())
	# A hold that is NOT the flow's (an outside caller's) must be left alone by a reset.
	old.hold()
	opening.reset_for_title(old)
	assert_true(old.is_held(), "a hold the flow did not take is not released")
	old.release()
	_end_watch("after the meeting")
	await d.finish()


func test_reset_while_the_intro_is_open_pops_the_opening_lock_and_the_old_begin_game_does_nothing_when_it_resumes() -> void:
	_begin_watch()
	var env := Env.new()
	var started: Array = []
	assert_true(await env.boot(func(m: Main) -> void:
		m.start_mode = Main.StartMode.MENU
		m.game_started.connect(func(ok: bool) -> void: started.append(ok))), "booted")
	var opening: Node = env.main.get_opening()
	opening.picker = func(_count: int) -> int: return 0
	await env.frames(1)
	await env.press(KEY_ENTER)  # New Game
	await env.press(KEY_UP)
	await env.press(KEY_ENTER)  # the name
	await env.press(KEY_UP)
	await env.press(KEY_ENTER)  # the puppy: begin_game runs
	assert_true(await env.wait_until(func() -> bool: return env.ui.is_dialogue_open()), "the intro opened")
	assert_has(GameState.get_input_lock_reasons(), "opening", "the opening lock is held")
	assert_true(opening.get("_beginning"))
	var old: DogController = env.puppy()
	assert_true(opening.get("_own_hold") and old.is_held(), "the puppy is held")
	var titles: Array = _counter(opening.title_shown)
	opening.reset_for_title(old)
	assert_eq(titles[0], 1, "title_shown once")
	assert_false(GameState.get_input_lock_reasons().has("opening"), "the opening lock was popped")
	assert_false(opening.get("_beginning"))
	assert_false(opening.get("_own_hold"))
	assert_false(old.is_held(), "the hold was released")
	assert_false(opening.get_pause_menu().enabled)
	_title_is_the_active_screen(opening, "right after the reset")
	# The intro dialogue is still the UI's: end it. The old begin_game resumes and must do nothing. (Test shortcut: a key press
	# would reach the title's list first, as the title is a menu over an open dialogue, which Main's return never allows.)
	var guard: int = 0
	while env.ui.is_dialogue_open() and guard < 12:
		env.ui.advance()
		await env.frames(2)
		guard += 1
	assert_false(env.ui.is_dialogue_open(), "the intro ended")
	await env.frames(20)
	assert_eq(started, [] as Array, "game_started was never emitted for the abandoned game")
	assert_false(opening.get_pause_menu().enabled, "the pause menu stayed disabled")
	assert_eq(_flow_locks_held(), [] as Array[String], "no flow lock")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "no lock at all")
	_title_is_the_active_screen(opening, "after the abandoned intro")
	_end_watch("intro")
	await env.free_all()


func test_reset_in_the_middle_of_the_first_swap_leaves_nothing_of_that_game() -> void:
	_begin_watch()
	var env := Env.new()
	var started: Array = []
	assert_true(await env.boot(func(m: Main) -> void:
		m.start_mode = Main.StartMode.MENU
		m.game_started.connect(func(ok: bool) -> void: started.append(ok))), "booted")
	var opening: Node = env.main.get_opening()
	opening.picker = func(_count: int) -> int: return 0
	var dog: Node = opening.dog
	# The reset runs inside the swap itself (Events.scene_changed is emitted by go_to before it returns).
	Events.scene_changed.connect(func(_id: String) -> void: opening.reset_for_title(dog), CONNECT_ONE_SHOT)
	await env.frames(1)
	await env.press(KEY_ENTER)
	await env.press(KEY_UP)
	await env.press(KEY_ENTER)
	await env.press(KEY_UP)
	await env.press(KEY_ENTER)
	await env.frames(40)
	assert_eq(started, [] as Array, "no game_started, true or false")
	assert_false(env.ui.is_dialogue_open(), "the intro never played")
	assert_false(opening.get("_beginning"))
	assert_false(opening.get_pause_menu().enabled)
	assert_false(dog.is_held(), "the puppy was never held")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "no lock")
	_title_is_the_active_screen(opening, "after the swap reset")
	_end_watch("swap")
	await env.free_all()


func test_reset_during_creation_clears_the_screens_and_a_new_game_starts_creation_again() -> void:
	_begin_watch()
	var env := Env.new()
	assert_true(await env.boot(func(m: Main) -> void: m.start_mode = Main.StartMode.MENU), "booted")
	var opening: Node = env.main.get_opening()
	await env.frames(1)
	await env.press(KEY_ENTER)  # New Game
	assert_true(opening.get_character_screen() != null, "the character screen is up")
	assert_true(opening.get("_creation") != null)
	await env.press(KEY_UP)
	await env.press(KEY_ENTER)  # the name: the puppy screen follows
	assert_true(opening.get("_profile") != null, "the profile exists")
	assert_true(opening.get_screen() != null and opening.get_character_screen() == null, "the puppy screen is up")
	var titles: Array = _counter(opening.title_shown)
	opening.reset_for_title(env.puppy())
	assert_eq(titles[0], 1)
	assert_true(opening.get("_creation") == null and opening.get("_profile") == null and opening.get("_screen") == null, "creation state cleared")
	_title_is_the_active_screen(opening, "after the creation reset")
	await env.press(KEY_ENTER)  # New Game again
	assert_true(opening.get_character_screen() != null, "a New Game starts the creation again")
	_end_watch("creation")
	await env.free_all()


# --- panels and locks -----------------------------------------------------------------------------------------------------

func _credits_over_the_pause_menu(wipe_locks: bool, label: String) -> void:
	_begin_watch()
	var d := DayEnv.new()
	assert_true(await d.start(0), label + ": started")
	var env: Env = d.env
	var opening: Node = env.main.get_opening()
	var pause: Node = opening.get_pause_menu()
	await env.press(KEY_ESCAPE)
	assert_true(pause.is_open(), label + ": the pause menu opened")
	await env.press(KEY_DOWN)
	await env.press(KEY_DOWN)
	await env.press(KEY_ENTER)  # Credits
	assert_true(opening.get_credits_panel() != null and opening.get_credits_panel().is_open(), label + ": the Credits panel is open")
	assert_true(_tree().paused, label + ": the tree is paused")
	assert_has(GameState.get_input_lock_reasons(), "credits")
	assert_has(GameState.get_input_lock_reasons(), "pause")
	if wipe_locks:
		GameState.new_game()  # Main's return does this before reset_for_title: every lock is gone, the panels are still open
		assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, label + ": new_game cleared the locks")
	var fresh: DogController = _make_dog(env)
	_orphans.append(fresh)
	opening.reset_for_title(fresh)
	assert_true(opening.get_credits_panel() == null, label + ": the Credits panel is closed and freed")
	assert_eq(opening.get("_credits_source"), "", label + ": its source is cleared")
	assert_false(pause.is_open(), label + ": the pause menu is closed")
	assert_false(_tree().paused, label + ": the tree is not paused")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, label + ": no lock remains")
	assert_false(pause.enabled, label + ": disabled")
	_title_is_the_active_screen(opening, label)
	await env.frames(3)
	_free_orphan(fresh)
	_end_watch(label)
	await d.finish()


func test_reset_with_credits_open_over_the_pause_menu_closes_both_and_pops_each_lock_once() -> void:
	await _credits_over_the_pause_menu(false, "credits over pause")


func test_reset_after_new_game_already_cleared_the_locks_pops_nothing_that_is_not_held() -> void:
	await _credits_over_the_pause_menu(true, "credits over pause, locks already cleared")


func test_reset_with_settings_or_credits_open_on_the_title_leaves_the_audio_alone() -> void:
	_begin_watch()
	var env := Env.new()
	var path: String = "user://opening_reset_audio_%d.cfg" % Time.get_ticks_usec()
	assert_true(await env.boot(func(m: Main) -> void:
		m.start_mode = Main.StartMode.MENU
		m.audio_settings_path = path), "booted")
	var opening: Node = env.main.get_opening()
	var director: Node = env.main.get_audio_director()
	assert_true(director != null and opening.audio == director, "the flow holds the audio director")
	var music: int = AudioServer.get_bus_index("Music")
	var original_db: float = AudioServer.get_bus_volume_db(music)
	AudioServer.set_bus_volume_db(music, -13.0)  # a non-default volume that must survive
	var levels: Array = [director.get_level("music"), director.get_level("sfx")]
	var buses: Dictionary = _bus_state()
	var titles: Array = _counter(opening.title_shown)
	await env.frames(1)
	await env.press(KEY_DOWN)  # past the greyed Continue
	await env.press(KEY_ENTER)  # Settings
	var panel: Node = opening.get_settings_panel()
	assert_true(panel != null and panel.is_open(), "Settings is open")
	assert_has(GameState.get_input_lock_reasons(), "settings")
	assert_false(opening.get_title().list.active, "the title stopped reading keys")
	opening.reset_for_title(env.puppy())
	assert_true(opening.get_settings_panel() == null, "the Settings panel is closed")
	assert_false(GameState.get_input_lock_reasons().has("settings"), "its lock was popped")
	assert_eq(titles[0], 1, "title_shown once")
	_title_is_the_active_screen(opening, "after the settings reset")
	assert_true(opening.open_credits("title"), "Credits opens on the title")
	assert_has(GameState.get_input_lock_reasons(), "credits")
	opening.reset_for_title(env.puppy())
	assert_true(opening.get_credits_panel() == null, "the Credits panel is closed")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "no lock")
	_title_is_the_active_screen(opening, "after the credits reset")
	assert_true(opening.audio == director, "the audio node is still the flow's")
	assert_eq([director.get_level("music"), director.get_level("sfx")], levels, "the volume settings are unchanged")
	assert_eq(_bus_state(), buses, "no bus volume or mute changed")
	AudioServer.set_bus_volume_db(music, original_db)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	_end_watch("title panels")
	await env.free_all()


# --- the goal coroutine ---------------------------------------------------------------------------------------------------

## Day-1 flags set and the leash attached (a setup shortcut), then the last home dialogue "ends" through the real signal. The
## flow starts its goal line: the lock is held and a coroutine waits a frame. With `reset`, the flow is reset in that frame.
func _goal_case(reset: bool, label: String) -> void:
	_begin_watch()
	var d := DayEnv.new()
	assert_true(await d.start(0), label + ": started")
	var env: Env = d.env
	var opening: Node = env.main.get_opening()
	GameState.set_flag("day1.met_puppy", true)
	GameState.set_flag("day1.fed_puppy", true)
	GameState.set_flag(Leash.COLLECTED_FLAG, true)
	Leash.attach()
	assert_true(HomeProgress.goal_ready(), label + ": the goal is ready")
	Events.dialogue_ended.emit("house.food_bowl")
	assert_true(opening.get("_goal_running"), label + ": the goal flow started")
	assert_has(GameState.get_input_lock_reasons(), "opening_goal", label + ": it holds its lock")
	if reset:
		opening.reset_for_title(env.puppy())
		assert_false(opening.get("_goal_running"), label + ": _goal_running cleared")
		assert_false(GameState.get_input_lock_reasons().has("opening_goal"), label + ": its lock was popped")
		await env.frames(10)
		assert_false(GameState.get_flag(HomeProgress.GOAL_GIVEN_FLAG, false) == true, label + ": the goal line was never marked given")
		assert_false(env.ui.is_dialogue_open(), label + ": the goal line never played")
		assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, label + ": no lock came back")
	else:
		assert_true(await env.wait_until(func() -> bool: return env.ui.is_dialogue_open()), label + ": the goal line plays when nothing resets")
		assert_eq(env.ui.get_dialogue_id(), "opening.goal")
		assert_true(await env.finish_dialogue())
		assert_true(GameState.get_flag(HomeProgress.GOAL_GIVEN_FLAG, false) == true, label + ": and is marked given")
		assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	_end_watch(label)
	await d.finish()


func test_control_the_goal_line_plays_without_a_reset() -> void:
	await _goal_case(false, "control")


func test_a_goal_coroutine_waiting_from_the_old_game_does_nothing_after_a_reset() -> void:
	await _goal_case(true, "goal after reset")


# --- tolerance ------------------------------------------------------------------------------------------------------------

func test_a_null_new_puppy_and_repeated_resets_are_tolerated_at_any_time() -> void:
	_begin_watch()
	var env := Env.new()
	var started: Array = []
	assert_true(await env.boot(func(m: Main) -> void:
		m.start_mode = Main.StartMode.MENU
		m.game_started.connect(func(ok: bool) -> void: started.append(ok))), "booted")
	var opening: Node = env.main.get_opening()
	var titles: Array = _counter(opening.title_shown)
	opening.reset_for_title(null)  # straight after boot, with the title already up
	assert_true(opening.dog == null, "the puppy is null")
	assert_eq(titles[0], 1, "one title_shown per reset")
	opening.reset_for_title(null)
	assert_eq(titles[0], 2)
	_title_is_the_active_screen(opening, "after two null resets")
	assert_eq(started, [] as Array, "never game_started")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	_end_watch("null")
	await env.free_all()


func test_an_old_puppy_freed_before_the_reset_is_tolerated() -> void:
	_begin_watch()
	var d := DayEnv.new()
	assert_true(await d.start(0), "started")
	var env: Env = d.env
	var opening: Node = env.main.get_opening()
	var old: DogController = env.puppy()
	assert_true(opening.get("_own_hold"), "the flow holds the old puppy")
	old.detach_from_player()
	if old.get_parent() != null:
		old.get_parent().remove_child(old)
	old.free()  # the caller freed it first
	var fresh: DogController = _make_dog(env)
	_orphans.append(fresh)
	env.main.set("_puppy", fresh)  # what T17 does, so nothing in Main points at the freed node
	opening.reset_for_title(fresh)
	assert_false(opening.get("_own_hold"), "_own_hold cleared without touching the freed puppy")
	assert_true(opening.dog == fresh)
	assert_eq(_flow_locks_held(), [] as Array[String])
	_title_is_the_active_screen(opening, "after a freed old puppy")
	_free_orphan(fresh)
	_end_watch("freed old puppy")
	await d.finish()


# --- begin_game afterwards, with a NEW puppy ------------------------------------------------------------------------------

func test_a_new_game_after_a_reset_with_a_new_puppy_behaves_exactly_as_a_first_game() -> void:
	_begin_watch()
	var d := DayEnv.new()
	assert_true(await d.start(0), "game 1 started")
	var env: Env = d.env
	var opening: Node = env.main.get_opening()
	var db: ContentDB = ContentDB.load_default()
	var temperaments: Array = db.list_temperaments()
	var first_temperament: String = GameState.puppy.temperament_id
	assert_eq(first_temperament, str(temperaments[0]["id"]), "game 1: pick 0")
	assert_true(await d.play_opening(), "game 1: the opening ran to its end")
	var music: int = AudioServer.get_bus_index("Music")
	var original_db: float = AudioServer.get_bus_volume_db(music)
	AudioServer.set_bus_volume_db(music, -9.0)
	var buses: Dictionary = _bus_state()
	var titles: Array = _counter(opening.title_shown)
	var old: DogController = env.puppy()
	var back: Dictionary = await _return_to_title(env)
	assert_true(back["ok"], "the router reset ran")
	var fresh: DogController = back["fresh"]
	assert_eq(titles[0], 1, "title_shown exactly once by the return")
	assert_false(back["held_after"], "the old puppy was not left held")
	assert_false(is_instance_valid(old), "the old puppy is gone")
	assert_true(opening.dog == fresh, "the flow took the new puppy")
	_title_is_the_active_screen(opening, "after the return")
	assert_false(opening.get_pause_menu().enabled, "the pause menu is disabled")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "no lock after the return")
	assert_false(GameState.get_flag("day1.met_puppy", false) == true, "the first game's flags are gone")
	# A New Game with a DIFFERENT temperament pick.
	var picks: Array = []
	opening.picker = func(count: int) -> int:
		picks.append(count)
		return 2
	await env.press(KEY_ENTER)
	await env.press(KEY_UP)
	await env.press(KEY_ENTER)
	await env.press(KEY_UP)
	await env.press(KEY_ENTER)
	assert_true(await env.wait_until(func() -> bool: return env.ui.is_dialogue_open()), "game 2: the intro opened")
	assert_has(GameState.get_input_lock_reasons(), "opening", "game 2: the opening lock is held during the intro")
	assert_true(await env.finish_dialogue(), "game 2: the intro ended")
	assert_true(await env.wait_until(func() -> bool: return d.start_log["started"].size() == 2), "game 2: game_started fired")
	assert_eq(d.start_log["started"], [true, true], "game_started(true) for each game")
	assert_eq(picks, [3], "the picker was offered the three temperaments")
	assert_eq(GameState.puppy.temperament_id, str(temperaments[2]["id"]), "game 2: the new temperament")
	assert_true(GameState.puppy.temperament_id != first_temperament, "different from game 1")
	assert_eq(env.scene_id(), "house", "game 2 is in the house")
	assert_true(fresh.is_inside_tree(), "the new puppy joined the world")
	assert_true(opening.get("_own_hold") and fresh.is_held() and opening.is_holding_puppy(), "the new puppy is held by the opening")
	assert_true(FirstMeeting.find_on(fresh) != null, "with its first-meeting target")
	assert_true(opening.get_pause_menu().enabled, "the pause menu is enabled again")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "no lock after the intro")
	# The gates arm and hold.
	var gates: HomeGates = opening.get_gates()
	assert_true(gates.is_armed() and not gates.is_active(), "the gate is armed")
	assert_true(await env.walk_to(DayEnv.HOUSE_ABOVE_DOOR), "game 2: to the cell above the door")
	Input.action_press(&"move_down")
	assert_true(await env.wait_until(func() -> bool: return env.ui.is_dialogue_open()), "game 2: the gate hint opened")
	Input.action_release(&"move_down")
	assert_eq(env.ui.get_dialogue_id(), HINT_MEET, "the meeting hint, as in a first game")
	assert_has(GameState.get_input_lock_reasons(), HomeGates.LOCK_GATE)
	assert_true(await env.finish_dialogue(), "the hint closed")
	await env.wait_until(func() -> bool: return not gates.is_active() and not env.player.get_mover().is_moving())
	assert_eq(env.scene_id(), "house", "never left")
	assert_eq(env.player_cell(), DayEnv.HOUSE_ABOVE_DOOR, "stepped back inside")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "no stuck lock")
	# The goal flow: the whole real opening again, ending with the goal line.
	assert_true(await d.play_opening(), "game 2: met, fed, leash, attached and the goal line given")
	assert_false(opening.get("_own_hold"), "the meeting gave the puppy back")
	assert_false(fresh.is_held())
	assert_true(FirstMeeting.find_on(fresh) == null, "the target is gone")
	assert_false(opening.get("_goal_running"))
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "no lock at the end of game 2")
	# Pause works in game 2.
	await env.press(KEY_ESCAPE)
	assert_true(opening.get_pause_menu().is_open(), "the pause menu opens in game 2")
	await env.press(KEY_ESCAPE)
	assert_false(opening.get_pause_menu().is_open())
	assert_eq(_bus_state(), buses, "no bus volume or mute changed across the whole cycle")
	AudioServer.set_bus_volume_db(music, original_db)
	_end_watch("two games")
	assert_eq(d.errors.errors, [] as Array[String], "DayEnv's log saw no error either")
	await d.finish()

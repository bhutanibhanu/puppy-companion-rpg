## day-flow T17: `Main.return_to_title()` / `request_return_to_title()`, the two signals, the puppy replacement, the end-card
## wiring and `DayFlow.reset()` on the REAL Main (MENU mode, a fresh router and UI, real key events; tests/day/day_env.gd wraps
## tests/opening/opening_env.gd). Refusals: QUICK mode, no game running, a dialogue open, a choice open, the pause menu open, a
## transition running, a second call while one runs. Each returns false, emits neither signal and changes nothing (node identity and
## a GameState.to_dict() comparison). The full sequence: a fake listener records the state at each signal (returning: the world and
## the puppy intact; returned: the title up, no world, GameState fresh, the puppy a NEW persistent node and the old one freed).
## Locks, the overlay, "Back to the menu" on the real card with real keys, DayFlow.reset() with and without a card, and audio
## (the real AudioDirector Main installs: home music back, gameplay sounds disarmed and re-armed by the next game_started, no new
## connection on Main or Events, bus volumes unchanged; the settings file is a temp path).
## Test-setup shortcuts, named where used: `day.finish_confirmed.emit()` stands in for the prompt's "Yes" (the prompt is tested in
## tests/day); the card test points DayFlow.show_card at Main's real `_show_end_card`; one refusal sets Main's private `_returning`
## to stand for "a return already runs" while a real card key is pressed. Nothing here pops, pushes or edits a lock by hand.
extends "res://tests/test_case.gd"

const DayEnv := preload("res://tests/day/day_env.gd")
const Env := preload("res://tests/opening/opening_env.gd")
const Main := preload("res://scripts/core/main.gd")
const DogController := preload("res://scripts/puppy/dog_controller.gd")
const EndCard := preload("res://scripts/day/end_card.gd")
const DayFlow := preload("res://scripts/day/day_flow.gd")

const NO_LOCKS: PackedStringArray = []
const GAMEPLAY: PackedStringArray = ["interact", "good", "encounter_done", "door", "step_wood", "step_grass"]
const BUDGET_MS: int = 6000

var _settings_paths: Array[String] = []


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


## The real game started (MENU, temperament pick 0), with a temp audio settings file and DayEnv's error logger. `configure`
## (optional, takes the Main) runs before Main enters the tree; `at_title` (optional, takes the DayEnv) runs once the title
## is up, before any key is pressed.
func _start(configure: Callable = Callable(), at_title: Callable = Callable()) -> DayEnv:
	var d := DayEnv.new()
	OS.add_logger(d.errors)
	d.log_path = "user://t17_playtime_%d.log" % Time.get_ticks_usec()
	var settings: String = "user://t17_settings_%d.cfg" % Time.get_ticks_usec()
	_settings_paths.append(settings)
	d.start_log = await d.env.start_game(0, func(m: Main) -> void:
		m.audio_settings_path = settings
		if configure.is_valid():
			configure.call(m), func() -> void:
		var day: DayFlow = d.env.main.get_day_flow()
		day.playtime_log_path = d.log_path
		day.show_card = d._show_card
		if at_title.is_valid():
			at_title.call(d))
	assert_true(d.start_log.get("ok", false) == true, "the game started")
	return d


func _finish(d: DayEnv, label: String) -> void:
	assert_eq(d.errors.errors, [] as Array[String], label + ": no push_error and no SCRIPT ERROR")
	await d.finish()
	for path: String in _settings_paths:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	_settings_paths.clear()


## What a refusal must leave alone.
func _snap(d: DayEnv) -> Dictionary:
	var router: Node = d.env.router
	return {
		"state": GameState.to_dict(),
		"locks": GameState.get_input_lock_reasons(),
		"puppy": d.main().get_puppy(),
		"world": router.get_world(),
		"player": router.get_player(),
		"scene": router.get_current_scene_id(),
		"persistent": router.get_persistent_actors(),
		"returning": d.main().is_returning_to_title(),
	}


## Records both signals with the state at the moment each fired.
func _record(d: DayEnv) -> Dictionary:
	var rec: Dictionary = {"events": [] as Array[String], "at": {}}
	var main: Main = d.main()
	var env: Env = d.env
	main.returning_to_title.connect(func() -> void:
		rec["events"].append("returning")
		rec["at"]["returning"] = _state_now(d))
	main.returned_to_title.connect(func() -> void:
		rec["events"].append("returned")
		rec["at"]["returned"] = _state_now(d))
	return rec


func _state_now(d: DayEnv) -> Dictionary:
	var env: Env = d.env
	var main: Main = d.main()
	var puppy: DogController = main.get_puppy()
	var title: Node = main.get_opening().get_title()
	var title_visible: bool = false
	if title != null:
		title_visible = (title.get_parent().get_parent() as CanvasLayer).visible
	return {
		"world_alive": env.router.get_world() != null,
		"scene": env.router.get_current_scene_id(),
		"puppy": puppy,
		"puppy_id": puppy.get_instance_id() if puppy != null else 0,
		"puppy_in_tree": puppy != null and puppy.is_inside_tree(),
		"persistent": puppy != null and env.router.get_persistent_actors().has(puppy),
		"met": GameState.get_flag("day1.met_puppy", false),
		"phase": GameState.world_phase,
		"locks": GameState.get_input_lock_reasons(),
		"title_visible": title_visible,
		"transitioning": env.router.is_transitioning(),
		"fade": env.router.get_fade_alpha(),
		"opening_dog": main.get_opening().dog,
		"overlay_puppy": main.get_overlay().puppy if main.get_overlay() != null else null,
	}


func _assert_refused(d: DayEnv, label: String) -> void:
	var main: Main = d.main()
	var rec: Dictionary = _record(d)
	var before: Dictionary = _snap(d)
	assert_false(main.can_return_to_title(), label + ": can_return_to_title is false")
	assert_false(await main.return_to_title(), label + ": return_to_title refuses")
	assert_false(main.request_return_to_title(), label + ": request_return_to_title refuses")
	assert_eq(rec["events"], [] as Array[String], label + ": neither signal")
	assert_eq(_snap(d), before, label + ": GameState, locks, puppy, world and player are identical")
	assert_false(GameState.get_input_lock_reasons().has("returning"), label + ": no `returning` lock")


# --- Refusals -----------------------------------------------------------------------------------------------------------

func test_quick_mode_refuses() -> void:
	var env := Env.new()
	assert_true(await env.boot(func(m: Main) -> void: m.start_mode = Main.StartMode.QUICK), "QUICK booted")
	assert_true(await env.wait_until(func() -> bool: return env.main.get_puppy().is_inside_tree()), "the game is running in the house")
	var puppy: DogController = env.main.get_puppy()
	var before: Dictionary = GameState.to_dict()
	var fired: Array = [0]
	env.main.returning_to_title.connect(func() -> void: fired[0] += 1)
	env.main.returned_to_title.connect(func() -> void: fired[0] += 1)
	assert_true(env.main.get_opening() == null, "QUICK has no opening flow")
	assert_false(env.main.can_return_to_title(), "can_return_to_title")
	assert_false(await env.main.return_to_title(), "return_to_title refuses in QUICK")
	assert_false(env.main.request_return_to_title(), "request refuses in QUICK")
	assert_eq(fired[0], 0, "no signal")
	assert_eq(GameState.to_dict(), before, "GameState unchanged")
	assert_true(env.main.get_puppy() == puppy and puppy.is_inside_tree(), "the same puppy, still in the world")
	assert_true(env.router.get_world() != null, "the world is still there")
	await env.free_all()


func test_no_game_running_refuses_at_the_title() -> void:
	var d := DayEnv.new()
	OS.add_logger(d.errors)
	assert_true(await d.env.boot(func(m: Main) -> void: m.start_mode = Main.StartMode.MENU), "MENU booted to the title")
	var puppy: DogController = d.main().get_puppy()
	var rec: Dictionary = _record(d)
	var before: Dictionary = _snap(d)
	assert_false(await d.main().return_to_title(), "no game has started: refused")
	assert_false(d.main().request_return_to_title(), "request refused")
	assert_eq(rec["events"], [] as Array[String], "no signal")
	assert_eq(_snap(d), before, "nothing changed")
	assert_true(d.main().get_puppy() == puppy, "the same puppy")
	assert_eq(d.errors.errors, [] as Array[String], "no error")
	await d.finish()


func test_a_dialogue_open_refuses_and_the_return_works_once_it_closed() -> void:
	var d := await _start()
	d.ui().say("", "A held line.", "t17.dialogue")
	assert_true(await d.env.wait_until(func() -> bool: return d.ui().is_dialogue_open()), "a dialogue is open")
	await _assert_refused(d, "dialogue open")
	assert_true(await d.env.finish_dialogue(), "the line was dismissed")
	assert_true(d.main().can_return_to_title(), "allowed again once it closed")
	await _finish(d, "dialogue")


func test_a_choice_open_refuses() -> void:
	var d := await _start()
	d.ui().choose(PackedStringArray(["One", "Two"]), true)
	assert_true(await d.env.wait_until(func() -> bool: return d.ui().is_choice_open()), "a choice is open")
	await _assert_refused(d, "choice open")
	await d.env.frames(3)  # the UI ignores input in the frame a menu opened
	d.ui().handle_action(&"cancel")
	assert_true(await d.env.wait_until(func() -> bool: return not d.ui().is_choice_open()), "the choice was cancelled")
	assert_true(d.main().can_return_to_title(), "allowed again")
	await _finish(d, "choice")


func test_the_pause_menu_open_refuses() -> void:
	var d := await _start()
	var pause: Node = d.pause_menu()
	assert_true(pause.open(), "the pause menu opened")
	await _assert_refused(d, "pause open")
	pause.close()
	assert_true(d.main().can_return_to_title(), "allowed again once it closed")
	await _finish(d, "pause")


func test_a_transition_running_refuses() -> void:
	var d := await _start()
	var router: Node = d.env.router
	router.go_to("house", "start")  # a swap, not awaited: the router is transitioning until it ends
	assert_true(router.is_transitioning(), "a transition is running")
	await _assert_refused(d, "transition running")
	assert_true(await d.env.wait_until(func() -> bool: return not router.is_transitioning()), "the swap ended")
	assert_true(d.main().can_return_to_title(), "allowed again")
	await _finish(d, "transition")


func test_a_second_call_while_one_runs_refuses_and_exactly_one_return_happens() -> void:
	var d := await _start()
	var rec: Dictionary = _record(d)
	var main: Main = d.main()
	assert_true(main.request_return_to_title(), "the request is accepted")
	assert_true(main.is_returning_to_title(), "a return is running at once (synchronously)")
	assert_eq(rec["events"], ["returning"] as Array[String], "returning_to_title fired inside the request")
	assert_has(GameState.get_input_lock_reasons(), "returning", "the lock is held while it runs")
	assert_false(main.request_return_to_title(), "a second request while one runs: refused")
	assert_false(await main.return_to_title(), "a second return_to_title while one runs: refused")
	assert_eq(rec["events"], ["returning"] as Array[String], "the refusals emitted nothing")
	assert_true(await d.env.wait_until(func() -> bool: return rec["events"].size() == 2), "the return finished")
	assert_eq(rec["events"], ["returning", "returned"] as Array[String], "each signal exactly once, in order")
	await d.env.frames(3)
	assert_eq(rec["events"].size(), 2, "and nothing more later")
	assert_false(main.is_returning_to_title(), "no return is running any more")
	assert_false(main.request_return_to_title(), "the game is over: a new request is refused (no game running)")
	await _finish(d, "second call")


# --- The full sequence -------------------------------------------------------------------------------------------------

func test_the_full_sequence_after_the_opening() -> void:
	var d := await _start(func(m: Main) -> void: m.user_args = PackedStringArray(["--debug-overlay"]))
	var main: Main = d.main()
	assert_true(await d.play_opening(), "the opening was played with real keys")
	var old: DogController = main.get_puppy()
	var old_ref: WeakRef = weakref(old)
	var old_id: int = old.get_instance_id()
	var overlay: Node = main.get_overlay()
	assert_true(overlay != null and overlay.puppy == old, "the overlay exists and points at the puppy")
	var rec: Dictionary = _record(d)
	assert_true(old.is_inside_tree(), "the puppy is in the world")
	assert_true(await main.return_to_title(), "return_to_title returns true")
	assert_eq(rec["events"], ["returning", "returned"] as Array[String], "each signal exactly once, in order")
	var first: Dictionary = rec["at"]["returning"]
	assert_true(first["world_alive"] and first["scene"] == "house", "returning: the world is still there")
	assert_true(first["puppy_id"] == old_id and first["puppy_in_tree"], "returning: the old puppy is intact and in the tree")
	assert_eq(first["met"], true, "returning: GameState still holds the game")
	assert_true(first["locks"].is_empty(), "returning: the signal fires before the lock is taken (%s)" % [first["locks"]])
	var last: Dictionary = rec["at"]["returned"]
	assert_true(not last["world_alive"] and last["scene"] == "", "returned: no world and no scene id")
	assert_eq(last["met"], false, "returned: GameState is fresh")
	assert_eq(last["phase"], "FIRST_EXIT", "returned: the world phase is the default")
	assert_true(last["title_visible"], "returned: the title is up")
	assert_false(last["transitioning"], "returned: the router is idle (after the fade-in)")
	assert_eq(last["fade"], 0.0, "returned: the screen is faded in")
	assert_eq(last["locks"], NO_LOCKS, "returned: no lock is held (`returning` popped, nothing leaked)")
	assert_true(last["puppy"] != null and last["puppy_id"] != old_id, "returned: the puppy is a NEW node")
	assert_false(last["puppy_in_tree"], "returned: the new puppy waits outside the tree, as at boot")
	assert_true(last["persistent"], "returned: the new puppy is attached (a persistent actor) on the router")
	assert_true(last["opening_dog"] == last["puppy"], "returned: the opening flow holds the new puppy")
	assert_true(last["overlay_puppy"] == last["puppy"], "returned: the overlay points at the new puppy")
	assert_true(old_ref.get_ref() == null, "the old puppy node was freed")
	assert_eq(d.env.router.get_persistent_actors().size(), 1, "exactly one persistent actor (the new puppy, not the old one)")
	assert_true(main.get_puppy() == last["puppy"], "get_puppy() is the new node")
	assert_true(main.get_day_flow().puppy_getter.call() == last["puppy"], "DayFlow asks Main.get_puppy lazily")
	assert_true(main.get_encounter_director().call("_puppy") == last["puppy"], "the EncounterDirector resolves Main.get_puppy lazily")
	assert_false(main.get_opening().get_pause_menu().enabled, "the pause menu is disabled at the title")
	assert_false(main.can_return_to_title(), "no game is running now")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "no lock after the return")
	await _finish(d, "full sequence")


func test_request_return_to_title_runs_the_same_sequence() -> void:
	var d := await _start()
	var main: Main = d.main()
	var old: DogController = main.get_puppy()
	var rec: Dictionary = _record(d)
	assert_true(main.request_return_to_title(), "accepted")
	assert_true(await d.env.wait_until(func() -> bool: return rec["events"].size() == 2), "returned")
	assert_eq(rec["events"], ["returning", "returned"] as Array[String], "once each, in order")
	assert_true(not is_instance_valid(old) and main.get_puppy() != null, "a new puppy, the old one freed")
	assert_true(rec["at"]["returned"]["title_visible"], "the title is up")
	await _finish(d, "request")


# --- DayFlow.reset and the card --------------------------------------------------------------------------------------------

## Starts the confirmed sequence with Main's real card hand-off and waits for the real card (narration dismissed with E).
func _real_card(d: DayEnv) -> EndCard:
	var main: Main = d.main()
	main.get_day_flow().show_card = main._show_end_card
	main.get_day_flow().finish_confirmed.emit()  # stands in for the prompt's "Yes" (tested in tests/day)
	var deadline: int = Time.get_ticks_msec() + 20000
	var card: EndCard = null
	while card == null and Time.get_ticks_msec() < deadline:
		await d.env.frames(1)
		if d.ui().is_dialogue_open() and d.ui().get_dialogue_id() == DayFlow.NARRATION_DIALOGUE_ID:
			await d.env.press(KEY_E)
		for child: Node in main.get_children():
			if child is EndCard and (child as EndCard).is_open():
				card = child
	return card


## reflection-m2: DayFlow now gives the real card its pages, so Continue walks through them (two presses per page: the first
## completes a reveal) before the Thanks beat, whose entries are guarded for a moment. `tick` stands in for the elapsed time.
func _to_thanks(d: DayEnv, card: EndCard) -> void:
	var presses: int = 0
	while card.get_beat() == 1 and presses < 20:
		presses += 1
		card.tick(0.5)
		await d.env.press(KEY_ENTER)
	card.tick(0.5)


func test_day_flow_reset_frees_the_card_pops_its_lock_and_changes_the_serial() -> void:
	var d := await _start()
	var card: EndCard = await _real_card(d)
	assert_true(card != null, "the real card is up")
	if card == null:
		await _finish(d, "reset with card")
		return
	var day: DayFlow = d.main().get_day_flow()
	var serial: int = day.get_session_serial()
	var clock: Object = day.get_clock()
	assert_has(GameState.get_input_lock_reasons(), "day_end", "the card holds day_end")
	assert_false(GameState.get_input_lock_reasons().has("day_finish"), "day_finish was popped after the hand-off")
	day.reset()
	assert_true(day.get_session_serial() != serial, "the serial changed")
	assert_true(day.get_clock() != clock, "a new clock")
	assert_false(card.is_open(), "the card closed at once")
	assert_false(GameState.get_input_lock_reasons().has("day_end"), "day_end was popped (once)")
	await d.env.frames(2)
	assert_false(is_instance_valid(card), "the card was freed")
	day.reset()  # again, with no card: nothing breaks
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "no lock is held")
	await _finish(d, "reset with card")


func test_day_flow_reset_without_a_card_changes_the_serial_and_is_safe_repeatedly() -> void:
	var d := await _start()
	var day: DayFlow = d.main().get_day_flow()
	var serial: int = day.get_session_serial()
	var clock: Object = day.get_clock()
	var locks: PackedStringArray = GameState.get_input_lock_reasons()
	day.reset()
	assert_true(day.get_session_serial() != serial, "the serial changed")
	assert_true(day.get_clock() != clock, "the clock was replaced")
	assert_false(day.is_finish_running(), "no sequence")
	assert_eq(GameState.get_input_lock_reasons(), locks, "no lock changed")
	day.reset()
	day.reset()
	await _finish(d, "reset without card")


func test_a_reset_from_inside_the_cards_own_callback_is_safe() -> void:
	var d := await _start()
	var main: Main = d.main()
	var day: DayFlow = main.get_day_flow()
	day.show_card = func(title: String, lines: Array[String]) -> EndCard:
		var card := EndCard.new()
		main.add_child(card)
		card.show(title, lines, {
			"return_to_title": func() -> bool:
				day.reset()  # frees the card from inside its own callback
				return false,
			"quit": func() -> void: d.quit_calls += 1,
			"ui": d.ui(),
		})
		return card
	day.finish_confirmed.emit()
	var deadline: int = Time.get_ticks_msec() + 20000
	var card: EndCard = null
	while card == null and Time.get_ticks_msec() < deadline:
		await d.env.frames(1)
		if d.ui().is_dialogue_open() and d.ui().get_dialogue_id() == DayFlow.NARRATION_DIALOGUE_ID:
			await d.env.press(KEY_E)
		for child: Node in main.get_children():
			if child is EndCard and (child as EndCard).is_open():
				card = child
	assert_true(card != null, "the card is up")
	if card != null:
		await _to_thanks(d, card)  # Continue through the pages
		await d.env.press(KEY_ENTER)  # Back to the menu: the callable resets DayFlow, which closes this very card
		assert_false(card.is_open() if is_instance_valid(card) else false, "the card closed")
		await d.env.frames(3)
		assert_false(is_instance_valid(card), "and was freed afterwards")
	assert_false(GameState.get_input_lock_reasons().has("day_end"), "the lock is gone")
	assert_eq(d.quit_calls, 0, "nothing quit")
	await _finish(d, "reset inside the callback")


func test_back_to_the_menu_on_the_real_card_goes_through_request_return_to_title() -> void:
	var d := await _start()
	var main: Main = d.main()
	var rec: Dictionary = _record(d)
	var old: DogController = main.get_puppy()
	var card: EndCard = await _real_card(d)
	assert_true(card != null, "the real card is up")
	if card == null:
		await _finish(d, "card")
		return
	assert_eq(card.get_beat(), 1, "beat 1")
	await _to_thanks(d, card)  # Continue through the pages
	assert_eq(card.get_beat(), 2, "beat 2")
	assert_eq(card.get_list().get_current_id(), "back", "the cursor is on Back to the menu")
	# A return that "already runs" makes the request refuse: the card stays up with its toast (test-setup shortcut).
	main.set("_returning", true)
	await d.env.press(KEY_ENTER)
	assert_true(card.is_open(), "refused: the card stays up")
	assert_true(d.ui().is_toast_visible(), "refused: a toast says so")
	assert_has(GameState.get_input_lock_reasons(), "day_end", "refused: the lock is unchanged")
	assert_eq(rec["events"], [] as Array[String], "refused: no signal")
	main.set("_returning", false)
	await d.env.press(KEY_ENTER)  # Back to the menu again: accepted
	assert_true(await d.env.wait_until(func() -> bool: return rec["events"].size() == 2), "the return ran")
	assert_eq(rec["events"], ["returning", "returned"] as Array[String], "once each")
	await d.env.frames(3)
	assert_false(is_instance_valid(card), "the card freed itself")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "no lock left (day_end, returning, scene_transition)")
	assert_true(not is_instance_valid(old) and main.get_puppy() != null, "a new puppy, the old one freed")
	assert_eq(d.quit_calls, 0, "nothing quit")
	await _finish(d, "card")


# --- Audio and connections ---------------------------------------------------------------------------------------------------

func _events_counts() -> Dictionary:
	var out: Dictionary = {}
	for sig: Dictionary in (Events.get_script() as Script).get_script_signal_list():
		out[sig["name"]] = Signal(Events, sig["name"]).get_connections().size()
	return out


func _main_counts(main: Main) -> Dictionary:
	var out: Dictionary = {}
	for sig: Dictionary in (main.get_script() as Script).get_script_signal_list():
		out[sig["name"]] = Signal(main, sig["name"]).get_connections().size()
	return out


func _bus_state() -> Dictionary:
	var out: Dictionary = {}
	for i: int in AudioServer.bus_count:
		out[AudioServer.get_bus_name(i)] = [AudioServer.get_bus_volume_db(i), AudioServer.is_bus_mute(i)]
	return out


func _gameplay_ids(director: Node) -> Array[String]:
	var out: Array[String] = []
	for entry: Dictionary in director.get_play_log():
		if GAMEPLAY.has(str(entry["id"])):
			out.append(str(entry["id"]))
	return out


func test_audio_goes_home_disarms_and_rearms_with_no_new_connection_and_the_volumes_unchanged() -> void:
	var at: Dictionary = {}
	var rec: Dictionary = {}
	var d := await _start(Callable(), func(started: DayEnv) -> void:
		rec.merge(_record(started))  # a fake audio listener on both signals, connected before the baseline
		at["main"] = _main_counts(started.main())
		at["events"] = _events_counts())
	var main: Main = d.main()
	var env: Env = d.env
	var director: Node = main.get_audio_director()
	assert_true(director != null and director.is_armed(), "game 1 armed the gameplay sounds")
	var music: int = AudioServer.get_bus_index("Music")
	var original_db: float = AudioServer.get_bus_volume_db(music)
	AudioServer.set_bus_volume_db(music, -11.0)  # a non-default volume that must survive
	var buses: Dictionary = _bus_state()
	var levels: Array = [director.get_level("music"), director.get_level("sfx")]
	var main_before: Dictionary = at["main"]
	var events_before: Dictionary = at["events"]
	assert_true(await main.return_to_title(), "the return ran")
	assert_eq(rec["events"], ["returning", "returned"] as Array[String], "the listener saw each signal once")
	assert_false(director.is_armed(), "the gameplay sounds are disarmed at the title")
	assert_eq(director.get_current_music(), "home", "the home music is the current music")
	assert_true(director.get_music_player().playing, "and it is playing")
	director.clear_play_log()
	assert_eq(_main_counts(main), main_before, "no connection was added to any of Main's signals (same as at the first title)")
	assert_eq(_events_counts(), events_before, "every Events signal has the connection count it had at the first title")
	assert_eq(_bus_state(), buses, "bus volumes and mutes unchanged by the return")
	assert_eq([director.get_level("music"), director.get_level("sfx")], levels, "the director's levels unchanged")
	# A fresh New Game, by real keys, arms the sounds again on game_started.
	main.get_opening().picker = func(_count: int) -> int: return 2
	env.puppy().get_mover().step_time = Env.STEP
	await env.press(KEY_ENTER)  # New Game
	await env.press(KEY_UP)
	await env.press(KEY_ENTER)
	await env.press(KEY_UP)
	await env.press(KEY_ENTER)
	assert_true(await env.wait_until(func() -> bool: return env.ui.is_dialogue_open()), "game 2: the intro opened")
	assert_false(director.is_armed(), "not armed before game_started")
	assert_true(await env.finish_dialogue(), "game 2: the intro ended")
	assert_true(await env.wait_until(func() -> bool: return director.is_armed()), "game 2: game_started armed the sounds again")
	assert_eq(_gameplay_ids(director), [] as Array[String], "no gameplay sound was made by creating the game")
	assert_eq(_main_counts(main), main_before, "still no new connection on Main after game 2 started")
	var start: Vector2i = env.player_cell()
	assert_true(await env.hold(&"move_right", func() -> bool: return env.player_cell() != start), "the player stepped")
	assert_true(_gameplay_ids(director).has("step_wood"), "a step in game 2 is heard")
	assert_eq(_bus_state(), buses, "bus volumes still unchanged")
	AudioServer.set_bus_volume_db(music, original_db)
	assert_true(await main.return_to_title(), "a second return works too")
	assert_eq(rec["events"], ["returning", "returned", "returning", "returned"] as Array[String], "once per return")
	assert_eq(_events_counts(), events_before, "still no Events connection added after two cycles")
	await _finish(d, "audio")

## Shared test environment for the day lane's complete-outing tests (day-flow T13). NOT a test (no `test_` prefix).
## It WRAPS tests/opening/opening_env.gd (by composition, that file is not edited): the real Main in MENU mode with a
## fresh router and a fresh UI, real key events and real held-key movement. On top of it:
##   - the real DayFlow gets a TEMP `playtime_log_path` (the default is user://playtime.log: a test never writes it),
##     and a `show_card` of this env's own that builds a real `EndCard` under Main with a RECORDING quit and
##     `return_to_title` false (the real `Main._show_end_card` calls `get_tree().quit()`), so a test run can never quit;
##   - `play_opening()` plays the real opening (meet the puppy, fill the bowl, collect the leash, the goal line);
##   - `leave_house()`, `walk_to_emma()`, `enter_house()` walk with real held keys through the real doors;
##   - `drive_ui()` answers the real UI with real key events (a number key per option, E per line);
##   - an error log (a Logger) records every push_error and SCRIPT ERROR between `start()` and `finish()` (and, apart, every
##     push_warning in `warnings`);
##   - (T18, the whole-cycle test) `boot_title()` boots to the title WITHOUT starting a game, `create_game(spec)` plays the real
##     character and puppy screens with real keys (any name, breed, fur and the injected temperament pick), `reset_cards()` forgets
##     the cards of a finished game, and `card_returns_to_title` makes the env's card hand "Back to the menu" to the REAL
##     `Main.request_return_to_title()` (the real card only differs in its Quit, which here only records).
## Test-setup shortcuts, all documented where they are used: Emma's own routine is parked (`auto_tick` off, as every
## encounter fixture does) so she waits where the encounter expects her; the player and puppy may be placed beside Emma
## by `place_beside_emma()`. The encounter's own actions and outcomes always go through the real controller, the real UI and
## real keys. Nothing here writes an encounter record, a tag flag or a day flag.
## `finish()` frees everything, restores GameState, removes the Logger and the temp log file.
extends RefCounted

const Env := preload("res://tests/opening/opening_env.gd")
const Main := preload("res://scripts/core/main.gd")
const DayFlow := preload("res://scripts/day/day_flow.gd")
const EndCard := preload("res://scripts/day/end_card.gd")
const DogController := preload("res://scripts/puppy/dog_controller.gd")
const NpcActor := preload("res://scripts/npc/npc_actor.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")
const GridPath := preload("res://scripts/npc/grid_path.gd")
const EncounterController := preload("res://scripts/encounter/encounter_controller.gd")

const HOUSE_ABOVE_DOOR: Vector2i = Vector2i(6, 8)
const MEET_FRONT: Vector2i = Vector2i(7, 5)
const BOWL_FRONT: Vector2i = Vector2i(10, 2)
const LEASH_FRONT: Vector2i = Vector2i(7, 8)
## The cell just outside the player's house door in the neighborhood (spawn:from_house); the door is the cell above.
const OUTSIDE_DOOR: Vector2i = Vector2i(5, 6)
const BUDGET_MS: int = 6000

const FLAGS_KEPT: Array[String] = ["day1.met_puppy", "day1.fed_puppy", "day1.has_leash", "opening.goal_given"]


## Records push_error and SCRIPT ERROR lines (warnings are ignored).
class ErrorLog extends Logger:
	var errors: Array[String] = []
	## push_warning lines, kept apart (a test that cares reads them; `errors` stays errors only).
	var warnings: Array[String] = []

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		var text: String = "%s (%s:%d %s)" % [rationale if not rationale.is_empty() else code, file, line, function]
		if error_type == ERROR_TYPE_ERROR or error_type == ERROR_TYPE_SCRIPT:
			errors.append(text)
		elif error_type == ERROR_TYPE_WARNING:
			warnings.append(text)


var env: Env = Env.new()
var log_path: String = ""
## Every card the day flow handed over: {title, lines, card}.
var cards: Array[Dictionary] = []
var quit_calls: int = 0
var errors: ErrorLog = ErrorLog.new()
var start_log: Dictionary = {}
## True: the env's card hands "Back to the menu" to the real `Main.request_return_to_title()` (default false: it only says no).
var card_returns_to_title: bool = false
## One entry per `game_started` seen by `boot_title()` (the `ok` value), and every picker call of `create_game()` (the count offered).
var game_starts: Array[bool] = []
var picks: Array[int] = []


static func tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func main() -> Main:
	return env.main


func day() -> DayFlow:
	return env.main.get_day_flow()


func ui() -> Node:
	return env.ui


func puppy() -> DogController:
	return env.main.get_puppy()


func pause_menu() -> Node:
	return env.main.get_opening().get_pause_menu()


## Boots the real game in MENU mode and starts it with the temperament `pick` (the opening picker's index). Installs the
## error log first and the temp playtime log and the recording card before any key is pressed.
func start(pick: int) -> bool:
	OS.add_logger(errors)
	log_path = "user://day_test_playtime_%d.log" % Time.get_ticks_usec()
	start_log = await env.start_game(pick, Callable(), func() -> void:
		var d: DayFlow = env.main.get_day_flow()
		d.playtime_log_path = log_path
		d.show_card = _show_card)
	return start_log.get("ok", false) == true


## The env's own card hand-off: a real EndCard under Main whose Quit only records and whose "Back to the menu" is false.
func _show_card(title: String, lines: Array[String]) -> EndCard:
	var card: EndCard = EndCard.new()
	var options: Dictionary = {
		"quit": func() -> void: quit_calls += 1,
		"return_to_title": func() -> bool: return env.main.request_return_to_title() if card_returns_to_title else false,
		"ui": env.ui,
	}
	env.main.add_child(card)
	card.show(title, lines, options)
	cards.append({"title": title, "lines": lines.duplicate(), "card": card})
	return card  # DayFlow keeps it, so a reset (the return to the title) frees it as it does Main's own card


## Forgets the cards (and the quit count) of a finished game, before the next game's `complete_walk`.
func reset_cards() -> void:
	cards.clear()
	quit_calls = 0


## The last card the flow built (an EndCard), or null.
func card() -> EndCard:
	if cards.is_empty():
		return null
	var c: Variant = cards[cards.size() - 1]["card"]
	return c if c is EndCard and is_instance_valid(c) else null


func card_lines() -> Array:
	return cards[cards.size() - 1]["lines"] if not cards.is_empty() else []


## Frees everything, restores GameState, removes the Logger and the temp log file.
func finish() -> void:
	OS.remove_logger(errors)
	await env.free_all()
	if not log_path.is_empty():
		var absolute: String = ProjectSettings.globalize_path(log_path)
		if FileAccess.file_exists(log_path):
			DirAccess.remove_absolute(absolute)
	log_path = ""


## The text of the temp playtime log ("" when nothing was written).
func read_log() -> String:
	if log_path.is_empty() or not FileAccess.file_exists(log_path):
		return ""
	return FileAccess.get_file_as_string(log_path)


# --- A game created through the real screens (day-flow T18) ------------------------------------------------------------

## Boots the real Main in MENU mode to the title and starts NO game: the temp playtime log, the env's card hand-off and the
## error log are installed, `settings_path` is the AudioDirector's temp settings file, and `at_title` (optional, no args) runs
## once the title is up, before any key is pressed. True when Main booted.
func boot_title(settings_path: String, at_title: Callable = Callable()) -> bool:
	OS.add_logger(errors)
	log_path = "user://day_test_playtime_%d.log" % Time.get_ticks_usec()
	var booted: bool = await env.boot(func(m: Main) -> void:
		m.start_mode = Main.StartMode.MENU
		m.audio_settings_path = settings_path
		m.game_started.connect(func(ok: bool) -> void: game_starts.append(ok)))
	if not booted:
		return false
	var flow: DayFlow = env.main.get_day_flow()
	flow.playtime_log_path = log_path
	flow.show_card = _show_card
	await env.frames(1)
	if at_title.is_valid():
		at_title.call()
	return true


## New Game through the real screens with real keys, from the title. `spec`: {player_name, preset (steps right on the
## character row), breed, fur (steps right on the breed and fur rows), name (the puppy), pick (the injected temperament index)}.
## The new puppy gets the test step time. `at_intro` (optional, no args) runs while the intro line is open (the player is on
## the spawn and nothing has moved). True once the intro ended and `game_started(true)` arrived.
func create_game(spec: Dictionary, at_intro: Callable = Callable()) -> bool:
	var before: int = game_starts.size()
	var opening: Node = env.main.get_opening()
	opening.picker = func(count: int) -> int:
		picks.append(count)
		return int(spec["pick"])
	env.puppy().get_mover().step_time = Env.STEP  # a puppy the router built after a return has the default step time
	await env.press_real(KEY_ENTER)  # New Game
	for i: int in int(spec.get("preset", 0)):
		await env.press_real(KEY_RIGHT)
	await env.press_real(KEY_UP)  # the first row wraps up to the name row
	await env.type_real(str(spec["player_name"]))
	await env.press_real(KEY_ENTER)
	for i: int in int(spec.get("breed", 0)):
		await env.press_real(KEY_RIGHT)
	await env.press_real(KEY_DOWN)  # fur
	for i: int in int(spec.get("fur", 0)):
		await env.press_real(KEY_RIGHT)
	await env.press_real(KEY_DOWN)  # the name row
	await env.type_real(str(spec["name"]))
	await env.press_real(KEY_ENTER)  # the puppy is built (the picker runs here) and begin_game starts
	if not await env.wait_until(func() -> bool: return env.ui.is_dialogue_open()):
		return false
	if at_intro.is_valid():
		at_intro.call()
	await env.finish_dialogue()
	await env.wait_until(func() -> bool: return game_starts.size() > before)
	return game_starts.size() == before + 1 and game_starts[game_starts.size() - 1] == true


# --- The real opening ------------------------------------------------------------------------------------------------

## Meet the puppy, fill the bowl and collect the leash with real keys, then play the goal line to its end.
## Returns true when the five flags the outing relies on are set (met, fed, leash collected, attached, goal given).
func play_opening() -> bool:
	if not await env.walk_to(MEET_FRONT):
		return false
	await env.turn_toward(Vector2i.RIGHT)
	await env.talk(2)
	if not await env.walk_to(BOWL_FRONT):
		return false
	await env.turn_toward(Vector2i.UP)
	await env.talk(1)
	if not await env.walk_to(LEASH_FRONT):
		return false
	await env.turn_toward(Vector2i.DOWN)
	await env.talk(1)
	await env.wait_until(func() -> bool: return GameState.get_flag("opening.goal_given", false) == true \
			or env.ui.is_dialogue_open())
	await env.finish_dialogue(30)
	return flags_set()


func flags_set() -> bool:
	for flag: String in FLAGS_KEPT:
		if GameState.get_flag(flag, false) != true:
			return false
	return GameState.get_flag("leash.attached", false) == true


## The five flags as one Dictionary (for a before/after comparison).
func flag_snapshot() -> Dictionary:
	var out: Dictionary = {}
	for flag: String in FLAGS_KEPT + ["leash.attached"]:
		out[flag] = GameState.get_flag(flag, false)
	return out


# --- Walking ---------------------------------------------------------------------------------------------------------

func _action_for(step: Vector2i) -> StringName:
	return &"move_up" if step == Vector2i.UP else (&"move_down" if step == Vector2i.DOWN \
			else (&"move_left" if step == Vector2i.LEFT else &"move_right"))


## From the house, with real held keys: to the cell above the door and down through it. True once the neighborhood is
## the current scene and the swap is over. The first exit (DayFlow.walk_started) happens here.
func leave_house() -> bool:
	if not await env.walk_to(HOUSE_ABOVE_DOOR):
		return false
	var out: bool = await env.hold(&"move_down", func() -> bool:
		return env.scene_id() == "neighborhood" and not env.router.is_transitioning(), 3000)
	await env.frames(3)
	return out


## Test setup in the neighborhood: Emma's own routine is parked (auto_tick off, as every encounter fixture does), the actors
## step quickly, and the ParkArrival moment uses the fresh UI. Returns Emma (or null).
func prepare_neighborhood() -> NpcActor:
	var world: Node = env.router.get_world()
	var arrival: Node = world.get_node_or_null("ParkArrival")
	if arrival != null:
		arrival.set("ui", env.ui)
	var emma: NpcActor = env.main.get_npc_director().get_npc("emma") as NpcActor
	if emma != null:
		emma.auto_tick = false
		emma.get_mover().step_time = Env.STEP
	return emma


func emma() -> NpcActor:
	return env.main.get_npc_director().get_npc("emma") as NpcActor


## A cell next to Emma's cell that the player can stand on (open ground, not a door), preferring the west side.
func _cell_beside(target: Vector2i, side: Vector2i = Vector2i.LEFT) -> Vector2i:
	var world: Node = env.router.get_world()
	var grid: Object = world.call("get_grid")
	var order: Array[Vector2i] = [side, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN, Vector2i.RIGHT]
	for offset: Vector2i in order:
		var cell: Vector2i = target + offset
		if not grid.call("is_blocked", cell, env.player):
			return cell
	return Vector2i(-1, -1)


## Real held-key movement to `target` along a shortest path that avoids the door cells (like Env.walk_to), but a line that
## opens on the way (the park arrival moment) is dismissed with the real key and the step is retried, so it never waits for
## a held key that a modal line froze. True when the player stands on `target`.
func walk_to_cell(target: Vector2i) -> bool:
	var world: Node = env.router.get_world()
	var grid: Object = world.call("get_grid")
	var avoid: Array[Vector2i] = DogController.door_cells(world)
	var path: Array[Vector2i] = GridPath.find_path(grid, env.player_cell(), target, avoid)
	for cell: Vector2i in path:
		for attempt: int in 4:
			var step: Vector2i = cell - env.player_cell()
			if step.length_squared() != 1:
				return false
			var reached: bool = await env.hold(_action_for(step), func() -> bool:
				return env.player_cell() == cell or env.ui.is_dialogue_open() or env.ui.is_choice_open(), 2000)
			if env.player_cell() == cell:
				break
			if env.ui.is_dialogue_open() or env.ui.is_choice_open():
				await env.finish_dialogue(30)
			elif not reached:
				return false
	return env.player_cell() == target


## Real movement to the cell next to Emma (`side` first), then a turn toward her. True when the player faces Emma.
func walk_to_emma(side: Vector2i = Vector2i.LEFT) -> bool:
	var emma_cell: Vector2i = emma().get_mover().cell
	var target: Vector2i = _cell_beside(emma_cell, side)
	if target.x < 0 or not await walk_to_cell(target):
		return false
	await env.turn_toward(emma_cell - target)
	return env.player_cell() + env.facing() == emma_cell


## Real movement back to the cell outside the player's door, then up through it: the step that ends the walk.
## True once the house is the current scene and the swap is over.
func enter_house() -> bool:
	if not await walk_to_cell(OUTSIDE_DOOR):
		return false
	await env.turn_toward(Vector2i.UP)
	var inside: bool = await env.hold(&"move_up", func() -> bool:
		return env.scene_id() == "house" and not env.router.is_transitioning(), 3000)
	await env.frames(2)
	return inside


## Walks out of the house door again (the next entry's setup, after "Not yet"): back through the neighborhood door.
func step_out_again() -> bool:
	var out: bool = await env.hold(&"move_down", func() -> bool:
		return env.scene_id() == "neighborhood" and not env.router.is_transitioning(), 3000)
	await env.frames(3)
	return out


# --- Real keys on the real UI ----------------------------------------------------------------------------------------

## Drives the real UI with real key events until `done` is true or the budget ends: every line is dismissed with E, every
## menu is answered with the next text of `picks` through its number key (matched against the options on screen).
## Returns the picks that were not used.
func drive_ui(picks: Array[String], done: Callable, budget_ms: int = 12000) -> Array[String]:
	var queue: Array[String] = picks.duplicate()
	var deadline: int = Time.get_ticks_msec() + budget_ms
	while not done.call() and Time.get_ticks_msec() < deadline:
		await env.frames(1)
		if done.call():
			break
		if env.ui.is_choice_open():
			if queue.is_empty():
				break
			var index: int = env.ui.get_choice_options().find(queue[0])
			if index < 0:
				break
			queue.pop_front()
			await pick_option(index)
		elif env.ui.is_dialogue_open():
			await env.press(KEY_E)
	return queue


## Picks option `index` of the open menu with real keys: its number key (1 to 4), or the cursor keys and E beyond.
func pick_option(index: int) -> void:
	if index < 4:
		await env.press([KEY_1, KEY_2, KEY_3, KEY_4][index])
		return
	for i: int in index:
		await env.press(KEY_DOWN)
	await env.press(KEY_E)


## E on the faced Emma (the real key), then `drive_ui` with `picks` until `done`.
func talk_to_emma(picks: Array[String], done: Callable, budget_ms: int = 12000) -> Array[String]:
	await env.press(KEY_E)
	return await drive_ui(picks, done, budget_ms)


# --- The end of the walk ---------------------------------------------------------------------------------------------

## True while the end-of-walk question is on screen with its two options.
func prompt_open() -> bool:
	return env.ui.is_choice_open() and env.ui.get_choice_options().size() == 2 \
			and env.ui.get_choice_options()[0] == "Yes"


## Waits for the prompt after a house entry. Returns true when it is up.
func wait_prompt(ms: int = 8000) -> bool:
	var deadline: int = Time.get_ticks_msec() + ms
	while not prompt_open() and Time.get_ticks_msec() < deadline:
		await env.frames(1)
	await env.frames(3)  # the UI ignores input in the frame a menu opened
	return prompt_open()


## Answers the open prompt with a real key: Enter on the cursor (Yes is first), or `index` + 1 as a number key.
func answer_prompt(index: int) -> void:
	await env.press([KEY_1, KEY_2][index])


## Waits for the end card to be up (Beat 1). True when it is.
func wait_card(ms: int = 20000) -> bool:
	var deadline: int = Time.get_ticks_msec() + ms
	while (card() == null or not card().is_open()) and Time.get_ticks_msec() < deadline:
		await env.frames(1)
		# The narration line is held until the player dismisses it: real key.
		if env.ui.is_dialogue_open() and env.ui.get_dialogue_id() == DayFlow.NARRATION_DIALOGUE_ID:
			await env.press(KEY_E)
	return card() != null and card().is_open()


## Sets the puppy's stress and energy (the documented precondition of the AC-9 tests: the puppy state, set in the test
## setup, never inside day-flow).
func set_stats(stress: float, energy: float) -> void:
	GameState.puppy.set_stat("stress", stress)
	GameState.puppy.set_stat("energy", energy)


# --- The encounter, through the real controller --------------------------------------------------------------------

## The real EncounterController Main's director built for the neighborhood (null when none).
func controller() -> EncounterController:
	return env.main.get_encounter_director().get_controller()


## The fixture Dictionary tests/encounter/encounter_flow.gd's helpers take, built from this REAL Main: the real UI, router,
## world, player, puppy, Emma and Cooper. The helpers drive them with the key actions and real player steps.
func fixture() -> Dictionary:
	var world: Node = env.router.get_world()
	return {
		"ui": env.ui, "router": env.router, "world": world, "grid": world.call("get_grid"),
		"player": env.player, "player_mover": env.player.get_mover(), "puppy": puppy(),
		"emma": emma(), "cooper": emma().get_companion(),  # npc-m3: Cooper is Emma's companion
	}


## The same request the player's E emits for the faced Interactable (what the encounter helpers send): Emma's own.
func press_e_on_emma() -> void:
	Events.interaction_requested.emit(emma().get_interactable())


# --- From the house entry to the card ---------------------------------------------------------------------------------

## True while the end card is up and its Beat 1 or 2 is showing.
func card_open() -> bool:
	return card() != null and card().is_open()


## Asserts (through the test case `t`) that no pause menu is open now: not open, the tree running, no `pause` lock.
func assert_no_pause(t: Object, label: String) -> void:
	t.call("assert_false", pause_menu().is_open(), label + ": the pause menu is not open")
	t.call("assert_false", tree().paused, label + ": the tree is not paused")
	t.call("assert_false", GameState.get_input_lock_reasons().has("pause"), label + ": no pause lock")


## The expected state of the five flags: all true, and `leash.attached` as given.
func expected_flags(attached: bool) -> Dictionary:
	return {
		"day1.met_puppy": true, "day1.fed_puppy": true, "day1.has_leash": true,
		"opening.goal_given": true, "leash.attached": attached,
	}


## Walks back into the house with real movement and plays the end of the walk with real keys, asserting at each stage
## (through the test case `t`): the prompt appears, the five flags are set before "Yes", the pause menu does not open at the
## prompt, during the sequence (the pause key, Esc, is pressed while the puppy settles and again at the narration) or on the
## card (Esc again), "Yes" finishes it, the card has four non-empty lines, and afterwards the first four flags are still
## set, `leash.attached` is false, the phase is RETURN_HOME and nothing quit.
## `before_yes` (optional Callable) runs while the prompt is open, and `after_yes` right after "Yes" started the sequence (the
## finish flag is set), to force a failure mode. Returns
## {ok, lines, title, narration, pose, rest, puppy_cell, player_cell}: the pose, rest direction and cells are read at the
## moment the card appears (the homecoming settled).
func complete_walk(t: Object, label: String, before_yes: Callable = Callable(), after_yes: Callable = Callable()) -> Dictionary:
	var out: Dictionary = {"ok": false, "lines": [], "title": "", "narration": "", "pose": "", "rest": Vector2i.ZERO,
			"puppy_cell": Vector2i(-1, -1), "player_cell": Vector2i(-1, -1)}
	t.call("assert_true", await enter_house(), label + ": back in the house with real movement")
	if not await wait_prompt():
		t.call("assert_true", false, label + ": the end-of-walk prompt appears")
		return out
	t.call("assert_eq", env.ui.get_choice_options(), PackedStringArray(["Yes", "Not yet"]), label + ": Yes and Not yet")
	t.call("assert_eq", flag_snapshot(), expected_flags(true), label + ": the five flags are set before Yes")
	t.call("assert_eq", GameState.get_flag("day1.walk_finished", false), false, label + ": not finished before Yes")
	t.call("assert_false", pause_menu().can_open(), label + ": the pause menu cannot open at the prompt")
	t.call("assert_false", pause_menu().open(), label + ": opening it at the prompt does nothing")
	assert_no_pause(t, label + " (prompt)")
	if before_yes.is_valid():
		await before_yes.call()
	await answer_prompt(0)  # "Yes", the real key
	# The sequence: the finish flag first, then the homecoming walk, then the narration line, then the card.
	if not await env.wait_until(func() -> bool: return GameState.get_flag("day1.walk_finished", false) == true):
		t.call("assert_true", false, label + ": Yes started the confirmed sequence")
		return out
	if after_yes.is_valid():
		await after_yes.call()
	await env.press_real(KEY_ESCAPE)  # the pause key during the sequence
	assert_no_pause(t, label + " (sequence)")
	var deadline: int = Time.get_ticks_msec() + 20000
	var pressed_esc_at_narration: bool = false
	while not card_open() and Time.get_ticks_msec() < deadline:
		await env.frames(1)
		if env.ui.is_dialogue_open() and env.ui.get_dialogue_id() == DayFlow.NARRATION_DIALOGUE_ID:
			if out["narration"] == "":
				out["narration"] = str(env.ui.get_current_line().get("text", ""))
			if not pressed_esc_at_narration:
				pressed_esc_at_narration = true
				await env.press_real(KEY_ESCAPE)  # the pause key at the narration line
				assert_no_pause(t, label + " (narration)")
			await env.press(KEY_E)  # the player dismisses it
	if not card_open():
		t.call("assert_true", false, label + ": the end card appears")
		return out
	out["pose"] = puppy().get_pose()
	out["rest"] = puppy().get_rest_toward()
	out["puppy_cell"] = puppy().get_mover().cell
	out["player_cell"] = env.player_cell()
	await env.press_real(KEY_ESCAPE)  # the pause key on the card
	assert_no_pause(t, label + " (card)")
	t.call("assert_true", card_open(), label + ": Esc leaves the card up")
	t.call("assert_eq", cards.size(), 1, label + ": exactly one card")
	out["lines"] = card_lines()
	out["title"] = str(cards[0]["title"])
	t.call("assert_eq", out["lines"].size(), 4, label + ": four lines")
	for line: Variant in out["lines"]:
		t.call("assert_true", str(line).strip_edges() != "", label + ": a non-empty line")
	# Afterwards: the four flags stay, the leash is detached, the walk is finished.
	t.call("assert_eq", flag_snapshot(), expected_flags(false), label + ": the four flags stay, the leash is off")
	t.call("assert_eq", GameState.get_flag("day1.walk_finished", false), true, label + ": finished")
	t.call("assert_eq", GameState.world_phase, "RETURN_HOME", label + ": the phase")
	t.call("assert_eq", quit_calls, 0, label + ": nothing quit")
	out["ok"] = true
	return out

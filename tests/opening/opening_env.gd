## Shared test environment for tests/opening (opening-flow). NOT a test (no `test_` prefix).
## Boots the real Main with a FRESH SceneRouter (tiny fade and step times) and a FRESH UI facade, so
## the SceneRouter and UI autoloads stay idle (tests/core/test_ui_queue.gd asserts that). The real
## DialogueDirector is pointed at the fresh UI, and every Interactable of every world the router
## swaps in gets the fresh UI (lanes.md §8). GameState is restored by free_all().
## Input goes through the real path: `Input.action_press` for movement (the player polls it) and
## `Viewport.push_input` for key events (UI `_input`, then the player's `_unhandled_input`), each press with its key-up; `press_real` /
## `type_real` send the same events through `Input.parse_input_event`, the path a real keyboard's events take.
extends RefCounted

const Main := preload("res://scripts/core/main.gd")
const MainScene := preload("res://scenes/main/main.tscn")
const SceneRouterScript := preload("res://scripts/core/scene_router.gd")
const UIScript := preload("res://scripts/core/ui.gd")
const PlayerScene := preload("res://scenes/actors/player/player.tscn")
const PlayerController := preload("res://scripts/core/player_controller.gd")
const DogController := preload("res://scripts/puppy/dog_controller.gd")
const Interactable := preload("res://scripts/core/interactable.gd")
const GridPath := preload("res://scripts/npc/grid_path.gd")

const STEP: float = 0.02
const FADE: float = 0.01
const WAIT_MS: int = 3000

var router: SceneRouterScript = null
var ui: UIScript = null
var main: Main = null
var player: PlayerController = null
## home-actions: tests that only need a home action to HAPPEN (not to be watched) leave this true: the executor's EXPLICIT test switch
## `fixture_instant` is set after boot, so each action finishes in a few frames with no walking. A test about the sequence itself, or about
## production behaviour, sets it false BEFORE boot() and so runs the real driver (the executor's own `get_last_driver_kind()` says which ran).
var home_instant: bool = true
## With `home_instant` false: the sequence clock runs this many times faster (HomeActions.tick_scale). The scaled clock reaches the sequence waits AND `HomeProps.tick` (prop glide, nudges) and
## the driver's facing timing; only the grid movers' own steps stay real. A test with a scale above 1.0 is an ACCELERATED INTEGRATION test, not a normal-pace outing. 1.0 = production pace.
var home_tick_scale: float = 1.0
var saved_state: Dictionary = {}
## How many times the game was asked to quit (the real quit is replaced in every test).
var quit_calls: int = 0

var _holds: Array[StringName] = []
var _inject: Callable = Callable()


static func tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


## Boots a real Main. `configure` (optional Callable taking the Main) runs before it enters the tree,
## so a test can set start_mode and other injectables. Returns true once `booted` fired.
func boot(configure: Callable = Callable()) -> bool:
	saved_state = GameState.to_dict()
	router = SceneRouterScript.new()
	router.name = "OpeningTestRouter"
	router.fade_time = FADE
	tree().root.add_child(router)
	player = PlayerScene.instantiate()
	player.get_mover().step_time = STEP
	router.set_player(player)
	ui = UIScript.new()
	ui.name = "OpeningTestUI"
	tree().root.add_child(ui)
	_inject = func(_scene_id: String) -> void: inject_ui()
	Events.scene_changed.connect(_inject)
	main = MainScene.instantiate()
	main.router = router
	main.ui = ui  # Main hands it to the dialogue, npc and encounter directors (T3)
	if configure.is_valid():
		configure.call(main)
	tree().root.add_child(main)
	if main.get_opening() != null:
		# A stray Enter on Quit must never end the test run: Quit only records.
		main.get_opening().quit = func() -> void: quit_calls += 1
	var puppy: DogController = main.get_puppy()
	if puppy != null:
		puppy.get_mover().step_time = STEP
	if main.get_home_actions() != null:
		main.get_home_actions().fixture_instant = home_instant  # explicit and named: see `home_instant`
		main.get_home_actions().tick_scale = home_tick_scale
	return await wait_until(func() -> bool: return main.is_booted())


## MENU boot, then the title -> character -> puppy screens with real keys (default names), the picker fixed
## to `pick`, and the intro dismissed. Returns {"started": Array of game_started results, "picks": Array of
## picker calls, "ok": bool}. `configure` (optional, takes the Main) runs before Main enters the tree.
## `before_keys` (optional, no args) runs once Main has booted (the puppy node exists, no key was pressed).
func start_game(pick: int, configure: Callable = Callable(), before_keys: Callable = Callable()) -> Dictionary:
	var log: Dictionary = {"started": [], "picks": [], "ok": false}
	var booted: bool = await boot(func(m: Main) -> void:
		m.start_mode = Main.StartMode.MENU
		m.game_started.connect(func(ok: bool) -> void: log["started"].append(ok))
		if configure.is_valid():
			configure.call(m))
	if not booted:
		return log
	var opening: Node = main.get_opening()
	opening.picker = func(count: int) -> int:
		log["picks"].append(count)
		return pick
	if before_keys.is_valid():
		before_keys.call()
	await frames(1)
	await press(KEY_ENTER)  # New Game
	await press(KEY_UP)  # the name row
	await press(KEY_ENTER)  # "Sam"
	await press(KEY_UP)
	await press(KEY_ENTER)  # "Biscuit": drawn, begin_game runs
	await wait_until(func() -> bool: return ui.is_dialogue_open())
	await finish_dialogue()
	log["ok"] = await wait_until(func() -> bool: return not log["started"].is_empty())
	return log


func puppy() -> DogController:
	return main.get_puppy()


## Points every Interactable of the router's current world at the fresh UI.
func inject_ui() -> void:
	var world: Node = router.get_world() if router != null else null
	if world == null:
		return
	for node: Node in tree().get_nodes_in_group(Interactable.GROUP):
		if world.is_ancestor_of(node):
			node.set("ui", ui)


func frames(n: int) -> void:
	for i: int in n:
		await tree().process_frame


## Waits (frames) until `cond` is true or WAIT_MS passes. Returns the final value of `cond`.
func wait_until(cond: Callable) -> bool:
	var deadline: int = Time.get_ticks_msec() + WAIT_MS
	while not cond.call() and Time.get_ticks_msec() < deadline:
		await tree().process_frame
	return cond.call()


func key(keycode: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	event.pressed = true
	return event


## One key press delivered the way a keyboard does: the key DOWN, then (a frame later) the key UP. Both go through
## `Viewport.push_input`. A key-down-only press hides a whole class of bugs (a key-up that reaches a focused
## LineEdit ends its editing: found by the real-keyboard playthrough), so every press here has its release.
func press(keycode: Key) -> void:
	await frames(1)
	tree().root.push_input(key(keycode))
	await frames(1)
	var up: InputEventKey = key(keycode)
	up.pressed = false
	tree().root.push_input(up)
	await frames(1)


## The same press, but through `Input.parse_input_event` (the path a real keyboard's events take, which also updates the
## Input singleton's action state), with a few frames between down and up as a human's finger has.
func press_real(keycode: Key, unicode: int = 0) -> void:
	await frames(1)
	var down: InputEventKey = key(keycode)
	down.keycode = keycode
	down.unicode = unicode
	Input.parse_input_event(down)
	await frames(2)
	var up: InputEventKey = key(keycode)
	up.keycode = keycode
	up.pressed = false
	Input.parse_input_event(up)
	await frames(2)


## Types `text` letter by letter with press_real (each character as its own key-down and key-up).
func type_real(text: String) -> void:
	for ch: String in text:
		await press_real(ch.to_upper().unicode_at(0) as Key, ch.unicode_at(0))


## Holds the movement action until `done` is true or the budget runs out. The player polls it each frame.
func hold(action: StringName, done: Callable, max_ms: int = 2000) -> bool:
	Input.action_press(action)
	_holds.append(action)
	var deadline: int = Time.get_ticks_msec() + max_ms
	while not done.call() and Time.get_ticks_msec() < deadline:
		await tree().process_frame
	Input.action_release(action)
	_holds.erase(action)
	await wait_until(func() -> bool: return not player.get_mover().is_moving())
	return done.call()


func player_cell() -> Vector2i:
	return player.get_mover().cell


func facing() -> Vector2i:
	return player.get_mover().facing


func scene_id() -> String:
	return router.get_current_scene_id()


## Presses E on whatever the player faces and plays the dialogue it opens to its end, picking option `choice`
## (1 to 4) whenever a menu opens. Returns every line shown, in order ([] if E opened nothing).
func talk(choice: int = 1) -> PackedStringArray:
	var shown: PackedStringArray = []
	await press(KEY_E)
	var guard: int = 0
	while (ui.is_dialogue_open() or ui.is_choice_open()) and guard < 24:
		var line: Dictionary = ui.get_current_line()
		if not line.is_empty() and (shown.is_empty() or shown[shown.size() - 1] != str(line.get("text"))):
			shown.append(str(line.get("text")))
		if ui.is_choice_open():
			await press([KEY_1, KEY_2, KEY_3, KEY_4][choice - 1])
		else:
			await press(KEY_E)
		guard += 1
	await frames(2)
	await finish_home_action(shown)
	return shown


## home-actions: when the dialogue that just ended asked a home action to run, waits (bounded) for the run to end, reading its result text with E and
## appending the lines to `shown`. Nothing to do when no run is going.
func finish_home_action(shown: PackedStringArray = PackedStringArray()) -> void:
	var actions: Node = main.get_home_actions() if main != null else null
	if actions == null:
		return
	var deadline: int = Time.get_ticks_msec() + 12000
	while actions.is_running() and Time.get_ticks_msec() < deadline:
		if ui.is_dialogue_open() or ui.is_choice_open():
			var line: Dictionary = ui.get_current_line()
			if not line.is_empty() and (shown.is_empty() or shown[shown.size() - 1] != str(line.get("text"))):
				shown.append(str(line.get("text")))
			await press(KEY_1 if ui.is_choice_open() else KEY_E)
		else:
			await frames(1)
	await frames(4)
	# The goal line (opening.goal) follows the result that completes the preparation, a frame or two later: read it through too.
	var guard: int = 0
	while (ui.is_dialogue_open() or ui.is_choice_open()) and guard < 12:
		var tail: Dictionary = ui.get_current_line()
		if not tail.is_empty() and (shown.is_empty() or shown[shown.size() - 1] != str(tail.get("text"))):
			shown.append(str(tail.get("text")))
		await press(KEY_1 if ui.is_choice_open() else KEY_E)
		guard += 1
	await frames(2)


## Walks the player to `target` over real held keys along a shortest path that avoids the door cells
## (unless the target is one). The puppy may be in the way: the player swaps with a following puppy.
## Returns true when the player stands on `target`.
func walk_to(target: Vector2i) -> bool:
	var world: Node = router.get_world()
	var grid: Object = world.call("get_grid")
	var avoid: Array[Vector2i] = DogController.door_cells(world)
	var dog: DogController = puppy()
	if is_instance_valid(dog) and dog.is_held() and dog.get_mover().cell != target:
		avoid.append(dog.get_mover().cell)  # a held puppy does not swap places: the walk goes around it, as a player would
	var path: Array[Vector2i] = GridPath.find_path(grid, player_cell(), target, avoid)
	for cell: Vector2i in path:
		var step: Vector2i = cell - player_cell()
		var action: StringName = &"move_up" if step == Vector2i.UP else (&"move_down" if step == Vector2i.DOWN \
				else (&"move_left" if step == Vector2i.LEFT else &"move_right"))
		var reached: bool = await hold(action, func() -> bool: return player_cell() == cell)
		if not reached:
			return false
	return player_cell() == target


## Turns the player toward `dir` without stepping (the target must be solid or occupied).
func turn_toward(dir: Vector2i) -> void:
	var action: StringName = &"move_up" if dir == Vector2i.UP else (&"move_down" if dir == Vector2i.DOWN \
			else (&"move_left" if dir == Vector2i.LEFT else &"move_right"))
	Input.action_press(action)
	await frames(4)
	Input.action_release(action)
	await wait_until(func() -> bool: return not player.get_mover().is_moving())


## Presses E until the dialogue closes (bounded). Returns true if it closed.
func finish_dialogue(max_presses: int = 12) -> bool:
	var n: int = 0
	while ui.is_dialogue_open() or ui.is_choice_open():
		if n >= max_presses:
			return false
		if ui.is_choice_open():
			await press(KEY_1)
		else:
			await press(KEY_E)
		n += 1
	await frames(2)
	return true


## Frees everything and restores GameState. Call at the end of every test that called boot().
func free_all() -> void:
	tree().paused = false  # a failed test must never leave the whole run paused
	for action: StringName in _holds:
		Input.action_release(action)
	_holds.clear()
	if _inject.is_valid() and Events.scene_changed.is_connected(_inject):
		Events.scene_changed.disconnect(_inject)
	_inject = Callable()  # the lambda captured this Env: dropping it breaks the cycle that kept every Env (and this script) alive to exit
	if is_instance_valid(main):
		main.queue_free()
	if is_instance_valid(router):
		router.queue_free()
	if is_instance_valid(ui):
		ui.queue_free()
	await frames(2)
	GameState.new_game()  # also clears any lock a failed run left behind
	GameState.from_dict(saved_state)

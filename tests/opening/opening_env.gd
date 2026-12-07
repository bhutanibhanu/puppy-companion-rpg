## Shared test environment for tests/opening (opening-flow). NOT a test (no `test_` prefix).
## Boots the real Main with a FRESH SceneRouter (tiny fade and step times) and a FRESH UI facade, so
## the SceneRouter and UI autoloads stay idle (tests/core/test_ui_queue.gd asserts that). The real
## DialogueDirector is pointed at the fresh UI, and every Interactable of every world the router
## swaps in gets the fresh UI (lanes.md §8). GameState is restored by free_all().
## Input goes through the real path: `Input.action_press` for movement (the player polls it) and
## `Viewport.push_input` for key events (UI `_input`, then the player's `_unhandled_input`).
extends RefCounted

const Main := preload("res://scripts/core/main.gd")
const MainScene := preload("res://scenes/main/main.tscn")
const SceneRouterScript := preload("res://scripts/core/scene_router.gd")
const UIScript := preload("res://scripts/core/ui.gd")
const PlayerScene := preload("res://scenes/actors/player/player.tscn")
const PlayerController := preload("res://scripts/core/player_controller.gd")
const DogController := preload("res://scripts/puppy/dog_controller.gd")
const Interactable := preload("res://scripts/core/interactable.gd")

const STEP: float = 0.02
const FADE: float = 0.01
const WAIT_MS: int = 3000

var router: SceneRouterScript = null
var ui: UIScript = null
var main: Main = null
var player: PlayerController = null
var saved_state: Dictionary = {}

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
	if configure.is_valid():
		configure.call(main)
	tree().root.add_child(main)
	point_director_at_ui()
	var puppy: DogController = main.get_puppy()
	if puppy != null:
		puppy.get_mover().step_time = STEP
	return await wait_until(func() -> bool: return main.is_booted())


func puppy() -> DogController:
	return main.get_puppy()


## The real dialogue director plays on the fresh UI (and reads the real GameState).
func point_director_at_ui() -> void:
	var d: Node = main.get_dialogue_director()
	if d != null:
		d.ui = ui
		ui.set_dialogue_handler(d.handle)
	if main.get_npc_director() != null:
		main.get_npc_director().ui = ui
	if main.get_encounter_director() != null:
		main.get_encounter_director().ui = ui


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


## One key press delivered the way a keyboard would (after a frame so the UI's same-frame guard has passed).
func press(keycode: Key) -> void:
	await frames(1)
	tree().root.push_input(key(keycode))
	await frames(1)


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
	for action: StringName in _holds:
		Input.action_release(action)
	_holds.clear()
	if _inject.is_valid() and Events.scene_changed.is_connected(_inject):
		Events.scene_changed.disconnect(_inject)
	if is_instance_valid(main):
		main.queue_free()
	if is_instance_valid(router):
		router.queue_free()
	if is_instance_valid(ui):
		ui.queue_free()
	await frames(2)
	GameState.new_game()  # also clears any lock a failed run left behind
	GameState.from_dict(saved_state)

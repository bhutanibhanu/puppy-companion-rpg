## puppy-m1 integration with dialogue-m1 (QA round 4): the real house.tscn, a real player, a real
## DogController (the player's puppy, curious) and the dialogue lane's DialogueDirector with the
## real data/dialogue/ content. Pressing E on the food bowl (its `dialogue_id` set on the instance,
## as world-m1 will do in the scene) must both play the data dialogue through the director and
## make the dog's notice reaction run; afterwards the locks are gone and the dog still follows.
## Isolation as in tests/dialogue/test_scene_dialogue.gd: a FRESH ui.gd instance is injected into
## the world's Interactables and the director runs on it with a FRESH game_state.gd instance for
## flags and stats, so the UI autoload is never given a handler. The fresh UI pushes its input
## locks on the GameState autoload, which is checked and restored. The dog has auto_tick = false.
## Every await has a time budget.
extends "res://tests/test_case.gd"

const DogController := preload("res://scripts/puppy/dog_controller.gd")
const DogScene := preload("res://scenes/actors/dog/dog.tscn")
const PuppyBrain := preload("res://scripts/puppy/puppy_brain.gd")
const PlayerScene := preload("res://scenes/actors/player/player.tscn")
const PlayerController := preload("res://scripts/core/player_controller.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const Interactable := preload("res://scripts/core/interactable.gd")
const UIScript := preload("res://scripts/core/ui.gd")
const DialogueDB := preload("res://scripts/dialogue/dialogue_db.gd")
const DialogueDirector := preload("res://scripts/dialogue/dialogue_director.gd")
const GameStateScript := preload("res://scripts/core/game_state.gd")
const HouseScene := preload("res://scenes/world/house.tscn")

const STEP: float = 0.02
const WAIT_MS: int = 3000
const TICK: float = 0.05
const U: Vector2i = Vector2i.UP
const D: Vector2i = Vector2i.DOWN
const BOWL_ID: String = "house.food_bowl"
const FED: String = "day1.fed_puppy"
const NO_LOCKS: PackedStringArray = []


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _frames(n: int) -> void:
	for i: int in n:
		await _tree().process_frame


func _wait_until(cond: Callable) -> bool:
	var deadline: int = Time.get_ticks_msec() + WAIT_MS
	while not cond.call() and Time.get_ticks_msec() < deadline:
		await _tree().process_frame
	return cond.call()


## Presses `action` on the ui in a later process frame (the UI ignores input in the frame a line
## or menu opened). Returns whether the ui used it.
func _press(ui: UIScript, action: StringName) -> bool:
	var frame: int = Engine.get_process_frames()
	var deadline: int = Time.get_ticks_msec() + WAIT_MS
	while Engine.get_process_frames() == frame and Time.get_ticks_msec() < deadline:
		await _tree().process_frame
	return ui.handle_action(action)


func test_bowl_dialogue_plays_through_the_director_while_the_dog_notices_and_keeps_following() -> void:
	var saved: Dictionary = GameState.to_dict()
	var autoload_had_handler: bool = UI.has_dialogue_handler()

	var ui: UIScript = UIScript.new()
	ui.name = "DogDialogueTestUI"
	_tree().root.add_child(ui)
	var world: Node = HouseScene.instantiate()
	_tree().root.add_child(world)
	var bowl: Interactable = null
	for node: Node in _tree().get_nodes_in_group(Interactable.GROUP):
		if world.is_ancestor_of(node):
			node.set("ui", ui)
			if (node as Interactable).interaction_id == BOWL_ID:
				bowl = node as Interactable
	assert_true(bowl != null, "the house has the food bowl")
	if bowl == null:
		world.free()
		ui.free()
		return
	bowl.dialogue_id = BOWL_ID  # world-m1 sets this in the scene later

	var gs: Node = GameStateScript.new()
	gs.puppy.name = "Biscuit"
	gs.player.name = "Sam"
	gs.puppy.temperament_id = "curious"
	var db: DialogueDB = DialogueDB.load_default()
	assert_eq(db.get_errors(), PackedStringArray(), "data/dialogue loads with no errors")
	var director: DialogueDirector = DialogueDirector.new()
	director.name = "DogDialogueTestDirector"
	director.ui = ui
	director.db = db
	director.state = gs
	_tree().root.add_child(director)

	# The player stands in front of the bowl, facing it; the dog beside the player follows it.
	var grid: WorldGrid = world.call("get_grid")
	var bowl_cell: Vector2i = world.call("get_marker_cell", "object:food_bowl")
	var player_cell: Vector2i = bowl_cell + D
	var dog_cell: Vector2i = player_cell + Vector2i.RIGHT
	var actors: Node = world.get_node("Actors")
	var player: PlayerController = PlayerScene.instantiate()
	player.get_mover().step_time = STEP
	actors.add_child(player)
	assert_true(player.setup(grid, player_cell, U), "player set up in front of the bowl")
	var dog: DogController = DogScene.instantiate()
	dog.auto_tick = false
	dog.get_mover().step_time = STEP
	actors.add_child(dog)
	assert_true(dog.setup_follow(player.get_mover(), grid, dog_cell, D), "dog set up beside the player")
	dog.apply_temperament("curious")
	dog.dog_name = "Biscuit"
	assert_true(dog.get_mover().cell != bowl_cell and
			WorldGrid.manhattan(dog_cell, bowl_cell) <= dog.follow.leash_max, "the bowl is in notice range")

	# E on the bowl: the dog notices (turns toward it, curious emote) and the director plays the
	# data dialogue on the fresh UI.
	assert_true(player.try_interact() == bowl, "E targets the bowl")
	assert_eq(dog.get_state(), PuppyBrain.State.REACT, "the dog reacts to the interaction")
	assert_eq(dog.get_emote_text(), "?", "curious emote")
	assert_eq(dog.get_mover().facing, DogController.facing_toward(dog_cell, bowl_cell), "turned toward the bowl")
	assert_eq(dog.get_mover().cell, dog_cell, "turned in place")
	assert_true(await _wait_until(func() -> bool: return ui.is_dialogue_open()), "the dialogue opened")
	assert_true(director.is_running(), "the director runs it (not the placeholder lines)")
	assert_eq(ui.get_dialogue_id(), BOWL_ID)
	assert_true("dialogue" in GameState.get_input_lock_reasons(), "the dialogue lock is held")
	assert_false(UI.has_dialogue_handler() and not autoload_had_handler, "the UI autoload got no handler")

	# Walk the dialogue: advance lines, pick the first choice ("Fill the bowl") when it appears.
	var picked: bool = false
	var guard: int = 0
	while (ui.is_dialogue_open() or ui.is_choice_open()) and guard < 20:
		guard += 1
		dog.tick(TICK)
		if ui.is_choice_open():
			assert_true("choice" in GameState.get_input_lock_reasons(), "the choice lock is held")
			assert_true(await _press(ui, &"choice_1"), "picked the first option")
			picked = true
		else:
			assert_true(await _press(ui, &"interact"), "advanced a line")
		await _frames(1)
	assert_true(picked, "the bowl dialogue offered a choice")
	assert_true(await _wait_until(func() -> bool: return not director.is_running() and not bowl.is_busy()),
			"the dialogue finished")
	assert_eq(gs.get_flag("home.request", ""), "feed", "the ask recorded the request on the injected state (the reward is the result dialogue's, home-actions T5)")
	assert_eq(gs.get_flag(FED, false), false, "no HomeActions here, so nothing fed the puppy")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "every lock released")

	# The dog was never held and still follows: one player step, the dog takes the cell it left.
	for i: int in 40:
		dog.tick(TICK)
	assert_false(dog.is_held(), "never held")
	assert_true(dog.follow.get_leader() == player.get_mover(), "still following the player")
	assert_eq(dog.get_emote_text(), "", "the reaction ended")
	await _wait_until(func() -> bool: return not dog.get_mover().is_moving())
	var from: Vector2i = player.get_mover().cell
	assert_true(player.try_move(D), "the player can walk again")
	assert_true(await _wait_until(func() -> bool:
		dog.tick(TICK)
		return not player.get_mover().is_moving() and not dog.get_mover().is_moving() \
				and dog.get_mover().cell == from), "the dog took the cell the player left")

	director.queue_free()
	world.queue_free()
	ui.queue_free()
	gs.free()
	await _frames(2)
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "no input lock left")
	assert_eq(UI.has_dialogue_handler(), autoload_had_handler, "the UI autoload's handler untouched")
	assert_false(UI.is_dialogue_open(), "the UI autoload stayed idle")
	GameState.new_game()
	GameState.from_dict(saved)

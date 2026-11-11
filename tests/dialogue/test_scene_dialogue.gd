## dialogue-m1 T7, design §7 seam 2 option (a): the REAL house.tscn / neighborhood.tscn
## Interactables talk through the DialogueDirector once `dialogue_id` is set on the instanced
## node (world-m1 now sets it in the scenes: dialogue_id = interaction_id), and still play
## their placeholder `lines` without it (the placeholder tests clear it on their instance).
## Worlds are real scene instances under the tree root, as in tests/core/test_interactable.gd (no
## router: the Interactable flow needs none). A FRESH ui.gd instance is injected into every
## Interactable in the world, and the director is registered on that fresh UI with the real
## dialogue data and a FRESH game_state.gd instance for flags and stats, so the UI, SceneRouter and
## GameState autoloads are never driven (the fresh UI pushes its input locks on GameState, and
## every test checks they are released). Every await has a budget; everything is freed.
extends "res://tests/test_case.gd"

const UIScript := preload("res://scripts/core/ui.gd")
const Interactable := preload("res://scripts/core/interactable.gd")
const DialogueDB := preload("res://scripts/dialogue/dialogue_db.gd")
const DialogueDirector := preload("res://scripts/dialogue/dialogue_director.gd")
const GameStateScript := preload("res://scripts/core/game_state.gd")
const HouseScene := preload("res://scenes/world/house.tscn")
const NeighborhoodScene := preload("res://scenes/world/neighborhood.tscn")

const WAIT_MS: int = 2000
const NO_LOCKS: PackedStringArray = []
const FED: String = "day1.fed_puppy"


# --- Helpers ---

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


func _free(node: Node) -> void:
	if is_instance_valid(node):
		node.queue_free()
	await _tree().process_frame


## Starts coroutine `c` without waiting; the state gets done when it returns.
func _start(c: Callable) -> Dictionary:
	var st: Dictionary = {"done": false}
	var run := func() -> void:
		await c.call()
		st["done"] = true
	run.call()
	return st


## Presses `action` on the ui in a later process frame (the UI ignores input in the frame a line
## or menu opened). Returns whether the ui used it.
func _press(ui: UIScript, action: StringName) -> bool:
	var frame: int = Engine.get_process_frames()
	var deadline: int = Time.get_ticks_msec() + WAIT_MS
	while Engine.get_process_frames() == frame and Time.get_ticks_msec() < deadline:
		await _tree().process_frame
	return ui.handle_action(action)


func _line(ui: UIScript) -> String:
	return ui.get_current_line().get("text", "")


## A fresh state the director reads and writes (never the GameState autoload).
func _state(temperament: String = "") -> Node:
	var gs: Node = GameStateScript.new()
	gs.puppy.name = "Biscuit"
	gs.player.name = "Sam"
	gs.puppy.temperament_id = temperament
	return gs


## Everything one test needs: the world under the root, a fresh UI injected into each of the
## world's Interactables, and a director on that UI with the real data and a fresh state.
func _setup(scene: PackedScene, temperament: String = "") -> Dictionary:
	var ui: UIScript = UIScript.new()
	ui.name = "SceneDialogueTestUI"
	_tree().root.add_child(ui)
	var world: Node = scene.instantiate()
	_tree().root.add_child(world)
	var found: Array[Interactable] = []
	for node: Node in _tree().get_nodes_in_group(Interactable.GROUP):
		if world.is_ancestor_of(node):
			node.set("ui", ui)
			found.append(node as Interactable)
	var gs: Node = _state(temperament)
	var db: DialogueDB = DialogueDB.load_default()
	assert_eq(db.get_errors(), PackedStringArray(), "data/dialogue loads with no errors")
	var d: DialogueDirector = DialogueDirector.new()
	d.name = "SceneDialogueTestDirector"
	d.ui = ui
	d.db = db
	d.state = gs
	_tree().root.add_child(d)
	assert_true(ui.has_dialogue_handler(), "the director registered on the fresh UI")
	return {"ui": ui, "world": world, "interactables": found, "state": gs, "director": d}


func _teardown(env: Dictionary) -> void:
	await _free(env["director"])
	await _free(env["world"])
	await _free(env["ui"])
	(env["state"] as Node).free()
	await _frames(1)
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "no input lock left")
	assert_false(UI.has_dialogue_handler(), "the UI autoload was never given a handler")
	assert_false(UI.is_dialogue_open(), "the UI autoload stayed idle")


func _only(env: Dictionary, interaction_id: String) -> Interactable:
	var found: Array[Interactable] = env["interactables"]
	var it: Interactable = null
	for node: Interactable in found:
		if node.interaction_id == interaction_id:
			it = node
			break
	assert_true(it != null, "the world has %s" % interaction_id)
	assert_eq(it.dialogue_id if it != null else "?", interaction_id, "the scene sets dialogue_id = interaction_id")
	return it


func _record(log: Array) -> Array[Callable]:
	var on_started := func(id: String) -> void: log.append("started:" + id)
	var on_ended := func(id: String) -> void: log.append("ended:" + id)
	Events.dialogue_started.connect(on_started)
	Events.dialogue_ended.connect(on_ended)
	return [on_started, on_ended]


func _unrecord(handlers: Array[Callable]) -> void:
	Events.dialogue_started.disconnect(handlers[0])
	Events.dialogue_ended.disconnect(handlers[1])


# --- Tests ---

func test_house_bowl_with_dialogue_id_runs_the_data_dialogue() -> void:
	var saved: Dictionary = GameState.to_dict()
	var env: Dictionary = _setup(HouseScene, "playful")
	var ui: UIScript = env["ui"]
	var gs: Node = env["state"]
	var d: DialogueDirector = env["director"]
	var bowl: Interactable = _only(env, "house.food_bowl")
	if bowl == null:
		await _teardown(env)
		return
	bowl.dialogue_id = bowl.interaction_id
	var seen: Array[String] = []
	var log: Array = []
	var handlers: Array[Callable] = _record(log)
	var st: Dictionary = _start(bowl.interact)
	assert_true(bowl.is_busy())
	assert_true(d.is_running(), "the director runs it")
	assert_eq(ui.get_current_line(), {"speaker": "", "text": "Biscuit's bowl is empty. The kibble bag sits right beside it.",
			"id": "house.food_bowl"}, "the data line, not the placeholder")
	seen.append(_line(ui))
	assert_true(await _press(ui, &"interact"))
	assert_eq(_line(ui), "Breakfast time?")
	assert_true(ui.is_choice_open())
	assert_eq(ui.get_choice_options(), PackedStringArray(["Fill the bowl", "Not yet"]))
	assert_eq(gs.get_flag(FED), null, "not fed before the choice")
	assert_true(await _press(ui, &"choice_1"))
	assert_eq(_line(ui), "You pour in a scoop of kibble. It rattles into the bowl.")
	assert_eq(gs.get_flag(FED), true, "filling set day1.fed_puppy on the director's state")
	seen.append(_line(ui))
	assert_true(await _press(ui, &"interact"))
	assert_has(_line(ui), "bounces around the bowl", "the playful reaction")
	seen.append(_line(ui))
	assert_true(await _press(ui, &"interact"))
	assert_true(await _wait_until(func() -> bool: return st["done"]), "interact() returned")
	assert_false(bowl.is_busy(), "the bowl is free again")
	assert_false(d.is_running())
	assert_false(ui.is_dialogue_open())
	assert_eq(log, ["started:house.food_bowl", "ended:house.food_bowl"], "one dialogue")
	for line: String in seen:
		assert_false(line in bowl.lines, "no placeholder line was shown")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	assert_eq(GameState.get_flag(FED), saved["flags"].get(FED), "the GameState autoload was not written")
	_unrecord(handlers)
	await _teardown(env)
	GameState.new_game()
	GameState.from_dict(saved)


func test_house_bowl_second_interaction_takes_the_fed_variant() -> void:
	var saved: Dictionary = GameState.to_dict()
	var env: Dictionary = _setup(HouseScene, "cautious")
	var ui: UIScript = env["ui"]
	var gs: Node = env["state"]
	var bowl: Interactable = _only(env, "house.food_bowl")
	if bowl == null:
		await _teardown(env)
		return
	bowl.dialogue_id = bowl.interaction_id
	gs.set_flag(FED)
	var bond: float = gs.puppy.get_stat("bond")
	var st: Dictionary = _start(bowl.interact)
	assert_eq(_line(ui), "The bowl is licked clean. Biscuit has already had breakfast.")
	assert_false(ui.is_choice_open())
	assert_true(await _press(ui, &"interact"))
	assert_true(await _wait_until(func() -> bool: return st["done"]))
	assert_false(bowl.is_busy())
	assert_eq(gs.puppy.get_stat("bond"), bond, "no repeated reward")
	await _teardown(env)
	GameState.new_game()
	GameState.from_dict(saved)


func test_house_bowl_without_dialogue_id_plays_the_placeholder_lines() -> void:
	var saved: Dictionary = GameState.to_dict()
	var env: Dictionary = _setup(HouseScene, "curious")
	var ui: UIScript = env["ui"]
	var gs: Node = env["state"]
	var d: DialogueDirector = env["director"]
	var bowl: Interactable = _only(env, "house.food_bowl")
	if bowl == null:
		await _teardown(env)
		return
	bowl.dialogue_id = ""  # the scene sets it; clear it for the placeholder path
	assert_true(bowl.lines.size() >= 1, "the scene has placeholder lines")
	var log: Array = []
	var handlers: Array[Callable] = _record(log)
	var st: Dictionary = _start(bowl.interact)
	assert_true(ui.is_dialogue_open())
	assert_false(d.is_running(), "the director was not consulted")
	assert_eq(ui.get_current_line(), {"speaker": bowl.speaker, "text": bowl.lines[0], "id": "house.food_bowl"},
			"the scene's first placeholder line")
	for i: int in range(1, bowl.lines.size()):
		assert_true(await _press(ui, &"interact"))
		assert_eq(_line(ui), bowl.lines[i])
		assert_false(ui.is_choice_open(), "placeholders have no menu")
	assert_true(await _press(ui, &"interact"))
	assert_true(await _wait_until(func() -> bool: return st["done"]))
	assert_false(bowl.is_busy())
	assert_false(d.is_running())
	assert_eq(gs.get_flag(FED), null, "no data dialogue ran: nothing set")
	assert_eq(log, ["started:house.food_bowl", "ended:house.food_bowl"])
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	_unrecord(handlers)
	await _teardown(env)
	GameState.new_game()
	GameState.from_dict(saved)


func test_neighborhood_sign_with_dialogue_id_shows_the_data_lines() -> void:
	var saved: Dictionary = GameState.to_dict()
	var env: Dictionary = _setup(NeighborhoodScene)
	var ui: UIScript = env["ui"]
	var gs: Node = env["state"]
	var d: DialogueDirector = env["director"]
	var sign: Interactable = _only(env, "neighborhood.sign")
	if sign == null:
		await _teardown(env)
		return
	sign.dialogue_id = sign.interaction_id
	var flags_before: Dictionary = gs.flags.duplicate(true)
	var log: Array = []
	var handlers: Array[Callable] = _record(log)
	var st: Dictionary = _start(sign.interact)
	assert_true(d.is_running())
	assert_eq(ui.get_current_line(), {"speaker": "",
			"text": "A small sign on a post: PLEASE KEEP DOGS ON A LEASH. THANK YOU, NEIGHBORS!",
			"id": "neighborhood.sign"})
	assert_false(_line(ui) in sign.lines, "not the placeholder")
	assert_true(await _press(ui, &"interact"))
	assert_eq(_line(ui), "Someone has drawn a little paw print in the corner.")
	assert_true(await _press(ui, &"interact"))
	assert_true(await _wait_until(func() -> bool: return st["done"]))
	assert_false(sign.is_busy())
	assert_false(ui.is_dialogue_open())
	assert_eq(gs.flags, flags_before, "the sign sets nothing")
	assert_eq(log, ["started:neighborhood.sign", "ended:neighborhood.sign"])
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	_unrecord(handlers)
	await _teardown(env)
	GameState.new_game()
	GameState.from_dict(saved)


func test_neighborhood_sign_without_dialogue_id_plays_the_placeholder() -> void:
	var saved: Dictionary = GameState.to_dict()
	var env: Dictionary = _setup(NeighborhoodScene)
	var ui: UIScript = env["ui"]
	var d: DialogueDirector = env["director"]
	var sign: Interactable = _only(env, "neighborhood.sign")
	if sign == null:
		await _teardown(env)
		return
	sign.dialogue_id = ""  # the scene sets it; clear it for the placeholder path
	var st: Dictionary = _start(sign.interact)
	assert_false(d.is_running(), "the director was not consulted")
	assert_eq(ui.get_current_line(), {"speaker": sign.speaker, "text": sign.lines[0], "id": "neighborhood.sign"})
	while ui.is_dialogue_open() and not st["done"]:
		if not await _press(ui, &"interact"):
			break
	assert_true(await _wait_until(func() -> bool: return st["done"]))
	assert_false(sign.is_busy())
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	await _teardown(env)
	GameState.new_game()
	GameState.from_dict(saved)

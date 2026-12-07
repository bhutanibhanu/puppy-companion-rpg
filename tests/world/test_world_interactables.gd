## world-m1 T3: the world scenes' Interactables. The house has the food bowl, toy basket, bed and
## leash; the neighborhood has the sign. Each sits on its `object:*` marker with
## `dialogue_id == interaction_id` (lanes.md §5). A player standing on a walkable neighbor and
## facing the prop finds it with Interactable.find_at. With the dialogue lane's DialogueDirector
## registered on a FRESH UI (real data/dialogue/, a FRESH game_state.gd instance), every prop plays
## its data dialogue, not its placeholder lines, and ends with no input lock left.
## Worlds are real scene instances under the tree root (no router), as in
## tests/dialogue/test_scene_dialogue.gd. The UI, SceneRouter and GameState autoloads are never
## driven (the fresh UI pushes its input locks on GameState; every test checks they are released
## and restores GameState). Every await has a budget; everything is freed.
extends "res://tests/test_case.gd"

const UIScript := preload("res://scripts/core/ui.gd")
const Interactable := preload("res://scripts/core/interactable.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const AsciiMap := preload("res://scripts/world/ascii_map.gd")
const DialogueDB := preload("res://scripts/dialogue/dialogue_db.gd")
const DialogueDirector := preload("res://scripts/dialogue/dialogue_director.gd")
const GameStateScript := preload("res://scripts/core/game_state.gd")
const PlayerScene := preload("res://scenes/actors/player/player.tscn")
const PlayerController := preload("res://scripts/core/player_controller.gd")
const HouseScene := preload("res://scenes/world/house.tscn")
const NeighborhoodScene := preload("res://scenes/world/neighborhood.tscn")

const WAIT_MS: int = 2000
const MAX_PRESSES: int = 40
const NO_LOCKS: PackedStringArray = []
const PUPPY_NAME: String = "Biscuit"
const PLAYER_NAME: String = "Sam"

## Per scene: the map and its Interactables as [node name, interaction_id (= dialogue_id), marker],
## in tree order.
const SCENES: Array = [
	["res://scenes/world/house.tscn", "res://data/maps/house.json", [
		["FoodBowl", "house.food_bowl", "object:food_bowl"],
		["ToyBasket", "house.toy_basket", "object:toy_basket"],
		["Bed", "house.bed", "object:bed"],
		["Leash", "house.leash", "object:leash"],
	]],
	["res://scenes/world/neighborhood.tscn", "res://data/maps/neighborhood.json", [
		["Sign", "neighborhood.sign", "object:sign"],
		["ParkSign", "neighborhood.park_sign", "object:park_sign"],
		["DiscoveryHedgehog", "neighborhood.discovery.hedgehog", "object:discovery_hedgehog"],
		["DiscoveryCat", "neighborhood.discovery.cat", "object:discovery_cat"],
		["DiscoveryDuckling", "neighborhood.discovery.duckling", "object:discovery_duckling"],
		["DiscoveryFrog", "neighborhood.discovery.frog", "object:discovery_frog"],
		["DiscoveryBunny", "neighborhood.discovery.bunny", "object:discovery_bunny"],
	]],
]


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


func _scene(path: String) -> PackedScene:
	return HouseScene if path == HouseScene.resource_path else NeighborhoodScene


## True for a core Interactable and for a subclass of it (world-m2: the Discovery nodes).
func _is_interactable(node: Node) -> bool:
	var script: Script = node.get_script() as Script
	return script == Interactable or (script != null and script.get_base_script() == Interactable)


## The world's Interactables that are its direct children, in tree order (no tree needed).
func _interactables(world: Node) -> Array[Interactable]:
	var out: Array[Interactable] = []
	for child: Node in world.get_children():
		if _is_interactable(child):
			out.append(child as Interactable)
	return out


func _find(world: Node, interaction_id: String) -> Interactable:
	for it: Interactable in _interactables(world):
		if it.interaction_id == interaction_id:
			return it
	return null


## A walkable, unoccupied 4-neighbor of `cell` that is not a door cell (so facing the prop from it
## is a real player position). Vector2i(-1, -1) if there is none.
func _front_cell(world: Node, cell: Vector2i) -> Vector2i:
	var grid: WorldGrid = world.call("get_grid")
	var doors: Array[Vector2i] = []
	var markers: Dictionary = world.call("get_markers")
	for name: String in markers:
		if name.begins_with("door:"):
			for c: Vector2i in markers[name]:
				doors.append(c)
	for n: Vector2i in WorldGrid.neighbors4(cell):
		if grid.in_bounds(n) and not grid.is_blocked(n) and not n in doors:
			return n
	return Vector2i(-1, -1)


## The speaker of the start node of `id` ("" when it names none).
func _first_data_speaker(db: DialogueDB, id: String) -> String:
	var d: Dictionary = db.get_dialogue(id)
	if d.is_empty():
		return ""
	var node: Dictionary = (d["nodes"] as Dictionary).get(d["start"], {})
	return String(node.get("speaker", ""))


## The first line the director shows for `id` on a fresh state (no flags, so no variant applies):
## the start node's first text panel, with the name tokens filled in.
func _first_data_line(db: DialogueDB, id: String) -> String:
	var d: Dictionary = db.get_dialogue(id)
	if d.is_empty():
		return ""
	var node: Dictionary = (d["nodes"] as Dictionary).get(d["start"], {})
	var text: Variant = node.get("text", "")
	var first: String = text if text is String else ((text as Array)[0] if not (text as Array).is_empty() else "")
	return first.replace("{puppy}", PUPPY_NAME).replace("{player}", PLAYER_NAME)


## The world under the root, a fresh UI injected into each of its Interactables, and a director on
## that UI with the real dialogue data and a fresh state.
func _setup(scene: PackedScene) -> Dictionary:
	var ui: UIScript = UIScript.new()
	ui.name = "WorldInteractablesTestUI"
	_tree().root.add_child(ui)
	var world: Node = scene.instantiate()
	_tree().root.add_child(world)
	for it: Interactable in _interactables(world):
		it.ui = ui
	var gs: Node = GameStateScript.new()
	gs.puppy.name = PUPPY_NAME
	gs.player.name = PLAYER_NAME
	var db: DialogueDB = DialogueDB.load_default()
	assert_eq(db.get_errors(), PackedStringArray(), "data/dialogue loads with no errors")
	var d: DialogueDirector = DialogueDirector.new()
	d.name = "WorldInteractablesTestDirector"
	d.ui = ui
	d.db = db
	d.state = gs
	_tree().root.add_child(d)
	# The scene's Discovery and ParkArrival nodes write flags: point them at the fresh state and UI.
	for child: Node in world.get_children():
		if "state" in child:
			child.set("state", gs)
			child.set("ui", ui)
	assert_true(ui.has_dialogue_handler(), "the director registered on the fresh UI")
	return {"ui": ui, "world": world, "state": gs, "director": d, "db": db}


func _teardown(env: Dictionary) -> void:
	await _free(env["director"])
	await _free(env["world"])
	await _free(env["ui"])
	(env["state"] as Node).free()
	await _frames(1)
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "no input lock left")
	assert_false(UI.has_dialogue_handler(), "the UI autoload was never given a handler")
	assert_false(UI.is_dialogue_open(), "the UI autoload stayed idle")


# --- Tests ---

func test_each_scene_has_exactly_its_interactables_with_dialogue_ids_on_their_markers() -> void:
	for s: Array in SCENES:
		var world: Node = _scene(s[0]).instantiate()
		var map: AsciiMap = AsciiMap.load_file(s[1])
		var expected: Array = s[2]
		var found: Array[Interactable] = _interactables(world)
		var got: Array = []
		for it: Interactable in found:
			got.append([String(it.name), it.interaction_id, it.marker])
		assert_eq(got, expected, "the Interactables of %s (node, id, marker), in tree order" % s[0])
		var in_group: int = 0
		for node: Node in world.find_children("*", "", true, false):
			if _is_interactable(node):
				in_group += 1
		assert_eq(in_group, expected.size(), "no other Interactable anywhere in %s" % s[0])
		for it: Interactable in found:
			var id: String = it.interaction_id
			assert_eq(it.dialogue_id, id, "%s: dialogue_id = interaction_id" % id)
			assert_eq(it.get_dialogue_key(), id, "%s: dialogue key" % id)
			# World-m2 discoveries are narration (no speaker); every other prop names one.
			if not id.begins_with("neighborhood.discovery."):
				assert_false(it.speaker.is_empty(), "%s: a placeholder speaker" % id)
			assert_true(it.lines.size() >= 1 and it.lines.size() <= 2, "%s: 1-2 placeholder lines" % id)
			assert_false(it.follow_owner_cell, "%s: a fixed prop" % id)
			var cells: Array[Vector2i] = map.get_marker_cells(it.marker)
			assert_eq(cells.size(), 1, "%s: %s is one cell on the map" % [id, it.marker])
			assert_eq(it.get_cells(), cells, "%s: its cells are its marker's" % id)
		world.free()


func test_dialogue_ids_exist_in_the_dialogue_data() -> void:
	var db: DialogueDB = DialogueDB.load_default()
	assert_eq(db.get_errors(), PackedStringArray(), "data/dialogue loads with no errors")
	for s: Array in SCENES:
		for e: Array in s[2]:
			assert_true(db.has(e[1]), "data/dialogue/ has %s" % e[1])
			assert_false(_first_data_line(db, e[1]).is_empty(), "%s starts with a line" % e[1])


func test_player_facing_each_prop_finds_it() -> void:
	for s: Array in SCENES:
		var world: Node = _scene(s[0]).instantiate()
		_tree().root.add_child(world)
		for e: Array in s[2]:
			var it: Interactable = _find(world, e[1])
			assert_true(it != null, "%s is in the scene" % e[1])
			if it == null:
				continue
			var cell: Vector2i = world.call("get_marker_cell", e[2])
			var front: Vector2i = _front_cell(world, cell)
			assert_true(front != Vector2i(-1, -1), "%s at %s has a walkable neighbor" % [e[1], cell])
			if front == Vector2i(-1, -1):
				continue
			var player: PlayerController = PlayerScene.instantiate()
			world.get_node("Actors").add_child(player)
			assert_true(player.setup(world.call("get_grid"), front, cell - front),
					"player at %s facing %s" % [front, e[1]])
			var mover: Node = player.get_mover()
			assert_eq(mover.get("cell") + mover.get("facing"), cell, "the facing cell is the prop's")
			assert_eq(Interactable.find_at(world, mover.get("cell") + mover.get("facing")), it,
					"find_at(facing cell) = %s" % e[1])
			assert_true(Interactable.find_at(world, front) != it, "not found from the player's own cell")
			player.get_mover().release()
			world.get_node("Actors").remove_child(player)
			player.free()
		await _free(world)


func test_each_prop_plays_its_data_dialogue_through_the_director() -> void:
	var saved: Dictionary = GameState.to_dict()
	for s: Array in SCENES:
		for e: Array in s[2]:
			await _run_prop(_scene(s[0]), e[1])
	GameState.new_game()
	GameState.from_dict(saved)


## Interacts with one prop through a fresh UI + director and plays the dialogue to its end:
## advance lines, pick the first option where a menu opens.
func _run_prop(scene: PackedScene, id: String) -> void:
	var env: Dictionary = _setup(scene)
	var ui: UIScript = env["ui"]
	var d: DialogueDirector = env["director"]
	var it: Interactable = _find(env["world"], id)
	assert_true(it != null, "%s is in the scene" % id)
	if it == null:
		await _teardown(env)
		return
	var expected_first: String = _first_data_line(env["db"], id)
	var log: Array = []
	var on_started := func(k: String) -> void: log.append("started:" + k)
	var on_ended := func(k: String) -> void: log.append("ended:" + k)
	Events.dialogue_started.connect(on_started)
	Events.dialogue_ended.connect(on_ended)
	var st: Dictionary = _start(it.interact)
	assert_true(it.is_busy(), "%s is busy" % id)
	assert_true(d.is_running(), "%s: the director runs it" % id)
	assert_eq(ui.get_current_line(), {"speaker": _first_data_speaker(env["db"], id), "text": expected_first, "id": id},
			"%s: the first line comes from data/dialogue/" % id)
	var seen: Array[String] = [_line(ui)]
	var presses: int = 0
	while not st["done"] and presses < MAX_PRESSES:
		presses += 1
		if ui.is_choice_open():
			assert_true(await _press(ui, &"choice_1"), "%s: picked the first option" % id)
		elif ui.is_dialogue_open():
			assert_true(await _press(ui, &"interact"), "%s: advanced" % id)
		else:
			await _frames(1)
		if ui.is_dialogue_open():
			seen.append(_line(ui))
	assert_true(await _wait_until(func() -> bool: return st["done"]), "%s: interact() returned" % id)
	assert_false(it.is_busy(), "%s is free again" % id)
	assert_false(d.is_running(), "%s: the director finished" % id)
	assert_false(ui.is_dialogue_open(), "%s: the panel closed" % id)
	assert_eq(log, ["started:" + id, "ended:" + id], "%s: one dialogue" % id)
	for line: String in seen:
		assert_false(line in it.lines, "%s: no placeholder line was shown (%s)" % [id, line])
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "%s: no input lock left" % id)
	Events.dialogue_started.disconnect(on_started)
	Events.dialogue_ended.disconnect(on_ended)
	await _teardown(env)

## T11: Interactable cells (map marker, explicit, moving owner), find_at (interactables and
## interact-trigger doors, only in the given world), the player controller's interact decision
## (facing, locks, mid-step), the graybox scenes' interactables, and the end-to-end input
## hygiene: one E press opens the bowl's dialogue without advancing it, the press that closes it
## never re-triggers the bowl (in both tree orders), and held keys or echoes do nothing.
## Worlds are real house/neighborhood scene instances under the tree root. The UI is a FRESH
## ui.gd instance injected into the interactables (the UI autoload stays idle). Every wait has a
## time budget, everything is freed, and every pushed lock or pressed action is released.
extends "res://tests/test_case.gd"

const Interactable := preload("res://scripts/core/interactable.gd")
const UIScript := preload("res://scripts/core/ui.gd")
const Door := preload("res://scripts/world/door.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const AsciiMap := preload("res://scripts/world/ascii_map.gd")
const PlayerScene := preload("res://scenes/actors/player/player.tscn")
const PlayerController := preload("res://scripts/core/player_controller.gd")
const HouseScene := preload("res://scenes/world/house.tscn")
const NeighborhoodScene := preload("res://scenes/world/neighborhood.tscn")

const STEP: float = 0.02
const WAIT_MS: int = 2000
const LOCK_REASON: String = "test_interactable"
## The bowl is at (10, 1) in data/maps/house.json; (10, 2) below it is floor.
const BOWL_CELL: Vector2i = Vector2i(10, 1)
const BELOW_BOWL: Vector2i = Vector2i(10, 2)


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


func _ui() -> UIScript:
	var ui: UIScript = UIScript.new()
	ui.name = "TestUI"
	_tree().root.add_child(ui)
	return ui


func _house() -> Node2D:
	var world: Node2D = HouseScene.instantiate()
	_tree().root.add_child(world)
	return world


## The Interactables that are direct children of `world` (no tree needed).
func _interactables(world: Node) -> Array[Node]:
	var out: Array[Node] = []
	for child: Node in world.get_children():
		var script: Script = child.get_script() as Script
		# Core Interactables and their subclasses (world-m2: the neighborhood's Discovery nodes).
		if script == Interactable or (script != null and script.get_base_script() == Interactable):
			out.append(child)
	return out


func _player(world: Node, cell: Vector2i, facing: Vector2i) -> PlayerController:
	var player: PlayerController = PlayerScene.instantiate()
	player.get_mover().step_time = STEP
	world.get_node("Actors").add_child(player)
	assert_true(player.setup(world.call("get_grid"), cell, facing), "player setup at %s" % [cell])
	return player


## A bare actor (Node2D + GridMover) under the world's Actors, set up on its grid.
func _npc(world: Node, cell: Vector2i) -> Node2D:
	var npc := Node2D.new()
	npc.name = "Npc"
	var mover: GridMover = GridMover.new()
	mover.name = "GridMover"
	mover.step_time = STEP
	npc.add_child(mover)
	world.get_node("Actors").add_child(npc)
	assert_true(mover.setup(world.call("get_grid"), cell), "npc setup at %s" % [cell])
	return npc


func _key_e(echo: bool = false) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_E
	event.pressed = true
	event.echo = echo
	return event


# --- Cells ---------------------------------------------------------------------------------

func test_each_world_scene_has_its_interactables_on_their_markers() -> void:
	# Per scene: [interaction_id (= dialogue_id), marker], in tree order (FoodBowl stays first).
	var cases: Array = [
		[HouseScene, "res://data/maps/house.json", [
			["house.food_bowl", "object:food_bowl"],
			["house.toy_basket", "object:toy_basket"],
			["house.bed", "object:bed"],
			["house.leash", "object:leash"],
		]],
		[NeighborhoodScene, "res://data/maps/neighborhood.json", [
			["neighborhood.sign", "object:sign"],
			["neighborhood.park_sign", "object:park_sign"],
			["neighborhood.discovery.hedgehog", "object:discovery_hedgehog"],
			["neighborhood.discovery.cat", "object:discovery_cat"],
			["neighborhood.discovery.duckling", "object:discovery_duckling"],
			["neighborhood.discovery.frog", "object:discovery_frog"],
			["neighborhood.discovery.bunny", "object:discovery_bunny"],
		]],
	]
	for c: Array in cases:
		var world: Node = (c[0] as PackedScene).instantiate()
		var map: AsciiMap = AsciiMap.load_file(c[1])
		var expected: Array = c[2]
		var found: Array[Node] = _interactables(world)
		var ids: Array = []
		for node: Node in found:
			ids.append((node as Interactable).interaction_id)
		var want_ids: Array = []
		for e: Array in expected:
			want_ids.append(e[0])
		assert_eq(ids, want_ids, "the Interactables in %s" % c[1])
		for i: int in mini(found.size(), expected.size()):
			var it: Interactable = found[i]
			var id: String = expected[i][0]
			var marker: String = expected[i][1]
			assert_eq(it.marker, marker, "%s marker" % id)
			assert_eq(it.dialogue_id, id, "%s: dialogue_id = interaction_id" % id)
			assert_eq(it.get_dialogue_key(), id, "%s dialogue key" % id)
			# World-m2 discoveries are narration (no speaker); every other prop names one.
			if not id.begins_with("neighborhood.discovery."):
				assert_false(it.speaker.is_empty(), "%s has a placeholder speaker" % id)
			assert_true(it.lines.size() >= 1 and it.lines.size() <= 3, "%s: 1-3 placeholder lines" % id)
			assert_false(map.get_marker_cells(marker).is_empty(), "%s: the map has %s" % [id, marker])
			assert_eq(it.get_cells(), map.get_marker_cells(marker), "%s: cells from the map marker" % id)
		world.free()


func test_explicit_cells_and_no_world_marker() -> void:
	var it: Interactable = Interactable.new()
	it.cells = [Vector2i(1, 1), Vector2i(2, 1)] as Array[Vector2i]
	var cells: Array[Vector2i] = it.get_cells()
	assert_eq(cells, [Vector2i(1, 1), Vector2i(2, 1)] as Array[Vector2i])
	cells.append(Vector2i(9, 9))
	assert_false(it.has_cell(Vector2i(9, 9)), "get_cells returns a copy")
	assert_true(it.has_cell(Vector2i(2, 1)))
	it.marker = "object:food_bowl"
	assert_eq(it.get_cells(), [] as Array[Vector2i], "a marker with no world: no cells")
	it.dialogue_id = "bowl_intro"
	assert_eq(it.get_dialogue_key(), "bowl_intro")
	it.free()


func test_follow_owner_cell_tracks_the_owner_after_it_steps() -> void:
	var world: Node2D = _house()
	var npc: Node2D = _npc(world, Vector2i(9, 4))
	var it: Interactable = Interactable.new()
	it.follow_owner_cell = true
	it.cells = [Vector2i(1, 1)] as Array[Vector2i]  # ignored when following the owner
	it.interaction_id = "test.npc"
	it.speaker = "Neighbor"
	it.lines = PackedStringArray(["Hello!"])
	npc.add_child(it)
	var player: PlayerController = _player(world, Vector2i(10, 5), Vector2i.UP)
	assert_eq(it.get_cells(), [Vector2i(9, 4)] as Array[Vector2i])
	assert_eq(Interactable.find_at(world, Vector2i(10, 4)), null, "nothing in front of the player yet")
	assert_eq(player.try_interact(), null)
	var mover: GridMover = npc.get_node("GridMover")
	assert_true(mover.try_step(Vector2i.RIGHT))
	assert_eq(it.get_cells(), [Vector2i(10, 4)] as Array[Vector2i], "the step target while mid-step")
	assert_true(await _wait_until(func() -> bool: return not mover.is_moving()), "npc step finished")
	assert_eq(it.get_cells(), [Vector2i(10, 4)] as Array[Vector2i], "the owner's new cell")
	assert_eq(Interactable.find_at(world, Vector2i(9, 4)), null, "not the old cell")
	assert_eq(Interactable.find_at(world, Vector2i(10, 4)), it, "found at the new cell")
	var got: Array = []
	var on_req := func(t: Node) -> void: got.append(t)
	Events.interaction_requested.connect(on_req)
	it.ui = _ui()
	assert_eq(player.try_interact(), it, "facing the moved NPC targets it")
	Events.interaction_requested.disconnect(on_req)
	assert_eq(got, [it])
	var ui: UIScript = it.ui
	assert_eq(ui.get_current_line(), {"speaker": "Neighbor", "text": "Hello!", "id": "test.npc"})
	await _frames(1)
	ui.advance()
	assert_false(GameState.is_input_locked())
	await _free(ui)
	await _free(world)


func test_follow_owner_cell_without_a_mover_or_grid() -> void:
	var world: Node2D = _house()
	var actor := Node2D.new()
	world.get_node("Actors").add_child(actor)
	var it: Interactable = Interactable.new()
	it.follow_owner_cell = true
	actor.add_child(it)
	assert_eq(it.get_cells(), [] as Array[Vector2i], "owner not on a grid: no cell")
	var grid: WorldGrid = world.call("get_grid")
	assert_true(grid.occupy(actor, Vector2i(4, 4)))
	assert_eq(it.get_cells(), [Vector2i(4, 4)] as Array[Vector2i], "falls back to grid occupancy")
	grid.vacate(actor)
	var loose: Interactable = Interactable.new()
	loose.follow_owner_cell = true
	assert_eq(loose.get_cells(), [] as Array[Vector2i], "no parent: no cell")
	loose.free()
	await _free(world)


# --- find_at -------------------------------------------------------------------------------

func test_find_at_finds_interactables_and_interact_doors_in_that_world_only() -> void:
	var a: Node2D = _house()
	var b: Node2D = _house()
	var bowl_a: Node = _interactables(a)[0]
	var bowl_b: Node = _interactables(b)[0]
	assert_eq(Interactable.find_at(a, BOWL_CELL), bowl_a)
	assert_eq(Interactable.find_at(b, BOWL_CELL), bowl_b, "each world finds its own")
	assert_eq(Interactable.find_at(a, Vector2i(5, 5)), null)
	assert_eq(Interactable.find_at(null, BOWL_CELL), null)
	var door_cell: Vector2i = AsciiMap.load_file("res://data/maps/house.json").get_marker_cell("door:front")
	var door: Door = Door.new()
	door.trigger = Door.TRIGGER_INTERACT
	door.cells = [door_cell] as Array[Vector2i]
	a.add_child(door)
	var step_door: Door = Door.new()
	step_door.trigger = Door.TRIGGER_STEP
	step_door.cells = [Vector2i(3, 3)] as Array[Vector2i]
	a.add_child(step_door)
	assert_eq(Interactable.find_at(a, door_cell), door, "interact door found")
	assert_eq(Interactable.find_at(b, door_cell), null, "not from another world")
	assert_eq(Interactable.find_at(a, Vector2i(3, 3)), null, "step doors are not interact targets")
	var shared: Interactable = Interactable.new()
	shared.cells = [door_cell] as Array[Vector2i]
	a.add_child(shared)
	assert_eq(Interactable.find_at(a, door_cell), shared, "Interactables before doors")
	await _free(b)
	await _free(a)


# --- Player interact decision --------------------------------------------------------------

func test_player_facing_the_bowl_emits_and_its_lines_show() -> void:
	var ui: UIScript = _ui()
	var world: Node2D = _house()
	var bowl: Interactable = _interactables(world)[0]
	bowl.ui = ui
	var player: PlayerController = _player(world, BELOW_BOWL, Vector2i.UP)
	var got: Array = []
	var ids: Array = []
	var on_req := func(t: Node) -> void: got.append(t)
	var on_end := func(id: String) -> void: ids.append(id)
	Events.interaction_requested.connect(on_req)
	Events.dialogue_ended.connect(on_end)
	assert_eq(player.try_interact(), bowl)
	assert_eq(got, [bowl], "Events.interaction_requested(bowl)")
	assert_true(ui.is_dialogue_open(), "the bowl's lines show")
	assert_eq(ui.get_current_line(), {"speaker": bowl.speaker, "text": bowl.lines[0], "id": "house.food_bowl"})
	assert_true(bowl.is_busy())
	assert_eq(player.try_interact(), null, "locked by the dialogue: no second request")
	Events.interaction_requested.emit(bowl)
	assert_eq(ui.get_queue_size(), bowl.lines.size(), "a busy bowl ignores a second request")
	for i: int in bowl.lines.size():
		await _frames(1)
		assert_eq(ui.get_current_line().get("text"), bowl.lines[i])
		ui.advance()
	assert_false(ui.is_dialogue_open())
	assert_false(bowl.is_busy())
	assert_eq(ids, ["house.food_bowl"])
	assert_false(GameState.is_input_locked())
	Events.interaction_requested.disconnect(on_req)
	Events.dialogue_ended.disconnect(on_end)
	await _free(world)
	await _free(ui)


func test_facing_nothing_locked_or_mid_step_emits_nothing() -> void:
	var ui: UIScript = _ui()
	var world: Node2D = _house()
	_interactables(world)[0].set("ui", ui)
	var got: Array = []
	var on_req := func(t: Node) -> void: got.append(t)
	Events.interaction_requested.connect(on_req)
	var player: PlayerController = _player(world, Vector2i(5, 5), Vector2i.DOWN)
	assert_eq(player.try_interact(), null, "facing an empty rug cell")
	player.get_mover().place(BELOW_BOWL, Vector2i.UP)
	GameState.push_input_lock(LOCK_REASON)
	var locked_target: Node = player.try_interact()
	GameState.pop_input_lock(LOCK_REASON)
	assert_eq(locked_target, null, "locked: nothing")
	player.get_mover().place(Vector2i(10, 3), Vector2i.UP)
	assert_true(player.try_move(Vector2i.UP), "start a step toward the bowl")
	assert_eq(player.try_interact(), null, "mid-step: nothing")
	assert_eq(got, [])
	assert_true(await _wait_until(func() -> bool: return not player.get_mover().is_moving()))
	assert_eq(player.get_mover().cell, BELOW_BOWL)
	assert_eq(player.try_interact(), _interactables(world)[0], "idle and facing the bowl")
	assert_eq(got.size(), 1)
	Events.interaction_requested.disconnect(on_req)
	while ui.is_dialogue_open():
		await _frames(1)
		ui.advance()
	await _free(world)
	await _free(ui)


func test_player_outside_any_world_finds_nothing() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(Rect2i(0, 0, 6, 6))
	var player: PlayerController = PlayerScene.instantiate()
	_tree().root.add_child(player)
	player.setup(grid, Vector2i(2, 2), Vector2i.UP)
	assert_eq(SceneRouter.get_world(), null, "the router autoload has no world in tests")
	assert_eq(player.try_interact(), null)
	await _free(player)


# --- End-to-end input hygiene --------------------------------------------------------------

## Real E key events through the root viewport. `ui_first` = the UI node is added to the tree
## before the world (so the world's nodes are dispatched to first among siblings), else after.
func _run_hygiene(ui_first: bool) -> void:
	var ui: UIScript = _ui() if ui_first else null
	var world: Node2D = _house()
	if not ui_first:
		ui = _ui()
	var bowl: Interactable = _interactables(world)[0]
	bowl.ui = ui
	var player: PlayerController = _player(world, BELOW_BOWL, Vector2i.UP)
	var got: Array = []
	var on_req := func(t: Node) -> void: got.append(t)
	Events.interaction_requested.connect(on_req)
	var root: Window = _tree().root
	var label: String = "ui first" if ui_first else "world first"

	root.push_input(_key_e())
	assert_eq(got.size(), 1, "%s: one press, one request" % label)
	assert_true(ui.is_dialogue_open(), "%s: opened" % label)
	assert_eq(ui.get_current_line().get("text"), bowl.lines[0], "%s: the opening press did not advance" % label)
	await _frames(2)
	root.push_input(_key_e(true))
	assert_eq(ui.get_current_line().get("text"), bowl.lines[0], "%s: an echo does not advance" % label)
	for i: int in range(1, bowl.lines.size()):
		root.push_input(_key_e())
		assert_eq(ui.get_current_line().get("text"), bowl.lines[i], "%s: E advanced to line %d" % [label, i + 1])
		await _frames(2)
	root.push_input(_key_e())
	assert_false(ui.is_dialogue_open(), "%s: E on the last line closed it" % label)
	assert_eq(got.size(), 1, "%s: the closing press did not re-trigger the bowl" % label)
	assert_false(GameState.is_input_locked(), "%s: unlocked" % label)
	# The key is still down in the following frames (held / just pressed): nothing reopens.
	Input.action_press(&"interact")
	await _frames(3)
	root.push_input(_key_e(true))
	await _frames(1)
	Input.action_release(&"interact")
	assert_false(ui.is_dialogue_open(), "%s: stays closed while the key is held" % label)
	assert_eq(got.size(), 1, "%s: no request from a held key or its echo" % label)
	# A fresh press works again.
	root.push_input(_key_e())
	assert_eq(got.size(), 2, "%s: a new press interacts again" % label)
	assert_true(ui.is_dialogue_open())
	for i: int in bowl.lines.size():
		await _frames(1)
		root.push_input(_key_e())
	assert_false(ui.is_dialogue_open(), "%s: closed again" % label)
	assert_eq(got.size(), 2)
	Events.interaction_requested.disconnect(on_req)
	await _free(player)
	await _free(world)
	await _free(ui)


func test_e_opens_without_advancing_and_closing_never_retriggers_ui_first() -> void:
	await _run_hygiene(true)


func test_e_opens_without_advancing_and_closing_never_retriggers_world_first() -> void:
	await _run_hygiene(false)


func test_player_cannot_step_or_turn_while_a_dialogue_or_choice_is_open() -> void:
	var ui: UIScript = _ui()
	var world: Node2D = _house()
	var player: PlayerController = _player(world, Vector2i(5, 5), Vector2i.DOWN)
	ui.say("A", "line")
	assert_false(player.try_move(Vector2i.LEFT), "dialogue open: no step")
	assert_eq(player.get_mover().facing, Vector2i.DOWN, "...and no turn")
	await _frames(1)
	ui.advance()
	ui.choose(PackedStringArray(["a"]))
	assert_false(player.try_move(Vector2i.LEFT), "choice open: no step")
	await _frames(1)
	ui.handle_action(&"confirm")
	assert_true(player.try_move(Vector2i.LEFT), "closed: steps again")
	assert_true(await _wait_until(func() -> bool: return not player.get_mover().is_moving()))
	await _free(world)
	await _free(ui)

## puppy-m1 T6: DogController context reactions. Notice: Events.interaction_requested(target) with
## an Interactable-like target (tests/fixtures/puppy/cell_target.gd) or a Door-like one
## (door_like_target.gd) near the dog. Arrival: a scene change through a fresh SceneRouter.
## Dogs have auto_tick = false; every wait has a time budget (_wait_until). Each test frees what
## it created and restores GameState.
extends "res://tests/test_case.gd"

const DogController := preload("res://scripts/puppy/dog_controller.gd")
const DogScene := preload("res://scenes/actors/dog/dog.tscn")
const PuppyBrain := preload("res://scripts/puppy/puppy_brain.gd")
const TrailFollow := preload("res://scripts/puppy/trail_follow.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const Interactable := preload("res://scripts/core/interactable.gd")
const SceneRouterScript := preload("res://scripts/core/scene_router.gd")
const UIScript := preload("res://scripts/core/ui.gd")
const PlayerScene := preload("res://scenes/actors/player/player.tscn")
const PlayerController := preload("res://scripts/core/player_controller.gd")
const CellTarget := preload("res://tests/fixtures/puppy/cell_target.gd")
const DoorLikeTarget := preload("res://tests/fixtures/puppy/door_like_target.gd")

## 12 x 8 cells, (0,0)..(11,7).
const BOUNDS: Rect2i = Rect2i(0, 0, 12, 8)
const STEP: float = 0.02
const FADE: float = 0.01
const WAIT_MS: int = 3000
const R: Vector2i = Vector2i.RIGHT
const L: Vector2i = Vector2i.LEFT
const U: Vector2i = Vector2i.UP
const D: Vector2i = Vector2i.DOWN
const LEADER_CELL: Vector2i = Vector2i(5, 3)
const DOG_CELL: Vector2i = Vector2i(4, 3)
const NAME: String = "Rex"
const EXPECTED_KIND: Dictionary = {"curious": "curious", "cautious": "uneasy", "playful": "excited"}


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _actor(grid: WorldGrid, cell: Vector2i, facing: Vector2i = D) -> Node2D:
	var actor := Node2D.new()
	var mover: GridMover = GridMover.new()
	mover.name = "GridMover"
	mover.step_time = STEP
	actor.add_child(mover)
	_tree().root.add_child(actor)
	assert_true(mover.setup(grid, cell, facing), "setup at %s" % [cell])
	return actor


func _mover(actor: Node) -> GridMover:
	return actor.get_node("GridMover") as GridMover


func _new_dog() -> DogController:
	var dog: DogController = DogScene.instantiate()
	dog.auto_tick = false
	dog.get_mover().step_time = STEP
	_tree().root.add_child(dog)
	return dog


## Leader on LEADER_CELL facing right, a dog named NAME of `temperament` on DOG_CELL facing
## right, following it. Returns [leader, dog].
func _pair(grid: WorldGrid, temperament: String) -> Array:
	var leader: Node2D = _actor(grid, LEADER_CELL, R)
	var dog: DogController = _new_dog()
	assert_true(dog.setup_follow(_mover(leader), grid, DOG_CELL, R), "dog set up beside the leader")
	dog.apply_temperament(temperament)
	dog.dog_name = NAME
	return [leader, dog]


func _target(cells: Array[Vector2i]) -> Node:
	var t: Node = CellTarget.new()
	t.set("cells_out", cells)
	return t


func _free(nodes: Array) -> void:
	for n: Variant in nodes:
		if is_instance_valid(n):
			(n as Node).free()


func _wait_until(cond: Callable) -> bool:
	var deadline: int = Time.get_ticks_msec() + WAIT_MS
	while not cond.call() and Time.get_ticks_msec() < deadline:
		await _tree().process_frame
	return cond.call()


## Asserts the dog shows no reaction and still faces `facing`.
func _assert_no_reaction(dog: DogController, facing: Vector2i, what: String) -> void:
	assert_eq(dog.get_emote_text(), "", "%s: no emote" % what)
	assert_false(dog.get_state() == PuppyBrain.State.REACT, "%s: not reacting" % what)
	assert_eq(dog.get_mover().facing, facing, "%s: facing unchanged" % what)


# --- notice -------------------------------------------------------------------------------------

func test_notice_in_range_faces_the_target_and_shows_the_temperament_emote() -> void:
	for temperament: String in EXPECTED_KIND:
		var kind: String = EXPECTED_KIND[temperament]
		var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
		var parts: Array = _pair(grid, temperament)
		var leader: Node2D = parts[0]
		var dog: DogController = parts[1]
		var leash: int = dog.follow.leash_max
		assert_true(leash >= 2, "leash allows the off-axis case")
		# Exactly at the leash, mostly below: faces down.
		var cell: Vector2i = DOG_CELL + Vector2i(-1, leash - 1)
		assert_eq(WorldGrid.manhattan(DOG_CELL, cell), leash)
		var target: Node = _target([cell] as Array[Vector2i])
		Events.interaction_requested.emit(target)
		assert_eq(dog.get_mover().facing, D, "%s: turned toward the target" % temperament)
		assert_eq(dog.get_mover().cell, DOG_CELL, "%s: turned in place" % temperament)
		assert_false(dog.get_mover().is_moving(), "%s: no step" % temperament)
		assert_eq(dog.get_state(), PuppyBrain.State.REACT, temperament)
		assert_eq(dog.brain.get_emote_kind(), kind, "%s: its reaction_emote" % temperament)
		assert_eq(dog.get_emote_text(), dog.data.get_emote(kind), temperament)
		assert_eq(dog.describe(), dog.data.describe("react_" + kind, NAME), "%s: describes the reaction" % temperament)
		_free([dog, leader, target])


func test_notice_ignores_out_of_range_held_cellless_and_null_targets() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var parts: Array = _pair(grid, "playful")
	var leader: Node2D = parts[0]
	var dog: DogController = parts[1]
	var leash: int = dog.follow.leash_max

	var far: Node = _target([DOG_CELL + D * (leash + 1)] as Array[Vector2i])
	Events.interaction_requested.emit(far)
	_assert_no_reaction(dog, R, "out of range")

	var cellless: Node = Node.new()
	Events.interaction_requested.emit(cellless)
	_assert_no_reaction(dog, R, "no cells property or method")
	var empty: Node = _target([] as Array[Vector2i])
	Events.interaction_requested.emit(empty)
	_assert_no_reaction(dog, R, "empty get_cells()")

	Events.interaction_requested.emit(null)
	_assert_no_reaction(dog, R, "null target")

	var near: Node = _target([DOG_CELL + U] as Array[Vector2i])
	dog.hold()
	Events.interaction_requested.emit(near)
	assert_eq(dog.get_emote_text(), "", "held: no emote")
	assert_eq(dog.get_state(), PuppyBrain.State.HELD, "held: stays HELD")
	assert_eq(dog.get_mover().facing, R, "held: facing unchanged")

	# Released (back beside the leader, within the leash): the same target is noticed.
	assert_true(dog.release())
	Events.interaction_requested.emit(near)
	assert_eq(dog.get_mover().facing, U)
	assert_eq(dog.get_emote_text(), dog.data.get_emote("excited"))
	_free([dog, leader, far, cellless, empty, near])


func test_notice_on_the_dogs_own_cell_reacts_without_turning() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var parts: Array = _pair(grid, "curious")
	var leader: Node2D = parts[0]
	var dog: DogController = parts[1]
	var target: Node = _target([DOG_CELL] as Array[Vector2i])
	Events.interaction_requested.emit(target)
	assert_eq(dog.get_mover().facing, R, "no direction to face")
	assert_eq(dog.get_emote_text(), dog.data.get_emote("curious"))
	_free([dog, leader, target])


func test_notice_mid_step_reacts_without_turning() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var parts: Array = _pair(grid, "cautious")
	var leader: Node2D = parts[0]
	var dog: DogController = parts[1]
	assert_true(dog.get_mover().try_step(U), "dog starts a step up")
	var target: Node = _target([DOG_CELL + D] as Array[Vector2i])
	Events.interaction_requested.emit(target)
	assert_eq(dog.get_mover().facing, U, "mid-step: no turn")
	assert_eq(dog.get_emote_text(), dog.data.get_emote("uneasy"), "still reacts")
	assert_true(await _wait_until(func() -> bool: return not dog.get_mover().is_moving()), "step finished in time")
	_free([dog, leader, target])


func test_notice_door_like_target_with_a_cells_property() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var parts: Array = _pair(grid, "curious")
	var leader: Node2D = parts[0]
	var dog: DogController = parts[1]
	var door: Node = DoorLikeTarget.new()
	door.set("cells", [DOG_CELL + L * 2, DOG_CELL + L * 2 + D] as Array[Vector2i])
	assert_eq(DogController.target_cells(door), [DOG_CELL + L * 2, DOG_CELL + L * 2 + D] as Array[Vector2i])
	Events.interaction_requested.emit(door)
	assert_eq(dog.get_mover().facing, L, "faces the door's first cell")
	assert_eq(dog.get_emote_text(), dog.data.get_emote("curious"))
	_free([dog, leader, door])


func test_notice_works_with_a_real_interactable() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var parts: Array = _pair(grid, "playful")
	var leader: Node2D = parts[0]
	var dog: DogController = parts[1]
	var ui: UIScript = UIScript.new()
	_tree().root.add_child(ui)
	var it: Interactable = Interactable.new()
	it.ui = ui
	it.cells = [DOG_CELL + U * 2] as Array[Vector2i]
	assert_eq(DogController.target_cells(it), it.cells, "get_cells() wins over the property")
	# Not in the tree: it doesn't run its own interaction, the dog still notices it.
	Events.interaction_requested.emit(it)
	assert_eq(dog.get_mover().facing, U)
	assert_eq(dog.get_emote_text(), dog.data.get_emote("excited"))
	_free([dog, leader, it, ui])


func test_unplaced_and_npc_dogs_never_notice() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var loose: DogController = _new_dog()  # no leader, not on a grid
	loose.apply_temperament("playful")
	var leader: Node2D = _actor(grid, LEADER_CELL, R)
	var npc: DogController = DogScene.instantiate()
	npc.auto_tick = false
	npc.configure("Cooper", "playful", Color.html("#8b5a2b"))
	_tree().root.add_child(npc)
	assert_true(npc.setup_follow(_mover(leader), grid, DOG_CELL, R))
	var target: Node = _target([DOG_CELL + U] as Array[Vector2i])
	Events.interaction_requested.emit(target)
	assert_eq(loose.get_emote_text(), "", "unplaced dog: no reaction")
	_assert_no_reaction(npc, R, "NPC dog")
	assert_eq(npc.describe(), npc.data.describe("follow", "Cooper"))
	# Its reactions come from react() (npc / encounter lanes).
	assert_true(npc.react("excited"))
	assert_eq(npc.get_emote_text(), npc.data.get_emote("excited"))
	_free([loose, npc, leader, target])


func test_signal_connections_follow_the_tree() -> void:
	var dog: DogController = _new_dog()
	assert_true(Events.interaction_requested.is_connected(dog._on_interaction_requested), "connected in the tree")
	_tree().root.remove_child(dog)
	assert_false(Events.interaction_requested.is_connected(dog._on_interaction_requested), "disconnected outside it")
	_tree().root.add_child(dog)
	assert_true(Events.interaction_requested.is_connected(dog._on_interaction_requested), "reconnected")
	_free([dog])


# --- arrival ------------------------------------------------------------------------------------

func _router(host: Node2D) -> SceneRouterScript:
	var router: SceneRouterScript = SceneRouterScript.new()
	router.fade_time = FADE
	_tree().root.add_child(router)
	router.load_registry()
	_tree().root.add_child(host)
	router.set_world_parent(host)
	var player: PlayerController = PlayerScene.instantiate()
	player.get_mover().step_time = STEP
	router.set_player(player)
	return router


func _go(router: SceneRouterScript, scene_id: String, spawn_id: String, ui: UIScript) -> bool:
	var state: Dictionary = {"done": false, "ok": false}
	var run := func() -> void:
		state["ok"] = await router.go_to(scene_id, spawn_id)
		state["done"] = true
	run.call()
	assert_true(await _wait_until(func() -> bool: return state["done"]), "go_to(%s, %s) finished in time" % [scene_id, spawn_id])
	var world: Node = router.get_world()
	if world != null:
		for node: Node in _tree().get_nodes_in_group(Interactable.GROUP):
			if world.is_ancestor_of(node):
				node.set("ui", ui)
	return state["ok"]


func test_arrival_reacts_after_a_scene_change_only_for_the_attached_puppy() -> void:
	var saved: Dictionary = GameState.to_dict()
	var ui: UIScript = UIScript.new()
	_tree().root.add_child(ui)
	var host := Node2D.new()
	host.name = "DogReactionsTestWorldHost"
	var router: SceneRouterScript = _router(host)
	var player: PlayerController = router.get_player() as PlayerController
	var dog: DogController = DogScene.instantiate()
	dog.auto_tick = false
	dog.get_mover().step_time = STEP
	dog.attach_to_player(router)

	# Bystanders in the tree during the swaps: an unattached dog and an NPC dog, both following a
	# bare leader on their own grid.
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var leader: Node2D = _actor(grid, LEADER_CELL, R)
	var loose: DogController = _new_dog()
	loose.apply_temperament("playful")
	assert_true(loose.setup_follow(_mover(leader), grid, DOG_CELL, R))
	var npc: DogController = DogScene.instantiate()
	npc.auto_tick = false
	npc.configure("Cooper", "playful", Color.html("#8b5a2b"))
	_tree().root.add_child(npc)
	assert_true(npc.setup_follow(_mover(leader), grid, DOG_CELL + L, R))

	assert_true(await _go(router, "house", "start", ui))
	assert_eq(dog.get_parent(), router.get_world().get_node("Actors"), "joined the world")
	var first_kind: String = dog.brain.get_reaction_emote()
	assert_eq(dog.get_emote_text(), dog.data.get_emote(first_kind), "first arrival reacts")
	dog.tick(dog.data.get_timing("react_s"))
	assert_false(dog.get_state() == PuppyBrain.State.REACT, "reaction ran out")

	dog.apply_temperament("cautious")
	assert_true(await _go(router, "neighborhood", "from_house", ui))
	assert_true(TrailFollow.is_adjacent(dog.get_mover().cell, player.get_mover().cell), "beside the player")
	assert_eq(dog.get_state(), PuppyBrain.State.REACT, "reacting on arrival")
	assert_eq(dog.brain.get_emote_kind(), "uneasy")
	assert_eq(dog.get_emote_text(), dog.data.get_emote("uneasy"))
	assert_eq(dog.describe(), dog.data.describe("react_uneasy", dog.dog_name if not dog.dog_name.is_empty() else DogController.FALLBACK_NAME))

	assert_eq(loose.get_emote_text(), "", "unattached dog: no arrival reaction")
	assert_eq(npc.get_emote_text(), "", "NPC dog: no arrival reaction")
	assert_eq(npc.get_state(), PuppyBrain.State.FOLLOW)

	# Detached: the next swap neither moves it nor makes it react.
	dog.tick(dog.data.get_timing("react_s"))
	dog.detach_from_player()
	dog.get_parent().remove_child(dog)  # out of the world, still in the tree during the swap
	_tree().root.add_child(dog)
	assert_true(await _go(router, "house", "from_outside", ui))
	assert_eq(dog.get_emote_text(), "", "detached dog: no arrival reaction")

	_free([dog, loose, npc, leader])
	host.queue_free()
	router.queue_free()
	ui.queue_free()
	await _tree().process_frame
	assert_false(is_instance_valid(router))
	GameState.new_game()
	GameState.from_dict(saved)

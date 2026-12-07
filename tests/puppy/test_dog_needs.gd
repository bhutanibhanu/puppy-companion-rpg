## puppy-m2 T7: the walking Energy drain (design.md §4.3, §4.1a). Each Events.player_moved charges
## walk_cost_per_step once, outdoors only, and only for the player's own placed, unheld puppy
## outside an encounter. Nothing is queued, and only Energy changes.
## The router is a tiny fake Node whose scene id the test controls (the real SceneRouter needs a
## loaded world); it hands out a world with an Actors child and a fake player exposing get_mover().
## Stats come from an injected PuppyState, so GameState is untouched. The signal is
## the real Events.player_moved. No awaits.
extends "res://tests/test_case.gd"

const DogController := preload("res://scripts/puppy/dog_controller.gd")
const DogScene := preload("res://scenes/actors/dog/dog.tscn")
const GridMover := preload("res://scripts/core/grid_mover.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const PuppyState := preload("res://scripts/core/puppy_state.gd")
const NeedsData := preload("res://scripts/puppy/needs_data.gd")

const BOUNDS: Rect2i = Rect2i(0, 0, 12, 8)
const LEADER_CELL: Vector2i = Vector2i(5, 3)
const DOG_CELL: Vector2i = Vector2i(4, 3)
const R: Vector2i = Vector2i.RIGHT
const EPS: float = 0.000001
const OUTDOORS: String = "neighborhood"
const INDOORS: String = "house"
const OTHER_STATS: Array[String] = ["bond", "confidence", "social_comfort", "stress"]


## Stands in for the SceneRouter: the methods the dog calls, with a scene id the test sets.
class FakePlayer extends Node2D:
	func get_mover() -> Node:
		return get_node("GridMover")


class FakeRouter extends Node:
	var scene_id: String = ""
	var world: Node = null
	var player: Node = null

	func add_persistent_actor(_actor: Node) -> void:
		pass

	func remove_persistent_actor(_actor: Node) -> void:
		pass

	func get_world() -> Node:
		return world

	func get_player() -> Node:
		return player

	func is_transitioning() -> bool:
		return false

	func get_current_scene_id() -> String:
		return scene_id


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _leader(grid: WorldGrid, cell: Vector2i = LEADER_CELL) -> Node2D:
	var actor := FakePlayer.new()
	var mover: GridMover = GridMover.new()
	mover.name = "GridMover"
	mover.step_time = 0.02
	actor.add_child(mover)
	_tree().root.add_child(actor)
	assert_true(mover.setup(grid, cell, R), "leader set up")
	return actor


## A fresh stat block with Energy 100 (headroom for the drain).
func _stats() -> PuppyState:
	var stats: PuppyState = PuppyState.from_balance()
	stats.set_stat("energy", 100.0)
	return stats


## Everything one test needs, attached and placed by default. Returns
## {router, leader, dog, stats, grid}.
func _setup(scene_id: String = OUTDOORS, attach: bool = true) -> Dictionary:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var router := FakeRouter.new()
	router.scene_id = scene_id
	_tree().root.add_child(router)
	var world := Node.new()
	var actors := Node.new()
	actors.name = "Actors"
	world.add_child(actors)
	_tree().root.add_child(world)
	router.world = world
	var leader: Node2D = _leader(grid)
	router.player = leader
	var stats: PuppyState = _stats()
	var dog: DogController = DogScene.instantiate()
	dog.auto_tick = false
	dog.state = stats
	dog.encounter_probe = func() -> bool: return false
	actors.add_child(dog)
	assert_true(dog.setup_follow(leader.get_node("GridMover") as GridMover, grid, DOG_CELL, R), "dog set up")
	if attach:
		dog.attach_to_player(router)
	return {"router": router, "leader": leader, "dog": dog, "stats": stats, "grid": grid, "world": world}


func _free(parts: Dictionary) -> void:
	for key: String in ["dog", "leader", "router", "world"]:
		if parts.has(key) and is_instance_valid(parts[key]):
			(parts[key] as Node).free()


func _steps(count: int) -> void:
	for i: int in count:
		Events.player_moved.emit(LEADER_CELL)


func _cost() -> float:
	return NeedsData.load_default().get_energy("walk_cost_per_step")


func _near(actual: float, expected: float, msg: String) -> void:
	assert_true(absf(actual - expected) < EPS, "%s (got %s, expected %s)" % [msg, actual, expected])


func test_outdoor_steps_cost_n_times_the_walk_cost() -> void:
	var p: Dictionary = _setup()
	var stats: PuppyState = p["stats"]
	assert_true(_cost() > 0.0, "the shipped walk cost is positive")
	_steps(1)
	_near(stats.energy, 100.0 - _cost(), "one step")
	_steps(9)
	_near(stats.energy, 100.0 - 10.0 * _cost(), "ten steps")
	_free(p)


func test_a_repeated_identical_cell_still_charges_each_signal() -> void:
	var p: Dictionary = _setup()
	var stats: PuppyState = p["stats"]
	Events.player_moved.emit(Vector2i(1, 1))
	Events.player_moved.emit(Vector2i(1, 1))
	_near(stats.energy, 100.0 - 2.0 * _cost(), "two signals, two steps")
	_free(p)


func test_only_energy_changes() -> void:
	var p: Dictionary = _setup()
	var stats: PuppyState = p["stats"]
	var before: Dictionary = {}
	for stat: String in OTHER_STATS:
		before[stat] = stats.get_stat(stat)
	_steps(20)
	for stat: String in OTHER_STATS:
		assert_eq(stats.get_stat(stat), before[stat], "%s unchanged" % stat)
	assert_true(stats.energy < 100.0, "energy did drop")
	_free(p)


func test_indoors_costs_nothing() -> void:
	var p: Dictionary = _setup(INDOORS)
	_steps(10)
	assert_eq((p["stats"] as PuppyState).energy, 100.0, "indoors")
	_free(p)


func test_an_unknown_or_empty_scene_costs_nothing() -> void:
	var p: Dictionary = _setup("")
	_steps(5)
	assert_eq((p["stats"] as PuppyState).energy, 100.0, "no scene")
	_free(p)


func test_scene_is_read_at_each_step() -> void:
	var p: Dictionary = _setup(OUTDOORS)
	var stats: PuppyState = p["stats"]
	_steps(2)
	(p["router"] as FakeRouter).scene_id = INDOORS
	_steps(5)
	_near(stats.energy, 100.0 - 2.0 * _cost(), "only the outdoor steps")
	_free(p)


func test_held_costs_nothing_and_resumes_after_release() -> void:
	var p: Dictionary = _setup()
	var dog: DogController = p["dog"]
	var stats: PuppyState = p["stats"]
	dog.hold()
	_steps(5)
	assert_eq(stats.energy, 100.0, "held")
	assert_true(dog.release(), "released")
	_steps(3)
	_near(stats.energy, 100.0 - 3.0 * _cost(), "only the steps after release")
	_free(p)


func test_an_npc_dog_costs_nothing() -> void:
	var p: Dictionary = _setup()
	var dog: DogController = p["dog"]
	dog.npc_mode = true
	_steps(5)
	assert_eq((p["stats"] as PuppyState).energy, 100.0, "npc dog")
	_free(p)


func test_an_unattached_dog_costs_nothing() -> void:
	var p: Dictionary = _setup(OUTDOORS, false)
	_steps(5)
	assert_eq((p["stats"] as PuppyState).energy, 100.0, "never attached")
	(p["dog"] as DogController).attach_to_player(p["router"])
	_steps(1)
	_near((p["stats"] as PuppyState).energy, 100.0 - _cost(), "attached now")
	(p["dog"] as DogController).detach_from_player()
	_steps(5)
	_near((p["stats"] as PuppyState).energy, 100.0 - _cost(), "detached again")
	_free(p)


func test_an_unplaced_dog_costs_nothing() -> void:
	var p: Dictionary = _setup()
	var dog: DogController = p["dog"]
	dog.follow.unbind()
	assert_false(dog.follow.is_follower_placed(), "unbound dog is not placed")
	_steps(5)
	assert_eq((p["stats"] as PuppyState).energy, 100.0, "unplaced")
	_free(p)


func test_an_active_encounter_costs_nothing_and_nothing_is_back_charged() -> void:
	var p: Dictionary = _setup()
	var dog: DogController = p["dog"]
	var stats: PuppyState = p["stats"]
	var active: Array = [true]
	dog.encounter_probe = func() -> bool: return active[0]
	_steps(10)
	assert_eq(stats.energy, 100.0, "encounter active, puppy unheld")
	assert_false(dog.brain.is_held(), "the puppy was not held")
	active[0] = false
	assert_eq(stats.energy, 100.0, "nothing is back-charged when the encounter ends")
	dog.tick(0.25)
	assert_eq(stats.energy, 100.0, "nor by a tick")
	_steps(4)
	_near(stats.energy, 100.0 - 4.0 * _cost(), "only the new steps")
	_free(p)


func test_energy_clamps_at_the_floor() -> void:
	var p: Dictionary = _setup()
	var stats: PuppyState = p["stats"]
	var floor_value: float = 0.0
	stats.set_stat("energy", floor_value)
	_steps(1)
	assert_eq(stats.energy, floor_value, "at the floor, no negative")
	stats.set_stat("energy", 0.05)
	_steps(1)
	assert_eq(stats.energy, floor_value, "0.05 less 0.15 clamps to the floor")
	_free(p)


func test_the_signal_is_connected_in_the_tree_and_gone_after_leaving() -> void:
	var p: Dictionary = _setup()
	var dog: DogController = p["dog"]
	var stats: PuppyState = p["stats"]
	assert_true(Events.player_moved.is_connected(dog._on_player_moved), "connected while in the tree")
	var parent: Node = dog.get_parent()
	parent.remove_child(dog)
	assert_false(Events.player_moved.is_connected(dog._on_player_moved), "disconnected on exit")
	_steps(5)
	assert_eq(stats.energy, 100.0, "no drain outside the tree")
	parent.add_child(dog)
	assert_true(Events.player_moved.is_connected(dog._on_player_moved), "reconnected on enter")
	parent.remove_child(dog)
	assert_false(Events.player_moved.is_connected(dog._on_player_moved), "disconnected again")
	parent.add_child(dog)  # so _free's free() runs from a normal tree state
	_free(p)


# --- A step that started during the encounter is not charged, even if it finishes later ----------

func _mover_of(p: Dictionary) -> GridMover:
	return (p["leader"] as Node).get_node("GridMover") as GridMover


## Simulates one player step: step_started, then (optionally later) player_moved.
func _start_step(p: Dictionary) -> void:
	_mover_of(p).step_started.emit(LEADER_CELL, LEADER_CELL + R)


func test_a_step_started_in_the_encounter_is_not_charged_after_teardown() -> void:
	var p: Dictionary = _setup()
	var dog: DogController = p["dog"]
	var stats: PuppyState = p["stats"]
	var active: Array = [true]
	dog.encounter_probe = func() -> bool: return active[0]
	_start_step(p)  # starts during the encounter
	active[0] = false  # torn down mid-step
	_steps(1)  # the step finishes
	assert_eq(stats.energy, 100.0, "the encounter's step is not charged")
	_start_step(p)  # a new step, started after
	_steps(1)
	_near(stats.energy, 100.0 - _cost(), "the next step is charged")
	_free(p)


func test_a_step_started_outside_the_encounter_is_charged() -> void:
	var p: Dictionary = _setup()
	var dog: DogController = p["dog"]
	var stats: PuppyState = p["stats"]
	_start_step(p)
	_steps(1)
	_near(stats.energy, 100.0 - _cost(), "charged")
	# The probe turning true only after the start does not undo the rule: the encounter is active now.
	dog.encounter_probe = func() -> bool: return true
	_start_step(p)
	_steps(1)
	_near(stats.energy, 100.0 - _cost(), "active at finish: not charged")
	_free(p)


func test_the_flag_is_reset_after_each_player_moved() -> void:
	var p: Dictionary = _setup()
	var dog: DogController = p["dog"]
	var stats: PuppyState = p["stats"]
	var active: Array = [true]
	dog.encounter_probe = func() -> bool: return active[0]
	_start_step(p)
	active[0] = false
	_steps(2)  # the first finishes the encounter's step, the second has no fresh step_started
	_near(stats.energy, 100.0 - _cost(), "only the second signal is charged")
	_free(p)


func test_the_step_listener_is_connected_once_and_removed_on_detach_and_exit() -> void:
	var p: Dictionary = _setup()
	var dog: DogController = p["dog"]
	var mover: GridMover = _mover_of(p)
	assert_eq(_listeners(mover, dog), 1, "connected once after attach")
	dog.attach_to_player(p["router"])
	dog.attach_to_player(p["router"])
	assert_eq(_listeners(mover, dog), 1, "repeated attach does not leak")
	dog.detach_from_player()
	assert_eq(_listeners(mover, dog), 0, "removed on detach")
	dog.attach_to_player(p["router"])
	assert_eq(_listeners(mover, dog), 1, "attached again")
	var parent: Node = dog.get_parent()
	parent.remove_child(dog)
	assert_eq(_listeners(mover, dog), 0, "removed on leaving the tree")
	parent.add_child(dog)
	_free(p)


func test_the_listener_follows_a_replaced_player_mover() -> void:
	var p: Dictionary = _setup()
	var dog: DogController = p["dog"]
	var old_mover: GridMover = _mover_of(p)
	var new_leader: Node2D = _leader(p["grid"], Vector2i(8, 5))
	(p["router"] as FakeRouter).player = new_leader
	assert_true(dog.follow_player(), "re-bound to the new player")
	var new_mover: GridMover = new_leader.get_node("GridMover") as GridMover
	assert_eq(_listeners(old_mover, dog), 0, "the old mover is dropped")
	assert_eq(_listeners(new_mover, dog), 1, "the new mover is listened to")
	new_leader.free()
	_free(p)


func test_the_held_path_listens_too() -> void:
	var p: Dictionary = _setup(OUTDOORS, false)
	var dog: DogController = p["dog"]
	var router: FakeRouter = p["router"]
	dog._router = router
	dog.hold()
	assert_true(dog._place_held_in_world(), "placed held")
	assert_eq(_listeners(_mover_of(p), dog), 1, "listening")
	dog._router = null
	_free(p)


func _listeners(mover: GridMover, dog: DogController) -> int:
	var count: int = 0
	for conn: Dictionary in mover.step_started.get_connections():
		if (conn["callable"] as Callable).get_object() == dog:
			count += 1
	return count

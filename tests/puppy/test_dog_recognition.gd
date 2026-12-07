## puppy-m2 T12: DogController's recognition emote (design.md §4.6). Only an emote for familiar people and dogs:
## comfortable -> happy, met -> curious, otherwise nothing. Read-only (no hesitation, no stat, no memory write).
## The scan is SUBORDINATE to every other cue: while any gate is closed nothing is scanned and nothing is marked
## recognized, so the emote shows once the dog is calm. Fixtures: a fake router and world (Actors), a GridMover
## leader, a dog with an injected PuppyState, tiny fake NPC people backed by real GridMovers, and real NPC dogs
## (configure()). Time is driven with auto_tick = false: `_scan()` forces one scan without advancing time.
extends "res://tests/test_case.gd"

const DogController := preload("res://scripts/puppy/dog_controller.gd")
const DogScene := preload("res://scenes/actors/dog/dog.tscn")
const PuppyBrain := preload("res://scripts/puppy/puppy_brain.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const PuppyState := preload("res://scripts/core/puppy_state.gd")
const NpcMemory := preload("res://scripts/npc/npc_memory.gd")

const BOUNDS: Rect2i = Rect2i(0, 0, 14, 8)
const LEADER_CELL: Vector2i = Vector2i(5, 3)
const DOG_CELL: Vector2i = Vector2i(4, 3)
const R: Vector2i = Vector2i.RIGHT
const IN_RANGE: Vector2i = Vector2i(7, 3)  # 3 cells from the dog
const OUT_OF_RANGE: Vector2i = Vector2i(8, 3)  # 4 cells from the dog
const NEAR: Vector2i = Vector2i(5, 4)  # 2 cells from the dog


class FakePlayer extends Node2D:
	func get_mover() -> Node:
		return get_node("GridMover")


class FakeWorld extends Node:
	var grid: WorldGrid = null

	func get_grid() -> WorldGrid:
		return grid


class FakeRouter extends Node:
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
		return "neighborhood"


## A discovery target: an id and one cell, enough for the investigation to start.
class FakeSpot extends Node:
	var interaction_id: String = "neighborhood.test_spot"
	var cells: Array[Vector2i] = [Vector2i(6, 3)]


## A person: an NPC id and a real GridMover, nothing else.
class FakeNpc extends Node2D:
	var npc_id: String = ""

	func get_npc_id() -> String:
		return npc_id

	func get_mover() -> Node:
		return get_node("GridMover")


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


## {saved, grid, actors, dog, stats, nodes}. The dog follows the leader, is attached to a fake router, calm
## (Stress 0, Energy 100) and facing right. `nodes` are freed by _free().
func _setup() -> Dictionary:
	var saved: Dictionary = GameState.to_dict()
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var world := FakeWorld.new()
	world.grid = grid
	var actors := Node.new()
	actors.name = "Actors"
	world.add_child(actors)
	_tree().root.add_child(world)
	var leader := FakePlayer.new()
	var mover: GridMover = GridMover.new()
	mover.name = "GridMover"
	mover.step_time = 0.02
	leader.add_child(mover)
	actors.add_child(leader)
	assert_true(mover.setup(grid, LEADER_CELL, R), "leader set up")
	var router := FakeRouter.new()
	router.world = world
	router.player = leader
	_tree().root.add_child(router)
	var stats: PuppyState = PuppyState.from_balance()
	stats.set_stat("stress", 0.0)
	stats.set_stat("energy", 100.0)
	stats.temperament_id = "curious"
	var dog: DogController = DogScene.instantiate()
	dog.auto_tick = false
	dog.state = stats
	dog.encounter_probe = func() -> bool: return false
	actors.add_child(dog)
	dog._router = router
	assert_true(dog.setup_follow(mover, grid, DOG_CELL, R), "dog set up")
	return {"saved": saved, "grid": grid, "actors": actors, "dog": dog, "stats": stats, "router": router,
			"mover": mover, "nodes": [world, router]}


func _free(p: Dictionary) -> void:
	(p["dog"] as DogController)._router = null
	for node: Node in p["nodes"]:
		if is_instance_valid(node):
			node.free()
	GameState.new_game()
	GameState.from_dict(p["saved"])


## A person `npc_id` standing on `cell`.
func _person(p: Dictionary, npc_id: String, cell: Vector2i) -> FakeNpc:
	var npc := FakeNpc.new()
	npc.npc_id = npc_id
	var mover: GridMover = GridMover.new()
	mover.name = "GridMover"
	npc.add_child(mover)
	(p["actors"] as Node).add_child(npc)
	assert_true(mover.setup(p["grid"], cell, R), "%s set up" % npc_id)
	return npc


## An NPC dog named `dog_name` on `cell`.
func _npc_dog(p: Dictionary, dog_name: String, cell: Vector2i) -> DogController:
	var other: DogController = DogScene.instantiate()
	other.auto_tick = false
	other.configure(dog_name, "curious", Color.WHITE)
	(p["actors"] as Node).add_child(other)
	assert_true(other.get_mover().setup(p["grid"], cell, R), "%s set up" % dog_name)
	return other


## The puppy's familiarity with `subject`, stored under record `record` (via the NpcMemory API).
func _know(record: String, subject: String, level: String) -> void:
	assert_true(NpcMemory.new().raise_familiarity(record, subject, level), "%s knows %s as %s" % [record, subject, level])


## One scan now, without advancing time (the countdown is forced due, then tick(0)).
func _scan(dog: DogController) -> void:
	dog._recog_cd = 0.0
	dog.tick(0.0)


## Lets a running reaction run out without scanning (the countdown is parked), advancing the tick clock.
func _calm(dog: DogController) -> void:
	dog._recog_cd = 100000.0
	dog.tick(1.3)
	assert_false(dog.get_state() == PuppyBrain.State.REACT, "the reaction ran out")
	assert_eq(dog.brain.get_emote_kind(), "", "no emote left")


func _kind(dog: DogController) -> String:
	return dog.brain.get_emote_kind()


# --- levels and subjects -----------------------------------------------------------------------------

func test_each_level_for_a_person() -> void:
	var expected: Dictionary = {"comfortable": "happy", "met": "curious", "unfamiliar": ""}
	for level: String in expected:
		var p: Dictionary = _setup()
		var dog: DogController = p["dog"]
		_person(p, "emma", IN_RANGE)
		if level != "unfamiliar":
			_know("emma", "emma", level)
		_scan(dog)
		assert_eq(_kind(dog), expected[level], "person at level %s" % level)
		_free(p)


func test_each_level_for_a_dog_and_its_subject_name() -> void:
	var expected: Dictionary = {"comfortable": "happy", "met": "curious", "unfamiliar": ""}
	for level: String in expected:
		var p: Dictionary = _setup()
		var dog: DogController = p["dog"]
		_npc_dog(p, "Cooper", IN_RANGE)
		if level != "unfamiliar":
			_know("emma", "cooper", level)  # the subject is the snake_cased name
		_scan(dog)
		assert_eq(_kind(dog), expected[level], "dog at level %s" % level)
		_free(p)


func test_recognition_subject_naming() -> void:
	assert_eq(DogController.recognition_subject("Cooper"), "cooper", "lowercase")
	assert_eq(DogController.recognition_subject("Mr. Bean"), "mr__bean", "non-alphanumerics to underscore")
	assert_eq(DogController.recognition_subject("3rd Rock"), "rd_rock", "leading digits trimmed")
	assert_eq(DogController.recognition_subject("_x"), "x", "leading underscore trimmed")
	assert_eq(DogController.recognition_subject("123"), "", "no valid id")
	assert_eq(DogController.recognition_subject(""), "", "empty")


func test_a_dog_with_an_invalid_name_is_skipped() -> void:
	var p: Dictionary = _setup()
	_npc_dog(p, "123", IN_RANGE)
	_know("emma", "cooper", "comfortable")
	_scan(p["dog"])
	assert_eq(_kind(p["dog"]), "", "no subject, no emote")
	_free(p)


func test_the_highest_level_across_records_wins() -> void:
	var p: Dictionary = _setup()
	_person(p, "emma", IN_RANGE)
	_know("rec_a", "emma", "met")
	_know("rec_b", "emma", "comfortable")
	_scan(p["dog"])
	assert_eq(_kind(p["dog"]), "happy", "comfortable beats met")
	_free(p)


# --- radius, once per sighting, re-arming ------------------------------------------------------------

func test_nothing_beyond_the_radius_and_the_edge_shows() -> void:
	var p: Dictionary = _setup()
	var dog: DogController = p["dog"]
	var emma: FakeNpc = _person(p, "emma", OUT_OF_RANGE)
	_know("emma", "emma", "comfortable")
	_scan(dog)
	assert_eq(_kind(dog), "", "4 cells away: nothing")
	var mover: GridMover = emma.get_mover()
	mover.setup(p["grid"], IN_RANGE, R)
	_scan(dog)
	assert_eq(_kind(dog), "happy", "3 cells away: shows")
	_free(p)


func test_once_per_sighting_then_rearm_after_leaving_and_30_s() -> void:
	var p: Dictionary = _setup()
	var dog: DogController = p["dog"]
	var emma: FakeNpc = _person(p, "emma", IN_RANGE)
	_know("emma", "emma", "comfortable")
	_scan(dog)
	assert_eq(_kind(dog), "happy", "first sighting")
	_calm(dog)
	_scan(dog)
	assert_eq(_kind(dog), "", "still in range: not again")
	dog._clock += 100.0
	_scan(dog)
	assert_eq(_kind(dog), "", "30 s passed but it never left: not again")
	# leaves the radius, back before 30 s have passed since it was recognized
	var mover: GridMover = emma.get_mover()
	mover.setup(p["grid"], OUT_OF_RANGE, R)
	_scan(dog)
	mover.setup(p["grid"], IN_RANGE, R)
	dog._clock = float(dog._recog["emma"]["at"]) + 10.0
	_scan(dog)
	assert_eq(_kind(dog), "", "left and came back inside 30 s: not again")
	# 30 s after it was recognized, the sighting counts as new
	dog._clock = float(dog._recog["emma"]["at"]) + 30.0
	_scan(dog)
	assert_eq(_kind(dog), "happy", "left, back, 30 s later: again")
	_free(p)


func test_leaving_is_needed_even_after_30_s() -> void:
	var p: Dictionary = _setup()
	var dog: DogController = p["dog"]
	var emma: FakeNpc = _person(p, "emma", IN_RANGE)
	_know("emma", "emma", "met")
	_scan(dog)
	assert_eq(_kind(dog), "curious", "first")
	_calm(dog)
	var mover: GridMover = emma.get_mover()
	mover.setup(p["grid"], OUT_OF_RANGE, R)
	_scan(dog)  # observed out of range
	dog._clock = float(dog._recog["emma"]["at"]) + 29.0
	mover.setup(p["grid"], IN_RANGE, R)
	_scan(dog)
	assert_eq(_kind(dog), "", "29 s: not yet")
	dog._clock += 1.0
	_scan(dog)
	assert_eq(_kind(dog), "curious", "30 s: again")
	_free(p)


func test_the_scan_runs_every_scan_every_s_of_tick_time() -> void:
	var p: Dictionary = _setup()
	var dog: DogController = p["dog"]
	_person(p, "emma", IN_RANGE)
	_know("emma", "emma", "comfortable")
	dog.tick(0.1)  # the first countdown is already due
	assert_eq(_kind(dog), "happy", "the first tick scans")
	dog._recog.clear()
	_calm(dog)
	dog._recog_cd = 0.5
	dog.tick(0.2)
	assert_eq(_kind(dog), "", "0.2 s: not due")
	dog.tick(0.2)
	assert_eq(_kind(dog), "", "0.4 s: not due")
	dog.tick(0.15)
	assert_eq(_kind(dog), "happy", "past 0.5 s: scans")
	_free(p)


# --- at most one per scan, nearest first -------------------------------------------------------------

func test_one_emote_per_scan_nearest_first() -> void:
	var p: Dictionary = _setup()
	var dog: DogController = p["dog"]
	_person(p, "emma", IN_RANGE)  # 3 away, comfortable
	_person(p, "alex", NEAR)  # 2 away, met
	_know("rec", "emma", "comfortable")
	_know("rec", "alex", "met")
	_scan(dog)
	assert_eq(_kind(dog), "curious", "the nearest first")
	_calm(dog)
	_scan(dog)
	assert_eq(_kind(dog), "happy", "the next scan shows the other")
	_calm(dog)
	_scan(dog)
	assert_eq(_kind(dog), "", "both done")
	_free(p)


func test_ties_prefer_the_higher_level_then_the_id() -> void:
	var p: Dictionary = _setup()
	var dog: DogController = p["dog"]
	_person(p, "zed", Vector2i(5, 4))  # 2 away, comfortable
	_person(p, "amy", Vector2i(4, 5))  # 2 away, met
	_person(p, "bob", Vector2i(3, 4))  # 2 away, met
	_know("rec", "zed", "comfortable")
	_know("rec", "amy", "met")
	_know("rec", "bob", "met")
	_scan(dog)
	assert_eq(_kind(dog), "happy", "same distance: the higher level")
	assert_true(dog._recog.has("zed"), "zed was recognized")
	_calm(dog)
	_scan(dog)
	assert_true(dog._recog.has("amy"), "same distance and level: the id order")
	assert_false(dog._recog.has("bob"), "bob waits")
	_free(p)


# --- subordinate to every other cue ------------------------------------------------------------------

## Closes one gate, scans, asserts nothing was shown or marked, opens it, scans again: it shows.
func _suppress_then_show(label: String, close: Callable, open: Callable) -> void:
	var p: Dictionary = _setup()
	var dog: DogController = p["dog"]
	_person(p, "emma", IN_RANGE)
	_know("emma", "emma", "comfortable")
	close.call(p)
	var kind_before: String = _kind(dog)
	_scan(dog)
	assert_eq(_kind(dog), kind_before, "%s: no recognition emote" % label)
	assert_true(dog._recog.is_empty(), "%s: nothing marked recognized" % label)
	open.call(p)
	if _kind(dog) != "":
		_calm(dog)
	_scan(dog)
	assert_eq(_kind(dog), "happy", "%s: shows once the block clears" % label)
	_free(p)


func test_a_running_reaction_wins() -> void:
	_suppress_then_show("reaction",
			func(p: Dictionary) -> void: (p["dog"] as DogController).react("excited"),
			func(_p: Dictionary) -> void: pass)


func test_stressed_suppresses() -> void:
	_suppress_then_show("stressed",
			func(p: Dictionary) -> void: (p["stats"] as PuppyState).set_stat("stress", 100.0),
			func(p: Dictionary) -> void:
				(p["stats"] as PuppyState).set_stat("stress", 0.0)
				(p["dog"] as DogController).tick(0.0))


func test_tired_suppresses() -> void:
	_suppress_then_show("tired",
			func(p: Dictionary) -> void: (p["stats"] as PuppyState).set_stat("energy", 0.0),
			func(p: Dictionary) -> void:
				(p["stats"] as PuppyState).set_stat("energy", 100.0)
				(p["dog"] as DogController).tick(0.0))


func test_a_non_stand_pose_suppresses() -> void:
	for pose: String in ["lie_down", "sit"]:
		_suppress_then_show("pose " + pose,
				func(p: Dictionary) -> void: (p["dog"] as DogController)._plan_pose = pose,
				func(p: Dictionary) -> void: (p["dog"] as DogController)._plan_pose = "")


func test_an_idle_emote_suppresses() -> void:
	_suppress_then_show("idle emote",
			func(p: Dictionary) -> void:
				var brain: PuppyBrain = (p["dog"] as DogController).brain
				brain._idle_emote_kind = "curious"
				brain._idle_emote_left = 1.0,
			func(p: Dictionary) -> void:
				var brain: PuppyBrain = (p["dog"] as DogController).brain
				brain._idle_emote_kind = ""
				brain._idle_emote_left = 0.0)


func test_held_suppresses() -> void:
	_suppress_then_show("held",
			func(p: Dictionary) -> void: (p["dog"] as DogController).hold(),
			func(p: Dictionary) -> void: (p["dog"] as DogController).release())


func test_a_discovery_sequence_suppresses() -> void:
	_suppress_then_show("discovery",
			func(p: Dictionary) -> void:
				var dog: DogController = p["dog"]
				var spot := FakeSpot.new()
				(p["nodes"] as Array).append(spot)
				_tree().root.add_child(spot)
				dog._start_investigation(spot, {"watch_s": 5.0, "go_emote": "curious", "hop": false})
				assert_true(dog._discovery_busy, "a live investigation"),
			func(p: Dictionary) -> void: (p["dog"] as DogController)._end_discovery(false))


func test_an_active_encounter_suppresses() -> void:
	var active: Array = [true]
	_suppress_then_show("encounter",
			func(p: Dictionary) -> void: (p["dog"] as DogController).encounter_probe = func() -> bool: return active[0],
			func(_p: Dictionary) -> void: active[0] = false)


func test_an_unattached_or_unplaced_dog_does_nothing() -> void:
	_suppress_then_show("unattached",
			func(p: Dictionary) -> void: (p["dog"] as DogController)._router = null,
			func(p: Dictionary) -> void: (p["dog"] as DogController)._router = p["router"])
	_suppress_then_show("unplaced",
			func(p: Dictionary) -> void: (p["dog"] as DogController).follow.unbind(),
			func(p: Dictionary) -> void:
				var dog: DogController = p["dog"]
				dog.follow.bind(p["mover"], dog.get_mover()))


func test_an_npc_dog_never_scans() -> void:
	var p: Dictionary = _setup()
	var dog: DogController = p["dog"]
	dog.npc_mode = true
	_person(p, "emma", IN_RANGE)
	_know("emma", "emma", "comfortable")
	_scan(dog)
	assert_eq(_kind(dog), "", "an NPC dog shows nothing")
	assert_true(dog._recog.is_empty(), "nothing marked")
	_free(p)


# --- read-only, robustness ---------------------------------------------------------------------------

func test_game_state_is_unchanged_by_a_recognition() -> void:
	var p: Dictionary = _setup()
	var dog: DogController = p["dog"]
	_person(p, "emma", IN_RANGE)
	_npc_dog(p, "Cooper", NEAR)
	_know("emma", "emma", "comfortable")
	_know("emma", "cooper", "met")
	var before: Dictionary = GameState.to_dict()
	var stats_before: Dictionary = (p["stats"] as PuppyState).to_dict()
	_scan(dog)
	assert_eq(_kind(dog), "curious", "it recognized something")
	_calm(dog)
	_scan(dog)
	assert_eq(_kind(dog), "happy", "and then the other")
	assert_eq(GameState.to_dict(), before, "GameState.to_dict() is identical")
	assert_eq((p["stats"] as PuppyState).to_dict(), stats_before, "no stat changed")
	_free(p)


func test_a_freed_npc_does_not_error() -> void:
	var p: Dictionary = _setup()
	var dog: DogController = p["dog"]
	var emma: FakeNpc = _person(p, "emma", IN_RANGE)
	var other: DogController = _npc_dog(p, "Cooper", NEAR)
	_know("rec", "emma", "comfortable")
	_know("rec", "cooper", "comfortable")
	_scan(dog)
	assert_eq(_kind(dog), "happy", "cooper first")
	_calm(dog)
	other.free()
	emma.queue_free()  # queued for deletion: skipped
	_scan(dog)
	assert_eq(_kind(dog), "", "nothing left to recognize")
	await _tree().process_frame
	_scan(dog)
	assert_eq(_kind(dog), "", "still fine after the free")
	assert_true(dog._recog.has("cooper"), "the gone subject is still tracked, as out of range")
	assert_true(bool(dog._recog["cooper"]["out"]), "and counted as out of range")
	_free(p)


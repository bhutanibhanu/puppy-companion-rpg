## npc-m1 F2: regression test for the T9 movie-mode finding, with a REAL puppy. In T9, Emma was
## blocked by the player, re-planned once, and the player's idle puppy stood on her new path: she
## stood still for 4 s and then skipped the waypoint. The T9 follow-up (A-016) lets a leg re-plan
## up to blocked_replans times, avoiding every blocker seen on it. This test replays that case
## with the real DogController (res://scenes/actors/dog/dog.tscn) instead of a bare GridMover.
##
## Setup: the NPC fixture world (contract_map.json, an open room), an Emma-like fixture NPC
## spawned by a real NpcDirector, walking waypoint:a (1, 1) -> waypoint:c (8, 1) along row 1.
##  - The player (player.tscn) stands on (4, 1), on her first path. She is blocked there and,
##    after blocked_retries failures, re-plans around it. Every shortest path from (3, 1) to
##    (8, 1) that avoids (4, 1) runs (3, 2), (4, 2), so her re-planned path crosses (4, 2).
##  - The player's puppy sits on (4, 2), right behind the player, as in T9. It is bound to the
##    player with setup_follow() and then hold() from the puppy lane's hooks. HELD is used on
##    purpose: an idle FOLLOW dog runs its idle sniff, which steps it off its cell on a timer, so
##    it would leave her path by itself and the test would no longer pin the "dog sits on the
##    re-planned path" case. While HELD the dog never moves on its own (no idle action, the
##    leader standing still never moves it; tick() only advances the brain), so it stays exactly
##    on the blocking cell. The NPC is not told about the dog's state: to her it is just an
##    occupied cell.
##  - She must re-plan a second time around the dog, never entering its cell or the player's,
##    never pushing either (their grid cells never change), and arrive at waypoint:c without
##    skipping it (the waypoint index stays on c's leg until she stands on c).
## Deterministic: auto_tick is off on the NPC and the dog; the test calls tick(DT) on both once
## per frame and awaits a frame so the GridMover step tweens run, with a frame and time budget.
## The NPC watches nothing (spawn_for on a world that is not a router's), so noticing the player
## never interferes: this isolates the blocking rules. Fresh UI injected through the director,
## GameState restored, everything freed.
extends "res://tests/test_case.gd"

const NpcDirector := preload("res://scripts/npc/npc_director.gd")
const NpcActor := preload("res://scripts/npc/npc_actor.gd")
const NpcDB := preload("res://scripts/npc/npc_db.gd")
const NpcRoutine := preload("res://scripts/npc/npc_routine.gd")
const GridPath := preload("res://scripts/npc/grid_path.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const UIScript := preload("res://scripts/core/ui.gd")
const SceneRouterScript := preload("res://scripts/core/scene_router.gd")
const DogController := preload("res://scripts/puppy/dog_controller.gd")
const DogScene := preload("res://scenes/actors/dog/dog.tscn")
const PlayerScene := preload("res://scenes/actors/player/player.tscn")
const FixtureWorld := preload("res://tests/fixtures/npc/fixture_world.tscn")

## contract_map.json cells.
const START: Vector2i = Vector2i(1, 1)  # waypoint:a
const GOAL: Vector2i = Vector2i(8, 1)  # waypoint:c
const PLAYER_CELL: Vector2i = Vector2i(4, 1)  # on her first path (row 1)
const DOG_CELL: Vector2i = Vector2i(4, 2)  # behind the player, on every re-planned path
const BLOCKED_AT: Vector2i = Vector2i(3, 1)  # where the player stops her
## Seconds per routine tick, and the NPC's step time (both small so the test is quick).
const DT: float = 0.05
const NPC_STEP: float = 0.02
const MAX_FRAMES: int = 3000
const WAIT_MS: int = 10000


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _def() -> Dictionary:
	return {
		"id": "emma_like", "name": "Emma-like", "scene": "a",
		"route": [
			{"marker": "waypoint:a", "wait_s": 0.0},
			{"marker": "waypoint:c", "wait_s": 30.0, "activity": "stand"},
		],
		# The shipped defaults (A-016), spelled out: re-plan after 2 failed attempts in a row (the
		# first one plus one retry), at most 2 re-plans per leg.
		"routine": {"blocked_retry_s": 0.5, "blocked_retries": 2, "blocked_replans": 2},
	}


func test_emma_replans_around_a_held_real_puppy_on_her_new_path_and_reaches_her_waypoint() -> void:
	var saved: Dictionary = GameState.to_dict()
	var ui: UIScript = UIScript.new()
	ui.name = "TestNpcDogBlockerUI"
	_tree().root.add_child(ui)
	var router: SceneRouterScript = SceneRouterScript.new()  # never used for a swap
	var world: Node2D = FixtureWorld.instantiate()
	_tree().root.add_child(world)
	var grid: WorldGrid = world.call("get_grid")
	var actors: Node = world.get_node("Actors")
	var avoid: Array[Vector2i] = NpcActor.reserved_cells(world)

	# The case's geometry, checked with the same planner the routine uses.
	var first: Array[Vector2i] = GridPath.find_path(grid, START, GOAL, avoid)
	assert_true(PLAYER_CELL in first, "the player stands on her first path")
	assert_false(DOG_CELL in first, "the dog is off her first path")
	var around_player: Array[Vector2i] = avoid.duplicate()
	around_player.append(PLAYER_CELL)
	var replan: Array[Vector2i] = GridPath.find_path(grid, BLOCKED_AT, GOAL, around_player)
	assert_true(DOG_CELL in replan, "the dog sits on her path re-planned around the player")

	# The player.
	var player: Node2D = PlayerScene.instantiate()
	actors.add_child(player)
	var pm: GridMover = player.call("get_mover")
	assert_true(pm.setup(grid, PLAYER_CELL, Vector2i.DOWN), "player placed")

	# The real puppy: bound to the player, then held so it stays on its cell (see the header).
	var dog: DogController = DogScene.instantiate()
	dog.auto_tick = false
	actors.add_child(dog)
	assert_true(dog.setup_follow(pm, grid, DOG_CELL, Vector2i.UP), "dog set up behind the player")
	dog.hold()
	assert_true(dog.is_held(), "the dog is held")
	var dm: GridMover = dog.get_mover()
	assert_eq(grid.get_cell(dog), DOG_CELL, "the dog is on the grid at its cell")

	# Emma, spawned by a real director.
	var db: NpcDB = NpcDB.from_data(_def(), "<test_npc_dog_blocker>")
	assert_eq(db.get_errors(), PackedStringArray(), "the def loads")
	var director: NpcDirector = NpcDirector.new()
	director.name = "TestNpcDogBlockerDirector"
	director.router = router
	director.ui = ui
	director.db = db
	_tree().root.add_child(director)
	var spawned: Array = director.spawn_for("a", world)
	assert_eq(spawned.size(), 1, "spawned")
	assert_eq(director.get_errors(), PackedStringArray(), "no spawn errors")
	if spawned.size() != 1:
		world.free()
		director.free()
		router.free()
		ui.free()
		return
	var npc: NpcActor = spawned[0]
	npc.auto_tick = false  # set before any frame runs, so _process never ticks it
	var nm: GridMover = npc.get_mover()
	nm.step_time = NPC_STEP
	var routine: NpcRoutine = npc.get_routine()
	assert_eq(nm.cell, START, "at waypoint:a")

	# Drive both by hand until she stands on waypoint:c (or the budget runs out).
	var npc_cells: Array[Vector2i] = []  # every cell she held or stepped toward
	var dog_moved: Array = []  # frames where the dog's cell was not DOG_CELL
	var player_moved: Array = []
	var leg_started: bool = false
	var indexes_on_leg: Dictionary = {}
	var max_replans: int = 0
	var path_after_first: Array[Vector2i] = []
	var avoid_after_second: Array[Vector2i] = []
	var frames: int = 0
	var deadline: int = Time.get_ticks_msec() + WAIT_MS
	while frames < MAX_FRAMES and Time.get_ticks_msec() < deadline:
		npc.tick(DT)
		dog.tick(DT)
		var index: int = routine.get_waypoint_index()
		if index == 1:
			leg_started = true
		if leg_started:
			indexes_on_leg[index] = true
		var replans: int = routine.get_replan_count()
		if replans == 1 and max_replans == 0:
			path_after_first = routine.get_planned_path()
		if replans == 2 and max_replans == 1:
			avoid_after_second = routine.get_leg_avoid()
		max_replans = maxi(max_replans, replans)
		if npc_cells.is_empty() or npc_cells[-1] != nm.cell:
			npc_cells.append(nm.cell)
		if dm.cell != DOG_CELL or grid.get_cell(dog) != DOG_CELL:
			dog_moved.append(frames)
		if pm.cell != PLAYER_CELL or grid.get_cell(player) != PLAYER_CELL:
			player_moved.append(frames)
		if leg_started and nm.cell == GOAL and not nm.is_moving() \
				and routine.get_phase() == NpcRoutine.Phase.DWELL:
			break
		await _tree().process_frame
		frames += 1

	assert_true(leg_started, "she began the leg to waypoint:c")
	assert_eq(nm.cell, GOAL, "she reached waypoint:c in the budget (path: %s)" % [npc_cells])
	assert_eq(routine.get_phase(), NpcRoutine.Phase.DWELL, "dwelling there")
	assert_eq(routine.get_waypoint_index(), 1, "on waypoint:c, not past it")
	assert_eq(indexes_on_leg.keys(), [1], "the waypoint index never left c's leg: no skip")
	assert_eq(max_replans, 2, "re-planned twice: around the player, then around the dog")
	assert_true(DOG_CELL in path_after_first, "her first re-plan ran through the dog's cell")
	assert_true(PLAYER_CELL in avoid_after_second and DOG_CELL in avoid_after_second,
			"the second re-plan avoids both blockers")
	assert_false(DOG_CELL in npc_cells, "she never entered (or stepped toward) the dog's cell")
	assert_false(PLAYER_CELL in npc_cells, "she never entered the player's cell")
	assert_has(npc_cells, BLOCKED_AT, "she was stopped next to the player")
	assert_eq(dog_moved, [], "the dog's grid cell never changed (no push, no swap)")
	assert_eq(player_moved, [], "the player's grid cell never changed")
	assert_true(dog.is_held(), "the dog is still held")
	assert_eq(grid.get_occupant(DOG_CELL), dog, "the dog still occupies its cell")
	assert_eq(grid.get_occupant(GOAL), npc, "she occupies waypoint:c")
	assert_eq(director.get_errors(), PackedStringArray(), "no director errors")

	world.free()  # frees the NPC, the dog and the player (each vacates its cell)
	director.free()
	router.free()
	ui.free()
	GameState.new_game()
	GameState.from_dict(saved)

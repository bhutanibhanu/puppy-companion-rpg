## puppy-m2 T8: explicit hold ownership in DogController (_hold_owner, _seq_id, _hold_for,
## _release_own, _cancel_sequences). Nothing uses an internal owner yet, so the tests drive the
## private helpers directly. A dog (auto_tick = false) follows a bare leader GridMover on a small
## WorldGrid, as in test_dog_hooks.gd; the scene-change tests use a fresh SceneRouter. Every wait has
## a time budget. Each test frees what it created. GameState is only read.
extends "res://tests/test_case.gd"

const DogController := preload("res://scripts/puppy/dog_controller.gd")
const DogScene := preload("res://scenes/actors/dog/dog.tscn")
const PuppyBrain := preload("res://scripts/puppy/puppy_brain.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const SceneRouterScript := preload("res://scripts/core/scene_router.gd")
const PlayerScene := preload("res://scenes/actors/player/player.tscn")
const PlayerController := preload("res://scripts/core/player_controller.gd")

const BOUNDS: Rect2i = Rect2i(0, 0, 12, 8)
const STEP: float = 0.02
const FADE: float = 0.01
const WAIT_MS: int = 3000
const R: Vector2i = Vector2i.RIGHT
const LEADER_CELL: Vector2i = Vector2i(5, 3)
const DOG_CELL: Vector2i = Vector2i(4, 3)
const INTERNAL: Array[String] = ["discovery", "homecoming"]
const ALL_OWNERS: Array[String] = ["discovery", "homecoming", "external"]


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _free(nodes: Array) -> void:
	for n: Variant in nodes:
		if is_instance_valid(n):
			(n as Node).free()


func _wait_until(cond: Callable) -> bool:
	var deadline: int = Time.get_ticks_msec() + WAIT_MS
	while not cond.call() and Time.get_ticks_msec() < deadline:
		await _tree().process_frame
	return cond.call()


## Leader on LEADER_CELL, a dog on DOG_CELL following it. Returns [leader, dog].
func _pair() -> Array:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var leader := Node2D.new()
	var mover: GridMover = GridMover.new()
	mover.name = "GridMover"
	mover.step_time = STEP
	leader.add_child(mover)
	_tree().root.add_child(leader)
	assert_true(mover.setup(grid, LEADER_CELL, R), "leader set up")
	var dog: DogController = DogScene.instantiate()
	dog.auto_tick = false
	dog.get_mover().step_time = STEP
	_tree().root.add_child(dog)
	assert_true(dog.setup_follow(mover, grid, DOG_CELL, R), "dog set up beside the leader")
	return [leader, dog]


func _leader_mover(leader: Node2D) -> GridMover:
	return leader.get_node("GridMover") as GridMover


func test_a_fresh_dog_has_no_owner() -> void:
	var parts: Array = _pair()
	var dog: DogController = parts[1]
	assert_eq(dog._hold_owner, "")
	assert_false(dog.is_held())
	_free(parts)


func test_public_hold_is_owned_externally_and_release_clears_it() -> void:
	var parts: Array = _pair()
	var dog: DogController = parts[1]
	var seq: int = dog._seq_id
	dog.hold()
	assert_eq(dog._hold_owner, "external")
	assert_true(dog.is_held())
	assert_true(dog.release())
	assert_eq(dog._hold_owner, "")
	assert_true(dog._seq_id != seq, "release cancels sequences")
	assert_false(dog.release(), "not held: still false")
	_free(parts)


func test_hold_for_takes_the_hold_like_hold() -> void:
	for owner: String in INTERNAL:
		var parts: Array = _pair()
		var dog: DogController = parts[1]
		var pm: GridMover = _leader_mover(parts[0])
		assert_eq(pm.swap_partner, dog.get_mover(), "following: a swap partner")
		var seq: int = dog._seq_id
		assert_true(dog._hold_for(owner), owner)
		assert_eq(dog._hold_owner, owner)
		assert_true(dog._seq_id > seq, "a new sequence")
		assert_true(dog.is_held())
		assert_eq(dog.get_state(), PuppyBrain.State.HELD)
		assert_eq(pm.swap_partner, null, "unbound: no swap with the leader")
		assert_false(dog.follow.is_bound())
		_free(parts)


func test_hold_for_refuses_while_already_held() -> void:
	var parts: Array = _pair()
	var dog: DogController = parts[1]
	dog.hold()
	var seq: int = dog._seq_id
	assert_false(dog._hold_for("discovery"), "held externally")
	assert_eq(dog._hold_owner, "external", "nothing changed")
	assert_eq(dog._seq_id, seq)
	assert_true(dog.release())
	assert_true(dog._hold_for("discovery"))
	seq = dog._seq_id
	assert_false(dog._hold_for("homecoming"), "held by another internal owner")
	assert_false(dog._hold_for("discovery"), "held by the same owner")
	assert_eq(dog._hold_owner, "discovery")
	assert_eq(dog._seq_id, seq)
	_free(parts)


func test_hold_for_refuses_a_non_internal_owner() -> void:
	var parts: Array = _pair()
	var dog: DogController = parts[1]
	assert_false(dog._hold_for("external"))
	assert_false(dog._hold_for(""))
	assert_false(dog._hold_for("bogus"))
	assert_false(dog.is_held())
	assert_eq(dog._hold_owner, "")
	_free(parts)


func test_public_hold_transfers_from_each_internal_owner() -> void:
	for owner: String in INTERNAL:
		var parts: Array = _pair()
		var dog: DogController = parts[1]
		assert_true(dog._hold_for(owner))
		var seq: int = dog._seq_id  # what a scheduled step of the sequence captured
		assert_true(dog.brain.set_held_action("approach"))
		assert_eq(dog.brain.describe_key(), "held_approach")
		dog._plan_pose = "sit"
		dog._sync_pose()
		assert_eq(dog.get_pose(), "sit")
		var events: Array = []
		dog.behavior_changed.connect(func(o: int, n: int) -> void: events.append([o, n]))
		var poses: Array = []
		dog.pose_changed.connect(func(p: String) -> void: poses.append(p))
		dog.hold()
		assert_eq(dog._hold_owner, "external", owner)
		assert_true(dog.is_held(), "the hold is kept")
		assert_eq(dog.get_state(), PuppyBrain.State.HELD)
		assert_eq(dog.brain.describe_key(), "held", "held action reset to hold")
		assert_true(dog._seq_id != seq, "the captured seq is stale")
		assert_eq(dog._plan_pose, "")
		assert_eq(dog.get_pose(), "stand")
		assert_eq(poses, ["stand"], "the pose follows the cleared plan pose")
		assert_eq(events, [], "no behavior_changed")
		assert_false(dog._release_own(owner), "the old owner can no longer release")
		assert_true(dog.is_held())
		assert_eq(dog._hold_owner, "external")
		_free(parts)


func test_a_repeated_external_hold_is_still_a_noop() -> void:
	var parts: Array = _pair()
	var dog: DogController = parts[1]
	dog.hold()
	assert_true(dog.brain.set_held_action("retreat"))
	var seq: int = dog._seq_id
	dog.hold()
	assert_eq(dog.brain.describe_key(), "held_retreat", "the held action is kept")
	assert_eq(dog._seq_id, seq, "nothing bumped")
	assert_eq(dog._hold_owner, "external")
	_free(parts)


func test_release_own_with_the_wrong_owner_is_a_noop() -> void:
	for owner: String in INTERNAL:
		var other: String = "homecoming" if owner == "discovery" else "discovery"
		var parts: Array = _pair()
		var dog: DogController = parts[1]
		assert_true(dog._hold_for(owner))
		var seq: int = dog._seq_id
		assert_false(dog._release_own(other), "wrong internal owner")
		assert_false(dog._release_own("external"), "external is not releasable here")
		assert_false(dog._release_own(""))
		assert_true(dog.is_held())
		assert_eq(dog._hold_owner, owner)
		assert_eq(dog._seq_id, seq)
		_free(parts)


func test_release_own_never_releases_an_external_hold() -> void:
	var parts: Array = _pair()
	var dog: DogController = parts[1]
	dog.hold()
	assert_false(dog._release_own("discovery"))
	assert_false(dog._release_own("homecoming"))
	assert_true(dog.is_held())
	_free(parts)


func test_release_own_with_the_right_owner_releases() -> void:
	for owner: String in INTERNAL:
		var parts: Array = _pair()
		var dog: DogController = parts[1]
		var pm: GridMover = _leader_mover(parts[0])
		assert_true(dog._hold_for(owner))
		var seq: int = dog._seq_id
		assert_true(dog._release_own(owner), owner)
		assert_false(dog.is_held())
		assert_eq(dog.get_state(), PuppyBrain.State.FOLLOW)
		assert_eq(dog._hold_owner, "")
		assert_true(dog._seq_id != seq, "the sequence is over")
		assert_eq(pm.swap_partner, dog.get_mover(), "re-bound to the leader")
		assert_false(dog._release_own(owner), "a second call is a no-op")
		_free(parts)


func test_public_release_while_an_internal_owner_holds() -> void:
	for owner: String in INTERNAL:
		var parts: Array = _pair()
		var dog: DogController = parts[1]
		assert_true(dog._hold_for(owner))
		var seq: int = dog._seq_id
		dog._plan_pose = "sit"
		assert_true(dog.release(), owner)
		assert_false(dog.is_held())
		assert_eq(dog._hold_owner, "")
		assert_true(dog._seq_id != seq)
		assert_eq(dog._plan_pose, "")
		assert_eq(dog.get_pose(), "stand")
		_free(parts)


func test_setup_follow_clears_the_owner() -> void:
	for owner: String in ALL_OWNERS:
		var parts: Array = _pair()
		var dog: DogController = parts[1]
		if owner == "external":
			dog.hold()
		else:
			assert_true(dog._hold_for(owner))
		var seq: int = dog._seq_id
		assert_true(dog.setup_follow(_leader_mover(parts[0])))
		assert_false(dog.is_held(), owner)
		assert_eq(dog._hold_owner, "")
		assert_true(dog._seq_id != seq)
		_free(parts)


func test_detach_from_player_clears_the_owner() -> void:
	var parts: Array = _pair()
	var dog: DogController = parts[1]
	assert_true(dog._hold_for("homecoming"))
	var seq: int = dog._seq_id
	dog.detach_from_player()
	assert_eq(dog._hold_owner, "")
	assert_true(dog._seq_id != seq)
	_free(parts)


func test_leaving_the_tree_clears_the_owner() -> void:
	var parts: Array = _pair()
	var dog: DogController = parts[1]
	assert_true(dog._hold_for("discovery"))
	var seq: int = dog._seq_id
	_tree().root.remove_child(dog)
	assert_eq(dog._hold_owner, "")
	assert_true(dog._seq_id != seq)
	_free(parts)


# --- an internal hold ends when the dog is detached or leaves the tree (QA F2) --------------------

## Gives the dog an owner: "external" through hold(), else an internal sequence's hold with a plan pose.
func _own(dog: DogController, owner: String) -> void:
	if owner == "external":
		dog.hold()
		return
	assert_true(dog._hold_for(owner), owner)
	dog._plan_pose = "sit"
	dog._sync_pose()


func test_detach_ends_an_internal_hold_in_place_and_leaves_an_external_one() -> void:
	for owner: String in ALL_OWNERS:
		var parts: Array = _pair()
		var dog: DogController = parts[1]
		var poses: Array = []
		_own(dog, owner)
		dog.pose_changed.connect(func(p: String) -> void: poses.append(p))
		var cell: Vector2i = dog.get_mover().cell
		dog.detach_from_player()
		assert_eq(dog._hold_owner, "", owner)
		assert_eq(dog.get_mover().cell, cell, "%s: stays where it is" % owner)
		assert_eq(dog._held_leader, null, owner)
		if owner == "external":
			assert_true(dog.is_held(), "an external hold is left exactly as it was")
			assert_eq(dog.get_state(), PuppyBrain.State.HELD)
			assert_eq(poses, [], "no pose change")
		else:
			assert_false(dog.is_held(), "%s: not held" % owner)
			assert_eq(dog.get_state(), PuppyBrain.State.FOLLOW, owner)
			assert_eq(dog._plan_pose, "", owner)
			assert_eq(dog.get_pose(), "stand", owner)
			assert_eq(poses, ["stand"], "%s: pose_changed fired once" % owner)
			assert_false(dog._release_own(owner), "nothing left to release")
		_free(parts)


func test_leaving_the_tree_ends_an_internal_hold_and_a_re_added_dog_is_free() -> void:
	for owner: String in ALL_OWNERS:
		var parts: Array = _pair()
		var dog: DogController = parts[1]
		var poses: Array = []
		_own(dog, owner)
		dog.pose_changed.connect(func(p: String) -> void: poses.append(p))
		var seq: int = dog._seq_id
		_tree().root.remove_child(dog)
		assert_eq(dog._hold_owner, "", owner)
		assert_true(dog._seq_id != seq, "%s: sequences cancelled" % owner)
		if owner == "external":
			assert_true(dog.is_held(), "an external hold is left as it was")
			assert_eq(poses, [])
			_free(parts)
			continue
		assert_false(dog.is_held(), "%s: not held after leaving the tree" % owner)
		assert_eq(dog._held_leader, null, owner)
		assert_eq(dog._plan_pose, "", owner)
		assert_eq(poses, ["stand"], "%s: pose_changed fired once" % owner)
		# Back in the tree: still not held, and nothing acts on the dead sequence.
		_tree().root.add_child(dog)
		assert_true(dog.setup_follow(_leader_mover(parts[0])), "re-bound")
		var cell: Vector2i = dog.get_mover().cell
		for i: int in 40:
			dog.tick(0.25)
		assert_false(dog.is_held(), "%s: stays free" % owner)
		assert_eq(dog.get_pose(), "stand", owner)
		assert_eq(dog.get_mover().cell, cell, "%s: nothing moved it" % owner)
		_free(parts)


# --- scene change --------------------------------------------------------------------------------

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


func _go(router: SceneRouterScript, scene_id: String, spawn_id: String) -> bool:
	var state: Dictionary = {"done": false, "ok": false}
	var run := func() -> void:
		state["ok"] = await router.go_to(scene_id, spawn_id)
		state["done"] = true
	run.call()
	assert_true(await _wait_until(func() -> bool: return state["done"]), "go_to(%s, %s) finished in time" % [scene_id, spawn_id])
	return state["ok"]


## An attached dog in the house; returns [host, router, dog].
func _attached_in_house() -> Array:
	var host := Node2D.new()
	host.name = "DogHoldOwnershipTestWorldHost"
	var router: SceneRouterScript = _router(host)
	var dog: DogController = DogScene.instantiate()
	dog.auto_tick = false
	dog.get_mover().step_time = STEP
	dog.attach_to_player(router)
	assert_true(await _go(router, "house", "start"))
	return [host, router, dog]


func _cleanup(host: Node2D, router: SceneRouterScript, dog: DogController) -> void:
	dog.detach_from_player()
	host.queue_free()
	router.queue_free()
	await _tree().process_frame


func test_scene_change_with_an_external_hold_keeps_held_and_the_owner() -> void:
	var parts: Array = await _attached_in_house()
	var router: SceneRouterScript = parts[1]
	var dog: DogController = parts[2]
	dog.hold()
	assert_true(await _go(router, "neighborhood", "from_house"))
	assert_true(dog.is_held(), "the puppy-m1 behavior: still HELD in the new world")
	assert_eq(dog.brain.get_base_state(), PuppyBrain.State.HELD, "no arrival reaction hides it either way")
	assert_eq(dog._hold_owner, "external")
	assert_eq(dog.get_parent(), router.get_world().get_node("Actors"))
	assert_false(dog.follow.is_bound())
	assert_true(dog.release())
	assert_eq(dog._hold_owner, "")
	await _cleanup(parts[0], router, dog)


func test_scene_change_with_an_internal_owner_leaves_nothing_held() -> void:
	for owner: String in INTERNAL:
		var parts: Array = await _attached_in_house()
		var router: SceneRouterScript = parts[1]
		var dog: DogController = parts[2]
		var pm: GridMover = (router.get_player() as PlayerController).get_mover()
		assert_true(dog._hold_for(owner), owner)
		var seq: int = dog._seq_id
		assert_true(await _go(router, "neighborhood", "from_house"))
		assert_false(dog.is_held(), "no hold survives the scene change")
		assert_eq(dog.brain.get_base_state(), PuppyBrain.State.FOLLOW)
		assert_eq(dog._hold_owner, "")
		assert_true(dog._seq_id != seq, "the sequence is cancelled")
		assert_eq(dog.get_parent(), router.get_world().get_node("Actors"))
		assert_true(dog.follow.is_bound(), "following the player in the new world")
		assert_eq(pm.swap_partner, dog.get_mover())
		assert_true(dog.follow.is_follower_placed())
		await _cleanup(parts[0], router, dog)

## home-actions T2: the hold lease on DogController (get_hold_generation, acquire_hold_lease,
## hold_lease_valid, release_hold_lease). A dog (auto_tick = false) follows a bare leader GridMover on
## a small WorldGrid, as in test_dog_hold_ownership.gd; the scene-change tests use a fresh SceneRouter.
## Every wait has a time budget. Each test frees what it created. GameState is never touched.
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


# --- acquiring and releasing ---------------------------------------------------------------------

func test_a_lease_on_a_free_puppy_takes_an_action_hold_and_release_gives_it_back() -> void:
	var parts: Array = _pair()
	var dog: DogController = parts[1]
	var gen0: int = dog.get_hold_generation()
	var token: int = dog.acquire_hold_lease()
	assert_true(token > 0, "a token")
	assert_true(dog.is_held())
	assert_eq(dog._hold_owner, "action")
	assert_true(dog.get_hold_generation() > gen0, "taking the hold moved the generation")
	assert_true(dog.hold_lease_valid(token))
	assert_true(dog.release_hold_lease(token), "released")
	assert_false(dog.is_held(), "the lease owned the hold")
	assert_eq(dog._hold_owner, "")
	assert_true(dog.follow.is_bound(), "following the leader again")
	assert_false(dog.hold_lease_valid(token), "the token is stale")
	assert_false(dog.release_hold_lease(token), "a second release does nothing")
	_free(parts)


func test_tokens_are_never_reused() -> void:
	var parts: Array = _pair()
	var dog: DogController = parts[1]
	var first: int = dog.acquire_hold_lease()
	dog.release_hold_lease(first)
	var second: int = dog.acquire_hold_lease()
	assert_true(second > first, "a newer token")
	dog.release_hold_lease(second)
	_free(parts)


func test_a_second_lease_is_refused_while_one_is_active() -> void:
	var parts: Array = _pair()
	var dog: DogController = parts[1]
	var token: int = dog.acquire_hold_lease()
	assert_eq(dog.acquire_hold_lease(), 0, "no overlapping owned lease")
	assert_eq(dog.acquire_hold_lease(dog.get_hold_generation()), 0, "no overlapping borrowed lease")
	assert_true(dog.hold_lease_valid(token), "the first one is untouched")
	dog.release_hold_lease(token)
	_free(parts)


func test_a_stale_release_never_touches_a_newer_lease() -> void:
	var parts: Array = _pair()
	var dog: DogController = parts[1]
	var old_token: int = dog.acquire_hold_lease()
	dog.release_hold_lease(old_token)
	var new_token: int = dog.acquire_hold_lease()
	assert_true(dog.set_action_pose("sit", new_token))
	assert_false(dog.release_hold_lease(old_token), "inert")
	assert_true(dog.hold_lease_valid(new_token), "the newer lease lives")
	assert_true(dog.is_held())
	assert_eq(dog.get_pose(), "sit", "its pose is untouched")
	dog.release_hold_lease(new_token)
	_free(parts)


# --- borrowing the opening's hold ----------------------------------------------------------------

func test_a_borrowed_lease_needs_the_recorded_generation_and_never_releases_the_hold() -> void:
	var parts: Array = _pair()
	var dog: DogController = parts[1]
	dog.hold()
	var gen: int = dog.get_hold_generation()
	assert_eq(dog.acquire_hold_lease(gen + 1), 0, "a wrong generation is refused")
	var token: int = dog.acquire_hold_lease(gen)
	assert_true(token > 0, "the right generation is borrowed")
	assert_eq(dog.get_hold_generation(), gen, "borrowing moves nothing")
	assert_eq(dog._hold_owner, "external")
	assert_true(dog.release_hold_lease(token))
	assert_true(dog.is_held(), "the opener's hold stays")
	assert_eq(dog._hold_owner, "external")
	assert_eq(dog.get_hold_generation(), gen, "ending the borrow moves nothing either")
	assert_true(dog.release(), "the opener can still release its own hold")
	_free(parts)


func test_a_borrow_is_refused_on_a_free_puppy_and_on_an_internal_hold() -> void:
	var parts: Array = _pair()
	var dog: DogController = parts[1]
	assert_eq(dog.acquire_hold_lease(dog.get_hold_generation()), 0, "free puppy")
	assert_true(dog._hold_for("homecoming"))
	assert_eq(dog.acquire_hold_lease(dog.get_hold_generation()), 0, "someone else's internal hold")
	dog._release_own("homecoming")
	_free(parts)


# --- generation bumps and touches ----------------------------------------------------------------

func test_every_hold_transition_moves_the_generation() -> void:
	var parts: Array = _pair()
	var dog: DogController = parts[1]
	var g0: int = dog.get_hold_generation()
	dog.hold()
	var g1: int = dog.get_hold_generation()
	assert_true(g1 > g0, "hold")
	dog.hold()
	var g2: int = dog.get_hold_generation()
	assert_true(g2 > g1, "a hold() while already held is a touch")
	assert_true(dog.is_held(), "the touch changes nothing else")
	assert_true(dog.release())
	assert_true(dog.get_hold_generation() > g2, "release")
	_free(parts)


func test_a_touch_ends_the_lease_but_not_the_hold() -> void:
	var parts: Array = _pair()
	var dog: DogController = parts[1]
	var token: int = dog.acquire_hold_lease()
	assert_true(dog.set_action_pose("sit", token))
	dog.hold()  # someone else's hold() while the lease holds the puppy
	assert_false(dog.hold_lease_valid(token), "the lease is over")
	assert_false(dog.release_hold_lease(token), "its release is inert")
	assert_true(dog.is_held(), "the hold transferred and stays")
	assert_eq(dog._hold_owner, "external")
	assert_eq(dog.get_pose(), "stand", "the leased pose went with the lease")
	assert_true(dog.release())
	_free(parts)


func test_someone_releasing_the_puppy_invalidates_a_borrowed_lease() -> void:
	var parts: Array = _pair()
	var dog: DogController = parts[1]
	dog.hold()
	var token: int = dog.acquire_hold_lease(dog.get_hold_generation())
	assert_true(dog.release())
	assert_false(dog.hold_lease_valid(token))
	assert_false(dog.release_hold_lease(token))
	assert_false(dog.is_held(), "the stale release did not re-hold or release anything")
	_free(parts)


func test_freeing_a_leased_dog_is_clean() -> void:
	var parts: Array = _pair()
	var dog: DogController = parts[1]
	var token: int = dog.acquire_hold_lease()
	assert_true(dog.set_leash_preview(token, true))
	assert_true(dog.play_hop(token))
	_free(parts)
	await _tree().process_frame
	assert_true(true, "no error freeing mid-lease")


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
	assert_true(await _wait_until(func() -> bool: return state["done"]), "go_to finished in time")
	return state["ok"]


func _attached_in_house() -> Array:
	var host := Node2D.new()
	host.name = "DogHoldLeaseTestWorldHost"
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


func test_a_scene_change_ends_an_owned_lease_and_the_hold() -> void:
	var parts: Array = await _attached_in_house()
	var router: SceneRouterScript = parts[1]
	var dog: DogController = parts[2]
	var token: int = dog.acquire_hold_lease()
	assert_true(dog.set_action_pose("sit", token))
	assert_true(await _go(router, "neighborhood", "from_house"))
	assert_false(dog.hold_lease_valid(token), "the lease is gone")
	assert_false(dog.is_held(), "an action hold never survives a scene change")
	assert_eq(dog.get_pose(), "stand")
	assert_false(dog.release_hold_lease(token))
	await _cleanup(parts[0], router, dog)


func test_a_scene_change_ends_a_borrowed_lease_but_keeps_the_external_hold_and_generation() -> void:
	var parts: Array = await _attached_in_house()
	var router: SceneRouterScript = parts[1]
	var dog: DogController = parts[2]
	dog.hold()
	var gen: int = dog.get_hold_generation()
	var token: int = dog.acquire_hold_lease(gen)
	assert_true(token > 0)
	assert_true(await _go(router, "neighborhood", "from_house"))
	assert_false(dog.hold_lease_valid(token), "the lease did not survive")
	assert_true(dog.is_held(), "the external hold did (puppy-m1 behaviour)")
	assert_eq(dog.get_hold_generation(), gen, "the opener's recorded generation still matches")
	assert_true(dog.release())
	await _cleanup(parts[0], router, dog)


func test_detaching_ends_the_lease() -> void:
	var parts: Array = await _attached_in_house()
	var router: SceneRouterScript = parts[1]
	var dog: DogController = parts[2]
	var token: int = dog.acquire_hold_lease()
	assert_true(dog.set_leash_preview(token, true))
	dog.detach_from_player()
	assert_false(dog.hold_lease_valid(token))
	assert_false(dog.is_held())
	assert_false(dog.is_leash_line_visible(), "the preview went too")
	parts[0].queue_free()
	router.queue_free()
	await _tree().process_frame

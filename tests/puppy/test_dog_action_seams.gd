## home-actions T2: what a lease can show on DogController: the action pose, the leased hop and bob (pause
## safe: node-bound tweens), and the indoor leash-line preview. A dog (auto_tick = false) follows a bare
## leader on a small WorldGrid. Every wait has a time budget. GameState is never touched.
extends "res://tests/test_case.gd"

const DogController := preload("res://scripts/puppy/dog_controller.gd")
const DogScene := preload("res://scenes/actors/dog/dog.tscn")
const GridMover := preload("res://scripts/core/grid_mover.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

const BOUNDS: Rect2i = Rect2i(0, 0, 12, 8)
const STEP: float = 0.02
const WAIT_MS: int = 3000
const R: Vector2i = Vector2i.RIGHT
const LEADER_CELL: Vector2i = Vector2i(5, 3)
const DOG_CELL: Vector2i = Vector2i(4, 3)


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _free(nodes: Array) -> void:
	_tree().paused = false
	for n: Variant in nodes:
		if is_instance_valid(n):
			(n as Node).free()


func _wait_until(cond: Callable) -> bool:
	var deadline: int = Time.get_ticks_msec() + WAIT_MS
	while not cond.call() and Time.get_ticks_msec() < deadline:
		await _tree().process_frame
	return cond.call()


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


# --- action pose ---------------------------------------------------------------------------------

func test_a_leased_pose_shows_describes_and_ends_with_the_lease() -> void:
	var parts: Array = _pair()
	var dog: DogController = parts[1]
	var poses: Array[String] = []
	dog.pose_changed.connect(func(p: String) -> void: poses.append(p))
	var token: int = dog.acquire_hold_lease()
	assert_true(dog.set_action_pose("sit", token))
	assert_eq(dog.get_pose(), "sit")
	assert_eq(dog.get_action_pose(), "sit")
	assert_eq(poses, ["sit"], "pose_changed said so once")
	assert_true(dog.release_hold_lease(token))
	assert_eq(dog.get_pose(), "stand", "back to standing")
	assert_eq(dog.get_action_pose(), "")
	assert_eq(poses, ["sit", "stand"])
	_free(parts)


func test_an_action_pose_needs_a_known_pose_a_held_puppy_and_a_valid_token() -> void:
	var parts: Array = _pair()
	var dog: DogController = parts[1]
	assert_false(dog.set_action_pose("sit"), "a free puppy shows no action pose")
	var token: int = dog.acquire_hold_lease()
	assert_false(dog.set_action_pose("dance", token), "unknown pose")
	assert_false(dog.set_action_pose("sit", token + 1), "wrong token")
	assert_false(dog.set_action_pose("sit"), "an unleased pose is refused while a lease is active")
	assert_eq(dog.get_pose(), "stand", "nothing changed")
	dog.release_hold_lease(token)
	_free(parts)


func test_the_openings_unleased_pose_survives_a_borrowed_lease() -> void:
	var parts: Array = _pair()
	var dog: DogController = parts[1]
	dog.hold()
	assert_true(dog.set_action_pose("sit"), "the opener's waiting pose")
	var token: int = dog.acquire_hold_lease(dog.get_hold_generation())
	assert_true(token > 0)
	assert_eq(dog.get_pose(), "sit", "borrowing keeps it")
	assert_false(dog.clear_action_pose(token), "the lease cannot clear a pose it did not set")
	assert_true(dog.release_hold_lease(token))
	assert_eq(dog.get_pose(), "sit", "ending the borrow keeps it")
	assert_true(dog.clear_action_pose(), "the opener clears its own pose")
	assert_eq(dog.get_pose(), "stand")
	assert_true(dog.release())
	_free(parts)


func test_a_lease_pose_replaces_the_openers_and_the_opener_restores_its_own() -> void:
	var parts: Array = _pair()
	var dog: DogController = parts[1]
	dog.hold()
	dog.set_action_pose("sit")
	var token: int = dog.acquire_hold_lease(dog.get_hold_generation())
	assert_true(dog.set_action_pose("lie_down", token))
	assert_eq(dog.get_pose(), "lie_down")
	assert_true(dog.release_hold_lease(token))
	assert_eq(dog.get_pose(), "stand", "the leased pose is gone; the opener restores its own")
	assert_true(dog.set_action_pose("sit"))
	assert_eq(dog.get_pose(), "sit")
	assert_true(dog.release())
	assert_eq(dog.get_pose(), "stand", "a release ends every pose")
	_free(parts)


func test_a_pose_never_outlives_the_hold() -> void:
	var parts: Array = _pair()
	var dog: DogController = parts[1]
	dog.hold()
	dog.set_action_pose("sit")
	dog.release()
	assert_eq(dog.get_action_pose(), "")
	assert_eq(dog.get_pose(), "stand")
	_free(parts)


# --- hop and bob ---------------------------------------------------------------------------------

func test_a_leased_hop_lifts_the_body_and_settles() -> void:
	var parts: Array = _pair()
	var dog: DogController = parts[1]
	var token: int = dog.acquire_hold_lease()
	assert_true(dog.play_hop(token))
	assert_true(dog.is_lease_motion_running())
	assert_true(await _wait_until(func() -> bool: return dog._hop_offset < -0.5), "it rose")
	assert_true(await _wait_until(func() -> bool: return not dog.is_lease_motion_running()), "it finished")
	assert_eq(dog._hop_offset, 0.0, "Body is back at rest")
	assert_eq(dog.get_body().position, dog._body_rest)
	dog.release_hold_lease(token)
	_free(parts)


func test_a_leased_bob_repeats_and_settles() -> void:
	var parts: Array = _pair()
	var dog: DogController = parts[1]
	var token: int = dog.acquire_hold_lease()
	assert_true(dog.play_bob(token, 2, 2.0))
	assert_true(dog.is_lease_motion_running())
	assert_true(await _wait_until(func() -> bool: return dog._hop_offset < -0.5), "it dipped")
	assert_true(await _wait_until(func() -> bool: return not dog.is_lease_motion_running()), "it finished")
	assert_eq(dog._hop_offset, 0.0)
	dog.release_hold_lease(token)
	_free(parts)


func test_motion_needs_a_valid_lease() -> void:
	var parts: Array = _pair()
	var dog: DogController = parts[1]
	assert_false(dog.play_hop(0), "no lease")
	assert_false(dog.play_bob(1), "no lease")
	var token: int = dog.acquire_hold_lease()
	dog.release_hold_lease(token)
	assert_false(dog.play_hop(token), "stale token")
	assert_false(dog.is_lease_motion_running())
	_free(parts)


func test_ending_the_lease_stops_a_running_hop_at_rest() -> void:
	var parts: Array = _pair()
	var dog: DogController = parts[1]
	var token: int = dog.acquire_hold_lease()
	dog.play_hop(token)
	assert_true(await _wait_until(func() -> bool: return dog._hop_offset < -0.5), "it rose")
	dog.release_hold_lease(token)
	assert_false(dog.is_lease_motion_running())
	assert_eq(dog._hop_offset, 0.0, "Body back at rest at once")
	assert_eq(dog.get_body().position, dog._body_rest)
	_free(parts)


func test_a_new_motion_replaces_the_running_one_cleanly() -> void:
	var parts: Array = _pair()
	var dog: DogController = parts[1]
	var token: int = dog.acquire_hold_lease()
	dog.play_hop(token)
	assert_true(dog.play_bob(token, 1, 2.0))
	assert_true(await _wait_until(func() -> bool: return not dog.is_lease_motion_running()))
	assert_eq(dog._hop_offset, 0.0)
	dog.release_hold_lease(token)
	_free(parts)


func test_a_paused_tree_freezes_a_leased_motion() -> void:
	var parts: Array = _pair()
	var dog: DogController = parts[1]
	var token: int = dog.acquire_hold_lease()
	dog.play_bob(token, 6, 3.0)
	assert_true(await _wait_until(func() -> bool: return dog._hop_offset < -0.5), "it dipped")
	_tree().paused = true
	await _tree().process_frame
	var frozen: float = dog._hop_offset
	var until: int = Time.get_ticks_msec() + 300
	while Time.get_ticks_msec() < until:
		await _tree().process_frame
	assert_eq(dog._hop_offset, frozen, "no movement while paused")
	assert_true(dog.is_lease_motion_running(), "and it did not finish behind the pause")
	_tree().paused = false
	assert_true(await _wait_until(func() -> bool: return not dog.is_lease_motion_running()), "it resumes and finishes")
	assert_eq(dog._hop_offset, 0.0)
	dog.release_hold_lease(token)
	_free(parts)


# --- leash-line preview --------------------------------------------------------------------------

func test_the_preview_shows_the_line_indoors_without_the_leash_being_attached() -> void:
	var parts: Array = _pair()
	var dog: DogController = parts[1]
	var line: Node2D = dog.get_node("LeashLine") as Node2D
	assert_false(dog.is_leash_line_visible(), "hidden by default")
	var token: int = dog.acquire_hold_lease()
	assert_true(dog.set_leash_preview(token, true))
	assert_true(dog.is_leash_line_visible(), "the preview")
	assert_true(line.visible, "the node agrees")
	assert_true(dog.set_leash_preview(token, false))
	assert_false(dog.is_leash_line_visible())
	assert_false(line.visible)
	dog.release_hold_lease(token)
	_free(parts)


func test_the_preview_ends_with_the_lease_and_never_persists() -> void:
	var parts: Array = _pair()
	var dog: DogController = parts[1]
	var line: Node2D = dog.get_node("LeashLine") as Node2D
	var token: int = dog.acquire_hold_lease()
	dog.set_leash_preview(token, true)
	dog.release_hold_lease(token)
	assert_false(dog.is_leash_line_visible(), "gone with the lease")
	assert_false(line.visible)
	var again: int = dog.acquire_hold_lease()
	assert_false(dog.is_leash_line_visible(), "a new lease starts without it")
	dog.release_hold_lease(again)
	_free(parts)


func test_a_stale_token_cannot_set_the_preview() -> void:
	var parts: Array = _pair()
	var dog: DogController = parts[1]
	var token: int = dog.acquire_hold_lease()
	dog.release_hold_lease(token)
	assert_false(dog.set_leash_preview(token, true))
	assert_false(dog.is_leash_line_visible())
	_free(parts)


func test_the_art_switch_still_hides_the_preview() -> void:
	var parts: Array = _pair()
	var dog: DogController = parts[1]
	var token: int = dog.acquire_hold_lease()
	dog.set_leash_preview(token, true)
	dog.leash_line_enabled = false
	assert_false(dog.is_leash_line_visible())
	dog.leash_line_enabled = true
	assert_true(dog.is_leash_line_visible())
	dog.release_hold_lease(token)
	_free(parts)

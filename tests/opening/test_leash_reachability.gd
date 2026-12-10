## T2: reproduce collecting the leash the way a player does it, through the real input path, the real
## following puppy and the real dialogue director (docs/lanes/opening.md "For art" holds the evidence).
## A pass here proves only the paths below, not that the owner's playtest failure was identification.
## Scenarios (QUICK boot, the house):
##   A  walk from spawn:start to the doormat cell (7,8) and press down into the hook, then E.
##   B  the same, but E pressed while still facing right after arriving (no turn toward the hook).
##   C  the only cell that faces the hook is (7,8): every other neighbor of (7,9) is a wall or the door.
##   D  pressing down from (6,8) (the natural first try beside the hook) walks out of the house.
##   E  the puppy standing on (7,8) when the player arrives: the player swaps with it and still collects.
extends "res://tests/test_case.gd"

const Env := preload("res://tests/opening/opening_env.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const DogController := preload("res://scripts/puppy/dog_controller.gd")

const HOOK: Vector2i = Vector2i(7, 9)
const FACE_CELL: Vector2i = Vector2i(7, 8)
const HAS_LEASH: String = "day1.has_leash"


func _hold_to(env: Env, action: StringName, cell: Vector2i) -> bool:
	return await env.hold(action, func() -> bool: return env.player_cell() == cell)


## From spawn:start (5,5): down to the doormat row, then right along it to `target_x`.
func _walk_to_doormat(env: Env, target_x: int) -> void:
	assert_true(await _hold_to(env, &"move_down", Vector2i(5, 8)), "down to the doormat row")
	assert_true(await _hold_to(env, &"move_right", Vector2i(target_x, 8)), "right along the doormat row to x=%d" % target_x)


func test_a_walk_to_the_hook_press_down_then_e_collects_the_leash() -> void:
	var env := Env.new()
	assert_true(await env.boot(), "booted")
	assert_eq(env.scene_id(), "house")
	assert_eq(env.player_cell(), Vector2i(5, 5), "spawn:start")
	assert_eq(GameState.get_flag(HAS_LEASH), null, "the leash is not collected yet")
	await _walk_to_doormat(env, 7)
	assert_eq(env.player_cell(), FACE_CELL, "on the doormat cell beside the door")
	assert_eq(env.facing(), Vector2i.RIGHT, "arrived facing right: the hook is not in front yet")
	assert_true(env.puppy().follow.is_follower_placed(), "the real puppy is following")
	# Pressing down into the hook only turns the player (the hook tile is solid).
	Input.action_press(&"move_down")
	await env.frames(3)
	Input.action_release(&"move_down")
	await env.wait_until(func() -> bool: return not env.player.get_mover().is_moving())
	assert_eq(env.player_cell(), FACE_CELL, "the solid hook did not let the player walk")
	assert_eq(env.facing(), Vector2i.DOWN, "pressing down turned the player to face the hook")
	await env.press(KEY_E)
	assert_true(env.ui.is_dialogue_open(), "E opened the leash dialogue")
	assert_eq(env.ui.get_dialogue_id(), "house.leash", "the real dialogue data played (not the placeholder)")
	assert_true(await env.finish_dialogue(), "the dialogue closed")
	await env.finish_home_action()  # the ask only starts the run (home-actions); the commit sets the flag
	assert_eq(GameState.get_flag(HAS_LEASH), true, "day1.has_leash set")
	assert_eq(GameState.get_input_lock_reasons(), PackedStringArray(), "no lock left")
	await env.free_all()


func test_b_e_while_still_facing_right_does_nothing() -> void:
	var env := Env.new()
	assert_true(await env.boot(), "booted")
	await _walk_to_doormat(env, 7)
	assert_eq(env.facing(), Vector2i.RIGHT)
	await env.press(KEY_E)
	assert_false(env.ui.is_dialogue_open(), "E faced the open floor: nothing happened (no cue, no message)")
	assert_eq(GameState.get_flag(HAS_LEASH), null)
	await env.free_all()


func test_c_the_only_cell_that_faces_the_hook_is_the_doormat_cell() -> void:
	var env := Env.new()
	assert_true(await env.boot(), "booted")
	var world: Node = env.router.get_world()
	assert_eq(world.call("get_marker_cell", "object:leash"), HOOK)
	var grid: WorldGrid = world.call("get_grid")
	var walkable: Array[Vector2i] = []
	for n: Vector2i in WorldGrid.neighbors4(HOOK):
		if grid.in_bounds(n) and not grid.is_solid(n):
			walkable.append(n)
	# (6,9) is the front door cell: walkable, but standing there fires the door at once.
	assert_eq(walkable.size(), 2, "walkable neighbors of the hook: %s" % [walkable])
	assert_has(walkable, FACE_CELL)
	assert_has(walkable, Vector2i(6, 9), "the door cell is the other neighbor")
	assert_true(grid.is_solid(HOOK), "the hook is a solid tile")
	await env.free_all()


func test_d_pressing_down_beside_the_hook_walks_out_of_the_house() -> void:
	var env := Env.new()
	assert_true(await env.boot(), "booted")
	await _walk_to_doormat(env, 6)
	assert_eq(env.player_cell(), Vector2i(6, 8), "on the doormat cell above the door")
	Input.action_press(&"move_down")
	var left: bool = await env.wait_until(func() -> bool:
		return env.scene_id() == "neighborhood" and not env.router.is_transitioning())
	Input.action_release(&"move_down")
	assert_true(left, "pressing down from (6,8) steps onto the door and leaves (today there is no gate)")
	assert_eq(GameState.get_flag(HAS_LEASH), null, "and the leash was not collected")
	await env.free_all()


func test_e_a_puppy_standing_on_the_face_cell_swaps_and_the_leash_is_still_collected() -> void:
	var env := Env.new()
	assert_true(await env.boot(), "booted")
	await _walk_to_doormat(env, 6)
	var puppy: DogController = env.puppy()
	await env.wait_until(func() -> bool: return not puppy.get_mover().is_moving() and puppy.follow.get_trail().is_empty())
	# Put the puppy exactly where the player needs to stand (an idle sniff can do this in play).
	assert_true(puppy.get_mover().place(FACE_CELL, Vector2i.LEFT), "puppy placed on the face cell")
	puppy.follow.reset()
	assert_true(await _hold_to(env, &"move_right", FACE_CELL), "walking into the puppy swapped places")
	assert_eq(puppy.get_mover().cell, Vector2i(6, 8), "the puppy took the cell the player left")
	Input.action_press(&"move_down")
	await env.frames(3)
	Input.action_release(&"move_down")
	await env.wait_until(func() -> bool: return not env.player.get_mover().is_moving())
	assert_eq(env.facing(), Vector2i.DOWN)
	await env.press(KEY_E)
	assert_true(env.ui.is_dialogue_open(), "E opened the leash dialogue")
	assert_true(await env.finish_dialogue(), "closed")
	await env.finish_home_action()  # the ask only starts the run (home-actions); the commit sets the flag
	assert_eq(GameState.get_flag(HAS_LEASH), true)
	await env.free_all()

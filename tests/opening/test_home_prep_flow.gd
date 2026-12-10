## home-actions T12, PRODUCTION PATH: the whole preparation at home through a real `Main` in MENU mode, a real New Game, real keys through the UI (E, 1 to 3), real held movement
## keys, the production data, the real driver and real step timings (only the sequences' own wait clock runs 4 times faster, `home_tick_scale`; steps and motions stay real).
## Three different orders: meet, feed, leash; leash, feed, meet; feed, play, rest, leash, meet. Each ends on the cell above the front door with the goal line shown once, no input
## lock, no hold on the puppy, the opening no longer holding it, the leash attached, every fact published once and the checklist reading "Ready: the front door".
## (The branch matrix with fixtures, blocked, cancelled, repeated and interrupted, is in test_home_actions_lifecycle.gd, test_home_leash.gd, test_home_toy.gd and test_home_rest.gd.)
extends "res://tests/test_case.gd"

const Env := preload("res://tests/opening/opening_env.gd")
const HomeProgress := preload("res://scripts/menus/home_progress.gd")
const Leash := preload("res://scripts/puppy/leash.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

const NO_LOCKS: PackedStringArray = []
const SCALE: float = 4.0
const BOWL_FRONT: Vector2i = Vector2i(10, 2)
const HOOK_FRONT: Vector2i = Vector2i(7, 8)
const BASKET_FRONT: Vector2i = Vector2i(2, 7)
const BED_FRONT: Vector2i = Vector2i(1, 7)
const ABOVE_DOOR: Vector2i = Vector2i(6, 8)
const GOAL_FRAGMENT: String = "staring at the door"


func _new_game(env: Env, pick: int) -> void:
	env.home_instant = false
	env.home_tick_scale = SCALE
	var log: Dictionary = await env.start_game(pick)
	assert_true(log["ok"], "the New Game started with real keys")
	assert_true(env.main.get_opening().is_holding_puppy(), "the opening holds the puppy until the meeting")


## Walks to `cell` on real held keys (one retry for the cold start), then faces `dir`.
func _go(env: Env, cell: Vector2i, dir: Vector2i) -> void:
	var arrived: bool = await env.walk_to(cell)
	if not arrived:
		arrived = await env.walk_to(cell)
	if not arrived:
		assert_true(arrived, "walked to %s" % cell)
	if dir != Vector2i.ZERO:
		await env.turn_toward(dir)


## E and the menu choice `choice`, then the whole run (ack, sequence, result text, goal line) read with E.
func _do(env: Env, choice: int, shown: PackedStringArray, label: String) -> void:
	var lines: PackedStringArray = await env.talk(choice)
	assert_true(lines.size() >= 1, "%s: E opened something" % label)
	shown.append_array(lines)
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "%s: no stuck lock afterwards" % label)


func _feed(env: Env, shown: PackedStringArray) -> void:
	await _go(env, BOWL_FRONT, Vector2i.UP)
	await _do(env, 1, shown, "feed")
	assert_eq(GameState.get_flag("home.fed.result"), "ate")


func _leash(env: Env, shown: PackedStringArray) -> void:
	await _go(env, HOOK_FRONT, Vector2i.DOWN)
	await _do(env, 1, shown, "leash")
	assert_eq(GameState.get_flag("home.leash.result"), "clipped")


func _play(env: Env, shown: PackedStringArray) -> void:
	await _go(env, BASKET_FRONT, Vector2i.DOWN)
	await _do(env, 1, shown, "play")
	assert_eq(GameState.get_flag("home.toy.result"), "played")


func _rest(env: Env, shown: PackedStringArray) -> void:
	await _go(env, BED_FRONT, Vector2i.DOWN)
	await _do(env, 1, shown, "rest")
	assert_eq(GameState.get_flag("home.rest.result"), "rested")


## Walks next to the waiting puppy, faces it, and meets it (Stay still).
func _meet(env: Env, shown: PackedStringArray) -> void:
	var puppy: Node = env.puppy()
	var at: Vector2i = puppy.get_mover().cell
	var grid: WorldGrid = env.router.get_world().call("get_grid")
	var target: Vector2i = Vector2i(-1, -1)
	for n: Vector2i in WorldGrid.neighbors4(at):
		if grid.in_bounds(n) and not grid.is_blocked(n, env.player):
			target = n
			break
	assert_true(target != Vector2i(-1, -1), "a free cell beside the puppy")
	await _go(env, target, at - target)
	await _do(env, 1, shown, "meet")
	assert_eq(GameState.get_flag("day1.met_puppy"), true)
	assert_true(GameState.get_flag("home.first_meeting.result") != null, "the meeting result fact is published")


func _finish_at_the_door(env: Env, shown: PackedStringArray, label: String) -> void:
	await _go(env, ABOVE_DOOR, Vector2i.ZERO)
	await env.frames(4)
	var puppy: Node = env.puppy()
	assert_true(HomeProgress.is_ready(), "%s: nothing is missing" % label)
	assert_true(Leash.is_attached(GameState), "%s: the leash is attached" % label)
	assert_false(puppy.is_held(), "%s: no hold is left on the puppy" % label)
	assert_false(env.main.get_opening().is_holding_puppy(), "%s: the opening gave the puppy back" % label)
	assert_eq(puppy.get_pose(), "stand", "%s: no leased pose is left" % label)
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "%s: no input lock" % label)
	assert_eq(GameState.get_flag("home.request"), null, "%s: no request left over" % label)
	var goal_lines: int = 0
	for line: String in shown:
		if GOAL_FRAGMENT in line:
			goal_lines += 1
	assert_eq(goal_lines, 1, "%s: the goal line was shown exactly once: %s" % [label, shown])
	assert_eq(GameState.get_flag("opening.goal_given"), true, "%s: and recorded" % label)
	assert_true(await env.wait_until(func() -> bool: return env.main.get_opening().get_guide().is_showing()), "%s: the checklist is up" % label)
	assert_has(env.main.get_opening().get_guide().get_text(), "Ready: the front door")
	assert_eq(env.scene_id(), "house", "%s: still at home, ready to go" % label)


func test_production_path_meet_then_feed_then_leash() -> void:
	var env := Env.new()
	await _new_game(env, 0)
	var shown: PackedStringArray = []
	await _meet(env, shown)
	await _feed(env, shown)
	await _leash(env, shown)
	await _finish_at_the_door(env, shown, "meet, feed, leash")
	await env.free_all()


func test_production_path_leash_then_feed_then_meet() -> void:
	var env := Env.new()
	await _new_game(env, 1)
	var shown: PackedStringArray = []
	await _leash(env, shown)
	assert_true(env.main.get_opening().is_holding_puppy(), "the leash did not take the meeting: the opening still holds the puppy")
	await _feed(env, shown)
	await _meet(env, shown)
	await _finish_at_the_door(env, shown, "leash, feed, meet")
	await env.free_all()


func test_production_path_feed_play_rest_leash_then_meet() -> void:
	var env := Env.new()
	await _new_game(env, 2)
	var shown: PackedStringArray = []
	await _feed(env, shown)
	await _play(env, shown)
	await _rest(env, shown)
	await _leash(env, shown)
	await _meet(env, shown)
	await _finish_at_the_door(env, shown, "feed, play, rest, leash, meet")
	assert_eq(GameState.get_flag("day1.played_with_puppy"), true)
	assert_eq(GameState.get_flag("day1.puppy_rested"), true)
	await env.free_all()

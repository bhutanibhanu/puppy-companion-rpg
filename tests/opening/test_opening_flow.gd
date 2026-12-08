## T17 (preliminary; T23 repeats it on the integrated build): the whole opening on real keys, from the title to
## the step outside, for each temperament. Feeding applies once. Everything goes through the real MENU
## boot, the real input path, the real dialogue director, the real gate and the real router.
extends "res://tests/test_case.gd"

const Env := preload("res://tests/opening/opening_env.gd")
const ContentDB := preload("res://scripts/core/content_db.gd")
const DogController := preload("res://scripts/puppy/dog_controller.gd")

const NO_LOCKS: PackedStringArray = []
const BOWL_FRONT: Vector2i = Vector2i(10, 2)
const LEASH_FRONT: Vector2i = Vector2i(7, 8)
const ABOVE_DOOR: Vector2i = Vector2i(6, 8)


## Walks to the puppy, plays the meeting with the "call" option. Leaves the puppy released and following.
func _meet(env: Env) -> PackedStringArray:
	assert_true(await env.walk_to(Vector2i(7, 5)), "walked to the puppy")
	await env.turn_toward(Vector2i.RIGHT)
	assert_eq(env.player_cell(), Vector2i(7, 5), "walking into the held puppy did not swap")
	var lines: PackedStringArray = await env.talk(2)
	assert_eq(GameState.get_flag("day1.met_puppy"), true, "met")
	return lines


func _feed(env: Env) -> PackedStringArray:
	assert_true(await env.walk_to(BOWL_FRONT), "walked to the bowl")
	await env.turn_toward(Vector2i.UP)
	var lines: PackedStringArray = await env.talk(1)
	assert_eq(GameState.get_flag("day1.fed_puppy"), true, "fed")
	return lines


func _collect_leash(env: Env) -> PackedStringArray:
	assert_true(await env.walk_to(LEASH_FRONT), "walked to the leash")
	await env.turn_toward(Vector2i.DOWN)
	var lines: PackedStringArray = await env.talk(1)
	assert_eq(GameState.get_flag("day1.has_leash"), true, "leash collected")
	return lines


func test_the_whole_opening_on_real_keys_for_each_temperament() -> void:
	var db: ContentDB = ContentDB.load_default()
	for pick: int in 3:
		var env := Env.new()
		var log: Dictionary = await env.start_game(pick)
		assert_true(log["ok"], "pick %d: started" % pick)
		assert_eq(env.scene_id(), "house")
		var meeting: PackedStringArray = await _meet(env)
		assert_true(meeting.size() >= 2, "the meeting played")
		var dog: DogController = env.puppy()
		assert_true(await env.wait_until(func() -> bool: return not dog.is_held()), "released after the meeting")
		await _feed(env)
		await _collect_leash(env)
		assert_true(await env.walk_to(ABOVE_DOOR), "walked to the door")
		Input.action_press(&"move_down")
		var left: bool = await env.wait_until(func() -> bool:
			return env.scene_id() == "neighborhood" and not env.router.is_transitioning())
		Input.action_release(&"move_down")
		assert_true(left, "pick %d: with all three done, the held key walked out" % pick)
		assert_eq(GameState.puppy.temperament_id, db.list_temperaments()[pick]["id"], "pick %d: the temperament never changed" % pick)
		assert_false(dog.is_held(), "the puppy follows outside")
		assert_true(dog.follow.is_follower_placed(), "and is placed on the neighborhood grid")
		assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "no stuck lock")
		assert_eq(log["picks"], [3], "one temperament draw for the whole run")
		await env.free_all()


func test_feeding_applies_once() -> void:
	var env := Env.new()
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"])
	await _meet(env)
	var first: PackedStringArray = await _feed(env)
	assert_true(first.size() >= 2, "the first visit fills the bowl: %s" % [first])
	var after_first: Dictionary = GameState.puppy.to_dict()
	var second: PackedStringArray = await env.talk(1)
	assert_true(second.size() >= 1)
	assert_has(second[0], "licked clean", "the second visit takes the already-fed line")
	assert_eq(GameState.puppy.to_dict(), after_first, "no stat changed on the second visit")
	await env.free_all()


func test_the_gate_stops_a_walk_out_at_every_step_of_the_opening() -> void:
	var env := Env.new()
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"])
	var stay: Callable = func(label: String) -> void:
		assert_true(await env.walk_to(ABOVE_DOOR), "%s: walked to the door" % label)
		Input.action_press(&"move_down")
		await env.frames(20)
		assert_true(await env.finish_dialogue(), "%s: the hint closed" % label)
		await env.frames(30)
		Input.action_release(&"move_down")
		await env.wait_until(func() -> bool: return not env.player.get_mover().is_moving())
		await env.frames(10)
		assert_eq(env.scene_id(), "house", "%s: still inside" % label)
		assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "%s: no stuck lock" % label)
	await stay.call("nothing done")
	await _meet(env)
	await stay.call("met only")
	await _feed(env)
	await stay.call("met and fed, leash missing")
	await _collect_leash(env)
	await env.free_all()

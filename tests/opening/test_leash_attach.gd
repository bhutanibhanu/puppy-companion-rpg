## T22: collecting the leash clips it onto the puppy (spec 09, PD-4 Option A) through the puppy lane's
## `Leash.attach()`, called by the opening and never written by it. The goal line follows the attachment.
extends "res://tests/test_case.gd"

const Env := preload("res://tests/opening/opening_env.gd")
const Leash := preload("res://scripts/puppy/leash.gd")
const DogController := preload("res://scripts/puppy/dog_controller.gd")

const NO_LOCKS: PackedStringArray = []
## home-actions T4: the one file of this lane allowed to call Leash.detach (see test_leash_commit_detaches_only_a_leash_it_attached_itself).
const COMMIT_FILE: String = "leash_commit.gd"
const LEASH_FRONT: Vector2i = Vector2i(7, 8)


func _collect(env: Env) -> PackedStringArray:
	assert_true(await env.walk_to(LEASH_FRONT), "walked to the hook")
	await env.turn_toward(Vector2i.DOWN)
	return await env.talk(1)


func test_collecting_the_leash_attaches_it_and_a_repeat_visit_writes_nothing() -> void:
	var env := Env.new()
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"])
	assert_false(Leash.is_attached(), "not attached before")
	var lines: PackedStringArray = await _collect(env)
	assert_true(lines.size() >= 2, "the ask line and the result played: %s" % [lines])
	assert_has(lines[0], "reach for the leash", "the ask line")
	assert_has(lines[1], "clip the leash onto", "the result says it clips on")
	assert_eq(GameState.get_flag("day1.has_leash"), true, "collected")
	assert_true(Leash.is_attached(), "and attached by the commit block, before the result text (the run is over)")
	assert_eq(typeof(GameState.get_flag(Leash.FLAG)), TYPE_BOOL, "a Bool, written by the helper")
	var before: Dictionary = GameState.to_dict()
	var again: PackedStringArray = await env.talk(1)
	assert_has(again[0], "already clipped on", "the repeat visit says so")
	assert_eq(GameState.to_dict(), before, "nothing changed on the repeat")
	assert_true(Leash.is_attached())
	assert_eq(GameState.get_flag("day1.has_leash"), true, "has_leash is never cleared")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	await env.free_all()


func test_nothing_is_attached_unless_the_leash_was_really_collected() -> void:
	var env := Env.new()
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"])
	for junk: Variant in [null, "true", 1, false]:
		GameState.flags.erase("day1.has_leash")
		if junk != null:
			GameState.set_flag("day1.has_leash", junk)
		Events.dialogue_ended.emit("house.leash")
		await env.frames(2)
		assert_false(Leash.is_attached(), "%s is not a collected leash" % var_to_str(junk))
		assert_false(GameState.flags.has(Leash.FLAG), "nothing was written for %s" % var_to_str(junk))
	await env.free_all()


func test_other_dialogues_never_attach() -> void:
	var env := Env.new()
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"])
	GameState.set_flag("day1.has_leash", true)
	for id: String in ["house.food_bowl", "house.bed", "puppy.first_meeting", "opening.intro", ""]:
		Events.dialogue_ended.emit(id)
	await env.frames(3)
	assert_false(Leash.is_attached(), "only the leash dialogue's end attaches")
	await env.free_all()


func test_no_file_in_this_lane_writes_the_attached_flag_or_clears_collected() -> void:
	for file: String in DirAccess.get_files_at("res://scripts/menus"):
		if not file.ends_with(".gd"):
			continue
		for line: String in FileAccess.get_file_as_string("res://scripts/menus/" + file).split("\n"):
			var code: String = line.strip_edges()
			if code.begins_with("#"):
				continue
			assert_false("leash.attached" in code, "%s: no literal attached flag in code: %s" % [file, code])
			assert_false("Leash.FLAG" in code, "%s: does not touch the attached flag" % file)
			assert_false("has_leash\", false" in code or "has_leash', false" in code or "COLLECTED_FLAG, false)" in code and "set_flag" in code,
					"%s: never clears day1.has_leash" % file)
			if file != COMMIT_FILE:
				assert_false("Leash.detach" in code, "%s: detach is day-flow's" % file)


## home-actions T4 (adapted pin, see docs/features/home-actions/test-mapping.md): the ONE use of `Leash.detach` in this lane is LeashCommit's
## compensation of a leash it attached itself a moment earlier (all or nothing). It is exactly one call, guarded by `if attached_here`.
func test_leash_commit_detaches_only_a_leash_it_attached_itself() -> void:
	var calls: Array[String] = []
	var previous: String = ""
	for line: String in FileAccess.get_file_as_string("res://scripts/menus/" + COMMIT_FILE).split("\n"):
		var code: String = line.strip_edges()
		if code.begins_with("#"):
			continue
		if "Leash.detach" in code:
			calls.append(previous)
		if not code.is_empty():
			previous = code
	assert_eq(calls.size(), 1, "exactly one detach call in LeashCommit")
	assert_eq(calls[0], "if attached_here:", "and it is guarded by the flag that this call attached the leash")


func test_the_goal_line_follows_the_attachment_in_either_order_of_the_other_two() -> void:
	for leash_first: bool in [false, true]:
		var env := Env.new()
		var log: Dictionary = await env.start_game(1)
		assert_true(log["ok"])
		var seen: Array = []
		var recorder: Callable = func(id: String) -> void: seen.append(id)
		Events.dialogue_started.connect(recorder)
		if leash_first:
			await _collect(env)
		# meet
		assert_true(await env.walk_to(Vector2i(7, 5)))
		await env.turn_toward(Vector2i.RIGHT)
		await env.talk(2)
		# feed
		assert_true(await env.walk_to(Vector2i(10, 2)))
		await env.turn_toward(Vector2i.UP)
		await env.talk(1)
		if not leash_first:
			assert_false("opening.goal" in seen, "the goal has not played: the leash is not collected yet")
			await _collect(env)
		assert_true(await env.wait_until(func() -> bool: return "opening.goal" in seen), "the goal plays (leash_first=%s)" % leash_first)
		assert_true(Leash.is_attached(), "and the leash was attached before it")
		assert_eq(seen.count("opening.goal"), 1, "exactly once")
		assert_true(await env.finish_dialogue())
		Events.dialogue_started.disconnect(recorder)
		await env.free_all()


func test_outdoors_the_puppy_shows_its_leash_line_and_follows_as_before() -> void:
	var env := Env.new()
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"])
	assert_true(await env.walk_to(Vector2i(7, 5)))
	await env.turn_toward(Vector2i.RIGHT)
	await env.talk(2)
	assert_true(await env.walk_to(Vector2i(10, 2)))
	await env.turn_toward(Vector2i.UP)
	await env.talk(1)
	await _collect(env)
	await env.finish_dialogue(30)
	assert_true(await env.walk_to(Vector2i(6, 8)))
	Input.action_press(&"move_down")
	var left: bool = await env.wait_until(func() -> bool:
		return env.scene_id() == "neighborhood" and not env.router.is_transitioning())
	Input.action_release(&"move_down")
	assert_true(left, "out the door")
	var dog: DogController = env.puppy()
	assert_true(Leash.is_attached())
	assert_false(dog.is_held())
	assert_true(dog.follow.is_follower_placed(), "following as before")
	await env.frames(3)
	dog.refresh_leash_line()
	assert_true(dog.leash_line_enabled, "the puppy lane's line is on")
	await env.free_all()

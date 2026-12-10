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
	assert_has(second[0], "already had breakfast", "the second visit takes the already-fed line (the wording no longer claims a licked bowl, which no sprite shows)")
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


# --- T23: the final run on the integrated build ---------------------------------------------------------
# Real sprites on the creation screens, the generic E cue, Credits from the title and the pause menu, a pause
# with the puppy frozen, the leash attached on collection (collected last, and collected first), and the goal
# line exactly once and only after the attachment. Every temperament.

const Leash := preload("res://scripts/puppy/leash.gd")
const InteractCue := preload("res://scripts/core/interact_cue.gd")
const Main := preload("res://scripts/core/main.gd")


func _final_run(pick: int, leash_first: bool) -> void:
	var label: String = "pick %d, leash %s" % [pick, "first" if leash_first else "last"]
	var env := Env.new()
	var started: Array = []
	var goals: Array = []
	var attached_when_goal: Array = []
	var recorder: Callable = func(id: String) -> void:
		if id == "opening.goal":
			goals.append(id)
			attached_when_goal.append(Leash.is_attached())
	Events.dialogue_started.connect(recorder)
	assert_true(await env.boot(func(m: Main) -> void:
		m.start_mode = Main.StartMode.MENU
		m.game_started.connect(func(ok: bool) -> void: started.append(ok))), "%s: booted" % label)
	var opening: Node = env.main.get_opening()
	var picks: Array = []
	opening.picker = func(count: int) -> int:
		picks.append(count)
		return pick
	await env.frames(1)
	# Credits from the title and back (Continue is skipped, then Settings).
	await env.press(KEY_DOWN)
	await env.press(KEY_DOWN)
	await env.press(KEY_ENTER)
	assert_true(opening.get_credits_panel() != null and opening.get_credits_panel().is_open(), "%s: Credits opens from the title" % label)
	await env.press(KEY_ESCAPE)
	assert_true(opening.get_credits_panel() == null, "%s: and closes" % label)
	# New Game: the character screen (real sprite), a different clothing color, then the puppy screen (real sprite).
	await env.press(KEY_UP)  # Credits -> Settings
	await env.press(KEY_UP)  # Settings -> New Game (Continue is skipped)
	assert_eq(opening.get_title().list.get_current_id(), "new_game", "%s: the cursor is on New Game" % label)
	await env.press(KEY_ENTER)
	var character: Node = opening.get_character_screen()
	assert_true(character != null, "%s: the character screen" % label)
	assert_eq(character.preview.get_shown()["source"], "sprite", "%s: real player sprite on the character screen" % label)
	await env.press(KEY_DOWN)
	await env.press(KEY_RIGHT)  # a different top color
	await env.press(KEY_UP)
	await env.press(KEY_UP)  # to the name row
	await env.press(KEY_ENTER)
	var puppy_screen: Node = opening.get_screen()
	assert_eq(puppy_screen.preview.get_shown()["source"], "sprite", "%s: real puppy sprite on the puppy screen" % label)
	await env.press(KEY_UP)
	await env.press(KEY_ENTER)
	assert_true(await env.wait_until(func() -> bool: return env.ui.is_dialogue_open()), "%s: the intro" % label)
	assert_true(await env.finish_dialogue())
	assert_true(await env.wait_until(func() -> bool: return not started.is_empty()))
	assert_eq(started, [true])
	assert_eq(picks, [3], "%s: one temperament draw" % label)
	var dog: DogController = env.puppy()
	var cue: InteractCue = env.player.get_node("InteractCue") as InteractCue
	# The order of the three home steps.
	if leash_first:
		assert_true(await env.walk_to(LEASH_FRONT))
		await env.turn_toward(Vector2i.DOWN)
		cue.refresh()
		assert_true(cue.is_showing(), "%s: the E cue shows on the hook" % label)
		await env.talk(1)
		assert_true(Leash.is_attached(), "%s: attached on collection" % label)
		assert_eq(goals.size(), 0, "%s: no goal yet" % label)
	# The meeting (cue on the puppy), with a pause in the middle of the walk to it.
	assert_true(await env.walk_to(Vector2i(6, 5)))
	await env.press(KEY_ESCAPE)
	assert_true(opening.get_pause_menu().is_open() and env.tree().paused, "%s: paused" % label)
	assert_false(dog.can_process(), "%s: the puppy is frozen while paused" % label)
	await env.press(KEY_DOWN)  # Settings
	await env.press(KEY_DOWN)  # Credits
	await env.press(KEY_ENTER)  # Credits over the pause menu
	assert_true(opening.get_credits_panel() != null, "%s: Credits from the pause menu" % label)
	await env.press(KEY_ESCAPE)
	await env.press(KEY_UP)  # Settings
	await env.press(KEY_UP)  # Resume
	await env.press(KEY_ENTER)
	assert_false(env.tree().paused, "%s: resumed" % label)
	assert_true(dog.can_process())
	assert_true(await env.walk_to(Vector2i(7, 5)))
	await env.turn_toward(Vector2i.RIGHT)
	cue.refresh()
	assert_true(cue.is_showing(), "%s: the E cue shows on the puppy" % label)
	await env.talk(2)
	assert_eq(GameState.get_flag("day1.met_puppy"), true)
	assert_true(await env.wait_until(func() -> bool: return not dog.is_held()))
	# Feeding (cue on the bowl).
	assert_true(await env.walk_to(BOWL_FRONT))
	await env.turn_toward(Vector2i.UP)
	cue.refresh()
	assert_true(cue.is_showing(), "%s: the E cue shows on the bowl" % label)
	await env.talk(1)
	if not leash_first:
		assert_eq(goals.size(), 0, "%s: met and fed, the leash still missing: no goal" % label)
		assert_true(await env.walk_to(LEASH_FRONT))
		await env.turn_toward(Vector2i.DOWN)
		cue.refresh()
		assert_true(cue.is_showing(), "%s: the E cue shows on the hook" % label)
		await env.talk(1)
		assert_true(Leash.is_attached(), "%s: attached" % label)
	assert_true(await env.wait_until(func() -> bool: return goals.size() >= 1), "%s: the goal line plays" % label)
	assert_true(await env.finish_dialogue(30))
	await env.frames(5)
	assert_eq(goals.size(), 1, "%s: exactly once" % label)
	assert_eq(attached_when_goal, [true], "%s: after the attachment, never before" % label)
	# Out the door on the held key.
	assert_true(await env.walk_to(ABOVE_DOOR))
	Input.action_press(&"move_down")
	var left: bool = await env.wait_until(func() -> bool:
		return env.scene_id() == "neighborhood" and not env.router.is_transitioning())
	Input.action_release(&"move_down")
	assert_true(left, "%s: out the door" % label)
	assert_true(Leash.is_attached(), "%s: still attached outside" % label)
	assert_false(dog.is_held(), "%s: the puppy follows" % label)
	assert_eq(GameState.puppy.temperament_id, ContentDB.load_default().list_temperaments()[pick]["id"], "%s: the temperament" % label)
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "%s: no stuck lock" % label)
	Events.dialogue_started.disconnect(recorder)
	await env.free_all()


func test_final_run_with_the_leash_collected_last_for_every_temperament() -> void:
	for pick: int in 3:
		await _final_run(pick, false)


func test_final_run_with_the_leash_collected_first_for_every_temperament() -> void:
	for pick: int in 3:
		await _final_run(pick, true)

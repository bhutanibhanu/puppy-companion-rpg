## T19: the art lane's generic E cue (art #12, D-074) shows on every Interactable the opening depends on, without any
## cue code in this lane: the bowl, the leash hook and the first-meeting target on the held puppy.
extends "res://tests/test_case.gd"

const Env := preload("res://tests/opening/opening_env.gd")
const InteractCue := preload("res://scripts/core/interact_cue.gd")

const BOWL_FRONT: Vector2i = Vector2i(10, 2)
const LEASH_FRONT: Vector2i = Vector2i(7, 8)


func _cue(env: Env) -> InteractCue:
	return env.player.get_node("InteractCue") as InteractCue


func test_the_cue_shows_on_the_bowl_the_hook_and_the_first_meeting_target() -> void:
	var env := Env.new()
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"])
	var cue: InteractCue = _cue(env)
	assert_true(cue != null, "the player scene carries the cue")
	# The held puppy across the room: facing it from the adjacent cell.
	assert_true(await env.walk_to(Vector2i(7, 5)))
	await env.turn_toward(Vector2i.RIGHT)
	cue.refresh()
	assert_true(cue.is_showing(), "the cue shows on the first-meeting target")
	assert_eq(cue.get_text(), InteractCue.TEXT_TALK, "the puppy is talked to")
	# Meet the puppy (frees the target), then the bowl.
	await env.talk(2)
	assert_true(await env.walk_to(BOWL_FRONT))
	await env.turn_toward(Vector2i.UP)
	cue.refresh()
	assert_true(cue.is_showing(), "the cue shows on the bowl")
	assert_eq(cue.get_text(), InteractCue.TEXT_INTERACT)
	await env.talk(1)
	assert_true(await env.walk_to(LEASH_FRONT))
	await env.turn_toward(Vector2i.DOWN)
	cue.refresh()
	assert_true(cue.is_showing(), "the cue shows on the leash hook")
	assert_eq(cue.get_text(), InteractCue.TEXT_INTERACT)
	await env.free_all()


func test_the_cue_is_hidden_where_e_would_do_nothing_and_while_a_dialogue_runs() -> void:
	var env := Env.new()
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"])
	var cue: InteractCue = _cue(env)
	cue.refresh()
	assert_false(cue.is_showing(), "on the rug facing open floor")
	assert_true(await env.walk_to(Vector2i(7, 5)))
	await env.turn_toward(Vector2i.RIGHT)
	await env.press(KEY_E)
	assert_true(env.ui.is_dialogue_open())
	cue.refresh()
	assert_false(cue.is_showing(), "hidden while the dialogue is open")
	await env.finish_dialogue(30)
	await env.free_all()


func test_no_cue_code_exists_in_this_lane() -> void:
	for file: String in DirAccess.get_files_at("res://scripts/menus"):
		if file.ends_with(".gd"):
			var code: String = FileAccess.get_file_as_string("res://scripts/menus/" + file).to_lower()
			assert_false("interact_cue" in code or "[e] interact" in code, "%s builds no cue of its own (art's, owner instruction)" % file)

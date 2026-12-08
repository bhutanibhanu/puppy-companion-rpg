## audio-m1 T6: Main installs the AudioDirector (D-100) and the whole path works through the REAL boot:
## real Main, real Events, real key events. Quick start and the real MENU start, the title's home
## music, no gameplay sound before the game starts, steps once it has, and a title that comes back
## resets the session without adding a single connection.
extends "res://tests/test_case.gd"

const Env := preload("res://tests/opening/opening_env.gd")
const Main := preload("res://scripts/core/main.gd")
const AudioDirector := preload("res://scripts/audio/audio_director.gd")

const GAMEPLAY: PackedStringArray = ["interact", "good", "encounter_done", "door", "step_wood", "step_grass"]


func _ids(director: AudioDirector) -> Array[String]:
	var out: Array[String] = []
	for entry: Dictionary in director.get_play_log():
		out.append(str(entry["id"]))
	return out


func _gameplay_ids(director: AudioDirector) -> Array[String]:
	var out: Array[String] = []
	for id: String in _ids(director):
		if GAMEPLAY.has(id):
			out.append(id)
	return out


## How many of the director's own methods are connected to `sig`.
func _mine(sig: Signal, director: AudioDirector) -> int:
	var n: int = 0
	for connection: Dictionary in sig.get_connections():
		if (connection["callable"] as Callable).get_object() == director:
			n += 1
	return n


func test_quick_start_installs_one_director_that_arms_and_plays_the_house_music() -> void:
	var env := Env.new()
	assert_true(await env.boot(func(m: Main) -> void: m.start_mode = Main.StartMode.QUICK))
	var director: AudioDirector = env.main.get_audio_director()
	assert_true(director != null, "Main installed it")
	assert_eq(director.get_parent(), env.main, "as its child")
	assert_eq(env.main.get_children().filter(func(c: Node) -> bool: return c is AudioDirector).size(), 1, "exactly one")
	assert_true(await env.wait_until(func() -> bool: return director.is_armed()), "game_started armed it")
	assert_eq(director.get_current_music(), "home", "the house plays the home music")
	assert_eq(_gameplay_ids(director), [] as Array[String], "the first arrival made no sound but the music")
	await env.free_all()


func test_install_is_idempotent_and_ordered_before_the_opening() -> void:
	var env := Env.new()
	assert_true(await env.boot(func(m: Main) -> void: m.start_mode = Main.StartMode.MENU))
	var first: AudioDirector = env.main.get_audio_director()
	env.main._install_audio()
	assert_eq(env.main.get_audio_director(), first, "a second install adds nothing")
	var order: Array[String] = []
	for child: Node in env.main.get_children():
		order.append(str(child.name))
	assert_true(order.has("EncounterDirector") and order.has("AudioDirector"))
	assert_true(order.find("EncounterDirector") < order.find("AudioDirector"), "after the encounter director")
	assert_true(first.get_index() < env.main.get_opening().get_index(), "before the opening flow")
	await env.free_all()


func test_the_title_plays_the_home_music_and_stays_free_of_gameplay_sounds() -> void:
	var env := Env.new()
	assert_true(await env.boot(func(m: Main) -> void: m.start_mode = Main.StartMode.MENU))
	var director: AudioDirector = env.main.get_audio_director()
	await env.frames(2)
	assert_false(director.is_armed(), "not armed on the title")
	assert_eq(director.get_current_music(), "home", "the title has the home music")
	assert_true(director.get_music_player().playing, "and it is playing")
	await env.press(KEY_DOWN)
	assert_has(_ids(director), "menu_move", "moving the title cursor is heard")
	assert_eq(_gameplay_ids(director), [] as Array[String], "no gameplay sound on the title")
	await env.free_all()


func test_a_whole_new_game_start_makes_no_reward_sound_and_then_steps_are_heard() -> void:
	var env := Env.new()
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"], "the game started")
	var director: AudioDirector = env.main.get_audio_director()
	assert_true(director.is_armed(), "armed by game_started")
	assert_eq(_gameplay_ids(director), [] as Array[String], "creation, the new game and the intro made no gameplay sound")
	assert_eq(director.get_current_music(), "home")
	director.clear_play_log()
	var start: Vector2i = env.player_cell()
	assert_true(await env.hold(&"move_right", func() -> bool: return env.player_cell() != start), "the player stepped")
	assert_has(_ids(director), "step_wood", "a step in the house is heard")
	await env.free_all()


func test_the_title_coming_back_resets_the_session_and_adds_no_connection() -> void:
	var env := Env.new()
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"])
	var director: AudioDirector = env.main.get_audio_director()
	var scene_links: int = _mine(Events.scene_changed, director)
	var moved_links: int = _mine(Events.player_moved, director)
	var started_links: int = _mine(Signal(env.main, &"game_started"), director)
	assert_true(director.is_armed())
	var opening: Node = env.main.get_opening()
	opening.show_title()  # as a returning title does (the same call twice is fine)
	opening.show_title()
	assert_false(director.is_armed(), "the session was reset")
	assert_eq(director.get_current_music(), "home", "the home music is back")
	assert_eq(_mine(Events.scene_changed, director), scene_links, "no extra scene_changed connection")
	assert_eq(_mine(Events.player_moved, director), moved_links, "no extra player_moved connection")
	assert_eq(_mine(Signal(env.main, &"game_started"), director), started_links, "no extra game_started connection")
	assert_eq(_mine(Signal(opening, &"title_shown"), director), 1, "one title_shown connection")
	director.bind_main(env.main)
	director.bind_opening(opening)
	assert_eq(_mine(Signal(env.main, &"game_started"), director), started_links, "binding again adds none")
	assert_eq(_mine(Signal(opening, &"title_shown"), director), 1)
	await env.free_all()


func test_freeing_main_disconnects_the_director_from_the_autoloads() -> void:
	var env := Env.new()
	assert_true(await env.boot(func(m: Main) -> void: m.start_mode = Main.StartMode.QUICK))
	var director: AudioDirector = env.main.get_audio_director()
	assert_true(_mine(Events.scene_changed, director) > 0)
	var scene_links_before: int = Events.scene_changed.get_connections().size()
	await env.free_all()
	assert_false(is_instance_valid(director), "freed with Main")
	assert_true(Events.scene_changed.get_connections().size() < scene_links_before, "its connections left with it")

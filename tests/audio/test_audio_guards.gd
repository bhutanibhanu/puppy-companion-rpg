## The feedback guards (audio-m1 T5, design 3.7): initialization, loading and session resets never make
## a gameplay sound; an encounter's outcome, a decline, an end or a request for space never gets a
## reward or a failure sound and every outcome ends with the same neutral sound; the pause keeps music
## and menu sounds and drops gameplay sounds; a second New Game adds no connection.
extends "res://tests/test_case.gd"

const Env := preload("res://tests/audio/audio_env.gd")
const PuppyState := preload("res://scripts/core/puppy_state.gd")
const TUNING: String = "res://data/encounters/emma_cooper/tuning.json"


func _consequences() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(TUNING))
	assert_true(typeof(parsed) == TYPE_DICTIONARY, "tuning.json parses")
	var out: Dictionary = (parsed as Dictionary)["consequences"]
	out.erase("_note")
	return out


func test_nothing_plays_during_initialization_loading_or_a_puppy_swap() -> void:
	var saved: Dictionary = GameState.to_dict()
	var env := Env.new()
	var d := env.make(true, false)  # the real Events and GameState, NOT armed (no game_started yet)
	GameState.new_game()
	GameState.from_dict(GameState.to_dict())
	GameState.puppy = PuppyState.from_balance()
	GameState.puppy.apply({"bond": 8.0, "confidence": 4.0, "social_comfort": 3.0})  # stats set during setup
	Events.puppy_stat_changed.emit("bond", 50.0, 60.0)
	Events.player_moved.emit(Vector2i(3, 3))
	Events.interaction_requested.emit(null)
	Events.scene_changed.emit("house")
	Events.scene_changed.emit("neighborhood")
	assert_eq(env.ids(), [], "no gameplay sound before the game is armed (the door and the music are not gameplay feedback)")
	assert_eq(d.get_current_music(), "outside", "the music itself follows the scene")
	env.free_all()
	GameState.new_game()
	GameState.from_dict(saved)


func test_game_started_arms_and_a_failed_start_does_not() -> void:
	var env := Env.new()
	var d := env.make(false, false, true)
	assert_false(d.is_armed())
	env.main.game_started.emit(false)
	assert_false(d.is_armed(), "a failed start stays silent")
	env.events.interaction_requested.emit(null)
	assert_eq(env.ids(), [])
	env.main.game_started.emit(true)
	assert_true(d.is_armed())
	env.events.interaction_requested.emit(null)
	assert_eq(env.ids(), ["interact"])
	env.free_all()


func test_title_shown_resets_the_session_to_silence_and_the_home_loop() -> void:
	var env := Env.new()
	var d := env.make(false, false, true)
	env.main.game_started.emit(true)
	env.events.scene_changed.emit("neighborhood")
	d.finish_fade()
	env.events.player_moved.emit(Vector2i(1, 1))
	env.events.puppy_stat_changed.emit("bond", 50.0, 52.0)
	assert_true(env.playing_count(d.get_step_voices()) >= 1)
	d.clear_play_log()
	env.opening.title_shown.emit()
	assert_false(d.is_armed(), "disarmed")
	assert_eq(env.playing_count(d.get_step_voices()), 0, "the step voices were stopped")
	assert_eq(d.get_current_music(), "home", "back to the home loop")
	assert_eq(d.get_scene_id(), "", "the remembered scene is cleared")
	env.events.player_moved.emit(Vector2i(2, 1))
	env.events.interaction_requested.emit(null)
	env.events.puppy_stat_changed.emit("bond", 52.0, 54.0)
	assert_eq(env.ids(), [], "nothing while the title is up")
	env.free_all()


func test_a_second_new_game_adds_no_connection_and_one_sound_per_event() -> void:
	var env := Env.new()
	var d := env.make(false, false, true)
	var watch: Array[Signal] = [env.events.scene_changed, env.events.player_moved, env.events.interaction_requested,
			env.events.puppy_stat_changed, env.main.game_started, env.opening.title_shown, env.encounters.encounter_completed]
	var before: Array[int] = []
	for s: Signal in watch:
		before.append(env.connection_count(s))
	for session: int in 3:
		env.opening.title_shown.emit()
		env.main.game_started.emit(true)
		env.events.scene_changed.emit("house")
		d.clear_play_log()
		env.events.interaction_requested.emit(null)
		env.events.player_moved.emit(Vector2i(session, 0))
		assert_eq(env.ids(), ["interact", "step_wood"], "one sound per event in session %d" % session)
	var after: Array[int] = []
	for s: Signal in watch:
		after.append(env.connection_count(s))
	assert_eq(after, before, "no connection was added by a new session")
	d.bind_main(env.main)
	d.bind_opening(env.opening)
	d.bind_encounters(env.encounters)
	after.clear()
	for s: Signal in watch:
		after.append(env.connection_count(s))
	assert_eq(after, before, "binding twice adds none either")
	env.free_all()


func test_the_first_arrival_of_each_session_has_no_door() -> void:
	var env := Env.new()
	var d := env.make(false, false, true)
	for session: int in 2:
		env.opening.title_shown.emit()
		env.main.game_started.emit(true)
		d.clear_play_log()
		env.events.scene_changed.emit("house")
		assert_eq(env.ids(), [], "session %d starts in the house without a door sound" % session)
		env.events.scene_changed.emit("neighborhood")
		assert_eq(env.ids(), ["door"])
	env.free_all()


func test_every_encounter_outcome_ends_with_the_same_neutral_sound_and_no_stat_sound() -> void:
	var saved: Dictionary = GameState.to_dict()
	var table: Dictionary = _consequences()
	assert_true(table.size() >= 6, "the five outcomes and the recovered one are in the data: " + str(table.keys()))
	for outcome: String in table:
		var env := Env.new()
		var d := env.make(true, true, true)  # the real Events and GameState, armed, fakes bound
		GameState.new_game()
		env.encounter_active = true  # the encounter is live while it applies its stats
		env.encounters.active = true
		var deltas: Dictionary = table[outcome]
		GameState.puppy.apply(deltas)  # the real stat changes, forwarded to the real Events
		env.encounters.encounter_completed.emit("emma_cooper", outcome, PackedStringArray())
		env.encounter_active = false
		env.encounters.active = false
		GameState.puppy.apply(deltas)  # a late application right after completion, inside the quiet window
		assert_eq(env.ids(), ["encounter_done"], "%s: exactly one neutral end sound and nothing else (stats %s)" % [outcome, str(deltas)])
		env.free_all()
	GameState.new_game()
	GameState.from_dict(saved)


func test_good_returns_after_the_encounter_window_and_not_before() -> void:
	var env := Env.new()
	var d := env.make(false, true, true)
	env.encounters.encounter_completed.emit("emma_cooper", "CALM_OBSERVATION", PackedStringArray())
	d.clear_play_log()
	env.events.puppy_stat_changed.emit("confidence", 50.0, 52.0)
	assert_eq(env.ids(), [], "inside the 2 s window")
	env.now += 1.9
	env.events.puppy_stat_changed.emit("confidence", 50.0, 52.0)
	assert_eq(env.ids(), [])
	env.now += 0.2
	env.events.puppy_stat_changed.emit("confidence", 50.0, 52.0)
	assert_eq(env.ids(), ["good"], "after the window an ordinary reward is heard again")
	env.free_all()


func test_a_live_encounter_blocks_good_but_not_walking() -> void:
	var env := Env.new()
	var d := env.make()
	env.events.scene_changed.emit("neighborhood")
	d.clear_play_log()
	env.encounter_active = true
	env.events.puppy_stat_changed.emit("social_comfort", 50.0, 55.0)
	env.events.player_moved.emit(Vector2i(1, 1))
	assert_eq(env.ids(), ["step_grass"])
	env.free_all()


func test_a_decline_an_end_or_a_request_for_space_make_no_sound_of_their_own() -> void:
	# These produce no stat rise (DECLINED has no deltas, stepping back lowers stress) and no event the
	# director listens to; the only sound is the neutral end of the encounter.
	var env := Env.new()
	var d := env.make(false, true, true)
	env.encounter_active = true
	env.events.puppy_stat_changed.emit("stress", 30.0, 24.0)  # a request for space lowers stress
	env.events.puppy_stat_changed.emit("energy", 90.0, 86.0)
	assert_eq(env.ids(), [])
	env.encounters.encounter_completed.emit("emma_cooper", "DECLINED", PackedStringArray(["declined_politely"]))
	assert_eq(env.ids(), ["encounter_done"])
	env.free_all()


func test_a_loading_scene_silences_steps_interaction_and_good_but_the_door_still_plays() -> void:
	var env := Env.new()
	var d := env.make()
	env.events.scene_changed.emit("house")
	GameState.push_input_lock("scene_transition")
	env.events.player_moved.emit(Vector2i(1, 1))
	env.events.interaction_requested.emit(null)
	env.events.puppy_stat_changed.emit("bond", 50.0, 55.0)
	assert_eq(env.ids(), [])
	env.events.scene_changed.emit("neighborhood")
	GameState.pop_input_lock("scene_transition")
	assert_eq(env.ids(), ["door"])
	env.free_all()


func test_the_pause_drops_gameplay_sounds_and_keeps_music_and_menu_sounds() -> void:
	var env := Env.new()
	var d := env.make()
	env.events.scene_changed.emit("house")
	var music: AudioStreamPlayer = d.get_music_player()
	d.clear_play_log()
	Env.tree().paused = true
	env.events.player_moved.emit(Vector2i(1, 1))
	env.events.interaction_requested.emit(null)
	env.events.puppy_stat_changed.emit("bond", 50.0, 55.0)
	env.events.scene_changed.emit("neighborhood")
	assert_eq(env.ids(), [], "no gameplay sound while paused")
	assert_true(music.can_process(), "the music keeps running under the pause")
	assert_true(d.get_music_player().playing)
	assert_true(d.play_menu_sound("menu_move"))
	assert_eq(env.ids(), ["menu_move"], "a menu sound plays while paused")
	Env.tree().paused = false
	env.events.player_moved.emit(Vector2i(2, 1))
	assert_eq(env.ids(), ["menu_move", "step_grass"], "gameplay sounds are back after the pause")
	env.free_all()


func test_no_distress_or_failure_sound_exists_anywhere_in_the_director_or_the_catalog() -> void:
	var env := Env.new()
	var d := env.make()
	for id: String in d.catalog.list_sfx_ids():
		for word: String in ["uneasy", "fail", "error", "bad", "sad", "whine", "distress"]:
			assert_false(word in id, id)
	var source: String = FileAccess.get_file_as_string("res://scripts/audio/audio_director.gd")
	assert_false("uneasy" in source.replace("no distress", "").replace("failure or distress", ""), "the director has no distress cue")
	env.free_all()


func test_a_gameplay_sound_already_playing_is_stopped_when_the_tree_pauses_and_a_menu_sound_is_not() -> void:
	var env := Env.new()
	var d := env.make()
	env.events.scene_changed.emit("house")
	env.events.scene_changed.emit("neighborhood")  # the door
	env.events.player_moved.emit(Vector2i(1, 1))  # a step
	d.play_menu_sound("menu_confirm")
	assert_true(env.playing_count(d.get_step_voices()) >= 1, "a step is playing")
	assert_true(env.playing_count(d.get_cue_voices()) >= 2, "the door and the menu sound are playing")
	Env.tree().paused = true
	await Env.tree().process_frame
	await Env.tree().process_frame
	assert_eq(env.playing_count(d.get_step_voices()), 0, "no footstep carries on under the pause menu")
	assert_eq(env.playing_count(d.get_cue_voices()), 1, "only the menu sound is left on the cue voices")
	assert_true(d.get_music_player().playing, "the music goes on")
	Env.tree().paused = false
	env.free_all()


func test_a_reset_session_stops_a_gameplay_cue_that_was_playing_but_not_a_menu_sound() -> void:
	var env := Env.new()
	var d := env.make(false, false, true)
	env.main.game_started.emit(true)
	env.events.scene_changed.emit("house")
	env.events.scene_changed.emit("neighborhood")  # the door
	d.play_menu_sound("menu_move")
	assert_eq(env.playing_count(d.get_cue_voices()), 2)
	env.opening.title_shown.emit()
	assert_eq(env.playing_count(d.get_cue_voices()), 1, "the door cue stopped, the menu sound plays on")
	env.free_all()

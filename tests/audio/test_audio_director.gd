## AudioDirector (audio-m1 T5): music, voices, the sounds each event makes. A director on a FRESH
## Events instance with a seeded RNG, a manual clock and fakes for Main, the opening flow and the
## encounter director (tests/audio/audio_env.gd). The guards have their own file (test_audio_guards.gd).
extends "res://tests/test_case.gd"

const Env := preload("res://tests/audio/audio_env.gd")
const MenuList := preload("res://scripts/menus/menu_list.gd")


func _frames(n: int) -> void:
	for i: int in n:
		await Env.tree().process_frame


func test_it_builds_two_music_players_four_cue_voices_and_two_step_voices_on_the_right_buses() -> void:
	var env := Env.new()
	var d := env.make()
	assert_eq(str(d.name), "AudioDirector")
	assert_eq(d.process_mode, Node.PROCESS_MODE_ALWAYS, "it keeps working while the tree is paused")
	assert_eq(d.get_cue_voices().size(), 4)
	assert_eq(d.get_step_voices().size(), 2)
	for v: AudioStreamPlayer in d.get_cue_voices() + d.get_step_voices():
		assert_eq(v.bus, &"SFX")
		assert_eq(v.process_mode, Node.PROCESS_MODE_ALWAYS)
	var buses: Array[String] = []
	for child: Node in d.get_children():
		if child is AudioStreamPlayer and str(child.name).begins_with("Music"):
			buses.append(str((child as AudioStreamPlayer).bus))
	assert_eq(buses, ["Music", "Music"])
	assert_eq(d.get_current_music(), "", "nothing plays before the first scene or the title")
	env.free_all()


func test_music_follows_the_scene_with_one_track_at_a_time() -> void:
	var env := Env.new()
	var d := env.make()
	env.events.scene_changed.emit("house")
	assert_eq(d.get_current_music(), "home")
	assert_eq(d.get_playing_music(), ["home"])
	assert_false(d.is_crossfading(), "the first track starts without a fade")
	env.events.scene_changed.emit("neighborhood")
	assert_eq(d.get_current_music(), "outside")
	assert_true(d.is_crossfading(), "a change of track crossfades")
	assert_eq(d.get_playing_music().size(), 2, "both tracks run during the fade only")
	d.finish_fade()
	assert_eq(d.get_playing_music(), ["outside"])
	env.events.scene_changed.emit("house")
	d.finish_fade()
	assert_eq(d.get_current_music(), "home")
	assert_eq(d.get_playing_music(), ["home"])
	assert_eq(d.get_music_start_count(), 3)
	env.free_all()


func test_the_same_track_is_never_restarted() -> void:
	var env := Env.new()
	var d := env.make()
	env.events.scene_changed.emit("house")
	var starts: int = d.get_music_start_count()
	var player: AudioStreamPlayer = d.get_music_player()
	await _frames(3)
	env.events.scene_changed.emit("house")
	env.events.scene_changed.emit("house")
	assert_eq(d.get_music_start_count(), starts, "a repeat of the scene does not restart the loop")
	assert_true(d.get_music_player() == player)
	assert_false(d.is_crossfading())
	env.free_all()


func test_an_unknown_scene_keeps_the_current_music() -> void:
	var env := Env.new()
	var d := env.make()
	env.events.scene_changed.emit("neighborhood")
	env.events.scene_changed.emit("somewhere_new")
	assert_eq(d.get_current_music(), "outside")
	env.free_all()


func test_music_plays_on_the_music_bus_with_its_catalog_volume() -> void:
	var env := Env.new()
	var d := env.make()
	env.events.scene_changed.emit("house")
	var player: AudioStreamPlayer = d.get_music_player()
	assert_eq(player.bus, &"Music")
	assert_true(player.playing)
	assert_eq(player.volume_db, float(d.catalog.get_music("home")["volume_db"]))
	assert_true(player.stream is AudioStreamOggVorbis)
	env.free_all()


func test_a_step_plays_the_scenes_surface_on_a_step_voice() -> void:
	var env := Env.new()
	var d := env.make()
	env.events.scene_changed.emit("house")
	env.events.player_moved.emit(Vector2i(1, 1))
	env.events.scene_changed.emit("neighborhood")
	env.events.player_moved.emit(Vector2i(2, 1))
	var log: Array[Dictionary] = d.get_play_log()
	var step_ids: Array[String] = []
	for entry: Dictionary in log:
		if entry["voice"] == "step":
			step_ids.append(entry["id"])
			assert_eq(entry["bus"], "SFX")
	assert_eq(step_ids, ["step_wood", "step_grass"])
	env.free_all()


func test_a_burst_of_steps_never_exceeds_the_step_pool_and_never_uses_a_cue_voice() -> void:
	var env := Env.new()
	var d := env.make()
	env.events.scene_changed.emit("neighborhood")
	for i: int in 12:
		env.events.player_moved.emit(Vector2i(i, 0))
	assert_true(env.playing_count(d.get_step_voices()) <= 2)
	assert_eq(env.playing_count(d.get_step_voices()), 2)
	assert_eq(env.playing_count(d.get_cue_voices()), 0, "steps never take a cue voice")
	env.free_all()


func test_a_cue_still_plays_while_both_step_voices_are_busy_and_leaves_them_alone() -> void:
	var env := Env.new()
	var d := env.make()
	env.events.scene_changed.emit("neighborhood")
	env.events.player_moved.emit(Vector2i(1, 0))
	env.events.player_moved.emit(Vector2i(2, 0))
	assert_eq(env.playing_count(d.get_step_voices()), 2)
	var streams: Array[AudioStream] = [d.get_step_voices()[0].stream, d.get_step_voices()[1].stream]
	env.events.interaction_requested.emit(null)
	assert_eq(env.ids().back(), "interact")
	assert_eq(env.playing_count(d.get_cue_voices()), 1)
	assert_true(d.get_step_voices()[0].stream == streams[0] and d.get_step_voices()[1].stream == streams[1], "the cue did not retake a step voice")
	env.free_all()


func test_the_cue_pool_is_bounded() -> void:
	var env := Env.new()
	var d := env.make()
	for i: int in 10:
		d.play_menu_sound("menu_confirm")
	assert_eq(env.playing_count(d.get_cue_voices()), 4)
	assert_eq(env.playing_count(d.get_step_voices()), 0)
	env.free_all()


func test_the_door_sounds_only_for_a_real_change_of_scene() -> void:
	var env := Env.new()
	var d := env.make()
	env.events.scene_changed.emit("house")
	assert_false("door" in env.ids(), "the first arrival of a session has no door")
	env.events.scene_changed.emit("neighborhood")
	assert_eq(env.ids(), ["door"])
	env.events.scene_changed.emit("neighborhood")
	assert_eq(env.ids(), ["door"], "the same scene again is not a door")
	env.events.scene_changed.emit("house")
	assert_eq(env.ids(), ["door", "door"])
	env.free_all()


func test_interact_plays_a_click() -> void:
	var env := Env.new()
	env.make()
	env.events.interaction_requested.emit(null)
	assert_eq(env.ids(), ["interact"])
	env.free_all()


func test_a_rise_of_a_reward_stat_plays_good_and_nothing_else_does() -> void:
	var env := Env.new()
	env.make()
	env.events.puppy_stat_changed.emit("bond", 50.0, 54.0)
	assert_eq(env.ids(), ["good"])
	env.now += 1.0
	for args: Array in [["bond", 54.0, 50.0], ["stress", 10.0, 40.0], ["stress", 40.0, 10.0], ["energy", 100.0, 80.0], ["confidence", 50.0, 50.0]]:
		env.events.puppy_stat_changed.emit(args[0], args[1], args[2])
	assert_eq(env.ids(), ["good"], "falls, stress and energy make no sound")
	env.events.puppy_stat_changed.emit("confidence", 50.0, 52.0)
	assert_eq(env.ids(), ["good", "good"])
	env.free_all()


func test_good_has_a_cooldown_of_the_catalog_length() -> void:
	var env := Env.new()
	env.make()
	env.events.puppy_stat_changed.emit("bond", 50.0, 52.0)
	env.now += 0.31
	env.events.puppy_stat_changed.emit("confidence", 50.0, 52.0)
	assert_eq(env.ids(), ["good"], "inside the cooldown")
	env.now += 0.31
	env.events.puppy_stat_changed.emit("social_comfort", 50.0, 52.0)
	assert_eq(env.ids(), ["good", "good"], "after 0.6 s")
	env.free_all()


func test_each_sound_is_played_at_its_catalog_volume_and_the_step_pitch_is_jittered() -> void:
	var env := Env.new()
	var d := env.make()
	env.events.scene_changed.emit("house")
	for i: int in 8:
		env.events.player_moved.emit(Vector2i(i, 0))
	var pitches: Dictionary = {}
	for entry: Dictionary in d.get_play_log():
		assert_eq(entry["volume_db"], float(d.catalog.get_sfx(entry["id"])["volume_db"]))
		assert_true(entry["pitch"] >= 0.96 and entry["pitch"] <= 1.04, str(entry["pitch"]))
		pitches[entry["pitch"]] = true
	assert_true(pitches.size() > 1, "the pitch varies")
	env.free_all()


func test_the_play_log_is_bounded() -> void:
	var env := Env.new()
	var d := env.make()
	for i: int in 100:
		d.play_menu_sound("menu_move")
	assert_eq(d.get_play_log().size(), d.LOG_SIZE)
	d.clear_play_log()
	assert_eq(d.get_play_log().size(), 0)
	env.free_all()


func test_menu_sounds_come_from_menu_lists_that_enter_the_tree() -> void:
	var env := Env.new()
	var d := env.make()
	var list := MenuList.new()
	Env.tree().root.add_child(list)
	var items: Array[Dictionary] = [{"id": "a", "label": "A", "enabled": true}, {"id": "b", "label": "B", "enabled": true}]
	list.set_items(items)
	list.chosen.emit("a")
	list.cancelled.emit()
	assert_eq(env.ids(), ["menu_confirm", "menu_back"])
	list.get_parent().remove_child(list)
	list.free()
	env.free_all()


func test_a_menu_list_is_connected_once_even_if_it_moves_in_the_tree() -> void:
	var env := Env.new()
	var d := env.make()
	var list := MenuList.new()
	Env.tree().root.add_child(list)
	Env.tree().root.remove_child(list)
	Env.tree().root.add_child(list)
	assert_eq(env.connection_count(list.chosen), 1)
	assert_eq(env.connection_count(list.cancelled), 1)
	list.chosen.emit("a")
	assert_eq(env.ids(), ["menu_confirm"], "one sound, not two")
	list.get_parent().remove_child(list)
	list.free()
	env.free_all()


func test_play_menu_sound_refuses_a_gameplay_or_unknown_id() -> void:
	var env := Env.new()
	var d := env.make()
	assert_false(d.play_menu_sound("interact"))
	assert_false(d.play_menu_sound("nope"))
	assert_true(d.play_menu_sound("menu_move"))
	assert_eq(env.ids(), ["menu_move"])
	env.free_all()


func test_it_holds_no_input_lock_and_changes_none() -> void:
	var env := Env.new()
	var d := env.make()
	var before: PackedStringArray = GameState.get_input_lock_reasons()
	env.events.scene_changed.emit("house")
	env.events.player_moved.emit(Vector2i.ZERO)
	env.events.interaction_requested.emit(null)
	env.events.puppy_stat_changed.emit("bond", 1.0, 2.0)
	d.play_menu_sound("menu_move")
	assert_eq(GameState.get_input_lock_reasons(), before)
	env.free_all()


func test_leaving_the_tree_undoes_every_connection() -> void:
	var env := Env.new()
	var d := env.make(false, true, true)
	assert_true(env.connection_count(env.events.scene_changed) >= 1)
	assert_eq(env.connection_count(env.main.game_started), 1)
	assert_eq(env.connection_count(env.opening.title_shown), 1)
	assert_eq(env.connection_count(env.encounters.encounter_completed), 1)
	var node_added: int = env.connection_count(Env.tree().node_added)
	Env.tree().root.remove_child(d)
	assert_eq(env.connection_count(env.events.scene_changed), 0)
	assert_eq(env.connection_count(env.events.player_moved), 0)
	assert_eq(env.connection_count(env.events.interaction_requested), 0)
	assert_eq(env.connection_count(env.events.puppy_stat_changed), 0)
	assert_eq(env.connection_count(env.main.game_started), 0)
	assert_eq(env.connection_count(env.opening.title_shown), 0)
	assert_eq(env.connection_count(env.encounters.encounter_completed), 0)
	assert_eq(env.connection_count(Env.tree().node_added), node_added - 1)
	d.free()
	env.director = null
	env.free_all()


func test_it_is_silent_on_the_console_on_desktop() -> void:
	var env := Env.new()
	var d := env.make()
	assert_false(d.verbose, "the log line is for the Web check only")
	env.free_all()


func test_leaving_the_tree_stops_every_player_and_lets_go_of_the_streams() -> void:
	var env := Env.new()
	var d := env.make()
	env.events.scene_changed.emit("house")
	assert_true(d.get_music_player().playing, "the home music plays")
	var players: Array[AudioStreamPlayer] = [d.get_music_player()]
	players.append_array(d.get_cue_voices())
	players.append_array(d.get_step_voices())
	Env.tree().root.remove_child(d)
	for player: AudioStreamPlayer in players:
		assert_false(player.playing, "%s stopped" % player.name)
		assert_true(player.stream == null, "%s let go of its stream" % player.name)
	Env.tree().root.add_child(d)  # free_all removes it again
	env.free_all()

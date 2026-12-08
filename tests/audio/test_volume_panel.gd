## audio-m1 T9: the Settings screen (VolumePanel) and the persisted levels. The panel runs against a real
## AudioDirector on a private settings file (tests/audio/audio_env.gd), with real key events, each press with
## its key-up. The buses are read back from the AudioServer.
extends "res://tests/test_case.gd"

const Env := preload("res://tests/audio/audio_env.gd")
const VolumePanel := preload("res://scripts/audio/volume_panel.gd")
const AudioLevels := preload("res://scripts/audio/audio_levels.gd")


func _frames(n: int) -> void:
	for i: int in n:
		await Env.tree().process_frame


func _key(keycode: Key, pressed: bool = true, echo: bool = false) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	event.pressed = pressed
	event.echo = echo
	return event


## One key press with its release (the panel acts on the press).
func _press(keycode: Key) -> void:
	await _frames(1)
	Env.tree().root.push_input(_key(keycode))
	await _frames(1)
	Env.tree().root.push_input(_key(keycode, false))
	await _frames(1)


func _bus_db(bus: String) -> float:
	return AudioServer.get_bus_volume_db(AudioServer.get_bus_index(bus))


func _bus_muted(bus: String) -> bool:
	return AudioServer.is_bus_mute(AudioServer.get_bus_index(bus))


func _ids(env: Env) -> Array[String]:
	return env.ids()


## A director and an open panel over it. Returns {"env", "director", "panel"}.
func _open_panel() -> Dictionary:
	var env := Env.new()
	var director := env.make()
	var panel := VolumePanel.new()
	panel.audio = director
	Env.tree().root.add_child(panel)
	assert_true(panel.open())
	await _frames(1)
	return {"env": env, "director": director, "panel": panel}


func _close_all(parts: Dictionary) -> void:
	var panel: Node = parts["panel"]
	if is_instance_valid(panel):
		Env.tree().root.remove_child(panel)
		panel.free()
	parts["env"].free_all()
	AudioLevels.new().apply_all()  # the buses back to the defaults for whoever runs next


func test_it_opens_on_music_and_draws_the_two_sliders_and_back() -> void:
	var parts: Dictionary = await _open_panel()
	var panel: Node = parts["panel"]
	var rows: PackedStringArray = panel.get_row_texts()
	assert_eq(rows.size(), 3)
	assert_true(rows[0].begins_with("> Music"), "the cursor is on Music")
	assert_has(rows[0], "[#######---]", "the default level 7 as a bar")
	assert_has(rows[0], " 7", "and as a number")
	assert_true(rows[1].begins_with("  Sound effects"))
	assert_has(rows[1], "[#######---]")
	assert_eq(rows[2], "  Back")
	assert_eq(panel.get_row(), VolumePanel.ROW_MUSIC)
	assert_has(GameState.get_input_lock_reasons(), "settings", "it holds its lock")
	_close_all(parts)
	assert_false(GameState.get_input_lock_reasons().has("settings"), "released on free")


func test_left_and_right_change_the_music_bus_and_save_the_level() -> void:
	var parts: Dictionary = await _open_panel()
	var director: Node = parts["director"]
	await _press(KEY_LEFT)
	assert_eq(director.get_level("music"), 6)
	assert_true(is_equal_approx(_bus_db("Music"), AudioLevels.db_for(6)), "the Music bus follows")
	assert_true(is_equal_approx(_bus_db("SFX"), AudioLevels.db_for(7)), "the SFX bus is untouched")
	assert_has(parts["panel"].get_row_texts()[0], "[######----]")
	await _press(KEY_RIGHT)
	await _press(KEY_RIGHT)
	assert_eq(director.get_level("music"), 8)
	var saved := AudioLevels.new()
	assert_true(saved.load_from(director.settings_path), "the file was written")
	assert_eq(saved.get_level("music"), 8, "and holds the level")
	assert_eq(saved.get_level("sfx"), 7)
	_close_all(parts)


func test_the_sound_effects_row_changes_the_sfx_bus_and_is_heard() -> void:
	var parts: Dictionary = await _open_panel()
	var director: Node = parts["director"]
	var env: Env = parts["env"]
	await _press(KEY_DOWN)
	assert_eq(parts["panel"].get_row(), VolumePanel.ROW_SFX)
	env.director.clear_play_log()
	await _press(KEY_LEFT)
	assert_eq(director.get_level("sfx"), 6)
	assert_true(is_equal_approx(_bus_db("SFX"), AudioLevels.db_for(6)))
	assert_true(is_equal_approx(_bus_db("Music"), AudioLevels.db_for(7)))
	assert_eq(_ids(env), ["menu_move"] as Array[String], "the slider step plays menu_move so it can be heard")
	_close_all(parts)


func test_the_music_row_makes_no_sound_of_its_own() -> void:
	var parts: Dictionary = await _open_panel()
	var env: Env = parts["env"]
	env.director.clear_play_log()
	await _press(KEY_LEFT)
	assert_eq(_ids(env), [] as Array[String], "the music is its own feedback")
	_close_all(parts)


func test_levels_stop_at_0_and_10_and_zero_mutes_the_bus() -> void:
	var parts: Dictionary = await _open_panel()
	var director: Node = parts["director"]
	for i: int in 12:
		await _press(KEY_RIGHT)
	assert_eq(director.get_level("music"), 10)
	assert_eq(_bus_db("Music"), 0.0, "level 10 is 0 dB")
	assert_false(_bus_muted("Music"))
	for i: int in 12:
		await _press(KEY_LEFT)
	assert_eq(director.get_level("music"), 0)
	assert_true(_bus_muted("Music"), "0 is off")
	assert_has(parts["panel"].get_row_texts()[0], "[----------]")
	await _press(KEY_RIGHT)
	assert_eq(director.get_level("music"), 1)
	assert_false(_bus_muted("Music"), "one step up is audible again")
	_close_all(parts)


func test_up_and_down_wrap_over_the_three_rows_with_a_move_sound() -> void:
	var parts: Dictionary = await _open_panel()
	var panel: Node = parts["panel"]
	var env: Env = parts["env"]
	env.director.clear_play_log()
	await _press(KEY_UP)
	assert_eq(panel.get_row(), VolumePanel.ROW_BACK, "up from Music wraps to Back")
	await _press(KEY_DOWN)
	assert_eq(panel.get_row(), VolumePanel.ROW_MUSIC)
	assert_eq(_ids(env), ["menu_move", "menu_move"] as Array[String])
	_close_all(parts)


func test_left_and_right_on_back_change_nothing() -> void:
	var parts: Dictionary = await _open_panel()
	var director: Node = parts["director"]
	await _press(KEY_UP)  # Back
	await _press(KEY_LEFT)
	await _press(KEY_RIGHT)
	assert_eq(director.get_level("music"), 7)
	assert_eq(director.get_level("sfx"), 7)
	assert_false(FileAccess.file_exists(director.settings_path), "no change, no file")
	_close_all(parts)


func test_esc_closes_with_a_back_sound_and_releases_only_its_lock() -> void:
	var parts: Dictionary = await _open_panel()
	var panel: Node = parts["panel"]
	var env: Env = parts["env"]
	GameState.push_input_lock("pause")  # the pause menu's lock, held underneath
	var closed: Array[int] = []
	panel.closed.connect(func() -> void: closed.append(1))
	env.director.clear_play_log()
	await _press(KEY_ESCAPE)
	assert_false(panel.is_open())
	assert_eq(closed.size(), 1, "closed once")
	assert_has(_ids(env), "menu_back")
	assert_false(GameState.get_input_lock_reasons().has("settings"), "its lock is gone")
	assert_has(GameState.get_input_lock_reasons(), "pause", "the lock under it is untouched")
	GameState.pop_input_lock("pause")
	_close_all(parts)


func test_enter_closes_only_on_back() -> void:
	var parts: Dictionary = await _open_panel()
	var panel: Node = parts["panel"]
	await _press(KEY_ENTER)  # on Music
	assert_true(panel.is_open(), "Enter on a slider does not close")
	await _press(KEY_DOWN)
	await _press(KEY_ENTER)  # on Sound effects
	assert_true(panel.is_open())
	await _press(KEY_DOWN)
	await _press(KEY_ENTER)  # on Back
	assert_false(panel.is_open(), "Enter on Back closes")
	_close_all(parts)


func test_a_held_key_does_nothing_and_a_closed_panel_ignores_keys() -> void:
	var parts: Dictionary = await _open_panel()
	var director: Node = parts["director"]
	await _frames(1)
	Env.tree().root.push_input(_key(KEY_LEFT, true, true))  # an echo
	await _frames(1)
	assert_eq(director.get_level("music"), 7, "echoes are ignored")
	parts["panel"].close()
	await _press(KEY_LEFT)
	assert_eq(director.get_level("music"), 7, "a closed panel reads no keys")
	assert_true(parts["panel"].open(), "and it can be opened again")
	_close_all(parts)


func test_opening_twice_does_nothing_and_freeing_while_open_releases_the_lock() -> void:
	var parts: Dictionary = await _open_panel()
	var panel: Node = parts["panel"]
	assert_false(panel.open(), "already open")
	assert_eq(GameState.get_input_lock_reasons().count("settings"), 1, "one lock")
	_close_all(parts)
	assert_false(GameState.get_input_lock_reasons().has("settings"))


func test_a_panel_without_audio_opens_and_closes_without_a_crash() -> void:
	var panel := VolumePanel.new()
	Env.tree().root.add_child(panel)
	assert_true(panel.open())
	await _press(KEY_LEFT)
	await _press(KEY_ESCAPE)
	assert_false(panel.is_open())
	Env.tree().root.remove_child(panel)
	panel.free()


# --- the saved levels ---------------------------------------------------------------------------------

func test_saved_levels_are_loaded_and_applied_when_the_director_starts() -> void:
	var env := Env.new()
	var seed := AudioLevels.new()
	seed.set_level("music", 3)
	seed.set_level("sfx", 9)
	assert_true(seed.save_to(env.settings_path))
	var director := env.make()
	assert_eq(director.get_level("music"), 3)
	assert_eq(director.get_level("sfx"), 9)
	assert_true(is_equal_approx(_bus_db("Music"), AudioLevels.db_for(3)), "applied to the Music bus")
	assert_true(is_equal_approx(_bus_db("SFX"), AudioLevels.db_for(9)), "applied to the SFX bus")
	env.free_all()
	AudioLevels.new().apply_all()


func test_starting_never_writes_the_settings_file() -> void:
	var env := Env.new()
	env.make()
	assert_false(FileAccess.file_exists(env.settings_path), "a first run reads defaults and writes nothing")
	env.free_all()


func test_a_corrupt_settings_file_gives_the_defaults_and_the_game_goes_on() -> void:
	var env := Env.new()
	var f := FileAccess.open(env.settings_path, FileAccess.WRITE)
	f.store_string("[audio]\nmusic_level = \"loud\"\nsfx_level = 99\n")
	f.close()
	var director := env.make()
	assert_eq(director.get_level("music"), AudioLevels.DEFAULT_LEVEL, "a bad value keeps the default")
	assert_eq(director.get_level("sfx"), AudioLevels.DEFAULT_LEVEL)
	assert_eq(director.levels.get_errors().size(), 2, "each bad value is reported alone")
	env.free_all()
	AudioLevels.new().apply_all()


func test_an_unknown_channel_changes_nothing() -> void:
	var env := Env.new()
	var director := env.make()
	assert_eq(director.set_level("master", 3), -1)
	assert_eq(director.get_level("master"), -1)
	assert_false(FileAccess.file_exists(env.settings_path))
	env.free_all()


func test_the_bus_report_line_reads_the_audioserver_back() -> void:
	var env := Env.new()
	var director := env.make()
	director.set_level("sfx", 4)
	var line: String = director.bus_report("sfx")
	assert_has(line, "level sfx=4")
	assert_has(line, "bus SFX %.2f dB" % AudioLevels.db_for(4))
	assert_has(line, "mute=false")
	assert_has(director.bus_report("nope"), "no bus")
	director.set_level("sfx", 0)
	assert_has(director.bus_report("sfx"), "mute=true", "level 0 reads back as muted")
	env.free_all()
	AudioLevels.new().apply_all()

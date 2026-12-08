## audio-m1 T9: Settings through the real menus. A MENU boot with a private settings file, real key events (each
## press with its release): the title's Settings, the Esc pause menu's Settings over the paused tree, the keyboard
## handed back, the locks, and the saved levels. The buses are read back from the AudioServer.
extends "res://tests/test_case.gd"

const Env := preload("res://tests/opening/opening_env.gd")
const Main := preload("res://scripts/core/main.gd")
const AudioLevels := preload("res://scripts/audio/audio_levels.gd")

var _path: String = ""


func _fresh_path() -> String:
	_path = "user://audio_flow_%d.cfg" % Time.get_ticks_usec()
	return _path


func _cleanup() -> void:
	if _path != "" and FileAccess.file_exists(_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_path))
	_path = ""
	AudioLevels.new().apply_all()


func _bus_db(bus: String) -> float:
	return AudioServer.get_bus_volume_db(AudioServer.get_bus_index(bus))


func _boot_title(env: Env) -> bool:
	var path: String = _fresh_path()
	return await env.boot(func(m: Main) -> void:
		m.start_mode = Main.StartMode.MENU
		m.audio_settings_path = path)


func test_the_title_settings_opens_the_sliders_changes_the_bus_and_gives_the_keyboard_back() -> void:
	var env := Env.new()
	assert_true(await _boot_title(env))
	var opening: Node = env.main.get_opening()
	var director: Node = env.main.get_audio_director()
	var title: Node = opening.get_title()
	await env.frames(1)
	await env.press(KEY_DOWN)  # past the greyed Continue
	assert_eq(title.list.get_current_id(), "settings")
	await env.press(KEY_ENTER)
	var panel: Node = opening.get_settings_panel()
	assert_true(panel != null and panel.is_open(), "the Settings screen opened")
	assert_has(GameState.get_input_lock_reasons(), "settings")
	var panel_layer: CanvasLayer = panel.get_node("SettingsLayer") as CanvasLayer
	var title_layer: CanvasLayer = title.get_parent().get_parent() as CanvasLayer
	assert_true(panel_layer.layer > title_layer.layer, "drawn above the title's opaque backdrop (a capture showed it hidden at the same layer)")
	assert_true(panel_layer.layer < 20, "and below the Credits panel (layer 20)")
	assert_false(title.list.active, "the title stopped reading keys")
	await env.press(KEY_LEFT)
	assert_eq(director.get_level("music"), 6, "Left lowered Music")
	assert_true(is_equal_approx(_bus_db("Music"), AudioLevels.db_for(6)), "the Music bus followed")
	await env.press(KEY_DOWN)
	await env.press(KEY_RIGHT)
	assert_eq(director.get_level("sfx"), 8)
	assert_true(is_equal_approx(_bus_db("SFX"), AudioLevels.db_for(8)), "the SFX bus followed")
	assert_eq(title.list.get_current_id(), "settings", "the title's cursor did not move")
	assert_false(opening.open_settings("title"), "asking again while it is open does nothing")
	assert_false(opening.open_credits("title"), "and Credits cannot open over it")
	await env.press(KEY_ESCAPE)
	assert_true(opening.get_settings_panel() == null, "Esc closed and freed it")
	assert_false(GameState.get_input_lock_reasons().has("settings"), "its lock is released")
	assert_true(title.list.active, "the title has its keys back")
	assert_eq(title.list.get_current_id(), "settings", "with the cursor where it was")
	var saved := AudioLevels.new()
	assert_true(saved.load_from(_path))
	assert_eq([saved.get_level("music"), saved.get_level("sfx")], [6, 8], "both levels were saved")
	await env.free_all()
	_cleanup()


func test_the_levels_come_back_after_a_restart() -> void:
	var env := Env.new()
	assert_true(await _boot_title(env))
	await env.frames(1)
	await env.press(KEY_DOWN)
	await env.press(KEY_ENTER)
	await env.press(KEY_LEFT)
	await env.press(KEY_LEFT)  # Music 5
	await env.press(KEY_ESCAPE)
	var path: String = _path
	await env.free_all()
	AudioLevels.new().apply_all()  # the buses back to the defaults, as a fresh process starts
	var env2 := Env.new()
	assert_true(await env2.boot(func(m: Main) -> void:
		m.start_mode = Main.StartMode.MENU
		m.audio_settings_path = path))
	assert_eq(env2.main.get_audio_director().get_level("music"), 5, "the second start read the saved level")
	assert_true(is_equal_approx(_bus_db("Music"), AudioLevels.db_for(5)), "and applied it to the bus")
	await env2.free_all()
	_cleanup()


func test_the_pause_menu_settings_works_over_the_paused_tree_and_returns_to_the_menu() -> void:
	var path: String = _fresh_path()
	var env := Env.new()
	var log: Dictionary = await env.start_game(0, func(m: Main) -> void: m.audio_settings_path = path)
	assert_true(log["ok"])
	var opening: Node = env.main.get_opening()
	var pause: Node = opening.get_pause_menu()
	var director: Node = env.main.get_audio_director()
	await env.press(KEY_ESCAPE)
	assert_true(pause.is_open() and env.tree().paused)
	await env.press(KEY_DOWN)
	assert_eq(pause.get_list().get_current_id(), "settings")
	await env.press(KEY_ENTER)
	var panel: Node = opening.get_settings_panel()
	assert_true(panel != null and panel.is_open(), "the panel opened over the pause menu")
	assert_true(panel.can_process(), "and it runs while the tree is paused")
	assert_true(env.tree().paused, "the tree stays paused")
	assert_has(GameState.get_input_lock_reasons(), "settings")
	assert_has(GameState.get_input_lock_reasons(), "pause")
	assert_true(director.get_music_player().playing, "the music plays on, so a Music change is heard while paused")
	await env.press(KEY_RIGHT)
	assert_eq(director.get_level("music"), 8)
	assert_true(is_equal_approx(_bus_db("Music"), AudioLevels.db_for(8)))
	await env.press(KEY_ESCAPE)  # closes the panel only
	assert_true(opening.get_settings_panel() == null)
	assert_true(pause.is_open(), "the pause menu did not also close")
	assert_true(env.tree().paused, "still paused")
	assert_false(GameState.get_input_lock_reasons().has("settings"), "only its own lock was released")
	assert_has(GameState.get_input_lock_reasons(), "pause")
	assert_eq(pause.get_list().get_current_id(), "settings", "the menu cursor is where it was")
	await env.press(KEY_UP)
	await env.press(KEY_ENTER)  # Resume still works
	assert_false(pause.is_open())
	assert_false(env.tree().paused)
	assert_eq(GameState.get_input_lock_reasons(), PackedStringArray([]) as PackedStringArray)
	await env.free_all()
	_cleanup()


func test_gameplay_steps_stay_silent_while_the_settings_panel_is_open_over_the_pause_menu() -> void:
	var path: String = _fresh_path()
	var env := Env.new()
	var log: Dictionary = await env.start_game(0, func(m: Main) -> void: m.audio_settings_path = path)
	assert_true(log["ok"])
	var director: Node = env.main.get_audio_director()
	await env.press(KEY_ESCAPE)
	await env.press(KEY_DOWN)
	await env.press(KEY_ENTER)  # Settings
	director.clear_play_log()
	await env.press(KEY_DOWN)  # the SFX row
	await env.press(KEY_LEFT)
	var ids: Array[String] = []
	for entry: Dictionary in director.get_play_log():
		ids.append(str(entry["id"]))
	assert_true(ids.size() > 0 and ids.all(func(id: String) -> bool: return id == "menu_move"), "only menu sounds: %s" % str(ids))
	await env.press(KEY_ESCAPE)
	await env.press(KEY_ESCAPE)
	await env.free_all()
	_cleanup()


func test_freeing_the_flow_while_settings_is_open_releases_its_lock() -> void:
	var env := Env.new()
	assert_true(await _boot_title(env))
	var opening: Node = env.main.get_opening()
	assert_true(opening.open_settings("title"))
	assert_has(GameState.get_input_lock_reasons(), "settings")
	env.main.queue_free()
	await env.frames(3)
	assert_false(GameState.get_input_lock_reasons().has("settings"), "freed with the flow, the lock went with it")
	await env.free_all()
	_cleanup()

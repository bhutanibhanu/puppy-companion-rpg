## AudioLevels (audio-m1 T3): level to dB, applying to the real buses, and the settings file.
extends "res://tests/test_case.gd"

const AudioLevels := preload("res://scripts/audio/audio_levels.gd")

var _paths: Array[String] = []

func _temp_path(tag: String) -> String:
	var path: String = "user://audio_levels_test_%s_%d.cfg" % [tag, Time.get_ticks_usec()]
	_paths.append(path)
	return path

func _cleanup() -> void:
	for path: String in _paths:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	_paths.clear()

func _restore_buses(music_db: float, sfx_db: float, music_mute: bool, sfx_mute: bool) -> void:
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Music"), music_db)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("SFX"), sfx_db)
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Music"), music_mute)
	AudioServer.set_bus_mute(AudioServer.get_bus_index("SFX"), sfx_mute)

func test_db_for_the_designed_levels() -> void:
	assert_eq(AudioLevels.db_for(0), AudioLevels.MUTE_DB)
	assert_true(absf(AudioLevels.db_for(10)) < 0.0001, "level 10 is 0 dB")
	assert_true(absf(AudioLevels.db_for(7) - (-6.2)) < 0.05, "level 7 is about -6.2 dB: %f" % AudioLevels.db_for(7))
	assert_true(absf(AudioLevels.db_for(1) - (-40.0)) < 0.001, "level 1 is -40 dB: %f" % AudioLevels.db_for(1))

func test_db_for_is_monotonic_and_clamps() -> void:
	var last: float = AudioLevels.db_for(0)
	for level: int in range(1, 11):
		var db: float = AudioLevels.db_for(level)
		assert_true(db > last, "level %d is louder than %d" % [level, level - 1])
		last = db
	assert_eq(AudioLevels.db_for(-5), AudioLevels.db_for(0))
	assert_eq(AudioLevels.db_for(99), AudioLevels.db_for(10))

func test_defaults_and_unknown_channels() -> void:
	var levels := AudioLevels.new()
	assert_eq(levels.get_level("music"), AudioLevels.DEFAULT_LEVEL)
	assert_eq(levels.get_level("sfx"), AudioLevels.DEFAULT_LEVEL)
	assert_false(levels.set_level("master", 3))
	assert_eq(levels.step("master", 1), -1)
	assert_eq(AudioLevels.bus_for("master"), "")
	assert_false(levels.apply_channel("master"))

func test_step_and_set_clamp_to_the_range() -> void:
	var levels := AudioLevels.new()
	assert_true(levels.set_level("music", 99))
	assert_eq(levels.get_level("music"), 10)
	assert_eq(levels.step("music", 1), 10)
	assert_true(levels.set_level("sfx", -4))
	assert_eq(levels.get_level("sfx"), 0)
	assert_eq(levels.step("sfx", -1), 0)
	assert_eq(levels.step("sfx", 1), 1)
	assert_eq(levels.get_level("music"), 10, "the other channel is untouched")

func test_apply_moves_only_the_named_bus() -> void:
	var music: int = AudioServer.get_bus_index("Music")
	var sfx: int = AudioServer.get_bus_index("SFX")
	var master: int = 0
	var saved_music: float = AudioServer.get_bus_volume_db(music)
	var saved_sfx: float = AudioServer.get_bus_volume_db(sfx)
	var saved_master: float = AudioServer.get_bus_volume_db(master)
	var saved_mm: bool = AudioServer.is_bus_mute(music)
	var saved_sm: bool = AudioServer.is_bus_mute(sfx)
	AudioServer.set_bus_volume_db(music, 0.0)
	AudioServer.set_bus_volume_db(sfx, 0.0)
	assert_true(AudioLevels.apply("Music", 4))
	assert_true(absf(AudioServer.get_bus_volume_db(music) - AudioLevels.db_for(4)) < 0.0001)
	assert_false(AudioServer.is_bus_mute(music))
	assert_eq(AudioServer.get_bus_volume_db(sfx), 0.0, "SFX untouched")
	assert_eq(AudioServer.get_bus_volume_db(master), saved_master, "Master untouched")
	assert_true(AudioLevels.apply("Music", 0))
	assert_true(AudioServer.is_bus_mute(music), "level 0 mutes")
	assert_true(AudioLevels.apply("Music", 3))
	assert_false(AudioServer.is_bus_mute(music), "a level above 0 unmutes")
	_restore_buses(saved_music, saved_sfx, saved_mm, saved_sm)

func test_apply_to_a_missing_bus_reports_and_changes_nothing() -> void:
	var before: float = AudioServer.get_bus_volume_db(0)
	assert_false(AudioLevels.apply("NoSuchBus", 5))
	assert_eq(AudioServer.get_bus_volume_db(0), before)

func test_apply_all_sets_both_buses_from_the_levels() -> void:
	var music: int = AudioServer.get_bus_index("Music")
	var sfx: int = AudioServer.get_bus_index("SFX")
	var saved_music: float = AudioServer.get_bus_volume_db(music)
	var saved_sfx: float = AudioServer.get_bus_volume_db(sfx)
	var saved_mm: bool = AudioServer.is_bus_mute(music)
	var saved_sm: bool = AudioServer.is_bus_mute(sfx)
	var levels := AudioLevels.new()
	levels.set_level("music", 2)
	levels.set_level("sfx", 9)
	assert_true(levels.apply_all())
	assert_true(absf(AudioServer.get_bus_volume_db(music) - AudioLevels.db_for(2)) < 0.0001)
	assert_true(absf(AudioServer.get_bus_volume_db(sfx) - AudioLevels.db_for(9)) < 0.0001)
	_restore_buses(saved_music, saved_sfx, saved_mm, saved_sm)

func test_save_and_load_round_trip() -> void:
	var path: String = _temp_path("round")
	var levels := AudioLevels.new()
	levels.set_level("music", 3)
	levels.set_level("sfx", 10)
	assert_true(levels.save_to(path))
	var loaded := AudioLevels.new()
	assert_true(loaded.load_from(path))
	assert_eq(loaded.get_level("music"), 3)
	assert_eq(loaded.get_level("sfx"), 10)
	assert_eq(loaded.get_errors().size(), 0)
	_cleanup()

func test_a_missing_file_gives_the_defaults_without_an_error() -> void:
	var levels := AudioLevels.new()
	levels.set_level("music", 1)
	assert_true(levels.load_from(_temp_path("missing")))
	assert_eq(levels.get_level("music"), AudioLevels.DEFAULT_LEVEL)
	assert_eq(levels.get_errors().size(), 0)
	_cleanup()

func test_an_empty_file_gives_the_defaults_and_a_message() -> void:
	var path: String = _temp_path("empty")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.close()
	var levels := AudioLevels.new()
	assert_false(levels.load_from(path))
	assert_eq(levels.get_level("music"), AudioLevels.DEFAULT_LEVEL)
	assert_eq(levels.get_level("sfx"), AudioLevels.DEFAULT_LEVEL)
	assert_eq(levels.get_errors().size(), 1)
	assert_has(levels.get_errors()[0], path)
	_cleanup()

func test_a_corrupt_file_gives_the_defaults_and_a_message() -> void:
	var path: String = _temp_path("corrupt")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("[audio\nmusic_level = = =\n" + char(1) + "garbage")
	file.close()
	var levels := AudioLevels.new()
	assert_false(levels.load_from(path))
	assert_eq(levels.get_level("music"), AudioLevels.DEFAULT_LEVEL)
	assert_true(levels.get_errors().size() >= 1)
	_cleanup()

func test_a_bad_value_is_skipped_alone() -> void:
	var path: String = _temp_path("badvalue")
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "music_level", 99)
	cfg.set_value("audio", "sfx_level", 4)
	cfg.save(path)
	var levels := AudioLevels.new()
	assert_false(levels.load_from(path))
	assert_eq(levels.get_level("music"), AudioLevels.DEFAULT_LEVEL, "the bad one keeps its default")
	assert_eq(levels.get_level("sfx"), 4, "the good one is read")
	assert_eq(levels.get_errors().size(), 1)
	assert_has(levels.get_errors()[0], "music_level")
	_cleanup()

func test_a_non_integer_value_is_rejected() -> void:
	var path: String = _temp_path("string")
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "music_level", "loud")
	cfg.save(path)
	var levels := AudioLevels.new()
	assert_false(levels.load_from(path))
	assert_eq(levels.get_level("music"), AudioLevels.DEFAULT_LEVEL)
	assert_eq(levels.get_errors().size(), 1)
	_cleanup()

func test_save_to_an_unwritable_path_reports() -> void:
	var levels := AudioLevels.new()
	assert_false(levels.save_to("user://no_such_folder_audio_test/settings.cfg"))
	assert_eq(levels.get_errors().size(), 1)


func test_saving_keeps_the_other_sections_and_keys_of_the_file() -> void:
	var path: String = _temp_path("merge")
	var cfg := ConfigFile.new()
	cfg.set_value("video", "fullscreen", true)
	cfg.set_value("audio", "future_key", "keep")
	assert_eq(cfg.save(path), OK)
	var levels := AudioLevels.new()
	levels.set_level("music", 2)
	assert_true(levels.save_to(path))
	var after := ConfigFile.new()
	assert_eq(after.load(path), OK)
	assert_eq(after.get_value("video", "fullscreen"), true, "another section survives")
	assert_eq(after.get_value("audio", "future_key"), "keep", "an unknown key in our section survives")
	assert_eq(after.get_value("audio", "music_level"), 2, "and the level is written")
	_cleanup()


func test_saving_over_an_unreadable_file_replaces_it() -> void:
	var path: String = _temp_path("garbage")
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("[[[ not a config")
	f.close()
	var levels := AudioLevels.new()
	assert_true(levels.save_to(path))
	var loaded := AudioLevels.new()
	assert_true(loaded.load_from(path), "the replaced file reads clean")
	_cleanup()

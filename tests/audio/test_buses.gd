## default_bus_layout.tres has exactly Master, Music and SFX, each sending to Master, with no effects
## (audio-m1 T3). project.godot is not edited: Godot loads this file by its default path, and the test
## checks both the file and the layout the running engine actually has.
extends "res://tests/test_case.gd"

const LAYOUT_PATH: String = "res://default_bus_layout.tres"


func test_the_layout_file_defines_music_and_sfx_sending_to_master() -> void:
	var layout := ResourceLoader.load(LAYOUT_PATH) as AudioBusLayout
	assert_true(layout != null, "the layout loads as an AudioBusLayout")
	if layout == null:
		return
	assert_eq(str(layout.get("bus/1/name")), "Music")
	assert_eq(str(layout.get("bus/1/send")), "Master")
	assert_eq(str(layout.get("bus/2/name")), "SFX")
	assert_eq(str(layout.get("bus/2/send")), "Master")
	assert_eq(float(layout.get("bus/1/volume_db")), 0.0)
	assert_eq(float(layout.get("bus/2/volume_db")), 0.0)
	assert_true(layout.get("bus/3/name") == null, "no fourth bus")


func test_the_layout_file_has_no_effects() -> void:
	var text: String = FileAccess.get_file_as_string(LAYOUT_PATH)
	assert_false(text.is_empty())
	assert_false("effect/" in text, "no audio effects (the Web Sample playback mode ignores them)")


func test_the_running_engine_has_the_three_buses() -> void:
	assert_eq(AudioServer.get_bus_name(0), "Master")
	assert_true(AudioServer.get_bus_index("Music") > 0, "the Music bus exists")
	assert_true(AudioServer.get_bus_index("SFX") > 0, "the SFX bus exists")
	assert_eq(AudioServer.get_bus_send(AudioServer.get_bus_index("Music")), &"Master")
	assert_eq(AudioServer.get_bus_send(AudioServer.get_bus_index("SFX")), &"Master")
	assert_eq(AudioServer.get_bus_effect_count(AudioServer.get_bus_index("Music")), 0)
	assert_eq(AudioServer.get_bus_effect_count(AudioServer.get_bus_index("SFX")), 0)


func test_the_project_still_points_at_the_default_layout() -> void:
	# project.godot is never edited, so the setting is unset (Godot's default is this very path).
	var configured: String = str(ProjectSettings.get_setting("audio/buses/default_bus_layout", LAYOUT_PATH))
	assert_eq(configured, LAYOUT_PATH)

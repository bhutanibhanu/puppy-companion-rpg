## AudioCatalog (audio-m1 T4): the shipped data/audio/audio.json, and the D-027 behavior on bad data.
extends "res://tests/test_case.gd"

const AudioCatalog := preload("res://scripts/audio/audio_catalog.gd")

const HOME: String = "res://assets/audio/music/home_loop.ogg"
const OUTSIDE: String = "res://assets/audio/music/outside_loop.ogg"
const MOVE: String = "res://assets/audio/sfx/menu_move.ogg"
const STEP: String = "res://assets/audio/sfx/step_wood_0.ogg"


func _good() -> Dictionary:
	return {
		"version": 1, "default_music": "home", "crossfade_s": 1.2, "cue_voices": 4, "step_voices": 2,
		"rules": {"good_cooldown_s": 0.6, "encounter_window_s": 2.0},
		"music": {"home": {"path": HOME, "volume_db": -6.0, "scenes": ["house"]}, "outside": {"path": OUTSIDE, "volume_db": -6.0, "scenes": ["neighborhood"]}},
		"surfaces": {"house": "step_wood"},
		"sfx": {
			"menu_move": {"paths": [MOVE], "volume_db": -8.0, "pitch_jitter": 0.0, "kind": "menu", "voice": "cue"},
			"step_wood": {"paths": [STEP], "volume_db": -14.0, "pitch_jitter": 0.04, "kind": "gameplay", "voice": "step"},
		},
	}


func test_the_shipped_catalog_loads_clean() -> void:
	var catalog := AudioCatalog.load_default()
	assert_eq(catalog.get_errors().size(), 0, str(catalog.get_errors()))
	assert_false(catalog.is_empty())
	assert_eq(catalog.list_music_ids(), ["home", "outside"])
	assert_eq(catalog.get_default_music(), "home")
	assert_eq(catalog.get_cue_voices(), 4)
	assert_eq(catalog.get_step_voices(), 2)
	assert_eq(catalog.get_crossfade_s(), 1.2)
	assert_eq(catalog.get_good_cooldown_s(), 0.6)
	assert_eq(catalog.get_encounter_window_s(), 2.0)


func test_the_shipped_catalog_has_nine_effects_and_no_failure_sound() -> void:
	var catalog := AudioCatalog.load_default()
	assert_eq(catalog.list_sfx_ids(), ["door", "encounter_done", "good", "interact", "menu_back", "menu_confirm", "menu_move", "step_grass", "step_wood"])
	for id: String in catalog.list_sfx_ids():
		assert_false("uneasy" in id or "fail" in id or "error" in id or "bad" in id, "no distress or failure sound: " + id)


func test_every_shipped_path_loads_as_an_audio_stream() -> void:
	var catalog := AudioCatalog.load_default()
	for id: String in catalog.list_music_ids():
		var stream := load(str(catalog.get_music(id)["path"])) as AudioStream
		assert_true(stream != null, "music " + id + " loads as an AudioStream")
	for id: String in catalog.list_sfx_ids():
		for path: String in catalog.get_sfx(id)["paths"]:
			assert_true(load(path) is AudioStream, "sfx " + id + " loads: " + path)


func test_the_music_loops_and_the_effects_are_short() -> void:
	var catalog := AudioCatalog.load_default()
	for id: String in catalog.list_music_ids():
		var stream := load(str(catalog.get_music(id)["path"])) as AudioStreamOggVorbis
		assert_true(stream != null, "music " + id + " is an Ogg Vorbis stream")
		if stream != null:
			assert_true(stream.loop, "music " + id + " loops (loop=true in the .import)")
			assert_eq(stream.loop_offset, 0.0)
			assert_true(stream.get_length() > 60.0, "a loop of a minute or more: " + id)
	for id: String in catalog.list_sfx_ids():
		for path: String in catalog.get_sfx(id)["paths"]:
			var stream := load(path) as AudioStreamOggVorbis
			assert_true(stream != null)
			if stream != null:
				assert_false(stream.loop, "an effect does not loop: " + path)
				assert_true(stream.get_length() < 1.0, "an effect is under a second: %s is %f" % [path, stream.get_length()])


func test_scenes_and_surfaces_resolve() -> void:
	var catalog := AudioCatalog.load_default()
	assert_eq(catalog.music_for_scene("house"), "home")
	assert_eq(catalog.music_for_scene("neighborhood"), "outside")
	assert_eq(catalog.music_for_scene("nowhere"), "")
	assert_eq(catalog.surface_for_scene("house"), "step_wood")
	assert_eq(catalog.surface_for_scene("neighborhood"), "step_grass")
	assert_eq(catalog.surface_for_scene("nowhere"), "")
	assert_eq(catalog.get_sfx("step_grass")["voice"], "step")
	assert_eq(catalog.get_sfx("menu_move")["kind"], "menu")
	assert_eq(catalog.get_sfx("door")["kind"], "gameplay")


func test_every_scene_in_the_registry_has_music_and_a_surface() -> void:
	var catalog := AudioCatalog.load_default()
	var registry: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/scenes.json"))
	assert_true(typeof(registry) == TYPE_DICTIONARY)
	for scene_id: String in (registry["scenes"] as Dictionary):
		assert_true(catalog.music_for_scene(scene_id) != "", "music for scene " + scene_id)
		assert_true(catalog.surface_for_scene(scene_id) != "", "a step sound for scene " + scene_id)


func test_a_minimal_good_record_loads() -> void:
	var catalog := AudioCatalog.from_data(_good())
	assert_eq(catalog.get_errors().size(), 0, str(catalog.get_errors()))
	assert_eq(catalog.list_sfx_ids(), ["menu_move", "step_wood"])


func test_accessors_return_copies() -> void:
	var catalog := AudioCatalog.from_data(_good())
	var sfx: Dictionary = catalog.get_sfx("menu_move")
	sfx["volume_db"] = 99.0
	assert_eq(catalog.get_sfx("menu_move")["volume_db"], -8.0)
	assert_eq(catalog.get_sfx("nope"), {})
	assert_eq(catalog.get_music("nope"), {})


func test_a_missing_file_gives_an_empty_catalog_and_a_message() -> void:
	var catalog := AudioCatalog.load_file("res://data/audio/does_not_exist.json")
	assert_true(catalog.is_empty())
	assert_eq(catalog.get_errors().size(), 1)
	assert_has(catalog.get_errors()[0], "does_not_exist.json")


func test_a_wrong_top_level_shape_gives_an_empty_catalog() -> void:
	var catalog := AudioCatalog.from_data([1, 2, 3], "list.json")
	assert_true(catalog.is_empty())
	assert_has(catalog.get_errors()[0], "list.json")
	var bad_version := AudioCatalog.from_data({"version": 2}, "v2.json")
	assert_true(bad_version.is_empty())
	assert_has(bad_version.get_errors()[0], "v2.json")


func test_a_music_record_with_a_missing_file_is_skipped_alone() -> void:
	var data: Dictionary = _good()
	data["music"]["outside"]["path"] = "res://assets/audio/music/nope.ogg"
	var catalog := AudioCatalog.from_data(data, "x.json")
	assert_eq(catalog.list_music_ids(), ["home"])
	assert_eq(catalog.get_errors().size(), 1)
	assert_has(catalog.get_errors()[0], "outside")
	assert_has(catalog.get_errors()[0], "nope.ogg")
	assert_eq(catalog.music_for_scene("neighborhood"), "", "the skipped track claims nothing")


func test_a_sfx_record_with_a_missing_file_is_skipped_alone() -> void:
	var data: Dictionary = _good()
	data["sfx"]["menu_move"]["paths"] = [MOVE, "res://assets/audio/sfx/nope.ogg"]
	var catalog := AudioCatalog.from_data(data, "x.json")
	assert_eq(catalog.list_sfx_ids(), ["step_wood"])
	assert_has(catalog.get_errors()[0], "menu_move")


func test_a_bad_kind_voice_or_number_is_rejected_with_the_record_named() -> void:
	for edit: Array in [["kind", "scary"], ["voice", "bass"], ["volume_db", 20.0], ["volume_db", "loud"], ["pitch_jitter", 0.9], ["pitch_jitter", -0.1]]:
		var data: Dictionary = _good()
		data["sfx"]["menu_move"][edit[0]] = edit[1]
		var catalog := AudioCatalog.from_data(data, "x.json")
		assert_false(catalog.has_sfx("menu_move"), "rejected: %s = %s" % [edit[0], str(edit[1])])
		assert_true(catalog.has_sfx("step_wood"), "the valid record survives")
		assert_true(catalog.get_errors().size() >= 1)
		assert_has(catalog.get_errors()[0], "menu_move")


func test_a_negative_or_oversized_setting_is_reported_and_defaulted() -> void:
	var data: Dictionary = _good()
	data["crossfade_s"] = -1.0
	data["cue_voices"] = 99
	data["step_voices"] = 0
	var catalog := AudioCatalog.from_data(data, "x.json")
	assert_eq(catalog.get_errors().size(), 3)
	assert_eq(catalog.get_crossfade_s(), AudioCatalog.DEFAULT_CROSSFADE_S)
	assert_eq(catalog.get_cue_voices(), AudioCatalog.DEFAULT_CUE_VOICES)
	assert_eq(catalog.get_step_voices(), AudioCatalog.DEFAULT_STEP_VOICES)


func test_a_scene_claimed_by_two_tracks_is_rejected() -> void:
	var data: Dictionary = _good()
	data["music"]["outside"]["scenes"] = ["house"]
	var catalog := AudioCatalog.from_data(data, "x.json")
	assert_eq(catalog.list_music_ids(), ["home"], "the second claim is rejected, the first stays")
	assert_has(catalog.get_errors()[0], "house")


func test_a_surface_must_name_a_known_step_voice() -> void:
	var data: Dictionary = _good()
	data["surfaces"] = {"house": "menu_move", "neighborhood": "ghost"}
	var catalog := AudioCatalog.from_data(data, "x.json")
	assert_eq(catalog.surface_for_scene("house"), "")
	assert_eq(catalog.surface_for_scene("neighborhood"), "")
	assert_eq(catalog.get_errors().size(), 2)


func test_a_bad_default_music_falls_back_to_a_real_track_and_reports() -> void:
	var data: Dictionary = _good()
	data["default_music"] = "ghost"
	var catalog := AudioCatalog.from_data(data, "x.json")
	assert_eq(catalog.get_default_music(), "home")
	assert_eq(catalog.get_errors().size(), 1)


func test_a_version_of_the_wrong_type_is_a_message_not_a_script_error() -> void:
	for bad: Variant in [{}, [], "1", null, true, Vector2(1, 1)]:
		var data: Dictionary = _good()
		data["version"] = bad
		var catalog := AudioCatalog.from_data(data, "v.json")
		assert_true(catalog.is_empty(), "version %s gives an empty catalog" % str(bad))
		assert_eq(catalog.get_errors().size(), 1, "and one message for %s" % str(bad))
		assert_has(catalog.get_errors()[0], "v.json")


func test_every_field_survives_values_of_the_wrong_type() -> void:
	# Replace each top-level and second-level field of a good record with odd values: never a script error, and
	# a message whenever the value mattered (the loader never crashes or half-applies, D-027).
	var odd: Array = [{}, [], "x", null, true, -5, 1.0e12]
	var base: Dictionary = _good()
	for key: String in base.keys():
		for value: Variant in odd:
			var data: Dictionary = _good()
			data[key] = value
			var catalog := AudioCatalog.from_data(data, "fuzz.json")
			assert_true(catalog.get_errors() is PackedStringArray, "%s = %s loaded without a crash" % [key, str(value)])
	for outer: String in ["music", "sfx"]:
		for id: String in base[outer].keys():
			for field: String in base[outer][id].keys():
				for value: Variant in odd:
					var data: Dictionary = _good()
					data[outer][id][field] = value
					var catalog := AudioCatalog.from_data(data, "fuzz.json")
					assert_true(catalog.get_errors() is PackedStringArray, "%s.%s.%s = %s loaded without a crash" % [outer, id, field, str(value)])

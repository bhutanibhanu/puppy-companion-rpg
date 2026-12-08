## MusicRules (audio-m1 T4): scene to track, and the change plan.
extends "res://tests/test_case.gd"

const AudioCatalog := preload("res://scripts/audio/audio_catalog.gd")
const MusicRules := preload("res://scripts/audio/music_rules.gd")


func test_every_registered_scene_maps_to_its_track() -> void:
	var catalog := AudioCatalog.load_default()
	assert_eq(MusicRules.track_for_scene("house", catalog), "home")
	assert_eq(MusicRules.track_for_scene("neighborhood", catalog), "outside")
	assert_eq(MusicRules.track_for_scene("house", catalog, "outside"), "home", "the scene wins over the current track")


func test_an_unknown_scene_keeps_the_current_track() -> void:
	var catalog := AudioCatalog.load_default()
	assert_eq(MusicRules.track_for_scene("mystery", catalog, "outside"), "outside")
	assert_eq(MusicRules.track_for_scene("mystery", catalog, "home"), "home")


func test_an_unknown_scene_with_nothing_playing_gives_the_default_home_loop() -> void:
	var catalog := AudioCatalog.load_default()
	assert_eq(MusicRules.track_for_scene("mystery", catalog), "home")
	assert_eq(MusicRules.track_for_scene("", catalog), "home")
	assert_eq(MusicRules.track_for_scene("mystery", catalog, "ghost"), "home", "a current track the catalog does not know is ignored")


func test_the_same_track_is_never_restarted() -> void:
	var plan: Dictionary = MusicRules.plan("home", "home", 1.2)
	assert_eq(plan["action"], MusicRules.ACTION_NONE)
	assert_eq(plan["to"], "home")


func test_the_first_track_starts_without_a_crossfade() -> void:
	var plan: Dictionary = MusicRules.plan("", "home", 1.2)
	assert_eq(plan["action"], MusicRules.ACTION_START)
	assert_eq(plan["from"], "")
	assert_eq(plan["to"], "home")
	assert_eq(plan["seconds"], 0.0)


func test_a_change_of_track_crossfades_for_the_catalog_duration() -> void:
	var plan: Dictionary = MusicRules.plan("home", "outside", 1.2)
	assert_eq(plan["action"], MusicRules.ACTION_CROSSFADE)
	assert_eq(plan["from"], "home")
	assert_eq(plan["to"], "outside")
	assert_eq(plan["seconds"], 1.2)


func test_nothing_wanted_is_nothing_to_do_and_a_negative_time_is_clamped() -> void:
	assert_eq(MusicRules.plan("home", "", 1.2)["action"], MusicRules.ACTION_NONE)
	assert_eq(MusicRules.plan("home", "outside", -3.0)["seconds"], 0.0)

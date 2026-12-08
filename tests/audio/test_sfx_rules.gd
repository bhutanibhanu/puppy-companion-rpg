## SfxRules (audio-m1 T4): one test per row of the guard table (design 3.7), the stat cue, variants.
extends "res://tests/test_case.gd"

const SfxRules := preload("res://scripts/audio/sfx_rules.gd")
const AudioCatalog := preload("res://scripts/audio/audio_catalog.gd")

const GAMEPLAY_KINDS: Array[String] = ["step", "interact", "door", "good", "encounter_done"]


func _live() -> Dictionary:
	return {"armed": true, "paused": false, "transition_lock": false, "encounter_active": false,
			"since_encounter_s": INF, "since_good_s": INF, "good_cooldown_s": 0.6, "encounter_window_s": 2.0}


func test_menu_sounds_always_play() -> void:
	assert_true(SfxRules.may_play("menu", {}), "even with no context at all")
	assert_true(SfxRules.may_play("menu", {"armed": false, "paused": true, "transition_lock": true}))


func test_a_live_game_plays_every_gameplay_sound() -> void:
	for kind: String in GAMEPLAY_KINDS:
		assert_true(SfxRules.may_play(kind, _live()), kind)


func test_nothing_in_gameplay_plays_before_the_game_is_armed() -> void:
	for kind: String in GAMEPLAY_KINDS:
		assert_false(SfxRules.may_play(kind, {}), kind + " with an empty context")
		var ctx: Dictionary = _live()
		ctx["armed"] = false
		assert_false(SfxRules.may_play(kind, ctx), kind + " unarmed (boot, title, creation, loading, reset)")


func test_gameplay_sounds_are_suspended_while_paused() -> void:
	for kind: String in GAMEPLAY_KINDS:
		var ctx: Dictionary = _live()
		ctx["paused"] = true
		assert_false(SfxRules.may_play(kind, ctx), kind + " while paused")


func test_a_loading_scene_silences_steps_interaction_and_good_but_not_the_door() -> void:
	var ctx: Dictionary = _live()
	ctx["transition_lock"] = true
	assert_false(SfxRules.may_play("step", ctx))
	assert_false(SfxRules.may_play("interact", ctx))
	assert_false(SfxRules.may_play("good", ctx))
	assert_true(SfxRules.may_play("door", ctx), "the scene change plays its own door sound while the lock is held")


func test_an_active_encounter_gives_no_good_cue_and_still_ends_neutrally() -> void:
	var ctx: Dictionary = _live()
	ctx["encounter_active"] = true
	assert_false(SfxRules.may_play("good", ctx))
	assert_true(SfxRules.may_play("encounter_done", ctx), "the completion is announced the same way")
	assert_true(SfxRules.may_play("step", ctx), "walking sounds are not part of the encounter's stat feedback")


func test_the_quiet_window_after_an_encounter_blocks_good_only() -> void:
	var ctx: Dictionary = _live()
	ctx["since_encounter_s"] = 0.0
	assert_false(SfxRules.may_play("good", ctx), "the stats an encounter applies arrive with its completion")
	ctx["since_encounter_s"] = 1.99
	assert_false(SfxRules.may_play("good", ctx))
	ctx["since_encounter_s"] = 2.0
	assert_true(SfxRules.may_play("good", ctx))
	ctx["since_encounter_s"] = 0.0
	assert_true(SfxRules.may_play("step", ctx))
	assert_true(SfxRules.may_play("interact", ctx))


func test_good_has_a_cooldown() -> void:
	var ctx: Dictionary = _live()
	ctx["since_good_s"] = 0.0
	assert_false(SfxRules.may_play("good", ctx))
	ctx["since_good_s"] = 0.59
	assert_false(SfxRules.may_play("good", ctx))
	ctx["since_good_s"] = 0.6
	assert_true(SfxRules.may_play("good", ctx))


func test_an_unknown_kind_never_plays() -> void:
	assert_false(SfxRules.may_play("scream", _live()))
	assert_false(SfxRules.may_play("", _live()))


func test_only_a_rise_of_a_reward_stat_makes_a_cue() -> void:
	for stat: String in ["bond", "confidence", "social_comfort"]:
		assert_eq(SfxRules.stat_cue(stat, 50.0, 52.0), "good", stat + " up")
		assert_eq(SfxRules.stat_cue(stat, 50.0, 50.0), "", stat + " unchanged")
		assert_eq(SfxRules.stat_cue(stat, 50.0, 47.0), "", stat + " down never makes a sound")


func test_stress_and_energy_never_make_a_sound() -> void:
	for stat: String in ["stress", "energy", "health", "mystery"]:
		assert_eq(SfxRules.stat_cue(stat, 10.0, 99.0), "", stat + " up")
		assert_eq(SfxRules.stat_cue(stat, 99.0, 10.0), "", stat + " down")


func test_no_distress_cue_exists_in_the_rules_or_the_catalog() -> void:
	var catalog := AudioCatalog.load_default()
	for id: String in catalog.list_sfx_ids():
		assert_false("uneasy" in id or "distress" in id or "fail" in id, id)
	for stat: String in ["bond", "confidence", "social_comfort", "stress", "energy"]:
		for pair: Array in [[0.0, 10.0], [10.0, 0.0], [50.0, 58.0], [58.0, 50.0]]:
			var id: String = SfxRules.stat_cue(stat, pair[0], pair[1])
			assert_true(id == "" or id == "good", "only good or nothing: " + id)


func test_variant_choice_is_seeded_and_never_repeats_the_last() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var last: int = -1
	var seen: Dictionary = {}
	for i: int in 200:
		var pick: int = SfxRules.pick_variant(3, last, rng)
		assert_true(pick >= 0 and pick < 3, "in range")
		assert_true(pick != last, "never the same twice in a row")
		seen[pick] = true
		last = pick
	assert_eq(seen.size(), 3, "every variant is used")
	assert_eq(SfxRules.pick_variant(1, 0, rng), 0)
	assert_eq(SfxRules.pick_variant(0, -1, rng), -1)
	var again := RandomNumberGenerator.new()
	again.seed = 12345
	var rng2 := RandomNumberGenerator.new()
	rng2.seed = 12345
	assert_eq(SfxRules.pick_variant(3, -1, again), SfxRules.pick_variant(3, -1, rng2), "the same seed gives the same pick")


func test_pitch_jitter_is_bounded() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	assert_eq(SfxRules.pitch_for(0.0, rng), 1.0)
	for i: int in 200:
		var pitch: float = SfxRules.pitch_for(0.04, rng)
		assert_true(pitch >= 0.96 and pitch <= 1.04, str(pitch))

## puppy-m2 T2: the pure rules in scripts/puppy/puppy_needs.gd, over the shipped needs.json.
## No node, no GameState, no frames. The unknown-temperament cases push_warning, which is expected.
extends "res://tests/test_case.gd"

const PuppyNeeds := preload("res://scripts/puppy/puppy_needs.gd")
const NeedsData := preload("res://scripts/puppy/needs_data.gd")

const TEMPERAMENTS: Array[String] = ["curious", "playful", "cautious"]


func _data() -> NeedsData:
	var data: NeedsData = NeedsData.load_default()
	assert_eq(data.get_errors().size(), 0, "shipped needs.json loads clean")
	return data


func _levels(stressed: bool, tired: bool) -> Dictionary:
	return {"stressed": stressed, "tired": tired}


# --- update_levels ---------------------------------------------------------------------------


func test_stress_turns_on_at_the_line_and_not_below() -> void:
	var data := _data()
	assert_eq(PuppyNeeds.update_levels(_levels(false, false), 49.0, 100.0, data)["stressed"], false, "49 off")
	assert_eq(PuppyNeeds.update_levels(_levels(false, false), 50.0, 100.0, data)["stressed"], true, "50 on")
	assert_eq(PuppyNeeds.update_levels(_levels(false, false), 80.0, 100.0, data)["stressed"], true, "80 on")


func test_stress_holds_between_the_lines_both_ways() -> void:
	var data := _data()
	assert_eq(PuppyNeeds.update_levels(_levels(true, false), 45.0, 100.0, data)["stressed"], true, "on holds at 45")
	assert_eq(PuppyNeeds.update_levels(_levels(true, false), 49.0, 100.0, data)["stressed"], true, "on holds at 49")
	assert_eq(PuppyNeeds.update_levels(_levels(true, false), 41.0, 100.0, data)["stressed"], true, "on holds at 41")
	assert_eq(PuppyNeeds.update_levels(_levels(false, false), 45.0, 100.0, data)["stressed"], false, "off holds at 45")
	assert_eq(PuppyNeeds.update_levels(_levels(false, false), 49.0, 100.0, data)["stressed"], false, "off holds at 49")
	assert_eq(PuppyNeeds.update_levels(_levels(false, false), 41.0, 100.0, data)["stressed"], false, "off holds at 41")


func test_stress_turns_off_at_the_clear_line() -> void:
	var data := _data()
	assert_eq(PuppyNeeds.update_levels(_levels(true, false), 40.0, 100.0, data)["stressed"], false, "40 off")
	assert_eq(PuppyNeeds.update_levels(_levels(true, false), 0.0, 100.0, data)["stressed"], false, "0 off")


func test_energy_turns_on_at_the_line_and_not_above() -> void:
	var data := _data()
	assert_eq(PuppyNeeds.update_levels(_levels(false, false), 0.0, 31.0, data)["tired"], false, "31 off")
	assert_eq(PuppyNeeds.update_levels(_levels(false, false), 0.0, 30.0, data)["tired"], true, "30 on")
	assert_eq(PuppyNeeds.update_levels(_levels(false, false), 0.0, 5.0, data)["tired"], true, "5 on")


func test_energy_holds_between_the_lines_both_ways() -> void:
	var data := _data()
	assert_eq(PuppyNeeds.update_levels(_levels(false, true), 0.0, 35.0, data)["tired"], true, "on holds at 35")
	assert_eq(PuppyNeeds.update_levels(_levels(false, true), 0.0, 31.0, data)["tired"], true, "on holds at 31")
	assert_eq(PuppyNeeds.update_levels(_levels(false, true), 0.0, 39.0, data)["tired"], true, "on holds at 39")
	assert_eq(PuppyNeeds.update_levels(_levels(false, false), 0.0, 35.0, data)["tired"], false, "off holds at 35")
	assert_eq(PuppyNeeds.update_levels(_levels(false, false), 0.0, 39.0, data)["tired"], false, "off holds at 39")


func test_energy_turns_off_at_the_clear_line() -> void:
	var data := _data()
	assert_eq(PuppyNeeds.update_levels(_levels(false, true), 0.0, 40.0, data)["tired"], false, "40 off")
	assert_eq(PuppyNeeds.update_levels(_levels(false, true), 0.0, 100.0, data)["tired"], false, "100 off")


func test_levels_are_independent_and_missing_prev_keys_are_false() -> void:
	var data := _data()
	assert_eq(PuppyNeeds.update_levels(_levels(true, false), 45.0, 20.0, data), _levels(true, true), "stress held, tired on")
	assert_eq(PuppyNeeds.update_levels({}, 45.0, 35.0, data), _levels(false, false), "empty prev holds false")
	assert_eq(PuppyNeeds.update_levels({}, 60.0, 10.0, data), _levels(true, true), "empty prev, both on")


func test_hysteresis_does_not_flicker_across_a_noisy_sequence() -> void:
	var data := _data()
	var levels: Dictionary = _levels(false, false)
	var seen: Array = []
	for stress: float in [48.0, 50.0, 49.0, 50.0, 41.0, 49.0, 40.0, 49.0]:
		levels = PuppyNeeds.update_levels(levels, stress, 100.0, data)
		seen.append(levels["stressed"])
	assert_eq(seen, [false, true, true, true, true, true, false, false], "one on, one off")


# --- walk_cost -------------------------------------------------------------------------------


func test_walk_cost_outdoors_indoors_and_unknown_scene() -> void:
	var data := _data()
	assert_eq(PuppyNeeds.walk_cost("neighborhood", data), 0.15, "outdoors costs")
	assert_eq(PuppyNeeds.walk_cost("house", data), 0.0, "indoors is free")
	assert_eq(PuppyNeeds.walk_cost("nowhere", data), 0.0, "unknown scene is free")
	assert_eq(PuppyNeeds.walk_cost("", data), 0.0, "empty scene is free")


# --- discovery_plan --------------------------------------------------------------------------


func test_discovery_go_line_is_the_same_for_every_temperament() -> void:
	var data := _data()
	for id: String in TEMPERAMENTS + ["", "mystery"]:
		assert_eq(PuppyNeeds.discovery_plan(39.0, false, id, data)["go"], false, "%s 39 watches" % id)
		assert_eq(PuppyNeeds.discovery_plan(40.0, false, id, data)["go"], true, "%s 40 goes" % id)
		assert_eq(PuppyNeeds.discovery_plan(100.0, false, id, data)["go"], true, "%s 100 goes" % id)
		assert_eq(PuppyNeeds.discovery_plan(40.0, true, id, data)["go"], false, "%s stressed watches" % id)
		assert_eq(PuppyNeeds.discovery_plan(100.0, true, id, data)["go"], false, "%s bold but stressed watches" % id)
		assert_eq(PuppyNeeds.discovery_plan(0.0, true, id, data)["go"], false, "%s 0 stressed watches" % id)


func test_discovery_style_per_temperament() -> void:
	var data := _data()
	var curious := PuppyNeeds.discovery_plan(50.0, false, "curious", data)
	assert_eq(curious["watch_s"], 0.0, "curious goes at once")
	assert_eq(curious["watch_emote"], "curious", "curious watch emote")
	assert_eq(curious["go_emote"], "curious", "curious go emote")
	assert_eq(curious["hop"], false, "curious no hop")
	var playful := PuppyNeeds.discovery_plan(50.0, false, "playful", data)
	assert_eq(playful["watch_s"], 0.4, "playful waits 0.4")
	assert_eq(playful["watch_emote"], "excited", "playful watch emote")
	assert_eq(playful["go_emote"], "excited", "playful go emote")
	assert_eq(playful["hop"], true, "playful hops")
	var cautious := PuppyNeeds.discovery_plan(50.0, false, "cautious", data)
	assert_eq(cautious["watch_s"], 1.5, "cautious waits 1.5")
	assert_eq(cautious["watch_emote"], "uneasy", "cautious watch emote")
	assert_eq(cautious["go_emote"], "curious", "cautious go emote")
	assert_eq(cautious["hop"], false, "cautious no hop")


func test_discovery_watch_s_comes_from_the_data() -> void:
	var root: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(NeedsData.DEFAULT_PATH))
	root["discovery"]["watch_s"]["cautious"] = 3.0
	var data := NeedsData.from_data(root, "test.json")
	assert_eq(PuppyNeeds.discovery_plan(50.0, false, "cautious", data)["watch_s"], 3.0, "tuned value used")


func test_discovery_plan_has_exactly_the_published_keys() -> void:
	var plan := PuppyNeeds.discovery_plan(50.0, false, "curious", _data())
	var keys: Array = plan.keys()
	keys.sort()
	assert_eq(keys, ["go", "go_emote", "hop", "watch_emote", "watch_s"], "plan keys")


func test_discovery_unknown_or_empty_temperament_uses_the_curious_style() -> void:
	var data := _data()
	var curious := PuppyNeeds.discovery_plan(50.0, false, "curious", data)
	assert_eq(PuppyNeeds.discovery_plan(50.0, false, "", data), curious, "empty is curious")
	assert_eq(PuppyNeeds.discovery_plan(50.0, false, "mystery", data), curious, "unknown is curious")


# --- kneel_relief ----------------------------------------------------------------------------


func test_kneel_relief_scales_with_bond() -> void:
	var data := _data()
	assert_eq(PuppyNeeds.kneel_relief(0.0, data), 8.0, "bond 0")
	assert_eq(PuppyNeeds.kneel_relief(50.0, data), 12.0, "bond 50")
	assert_eq(PuppyNeeds.kneel_relief(100.0, data), 16.0, "bond 100")


# --- recognition -----------------------------------------------------------------------------


func test_recognition_rows() -> void:
	var data := _data()
	assert_eq(PuppyNeeds.recognition("comfortable", data), "happy", "comfortable")
	assert_eq(PuppyNeeds.recognition("met", data), "curious", "met")
	assert_eq(PuppyNeeds.recognition("unfamiliar", data), "", "unfamiliar")
	assert_eq(PuppyNeeds.recognition("", data), "", "empty")
	assert_eq(PuppyNeeds.recognition("concerned", data), "", "no other row")
	assert_eq(PuppyNeeds.recognition("Comfortable", data), "", "case matters")


# --- homecoming ------------------------------------------------------------------------------


func test_homecoming_stress_row_wins_for_every_temperament() -> void:
	var data := _data()
	for id: String in TEMPERAMENTS + ["", "mystery"]:
		var plan := PuppyNeeds.homecoming(50.0, 100.0, id, data)
		assert_eq(plan, {"pose": "lie_down", "place": "player", "emote": ""}, "%s stress 50" % id)
		assert_eq(PuppyNeeds.homecoming(49.0, 100.0, id, data)["pose"], "sit", "%s stress 49 sits" % id)


func test_homecoming_stress_beats_low_energy_on_the_tie() -> void:
	var data := _data()
	for id: String in TEMPERAMENTS:
		assert_eq(
			PuppyNeeds.homecoming(70.0, 10.0, id, data),
			{"pose": "lie_down", "place": "player", "emote": ""},
			"%s stressed and tired lies by the player" % id
		)


func test_homecoming_low_energy_row_beats_temperament() -> void:
	var data := _data()
	for id: String in TEMPERAMENTS + ["", "mystery"]:
		assert_eq(
			PuppyNeeds.homecoming(0.0, 30.0, id, data),
			{"pose": "lie_down", "place": "bed", "emote": "sleepy"},
			"%s energy 30" % id
		)
		assert_eq(PuppyNeeds.homecoming(49.0, 31.0, id, data)["pose"], "sit", "%s energy 31 sits" % id)


func test_homecoming_temperament_row_three() -> void:
	var data := _data()
	assert_eq(PuppyNeeds.homecoming(0.0, 100.0, "curious", data), {"pose": "sit", "place": "player", "emote": "curious"}, "curious")
	assert_eq(PuppyNeeds.homecoming(0.0, 100.0, "cautious", data), {"pose": "sit", "place": "player", "emote": "happy"}, "cautious")
	assert_eq(PuppyNeeds.homecoming(0.0, 100.0, "playful", data), {"pose": "sit", "place": "player", "emote": "happy"}, "playful")
	assert_eq(PuppyNeeds.homecoming(0.0, 100.0, "", data), {"pose": "sit", "place": "player", "emote": "happy"}, "empty")
	assert_eq(PuppyNeeds.homecoming(0.0, 100.0, "mystery", data), {"pose": "sit", "place": "player", "emote": "happy"}, "unknown")


func test_homecoming_uses_plain_thresholds_not_hysteresis() -> void:
	var data := _data()
	# 45 and 35 sit between the clear and trigger lines: a fresh decision, so neither row fires.
	assert_eq(PuppyNeeds.homecoming(45.0, 35.0, "playful", data)["pose"], "sit", "45/35 sits")

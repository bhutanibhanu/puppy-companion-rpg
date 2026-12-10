## home-actions T1: HomeSequences, the validated loader of data/opening/home_actions.json (and the later content checks on the real file).
extends "res://tests/test_case.gd"

const HomeSequences := preload("res://scripts/menus/home_sequences.gd")

const GOOD: String = "res://tests/fixtures/opening/home_actions_good.json"
const TMP_DIR: String = "user://home_actions_test"


func _loaded(path: String = GOOD) -> HomeSequences:
	var loader := HomeSequences.new()
	loader.load_file(path)
	return loader


## Writes `text` to a temp file and returns its path.
func _tmp(name: String, text: String) -> String:
	DirAccess.make_dir_recursive_absolute(TMP_DIR)
	var path: String = "%s/%s.json" % [TMP_DIR, name]
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
	return path


func _seq_json(step_json: String, extra: String = "") -> String:
	return '{"cap_s": 8.0, "sequences": {"s": {"ask": "a", "result": "r", "done_flag": "f", "variants": {"default": {"result_fact": "x", "steps": [%s]}}%s}}}' % [step_json, extra]


func test_the_good_fixture_loads_and_exposes_its_sequences() -> void:
	var loader := HomeSequences.new()
	assert_true(loader.load_file(GOOD))
	assert_eq(loader.get_errors().size(), 0)
	assert_eq(loader.get_ids(), ["demo"] as Array[String])
	assert_true(loader.has_sequence("demo"))
	assert_eq(loader.get_cap_s(), 8.0)
	assert_eq(loader.ids_for_ask("demo.ask"), ["demo"] as Array[String])


func test_variant_for_uses_the_temperament_variant_else_default() -> void:
	var loader := _loaded()
	assert_eq(loader.variant_for("demo", "cautious")["result_fact"], "ok_slow")
	assert_eq(loader.variant_for("demo", "playful")["result_fact"], "ok", "no own variant: default")
	assert_eq(loader.variant_for("demo", "")["result_fact"], "ok")
	assert_eq(loader.variant_for("nope", "cautious"), {})


func test_returned_records_are_copies() -> void:
	var loader := _loaded()
	var v: Dictionary = loader.variant_for("demo", "default")
	v["result_fact"] = "changed"
	assert_eq(loader.variant_for("demo", "default")["result_fact"], "ok")


func test_the_production_file_loads_clean() -> void:
	var loader := HomeSequences.new()
	assert_true(loader.load_file(), str(loader.get_errors()))


func test_a_missing_file_and_bad_json_fail_without_crashing_and_keep_nothing() -> void:
	var loader := HomeSequences.new()
	assert_false(loader.load_file("res://data/opening/does_not_exist.json"))
	assert_eq(loader.get_ids().size(), 0)
	assert_true(loader.get_errors().size() >= 1)
	assert_false(loader.load_file(_tmp("bad_json", "{not json")))
	assert_false(loader.load_file(_tmp("array_top", "[]")))
	assert_eq(loader.get_ids().size(), 0)


func test_a_failed_load_after_a_good_one_keeps_nothing() -> void:
	var loader := _loaded()
	assert_eq(loader.get_ids().size(), 1)
	assert_false(loader.load_file(_tmp("bad_after", _seq_json('{"op": "teleport"}'))))
	assert_eq(loader.get_ids().size(), 0, "no half-applied data")


func test_each_kind_of_bad_record_is_reported() -> void:
	var cases: Dictionary = {
		"unknown op": _seq_json('{"op": "teleport"}'),
		"wait zero": _seq_json('{"op": "wait", "s": 0}'),
		"bob px": _seq_json('{"op": "bob", "count": 2, "px": 9}'),
		"bob fractional px": _seq_json('{"op": "bob", "count": 2, "px": 1.5}'),
		"walk target": _seq_json('{"op": "walk", "who": "dog", "to": "mars"}'),
		"walk who": _seq_json('{"op": "walk", "who": "cat", "to": "player_side"}'),
		"toward 0": _seq_json('{"op": "walk", "who": "dog", "to": "toward_player:0"}'),
		"face target": _seq_json('{"op": "face", "who": "dog", "toward": "moon"}'),
		"pose": _seq_json('{"op": "pose", "pose": "fly"}'),
		"prop state": _seq_json('{"op": "prop", "name": "bowl", "state": "taken"}'),
		"sprite move target": _seq_json('{"op": "sprite", "name": "ball", "action": "move", "to": "x"}'),
		"sprite spawn at": _seq_json('{"op": "sprite", "name": "ball", "action": "spawn"}'),
		"preview": _seq_json('{"op": "preview", "on": "yes"}'),
		"mark id": _seq_json('{"op": "mark"}'),
		"empty steps": _seq_json(""),
		"cost over cap": _seq_json('{"op": "wait", "s": 7.0}'),
		"no default": '{"sequences": {"s": {"ask": "a", "result": "r", "done_flag": "f", "variants": {"cautious": {"result_fact": "x", "steps": [{"op": "hop"}]}}}}}',
		"unknown variant": _seq_json('{"op": "hop"}', ', "x": 1').replace('"default":', '"zany": {"result_fact": "x", "steps": [{"op": "hop"}]}, "default":'),
		"no result_fact": '{"sequences": {"s": {"ask": "a", "result": "r", "done_flag": "f", "variants": {"default": {"steps": [{"op": "hop"}]}}}}}',
		"no ask": '{"sequences": {"s": {"result": "r", "done_flag": "f", "variants": {"default": {"result_fact": "x", "steps": [{"op": "hop"}]}}}}}',
		"cap too small": '{"cap_s": 1.0, "sequences": {}}',
		"sequences not object": '{"sequences": []}',
	}
	for name: String in cases:
		var loader := HomeSequences.new()
		assert_false(loader.load_file(_tmp(name.replace(" ", "_"), str(cases[name]))), name)
		assert_true(loader.get_errors().size() >= 1, name)
		assert_eq(loader.get_ids().size(), 0, name + " keeps nothing")


## Round 3: the completion effects are plain `DialogueRules` effects in the order the result used to apply them: the done flag, the stat deltas, then each fact.
func test_effects_for_orders_the_done_flag_the_stats_then_the_facts() -> void:
	var loader := HomeSequences.new()
	assert_true(loader.load_file())
	var feed: Array = loader.effects_for("feed", loader.variant_for("feed", "curious"))
	assert_eq(feed, [{"set_flag": "day1.fed_puppy"}, {"stats": {"energy": 10.0, "bond": 2.0}}, {"set_flag": "home.fed.result", "value": "ate"}])
	var meet: Array = loader.effects_for("meet_kneel", loader.variant_for("meet_kneel", "cautious"))
	assert_eq(meet.size(), 4, "the done flag, the stats, the choice and the result fact")
	assert_eq(meet[0], {"set_flag": "day1.met_puppy"})
	assert_eq(meet[1], {"stats": {"bond": 2.0, "stress": -1.0}})
	assert_eq(meet[2], {"set_flag": "home.first_meeting.choice", "value": "kneel"})
	assert_eq(meet[3], {"set_flag": "home.first_meeting.result", "value": "hesitated_then_came"})
	var leash: Array = loader.effects_for("leash", loader.variant_for("leash", "default"))
	assert_eq(leash, [{"set_flag": "day1.has_leash"}, {"set_flag": "home.leash.result", "value": "clipped"}], "the leash has no stats")
	assert_eq(loader.effects_for("nope", {}), [], "an unknown sequence has no effects")


func test_a_bad_stats_entry_is_reported_and_keeps_nothing() -> void:
	for body: String in ['"stats": {"mood": 3}', '"stats": {"bond": "lots"}', '"stats": [1]']:
		var text: String = '{"cap_s": 8.0, "sequences": {"s": {"ask": "a", "result": "r", "done_flag": "f", "variants": {"default": {"result_fact": "x", %s, "steps": [{"op": "wait", "s": 0.5}]}}}}}' % body
		var loader := HomeSequences.new()
		assert_false(loader.load_file(_tmp("bad_stats", text)), body)
		assert_eq(loader.get_ids().size(), 0, "%s: nothing kept" % body)
		assert_true(loader.get_errors().size() > 0 and "stats" in loader.get_errors()[0], "%s: the message names stats" % body)


func test_the_declared_cost_counts_waits_bobs_and_jiggles() -> void:
	var steps: Array = [{"op": "wait", "s": 1.0}, {"op": "bob", "count": 3, "px": 2}, {"op": "jiggle", "count": 2}, {"op": "hop"}]
	assert_eq(snappedf(HomeSequences.declared_cost(steps), 0.001), 2.5)


func test_walk_target_tokens() -> void:
	for ok: String in ["player_side", "bowl_side", "toward_player:2", "away_from_player:1", "far_side", "ball", "step_back", "make_room", "origin"]:
		assert_true(HomeSequences.is_walk_target(ok), ok)
	for bad: String in ["", "toward_player:", "toward_player:x", "toward_player:9", "away_from_player:0", "player"]:
		assert_false(HomeSequences.is_walk_target(bad), bad)


class FakeDb:
	extends RefCounted
	var ids: Array = []

	func has(id: String) -> bool:
		return id in ids


func test_validate_against_a_dialogue_db_names_the_missing_ids() -> void:
	var loader := _loaded()
	var db := FakeDb.new()
	db.ids = ["demo.ask"]
	var problems: PackedStringArray = loader.validate_against(db)
	assert_eq(problems.size(), 1)
	assert_true(problems[0].contains("demo.result"))
	db.ids = ["demo.ask", "demo.result"]
	assert_eq(loader.validate_against(db).size(), 0)
	assert_true(loader.validate_against(null).size() >= 1)

## dialogue-m1 T6: the Day 1 home content in data/dialogue/house.json (design §6, A-008, A-009).
## Every test loads the real data with DialogueDB.load_default() and walks it on a fresh
## game_state.gd instance (never the GameState autoload), freed at the end.
extends "res://tests/test_case.gd"

const DialogueDB := preload("res://scripts/dialogue/dialogue_db.gd")
const DialogueRunner := preload("res://scripts/dialogue/dialogue_runner.gd")
const GameStateScript := preload("res://scripts/core/game_state.gd")
const PuppyState := preload("res://scripts/core/puppy_state.gd")
const HomeCommit := preload("res://tests/opening/home_commit.gd")

const HOUSE_PATH: String = "res://data/dialogue/house.json"
const HOUSE_IDS: Array[String] = [
	"house.food_bowl", "house.food_bowl_ate", "house.leash", "house.leash_clipped", "house.toy_basket", "house.toy_tug_played", "house.toy_ball_played", "house.bed", "house.bed_rested", "house.front_door.hint",
]
const TEMPERAMENTS: Array[String] = ["curious", "cautious", "playful"]
const FED: String = "day1.fed_puppy"
const LEASH: String = "day1.has_leash"
const PLAYED: String = "day1.played_with_puppy"
const RESTED: String = "day1.puppy_rested"
## A panel must fit the 480x270 dialogue box (about 3 lines of 60 characters).
const MAX_PANEL_CHARS: int = 110


# --- Helpers ---

func _db() -> DialogueDB:
	var db: DialogueDB = DialogueDB.load_default()
	assert_eq(db.get_errors(), PackedStringArray(), "data/dialogue loads with no errors")
	return db


## A fresh state with names set and every stat mid-range, so no provisional delta is clamped and
## any stat change shows up exactly.
func _state(temperament: String = "") -> Node:
	var gs: Node = GameStateScript.new()
	gs.puppy.name = "Biscuit"
	gs.player.name = "Sam"
	gs.puppy.temperament_id = temperament
	for stat: String in PuppyState.STATS:
		gs.puppy.set_stat(stat, 50.0)
	return gs


func _stats(gs: Node) -> Dictionary:
	var out: Dictionary = {}
	for stat: String in PuppyState.STATS:
		out[stat] = gs.puppy.get_stat(stat)
	return out


func _snapshot(gs: Node) -> Dictionary:
	return {"flags": gs.flags.duplicate(true), "stats": _stats(gs)}


## Advances through line nodes until a menu or the end. Returns the joined text seen.
func _advance_lines(r: DialogueRunner) -> String:
	var seen: PackedStringArray = []
	var guard: int = 0
	while not r.is_finished() and not r.is_choice() and guard < 64:
		seen.append_array(r.current()["text"])
		assert_true(r.advance())
		guard += 1
	return "\n".join(seen)


## Starts `id`, takes the visible choice at `pick` on every menu (advancing through lines), and
## walks to the end. Returns every text panel and node seen.
func _walk(r: DialogueRunner, id: String, pick: int = 0) -> Dictionary:
	assert_true(r.start(id), "start %s" % id)
	var text: PackedStringArray = []
	var guard: int = 0
	while not r.is_finished() and guard < 64:
		var view: Dictionary = r.current()
		text.append_array(view["text"])
		if r.is_choice():
			assert_true(r.choose(pick), "%s: choose %d at %s" % [id, pick, view["node"]])
		else:
			assert_true(r.advance())
		guard += 1
	assert_true(r.is_finished(), "%s finishes" % id)
	return {"text": "\n".join(text), "trail": r.get_trail()}


func _gain(before: Dictionary, after: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for stat: String in before:
		if after[stat] != before[stat]:
			out[stat] = after[stat] - before[stat]
	return out


# --- Loading ---

func test_house_loads_with_every_id() -> void:
	var db: DialogueDB = _db()
	for id: String in HOUSE_IDS:
		assert_true(db.has(id), "has %s" % id)
		assert_eq(db.get_source(id), HOUSE_PATH, "%s comes from house.json" % id)


func test_house_file_is_marked_provisional() -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(HOUSE_PATH))
	assert_true(data is Dictionary)
	assert_eq(data.get("_provisional"), true)
	assert_true(data.get("_note") is String and "OQ-G13" in data["_note"] and "A-009" in data["_note"],
			"the note points at the wording and balance questions")


func test_every_panel_fits_the_box() -> void:
	var db: DialogueDB = _db()
	for id: String in HOUSE_IDS:
		var nodes: Dictionary = db.get_dialogue(id)["nodes"]
		for node_id: String in nodes:
			var text: Variant = nodes[node_id].get("text", [])
			var panels: Array = [text] if text is String else text
			for panel: String in panels:
				assert_true(panel.length() <= MAX_PANEL_CHARS,
						"%s/%s panel is %d chars: %s" % [id, node_id, panel.length(), panel])


# --- Food bowl ---
# home-actions T5: the bowl dialogue is only the ASK (it records home.request = feed). The reward lives in
# the RESULT dialogue house.food_bowl_ate, which HomeActions plays once the sequence was shown.

const REQUEST: String = "home.request"
const BOWL_ASK: String = "house.food_bowl"
const BOWL_RESULT: String = "house.food_bowl_ate"


func test_bowl_fill_only_asks_and_the_result_sets_the_flag_and_stats() -> void:
	var gs: Node = _state("curious")
	var r := DialogueRunner.new(_db(), gs)
	var before: Dictionary = _stats(gs)
	assert_true(r.start(BOWL_ASK))
	assert_eq(r.current()["node"], "intro")
	assert_eq(r.current()["text"], PackedStringArray(["Biscuit's bowl is empty. The kibble bag sits right beside it."]),
			"{puppy} is substituted")
	_advance_lines(r)
	assert_true(r.is_choice())
	assert_eq(r.current()["choices"].map(func(c: Dictionary) -> String: return c["text"]),
			["Fill the bowl", "Not yet"])
	assert_true(r.current()["cancel_allowed"])
	assert_true(r.choose(0))
	assert_eq(gs.get_flag(REQUEST), "feed", "the ask records the request")
	assert_eq(gs.get_flag(FED), null, "the ask alone gives no reward")
	assert_eq(_gain(before, _stats(gs)), {}, "the ask alone changes no stat")
	_advance_lines(r)
	assert_true(r.is_finished())
	# The result text, played after the shown sequence, is text only (round 3): the reward (same flag, same numbers as before) is applied by the commit block.
	var r2 := DialogueRunner.new(_db(), gs)
	assert_true(r2.start(BOWL_RESULT))
	assert_eq(gs.get_flag(FED), null, "the result text writes nothing")
	assert_eq(_gain(before, _stats(gs)), {}, "and changes no stat")
	assert_true(HomeCommit.apply(gs, "feed"), "the commit block's effects")
	assert_eq(gs.get_flag(FED), true)
	assert_eq(gs.get_flag("home.fed.result"), "ate")
	assert_eq(_gain(before, _stats(gs)), {"energy": 10.0, "bond": 2.0})
	gs.free()


func test_bowl_result_on_fresh_stats_clamps_energy() -> void:
	var gs: Node = GameStateScript.new()
	var r := DialogueRunner.new(_db(), gs)
	var before: Dictionary = _stats(gs)
	_walk(r, BOWL_ASK, 0)
	assert_eq(gs.get_flag(FED), null, "asking alone does not feed")
	_walk(r, BOWL_RESULT)
	assert_eq(gs.get_flag(FED), null, "the result text writes nothing")
	HomeCommit.apply(gs, "feed")
	var after: Dictionary = _stats(gs)
	assert_eq(gs.get_flag(FED), true)
	assert_eq(after["bond"], before["bond"] + 2.0, "bond +2")
	assert_eq(after["energy"], minf(before["energy"] + 10.0, gs.puppy.get_max("energy")), "energy +10, clamped")
	gs.free()


func test_bowl_not_yet_changes_nothing() -> void:
	var gs: Node = _state("playful")
	var r := DialogueRunner.new(_db(), gs)
	var before: Dictionary = _snapshot(gs)
	_walk(r, BOWL_ASK, 1)
	assert_eq(r.get_trail(), PackedStringArray(["intro", "ask"]))
	assert_eq(_snapshot(gs), before, "not yet: no flag, no stat")
	gs.free()


func test_bowl_second_run_takes_the_fed_variant() -> void:
	var gs: Node = _state("cautious")
	var r := DialogueRunner.new(_db(), gs)
	_walk(r, BOWL_ASK, 0)
	_walk(r, BOWL_RESULT)
	HomeCommit.apply(gs, "feed")
	var before: Dictionary = _snapshot(gs)
	var walk: Dictionary = _walk(r, BOWL_ASK, 0)
	assert_eq(walk["trail"], PackedStringArray(["already_fed"]))
	assert_has(walk["text"], "already had breakfast")
	assert_eq(_snapshot(gs), before, "no stat or flag change the second time")
	gs.free()


func test_bowl_reaction_differs_by_temperament() -> void:
	var db: DialogueDB = _db()
	var trails: Dictionary = {}
	for temperament: String in TEMPERAMENTS + [""]:
		var gs: Node = _state(temperament)
		var r := DialogueRunner.new(db, gs)
		var walk: Dictionary = _walk(r, BOWL_RESULT)
		var trail: PackedStringArray = walk["trail"]
		trails[temperament] = trail[trail.size() - 1]
		gs.free()
	assert_eq(trails, {
		"curious": "curious", "cautious": "cautious", "playful": "playful", "": "ate",
	})
	var nodes: Dictionary = db.get_dialogue(BOWL_RESULT)["nodes"]
	var reactions: Dictionary = {}
	for temperament: String in TEMPERAMENTS:
		reactions[nodes[trails[temperament]]["text"]] = true
	assert_eq(reactions.size(), 3, "three temperaments, three different reaction lines")


# --- Leash ---

func test_leash_ask_records_the_request_and_the_result_is_text_only() -> void:
	var gs: Node = _state("playful")
	var r := DialogueRunner.new(_db(), gs)
	var before_stats: Dictionary = _stats(gs)
	var walk: Dictionary = _walk(r, "house.leash")
	assert_eq(walk["trail"], PackedStringArray(["take"]))
	assert_eq(gs.get_flag("home.request"), "leash", "the ask records the request")
	assert_eq(gs.get_flag(LEASH), null, "collecting is the commit block's (HomeActions), after the shown sequence")
	assert_eq(_stats(gs), before_stats, "taking the leash changes no stat")
	var result: Dictionary = _walk(DialogueRunner.new(_db(), gs), "house.leash_clipped")
	assert_eq(result["trail"], PackedStringArray(["clipped"]))
	assert_eq(gs.get_flag(LEASH), null, "the result writes nothing")
	assert_eq(_stats(gs), before_stats)
	gs.set_flag(LEASH, true)  # what the commit block did
	var before: Dictionary = _snapshot(gs)
	walk = _walk(r, "house.leash")
	assert_eq(walk["trail"], PackedStringArray(["already_have"]))
	assert_eq(_snapshot(gs), before)
	gs.free()


## Spec 09 (PD-4 Option A) settled OQ-G14: collecting the leash clips it onto the puppy at once, so the wording
## says so (opening-flow T11, owner-approved at checkpoint 1). Since home-actions that wording is the RESULT's (the sequence shows the line
## first). It still never says pocket or harness.
func test_leash_wording_says_it_clips_on_spec_09() -> void:
	var db: DialogueDB = _db()
	var clipped: String = str(db.get_dialogue("house.leash_clipped")["nodes"]["clipped"].get("text", "")).to_lower()
	assert_true("clip" in clipped and "collar" in clipped, "house.leash_clipped says it is clipped onto the collar: %s" % clipped)
	assert_true("clipped on" in str(db.get_dialogue("house.leash")["nodes"]["already_have"].get("text", "")).to_lower(), "house.leash/already_have says it is already clipped on")
	for id: String in ["house.leash", "house.leash_clipped"]:
		var nodes: Dictionary = db.get_dialogue(id)["nodes"]
		for node_id: String in nodes:
			var text: String = str(nodes[node_id].get("text", "")).to_lower()
			for word: String in ["pocket", "harness"]:
				assert_false(word in text, "%s/%s doesn't say %s" % [id, node_id, word])


# --- Toy basket (home-actions T8: the ask records the request, the result holds the reward) ---

const TOY_ASK: String = "house.toy_basket"
const TOYS: Array = [
	# pick, request, result id, stats, choice fact
	[0, "toy_tug", "house.toy_tug_played", {"bond": 3.0, "energy": -8.0}, "tug"],
	[1, "toy_ball", "house.toy_ball_played", {"bond": 2.0, "energy": -6.0, "stress": -2.0}, "ball"],
]


func test_toy_basket_asks_and_the_result_sets_the_flag_stats_and_facts() -> void:
	for row: Array in TOYS:
		var gs: Node = _state("curious")
		var r := DialogueRunner.new(_db(), gs)
		var before: Dictionary = _stats(gs)
		var walk: Dictionary = _walk(r, TOY_ASK, row[0])
		assert_eq(walk["trail"], PackedStringArray(["look", "ask", "tug" if row[0] == 0 else "ball"]))
		assert_eq(gs.get_flag(REQUEST), row[1], "the ask records the request")
		assert_eq(gs.get_flag(PLAYED), null, "the ask alone gives no flag")
		assert_eq(_gain(before, _stats(gs)), {}, "the ask alone changes no stat")
		var result := DialogueRunner.new(_db(), gs)
		assert_true(result.start(row[2]))
		assert_eq(gs.get_flag(PLAYED), null, "the result text writes nothing")
		assert_eq(_gain(before, _stats(gs)), {}, "and changes no stat")
		assert_true(HomeCommit.apply(gs, row[1]), "the commit block's effects")
		assert_eq(gs.get_flag(PLAYED), true)
		assert_eq(_gain(before, _stats(gs)), row[3], "the A-009 numbers")
		assert_eq(gs.get_flag("home.toy.choice"), row[4])
		assert_eq(gs.get_flag("home.toy.result"), "played")
		var snap: Dictionary = _snapshot(gs)
		walk = _walk(r, TOY_ASK, row[0])
		assert_eq(walk["trail"], PackedStringArray(["played"]), "repeat run takes the played variant and records no request")
		assert_eq(_snapshot(gs), snap, "no repeated reward")
		gs.free()


func test_toy_result_reaction_differs_by_temperament() -> void:
	var db: DialogueDB = _db()
	for row: Array in TOYS:
		var ends: Dictionary = {}
		for temperament: String in TEMPERAMENTS:
			var gs: Node = _state(temperament)
			var walk: Dictionary = _walk(DialogueRunner.new(db, gs), row[2])
			ends[walk["trail"][walk["trail"].size() - 1]] = true
			gs.free()
		assert_eq(ends.size(), 3, "%s: one reaction per temperament" % row[2])


func test_toy_texts_name_only_what_the_sprites_show() -> void:
	var db: DialogueDB = _db()
	for id: String in [TOY_ASK, "house.toy_tug_played", "house.toy_ball_played"]:
		var nodes: Dictionary = db.get_dialogue(id)["nodes"]
		for node_id: String in nodes:
			var words: PackedStringArray = str(nodes[node_id].get("text", "")).to_lower().replace(",", " ").replace(".", " ").split(" ", false)
			for word: String in ["rope", "duck", "squeaky", "growl", "pounces", "pounce", "racing", "race", "races", "shakes", "sniff", "sniffs", "noses", "tail"]:
				assert_false(word in words, "%s/%s doesn't say \"%s\"" % [id, node_id, word])


func test_toy_basket_leave_changes_nothing() -> void:
	var gs: Node = _state("playful")
	var r := DialogueRunner.new(_db(), gs)
	var before: Dictionary = _snapshot(gs)
	var walk: Dictionary = _walk(r, TOY_ASK, 2)
	assert_eq(walk["trail"], PackedStringArray(["look", "ask"]))
	assert_eq(_snapshot(gs), before)
	gs.free()


# --- Bed (home-actions T9: the ask records the request, the result holds the reward) ---

const BED_ASK: String = "house.bed"
const BED_RESULT: String = "house.bed_rested"


func test_bed_nap_asks_and_the_result_sets_the_flag_stats_and_fact() -> void:
	var gs: Node = _state("cautious")
	var r := DialogueRunner.new(_db(), gs)
	var before: Dictionary = _snapshot(gs)
	var walk: Dictionary = _walk(r, BED_ASK, 1)
	assert_eq(walk["trail"], PackedStringArray(["look", "ask"]))
	assert_eq(_snapshot(gs), before, "not now changes nothing")
	var before_stats: Dictionary = _stats(gs)
	walk = _walk(r, BED_ASK, 0)
	assert_eq(walk["trail"], PackedStringArray(["look", "ask", "nap"]))
	assert_has(walk["text"], "You point Biscuit to its bed")
	assert_eq(gs.get_flag(REQUEST), "rest", "the ask records the request")
	assert_eq(gs.get_flag(RESTED), null, "the ask alone gives no flag")
	assert_eq(_gain(before_stats, _stats(gs)), {}, "and no stat")
	walk = _walk(DialogueRunner.new(_db(), gs), BED_RESULT)
	assert_eq(walk["trail"], PackedStringArray(["rested", "cautious"]))
	assert_has(walk["text"], "turns around, lies down and falls asleep")
	assert_eq(gs.get_flag(RESTED), null, "the result text writes nothing")
	HomeCommit.apply(gs, "rest")
	assert_eq(gs.get_flag(RESTED), true)
	assert_eq(gs.get_flag("home.rest.result"), "rested")
	assert_eq(_gain(before_stats, _stats(gs)), {"energy": 15.0, "stress": -5.0})
	var snap: Dictionary = _snapshot(gs)
	walk = _walk(r, BED_ASK, 0)
	assert_eq(walk["trail"], PackedStringArray(["rested"]), "the repeat takes the rested variant and starts no run")
	assert_eq(_snapshot(gs), snap, "no repeated reward")
	gs.free()


func test_bed_result_reaction_differs_by_temperament_and_says_only_what_is_shown() -> void:
	var db: DialogueDB = _db()
	var ends: Dictionary = {}
	for temperament: String in TEMPERAMENTS:
		var gs: Node = _state(temperament)
		var walk: Dictionary = _walk(DialogueRunner.new(db, gs), BED_RESULT)
		ends[walk["trail"][walk["trail"].size() - 1]] = true
		gs.free()
	assert_eq(ends.size(), 3, "one reaction per temperament")
	for id: String in [BED_ASK, BED_RESULT]:
		var nodes: Dictionary = db.get_dialogue(id)["nodes"]
		for node_id: String in nodes:
			var words: PackedStringArray = str(nodes[node_id].get("text", "")).to_lower().replace(",", " ").replace(".", " ").split(" ", false)
			for word: String in ["circles", "circle", "snores", "snore", "kicks", "kick", "curls", "curl", "eye", "sigh"]:
				assert_false(word in words, "%s/%s doesn't say \"%s\"" % [id, node_id, word])


func test_bed_choice_text_uses_the_puppy_name() -> void:
	var gs: Node = _state()
	var r := DialogueRunner.new(_db(), gs)
	assert_true(r.start("house.bed"))
	_advance_lines(r)
	assert_eq(r.current()["choices"][0]["text"], "Let Biscuit nap")
	gs.free()


# --- Front-door hint ---

func test_door_hint_variants() -> void:
	var db: DialogueDB = _db()
	# [fed, leash, start node, words it must mention, words it must not]
	var cases: Array = [
		[false, false, "missing_both", ["breakfast", "leash"], []],
		[false, true, "missing_food", ["breakfast"], ["leash"]],
		[true, false, "missing_leash", ["leash"], ["breakfast"]],
		[true, true, "all_set", ["walk"], ["breakfast", "leash"]],
	]
	for row: Array in cases:
		var gs: Node = _state("curious")
		if row[0]:
			gs.set_flag(FED)
		if row[1]:
			gs.set_flag(LEASH)
		var before: Dictionary = _snapshot(gs)
		var r := DialogueRunner.new(db, gs)
		assert_true(r.start("house.front_door.hint"))
		assert_eq(r.current()["node"], row[2], "fed=%s leash=%s" % [row[0], row[1]])
		assert_false(r.is_choice(), "a hint is lines only")
		var text: String = _advance_lines(r).to_lower()
		assert_true(r.is_finished())
		assert_eq(r.get_trail(), PackedStringArray([row[2]]))
		for word: String in row[3]:
			assert_has(text, word, "%s mentions %s" % [row[2], word])
		for word: String in row[4]:
			assert_false(word in text, "%s doesn't mention %s" % [row[2], word])
		if row[2] != "missing_leash":
			assert_has(text, "biscuit", "%s names the puppy" % row[2])
		assert_eq(_snapshot(gs), before, "%s has no effects" % row[2])
		gs.free()


# --- Generic guards ---

## Round 3: every RESULT dialogue is text only. The completion effects (done flag, stat deltas, published facts) live in data/opening/home_actions.json and are
## applied by HomeActions' commit block one at a time with the run's game checked before each, so no dialogue effect can reach a replaced game.
func test_result_dialogues_are_text_only() -> void:
	var db: DialogueDB = _db()
	for id: String in ["house.food_bowl_ate", "house.leash_clipped", "house.toy_tug_played", "house.toy_ball_played", "house.bed_rested",
			"puppy.first_meeting_kneel", "puppy.first_meeting_call", "puppy.first_meeting_space"]:
		var nodes: Dictionary = db.get_dialogue(id)["nodes"]
		for node_id: String in nodes:
			assert_false((nodes[node_id] as Dictionary).has("effects"), "%s/%s has no effects (text only)" % [id, node_id])

## Every house dialogue, walked twice taking the first visible choice: the second run changes no
## puppy stat (rewarding paths are guarded by their day1.* flag variant).
func test_no_repeated_rewards() -> void:
	var db: DialogueDB = _db()
	for id: String in HOUSE_IDS:
		if id == BOWL_RESULT or id == "house.toy_tug_played" or id == "house.toy_ball_played" or id == "house.bed_rested":
			# A result dialogue is only played by HomeActions' commit block, never by the player: once-only comes from the ask's
			# `already_fed` / `played` variant (no run starts) and is pinned in tests/opening/test_home_feeding.gd and test_home_toy.gd.
			continue
		for temperament: String in TEMPERAMENTS:
			var gs: Node = _state(temperament)
			var r := DialogueRunner.new(db, gs)
			_walk(r, id, 0)
			var after_first: Dictionary = _stats(gs)
			_walk(r, id, 0)
			assert_eq(_stats(gs), after_first, "%s (%s): run 2 changes no stat" % [id, temperament])
			gs.free()


## Esc on every menu that allows it ends the dialogue with no flag or stat change.
func test_cancel_on_every_menu_changes_nothing() -> void:
	var db: DialogueDB = _db()
	var menus: int = 0
	for id: String in HOUSE_IDS:
		var gs: Node = _state("playful")
		var r := DialogueRunner.new(db, gs)
		var before: Dictionary = _snapshot(gs)
		assert_true(r.start(id))
		_advance_lines(r)
		if r.is_choice():
			menus += 1
			assert_true(r.current()["cancel_allowed"], "%s menu allows Esc" % id)
			assert_true(r.cancel(), "%s cancels" % id)
			assert_true(r.is_finished(), "%s ends on Esc" % id)
			assert_eq(_snapshot(gs), before, "%s: Esc changes nothing" % id)
		gs.free()
	assert_eq(menus, 3, "bowl, toy basket and bed have menus")

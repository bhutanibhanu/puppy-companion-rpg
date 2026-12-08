## npc-m4 T2-T3 (design §4): NpcPetting. The real rule file loads; malformed files are refused whole with errors naming
## the field; resolve() decides comfort from Stress and Confidence only (exact boundaries), temperament picks the emote;
## perform() records once and rewards once, only when the record is new; the `npc_petting` dialogue effect registers
## atomically and validates its body. Fresh GameState / Events instances only (no autoload is touched).
extends "res://tests/test_case.gd"

const NpcPetting := preload("res://scripts/npc/npc_petting.gd")
const NpcMemory := preload("res://scripts/npc/npc_memory.gd")
const DialogueRules := preload("res://scripts/dialogue/dialogue_rules.gd")
const GameStateScript := preload("res://scripts/core/game_state.gd")
const EventsScript := preload("res://scripts/core/events.gd")

const ID: String = "mrs_wilson"
const EVENT: String = "mrs_wilson_petting"
const TEMPERAMENTS: Array[String] = ["curious", "cautious", "playful"]

var _nodes: Array = []


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for n: Variant in _nodes:
			if is_instance_valid(n):
				(n as Node).free()


func _make(stress: float = 0.0, confidence: float = 50.0, temperament: String = "curious") -> Array:
	var state: Node = GameStateScript.new()
	var events: Node = EventsScript.new()
	_nodes.append(state)
	_nodes.append(events)
	state.puppy.set_stat("stress", stress)
	state.puppy.set_stat("confidence", confidence)
	state.puppy.set_stat("bond", 50.0)
	state.puppy.temperament_id = temperament
	return [NpcMemory.new(state, events), state]


func _real() -> NpcPetting:
	var p: NpcPetting = NpcPetting.load_default()
	assert_eq(p.get_errors(), PackedStringArray(), "the real petting rules load")
	return p


func _valid() -> Dictionary:
	return (JSON.parse_string(FileAccess.get_file_as_string("res://data/npcs/petting/mrs_wilson.json")) as Dictionary)


# --- Loading ---------------------------------------------------------------------------------------------------------

func test_the_real_file_loads() -> void:
	var p: NpcPetting = _real()
	assert_eq(p.list_ids(), PackedStringArray([ID]))
	assert_eq(p.get_event_id(ID), EVENT)
	assert_eq(p.get_choices(ID), PackedStringArray(["approach_slowly", "decline", "sniff_first"]))
	assert_eq(p.get_npc_rules(ID)["reward"], {"bond": 1.0, "confidence": 1.0}, "the approved ceiling")


func test_malformed_files_are_refused_whole() -> void:
	var cases: Array = [
		["reward", {"bond": 2}, "reward.bond"],
		["reward", {"stress": -1}, "reward: \"stress\""],
		["reward", {"social_comfort": 1}, "reward: \"social_comfort\""],
		["stress_uneasy_at", 150, "stress_uneasy_at"],
		["event_id", "", "event_id"],
		["npc", "Mrs Wilson", "npc must be"],
		["choices", {}, "choices must be"],
		["emotes", {"comfortable": {"curious": "happy"}, "uneasy": {"default": "uneasy"}}, "emotes.comfortable"],
		["emotes", {"comfortable": {"default": "wag"}, "uneasy": {"default": "uneasy"}}, "\"wag\""],
		["extra", 1, "unknown key \"extra\""],
	]
	for c: Array in cases:
		var data: Dictionary = _valid()
		data[c[0]] = c[1]
		var p: NpcPetting = NpcPetting.from_data(data, "case.json")
		assert_false(p.has(ID), "%s=%s is refused" % [c[0], c[1]])
		var joined: String = " | ".join(p.get_errors())
		assert_true(joined.contains(str(c[2])), "the error names %s: %s" % [c[2], joined])
	var bad_choices: Array = [
		[{"approach_slowly": {"min_confidence": 40, "comfortable": {"outcome": "x", "tone": "stressful", "tags": [],
				"familiarity": ""}, "uneasy": {"outcome": "y", "tone": "calm", "tags": [], "familiarity": ""}}}, "never stressful"],
		[{"decline": {"always": {"outcome": "d", "tone": "calm", "tags": ["Bad Tag"], "familiarity": ""}}}, "not snake_case"],
		[{"decline": {"always": {"outcome": "d", "tone": "calm", "tags": [], "familiarity": "friendly"}}}, "familiarity"],
		[{"decline": {"always": {"outcome": "d", "tone": "calm", "tags": [], "familiarity": ""}, "min_confidence": 1}},
				"no other key"],
		[{"approach_slowly": {"comfortable": {"outcome": "x", "tone": "calm", "tags": [], "familiarity": ""},
				"uneasy": {"outcome": "y", "tone": "calm", "tags": [], "familiarity": ""}}}, "min_confidence"],
	]
	for c: Array in bad_choices:
		var data: Dictionary = _valid()
		data["choices"] = c[0]
		var p: NpcPetting = NpcPetting.from_data(data, "mrs_wilson.json")
		assert_false(p.has(ID), "refused: %s" % c[1])
		assert_true(" | ".join(p.get_errors()).contains(c[1]), "the error says %s: %s" % [c[1], p.get_errors()])


func test_the_file_name_must_match_the_npc_and_a_missing_dir_is_an_error() -> void:
	var p: NpcPetting = NpcPetting.from_data(_valid(), "someone_else.json")
	assert_false(p.has(ID))
	assert_true(" | ".join(p.get_errors()).contains("file name"))
	var q: NpcPetting = NpcPetting.load_dir("res://no/such/dir/")
	assert_eq(q.list_ids(), PackedStringArray())
	assert_true(" | ".join(q.get_errors()).contains("not found"))


# --- resolve ---------------------------------------------------------------------------------------------------------

func test_comfort_comes_from_stress_and_confidence_with_exact_lines() -> void:
	var p: NpcPetting = _real()
	# [choice, stress, confidence, comfortable, outcome]
	var cases: Array = [
		["approach_slowly", 0.0, 50.0, true, "petted_slowly"],
		["approach_slowly", 49.9, 40.0, true, "petted_slowly"],
		["approach_slowly", 50.0, 100.0, false, "puppy_avoided_petting"],
		["approach_slowly", 0.0, 39.9, false, "puppy_avoided_petting"],
		["sniff_first", 0.0, 30.0, true, "petted_after_sniff"],
		["sniff_first", 0.0, 35.0, true, "petted_after_sniff"],
		["sniff_first", 0.0, 29.9, false, "puppy_avoided_petting"],
		["sniff_first", 80.0, 90.0, false, "puppy_avoided_petting"],
		["decline", 0.0, 100.0, false, "declined_politely"],
		["decline", 90.0, 0.0, false, "declined_politely"],
	]
	for c: Array in cases:
		var made: Array = _make(c[1], c[2])
		var r: Dictionary = p.resolve(ID, c[0], made[1].puppy)
		var label: String = "%s at stress %s confidence %s" % c.slice(0, 3)
		assert_eq(r["comfortable"], c[3], label)
		assert_eq(r["outcome"], c[4], label)
		assert_eq(r["event_id"], EVENT, label)
		assert_eq(r["reward"], {"bond": 1.0, "confidence": 1.0} if c[3] else {}, label + ": reward only when comfortable")
		assert_eq(r["interaction"]["event_id"], EVENT)
		assert_false(r["interaction"].has("concern"), label + ": never a concern")


func test_the_records_match_the_published_table() -> void:
	var p: NpcPetting = _real()
	var ok: Array = _make(0.0, 50.0)
	var low: Array = _make(0.0, 0.0)
	assert_eq(p.resolve(ID, "approach_slowly", ok[1].puppy)["interaction"], {"event_id": EVENT, "outcome": "petted_slowly",
			"tone": "positive", "tags": ["puppy_enjoyed_petting", "asked_to_go_slowly"], "familiarity": {ID: "comfortable"}})
	assert_eq(p.resolve(ID, "sniff_first", ok[1].puppy)["interaction"], {"event_id": EVENT, "outcome": "petted_after_sniff",
			"tone": "positive", "tags": ["puppy_enjoyed_petting", "let_puppy_sniff_first"], "familiarity": {ID: "comfortable"}})
	assert_eq(p.resolve(ID, "sniff_first", low[1].puppy)["interaction"], {"event_id": EVENT,
			"outcome": "puppy_avoided_petting", "tone": "calm", "tags": ["puppy_avoided_petting", "let_puppy_sniff_first"],
			"familiarity": {ID: "met"}})
	assert_eq(p.resolve(ID, "decline", ok[1].puppy)["interaction"], {"event_id": EVENT, "outcome": "declined_politely",
			"tone": "calm", "tags": ["petting_declined_politely"], "familiarity": {}})


func test_temperament_changes_the_emote_never_the_outcome() -> void:
	var p: NpcPetting = _real()
	var expected: Dictionary = {"curious": "curious", "cautious": "happy", "playful": "excited", "unknown_one": "happy",
			"": "happy"}
	for t: String in expected:
		for choice: String in ["approach_slowly", "sniff_first"]:
			var calm: Dictionary = p.resolve(ID, choice, _make(10.0, 45.0, t)[1].puppy)
			var tense: Dictionary = p.resolve(ID, choice, _make(70.0, 45.0, t)[1].puppy)
			assert_true(calm["comfortable"], "%s %s: same stats, same outcome" % [t, choice])
			assert_eq(calm["emote"], expected[t], "%s %s comfortable emote" % [t, choice])
			assert_false(tense["comfortable"], "%s %s: stressed" % [t, choice])
			assert_eq(tense["emote"], "uneasy", "%s %s uneasy emote" % [t, choice])
		assert_eq(p.resolve(ID, "decline", _make(0.0, 50.0, t)[1].puppy)["emote"], "", "%s: no emote on a decline" % t)


func test_unknown_inputs_resolve_to_nothing() -> void:
	var p: NpcPetting = _real()
	assert_eq(p.resolve("emma", "decline", null), {})
	assert_eq(p.resolve(ID, "hug", null), {})
	assert_false(p.resolve(ID, "approach_slowly", null)["comfortable"], "no puppy: not comfortable")


# --- perform ---------------------------------------------------------------------------------------------------------

func test_a_comfortable_petting_records_once_and_rewards_once() -> void:
	var p: NpcPetting = _real()
	var made: Array = _make(0.0, 50.0, "playful")
	var memory: NpcMemory = made[0]
	var state: Node = made[1]
	var shown: Array = []
	var presenter := func(r: Dictionary) -> void: shown.append(r["emote"])
	var first: Dictionary = p.perform(memory, state, ID, "approach_slowly", presenter)
	assert_true(first["ok"] and first["applied"])
	assert_eq(first["stats"], {"bond": 1.0, "confidence": 1.0})
	assert_eq(state.puppy.get_stat("bond"), 51.0)
	assert_eq(state.puppy.get_stat("confidence"), 51.0)
	assert_eq(shown, ["excited"], "presented once with the playful emote")
	var record: Dictionary = memory.get_record(ID)
	assert_eq(record["interactions"], 1)
	assert_eq(record["completed"], [EVENT])
	assert_eq(record["last_outcome"], {"id": "petted_slowly", "tone": "positive"})
	assert_eq(record["concerns"], {}, "no concern")
	assert_eq(memory.get_familiarity(ID, ID), "comfortable")
	# A replay, any choice: nothing more.
	for choice: String in ["approach_slowly", "sniff_first", "decline"]:
		var again: Dictionary = p.perform(memory, state, ID, choice, presenter)
		assert_true(again["ok"] and not again["applied"], "%s replay records nothing" % choice)
		assert_eq(again["stats"], {})
	assert_eq(state.puppy.get_stat("bond"), 51.0, "no second reward")
	assert_eq(state.puppy.get_stat("confidence"), 51.0)
	assert_eq(memory.get_record(ID)["interactions"], 1)
	assert_eq(memory.get_last_outcome(ID)["id"], "petted_slowly", "the first answer stands")
	assert_eq(shown.size(), 1, "never presented again")


func test_decline_and_an_uneasy_puppy_change_no_stat() -> void:
	var p: NpcPetting = _real()
	for c: Array in [["decline", 0.0, 50.0, "declined_politely", ""], ["approach_slowly", 60.0, 50.0,
			"puppy_avoided_petting", "met"], ["sniff_first", 0.0, 10.0, "puppy_avoided_petting", "met"]]:
		var made: Array = _make(c[1], c[2], "cautious")
		var memory: NpcMemory = made[0]
		var state: Node = made[1]
		var before: Dictionary = state.puppy.to_dict()
		var r: Dictionary = p.perform(memory, state, ID, c[0])
		assert_true(r["applied"], "%s recorded" % c[0])
		assert_eq(r["stats"], {}, "%s: no stat" % c[0])
		assert_eq(state.puppy.to_dict(), before, "%s: puppy unchanged" % c[0])
		assert_eq(memory.get_last_outcome(ID), {"id": c[3], "tone": "calm"})
		assert_eq(memory.get_concerns(ID), {}, "%s: a boundary, never a concern" % c[0])
		assert_eq(memory.get_familiarity(ID, ID), c[4] if not str(c[4]).is_empty() else "unfamiliar")


func test_reward_is_clamped_and_unknown_inputs_record_nothing() -> void:
	var p: NpcPetting = _real()
	var made: Array = _make(0.0, 100.0)
	made[1].puppy.set_stat("bond", 100.0)
	var r: Dictionary = p.perform(made[0], made[1], ID, "sniff_first")
	assert_true(r["applied"])
	assert_eq(r["stats"], {}, "already at the top: the actual change is nothing")
	var other: Array = _make()
	var bad: Dictionary = p.perform(other[0], other[1], ID, "hug")
	assert_eq(bad, {"ok": false, "applied": false, "stats": {}})
	assert_eq(other[0].get_record(ID).get("interactions", 0), 0, "nothing recorded")


# --- the dialogue effect ------------------------------------------------------------------------------------------

func test_the_effect_registers_atomically_and_applies_through_the_rules() -> void:
	var p: NpcPetting = _real()
	var made: Array = _make(0.0, 50.0)
	var rules: DialogueRules = DialogueRules.new()
	assert_false(NpcPetting.register(null, made[0], p))
	assert_false(NpcPetting.register(rules, null, p))
	assert_false(NpcPetting.register(rules, made[0], null))
	assert_true(NpcPetting.register(rules, made[0], p))
	assert_false(NpcPetting.register(rules, made[0], p), "a second registration is refused")
	assert_eq(rules.validate_effect({"npc_petting": {"npc": ID, "choice": "sniff_first"}}), PackedStringArray())
	for bad: Variant in [{"npc": "emma", "choice": "decline"}, {"npc": ID, "choice": "hug"}, {"npc": ID},
			{"npc": ID, "choice": "decline", "extra": 1}, "decline"]:
		assert_false(rules.validate_effect({"npc_petting": bad}).is_empty(), "invalid body %s" % [bad])
	var out: Dictionary = rules.apply({"npc_petting": {"npc": ID, "choice": "sniff_first"}}, made[1])
	assert_eq(out, {"npc_petting": "sniff_first", "npc": ID, "applied": true, "outcome": "petted_after_sniff"})
	assert_eq(made[1].puppy.get_stat("bond"), 51.0)
	var again: Dictionary = rules.apply({"npc_petting": {"npc": ID, "choice": "decline"}}, made[1])
	assert_false(again["applied"], "the scene is done")
	assert_eq(made[1].puppy.get_stat("bond"), 51.0)

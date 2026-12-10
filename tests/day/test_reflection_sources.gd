## ReflectionSources (day-flow T4): the sources dictionary of design §5 over a fresh (non-autoload)
## GameState, a real NpcMemory, small fakes for the NpcDB and for malformed memory records. Covers every
## missing and malformed source, the unknown tag, the exact shape, read-only behavior and a source scan.
extends "res://tests/test_case.gd"

const ReflectionSources := preload("res://scripts/day/reflection_sources.gd")
const Outing := preload("res://scripts/day/outing.gd")
const DayData := preload("res://scripts/day/day_data.gd")
const GameStateScript := preload("res://scripts/core/game_state.gd")
const EventsScript := preload("res://scripts/core/events.gd")
const NpcMemory := preload("res://scripts/npc/npc_memory.gd")

const TAGS_FLAG: String = "encounter.emma_cooper.tags"
const STATS: Array[String] = ["bond", "confidence", "social_comfort", "energy", "stress"]

var _nodes: Array[Node] = []


## An NpcDB stand-in: `has(id)` for the ids it was given.
class FakeDB:
	extends RefCounted
	var ids: Array[String] = []

	func has(id: String) -> bool:
		return id in ids


## A memory stand-in whose get_record returns whatever it was given (raw, possibly malformed).
class FakeMemory:
	extends RefCounted
	var records: Dictionary = {}
	var raw_for_all: Variant = null
	var use_raw: bool = false

	func get_record(id: String) -> Variant:
		if use_raw:
			return raw_for_all
		return records.get(id, {})


func _fresh_state() -> Node:
	var state: Node = GameStateScript.new()
	_nodes.append(state)
	state.puppy.name = "Biscuit"
	return state


func _free_nodes() -> void:
	for node: Node in _nodes:
		if is_instance_valid(node):
			node.free()
	_nodes.clear()


func _db(ids: Array[String] = ["emma"]) -> FakeDB:
	var db := FakeDB.new()
	db.ids = ids
	return db


func _data() -> DayData:
	return DayData.load_default()


func _collect(state: Node, memory: Object = null, db: Object = null, home: String = "bed") -> Dictionary:
	return ReflectionSources.collect(state, memory, db, state.puppy, home, _data())


func _complete_encounter(state: Node, tags: Variant = null) -> void:
	state.record_encounter(Outing.ENCOUNTER_ID, "positive_greeting")
	if tags != null:
		state.set_flag(TAGS_FLAG, tags)


func _real_memory(state: Node) -> NpcMemory:
	var events: Node = EventsScript.new()
	_nodes.append(events)
	return NpcMemory.new(state, events)


func _interaction(event_id: String, outcome: String, tone: String, familiarity: Dictionary) -> Dictionary:
	return {"event_id": event_id, "outcome": outcome, "tone": tone, "tags": ["emma_greeted"], "familiarity": familiarity}


# --- shape ---

func test_shape_and_key_set_exactly() -> void:
	var state := _fresh_state()
	var out: Dictionary = _collect(state, _real_memory(state), _db(["emma", "mrs_wilson"]))
	var top: Array = out.keys()
	top.sort()
	assert_eq(top, ["encounter", "home_details", "home_facts", "npcs", "puppy", "walk"])
	var puppy_keys: Array = out["puppy"].keys()
	puppy_keys.sort()
	assert_eq(puppy_keys, ["deltas", "has_snapshot", "home", "name"])
	var enc_keys: Array = out["encounter"].keys()
	enc_keys.sort()
	assert_eq(enc_keys, ["completed", "outcome", "tags"])
	var walk_keys: Array = out["walk"].keys()
	walk_keys.sort()
	assert_eq(walk_keys, ["arrived_park", "discovered"])
	var npc_ids: Array = out["npcs"].keys()
	npc_ids.sort()
	assert_eq(npc_ids, ["emma", "mrs_wilson"])
	for id: String in npc_ids:
		var npc_keys: Array = out["npcs"][id].keys()
		npc_keys.sort()
		assert_eq(npc_keys, ["exists", "familiarity", "last_outcome", "met", "relationship", "tags"])
	assert_false(out["puppy"].has("temperament"))
	assert_false(str(out).contains("temperament"))
	_free_nodes()


func test_untouched_session_reads_as_empty() -> void:
	var state := _fresh_state()
	var out: Dictionary = _collect(state, _real_memory(state), _db(["emma"]))
	assert_eq(out["puppy"]["name"], "Biscuit")
	assert_false(out["puppy"]["has_snapshot"])
	assert_eq(out["puppy"]["deltas"], {})
	assert_eq(out["puppy"]["home"], "bed")
	assert_false(out["encounter"]["completed"])
	assert_eq(out["encounter"]["outcome"], "")
	assert_eq(out["encounter"]["tags"], [])
	assert_eq(out["walk"]["discovered"], [])
	assert_false(out["walk"]["arrived_park"])
	_free_nodes()


# --- puppy: snapshot, deltas, home ---

func test_snapshot_gives_deltas() -> void:
	var state := _fresh_state()
	state.puppy.set_stat("stress", 20.0)
	state.set_flag(Outing.SNAPSHOT_FLAG, Outing.take_snapshot(state.puppy))
	state.puppy.set_stat("bond", state.puppy.get_stat("bond") + 5.0)
	state.puppy.set_stat("stress", 18.0)
	var out: Dictionary = _collect(state)
	assert_true(out["puppy"]["has_snapshot"])
	var deltas: Dictionary = out["puppy"]["deltas"]
	assert_eq(deltas.size(), 5)
	for stat: String in STATS:
		assert_has(deltas, stat)
	assert_eq(deltas["bond"], 5.0)
	assert_eq(deltas["stress"], -2.0)
	assert_eq(deltas["energy"], 0.0)
	_free_nodes()


func test_no_snapshot_flag() -> void:
	var state := _fresh_state()
	var out: Dictionary = _collect(state)
	assert_false(out["puppy"]["has_snapshot"])
	assert_eq(out["puppy"]["deltas"], {})
	_free_nodes()


func test_no_puppy_at_all_gives_an_empty_name_and_no_deltas() -> void:
	var state := _fresh_state()
	state.set_flag(Outing.SNAPSHOT_FLAG, {"bond": 1.0})
	var out: Dictionary = ReflectionSources.collect(state, null, null, null, "bed", _data())
	assert_eq(out["puppy"]["name"], "", "no puppy, no name (and no crash)")
	assert_eq(out["puppy"]["deltas"], {}, "no puppy, nothing to compare with the snapshot")
	_free_nodes()


func test_snapshot_flag_is_a_string() -> void:
	var state := _fresh_state()
	state.set_flag(Outing.SNAPSHOT_FLAG, "not a snapshot")
	var out: Dictionary = _collect(state)
	assert_false(out["puppy"]["has_snapshot"])
	assert_eq(out["puppy"]["deltas"], {})
	_free_nodes()


func test_snapshot_missing_a_stat_or_with_a_non_number() -> void:
	var state := _fresh_state()
	var snap: Dictionary = Outing.take_snapshot(state.puppy)
	snap.erase("energy")
	state.set_flag(Outing.SNAPSHOT_FLAG, snap)
	assert_false(_collect(state)["puppy"]["has_snapshot"])
	snap = Outing.take_snapshot(state.puppy)
	snap["stress"] = "high"
	state.set_flag(Outing.SNAPSHOT_FLAG, snap)
	var out: Dictionary = _collect(state)
	assert_false(out["puppy"]["has_snapshot"])
	assert_eq(out["puppy"]["deltas"], {})
	_free_nodes()


func test_home_normalization() -> void:
	var state := _fresh_state()
	for home: String in ["bed", "beside", "sit", "none"]:
		assert_eq(_collect(state, null, null, home)["puppy"]["home"], home)
	for bad: String in ["", "couch", "BED", "lie_down", " bed"]:
		assert_eq(_collect(state, null, null, bad)["puppy"]["home"], "none", "home '%s'" % bad)
	_free_nodes()


func test_puppy_null_uses_the_game_state_puppy() -> void:
	var state := _fresh_state()
	var out: Dictionary = ReflectionSources.collect(state, null, null, null, "sit", _data())
	assert_eq(out["puppy"]["name"], GameState.puppy.name)
	assert_eq(out["puppy"]["home"], "sit")
	assert_false(out["puppy"]["has_snapshot"])
	# A valid snapshot is read against the GameState puppy when puppy is null.
	state.set_flag(Outing.SNAPSHOT_FLAG, Outing.take_snapshot(GameState.puppy))
	var again: Dictionary = ReflectionSources.collect(state, null, null, null, "sit", _data())
	assert_true(again["puppy"]["has_snapshot"])
	assert_eq(again["puppy"]["deltas"]["bond"], 0.0)
	_free_nodes()


# --- encounter ---

func test_encounter_completed_with_outcome_and_tags() -> void:
	var state := _fresh_state()
	_complete_encounter(state, ["emma_greeted", "calm_approach"])
	var enc: Dictionary = _collect(state)["encounter"]
	assert_true(enc["completed"])
	assert_eq(enc["outcome"], "positive_greeting")
	assert_eq(enc["tags"], ["emma_greeted", "calm_approach"])
	_free_nodes()


func test_no_tags_flag() -> void:
	var state := _fresh_state()
	_complete_encounter(state)
	var enc: Dictionary = _collect(state)["encounter"]
	assert_true(enc["completed"])
	assert_eq(enc["tags"], [])
	_free_nodes()


func test_tags_flag_not_an_array() -> void:
	var state := _fresh_state()
	_complete_encounter(state)
	for bad: Variant in ["emma_greeted", 5, true, {"a": 1}, null]:
		state.set_flag(TAGS_FLAG, bad)
		var enc: Dictionary = _collect(state)["encounter"]
		assert_true(enc["completed"])
		assert_eq(enc["tags"], [], "flag %s" % str(bad))
	_free_nodes()


func test_tag_that_is_not_a_string_is_dropped_and_duplicates_removed() -> void:
	var state := _fresh_state()
	_complete_encounter(state, ["a_tag", 5, null, "b_tag", ["c"], "a_tag", {"x": 1}, 1.5, "c_tag"])
	assert_eq(_collect(state)["encounter"]["tags"], ["a_tag", "b_tag", "c_tag"])
	_free_nodes()


func test_unknown_tag_is_kept() -> void:
	var state := _fresh_state()
	_complete_encounter(state, ["totally_unknown_tag", "emma_greeted"])
	assert_eq(_collect(state)["encounter"]["tags"], ["totally_unknown_tag", "emma_greeted"])
	_free_nodes()


func test_tags_ignored_when_the_encounter_is_not_completed() -> void:
	var state := _fresh_state()
	state.set_flag(TAGS_FLAG, ["emma_greeted"])
	var enc: Dictionary = _collect(state)["encounter"]
	assert_false(enc["completed"])
	assert_eq(enc["tags"], [])
	# An incomplete record is not completed either.
	state.encounters[Outing.ENCOUNTER_ID] = {"outcome": "x", "completed": false}
	enc = _collect(state)["encounter"]
	assert_false(enc["completed"])
	assert_eq(enc["tags"], [])
	_free_nodes()


func test_outcome_that_is_not_a_string_reads_as_empty() -> void:
	var state := _fresh_state()
	state.encounters[Outing.ENCOUNTER_ID] = {"outcome": 7, "completed": true}
	var enc: Dictionary = _collect(state)["encounter"]
	assert_true(enc["completed"])
	assert_eq(enc["outcome"], "")
	state.encounters[Outing.ENCOUNTER_ID] = {"completed": true}
	assert_eq(_collect(state)["encounter"]["outcome"], "")
	_free_nodes()


# --- walk ---

func test_walk_flags() -> void:
	var state := _fresh_state()
	state.set_flag("walk.arrived_park", true)
	state.set_flag("walk.discovered.cat", true)
	state.set_flag("walk.discovered.frog", true)
	var walk: Dictionary = _collect(state)["walk"]
	assert_true(walk["arrived_park"])
	# The order is the order of data.get_discoveries(), not the order the flags were set.
	assert_eq(walk["discovered"], ["cat", "frog"])
	_free_nodes()


func test_walk_flags_that_are_not_bool_true() -> void:
	var state := _fresh_state()
	state.set_flag("walk.arrived_park", "true")
	state.set_flag("walk.discovered.cat", "true")
	state.set_flag("walk.discovered.frog", 1)
	state.set_flag("walk.discovered.bunny", false)
	state.set_flag("walk.discovered.hedgehog", true)
	state.set_flag("walk.discovered.not_in_data", true)
	var walk: Dictionary = _collect(state)["walk"]
	assert_false(walk["arrived_park"])
	assert_eq(walk["discovered"], ["hedgehog"])
	_free_nodes()


func test_data_null_uses_an_empty_default_data() -> void:
	var state := _fresh_state()
	state.set_flag("walk.discovered.cat", true)
	var out: Dictionary = ReflectionSources.collect(state, null, null, state.puppy, "bed", null)
	assert_eq(out["walk"]["discovered"], [])
	assert_eq(out["npcs"], {})
	_free_nodes()


# --- npcs ---

func test_no_mrs_wilson_in_db_or_memory() -> void:
	var state := _fresh_state()
	var memory := _real_memory(state)
	var npcs: Dictionary = _collect(state, memory, _db(["emma"]))["npcs"]
	assert_eq(npcs.size(), 2)
	assert_true(npcs["emma"]["exists"])
	assert_false(npcs["mrs_wilson"]["exists"])
	assert_false(npcs["mrs_wilson"]["met"])
	assert_eq(npcs["mrs_wilson"]["relationship"], "stranger")
	assert_eq(npcs["mrs_wilson"]["tags"], [])
	assert_eq(npcs["mrs_wilson"]["last_outcome"], {"id": "", "tone": ""})
	assert_eq(npcs["mrs_wilson"]["familiarity"], {})
	# Reading never creates a record.
	assert_false(state.npcs.has("mrs_wilson"))
	assert_false(state.npcs.has("emma"))
	_free_nodes()


func test_memory_null_every_npc_not_met() -> void:
	var state := _fresh_state()
	var npcs: Dictionary = _collect(state, null, _db(["emma", "mrs_wilson"]))["npcs"]
	for id: String in ["emma", "mrs_wilson"]:
		assert_true(npcs[id]["exists"])
		assert_false(npcs[id]["met"])
		assert_eq(npcs[id]["relationship"], "stranger")
		assert_eq(npcs[id]["tags"], [])
		assert_eq(npcs[id]["last_outcome"], {"id": "", "tone": ""})
		assert_eq(npcs[id]["familiarity"], {})
	_free_nodes()


func test_npc_db_null_no_npc_exists() -> void:
	var state := _fresh_state()
	var memory := _real_memory(state)
	assert_true(memory.record_met("emma"))
	var npcs: Dictionary = _collect(state, memory, null)["npcs"]
	assert_false(npcs["emma"]["exists"])
	assert_false(npcs["mrs_wilson"]["exists"])
	# The record is still read: met is a memory fact, not an existence fact.
	assert_true(npcs["emma"]["met"])
	_free_nodes()


func test_record_missing_a_field() -> void:
	var state := _fresh_state()
	var memory := FakeMemory.new()
	memory.records["emma"] = {"met": true}
	var emma: Dictionary = _collect(state, memory, _db())["npcs"]["emma"]
	assert_true(emma["met"])
	assert_eq(emma["relationship"], "stranger")
	assert_eq(emma["tags"], [])
	assert_eq(emma["last_outcome"], {"id": "", "tone": ""})
	assert_eq(emma["familiarity"], {})
	memory.records["emma"] = {"relationship": "familiar", "tags": ["met_player"]}
	emma = _collect(state, memory, _db())["npcs"]["emma"]
	assert_false(emma["met"])
	assert_eq(emma["relationship"], "familiar")
	assert_eq(emma["tags"], ["met_player"])
	_free_nodes()


func test_record_with_wrong_types() -> void:
	var state := _fresh_state()
	var memory := FakeMemory.new()
	memory.records["emma"] = {
		"met": "true",
		"relationship": 3,
		"tags": "met_player",
		"last_outcome": "positive_greeting",
		"familiarity": ["emma"],
	}
	var emma: Dictionary = _collect(state, memory, _db())["npcs"]["emma"]
	assert_false(emma["met"])
	assert_eq(emma["relationship"], "stranger")
	assert_eq(emma["tags"], [])
	assert_eq(emma["last_outcome"], {"id": "", "tone": ""})
	assert_eq(emma["familiarity"], {})
	memory.records["emma"] = {
		"met": 1,
		"tags": ["a", 2, "a", null, "b"],
		"last_outcome": {"id": 5, "tone": "calm"},
		"familiarity": {"emma": "met", "cooper": 4, 7: "met"},
	}
	emma = _collect(state, memory, _db())["npcs"]["emma"]
	assert_false(emma["met"])
	assert_eq(emma["tags"], ["a", "b"])
	assert_eq(emma["last_outcome"], {"id": "", "tone": ""})
	assert_eq(emma["familiarity"], {"emma": "met"})
	_free_nodes()


func test_get_record_returning_a_non_dictionary() -> void:
	var state := _fresh_state()
	var memory := FakeMemory.new()
	memory.use_raw = true
	for raw: Variant in [null, "record", 4, [1, 2]]:
		memory.raw_for_all = raw
		var npcs: Dictionary = _collect(state, memory, _db())["npcs"]
		assert_eq(npcs.size(), 2)
		assert_false(npcs["emma"]["met"])
		assert_eq(npcs["emma"]["relationship"], "stranger")
	_free_nodes()


# --- npc-m3 shaped fixture, through a real NpcMemory ---

func _emma_familiarity_after(outcome: String, tone: String, familiarity: Dictionary) -> Dictionary:
	var state := _fresh_state()
	var memory := _real_memory(state)
	assert_true(memory.record_interaction("emma", _interaction("ev_%s" % outcome, outcome, tone, familiarity)))
	var emma: Dictionary = _collect(state, memory, _db())["npcs"]["emma"]
	_free_nodes()
	return emma


func test_familiarity_comfortable_after_positive_greeting() -> void:
	var emma: Dictionary = _emma_familiarity_after("POSITIVE_GREETING", "positive", {"emma": "comfortable", "cooper": "comfortable"})
	assert_eq(emma["familiarity"], {"emma": "comfortable", "cooper": "comfortable"})
	assert_true(emma["met"])
	assert_true(emma["exists"])
	assert_eq(emma["relationship"], "acquaintance")
	assert_eq(emma["tags"], ["met_player", "emma_greeted"])
	assert_eq(emma["last_outcome"], {"id": "POSITIVE_GREETING", "tone": "positive"})


func test_familiarity_met_after_the_other_outcomes() -> void:
	for outcome: Array in [
		["CALM_OBSERVATION", "calm"],
		["SUCCESSFUL_INTERVENTION", "positive"],
		["OVERWHELMED", "stressful"],
	]:
		var emma: Dictionary = _emma_familiarity_after(outcome[0], outcome[1], {"emma": "met", "cooper": "met"})
		assert_eq(emma["familiarity"], {"emma": "met", "cooper": "met"}, outcome[0])
		assert_eq(emma["last_outcome"], {"id": outcome[0], "tone": outcome[1]}, outcome[0])


func test_familiarity_empty_after_declined() -> void:
	var emma: Dictionary = _emma_familiarity_after("DECLINED", "calm", {})
	assert_eq(emma["familiarity"], {})
	assert_true(emma["met"])
	assert_eq(emma["last_outcome"], {"id": "DECLINED", "tone": "calm"})


# --- read only ---

func test_collect_never_changes_the_state_or_the_memory() -> void:
	var state := _fresh_state()
	var memory := _real_memory(state)
	memory.record_interaction("emma", _interaction("ev1", "POSITIVE_GREETING", "positive", {"emma": "comfortable"}))
	_complete_encounter(state, ["emma_greeted", 5])
	state.set_flag(Outing.SNAPSHOT_FLAG, Outing.take_snapshot(state.puppy))
	state.set_flag("walk.discovered.cat", true)
	state.set_flag("walk.arrived_park", "yes")
	var state_before: Dictionary = state.to_dict()
	var errors_before: PackedStringArray = memory.get_errors()
	var first: Dictionary = _collect(state, memory, _db(["emma"]))
	var second: Dictionary = _collect(state, memory, _db(["emma"]))
	assert_eq(state.to_dict(), state_before)
	assert_eq(memory.get_errors(), errors_before)
	assert_false(state.npcs.has("mrs_wilson"))
	assert_eq(first, second)
	# Mutating the result does not reach the stored record.
	first["npcs"]["emma"]["familiarity"]["emma"] = "unfamiliar"
	first["npcs"]["emma"]["tags"].append("injected")
	first["encounter"]["tags"].append("injected")
	assert_eq(state.to_dict(), state_before)
	_free_nodes()


# --- source scan ---

func test_source_does_not_reference_encounter_scripts() -> void:
	var text: String = FileAccess.get_file_as_string("res://scripts/day/reflection_sources.gd")
	assert_false(text.is_empty())
	for forbidden: String in ["EncounterController", "EncounterRules", "EncounterDirector", "scripts/encounter"]:
		assert_false(text.contains(forbidden), forbidden)

## ReflectionSources (day-flow T4): builds the ONE sources dictionary the reflection reads (design §5)
## from the published sources only, and never raises on a missing or malformed one. RefCounted with
## static functions and constants only: no node, no RNG, deterministic. It only READS: it never writes
## to the state, the memory or an NPC record (a missing record reads as "not met" and is not created).
##
## `collect(state, memory, npc_db, puppy, home, data)`:
##   state    any object with `get_flag(id, default)`, `get_encounter(id)`, `is_encounter_completed(id)`
##            (the GameState autoload when null). The outing snapshot is read from the flag
##            Outing.SNAPSHOT_FLAG in it.
##   memory   an NpcMemory-like object (`get_record(id)` only). null = no NPC memory: every NPC is not met.
##   npc_db   an NpcDB-like object with `has(id)`. null = no NPC exists.
##   puppy    any object with `name` and `get_stat(stat)` (the GameState.puppy when null).
##   home     the already VERIFIED homecoming string. Anything not in DayData.HOMES becomes "none".
##   data     a DayData (get_npc_ids, get_discoveries); DayData.new() when null.
##
## Returned shape (design §5; no temperament key, a temperament never proves an action):
##   {"puppy":     {"name": String, "has_snapshot": bool, "deltas": {stat: float}, "home": String},
##    "encounter": {"completed": bool, "outcome": String, "tags": Array[String]},
##    "walk":      {"discovered": Array[String], "arrived_park": bool},
##    "npcs":      {npc_id: {"exists": bool, "met": bool, "relationship": String, "tags": Array[String],
##                           "last_outcome": {"id": String, "tone": String},
##                           "familiarity": {subject: level String}}},
##    "home_facts": {met, fed, played, rested, leash: bool},   (HomeFacts: what the five home flags PROVE, T1)
##    "home_details": {meeting_choice, meeting_result, fed_result, toy_choice, toy_result, rest_result, leash_result: String}}
##                    (HomeFacts.collect_details, T10: home-actions' completed-action facts, "" = no claim)
## Rules: a flag counts as true ONLY when it is exactly Bool true. `deltas` is {} and `has_snapshot` false
## unless the snapshot flag is a valid stats Dictionary (Outing.deltas). The encounter tags come from the
## flag `encounter.emma_cooper.tags` only when the encounter is completed: non-String entries are dropped,
## unknown tags are kept, order is kept, duplicates are removed; a flag that is not an Array gives [].
## `discovered` lists the ids of data.get_discoveries() in their order whose flag
## `walk.discovered.<id>` is true. `npcs` has one entry per id in data.get_npc_ids(), always present; wrong
## types in a record are normalized to the safe defaults, never raised.
##
## Reference it as `const ReflectionSources := preload("res://scripts/day/reflection_sources.gd")` (D-017).
extends RefCounted

const Outing := preload("res://scripts/day/outing.gd")
const DayData := preload("res://scripts/day/day_data.gd")
const HomeFacts := preload("res://scripts/day/home_facts.gd")

const TAGS_FLAG: String = "encounter.emma_cooper.tags"
const RELATIONSHIP_DEFAULT: String = "stranger"
const HOME_DEFAULT: String = "none"


static func collect(state: Object, memory: Object, npc_db: Object, puppy: Object, home: String, data: DayData) -> Dictionary:
	var s: Object = state if state != null else GameState
	var p: Object = puppy if puppy != null else GameState.puppy
	var d: DayData = data if data != null else DayData.new()
	var home_facts: Dictionary = HomeFacts.collect(s)
	return {
		"puppy": _puppy(s, p, home),
		"encounter": _encounter(s),
		"walk": _walk(s, d),
		"npcs": _npcs(memory, npc_db, d),
		"home_facts": home_facts,
		"home_details": HomeFacts.collect_details(home_facts, s),
	}


static func _puppy(state: Object, puppy: Object, home: String) -> Dictionary:
	var deltas: Dictionary = Outing.deltas(state.call("get_flag", Outing.SNAPSHOT_FLAG, null), puppy)
	var puppy_name: Variant = puppy.get("name") if puppy != null else ""
	return {
		"name": puppy_name if puppy_name is String else "",
		"has_snapshot": not deltas.is_empty(),
		"deltas": deltas,
		"home": home if home in DayData.HOMES else HOME_DEFAULT,
	}


static func _encounter(state: Object) -> Dictionary:
	var completed: bool = state.call("is_encounter_completed", Outing.ENCOUNTER_ID) == true
	var record: Variant = state.call("get_encounter", Outing.ENCOUNTER_ID)
	var outcome: Variant = record.get("outcome") if record is Dictionary else null
	var tags: Array[String] = []
	if completed:
		tags = _unique_strings(state.call("get_flag", TAGS_FLAG, null))
	return {
		"completed": completed,
		"outcome": outcome if outcome is String else "",
		"tags": tags,
	}


static func _walk(state: Object, data: DayData) -> Dictionary:
	var discovered: Array[String] = []
	for entry: Dictionary in data.get_discoveries():
		var id: Variant = entry.get("id")
		if id is String and _flag(state, Outing.DISCOVERED_PREFIX + id):
			discovered.append(id)
	return {
		"discovered": discovered,
		"arrived_park": _flag(state, Outing.ARRIVED_PARK_FLAG),
	}


static func _npcs(memory: Object, npc_db: Object, data: DayData) -> Dictionary:
	var out: Dictionary = {}
	for id: String in data.get_npc_ids():
		var record: Dictionary = {}
		if memory != null and memory.has_method("get_record"):
			var raw: Variant = memory.call("get_record", id)
			if raw is Dictionary:
				record = raw
		var entry: Dictionary = _npc_entry(record)
		entry["exists"] = npc_db != null and npc_db.has_method("has") and npc_db.call("has", id) == true
		out[id] = entry
	return out


## The record's fields with the safe default for each missing or wrong-typed one. Reads only.
static func _npc_entry(record: Dictionary) -> Dictionary:
	var met: Variant = record.get("met")
	var relationship: Variant = record.get("relationship")
	return {
		"exists": false,
		"met": typeof(met) == TYPE_BOOL and met == true,
		"relationship": relationship if relationship is String and not relationship.is_empty() else RELATIONSHIP_DEFAULT,
		"tags": _unique_strings(record.get("tags")),
		"last_outcome": _last_outcome(record.get("last_outcome")),
		"familiarity": _familiarity(record.get("familiarity")),
	}


static func _last_outcome(value: Variant) -> Dictionary:
	var out: Dictionary = {"id": "", "tone": ""}
	if value is Dictionary and value.get("id") is String and value.get("tone") is String:
		out["id"] = value["id"]
		out["tone"] = value["tone"]
	return out


static func _familiarity(value: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not value is Dictionary:
		return out
	for key: Variant in value:
		if key is String and value[key] is String:
			out[key] = value[key]
	return out


## The String entries of `value` (when it is an Array), in order, without duplicates.
static func _unique_strings(value: Variant) -> Array[String]:
	var out: Array[String] = []
	if not value is Array:
		return out
	for item: Variant in value:
		if item is String and not item in out:
			out.append(item)
	return out


static func _flag(state: Object, id: String) -> bool:
	var value: Variant = state.call("get_flag", id, false)
	return typeof(value) == TYPE_BOOL and value == true

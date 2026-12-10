## Coherent histories for the reflection tests (reflection-m2 T3, design §7.2). A helper, not a test file (the runner
## only runs `test_*.gd`). Everything here goes through the REAL game code: the encounter histories are driven through
## the real `EncounterSession` with the shipped tuning (`EncounterDB.load_default`), the outcome and tags come from
## the real `EncounterRules`, the records are written by the real `EncounterRules.complete`, `NpcEncounterMemory.sync`,
## `NpcMemory` and `NpcPetting`, and the sources are read by the real `ReflectionSources`. Nothing is written by hand
## except the home flags, the walk flags and the first-exit snapshot, which have no rules to drive here.
## Impossible tag combinations are NOT built here: the "never claims what is not proven" mutation checks make those
## by editing a coherent sources dictionary (claim_lint.gd, test_claim_lint.gd).
##
## Use: `var w := Fixtures.new()`, play and record things, `w.sources(...)`, and ALWAYS `w.free_all()` at the end of the
## test (the world holds two nodes). A script step is a String `"kind"` or `"kind:arg"` (see `play`).
extends RefCounted

const EncounterSession := preload("res://scripts/encounter/encounter_session.gd")
const EncounterRules := preload("res://scripts/encounter/encounter_rules.gd")
const EncounterDB := preload("res://scripts/encounter/encounter_db.gd")
const NpcEncounterMemory := preload("res://scripts/npc/npc_encounter_memory.gd")
const NpcMemory := preload("res://scripts/npc/npc_memory.gd")
const NpcPetting := preload("res://scripts/npc/npc_petting.gd")
const GameStateScript := preload("res://scripts/core/game_state.gd")
const EventsScript := preload("res://scripts/core/events.gd")
const Outing := preload("res://scripts/day/outing.gd")
const DayData := preload("res://scripts/day/day_data.gd")
const HomeFacts := preload("res://scripts/day/home_facts.gd")
const ReflectionSources := preload("res://scripts/day/reflection_sources.gd")
const ReflectionRules := preload("res://scripts/day/reflection_rules.gd")

const TAGS_FLAG: String = "encounter.emma_cooper.tags"
const WILSON: String = "mrs_wilson"
const EMMA: String = "emma"

## The puppy's stats when the encounter starts: tier 0 (calm), tier 1 (stress high) and tier 2 (stress high and
## confidence low), as in tests/encounter/test_session.gd.
const CALM: Dictionary = {"stress": 10, "confidence": 80, "social_comfort": 80, "energy": 80}
const UNEASY: Dictionary = {"stress": 60, "confidence": 80, "social_comfort": 80, "energy": 80}
const SHAKEN: Dictionary = {"stress": 60, "confidence": 30, "social_comfort": 80, "energy": 80}

## The five encounter histories every scenario test starts from, named for what the player did. Each is a list of
## steps; `stats` is the tier of the puppy. The outcome and tags a scenario produces are read from the real session
## (tests/day/test_reflection_truth.gd pins them, so a change in the encounter rules shows up there first).
##   talk              AVAILABLE -> CONVERSATION
##   observed          the player watched before deciding (history.observed_before_decision)
##   ask:experience|excited   one of the two optional questions
##   decide:greet|watch|decline
##   staged            the controller found a stage
##   zone:observation|approach|close   the player entered a zone (stats = the scenario's; "zone:approach:uneasy" names
##                     the puppy's tier at that moment: calm, uneasy or shaken)
##   menu              Space
##   act:<id>          a menu action (continue, give_room, ask_owner, end, say_hi, keep_watching, goodbye)
##   away              the player walked away
const SCENARIOS: Dictionary = {
	"greet_gradually": {"stats": CALM, "steps": ["talk", "decide:greet", "staged", "zone:approach", "act:continue", "zone:close", "act:continue"]},
	"asked_watched_then_greet": {"stats": CALM, "steps": ["observed", "talk", "ask:experience", "ask:excited", "decide:greet", "staged", "zone:approach", "act:continue", "zone:close", "act:continue"]},
	"watch_then_say_hi": {"stats": CALM, "steps": ["talk", "decide:watch", "staged", "menu", "act:say_hi", "zone:approach", "act:continue", "zone:close", "act:continue"]},
	"watch_then_end": {"stats": CALM, "steps": ["talk", "decide:watch", "staged", "menu", "act:end"]},
	"watch_then_leave": {"stats": CALM, "steps": ["talk", "decide:watch", "staged", "away"]},
	"greet_then_walk_away": {"stats": CALM, "steps": ["talk", "decide:greet", "staged", "away"]},
	"greet_then_end": {"stats": CALM, "steps": ["talk", "decide:greet", "staged", "menu", "act:end"]},
	"decline": {"stats": CALM, "steps": ["talk", "decide:decline"]},
	"asked_then_decline": {"stats": CALM, "steps": ["talk", "ask:experience", "decide:decline"]},
	"uneasy_give_room_then_leave": {"stats": UNEASY, "steps": ["talk", "decide:greet", "staged", "zone:approach", "act:give_room", "away"]},
	"uneasy_ask_owner_then_leave": {"stats": UNEASY, "steps": ["talk", "decide:greet", "staged", "zone:approach", "act:ask_owner", "away"]},
	"uneasy_end": {"stats": UNEASY, "steps": ["talk", "decide:greet", "staged", "zone:approach", "act:end"]},
	"uneasy_give_room_then_greet": {"stats": UNEASY, "steps": ["talk", "decide:greet", "staged", "zone:approach", "act:give_room", "zone:observation", "zone:close", "act:continue"]},
	"overwhelmed_walk_away": {"stats": UNEASY, "steps": ["talk", "decide:greet", "staged", "zone:approach", "act:continue", "zone:observation", "zone:approach", "act:continue", "zone:observation", "zone:approach", "act:continue", "away"]},
	"overwhelmed_give_room": {"stats": UNEASY, "steps": ["talk", "decide:greet", "staged", "zone:approach", "act:continue", "zone:observation", "zone:approach", "act:continue", "zone:observation", "zone:approach", "act:continue", "act:give_room", "away"]},
	"overwhelmed_ask_owner": {"stats": UNEASY, "steps": ["talk", "decide:greet", "staged", "zone:approach", "act:continue", "zone:observation", "zone:approach", "act:continue", "zone:observation", "zone:approach", "act:continue", "act:ask_owner", "away"]},
	"overwhelmed_end": {"stats": UNEASY, "steps": ["talk", "decide:greet", "staged", "zone:approach", "act:continue", "zone:observation", "zone:approach", "act:continue", "zone:observation", "zone:approach", "act:continue", "act:end"]},
	"overwhelmed_recovered_then_greet": {"stats": UNEASY, "steps": ["talk", "decide:greet", "staged", "zone:approach", "act:continue", "zone:observation", "zone:approach", "act:continue", "zone:observation", "zone:approach", "act:continue", "act:give_room", "zone:observation", "zone:close", "act:continue"]},
	"shaken_overwhelmed": {"stats": SHAKEN, "steps": ["talk", "decide:greet", "staged", "zone:approach", "act:continue", "zone:observation", "zone:approach", "act:continue", "away"]},
}

static var _db: EncounterDB = null

var state: Node = null
var events: Node = null
var memory: NpcMemory = null
var _stats_before: Dictionary = {}


func _init() -> void:
	state = GameStateScript.new()
	events = EventsScript.new()
	memory = NpcMemory.new(state, events)
	state.puppy.name = "Biscuit"


func free_all() -> void:
	if is_instance_valid(state):
		state.free()
	if is_instance_valid(events):
		events.free()


## An NpcDB-like stub: only `has(id)` is read by ReflectionSources.
class FakeDb extends RefCounted:
	func has(id: String) -> bool:
		return id == "mrs_wilson" or id == "emma"


static func database() -> EncounterDB:
	if _db == null:
		_db = EncounterDB.load_default()
	return _db


## A fresh session with the shipped tuning and the shipped tag vocabulary.
static func new_session(temperament: String = "curious") -> EncounterSession:
	var db: EncounterDB = database()
	var tuning: Dictionary = {
		"zones": db.get_tuning("zones"),
		"tiers": db.get_tuning("tiers"),
		"pressure": db.get_tuning("pressure"),
		"puppy_tiers": db.get_puppy_tiers(),
	}
	var session: EncounterSession = EncounterSession.new()
	session.setup(tuning, db.get_tags(), db.get_tuning("consequences"), temperament)
	return session


## Plays the steps through the real session. Returns {resolved, outcome, tags, history, recovered, session}.
## `trace` collects "step -> state" for a failing test's message.
static func play(steps: Array, stats: Dictionary = CALM, temperament: String = "curious") -> Dictionary:
	var session: EncounterSession = new_session(temperament)
	var trace: Array[String] = []
	for step: Variant in steps:
		var parts: PackedStringArray = str(step).split(":")
		var arg: String = parts[1] if parts.size() > 1 else ""
		match parts[0]:
			"talk":
				session.handle({"type": "talk_started"})
			"observed":
				session.handle({"type": "observed"})
			"ask":
				session.handle({"type": "asked", "which": arg})
			"decide":
				session.handle({"type": "decision", "choice": arg})
			"staged":
				session.handle({"type": "staged"})
			"zone":
				session.handle({"type": "zone", "zone": arg, "stats": stats, "has_room_behind": true})
			"menu":
				session.handle({"type": "menu_requested", "has_room_behind": true})
			"act":
				session.handle({"type": "action", "id": arg, "has_room_behind": true, "contact_possible": true})
			"away":
				session.handle({"type": "walked_away"})
		trace.append("%s -> %s" % [step, EncounterSession.state_name(session.get_state())])
	var resolved: bool = session.is_resolved()
	return {
		"resolved": resolved,
		"outcome": session.get_outcome(),
		"tags": session.get_tags(),
		"history": session.get_history(),
		"recovered": session.get_history().get("recovered", false) == true and session.get_history().get("limit_reached", false) == true,
		"session": session,
		"trace": trace,
	}


## Plays a named scenario of SCENARIOS.
static func scenario(name: String, temperament: String = "curious") -> Dictionary:
	var entry: Dictionary = SCENARIOS[name]
	return play(entry["steps"], entry["stats"], temperament)


## Writes a resolved result exactly as the controller and the NPC memory wiring do: the encounter record and the tags
## flag (EncounterRules.complete, with no stat change unless `with_effects`, so the first-exit comparison stays under the
## test's control; with it the session's REAL consequences for the outcome are applied, as the controller does), then
## Emma's record (NpcEncounterMemory.sync). False when the result was not resolved or was already recorded.
func record_encounter(result: Dictionary, with_effects: bool = false) -> bool:
	if result.get("resolved", false) != true:
		return false
	var deltas: Dictionary = (result["session"] as EncounterSession).get_consequences() if with_effects else {}
	var ok: bool = EncounterRules.complete(state, Outing.ENCOUNTER_ID, str(result["outcome"]), TAGS_FLAG, Array(result["tags"]), deltas)
	if ok:
		NpcEncounterMemory.sync(memory, state, EMMA, Outing.ENCOUNTER_ID)
	return ok


## Mrs. Wilson's conversation ended (the wiring's `met`); `choice` is "" (Esc, no answer), "approach_slowly",
## "sniff_first" or "decline". The petting outcome depends on the puppy's stress and confidence (npc-m4 rules).
func talk_to_wilson(choice: String = "", stress: float = 0.0, confidence: float = 50.0) -> Dictionary:
	var before_stress: float = state.puppy.get_stat("stress")
	var before_confidence: float = state.puppy.get_stat("confidence")
	state.puppy.set_stat("stress", stress)
	state.puppy.set_stat("confidence", confidence)
	memory.record_met(WILSON)
	var result: Dictionary = {}
	if not choice.is_empty():
		var petting: NpcPetting = NpcPetting.load_default()
		result = petting.perform(memory, state, WILSON, choice)
	state.puppy.set_stat("stress", before_stress)
	state.puppy.set_stat("confidence", before_confidence)
	return result


func set_home_facts(ids: Array) -> void:
	for id: String in ids:
		state.set_flag(HomeFacts.FLAGS[id], true)


## Writes home-actions' PUBLISHED completed-action facts the way its commit block does (T10): {detail id: value}, the ids of
## `HomeFacts.DETAIL_IDS` (meeting_choice, meeting_result, fed_result, toy_choice, toy_result, rest_result, leash_result).
func set_home_details(details: Dictionary) -> void:
	for id: String in details:
		state.set_flag(HomeFacts.DETAIL_FLAGS[id], details[id])


func find(ids: Array) -> void:
	for id: Variant in ids:
		state.set_flag(Outing.DISCOVERED_PREFIX + str(id), true)


func arrive_at_park() -> void:
	state.set_flag(Outing.ARRIVED_PARK_FLAG, true)


## Records the first-exit snapshot (every stat at 50) and moves the puppy by `moves` ({stat: amount}), so the deltas
## the reflection reads are exactly `moves` (a stat not named does not move).
func snapshot_and_move(moves: Dictionary) -> void:
	var snap: Dictionary = {}
	for stat: String in Outing.STATS:
		snap[stat] = 50.0
		state.puppy.set_stat(stat, 50.0)
	state.set_flag(Outing.SNAPSHOT_FLAG, snap)
	for stat: String in moves:
		state.puppy.set_stat(stat, 50.0 + float(moves[stat]))


## The sources dictionary ReflectionSources builds from this world (read-only).
func sources(data: DayData = null, home: String = "bed") -> Dictionary:
	var d: DayData = data if data != null else DayData.load_default()
	return ReflectionSources.collect(state, memory, FakeDb.new(), state.puppy, home, d)


## The pages (with explain) the real engine builds from this world.
func pages(data: DayData = null, home: String = "bed") -> Array[Dictionary]:
	var d: DayData = data if data != null else DayData.load_default()
	return ReflectionRules.build_pages(sources(d, home), d, true)


## {line id: text} for every line the pages show.
func lines(data: DayData = null, home: String = "bed") -> Dictionary:
	var out: Dictionary = {}
	for page: Dictionary in pages(data, home):
		for i: int in range(page["lines"].size()):
			out[page["explain"][i]["line"]] = page["lines"][i]
	return out

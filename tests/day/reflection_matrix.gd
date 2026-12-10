## The fixture matrix F1 to F17 of design §8, built from REAL histories (reflection-m2 T7, R9d2 conditions 4 and 7). A helper,
## not a test file. Every encounter is played through the real `EncounterSession` with the shipped tuning, its outcome,
## tags and consequences are recorded by the real `EncounterRules.complete` and `NpcEncounterMemory.sync`, Mrs. Wilson
## answers through her real `NpcPetting` and `NpcMemory`, and the text comes from the real `ReflectionSources` and
## `ReflectionRules` with the shipped `data/day/day.json`. Nothing here writes a sentence.
## Two renderings are generated and compared by tests/day/test_reflection_matrix.gd:
##   docs/features/reflection-m2/matrix.md        compact, every line with its id (the golden file)
##   docs/features/reflection-m2/card-samples.md  what the human wording review reads: what was recorded, then each page
## Regenerate both with REFLECTION_REGEN=1 in the environment of the test run. Fixture captures made from these histories
## are FIXTURE branches, not a normal MENU outing (R9d2 condition 6).
extends RefCounted

const Fixtures := preload("res://tests/day/reflection_fixtures.gd")
const DayData := preload("res://scripts/day/day_data.gd")
const ReflectionRules := preload("res://scripts/day/reflection_rules.gd")

const MATRIX_PATH: String = "res://docs/features/reflection-m2/matrix.md"
const SAMPLES_PATH: String = "res://docs/features/reflection-m2/card-samples.md"
const ALL_FACTS: Array = ["met", "fed", "played", "rested", "leash"]
const ALL_FINDS: Array = ["hedgehog", "cat", "duckling", "frog", "bunny"]
const SHORT_FACTS: Array = ["met", "fed", "leash"]

## id, title, and the history. `scenario` is a Fixtures.SCENARIOS name or "" (no encounter); `wilson` is [choice, stress,
## confidence] or [] (never met); `moves` is the first-exit snapshot (null: no snapshot) plus the real consequences
## of the encounter when `effects` is true.
const SPECS: Array[Dictionary] = [
	{"id": "F1", "title": "Comfortable greeting", "scenario": "asked_watched_then_greet", "wilson": ["sniff_first", 0.0, 80.0], "facts": ALL_FACTS, "finds": ["hedgehog", "cat"], "park": false, "snapshot": true, "effects": true, "home": "bed"},
	{"id": "F2", "title": "Hesitation, giving space", "scenario": "uneasy_give_room_then_leave", "wilson": ["approach_slowly", 70.0, 20.0], "facts": SHORT_FACTS, "finds": [], "park": false, "snapshot": true, "effects": true, "home": "beside"},
	{"id": "F3", "title": "Overwhelmed, not recovered", "scenario": "overwhelmed_walk_away", "wilson": [], "facts": SHORT_FACTS, "finds": [], "park": false, "snapshot": true, "effects": true, "home": "bed"},
	{"id": "F4", "title": "Overwhelm, then a recovery step", "scenario": "overwhelmed_ask_owner", "wilson": ["approach_slowly", 0.0, 80.0], "facts": ALL_FACTS, "finds": [], "park": false, "snapshot": true, "effects": true, "home": "beside"},
	{"id": "F5", "title": "Observation, declined Mrs. Wilson", "scenario": "watch_then_leave", "wilson": ["decline", 0.0, 50.0], "facts": SHORT_FACTS, "finds": [], "park": false, "snapshot": true, "effects": true, "home": "sit"},
	{"id": "F6", "title": "Declined the dogs; Mrs. Wilson only chatted", "scenario": "asked_then_decline", "wilson": ["", 0.0, 50.0], "facts": [], "finds": [], "park": false, "snapshot": true, "effects": true, "home": "bed"},
	{"id": "F7", "title": "Quiet outing, nothing visited", "scenario": "", "wilson": [], "facts": SHORT_FACTS, "finds": [], "park": false, "snapshot": true, "effects": false, "home": "bed"},
	{"id": "F8", "title": "Observation, then a greeting", "scenario": "watch_then_say_hi", "wilson": [], "facts": ["met", "fed"], "finds": [], "park": false, "snapshot": true, "effects": true, "home": "bed"},
	{"id": "F9", "title": "Ended early, no contact", "scenario": "greet_then_end", "wilson": [], "facts": [], "finds": [], "park": false, "snapshot": true, "effects": true, "home": "bed"},
	{"id": "F10", "title": "Overwhelm, recovery step, then a greeting", "scenario": "overwhelmed_recovered_then_greet", "wilson": ["sniff_first", 90.0, 90.0], "facts": ALL_FACTS, "finds": [], "park": false, "snapshot": true, "effects": true, "home": "beside"},
	{"id": "F11", "title": "Relief before the limit, then a greeting (relief then overwhelm is unreachable)", "scenario": "uneasy_give_room_then_greet", "wilson": ["", 0.0, 50.0], "facts": ["met"], "finds": [], "park": false, "snapshot": true, "effects": true, "home": "sit"},
	{"id": "F12", "title": "Overwhelm recovered by ending", "scenario": "overwhelmed_end", "wilson": ["decline", 0.0, 50.0], "facts": ["fed"], "finds": [], "park": false, "snapshot": true, "effects": true, "home": "bed"},
	{"id": "F13", "title": "Walked away, every surprise and the park", "scenario": "greet_then_walk_away", "wilson": ["sniff_first", 0.0, 80.0], "facts": ALL_FACTS, "finds": ALL_FINDS, "park": true, "snapshot": true, "effects": true, "home": "bed"},
	{"id": "F14", "title": "A puppy named Cooper", "scenario": "overwhelmed_walk_away", "wilson": ["approach_slowly", 0.0, 80.0], "facts": ALL_FACTS, "finds": ["cat"], "park": false, "snapshot": true, "effects": true, "home": "bed", "name": "Cooper"},
	{"id": "F15", "title": "Mrs. Wilson only, the park, a duckling", "scenario": "", "wilson": ["sniff_first", 0.0, 80.0], "facts": ["met", "leash"], "finds": ["duckling"], "park": true, "snapshot": true, "effects": false, "home": "none"},
	{"id": "F16", "title": "No snapshot", "scenario": "greet_gradually", "wilson": [], "facts": [], "finds": [], "park": false, "snapshot": false, "effects": false, "home": "bed"},
	{"id": "F17a", "title": "Name hazard: Bond", "scenario": "greet_gradually", "wilson": ["sniff_first", 0.0, 80.0], "facts": ["met"], "finds": ["cat"], "park": false, "snapshot": true, "effects": true, "home": "bed", "name": "Bond"},
	{"id": "F17b", "title": "Name hazard: R2D2", "scenario": "overwhelmed_give_room", "wilson": ["approach_slowly", 70.0, 20.0], "facts": ["fed"], "finds": [], "park": false, "snapshot": true, "effects": true, "home": "bed", "name": "R2D2"},
	{"id": "F17c", "title": "Name hazard: Calm", "scenario": "uneasy_end", "wilson": [], "facts": [], "finds": [], "park": false, "snapshot": true, "effects": true, "home": "bed", "name": "Calm"},
	{"id": "F17d", "title": "Name hazard: twelve wide characters", "scenario": "asked_watched_then_greet", "wilson": ["sniff_first", 0.0, 80.0], "facts": ALL_FACTS, "finds": ALL_FINDS, "park": true, "snapshot": true, "effects": true, "home": "beside", "name": "WWWWWWWWWWWW"},
	{"id": "F17e", "title": "Name hazard: non-Latin", "scenario": "watch_then_say_hi", "wilson": ["decline", 0.0, 50.0], "facts": ["leash"], "finds": [], "park": false, "snapshot": true, "effects": true, "home": "sit", "name": "ビスケット"},
	{"id": "F18", "title": "Home actions all completed (stayed still, tug)", "scenario": "greet_gradually", "wilson": [], "facts": ALL_FACTS, "finds": [], "park": false, "snapshot": true, "effects": true, "home": "bed", "details": {"meeting_choice": "kneel", "meeting_result": "hesitated_then_came", "fed_result": "ate", "toy_choice": "tug", "toy_result": "played", "rest_result": "rested", "leash_result": "clipped"}},
	{"id": "F19", "title": "Home actions all completed (called, ball)", "scenario": "", "wilson": [], "facts": ALL_FACTS, "finds": [], "park": false, "snapshot": true, "effects": false, "home": "beside", "details": {"meeting_choice": "call", "meeting_result": "came_over_slowly", "fed_result": "ate", "toy_choice": "ball", "toy_result": "played", "rest_result": "rested", "leash_result": "clipped"}},
	{"id": "F20", "title": "Home actions: gave room, then only the meal and the leash", "scenario": "", "wilson": [], "facts": ["met", "fed", "leash"], "finds": [], "park": false, "snapshot": true, "effects": false, "home": "sit", "details": {"meeting_choice": "space", "meeting_result": "explored_then_came", "fed_result": "ate", "leash_result": "clipped"}},
	{"id": "F21", "title": "Cancelled or blocked home actions: details with no completed flag say nothing", "scenario": "", "wilson": [], "facts": [], "finds": [], "park": false, "snapshot": true, "effects": false, "home": "bed", "details": {"meeting_choice": "kneel", "meeting_result": "came_over", "fed_result": "ate", "toy_choice": "tug", "toy_result": "played", "rest_result": "rested", "leash_result": "clipped"}},
	{"id": "F22", "title": "Partial facts fall back to the choice-level wording", "scenario": "", "wilson": [], "facts": ALL_FACTS, "finds": [], "park": false, "snapshot": true, "effects": false, "home": "bed", "details": {"meeting_choice": "call", "toy_result": "played", "fed_result": "ate"}},
]


## Builds one fixture's world and returns {id, title, spec, outcome, tags, sources, pages, summary}.
static func build(spec: Dictionary, data: DayData) -> Dictionary:
	var w := Fixtures.new()
	w.state.puppy.name = str(spec.get("name", "Biscuit"))
	w.set_home_facts(spec["facts"])
	w.set_home_details(spec.get("details", {}))
	var snapshot: bool = spec["snapshot"]
	if snapshot:
		w.snapshot_and_move({})
	var outcome: String = ""
	var tags: Array = []
	if not str(spec["scenario"]).is_empty():
		var result: Dictionary = Fixtures.scenario(spec["scenario"])
		w.record_encounter(result, spec["effects"])
		outcome = str(result["outcome"])
		tags = Array(result["tags"])
		tags.sort()
	var wilson: Array = spec["wilson"]
	if not wilson.is_empty():
		w.talk_to_wilson(str(wilson[0]), float(wilson[1]), float(wilson[2]))
	w.find(spec["finds"])
	if spec["park"]:
		w.arrive_at_park()
	var sources: Dictionary = w.sources(data, str(spec["home"]))
	var pages: Array[Dictionary] = ReflectionRules.build_pages(sources, data, true)
	var summary: Array[String] = ReflectionRules.build(sources, data)
	w.free_all()
	return {"id": spec["id"], "title": spec["title"], "spec": spec, "outcome": outcome, "tags": tags, "sources": sources, "pages": pages, "summary": summary}


static func build_all(data: DayData) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for spec: Dictionary in SPECS:
		out.append(build(spec, data))
	return out


## Every line of the fixture as one string, in page order (for the distinctness checks).
static func full_text(built: Dictionary) -> String:
	var parts: Array[String] = []
	for page: Dictionary in built["pages"]:
		parts.append(" ".join(page["lines"]))
	return " | ".join(parts)


# --- the two renderings --------------------------------------------------------------------------------


static func matrix_markdown(data: DayData) -> String:
	var out: Array[String] = []
	out.append("# Reflection fixture matrix (golden, generated)")
	out.append("")
	out.append("Generated by `tests/day/reflection_matrix.gd` from the REAL engine and the shipped `data/day/day.json` (puppy \"Biscuit\" unless named). Regenerate with `REFLECTION_REGEN=1` in the environment of the day-group run, then review the diff. Compared by `tests/day/test_reflection_matrix.gd`. These are FIXTURE branches: none of them is a normal MENU outing.")
	for built: Dictionary in build_all(data):
		out.append("")
		out.append("## %s %s (%d pages)" % [built["id"], built["title"], (built["pages"] as Array).size()])
		for page: Dictionary in built["pages"]:
			out.append("- **%s** `%s`" % [page["id"], page["title"]])
			for i: int in range(page["lines"].size()):
				out.append("  - `%s`: %s" % [page["explain"][i]["line"], page["lines"][i]])
	out.append("")
	return "\n".join(out)


static func samples_markdown(data: DayData) -> String:
	var out: Array[String] = []
	out.append("# Reflection card samples (for the human wording review)")
	out.append("")
	out.append("Generated from the REAL engine by `tests/day/reflection_matrix.gd` (`REFLECTION_REGEN=1`), compared by `tests/day/test_reflection_matrix.gd`. Every history below was played through the real encounter session, recorded by the real game rules and read by the real reflection with the shipped `data/day/day.json`. Nothing was written by hand. These are FIXTURE branches (not a normal MENU outing). Puppy \"Biscuit\", Emma's dog \"Cooper\", unless named.")
	out.append("")
	out.append("**Review questions.** Is every sentence true of what was recorded? Does any sentence claim a feeling, contact, familiarity or recovery that was not recorded? Is anything blaming, a score or a reward? Is it clear, warm and short enough? Does the puppy stay distinct from Cooper? Mark wording to change; the proof tables are in `design.md` §3.1.")
	out.append("")
	out.append("Home items: S said hello, B bowl, P play, N nap, L leash (collected, not attached).")
	for built: Dictionary in build_all(data):
		var spec: Dictionary = built["spec"]
		out.append("")
		out.append("## %s %s" % [built["id"], built["title"]])
		out.append("")
		out.append("**Recorded:** " + _recorded(built))
		out.append("")
		var count: int = (built["pages"] as Array).size()
		out.append("**The card: %d content page%s, then the thanks beat.**" % [count, "" if count == 1 else "s"])
		var n: int = 0
		for page: Dictionary in built["pages"]:
			n += 1
			out.append("")
			out.append("*Page %d of %d: %s*" % [n, count, page["title"]])
			out.append("")
			for text: String in page["lines"]:
				out.append("> " + text)
		out.append("")
		out.append("*Unpaged four-line summary (the legacy card, `end_card_requested`):*")
		out.append("")
		for text: String in built["summary"]:
			out.append("- " + text)
		if spec.get("note", "") != "":
			out.append("")
			out.append(str(spec["note"]))
	out.append("")
	return "\n".join(out)


static func _recorded(built: Dictionary) -> String:
	var spec: Dictionary = built["spec"]
	var bits: Array[String] = []
	if str(spec["scenario"]).is_empty():
		bits.append("Emma and Cooper: not visited")
	else:
		bits.append("Emma and Cooper: `%s` (%s) after `%s`" % [built["outcome"], ", ".join(built["tags"]), spec["scenario"]])
	var wilson: Array = spec["wilson"]
	if wilson.is_empty():
		bits.append("Mrs. Wilson: not met")
	else:
		var npc: Dictionary = (built["sources"]["npcs"] as Dictionary).get("mrs_wilson", {})
		var outcome_id: String = str(((npc.get("last_outcome", {}) as Dictionary)).get("id", ""))
		if outcome_id.is_empty():
			outcome_id = "chat only (no answer)"
		bits.append("Mrs. Wilson: %s" % outcome_id)
	var facts: Array[String] = []
	for id: String in ["met", "fed", "played", "rested", "leash"]:
		if id in spec["facts"]:
			facts.append({"met": "S", "fed": "B", "played": "P", "rested": "N", "leash": "L"}[id])
	bits.append("home: %s" % (" ".join(facts) if not facts.is_empty() else "nothing recorded"))
	if not (spec.get("details", {}) as Dictionary).is_empty():
		var details: Array[String] = []
		for id: String in spec["details"]:
			details.append("%s=%s" % [id, spec["details"][id]])
		bits.append("home-actions facts: %s" % ", ".join(details))
	bits.append("found: %s" % (", ".join(spec["finds"]) if not (spec["finds"] as Array).is_empty() else "nothing"))
	bits.append("park: %s" % ("yes" if spec["park"] else "no"))
	bits.append("first-exit snapshot: %s" % ("yes" if spec["snapshot"] else "no"))
	bits.append("homecoming: %s" % spec["home"])
	return "; ".join(bits) + "."

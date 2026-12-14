## reflection-m2 T10: home-actions' PUBLISHED completed-action facts (D-233, docs/lanes/opening.md) read through `HomeFacts` (read-only)
## and worded on the home page. L4 writes a fact only inside its guarded commit block, so a cancelled, blocked, capped or
## scene-changed run publishes NOTHING (not even the day1 flag) and a repeat writes nothing new. Covered here:
##  * every (flag, facts) pair the PRODUCTION sequences publish (read from data/opening/home_actions.json, read-only) is worded by a
##    variant that keeps the result's meaning (an independent expected table below, not the day.json text);
##  * `kneel` is the legacy "Stay still" choice (the player waited quietly), never "knelt";
##  * a detail counts only with its own action's flag and a published value: an orphan, unknown, wrongly typed or partial detail falls
##    back to the choice-level wording or to silence; the first phrase of every subset names the puppy;
##  * the loader: bad variants fall the whole home_items section back (D-027).
## The real feeding path (completed, repeated, cancelled, blocked) is tests/day/test_reflection_home_real.gd.
extends "res://tests/test_case.gd"

const Fixtures := preload("res://tests/day/reflection_fixtures.gd")
const DayData := preload("res://scripts/day/day_data.gd")
const HomeFacts := preload("res://scripts/day/home_facts.gd")
const ClaimLint := preload("res://tests/day/claim_lint.gd")

const NONE: String = "<none>"
const ACTIONS: String = "res://data/opening/home_actions.json"
## What each published value MEANS on the card (independent of day.json). `%s` is the puppy's name (first mention) or "it".
## space: the player turned aside and gave room (data/dialogue/puppy.json "You turn aside and give {puppy} room.", every meet_space
## variant faces away_from_dog), so the card never says the player watched; it says what happened as the puppy came over (round 3, D-242).
const MEETING_LEAD: Dictionary = {
	"kneel": "stayed still and watched %s come over",
	"call": "called %s and watched it come over",
	"space": "gave %s some room as it came over",
}
const MOVEMENT_SUFFIX: Dictionary = {
	"came_over": "",
	"came_over_slowly": " slowly",
	"hesitated_then_came": " after hesitating",
	"came_over_with_hop": " with a hop",
	"explored_then_came": " after exploring a little",
}
const FLAG_ID: Dictionary = {
	"day1.met_puppy": "met", "day1.fed_puppy": "fed", "day1.played_with_puppy": "played", "day1.puppy_rested": "rested", "day1.has_leash": "leash",
}
const DETAIL_ID: Dictionary = {
	"home.first_meeting.choice": "meeting_choice", "home.first_meeting.result": "meeting_result", "home.fed.result": "fed_result",
	"home.toy.choice": "toy_choice", "home.toy.result": "toy_result", "home.rest.result": "rest_result", "home.leash.result": "leash_result",
}


func _meeting(choice: String, result: String) -> String:
	return "You " + (MEETING_LEAD[choice] % "Biscuit") + MOVEMENT_SUFFIX[result] + "."


func _world(facts: Array, details: Dictionary, name: String = "Biscuit") -> Variant:
	var w := Fixtures.new()
	w.state.puppy.name = name
	w.set_home_facts(facts)
	w.set_home_details(details)
	return w


func _home(facts: Array, details: Dictionary, name: String = "Biscuit") -> String:
	var w: Variant = _world(facts, details, name)
	var text: String = str(w.lines(null, "bed").get("home_did", NONE))
	w.free_all()
	return text


## The published sequences: [{flag id, details: {detail id: value}, label}] for every sequence and every variant.
func _published() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(ACTIONS))
	assert_true(raw is Dictionary and (raw as Dictionary).get("sequences") is Dictionary, "home_actions.json read")
	if not raw is Dictionary:
		return out
	for seq_id: String in raw["sequences"]:
		var seq: Dictionary = raw["sequences"][seq_id]
		for variant_id: String in seq["variants"]:
			var details: Dictionary = {}
			for flag: String in seq["variants"][variant_id]["facts"]:
				assert_true(DETAIL_ID.has(flag), "%s/%s publishes a name HomeFacts knows: %s" % [seq_id, variant_id, flag])
				details[DETAIL_ID.get(flag, flag)] = seq["variants"][variant_id]["facts"][flag]
			out.append({"flag": FLAG_ID[seq["done_flag"]], "details": details, "label": "%s/%s" % [seq_id, variant_id]})
	return out


# --- the production facts, each worded with its meaning -----------------------------------------------------------


func test_every_published_fact_combination_is_worded_with_its_meaning() -> void:
	var published: Array[Dictionary] = _published()
	assert_true(published.size() >= 25, "all sequences and variants were read: %d" % published.size())
	for entry: Dictionary in published:
		var text: String = _home([entry["flag"]], entry["details"])
		var d: Dictionary = entry["details"]
		var label: String = "%s %s" % [entry["label"], d]
		assert_true(text.begins_with("You ") and text.ends_with("."), label + ": a sentence: " + text)
		assert_true(text.contains("Biscuit"), label + ": names the puppy first: " + text)
		if d.has("meeting_result"):
			assert_eq(text, _meeting(d["meeting_choice"], d["meeting_result"]), label + ": the choice and the movement the puppy showed are told")
		if d.has("fed_result"):
			assert_eq(text, "You fed Biscuit.", label)
		if d.has("toy_result"):
			assert_eq(text, "You played %s with Biscuit." % d["toy_choice"], label)
		if d.has("rest_result"):
			assert_eq(text, "You watched Biscuit lie down for a nap.", label)
		if d.has("leash_result"):
			assert_eq(text, "You clipped the leash on Biscuit.", label)


func test_every_meeting_choice_and_result_pair_is_worded() -> void:
	for choice: String in HomeFacts.DETAIL_VOCAB["meeting_choice"]:
		for result: String in HomeFacts.DETAIL_VOCAB["meeting_result"]:
			var text: String = _home(["met"], {"meeting_choice": choice, "meeting_result": result})
			assert_eq(text, _meeting(choice, result), "%s/%s" % [choice, result])


func test_kneel_is_the_legacy_stay_still_choice_never_a_kneel() -> void:
	var text: String = _home(["met"], {"meeting_choice": "kneel", "meeting_result": "came_over"})
	assert_eq(text, "You stayed still and watched Biscuit come over.")
	assert_false(text.to_lower().contains("kneel"), "the id is legacy; the card never says kneel")
	for item: Dictionary in DayData.load_default().get_home_items():
		for variant: Dictionary in item["variants"]:
			assert_false(str(variant["phrase"]).to_lower().contains("kneel"), "no variant says kneel")


func test_giving_room_never_says_the_player_watched_and_keeps_each_result() -> void:
	var expected: Dictionary = {
		"came_over": "You gave Biscuit some room as it came over.",
		"came_over_slowly": "You gave Biscuit some room as it came over slowly.",
		"hesitated_then_came": "You gave Biscuit some room as it came over after hesitating.",
		"came_over_with_hop": "You gave Biscuit some room as it came over with a hop.",
		"explored_then_came": "You gave Biscuit some room as it came over after exploring a little.",
	}
	for result: String in expected:
		var text: String = _home(["met"], {"meeting_choice": "space", "meeting_result": result})
		assert_eq(text, expected[result], "space/" + result)
		assert_false(text.contains("watch"), "the player turned aside: no watching is claimed: " + text)
	# a combined sentence: the puppy is named first, then "it"
	for result: String in expected:
		var full: String = _home(["met", "fed"], {"meeting_choice": "space", "meeting_result": result, "fed_result": "ate"})
		assert_eq(full, expected[result].trim_suffix(".") + " and fed it.", "space/%s combined" % result)
	for name: String in ["Biscuit", "Cooper", "R2D2", ""]:
		var text: String = _home(["met"], {"meeting_choice": "space", "meeting_result": "hesitated_then_came"}, name)
		var shown: String = name if name != "" else "your puppy"
		assert_true(text.begins_with("You gave %s some room as it came over" % shown), "names the puppy first: " + text)
	for item: Dictionary in DayData.load_default().get_home_items():
		for variant: Dictionary in item["variants"]:
			var choice: String = str(variant["when"].get("meeting_choice", ""))
			if choice == "space":
				assert_false(str(variant["phrase"]).contains("watch") or str(variant.get("first", "")).contains("watch"), "no space variant says watched")
			elif choice == "kneel" or choice == "call":
				assert_true(str(variant["phrase"]).contains("watched"), "kneel and call keep the player's watching")


func test_the_full_set_reads_as_one_sentence() -> void:
	var details: Dictionary = {"meeting_choice": "call", "meeting_result": "came_over_slowly", "fed_result": "ate", "toy_choice": "ball", "toy_result": "played", "rest_result": "rested", "leash_result": "clipped"}
	assert_eq(_home(["met", "fed", "played", "rested", "leash"], details),
			"You called Biscuit and watched it come over slowly, fed it, played ball with it, watched it lie down for a nap and clipped the leash on it.")


# --- cancelled, blocked, repeated and partial ----------------------------------------------------------------------


func test_a_cancelled_or_blocked_action_publishes_nothing_so_the_card_says_nothing() -> void:
	assert_eq(_home([], {}), NONE, "no flag, no detail: silent (a cancelled, blocked, capped or scene-changed run writes nothing)")
	var orphans: Dictionary = {"meeting_choice": "kneel", "meeting_result": "came_over", "fed_result": "ate", "toy_choice": "tug", "toy_result": "played", "rest_result": "rested", "leash_result": "clipped"}
	assert_eq(_home([], orphans), NONE, "details whose own action flag is not set make no claim")
	assert_eq(_home(["fed"], orphans), "You fed Biscuit.", "only the action whose flag is set is worded")


func test_a_repeated_action_changes_nothing() -> void:
	var details: Dictionary = {"fed_result": "ate", "meeting_choice": "space", "meeting_result": "explored_then_came"}
	var once: String = _home(["met", "fed"], details)
	var w: Variant = _world(["met", "fed"], details)
	w.set_home_facts(["met", "fed"])  # L4 writes nothing new on a repeat; writing the same facts again is the same card
	w.set_home_details(details)
	assert_eq(str(w.lines(null, "bed").get("home_did", NONE)), once, "a repeat leaves the card as it was")
	w.free_all()


func test_partial_unknown_and_malformed_details_fall_back_to_the_choice_level_wording() -> void:
	assert_eq(_home(["met"], {"meeting_choice": "call"}), "You said hello to Biscuit.", "a choice without its result")
	assert_eq(_home(["met"], {"meeting_result": "came_over"}), "You said hello to Biscuit.", "a result without its choice")
	assert_eq(_home(["met"], {"meeting_choice": "sing", "meeting_result": "came_over"}), "You said hello to Biscuit.", "an unknown choice")
	assert_eq(_home(["met"], {"meeting_choice": "call", "meeting_result": "flew"}), "You said hello to Biscuit.", "an unknown result")
	assert_eq(_home(["fed"], {"fed_result": "refused"}), "You filled Biscuit's bowl.", "an unknown value")
	assert_eq(_home(["fed"], {"fed_result": true}), "You filled Biscuit's bowl.", "a wrongly typed value")
	assert_eq(_home(["played"], {"toy_result": "played"}), "You played with Biscuit.", "played, toy not named")
	assert_eq(_home(["played"], {"toy_choice": "tug"}), "You chose to play with Biscuit.", "a toy without its result is still only a choice")
	assert_eq(_home(["leash"], {"leash_result": "dropped"}), "You took Biscuit's leash.", "an unknown leash result")
	assert_eq(_home(["rested"], {}), "You let Biscuit nap.", "the flag alone")


func test_the_collector_reads_only_published_values_with_their_own_flag() -> void:
	var w: Variant = _world(["fed"], {"fed_result": "ate", "rest_result": "rested", "toy_result": "played", "meeting_choice": "sing"})
	var facts: Dictionary = HomeFacts.collect(w.state)
	var details: Dictionary = HomeFacts.collect_details(facts, w.state)
	assert_eq(details["fed_result"], "ate")
	assert_eq(details["rest_result"], "", "orphan: its flag is not set")
	assert_eq(details["toy_result"], "", "orphan: its flag is not set")
	assert_eq(details["meeting_choice"], "", "orphan and unknown")
	assert_eq(details.keys(), HomeFacts.DETAIL_IDS, "always every detail id, in order")
	w.free_all()


# --- the first phrase names the puppy, with details --------------------------------------------------------------------


func test_the_first_phrase_names_the_puppy_for_every_subset_with_details() -> void:
	var ids: Array = ["met", "fed", "played", "rested", "leash"]
	var details: Dictionary = {"meeting_choice": "space", "meeting_result": "hesitated_then_came", "fed_result": "ate", "toy_choice": "tug", "toy_result": "played", "rest_result": "rested", "leash_result": "clipped"}
	var pronoun := RegEx.create_from_string("\\b(it|its)\\b")
	for name: String in ["Biscuit", "Cooper", "R2D2", "Calm", ""]:
		for mask: int in range(1, 32):
			var facts: Array = []
			for i: int in 5:
				if mask & (1 << i):
					facts.append(ids[i])
			var text: String = _home(facts, details, name)
			var shown: String = name if name != "" else "your puppy"
			var at: int = text.find(shown)
			assert_true(at >= 0, "%s %s: names the puppy: %s" % [name, facts, text])
			var first: RegExMatch = pronoun.search(text)
			assert_true(first == null or at < first.get_start(), "%s %s: no pronoun before the name: %s" % [name, facts, text])


func test_the_card_is_clean_for_every_published_combination() -> void:
	for entry: Dictionary in _published():
		var w: Variant = _world([entry["flag"]], entry["details"])
		var problems: Array[String] = []
		for page: Dictionary in w.pages():
			for i: int in range(page["lines"].size()):
				problems.append_array(ClaimLint.lint_rendered(page["explain"][i]["line"], page["lines"][i], w.sources(), DayData.load_default()))
		assert_eq(problems, [] as Array[String], "%s: the rendered card passes the linter" % entry["label"])
		w.free_all()


# --- the linter guards the new claims -----------------------------------------------------------------------------------


func test_the_linter_rejects_a_home_claim_without_its_detail() -> void:
	var data: DayData = DayData.load_default()
	var details: Dictionary = {"fed_result": "ate"}
	var sources: Dictionary = {"home_facts": {"met": true, "fed": true, "played": true, "rested": true, "leash": true}, "home_details": details}
	assert_eq(ClaimLint.lint_rendered("home_did", "You fed Biscuit.", sources, data), [] as Array[String], "proven by home.fed.result")
	for lie: String in ["You clipped the leash on Biscuit.", "You played tug with Biscuit.", "You watched Biscuit lie down for a nap.",
			"You called Biscuit and watched it come over slowly.", "You gave Biscuit some room as it came over.", "You stayed still and watched Biscuit come over.", "Biscuit ate."]:
		assert_true(not ClaimLint.lint_rendered("home_did", lie, sources, data).is_empty(), "unproven: " + lie)
	# stricter words are never proven by a detail
	assert_true(not ClaimLint.lint_rendered("home_did", "You fed Biscuit and it enjoyed it.", sources, data).is_empty(), "enjoyed is never proven")


func test_the_static_linter_checks_every_variant_against_its_own_when() -> void:
	var data: DayData = DayData.load_default()
	assert_eq(ClaimLint.lint_pieces(data), [] as Array[String], "the shipped variants are licensed by their own when")
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/day/day.json"))
	raw["home_items"][2]["variants"][1]["when"] = {"toy_choice": "tug", "toy_result": "played"}  # "played ball with it" licensed by the wrong toy
	var lying: DayData = DayData.from_data(raw, "lying")
	var found: Array[String] = ClaimLint.lint_pieces(lying)
	assert_true(not found.is_empty(), "a variant whose when does not license its words is found: " + str(found))
	var raw3: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/day/day.json"))
	raw3["home_items"][1]["variants"][0]["phrase"] = "fed it and it enjoyed it"  # a word no published detail proves
	assert_true(not ClaimLint.lint_pieces(DayData.from_data(raw3, "lying3")).is_empty(), "a variant may not carry an unproven stronger word")
	var raw2: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/day/day.json"))
	raw2["home_items"][4]["phrase"] = "clipped the leash on it"  # a claim word in the CHOICE-level phrase
	assert_true(not ClaimLint.lint_pieces(DayData.from_data(raw2, "lying2")).is_empty(), "a base phrase may never carry a detail claim")


# --- the loader ---------------------------------------------------------------------------------------------------------


func test_bad_variants_fall_the_home_items_back_as_a_whole() -> void:
	var cases: Array = [
		[{"when": {}, "phrase": "x {puppy}"}, "when"],
		[{"when": {"fed_result": "ate"}, "phrase": ""}, "is empty"],
		[{"when": {"fed_result": "starved"}, "phrase": "x"}, "value must be one of"],
		[{"when": {"soup": "ate"}, "phrase": "x"}, "unknown detail"],
		[{"when": {"fed_result": "ate"}, "phrase": "{found}"}, "uses unknown slot"],
		[{"when": {"fed_result": "ate"}, "phrase": "x", "first": 3}, ".first"],
		[{"when": {"rest_result": "rested"}, "phrase": "x {puppy}"}, "belongs to the"],
		[{"when": {"fed_result": "ate"}, "phrase": "fed it"}, "needs a \"first\" text"],
		[{"when": {"fed_result": "ate"}, "phrase": "fed it", "first": "fed it"}, "needs a \"first\" text"],
		[{"when": {"fed_result": "ate"}, "phrase": "fed {puppy}", "first": "fed it"}, "needs a \"first\" text"],
		["fed it", "entry is not an object"],
	]
	for case: Array in cases:
		var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/day/day.json"))
		raw["home_items"][1]["variants"] = [case[0]]
		var data: DayData = DayData.from_data(raw, "variants")
		var found: bool = false
		for message: String in data.get_errors():
			found = found or message.contains(str(case[1]))
		assert_true(found, "%s reports %s: %s" % [case[0], case[1], data.get_errors()])
		assert_eq(data.get_home_items(), DayData.FALLBACK_HOME_ITEMS, "the whole section falls back: " + str(case[0]))
	var raw_not_array: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/day/day.json"))
	raw_not_array["home_items"][1]["variants"] = "fed it"
	assert_eq(DayData.from_data(raw_not_array, "v").get_home_items(), DayData.FALLBACK_HOME_ITEMS, "variants must be an array")

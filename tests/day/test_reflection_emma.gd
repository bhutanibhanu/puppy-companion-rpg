## The Emma and Cooper page (reflection-m2 T4, design §3.3): `emma_chose`, `emma_result` and `emma_next` for every real
## history of the encounter, played through the real `EncounterSession` (tests/day/reflection_fixtures.gd) and recorded by
## the real `EncounterRules.complete` + `NpcEncounterMemory.sync`. The sentences are pinned exactly for the 19 histories;
## the guards of R9d2 condition 1 are asserted as properties on top (CALM_OBSERVATION proves no calm, recovery by any
## action reads the same and names no action, "after all" only after watching, no greeting claim without `greeted`,
## familiarity only from Emma's own record, no since-the-first-exit wording on this page).
## The claim linter runs over the same histories in test_claim_lint.gd. Puppy "Biscuit", Emma's dog "Cooper".
extends "res://tests/test_case.gd"

const Fixtures := preload("res://tests/day/reflection_fixtures.gd")
const DayData := preload("res://scripts/day/day_data.gd")
const ReflectionRules := preload("res://scripts/day/reflection_rules.gd")

const NO: String = "<none>"

## scenario: [emma_chose, emma_result, emma_next] (NO = the line is not shown).
const PINS: Dictionary = {
	"greet_gradually": [
		"You let Biscuit close the distance one step at a time.",
		"Biscuit and Cooper said hello, and it went well. Biscuit feels comfortable with Emma and Cooper now.",
		"Next time, you could try Q to watch from a distance first."],
	"asked_watched_then_greet": [
		"You asked Emma about Cooper and watched for a while before deciding, then let Biscuit close the distance one step at a time.",
		"Biscuit and Cooper said hello, and it went well. Biscuit feels comfortable with Emma and Cooper now.",
		NO],
	"watch_then_say_hi": [
		"You watched from a distance first, then went to say hello after all.",
		"Biscuit and Cooper said hello, and it went well. Biscuit feels comfortable with Emma and Cooper now.",
		"Next time, you could ask Emma about Cooper first."],
	"watch_then_end": [
		"You and Biscuit watched from a distance, then you ended the meeting before Biscuit and Cooper said hello.",
		"Biscuit knows Emma and Cooper a little now.",
		"If Biscuit seems ready another time, you could go say hi after watching."],
	"watch_then_leave": [
		"You and Biscuit watched from a distance.",
		"Biscuit knows Emma and Cooper a little now.",
		"If Biscuit seems ready another time, you could go say hi after watching."],
	"greet_then_walk_away": [
		"You began a slow hello, then you and Biscuit walked away from Emma and Cooper.",
		"Biscuit knows Emma and Cooper a little now.",
		NO],
	"greet_then_end": [
		"You began a slow hello, then ended the meeting before Biscuit and Cooper said hello.",
		"Biscuit knows Emma and Cooper a little now.",
		NO],
	"decline": [
		"You chose to give Biscuit some space from Cooper for now.",
		"That is a fair choice: nothing was pushed.",
		"Another day, you could watch from a distance first with Q and see how Biscuit feels."],
	"asked_then_decline": [
		"You asked Emma about Cooper, then chose to give Biscuit some space from Cooper for now.",
		"That is a fair choice: nothing was pushed.",
		"Another day, you could watch from a distance first with Q and see how Biscuit feels."],
	"uneasy_give_room_then_leave": [
		"You let Biscuit close the distance one step at a time.",
		"When Biscuit looked uneasy, you gave Emma and Cooper more room, and it didn't become too much. Biscuit knows Emma and Cooper a little now.",
		"If Biscuit seems ready another time, it could get a little closer."],
	"uneasy_ask_owner_then_leave": [
		"You let Biscuit close the distance one step at a time.",
		"When Biscuit looked uneasy, you asked Emma to hold Cooper, and it didn't become too much. Biscuit knows Emma and Cooper a little now.",
		"If Biscuit seems ready another time, it could get a little closer."],
	"uneasy_end": [
		"You let Biscuit close the distance one step at a time.",
		"When Biscuit looked uneasy, you ended the meeting, and it didn't become too much. Biscuit knows Emma and Cooper a little now.",
		"If Biscuit seems ready another time, it could get a little closer."],
	"uneasy_give_room_then_greet": [
		"You stepped in early when Biscuit looked uneasy, then went on to say hello.",
		"Biscuit and Cooper said hello, and it went well. Biscuit feels comfortable with Emma and Cooper now.",
		"Next time, you could try Q to watch from a distance first."],
	"overwhelmed_walk_away": [
		"You chose to continue the greeting after Biscuit showed signs of unease.",
		"It became too much for Biscuit.",
		"Next time, giving Biscuit room as soon as it looks uneasy can keep a meeting comfortable."],
	"overwhelmed_give_room": [
		"You chose to continue the greeting after Biscuit showed signs of unease.",
		"It became too much for Biscuit at one point, and you stepped in to help it recover.",
		"Next time, giving Biscuit room as soon as it looks uneasy can keep a meeting comfortable."],
	"overwhelmed_ask_owner": [
		"You chose to continue the greeting after Biscuit showed signs of unease.",
		"It became too much for Biscuit at one point, and you stepped in to help it recover.",
		"Next time, giving Biscuit room as soon as it looks uneasy can keep a meeting comfortable."],
	"overwhelmed_end": [
		"You chose to continue the greeting after Biscuit showed signs of unease.",
		"It became too much for Biscuit at one point, and you stepped in to help it recover.",
		"Next time, giving Biscuit room as soon as it looks uneasy can keep a meeting comfortable."],
	"overwhelmed_recovered_then_greet": [
		"You chose to continue the greeting after Biscuit showed signs of unease.",
		"It became too much for Biscuit at one point, and you stepped in to help it recover. Later, Biscuit and Cooper did say hello.",
		"Next time, giving Biscuit room as soon as it looks uneasy can keep a meeting comfortable."],
	"shaken_overwhelmed": [
		"You chose to continue the greeting after Biscuit showed signs of unease.",
		"It became too much for Biscuit.",
		"Next time, giving Biscuit room as soon as it looks uneasy can keep a meeting comfortable."],
}


func _emma(scenario: String, name: String = "Biscuit") -> Array:
	var w := Fixtures.new()
	w.state.puppy.name = name
	w.record_encounter(Fixtures.scenario(scenario))
	var lines: Dictionary = w.lines()
	w.free_all()
	return [str(lines.get("emma_chose", NO)), str(lines.get("emma_result", NO)), str(lines.get("emma_next", NO))]


func _text(scenario: String) -> String:
	var lines: Array = _emma(scenario)
	return " ".join(lines).to_lower()


func test_every_history_renders_its_pinned_sentences() -> void:
	for name: String in Fixtures.SCENARIOS:
		assert_true(PINS.has(name), "pinned: " + name)
	for name: String in PINS:
		var lines: Array = _emma(name)
		assert_eq(lines[0], PINS[name][0], "%s emma_chose" % name)
		assert_eq(lines[1], PINS[name][1], "%s emma_result" % name)
		assert_eq(lines[2], PINS[name][2], "%s emma_next" % name)


func test_calm_observation_never_proves_calm_or_that_nothing_was_pushed() -> void:
	for name: String in ["watch_then_end", "watch_then_leave", "greet_then_walk_away", "greet_then_end"]:
		var text: String = _text(name)
		for forbidden: String in ["calm", "relaxed", "settled", "nothing was pushed", "went well", "comfortable", "easy", "fine"]:
			assert_false(text.contains(forbidden), "%s must not say '%s': %s" % [name, forbidden, text])


func test_recovery_by_any_action_reads_the_same_and_names_no_action() -> void:
	var by_room: Array = _emma("overwhelmed_give_room")
	assert_eq(_emma("overwhelmed_ask_owner"), by_room, "ask Emma reads like give room")
	assert_eq(_emma("overwhelmed_end"), by_room, "end reads like give room")
	for word: String in ["room", "hold", "ended", "settled", "calm", "rest"]:
		assert_false(str(by_room[1]).to_lower().contains(word), "the recovery names no action and settles nothing: '%s'" % word)
	assert_true(str(by_room[1]).contains("help it recover"), "it says the player stepped in to help")


func test_overwhelmed_without_recovery_claims_no_recovery() -> void:
	for name: String in ["overwhelmed_walk_away", "shaken_overwhelmed"]:
		var text: String = _text(name)
		assert_false(text.contains("recover"), "%s: %s" % [name, text])
		assert_false(text.contains("stepped in"), "%s: no one stepped in" % name)
	assert_eq(_emma("overwhelmed_walk_away")[1], "It became too much for Biscuit.", "just what was recorded")


func test_later_hello_needs_greeted() -> void:
	assert_true(str(_emma("overwhelmed_recovered_then_greet")[1]).contains("Later, Biscuit and Cooper did say hello."), "greeted after the overwhelm")
	for name: String in ["overwhelmed_walk_away", "overwhelmed_give_room", "overwhelmed_ask_owner", "overwhelmed_end", "shaken_overwhelmed"]:
		assert_false(str(_emma(name)[1]).contains("say hello"), name)


func test_relief_then_overwhelm_reads_as_overwhelmed() -> void:
	# That history is not reachable in the real session (test_reflection_truth.gd pins it), so the precedence is checked on
	# a hand-edited copy of a real overwhelmed record: a stray `noticed_discomfort` must not turn it into a relief line.
	var data: DayData = DayData.load_default()
	var w := Fixtures.new()
	w.record_encounter(Fixtures.scenario("overwhelmed_give_room"))
	var sources: Dictionary = w.sources(data)
	(sources["encounter"]["tags"] as Array).append("noticed_discomfort")
	var lines: Dictionary = {}
	for page: Dictionary in ReflectionRules.build_pages(sources, data, true):
		for i: int in range(page["lines"].size()):
			lines[page["explain"][i]["line"]] = page["lines"][i]
	assert_true(str(lines["emma_chose"]).contains("chose to continue"), "chose: " + str(lines["emma_chose"]))
	assert_true(str(lines["emma_result"]).contains("too much"), "result: " + str(lines["emma_result"]))
	assert_false(str(lines["emma_result"]).contains("didn't become too much"), "never the relief wording")
	w.free_all()


func test_watching_then_greeting_reads_after_all() -> void:
	assert_true(str(_emma("watch_then_say_hi")[0]).contains("after all"), "watched, then greeted")
	for name: String in ["greet_gradually", "asked_watched_then_greet"]:
		assert_false(str(_emma(name)[0]).contains("after all"), name)


func test_an_ended_meeting_claims_no_greeting() -> void:
	for name: String in ["watch_then_end", "greet_then_end"]:
		var lines: Array = _emma(name)
		assert_true(str(lines[0]).contains("before Biscuit and Cooper said hello"), name)
		assert_false(str(lines[1]).contains("said hello"), name)
		assert_false(str(lines[1]).contains("went well"), name)


func test_declining_makes_no_familiarity_claim() -> void:
	for name: String in ["decline", "asked_then_decline"]:
		var w := Fixtures.new()
		w.record_encounter(Fixtures.scenario(name))
		assert_eq(w.sources()["npcs"]["emma"]["familiarity"], {}, "%s: the real record has no familiarity" % name)
		w.free_all()
		var text: String = _text(name)
		for word: String in ["knows", "comfortable", "familiar", "a little now"]:
			assert_false(text.contains(word), "%s: '%s'" % [name, word])


func test_familiarity_comes_only_from_emmas_own_record() -> void:
	# Mrs. Wilson becoming comfortable must not make Emma familiar, and Emma's record must not be needed for Mrs. Wilson.
	var w := Fixtures.new()
	w.record_encounter(Fixtures.scenario("decline"))
	w.talk_to_wilson("approach_slowly", 0.0, 80.0)
	var text: String = " ".join([str(w.lines().get("emma_chose", NO)), str(w.lines().get("emma_result", NO)), str(w.lines().get("emma_next", NO))])
	assert_false(text.contains("knows"), text)
	assert_false(text.contains("comfortable"), text)
	w.free_all()
	# And a greeting whose record is missing (no familiarity in Emma's entry) says hello but claims no familiarity.
	var data: DayData = DayData.load_default()
	var w2 := Fixtures.new()
	w2.record_encounter(Fixtures.scenario("greet_gradually"))
	var sources: Dictionary = w2.sources(data)
	sources["npcs"]["emma"]["familiarity"] = {}
	var result: String = ""
	for page: Dictionary in ReflectionRules.build_pages(sources, data, true):
		for i: int in range(page["lines"].size()):
			if page["explain"][i]["line"] == "emma_result":
				result = page["lines"][i]
	assert_eq(result, "Biscuit and Cooper said hello, and it went well.", "no record, no familiarity sentence")
	w2.free_all()


func test_emma_familiarity_needs_both_dogs_records() -> void:
	# `met` for Emma but nothing for Cooper (or the reverse) is not "knows Emma and Cooper".
	var data: DayData = DayData.load_default()
	var w := Fixtures.new()
	w.record_encounter(Fixtures.scenario("watch_then_leave"))
	for missing: String in ["emma", "cooper"]:
		var sources: Dictionary = w.sources(data)
		(sources["npcs"]["emma"]["familiarity"] as Dictionary).erase(missing)
		var result: String = "<none>"
		for page: Dictionary in ReflectionRules.build_pages(sources, data, true):
			for i: int in range(page["lines"].size()):
				if page["explain"][i]["line"] == "emma_result":
					result = page["lines"][i]
		assert_eq(result, NO, "without %s's record nothing is claimed" % missing)
	w.free_all()


func test_the_page_has_no_since_the_first_exit_wording() -> void:
	var w := Fixtures.new()
	w.record_encounter(Fixtures.scenario("greet_gradually"))
	w.snapshot_and_move({"stress": -6.0, "social_comfort": 6.0, "confidence": 6.0, "bond": 6.0})
	var lines: Dictionary = w.lines()
	for id: String in ["emma_chose", "emma_result", "emma_next"]:
		var text: String = str(lines.get(id, "")).to_lower()
		for word: String in ["compared", "easier", "bolder", "calmer", "closer to you", "more on edge", "less sure", "set out"]:
			assert_false(text.contains(word), "%s: '%s'" % [id, word])
	assert_true(str(lines["changed"]).to_lower().contains("compared with when you set out"), "it belongs on the closing page")
	w.free_all()


func test_no_encounter_means_no_emma_page() -> void:
	var w := Fixtures.new()
	var ids: Array[String] = []
	for page: Dictionary in w.pages():
		ids.append(str(page["id"]))
	assert_false("emma" in ids, "no encounter, no Emma page: " + str(ids))
	w.free_all()


func test_an_unknown_outcome_falls_back_to_neutral_wording() -> void:
	var data: DayData = DayData.load_default()
	var w := Fixtures.new()
	w.record_encounter(Fixtures.scenario("greet_gradually"))
	var sources: Dictionary = w.sources(data)
	sources["encounter"]["outcome"] = "SOMETHING_NEW"
	sources["encounter"]["tags"] = ["a_tag_from_the_future"]
	var lines: Dictionary = {}
	for page: Dictionary in ReflectionRules.build_pages(sources, data, true):
		for i: int in range(page["lines"].size()):
			lines[page["explain"][i]["line"]] = page["lines"][i]
	assert_eq(str(lines.get("emma_chose", NO)), "You and Biscuit stopped to see Emma and Cooper.", "neutral line")
	assert_false(lines.has("emma_result"), "no result claim for an outcome the data does not know")
	w.free_all()


func test_a_puppy_named_cooper_never_shares_the_name_with_emmas_dog() -> void:
	for scenario: String in ["greet_gradually", "decline", "overwhelmed_recovered_then_greet", "uneasy_give_room_then_leave"]:
		var lines: Array = _emma(scenario, "Cooper")
		var text: String = " ".join(lines)
		assert_true(text.contains("Emma's dog") or text.contains("Emma and her dog") or text.contains("her dog"), "%s: Emma's dog is described, not named: %s" % [scenario, text])
		assert_false(text.contains("Emma and Cooper"), "%s: %s" % [scenario, text])
	assert_eq(_emma("greet_gradually", "Cooper")[1], "Cooper and Emma's dog said hello, and it went well. Cooper feels comfortable with Emma and her dog now.", "exact wording")


func test_next_lines_are_at_most_two_and_never_prescribe_a_win() -> void:
	for name: String in PINS:
		var next: String = str(_emma(name)[2])
		assert_false(next.to_lower().contains("should"), "%s: %s" % [name, next])
		assert_false(next.to_lower().contains("must"), "%s: %s" % [name, next])
		assert_false(next.to_lower().contains("have to"), "%s: %s" % [name, next])

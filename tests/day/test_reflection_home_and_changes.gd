## The home page and the closing page (reflection-m2 T6, design §3.5, R9d2 conditions 1 and 2): `home_did`, `home_next`,
## `changed`, `still_out` and `home_end`, rendered by the real engine from real records (tests/day/reflection_fixtures.gd).
##  * home: only what the five flags prove ("took the leash", never "attached"); no consequence claim at home;
##  * changed: since-the-first-exit wording lives on this line ONLY; confidence and social comfort stay apart (isolated and
##    combined); a sub-threshold delta is "the same" and one quiet stat never implies "all the same"; energy is never named;
##    no snapshot means the neutral line; the deltas of the real encounter consequences are pinned;
##  * still_out: one line for what was not visited, never a reason; absent when both were met;
##  * home_end: the verified homecoming, or the neutral line;
##  * every outing shows at most four content pages and two "try next" lines.
extends "res://tests/test_case.gd"

const Fixtures := preload("res://tests/day/reflection_fixtures.gd")
const DayData := preload("res://scripts/day/day_data.gd")
const ClaimLint := preload("res://tests/day/claim_lint.gd")

const NONE: String = "<none>"
const C: String = "Compared with when you set out, "
const NEUTRAL: String = "That was your first walk together."


func _line(w: Variant, id: String, home: String = "bed") -> String:
	return str(w.lines(null, home).get(id, NONE))


func _world(facts: Array = []) -> Variant:
	var w := Fixtures.new()
	w.set_home_facts(facts)
	return w


# --- home_did ----------------------------------------------------------------------------------------


## R11a: the first home phrase names the puppy for EVERY non-empty subset of the five facts (no "it" or "its" before the name),
## with the name hazards and with no name at all ("your puppy"); the page stays silent for the empty subset.
func test_the_first_home_phrase_names_the_puppy_for_every_subset() -> void:
	var ids: Array = ["met", "fed", "played", "rested", "leash"]
	var pronoun := RegEx.create_from_string("\\b(it|its)\\b")
	for name: String in ["Biscuit", "Cooper", "Bond", "R2D2", "Calm", "WWWWWWWWWWWW", ""]:
		for mask: int in range(1, 32):
			var facts: Array = []
			for i: int in 5:
				if mask & (1 << i):
					facts.append(ids[i])
			var w: Variant = _world(facts)
			w.state.puppy.name = name
			var text: String = _line(w, "home_did")
			var shown: String = name if name != "" else "your puppy"
			var at: int = text.find(shown)
			assert_true(at >= 0, "%s %s: the first phrase names the puppy: %s" % [name, facts, text])
			var first_pronoun: RegExMatch = pronoun.search(text)
			assert_true(first_pronoun == null or at < first_pronoun.get_start(), "%s %s: no pronoun before the name: %s" % [name, facts, text])
			assert_true(text.begins_with("You "), "%s %s: starts with You: %s" % [name, facts, text])
			w.free_all()
	var empty: Variant = _world([])
	assert_eq(_line(empty, "home_did"), NONE, "no fact, no home line")
	empty.free_all()


func test_the_home_items_have_a_first_phrase_that_names_the_puppy() -> void:
	var data: DayData = DayData.load_default()
	for item: Dictionary in data.get_home_items():
		assert_true(str(item["first"]).contains("{puppy}"), "%s: its first phrase has the {puppy} slot: %s" % [item["id"], item["first"]])
	var fallback: DayData = DayData.new()
	for item: Dictionary in fallback.get_home_items():
		assert_true(str(item["first"]).contains("{puppy}"), "fallback %s: the first phrase has the {puppy} slot" % item["id"])


func test_home_did_says_only_what_the_flags_prove() -> void:
	var cases: Array = [
		[["met"], "You said hello to Biscuit."],
		[["fed"], "You filled Biscuit's bowl."],
		[["played"], "You chose to play with Biscuit."],
		[["rested"], "You let Biscuit nap."],
		[["leash"], "You took Biscuit's leash."],
		[["met", "leash"], "You said hello to Biscuit and took the leash."],
		[["fed", "played", "rested"], "You filled Biscuit's bowl, chose to play with it and let it nap."],
		[["met", "fed", "played", "rested", "leash"], "You said hello to Biscuit, filled its bowl, chose to play with it, let it nap and took the leash."],
	]
	for c: Array in cases:
		var w: Variant = _world(c[0])
		assert_eq(_line(w, "home_did"), c[1], str(c[0]))
		w.free_all()


func test_a_home_with_nothing_recorded_is_silent_and_claims_nothing() -> void:
	var w: Variant = _world([])
	for id: String in ["home_did", "home_next"]:
		assert_eq(_line(w, id), NONE, id)
	w.free_all()


func test_the_leash_is_collected_never_attached() -> void:
	var w: Variant = _world(["leash"])
	var text: String = _line(w, "home_did").to_lower()
	for word: String in ["attached", "clipped", "fastened", "walked on", "on the leash"]:
		assert_false(text.contains(word), word)
	w.free_all()


func test_only_exact_true_flags_count_at_home() -> void:
	var w := Fixtures.new()
	w.state.set_flag("day1.fed_puppy", "true")
	w.state.set_flag("day1.played_with_puppy", 1)
	assert_eq(_line(w, "home_did"), NONE, "strings and numbers are not facts")
	w.free_all()


func test_home_next_offers_only_what_was_not_done_and_only_after_something_was() -> void:
	var cases: Array = [
		[["met"], "The toy basket and a nap are there for another time."],
		[["met", "played"], "A nap is there for another time."],
		[["met", "rested"], "The toy basket is there for another time."],
		[["played", "rested"], NONE],
		[["fed", "played", "rested", "met", "leash"], NONE],
		[[], NONE],
	]
	for c: Array in cases:
		var w: Variant = _world(c[0])
		assert_eq(_line(w, "home_next"), c[1], str(c[0]))
		w.free_all()


# --- home_end ----------------------------------------------------------------------------------------


func test_home_end_follows_the_verified_homecoming() -> void:
	var w := Fixtures.new()
	assert_eq(_line(w, "home_end", "bed"), "Back home, Biscuit lay down beside its bed.")
	assert_eq(_line(w, "home_end", "beside"), "Back home, Biscuit lay down beside you.")
	assert_eq(_line(w, "home_end", "sit"), "Back home, Biscuit sat down beside you.")
	assert_eq(_line(w, "home_end", "none"), "Biscuit came home with you.")
	assert_eq(_line(w, "home_end", "nonsense"), "Biscuit came home with you.", "an unknown home is the neutral line")
	w.free_all()


# --- changed -----------------------------------------------------------------------------------------


func _changed(moves: Dictionary) -> String:
	var w := Fixtures.new()
	w.snapshot_and_move(moves)
	var text: String = _line(w, "changed")
	w.free_all()
	return text


func test_isolated_deltas() -> void:
	assert_eq(_changed({"social_comfort": 6.0}), C + "Biscuit is a little easier around other dogs.")
	assert_eq(_changed({"confidence": 6.0}), C + "Biscuit is a little bolder with new things.")
	assert_eq(_changed({"social_comfort": -6.0}), C + "Biscuit is a little less sure around other dogs.")
	assert_eq(_changed({"confidence": -6.0}), C + "Biscuit is a little less sure with new things.")
	assert_eq(_changed({"bond": 6.0}), C + "Biscuit feels a little closer to you.")
	assert_eq(_changed({"stress": -6.0}), C + "Biscuit is calmer.")
	assert_eq(_changed({"stress": 6.0}), C + "Biscuit is a little more on edge.")


func test_confidence_and_social_comfort_stay_apart() -> void:
	# R9d2 condition 1: confidence alone never speaks about other dogs, social comfort alone never about new things.
	assert_false(_changed({"confidence": 6.0}).contains("dogs"), "confidence up says nothing about dogs")
	assert_false(_changed({"confidence": -6.0}).contains("dogs"), "confidence down says nothing about dogs")
	assert_false(_changed({"social_comfort": 6.0}).contains("new things"), "social up says nothing about new things")
	assert_false(_changed({"social_comfort": -6.0}).contains("new things"), "social down says nothing about new things")


func test_combined_deltas_are_not_one_sided() -> void:
	assert_eq(_changed({"social_comfort": 6.0, "confidence": 6.0}), C + "Biscuit is a little easier around other dogs and a little bolder with new things.")
	assert_eq(_changed({"social_comfort": 6.0, "confidence": -6.0}), C + "Biscuit is a little easier around other dogs, but a little less sure with new things.")
	assert_eq(_changed({"social_comfort": -6.0, "confidence": 6.0}), C + "Biscuit is a little bolder with new things, but a little less sure around other dogs.")
	assert_eq(_changed({"social_comfort": -6.0, "confidence": -6.0}), C + "Biscuit is a little less sure around other dogs and with new things.")
	assert_eq(_changed({"stress": 6.0, "social_comfort": -6.0, "confidence": -6.0}), C + "Biscuit is a little more on edge, less sure around other dogs and less sure with new things.")
	assert_eq(_changed({"stress": 6.0, "social_comfort": -6.0}), C + "Biscuit is a little more on edge and less sure around other dogs.")
	assert_eq(_changed({"stress": 6.0, "confidence": -6.0}), C + "Biscuit is a little more on edge and less sure with new things.")
	assert_eq(_changed({"stress": 6.0, "social_comfort": 6.0}), C + "Biscuit is a little easier around other dogs, and a little more on edge.")
	assert_eq(_changed({"stress": 6.0, "confidence": 6.0}), C + "Biscuit is a little bolder with new things, and a little more on edge.")
	assert_eq(_changed({"bond": 6.0, "stress": -6.0}), C + "Biscuit feels a little closer to you and is calmer.")


func test_a_loss_is_never_dropped_in_favour_of_a_gain() -> void:
	# Every pairing with a drop in confidence or social comfort must say the drop.
	for gain: String in ["bond", "stress_down", "social_up", "confidence_up"]:
		for loss: String in ["social_comfort", "confidence"]:
			var moves: Dictionary = {loss: -6.0}
			match gain:
				"bond":
					moves["bond"] = 6.0
				"stress_down":
					moves["stress"] = -6.0
				"social_up":
					if loss == "social_comfort":
						continue
					moves["social_comfort"] = 6.0
				"confidence_up":
					if loss == "confidence":
						continue
					moves["confidence"] = 6.0
			var phrase: String = "less sure around other dogs" if loss == "social_comfort" else "less sure with new things"
			assert_true(_changed(moves).contains(phrase), "%s: %s" % [str(moves), _changed(moves)])


func test_a_sub_threshold_move_is_the_same_and_one_quiet_stat_is_not_all_the_same() -> void:
	assert_eq(_changed({"confidence": 2.9, "social_comfort": -2.9, "stress": 2.9, "bond": 2.9}), C + "Biscuit is much the same, which is a fine start.", "all four below the threshold")
	assert_eq(_changed({"confidence": 3.0}), C + "Biscuit is a little bolder with new things.", "exactly the threshold counts")
	var stress_only: String = _changed({"stress": 6.0, "confidence": 2.0})
	assert_false(stress_only.contains("much the same"), "one moved stat: " + stress_only)
	var bond_only: String = _changed({"bond": 6.0, "social_comfort": 1.0})
	assert_false(bond_only.contains("much the same"), "one moved stat: " + bond_only)
	assert_true(bond_only.contains("closer"), bond_only)


func test_energy_is_never_mentioned() -> void:
	for moves: Dictionary in [{"energy": -30.0}, {"energy": 30.0}, {"energy": -30.0, "confidence": 6.0}, {"energy": -30.0, "stress": 6.0}]:
		var text: String = _changed(moves).to_lower()
		for word: String in ["energy", "tired", "sleepy", "worn", "rested"]:
			assert_false(text.contains(word), "%s: %s" % [str(moves), text])
	assert_eq(_changed({"energy": -30.0}), C + "Biscuit is much the same, which is a fine start.", "only energy moved: still the same")


func test_no_snapshot_means_the_neutral_line_and_no_comparison() -> void:
	var w := Fixtures.new()
	w.state.puppy.set_stat("confidence", 90.0)
	w.state.puppy.set_stat("stress", 5.0)
	assert_eq(_line(w, "changed"), NEUTRAL)
	for text: String in w.lines().values():
		assert_false(text.to_lower().contains("compared"), text)
	w.free_all()
	var broken := Fixtures.new()
	broken.state.set_flag("day1.outing_snapshot", {"stress": "high"})
	assert_eq(_line(broken, "changed"), NEUTRAL, "a malformed snapshot is no snapshot")
	broken.free_all()


func test_since_the_first_exit_wording_is_on_the_changed_line_only() -> void:
	for moves: Dictionary in [{"social_comfort": 6.0}, {"stress": 6.0}, {"bond": 6.0, "stress": -6.0}, {}]:
		var w := Fixtures.new()
		w.record_encounter(Fixtures.scenario("greet_gradually"))
		w.talk_to_wilson("approach_slowly", 0.0, 80.0)
		w.snapshot_and_move(moves)
		var lines: Dictionary = w.lines()
		for id: String in lines:
			if id == "changed":
				continue
			var text: String = str(lines[id]).to_lower()
			for word: String in ["compared", "set out", "easier", "bolder", "calmer", "closer to you", "more on edge", "less sure", "much the same"]:
				assert_false(text.contains(word), "%s says '%s'" % [id, word])
		w.free_all()


# --- the deltas of the REAL encounter consequences -------------------------------------------------------


func _after(scenario: String) -> String:
	var w := Fixtures.new()
	w.snapshot_and_move({})
	w.record_encounter(Fixtures.scenario(scenario), true)
	var text: String = _line(w, "changed")
	w.free_all()
	return text


func test_the_real_consequences_read_as_the_recorded_moves() -> void:
	# POSITIVE_GREETING: confidence +4, social comfort +5. SUCCESSFUL_INTERVENTION: bond +4, stress -3.
	# OVERWHELMED: stress +8, confidence -3, social comfort -3; recovered: stress +3, the rest below the threshold.
	# CALM_OBSERVATION and DECLINED move nothing the card names.
	assert_eq(_after("greet_gradually"), C + "Biscuit is a little easier around other dogs and a little bolder with new things.")
	assert_eq(_after("uneasy_give_room_then_leave"), C + "Biscuit feels a little closer to you and is calmer.")
	assert_eq(_after("overwhelmed_walk_away"), C + "Biscuit is a little more on edge, less sure around other dogs and less sure with new things.")
	assert_eq(_after("overwhelmed_give_room"), C + "Biscuit is a little more on edge.")
	assert_eq(_after("watch_then_leave"), C + "Biscuit is much the same, which is a fine start.")
	assert_eq(_after("decline"), C + "Biscuit is much the same, which is a fine start.")


# --- still_out ---------------------------------------------------------------------------------------


func test_still_out_names_what_was_not_visited_and_gives_no_reason() -> void:
	var w := Fixtures.new()
	assert_eq(_line(w, "still_out"), "Another time, you could say hello to Emma and Cooper and Mrs. Wilson.", "nothing visited")
	w.record_encounter(Fixtures.scenario("greet_gradually"))
	assert_eq(_line(w, "still_out"), "Another time, you could say hello to Mrs. Wilson.", "only Emma visited")
	w.talk_to_wilson("")
	assert_eq(_line(w, "still_out"), NONE, "both visited: no invitation")
	w.free_all()
	var v := Fixtures.new()
	v.talk_to_wilson("")
	assert_eq(_line(v, "still_out"), "Another time, you could say hello to Emma and Cooper.", "only Mrs. Wilson visited")
	v.free_all()


func test_still_out_never_blames_or_explains() -> void:
	var w := Fixtures.new()
	var text: String = _line(w, "still_out").to_lower()
	for word: String in ["didn't", "did not", "missed", "forgot", "skipped", "cancel", "never", "unfinished", "should"]:
		assert_false(text.contains(word), word)
	w.free_all()


# --- page budget -------------------------------------------------------------------------------------


func _budget(w: Variant, label: String) -> void:
	var pages: Array[Dictionary] = w.pages()
	assert_true(pages.size() <= 4, "%s: at most four content pages (%d)" % [label, pages.size()])
	var next_lines: int = 0
	for page: Dictionary in pages:
		for entry: Dictionary in page["explain"]:
			if str(entry["line"]) in DayData.NEXT_LINES:
				next_lines += 1
	assert_true(next_lines <= 2, "%s: at most two 'try next' lines (%d)" % [label, next_lines])
	assert_true(not pages.is_empty() and pages[-1]["id"] == "looking", "%s: the last page is Looking back" % label)


func test_every_history_stays_within_the_page_and_next_budget() -> void:
	for name: String in Fixtures.SCENARIOS:
		for facts: Array in [[], ["met", "fed", "played", "rested", "leash"]]:
			var w: Variant = _world(facts)
			w.record_encounter(Fixtures.scenario(name), true)
			w.talk_to_wilson("sniff_first", 90.0, 90.0)
			w.find(["cat", "frog"])
			w.arrive_at_park()
			_budget(w, "%s %s" % [name, str(facts)])
			w.free_all()


func test_a_quiet_outing_shows_home_and_looking_back_without_a_list_of_absences() -> void:
	var w: Variant = _world(["met", "leash"])
	var ids: Array[String] = []
	for page: Dictionary in w.pages():
		ids.append(str(page["id"]))
	assert_eq(ids, ["home", "looking"], "Home plus Looking back")
	var looking: String = " ".join(w.lines().values())
	assert_eq(str(w.lines()["still_out"]), "Another time, you could say hello to Emma and Cooper and Mrs. Wilson.", "one invitation line")
	assert_false(looking.to_lower().contains("not "), "no list of absences: " + looking)
	w.free_all()


func test_nothing_recorded_at_all_is_one_neutral_page() -> void:
	var w: Variant = _world([])
	var pages: Array[Dictionary] = w.pages()
	assert_eq(pages.size(), 1, "only Looking back")
	assert_eq(pages[0]["id"], "looking")
	assert_eq(w.lines()["changed"], NEUTRAL)
	assert_eq(w.lines()["home_end"], "Back home, Biscuit lay down beside its bed.", "the verified homecoming still shows")
	w.free_all()


func test_every_closing_and_home_line_passes_the_linter() -> void:
	var data: DayData = DayData.load_default()
	var failures: Array[String] = []
	for facts: Array in [[], ["met"], ["fed", "leash"], ["met", "fed", "played", "rested", "leash"]]:
		for moves: Dictionary in [{}, {"stress": 6.0}, {"confidence": 6.0, "social_comfort": -6.0}, {"bond": 6.0, "stress": -6.0}, {"social_comfort": 6.0}]:
			for home: String in ["bed", "beside", "sit", "none"]:
				var w: Variant = _world(facts)
				w.snapshot_and_move(moves)
				failures.append_array(ClaimLint.lint_pages(w.sources(data, home), data))
				w.free_all()
	assert_eq(failures, [] as Array[String], "no home or closing line lies")


## QA round 1: whatever combination of the three measured stats moved, the line keeps EVERY moved stat (a first-match rule must not
## swallow a simultaneous change). Only the moved stats are asserted present (unmoved ones are not asserted absent). Bond and energy stay out (bond alone is its own rule).
func test_every_combination_of_stress_confidence_and_social_changes_keeps_each_moved_stat() -> void:
	var moves_for: Dictionary = {"up": 6.0, "down": -6.0}
	var words: Dictionary = {
		"stress": {"up": ["on edge"], "down": ["calmer"]},
		"confidence": {"up": ["bolder with new things"], "down": ["less sure with new things", "less sure around other dogs and with new things"]},
		"social_comfort": {"up": ["easier around other dogs"], "down": ["less sure around other dogs", "less sure around other dogs and with new things"]},
	}
	var states: Array = ["same", "up", "down"]
	for stress: String in ["same", "up"]:  # stress DOWN is named only on its own or with bond up: a documented summary choice (verification.md)
		for confidence: String in states:
			for social: String in states:
				var moves: Dictionary = {}
				var chosen: Dictionary = {"stress": stress, "confidence": confidence, "social_comfort": social}
				for stat: String in chosen:
					if chosen[stat] != "same":
						moves[stat] = moves_for[chosen[stat]]
				if moves.is_empty():
					continue
				var text: String = _changed(moves)
				for stat: String in chosen:
					if chosen[stat] == "same":
						continue
					var found: bool = false
					for phrase: String in words[stat][chosen[stat]]:
						found = found or text.contains(phrase)
					assert_true(found, "%s keeps the %s change (%s): %s" % [chosen, stat, chosen[stat], text])


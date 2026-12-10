## The claim linter (tests/day/claim_lint.gd) checked three ways (reflection-m2 T3, R9d2 condition 4):
##  1. the SHIPPED wording passes it, statically (the unexpanded templates against their own `when`) and dynamically
##     (every rendered line of every real coherent history against the sources);
##  2. the linter itself is checked by MUTATION, independent of any golden output: a lying line is built for each claim
##     family and the linter must name that family, and the same lie rendered against sources with no record must be caught
##     by the dynamic layer too. A linter that passes everything would pass test 1, so this is the test that matters;
##  3. a puppy name never fools it (Cooper, Bond, Calm, Stress, R2D2, twelve wide characters, non-Latin).
## The linter is a regression aid, not a proof that all language is true (human wording review stays the gate).
extends "res://tests/test_case.gd"

const ClaimLint := preload("res://tests/day/claim_lint.gd")
const Fixtures := preload("res://tests/day/reflection_fixtures.gd")
const DayData := preload("res://scripts/day/day_data.gd")

const NAMES: Array[String] = ["Cooper", "cooper", "Bond", "Calm", "Calmer", "Stress", "R2D2", "ＡＢＣＤＥＦＧＨＩＪＫＬ", "ビスケット", "Émile", "Mrs. Wilson"]

## The `when` that licenses each family (the positive controls): the lying rule with this `when` must lint clean.
const LICENSES: Dictionary = {
	"too_much": {"outcome": "OVERWHELMED"},
	"not_too_much": {"outcome": "SUCCESSFUL_INTERVENTION", "tags_all": ["noticed_discomfort"]},
	"continue_greeting": {"tags_all": ["pushed_past_discomfort"]},
	"help_recover": {"tags_all": ["recovered"]},
	"later_hello": {"outcome": "OVERWHELMED", "tags_all": ["greeted"]},
	"stepped_in_early": {"tags_all": ["noticed_discomfort"]},
	"gave_room": {"tags_all": ["stepped_back"]},
	"asked_hold": {"tags_all": ["asked_owner"]},
	"ended_meeting": {"tags_all": ["ended_early"]},
	"went_well": {"outcome": "POSITIVE_GREETING", "tags_all": ["greeted"]},
	"comfortable_emma": {"npc": {"emma": {"familiarity": {"emma": "comfortable", "cooper": "comfortable"}}}},
	"knows_emma": {"npc": {"emma": {"familiarity": {"emma": "met", "cooper": "met"}}}},
	"knows_her": {"npc": {"mrs_wilson": {"familiarity": {"mrs_wilson": "met"}}}},
	"familiar_face": {"npc": {"mrs_wilson": {"familiarity": {"mrs_wilson": "comfortable"}}}},
	"enjoyed": {"npc": {"mrs_wilson": {"tags_any": ["puppy_enjoyed_petting"]}}},
	"held_back": {"npc": {"mrs_wilson": {"tags_any": ["puppy_avoided_petting"]}}},
	"fine_with": {"npc": {"mrs_wilson": {"tags_any": ["puppy_avoided_petting"]}}},
	"chat": {"npc": {"mrs_wilson": {"met": true}}},
	"not_ready_for_pets": {"npc": {"mrs_wilson": {"tags_any": ["petting_declined_politely"]}}},
	"go_slowly": {"npc": {"mrs_wilson": {"tags_any": ["asked_to_go_slowly"]}}},
	"sniff_first": {"npc": {"mrs_wilson": {"tags_any": ["let_puppy_sniff_first"]}}},
	"nothing_pushed": {"npc": {"mrs_wilson": {"tags_any": ["petting_declined_politely"]}}},
	"no_greeting": {"outcome": "CALM_OBSERVATION", "tags_none": ["greeted"]},
	"watched": {"tags_all": ["watched_from_distance"]},
	"walked_away": {"tags_all": ["walked_away"]},
	"slow_hello": {"tags_all": ["approached_gradually"]},
	"close_distance": {"outcome": "POSITIVE_GREETING", "tags_all": ["approached_gradually"]},
	"home_bed": {"home": "bed"},
	"home_beside": {"home": "beside"},
	"home_sit": {"home": "sit"},
	"easier_dogs": {"delta": {"social_comfort": "up"}},
	"bolder": {"delta": {"confidence": "up"}},
	"closer": {"delta": {"bond": "up"}},
	"on_edge": {"delta": {"stress": "up"}},
	"less_sure_dogs": {"delta": {"social_comfort": "down"}},
	"less_sure_new": {"delta": {"confidence": "down"}},
	"calmer": {"delta": {"stress": "down"}},
	"much_same": {"delta": {"bond": "same", "confidence": "same", "social_comfort": "same", "stress": "same"}},
	"compared": {"delta": {"stress": "down"}},
	"every_surprise": {"discoveries": "all"},
	"more_surprises": {"discoveries": "some"},
	"park": {"park": true},
}


func _family_ids() -> Array[String]:
	var out: Array[String] = []
	for family: Dictionary in ClaimLint.FAMILIES:
		out.append(family["id"])
	return out


func _line_for(family_id: String) -> String:
	return "changed" if family_id in ClaimLint.DELTA_PHRASE_FAMILIES else "emma_chose"


func _sample(family_id: String) -> String:
	for family: Dictionary in ClaimLint.FAMILIES:
		if family["id"] == family_id:
			return family["sample"]
	return ""


func _violations_naming(violations: Array[String], family_id: String) -> int:
	var count: int = 0
	for v: String in violations:
		if v.contains("'%s'" % family_id):
			count += 1
	return count


# --- 1. the shipped wording -----------------------------------------------------------------------


func test_shipped_templates_pass_the_static_layer() -> void:
	var root: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/day/day.json"))
	assert_true(root is Dictionary and (root as Dictionary).get("reflection") is Dictionary, "day.json reflection read")
	assert_eq(ClaimLint.lint_raw(root["reflection"]), [] as Array[String], "every shipped rule is licensed by its own when")
	assert_eq(ClaimLint.lint_pieces(DayData.load_default()), [] as Array[String], "home phrases, fragments and titles")


func test_every_family_has_a_license_and_a_lying_sample() -> void:
	var ids: Array[String] = _family_ids()
	for id: String in ids:
		var never: bool = id == "stayed_calm"  # a pure ban: nothing licenses it
		assert_true(never != LICENSES.has(id), "positive control for " + id)
		assert_true(not _sample(id).is_empty(), "sample for " + id)
	for id: Variant in LICENSES:
		assert_true(str(id) in ids, "license names a real family: " + str(id))


func test_every_family_is_used_by_shipped_wording_or_is_a_pure_guard() -> void:
	# A family no shipped rule uses is still a guard (stayed_calm is a pure ban), but the table must not rot into
	# patterns that match nothing: the ones the shipped data uses are named here, the rest must be listed on purpose.
	var root: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/day/day.json"))
	var guards_only: Array[String] = ["stayed_calm"]
	for family: Dictionary in ClaimLint.FAMILIES:
		if family["id"] in guards_only:
			continue
		var used: bool = false
		for line: Variant in (root["reflection"] as Dictionary):
			if not root["reflection"][line] is Array:
				continue
			for rule: Variant in root["reflection"][line]:
				if rule is Dictionary and rule.get("text") is String and ClaimLint._matches(family["re"], rule["text"]):
					used = true
		var phrase_text: String = JSON.stringify(root.get("phrases", {})) + JSON.stringify(root.get("home_items", []))
		if not used and not ClaimLint._matches(family["re"], phrase_text):
			push_warning("claim family '%s' matches no shipped wording" % family["id"])
		assert_true(used or ClaimLint._matches(family["re"], phrase_text), "family %s is exercised by the shipped wording" % family["id"])


func test_shipped_histories_pass_the_dynamic_layer() -> void:
	var data: DayData = DayData.load_default()
	var failures: Array[String] = []
	var checked: int = 0
	for name: String in Fixtures.SCENARIOS:
		for home: String in ["bed", "beside", "sit", "none"]:
			var w := Fixtures.new()
			w.record_encounter(Fixtures.scenario(name))
			w.set_home_facts(["met", "fed"] if home != "none" else [])
			failures.append_array(ClaimLint.lint_pages(w.sources(data, home), data))
			checked += 1
			w.free_all()
	assert_eq(failures, [] as Array[String], "no rendered line lies")
	assert_eq(checked, Fixtures.SCENARIOS.size() * 4, "every scenario at every home")


func test_shipped_histories_with_wilson_and_deltas_pass_the_dynamic_layer() -> void:
	var data: DayData = DayData.load_default()
	var failures: Array[String] = []
	var wilson_choices: Array[Array] = [["", 0.0, 50.0], ["approach_slowly", 0.0, 80.0], ["sniff_first", 0.0, 80.0], ["approach_slowly", 90.0, 80.0], ["sniff_first", 90.0, 80.0], ["decline", 0.0, 50.0]]
	var moves: Array[Dictionary] = [{}, {"stress": 6.0}, {"stress": -6.0}, {"social_comfort": 6.0}, {"confidence": 6.0}, {"bond": 6.0}, {"social_comfort": -6.0}, {"confidence": -6.0}, {"confidence": 6.0, "social_comfort": -6.0}, {"stress": 1.0, "confidence": 1.0}]
	for wilson: Array in wilson_choices:
		for move: Dictionary in moves:
			var w := Fixtures.new()
			w.record_encounter(Fixtures.scenario("greet_gradually"))
			w.talk_to_wilson(wilson[0], wilson[1], wilson[2])
			w.snapshot_and_move(move)
			w.find(["bone"])
			w.arrive_at_park()
			failures.append_array(ClaimLint.lint_pages(w.sources(data), data))
			w.free_all()
	assert_eq(failures, [] as Array[String], "no rendered line lies with Mrs. Wilson and deltas")


# --- 2. the linter checked by mutation ------------------------------------------------------------


func test_a_lying_rule_for_each_family_is_named() -> void:
	for id: String in _family_ids():
		var violations: Array[String] = ClaimLint.lint_rule(_line_for(id), {}, _sample(id))
		assert_true(_violations_naming(violations, id) >= 1, "unlicensed '%s' is flagged (%s)" % [id, str(violations)])


func test_each_license_makes_its_family_clean() -> void:
	for id: String in _family_ids():
		if not LICENSES.has(id):
			continue
		var violations: Array[String] = ClaimLint.lint_rule(_line_for(id), LICENSES[id], _sample(id))
		assert_eq(_violations_naming(violations, id), 0, "licensed '%s' is accepted (%s)" % [id, str(violations)])


func test_a_when_that_does_not_guarantee_the_fact_is_still_a_lie() -> void:
	# tags_any with two tags does not guarantee either one; an outcome list wider than the license does not guarantee it.
	var wide_tags: Dictionary = {"tags_any": ["noticed_discomfort", "stepped_back"]}
	assert_true(_violations_naming(ClaimLint.lint_rule("emma_chose", wide_tags, "You stepped in early when {puppy} looked uneasy."), "stepped_in_early") >= 1, "two-tag tags_any")
	var wide_outcome: Dictionary = {"outcome": ["OVERWHELMED", "CALM_OBSERVATION"]}
	assert_true(_violations_naming(ClaimLint.lint_rule("emma_chose", wide_outcome, "It became too much for {puppy}."), "too_much") >= 1, "wider outcome list")
	var wrong_tag: Dictionary = {"tags_all": ["recovered"]}
	assert_true(_violations_naming(ClaimLint.lint_rule("emma_chose", wrong_tag, "You chose to continue the greeting."), "continue_greeting") >= 1, "a different tag")
	var tags_none: Dictionary = {"tags_none": ["greeted"]}
	assert_true(_violations_naming(ClaimLint.lint_rule("emma_chose", tags_none, "There was no greeting this time."), "no_greeting") >= 1, "no_greeting without CALM_OBSERVATION")
	var wilson_other: Dictionary = {"npc": {"mrs_wilson": {"tags_any": ["puppy_enjoyed_petting"]}}}
	assert_true(_violations_naming(ClaimLint.lint_rule("wilson_result", wilson_other, "{puppy} held back from being petted."), "held_back") >= 1, "the other petting tag")
	var familiarity_low: Dictionary = {"npc": {"mrs_wilson": {"familiarity": {"mrs_wilson": "unfamiliar"}}}}
	assert_true(_violations_naming(ClaimLint.lint_rule("wilson_result", familiarity_low, "Mrs. Wilson is a familiar face now."), "familiar_face") >= 1, "a familiar face needs at least met")


func test_calm_observation_alone_licenses_neither_stayed_calm_nor_nothing_was_pushed() -> void:
	# R9d2 condition 1: CALM_OBSERVATION is the catch-all outcome (it also covers walked-away and ended-early, no recovery).
	var calm: Dictionary = {"outcome": "CALM_OBSERVATION"}
	for text: String in ["{puppy} stayed calm.", "{puppy} remained relaxed with {emma_and_cooper}.", "It went calmly.", "{puppy} felt settled."]:
		assert_true(_violations_naming(ClaimLint.lint_rule("emma_result", calm, text), "stayed_calm") >= 1, text)
	assert_true(_violations_naming(ClaimLint.lint_rule("emma_result", calm, "Nothing was pushed."), "nothing_pushed") >= 1, "nothing was pushed")
	var observed: Dictionary = {"outcome": "CALM_OBSERVATION", "tags_all": ["watched_from_distance"]}
	assert_true(_violations_naming(ClaimLint.lint_rule("emma_result", observed, "Nothing was pushed."), "nothing_pushed") >= 1, "even watching proves no choice about pressure")


func test_confidence_and_social_comfort_stay_apart() -> void:
	# R9d2 condition 1: one stat's delta never licenses the other's wording, and one quiet stat never licenses "much the same".
	var confidence_up: Dictionary = {"delta": {"confidence": "up"}}
	assert_true(_violations_naming(ClaimLint.lint_rule("changed", confidence_up, "{puppy} is a little easier around other dogs."), "easier_dogs") >= 1, "confidence up does not license easier around dogs")
	var comfort_up: Dictionary = {"delta": {"social_comfort": "up"}}
	assert_true(_violations_naming(ClaimLint.lint_rule("changed", comfort_up, "{puppy} is a little bolder with new things."), "bolder") >= 1, "social comfort up does not license bolder")
	var one_same: Dictionary = {"delta": {"stress": "same"}}
	assert_true(_violations_naming(ClaimLint.lint_rule("changed", one_same, "{puppy} is much the same."), "much_same") >= 1, "one same stat is not all the same")
	var three_same: Dictionary = {"delta": {"bond": "same", "confidence": "same", "stress": "same"}}
	assert_true(_violations_naming(ClaimLint.lint_rule("changed", three_same, "{puppy} is much the same."), "much_same") >= 1, "three of four same is not all same")


func test_delta_wording_is_licensed_only_on_the_changed_line() -> void:
	var when: Dictionary = {"delta": {"stress": "down"}}
	var on_changed: Array[String] = ClaimLint.lint_rule("changed", when, "{puppy} is calmer.")
	var elsewhere: Array[String] = ClaimLint.lint_rule("emma_result", when, "{puppy} is calmer.")
	assert_eq(on_changed, [] as Array[String], "the closing page may say it")
	assert_true(elsewhere.size() >= 1, "no other line may: " + str(elsewhere))


func test_lying_lines_are_caught_by_the_dynamic_layer_too() -> void:
	# The same lies rendered against sources with NO record: every family must be caught from the facts, not from a when.
	var data: DayData = DayData.load_default()
	var w := Fixtures.new()
	var bare: Dictionary = w.sources(data, "none")
	for id: String in _family_ids():
		var text: String = _sample(id).replace("{puppy}", ClaimLint.NAME_PLACEHOLDER).replace("{emma_and_cooper}", "Emma and her dog").replace("{cooper}", "Emma's dog").replace("{found}", "the bone").replace("{missing_hint}", "")
		var violations: Array[String] = ClaimLint.lint_rendered(_line_for(id), text, bare, data)
		assert_true(_violations_naming(violations, id) >= 1, "'%s' on an empty record is flagged (%s)" % [id, str(violations)])
	w.free_all()


func test_a_real_history_with_one_fact_removed_loses_its_wording() -> void:
	# Take a real OVERWHELMED history, render, then strip a single fact from the SOURCES and lint the unchanged text.
	var data: DayData = DayData.load_default()
	var w := Fixtures.new()
	w.record_encounter(Fixtures.scenario("overwhelmed_give_room"))
	var sources: Dictionary = w.sources(data)
	var tags: Array = (sources["encounter"]["tags"] as Array).duplicate()
	var lines: Dictionary = w.lines(data)
	var emma_text: String = str(lines.get("emma_result", "")) + " " + str(lines.get("emma_chose", ""))
	assert_true(emma_text.contains("help it recover") or emma_text.contains("too much"), "a real overwhelmed line says it: " + emma_text)
	var without_recovered: Dictionary = sources.duplicate(true)
	tags.erase("recovered")
	without_recovered["encounter"]["tags"] = tags
	var violations: Array[String] = ClaimLint.lint_rendered("emma_result", emma_text.replace(str(sources["puppy"]["name"]), ClaimLint.NAME_PLACEHOLDER), without_recovered, data)
	if emma_text.contains("help it recover"):
		assert_true(_violations_naming(violations, "help_recover") >= 1, "the recovery claim is caught when the record has no `recovered`")
	var not_overwhelmed: Dictionary = sources.duplicate(true)
	not_overwhelmed["encounter"]["outcome"] = "CALM_OBSERVATION"
	var violations2: Array[String] = ClaimLint.lint_rendered("emma_result", emma_text.replace(str(sources["puppy"]["name"]), ClaimLint.NAME_PLACEHOLDER), not_overwhelmed, data)
	assert_true(_violations_naming(violations2, "too_much") >= 1, "'too much' is caught when the outcome is not OVERWHELMED")
	w.free_all()


# --- placement and content checks that need no fact -------------------------------------------------


func test_content_rules() -> void:
	var cases: Array[Array] = [
		["emma_chose", "You should have waited.", "respect list"],
		["emma_chose", "That was a mistake.", "respect list"],
		["emma_chose", "{puppy} failed the greeting.", "respect list"],
		["emma_chose", "You met both dogs.", "Emma has one dog"],
		["emma_chose", "The dogs said hello.", "Emma has one dog"],
		["emma_chose", "You stepped back.", "stepped back"],
		["emma_chose", "You met 2 dogs.", "no digit"],
		["emma_chose", "{cooper} was nervous.", "no state for Cooper"],
		["emma_chose", "{cooper} seemed shy.", "no state for Cooper"],
		["home_did", "{puppy} ate its dinner.", "claims more than"],
		["home_did", "{puppy} enjoyed the toy.", "claims more than"],
		["home_end", "{puppy} slept soundly.", "claims more than"],
	]
	for c: Array in cases:
		var violations: Array[String] = ClaimLint.lint_rule(c[0], {}, c[1])
		var hit: bool = false
		for v: String in violations:
			hit = hit or v.contains(c[2])
		assert_true(hit, "%s is flagged for '%s' (%s)" % [c[1], c[2], str(violations)])
	var clean: Array[String] = ClaimLint.lint_rule("emma_chose", {}, "You and {puppy} met {emma_and_cooper}.")
	assert_eq(clean, [] as Array[String], "a plain sentence is clean")


func test_missing_hint_and_found_placement() -> void:
	var walk: Array[String] = ClaimLint.lint_rule("walk", {"discoveries": "some"}, "You found {found}. {missing_hint}")
	assert_eq(walk, [] as Array[String], "the walk line may use both")
	assert_true(ClaimLint.lint_rule("emma_chose", {"discoveries": "some"}, "You found {found}. {missing_hint}").size() >= 1, "{missing_hint} outside walk")
	assert_true(ClaimLint.lint_rule("walk", {}, "You found {found}.").size() >= 1, "{found} needs discoveries")
	assert_true(ClaimLint.lint_rule("walk", {"discoveries": "all"}, "You found it. {missing_hint}").size() >= 1, "{missing_hint} needs none or some")


func test_dead_mrs_wilson_rules() -> void:
	var live: Dictionary = {"npc": {"mrs_wilson": {"tags_any": ["puppy_enjoyed_petting"], "outcome_id": "petted_slowly", "tone": "positive"}}}
	assert_eq(ClaimLint.dead_rules(live), [] as Array[String], "her real vocabulary is accepted")
	var cases: Array[Dictionary] = [
		{"npc": {"mrs_wilson": {"tags_any": ["puppy_loved_petting"]}}},
		{"npc": {"mrs_wilson": {"tags_all": ["petting_declined_politely", "nonsense"]}}},
		{"npc": {"mrs_wilson": {"tags_none": ["invented"]}}},
		{"npc": {"mrs_wilson": {"outcome_id": "petted_happily"}}},
		{"npc": {"mrs_wilson": {"outcome_id": ["petted_slowly", "gave_treat"]}}},
		{"npc": {"mrs_wilson": {"tone": "excited"}}},
	]
	for when: Dictionary in cases:
		assert_true(ClaimLint.dead_rules(when).size() >= 1, "dead: " + str(when))
	assert_eq(ClaimLint.dead_rules({"npc": {"emma": {"tags_any": ["whatever"]}}}), [] as Array[String], "only Mrs. Wilson's vocabulary is checked")


func test_home_pieces_are_checked() -> void:
	var stronger: Dictionary = {"reflection": {}}
	var data: DayData = DayData.load_default()
	for item: Dictionary in data.get_home_items():
		assert_true(not ClaimLint._matches(ClaimLint.HOME_STRONGER_PATTERN, str(item["phrase"])), "home item %s" % item["id"])
	assert_true(ClaimLint._matches(ClaimLint.HOME_STRONGER_PATTERN, "{puppy} ate its food"), "the detector sees 'ate'")
	assert_true(ClaimLint._matches(ClaimLint.HOME_STRONGER_PATTERN, "attached the leash"), "the detector sees 'attached'")
	for text: String in ["Back home, {puppy} lay down in its bed.", "{puppy} curled up near you.", "{puppy} curls up beside you.", "You played with {puppy}.", "{puppy} climbed into its bed."]:
		assert_true(ClaimLint._matches(ClaimLint.HOME_STRONGER_PATTERN, text), "R11a: the detector sees: " + text)
	for text: String in ["Back home, {puppy} lay down beside its bed.", "You chose to play with {puppy}.", "You filled {puppy}'s bowl."]:
		assert_false(ClaimLint._matches(ClaimLint.HOME_STRONGER_PATTERN, text), "R11a: the detector accepts: " + text)
	assert_true(stronger.has("reflection"))


# --- 3. names never fool the linter ----------------------------------------------------------------


func test_a_puppy_name_never_trips_the_linter() -> void:
	var data: DayData = DayData.load_default()
	for name: String in NAMES:
		var failures: Array[String] = []
		for scenario_name: String in ["greet_gradually", "overwhelmed_give_room", "uneasy_give_room_then_leave", "decline", "watch_then_end"]:
			var w := Fixtures.new()
			w.state.puppy.name = name
			w.record_encounter(Fixtures.scenario(scenario_name))
			w.talk_to_wilson("approach_slowly", 0.0, 80.0)
			w.set_home_facts(["met"])
			w.snapshot_and_move({"stress": -6.0})
			failures.append_array(ClaimLint.lint_pages(w.sources(data), data))
			w.free_all()
		assert_eq(failures, [] as Array[String], "name %s" % name)


func test_the_name_is_replaced_before_matching_wording() -> void:
	# A puppy named for a claim word must not create or hide a violation: "Calmer" is not the closing line's "calmer".
	var data: DayData = DayData.load_default()
	var w := Fixtures.new()
	w.state.puppy.name = "Calmer"
	w.record_encounter(Fixtures.scenario("greet_gradually"))
	var violations: Array[String] = ClaimLint.lint_pages(w.sources(data), data)
	assert_eq(violations, [] as Array[String], "no snapshot, so no 'calmer' claim, and the name is not one")
	# The same text without the replacement WOULD trip the delta family, which shows why the replacement exists.
	var raw_line: String = "Calmer came home with you."
	assert_true(ClaimLint._matches("\\bcalmer\\b", raw_line) and _violations_naming(ClaimLint.lint_rendered("home_end", raw_line, w.sources(data), data), "calmer") >= 1, "without the replacement the name WOULD be read as wording")
	w.free_all()


func test_cooper_as_a_puppy_name_never_appears_for_emma_s_dog() -> void:
	var data: DayData = DayData.load_default()
	for name: String in ["Cooper", "cooper", "COOPER"]:
		var w := Fixtures.new()
		w.state.puppy.name = name
		w.record_encounter(Fixtures.scenario("greet_gradually"))
		for page: Dictionary in w.pages(data):
			for text: String in page["lines"]:
				assert_false(text.to_lower().contains("emma and cooper") or text.to_lower().contains("emma's cooper") or text.to_lower().contains("emma and her cooper"), "Emma's dog is disambiguated for the puppy named %s: %s" % [name, text])
		w.free_all()

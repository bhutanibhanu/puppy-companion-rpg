## The fixture matrix F1 to F17 (reflection-m2 T7, design §8, R9d2 conditions 4 and 7), every history REAL (see
## tests/day/reflection_matrix.gd). Checks, in order of importance:
##  1. the golden files `matrix.md` and `card-samples.md` equal what the real engine renders now (a wording or rule change
##     shows up as a diff to REVIEW; regenerate with REFLECTION_REGEN=1 in the environment of the run);
##  2. every fixture's pages pass the claim linter against its own sources;
##  3. MEANING distinctness: histories whose meaning differs (the outcome class, Mrs. Wilson's outcome, the comparison
##     words, which scenes were visited) must read differently; histories that differ only in something the card does not
##     say (the Give room / Ask Emma / End recovery action, a sub-threshold stat move) may read the same;
##  4. page budget, names and the F-specific expectations.
extends "res://tests/test_case.gd"

const Matrix := preload("res://tests/day/reflection_matrix.gd")
const Fixtures := preload("res://tests/day/reflection_fixtures.gd")
const DayData := preload("res://scripts/day/day_data.gd")
const ReflectionRules := preload("res://scripts/day/reflection_rules.gd")
const ClaimLint := preload("res://tests/day/claim_lint.gd")

## Scenario -> the meaning class (histories in one class read the same BY DESIGN: the recovery action is not named, and the
## same tags are the same history).
const ENCOUNTER_CLASS: Dictionary = {
	"": "none",
	"greet_gradually": "pos_gradual",
	"asked_watched_then_greet": "pos_asked_watched",
	"watch_then_say_hi": "pos_watch_first",
	"watch_then_end": "calm_watch_end",
	"watch_then_leave": "calm_watch",
	"greet_then_walk_away": "calm_greet_walk",
	"greet_then_end": "calm_greet_end",
	"decline": "declined",
	"asked_then_decline": "declined_asked",
	"uneasy_give_room_then_leave": "succ_room",
	"uneasy_ask_owner_then_leave": "succ_hold",
	"uneasy_end": "succ_end",
	"uneasy_give_room_then_greet": "pos_relief",
	"overwhelmed_walk_away": "over",
	"shaken_overwhelmed": "over",
	"overwhelmed_give_room": "over_recovered",
	"overwhelmed_ask_owner": "over_recovered",
	"overwhelmed_end": "over_recovered",
	"overwhelmed_recovered_then_greet": "over_recovered_greet",
}
const WILSON_VARIANTS: Dictionary = {
	"none": [],
	"chat": ["", 0.0, 50.0],
	"slow_comfortable": ["approach_slowly", 0.0, 80.0],
	"sniff_comfortable": ["sniff_first", 0.0, 80.0],
	"slow_avoided": ["approach_slowly", 70.0, 20.0],
	"sniff_avoided": ["sniff_first", 70.0, 20.0],
	"declined": ["decline", 0.0, 50.0],
}
## class -> moves (null: no snapshot). The two "same" entries differ only below the threshold.
const DELTA_VARIANTS: Dictionary = {
	"no_snapshot": null,
	"same": {},
	"same_small": {"confidence": 2.0, "stress": -2.0},
	"social_up": {"social_comfort": 6.0},
	"confidence_up": {"confidence": 6.0},
	"both_up": {"social_comfort": 6.0, "confidence": 6.0},
	"social_down": {"social_comfort": -6.0},
	"confidence_down": {"confidence": -6.0},
	"mixed": {"social_comfort": -6.0, "confidence": 6.0},
	"stress_up": {"stress": 6.0},
	"closer_calmer": {"bond": 6.0, "stress": -6.0},
}
const DELTA_CLASS: Dictionary = {"same_small": "same"}


func _data() -> DayData:
	return DayData.load_default()


# --- 1. the golden files -----------------------------------------------------------------------------


func _regen() -> bool:
	return OS.get_environment("REFLECTION_REGEN") == "1"


func _compare_golden(path: String, rendered: String, what: String) -> void:
	if _regen():
		var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		assert_true(file != null, "can write " + path)
		if file != null:
			file.store_string(rendered)
			file.close()
		return
	assert_true(FileAccess.file_exists(path), "%s exists (generate it with REFLECTION_REGEN=1)" % path)
	var expected: String = FileAccess.get_file_as_string(path)
	if expected != rendered:
		var a: PackedStringArray = expected.split("\n")
		var b: PackedStringArray = rendered.split("\n")
		var first: int = 0
		while first < mini(a.size(), b.size()) and a[first] == b[first]:
			first += 1
		assert_true(false, "%s is stale at line %d (golden: %s | now: %s). Review the change, then regenerate with REFLECTION_REGEN=1." % [what, first + 1, a[first] if first < a.size() else "<end>", b[first] if first < b.size() else "<end>"])


func test_the_golden_matrix_is_what_the_engine_renders() -> void:
	_compare_golden(Matrix.MATRIX_PATH, Matrix.matrix_markdown(_data()), "matrix.md")


func test_the_golden_card_samples_are_what_the_engine_renders() -> void:
	_compare_golden(Matrix.SAMPLES_PATH, Matrix.samples_markdown(_data()), "card-samples.md")


# --- 2. the linter over every fixture ----------------------------------------------------------------


func test_every_fixture_passes_the_claim_linter() -> void:
	var data: DayData = _data()
	for built: Dictionary in Matrix.build_all(data):
		assert_eq(ClaimLint.lint_pages(built["sources"], data), [] as Array[String], "%s %s" % [built["id"], built["title"]])


# --- 4. budget and F-specific expectations -----------------------------------------------------------


func _by_id(all: Array[Dictionary], id: String) -> Dictionary:
	for built: Dictionary in all:
		if built["id"] == id:
			return built
	return {}


func _page_ids(built: Dictionary) -> Array:
	return (built["pages"] as Array).map(func(p: Dictionary) -> String: return p["id"])


func test_the_matrix_has_the_seventeen_fixtures_and_unique_ids() -> void:
	var seen: Dictionary = {}
	for spec: Dictionary in Matrix.SPECS:
		assert_false(seen.has(spec["id"]), "unique id " + spec["id"])
		seen[spec["id"]] = true
	for n: int in range(1, 17):
		assert_true(seen.has("F%d" % n), "F%d" % n)
	var hazards: int = 0
	for id: Variant in seen:
		hazards += 1 if str(id).begins_with("F17") else 0
	assert_true(hazards >= 5, "the name hazards of F17: Bond, R2D2, Calm, twelve wide characters, non-Latin")


func test_every_fixture_stays_within_four_pages_and_two_next_lines() -> void:
	for built: Dictionary in Matrix.build_all(_data()):
		var pages: Array = built["pages"]
		assert_true(pages.size() >= 1 and pages.size() <= 4, "%s: %d pages" % [built["id"], pages.size()])
		assert_eq(pages[-1]["id"], "looking", "%s ends on Looking back" % built["id"])
		var next_lines: int = 0
		for page: Dictionary in pages:
			for entry: Dictionary in page["explain"]:
				if str(entry["line"]) in DayData.NEXT_LINES:
					next_lines += 1
		assert_true(next_lines <= 2, "%s: %d next lines" % [built["id"], next_lines])


func test_page_counts_of_the_named_fixtures() -> void:
	var all: Array[Dictionary] = Matrix.build_all(_data())
	assert_eq(_page_ids(_by_id(all, "F1")), ["home", "emma", "along", "looking"], "F1: four pages")
	assert_eq(_page_ids(_by_id(all, "F7")), ["home", "looking"], "F7: a quiet outing is two pages")
	assert_eq(_page_ids(_by_id(all, "F3")), ["home", "emma", "looking"], "F3: no Mrs. Wilson, nothing found: no 'along' page")
	assert_eq(_page_ids(_by_id(all, "F16")), ["emma", "looking"], "F16: nothing at home")


func test_f7_a_quiet_outing_has_no_list_of_absences() -> void:
	var f7: Dictionary = _by_id(Matrix.build_all(_data()), "F7")
	var text: String = Matrix.full_text(f7)
	assert_true(text.contains("Another time, you could say hello to Emma and Cooper and Mrs. Wilson."), text)
	assert_false(text.to_lower().contains("not "), text)
	assert_false(text.to_lower().contains("didn't"), text)
	assert_true(text.contains("much the same"), "a snapshot with nothing moving reads as the same: " + text)


func test_f14_a_puppy_named_cooper_is_not_emmas_dog() -> void:
	var text: String = Matrix.full_text(_by_id(Matrix.build_all(_data()), "F14"))
	assert_false(text.contains("Emma and Cooper"), text)
	assert_true(text.contains("It became too much for Cooper."), text)
	assert_false(text.contains("Emma and Cooper"), "Emma's dog is never named with the puppy's name")


func test_f16_no_snapshot_is_the_neutral_closing_line() -> void:
	var text: String = Matrix.full_text(_by_id(Matrix.build_all(_data()), "F16"))
	assert_true(text.contains("That was your first walk together."), text)
	assert_false(text.to_lower().contains("compared"), text)


func test_f17_names_are_shown_as_entered_and_never_change_the_wording() -> void:
	var data: DayData = _data()
	var all: Array[Dictionary] = Matrix.build_all(data)
	for id: String in ["F17a", "F17b", "F17c", "F17d", "F17e"]:
		var built: Dictionary = _by_id(all, id)
		var name: String = str(built["spec"]["name"])
		var text: String = Matrix.full_text(built)
		assert_true(text.contains(name), "%s: the name appears as entered" % id)
		# The same history with a plain name must read the same once the name is swapped back.
		var plain_spec: Dictionary = (built["spec"] as Dictionary).duplicate()
		plain_spec["name"] = "Biscuit"
		var plain: String = Matrix.full_text(Matrix.build(plain_spec, data))
		assert_eq(text.replace(name, "Biscuit"), plain, "%s: wording does not depend on the name" % id)


func test_no_fixture_contains_a_digit_apart_from_a_name() -> void:
	for built: Dictionary in Matrix.build_all(_data()):
		var text: String = Matrix.full_text(built).replace(str(built["spec"].get("name", "")), "")
		for c: String in "0123456789":
			assert_false(text.contains(c), "%s: digit %s in %s" % [built["id"], c, text])


func test_the_legacy_summary_is_four_bounded_lines_for_every_fixture() -> void:
	for built: Dictionary in Matrix.build_all(_data()):
		var summary: Array = built["summary"]
		assert_eq(summary.size(), 4, built["id"])
		for line: String in summary:
			assert_true(not line.is_empty() and line.length() <= DayData.SUMMARY_MAX_CHARS, "%s: %d chars" % [built["id"], line.length()])


# --- 3. meaning-key distinctness ------------------------------------------------------------------------


func _grid_text(scenario: String, wilson: Array, moves: Variant, data: DayData) -> String:
	var w := Fixtures.new()
	w.set_home_facts(["met", "leash"])
	if moves != null:
		w.snapshot_and_move({})
	if not scenario.is_empty():
		w.record_encounter(Fixtures.scenario(scenario), false)
	if not wilson.is_empty():
		w.talk_to_wilson(str(wilson[0]), float(wilson[1]), float(wilson[2]))
	if moves != null:
		for stat: String in (moves as Dictionary):
			w.state.puppy.set_stat(stat, 50.0 + float(moves[stat]))
	var pages: Array[Dictionary] = w.pages(data)
	var parts: Array[String] = []
	for page: Dictionary in pages:
		parts.append(" ".join(page["lines"]))
	w.free_all()
	return " | ".join(parts)


func test_histories_that_mean_different_things_read_differently() -> void:
	var data: DayData = _data()
	var seen: Dictionary = {}  # text -> key
	var collisions: Array[String] = []
	var cases: int = 0
	for scenario: String in ENCOUNTER_CLASS:
		for wilson_class: String in WILSON_VARIANTS:
			for delta_name: String in DELTA_VARIANTS:
				var key: String = "%s|%s|%s" % [ENCOUNTER_CLASS[scenario], wilson_class, DELTA_CLASS.get(delta_name, delta_name)]
				var text: String = _grid_text(scenario, WILSON_VARIANTS[wilson_class], DELTA_VARIANTS[delta_name], data)
				cases += 1
				if seen.has(text) and seen[text] != key:
					collisions.append("%s and %s read the same: %s" % [seen[text], key, text])
				seen[text] = key
	assert_true(cases > 1000, "the grid is large enough to mean something (%d)" % cases)
	assert_eq(collisions.slice(0, 10), [] as Array[String], "%d collisions" % collisions.size())


func test_the_recovery_action_and_a_sub_threshold_move_are_allowed_to_read_the_same() -> void:
	# The converse of the test above, so the grid is not simply "every history differs": by design these read alike.
	var data: DayData = _data()
	var base: String = _grid_text("overwhelmed_give_room", [], {}, data)
	assert_eq(_grid_text("overwhelmed_ask_owner", [], {}, data), base, "ask Emma reads like give room")
	assert_eq(_grid_text("overwhelmed_end", [], {}, data), base, "ending reads like give room")
	assert_eq(_grid_text("overwhelmed_give_room", [], {"confidence": 2.0, "stress": -2.0}, data), base, "a sub-threshold move reads as the same")

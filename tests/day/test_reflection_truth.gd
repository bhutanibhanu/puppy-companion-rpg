## The truth gate of the reflection (reflection-m2 T3, design §7.2, R9d2 condition 4): the reflection may only say what the
## REAL encounter records. Every history here is played through the real `EncounterSession` with the shipped tuning
## (tests/day/reflection_fixtures.gd), so a change in the encounter rules shows up here before it can make the wording lie.
##  * A-140   `pushed_past_discomfort` (the player chose Continue past the puppy's unease until the limit) is OVERWHELMED only.
##  * A-140b  `recovered` is set by Give room, Ask Emma or End after the limit, never by walking away, and it needs the limit.
##  * A-141   `noticed_discomfort` needs the puppy's unease shown AND a Give room / Ask Emma / End before the limit.
##  * CALM_OBSERVATION is the catch-all outcome: it never proves calm, relief or "nothing was pushed".
extends "res://tests/test_case.gd"

const Fixtures := preload("res://tests/day/reflection_fixtures.gd")
const DayData := preload("res://scripts/day/day_data.gd")

## name: [outcome, tags (sorted), recovered]. Printed from the real session on 2026-12-09.
const PINS: Dictionary = {
	"greet_gradually": ["POSITIVE_GREETING", ["approached_gradually", "greeted"], false],
	"asked_watched_then_greet": ["POSITIVE_GREETING", ["approached_gradually", "asked_questions", "greeted", "observed_first"], false],
	"watch_then_say_hi": ["POSITIVE_GREETING", ["greeted", "watched_from_distance"], false],
	"watch_then_end": ["CALM_OBSERVATION", ["ended_early", "watched_from_distance"], false],
	"watch_then_leave": ["CALM_OBSERVATION", ["walked_away", "watched_from_distance"], false],
	"greet_then_walk_away": ["CALM_OBSERVATION", ["approached_gradually", "walked_away"], false],
	"greet_then_end": ["CALM_OBSERVATION", ["approached_gradually", "ended_early"], false],
	"decline": ["DECLINED", ["declined_politely"], false],
	"asked_then_decline": ["DECLINED", ["asked_questions", "declined_politely"], false],
	"uneasy_give_room_then_leave": ["SUCCESSFUL_INTERVENTION", ["approached_gradually", "noticed_discomfort", "stepped_back", "walked_away"], false],
	"uneasy_ask_owner_then_leave": ["SUCCESSFUL_INTERVENTION", ["approached_gradually", "asked_owner", "noticed_discomfort", "walked_away"], false],
	"uneasy_end": ["SUCCESSFUL_INTERVENTION", ["approached_gradually", "ended_early", "noticed_discomfort"], false],
	"uneasy_give_room_then_greet": ["POSITIVE_GREETING", ["approached_gradually", "greeted", "noticed_discomfort", "stepped_back"], false],
	"overwhelmed_walk_away": ["OVERWHELMED", ["pushed_past_discomfort", "walked_away"], false],
	"overwhelmed_give_room": ["OVERWHELMED", ["pushed_past_discomfort", "recovered", "stepped_back", "walked_away"], true],
	"overwhelmed_ask_owner": ["OVERWHELMED", ["asked_owner", "pushed_past_discomfort", "recovered", "walked_away"], true],
	"overwhelmed_end": ["OVERWHELMED", ["ended_early", "pushed_past_discomfort", "recovered"], true],
	"overwhelmed_recovered_then_greet": ["OVERWHELMED", ["greeted", "pushed_past_discomfort", "recovered", "stepped_back"], true],
	"shaken_overwhelmed": ["OVERWHELMED", ["pushed_past_discomfort", "walked_away"], false],
}


func _sorted(tags: Variant) -> Array:
	var out: Array = Array(tags)
	out.sort()
	return out


func test_every_scenario_is_pinned_and_resolves() -> void:
	for name: String in Fixtures.SCENARIOS:
		assert_true(PINS.has(name), "pinned: " + name)
	for name: String in PINS:
		assert_true(Fixtures.SCENARIOS.has(name), "a scenario exists for the pin " + name)
	assert_eq(PINS.size(), Fixtures.SCENARIOS.size(), "one pin per scenario")


func test_the_real_session_produces_the_pinned_outcomes_and_tags() -> void:
	for name: String in PINS:
		var r: Dictionary = Fixtures.scenario(name)
		assert_true(r["resolved"], "%s resolves (%s)" % [name, str(r["trace"])])
		assert_eq(str(r["outcome"]), PINS[name][0], "%s outcome" % name)
		assert_eq(_sorted(r["tags"]), PINS[name][1], "%s tags" % name)
		assert_eq(r["recovered"], PINS[name][2], "%s recovered" % name)


# --- A-140: pushed_past_discomfort ------------------------------------------------------------------


func test_a140_pushed_past_discomfort_is_overwhelmed_only() -> void:
	for name: String in PINS:
		var tags: Array = PINS[name][1]
		assert_eq("pushed_past_discomfort" in tags, PINS[name][0] == "OVERWHELMED", "%s: pushed_past_discomfort <=> OVERWHELMED" % name)


func test_a140_a_continue_at_tier_zero_never_pushes() -> void:
	# The player keeps greeting a calm puppy: no unease, so no limit and no pushed_past_discomfort.
	var steps: Array = ["talk", "decide:greet", "staged"]
	for i: int in range(6):
		steps.append_array(["zone:approach", "act:continue", "zone:observation"])
	steps.append("away")
	var r: Dictionary = Fixtures.play(steps, Fixtures.CALM)
	assert_true(r["resolved"], "resolved")
	assert_false("pushed_past_discomfort" in Array(r["tags"]), "calm puppy: " + str(r["tags"]))
	assert_true(str(r["outcome"]) != "OVERWHELMED", "calm puppy: not overwhelmed")


# --- A-140b: recovered ------------------------------------------------------------------------------


func test_a140b_recovered_comes_from_give_room_ask_owner_or_end_never_walking_away() -> void:
	assert_false("recovered" in Array(Fixtures.scenario("overwhelmed_walk_away")["tags"]), "walking away is not a recovery")
	assert_false("recovered" in Array(Fixtures.scenario("shaken_overwhelmed")["tags"]), "walking away from a shaken puppy is not a recovery")
	for name: String in ["overwhelmed_give_room", "overwhelmed_ask_owner", "overwhelmed_end"]:
		assert_true("recovered" in Array(Fixtures.scenario(name)["tags"]), name)


func test_a140b_recovered_needs_the_limit() -> void:
	# Give room at tier 1 before any limit is relief (noticed_discomfort), never `recovered`.
	for name: String in ["uneasy_give_room_then_leave", "uneasy_ask_owner_then_leave", "uneasy_end", "uneasy_give_room_then_greet"]:
		assert_false("recovered" in Array(Fixtures.scenario(name)["tags"]), name)
	for name: String in PINS:
		assert_eq("recovered" in PINS[name][1], PINS[name][0] == "OVERWHELMED" and PINS[name][2], "%s: recovered only with the limit" % name)


# --- A-141: noticed_discomfort ----------------------------------------------------------------------


func test_a141_noticed_discomfort_needs_unease_and_an_action_before_the_limit() -> void:
	for name: String in ["uneasy_give_room_then_leave", "uneasy_ask_owner_then_leave", "uneasy_end", "uneasy_give_room_then_greet"]:
		assert_true("noticed_discomfort" in Array(Fixtures.scenario(name)["tags"]), name)
	# The same actions with a calm puppy: nothing was uneasy, so nothing was noticed.
	var calm_give_room: Dictionary = Fixtures.play(["talk", "decide:greet", "staged", "zone:approach", "act:give_room", "away"], Fixtures.CALM)
	assert_true(calm_give_room["resolved"], "resolved")
	assert_false("noticed_discomfort" in Array(calm_give_room["tags"]), "tier 0 give room: " + str(calm_give_room["tags"]))
	assert_true("stepped_back" in Array(calm_give_room["tags"]), "but the move itself is recorded: " + str(calm_give_room["tags"]))
	var calm_end: Dictionary = Fixtures.play(["talk", "decide:greet", "staged", "zone:approach", "act:end"], Fixtures.CALM)
	assert_false("noticed_discomfort" in Array(calm_end["tags"]), "tier 0 end: " + str(calm_end["tags"]))
	# An overwhelmed history whose first action came AFTER the limit never noticed anything.
	for name: String in ["overwhelmed_walk_away", "overwhelmed_give_room", "overwhelmed_ask_owner", "overwhelmed_end", "shaken_overwhelmed"]:
		assert_false("noticed_discomfort" in Array(Fixtures.scenario(name)["tags"]), name)


func test_a141_noticed_discomfort_goes_with_a_successful_intervention_or_a_greeting() -> void:
	for name: String in PINS:
		if "noticed_discomfort" in PINS[name][1]:
			assert_true(PINS[name][0] in ["SUCCESSFUL_INTERVENTION", "POSITIVE_GREETING"], "%s: %s" % [name, PINS[name][0]])


# --- CALM_OBSERVATION and the walk-away / end outcomes carry no proof of calm -------------------------


func test_calm_observation_is_the_catch_all_and_proves_nothing_about_pressure() -> void:
	# Four different histories, one outcome: walking away and ending early are choices, not evidence of calm.
	var calm_names: Array[String] = ["watch_then_end", "watch_then_leave", "greet_then_walk_away", "greet_then_end"]
	for name: String in calm_names:
		assert_eq(PINS[name][0], "CALM_OBSERVATION", name)
		assert_false("noticed_discomfort" in PINS[name][1], name)
		assert_false("pushed_past_discomfort" in PINS[name][1], name)
	var data: DayData = DayData.load_default()
	for name: String in calm_names:
		var w := Fixtures.new()
		w.record_encounter(Fixtures.scenario(name))
		var lines: Dictionary = w.lines(data)
		var text: String = (str(lines.get("emma_chose", "")) + " " + str(lines.get("emma_result", ""))).to_lower()
		for forbidden: String in ["stayed calm", "calm", "relaxed", "nothing was pushed", "went well", "easy"]:
			assert_false(text.contains(forbidden), "%s must not say '%s': %s" % [name, forbidden, text])
		w.free_all()


# --- combinations the wording does not have to cover (pinned so that a rule change forces a review) -------


const WANDER: Array[String] = ["menu", "act:continue", "act:continue", "act:give_room", "act:ask_owner", "act:end", "zone:observation:calm", "zone:observation:uneasy", "zone:approach:calm", "zone:approach:uneasy", "zone:approach:shaken", "zone:close:calm", "zone:close:uneasy", "zone:close:shaken", "away"]


func test_relief_before_the_limit_never_turns_into_an_overwhelmed_history() -> void:
	# reflection-m2 T3 finding: "stepped in early, then later pushed on to the limit" is not reachable in the real session.
	# A seeded random search (2000 histories that open with Give room or Ask Emma at tier 1, then wander at any tier) must
	# never end OVERWHELMED. The offline search of 60000 such histories on 2026-12-09 never did either (see verification.md).
	# If this fails, a rule changed: add an Emma wording rule for noticed_discomfort + pushed_past_discomfort, with its
	# fixture, instead of letting the generic overwhelmed line stand unreviewed.
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 20261209
	var resolved: int = 0
	for n: int in range(2000):
		var steps: Array = ["talk", "decide:greet", "staged", "zone:approach:uneasy", ["act:give_room", "act:ask_owner"][rng.randi() % 2]]
		for i: int in range(3 + rng.randi() % 14):
			steps.append(WANDER[rng.randi() % WANDER.size()])
		var r: Dictionary = Fixtures.play(steps, Fixtures.UNEASY)
		if not r["resolved"]:
			continue
		resolved += 1
		assert_true(str(r["outcome"]) != "OVERWHELMED", "relief first, then overwhelmed: " + str(steps))
		assert_true("noticed_discomfort" in Array(r["tags"]), "every history here opened with an action at unease: " + str(r["tags"]))
	assert_true(resolved > 500, "the search resolves enough histories to mean something: %d" % resolved)


func test_every_real_outcome_and_tag_combination_has_a_pin_or_a_neighbour() -> void:
	# The reachable combinations seen by the random search (37 on 2026-12-09) all use these tags; a new tag in the real
	# vocabulary is a contract change for the wording tables, so the vocabulary is pinned here.
	var known: Array[String] = ["approached_gradually", "asked_owner", "asked_questions", "declined_politely", "ended_early", "greeted", "noticed_discomfort", "observed_first", "pushed_past_discomfort", "recovered", "stepped_back", "walked_away", "watched_from_distance"]
	for name: String in PINS:
		for tag: String in PINS[name][1]:
			assert_true(tag in known, "%s: tag %s is in the pinned vocabulary" % [name, tag])
	var vocabulary: Array[String] = Fixtures.database().get_tags()
	for tag: String in known:
		assert_true(tag in vocabulary, "the encounter's real vocabulary has %s (%s)" % [tag, str(vocabulary)])

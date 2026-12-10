## day-flow T13: a COMPLETE outing on the real `Main`, for every route and every temperament (design §11).
## Real game, MENU start (tests/day/day_env.gd wraps tests/opening/opening_env.gd): the opening is played with real keys (meet the
## puppy, fill the bowl, collect the leash, the goal line), the player walks out of the house door with real held keys, goes to
## Emma through the park gate, plays the route through Main's own EncounterController with the real UI and real key events (or
## the key actions of tests/encounter/encounter_flow.gd, the helpers' pattern), walks back to the door and in with real held keys,
## and the real end-of-walk prompt appears. "Yes" (a real key) runs the real play_homecoming() and the real end card.
## Per run (DayEnv.complete_walk): the prompt, the five flags before and after, the pause key at the prompt, during the sequence,
## at the narration and on the card, four non-empty lines, `leash.attached` false afterwards, nothing quit, no push_error and
## no SCRIPT ERROR (DayEnv installs a Logger for it).
## Combinations run (every route and every temperament at least once; 3 temperaments x 5 routes is not a cross product):
##   curious  (pick 0): full greeting, peaceful and leaving
##   cautious (pick 1): overwhelmed and recovered, no encounter at all
##   playful  (pick 2): decline, peaceful and leaving (walk away), a walk to the park without engaging Emma
## Test-setup shortcuts (documented): Emma's own routine is parked (DayEnv.prepare_neighborhood); the full greeting needs open
## ground (the default geometry has a fence between the dogs, encounter_flow.gd OPEN), so the player walks to (8, 16), the
## puppy is placed on (7, 16) and E on Emma is the same request her Interactable receives; the overwhelmed route sets the
## puppy's Stress to 60 before E (the helpers' TIER_1) and puts the player back between checkpoints (Flow.overwhelm). The
## encounter's own actions and outcomes always run through the real controller, UI and keys; no record or tag is written here.
## The other T13 groups are in test_outing_homecoming.gd (AC-9, forced failures, no discovery) and test_outing_reentry.gd (the
## owner amendment: "Not yet", Esc, "Yes" exactly once).
extends "res://tests/test_case.gd"

const DayEnv := preload("res://tests/day/day_env.gd")
const Flow := preload("res://tests/encounter/encounter_flow.gd")

const OPEN_PLAYER: Vector2i = Vector2i(8, 16)
const OPEN_PUPPY: Vector2i = Vector2i(7, 16)
const TEMPERAMENTS: Array[String] = ["curious", "cautious", "playful"]
const DISCOVERY_WORDS: Array[String] = ["hedgehog", " cat", "duckling", "frog", "bunny", "found", "surprise", "discover"]


## Boots, plays the opening, walks out and into the neighborhood. Returns the DayEnv (null-safe: check `ok`).
func _begin(pick: int, label: String) -> DayEnv:
	var d := DayEnv.new()
	assert_true(await d.start(pick), label + ": the game started")
	assert_eq(d.start_log["picks"], [3], label + ": the picker was offered three temperaments")
	assert_eq(GameState.puppy.temperament_id, TEMPERAMENTS[pick], label + ": the temperament of pick %d" % pick)
	assert_true(await d.play_opening(), label + ": the opening ran: met, fed, leash, attached, goal given")
	assert_false(GameState.get_flag("day1.walk_started", false) == true, label + ": the walk has not started in the house")
	assert_true(await d.leave_house(), label + ": out of the door with a held key")
	assert_eq(GameState.get_flag("day1.walk_started", false), true, label + ": the first exit started the walk")
	assert_true(d.day() != null and d.day().playtime_log_path == d.log_path, label + ": the temp playtime log is injected")
	d.prepare_neighborhood()
	return d


## Ends one run: the card's four lines are checked by the caller, then nothing may have logged an error.
func _end(d: DayEnv, label: String) -> void:
	assert_eq(d.errors.errors, [] as Array[String], label + ": no push_error and no SCRIPT ERROR")
	assert_eq(d.quit_calls, 0, label + ": nothing quit")
	var log_text: String = d.read_log()
	assert_eq(log_text.count("\n"), 1, label + ": one playtime line went to the TEMP log")
	await d.finish()


func _assert_encounter(d: DayEnv, label: String, outcome: String, tags: Array) -> void:
	assert_true(GameState.is_encounter_completed(Flow.ID), label + ": the encounter is recorded")
	assert_eq(GameState.get_encounter(Flow.ID).get("outcome", ""), outcome, label + ": the recorded outcome")
	assert_eq(GameState.get_flag(Flow.FLAG), tags, label + ": the recorded tags")
	await d.env.frames(3)
	assert_false(d.controller() != null and d.controller().is_active(), label + ": the encounter is over")
	assert_false(GameState.get_input_lock_reasons().has("encounter"), label + ": no encounter lock")


## The card says nothing about a discovery (the walks here find none) and nothing about a bed unless it was verified.
func _assert_no_discovery_claim(lines: Array, label: String) -> void:
	for line: Variant in lines:
		var text: String = str(line).to_lower()
		for word: String in DISCOVERY_WORDS:
			assert_false(text.contains(word), label + ": no discovery mention (%s) in: %s" % [word, text])


func _line_has(lines: Array, index: int, phrase: String, label: String) -> void:
	assert_true(index < lines.size() and str(lines[index]).contains(phrase),
			label + ": line %d names %s, got: %s" % [index + 1, phrase, lines])


# --- Route: no encounter at all -----------------------------------------------------------------------------------------

func test_no_encounter_at_all_cautious() -> void:
	var label: String = "no encounter (cautious)"
	var d: DayEnv = await _begin(1, label)
	# Straight back in: no discovery, no park, no Emma.
	assert_false(GameState.get_flag("walk.arrived_park", false) == true, label + ": no park")
	var out: Dictionary = await d.complete_walk(self, label)
	assert_true(out["ok"], label + ": the walk ended")
	var lines: Array = out["lines"]
	assert_eq(out["title"], "Biscuit's first walk", label + ": the card title")
	_line_has(lines, 0, "Biscuit", label)
	_line_has(lines, 0, "fed it", label)  # the real opening completed the feeding (home-actions published home.fed.result = ate)
	_line_has(lines, 0, "clipped the leash on it", label)  # and the leash (home.leash.result = clipped)
	for index: int in 3:
		assert_false(str(lines[index]).contains("dogs") or str(lines[index]).contains("Emma"), label + ": line %d claims no dogs: %s" % [index + 1, lines[index]])
	_line_has(lines, 3, "say hello to Emma and Cooper", label)
	_assert_no_discovery_claim(lines, label)
	assert_false(GameState.is_encounter_completed(Flow.ID), label + ": no encounter happened")
	assert_true(out["pose"] in ["lie_down", "sit"], label + ": the real play_homecoming() posed the puppy: " + str(out["pose"]))
	await _end(d, label)


# --- Route: decline ------------------------------------------------------------------------------------------------------

func test_decline_playful() -> void:
	var label: String = "decline (playful)"
	var d: DayEnv = await _begin(2, label)
	assert_true(await d.walk_to_emma(), label + ": at Emma, facing her")
	var c: Node = d.controller()
	var left: Array[String] = await d.talk_to_emma([Flow.DECLINE] as Array[String], func() -> bool: return c.is_torn_down())
	assert_eq(left, [] as Array[String], label + ": the decline was picked with the number key")
	await _assert_encounter(d, label, "DECLINED", ["declined_politely"])
	var out: Dictionary = await d.complete_walk(self, label)
	assert_true(out["ok"], label + ": the walk ended")
	var lines: Array = out["lines"]
	_line_has(lines, 0, "give Biscuit some space from Cooper", label)
	_line_has(lines, 1, "nothing was pushed", label)
	_line_has(lines, 3, "watch from a distance first", label)
	_assert_no_discovery_claim(lines, label)
	await _end(d, label)


# --- Route: full greeting ------------------------------------------------------------------------------------------------

func test_full_greeting_curious() -> void:
	var label: String = "full greeting (curious)"
	var d: DayEnv = await _begin(0, label)
	# Open ground (setup shortcut, see the header): real held keys to (8, 16), the puppy on (7, 16), E as her Interactable gets it.
	assert_true(await d.walk_to_cell(OPEN_PLAYER), label + ": the player walked to open ground")
	await d.env.wait_until(func() -> bool: return not d.puppy().get_mover().is_moving())
	assert_true(d.puppy().get_mover().place(OPEN_PUPPY), label + ": the puppy stands behind")
	d.puppy().follow.reset()
	await d.env.frames(3)
	var f: Dictionary = d.fixture()
	var c: Node = d.controller()
	await Flow.start(self, f, c, Flow.GREET, "GREETING")
	await Flow.greet_to_contact(self, f, c)
	await _assert_encounter(d, label, "POSITIVE_GREETING", ["approached_gradually", "greeted"])
	var out: Dictionary = await d.complete_walk(self, label)
	assert_true(out["ok"], label + ": the walk ended")
	var lines: Array = out["lines"]
	_line_has(lines, 0, "close the distance one step at a time", label)
	_line_has(lines, 1, "said hello, and it went well", label)
	_assert_no_discovery_claim(lines, label)
	await _end(d, label)


# --- Route: overwhelmed and recovered --------------------------------------------------------------------------------------

func test_overwhelmed_and_recovered_cautious() -> void:
	var label: String = "overwhelmed and recovered (cautious)"
	var d: DayEnv = await _begin(1, label)
	GameState.puppy.set_stat("stress", 60.0)  # the helpers' TIER_1: a stressed puppy is overwhelmed at the third Continue
	assert_true(await d.walk_to_emma(), label + ": at Emma, facing her")
	var f: Dictionary = d.fixture()
	var c: Node = d.controller()
	await d.env.press(KEY_E)  # the real E key
	var left: Array[String] = await d.drive_ui([Flow.GREET] as Array[String], Flow.phase_is(c, "GREETING"))
	assert_eq(left, [] as Array[String], label + ": the greeting was picked")
	assert_true(await Flow.overwhelm(self, f, c, 3), label + ": the recovery menu opened after three Continues")
	assert_true(await Flow.pick(self, f, Flow.GIVE_ROOM), label + ": Give them more room")
	await Flow.dismiss_until_free(self, f, c)
	assert_true(await Flow.resumed(self, f, c), label + ": movement resumed")
	await Flow.finish(self, f, c)
	await _assert_encounter(d, label, "OVERWHELMED", ["stepped_back", "ended_early", "pushed_past_discomfort", "recovered"])
	var out: Dictionary = await d.complete_walk(self, label)
	assert_true(out["ok"], label + ": the walk ended")
	var lines: Array = out["lines"]
	_line_has(lines, 0, "chose to continue the greeting after Biscuit showed signs of unease", label)
	_line_has(lines, 1, "you stepped in to help it recover", label)
	assert_false(str(lines[1]).contains("settled"), label + ": no invented recovery")
	_assert_no_discovery_claim(lines, label)
	await _end(d, label)


# --- Route: peaceful and leaving ----------------------------------------------------------------------------------------------

## Starts the greeting and then walks away with a held key: the player leaves, nothing is forced.
func _peaceful_walk_away(d: DayEnv, label: String) -> void:
	assert_true(await d.walk_to_emma(), label + ": at Emma, facing her")
	var c: Node = d.controller()
	await d.env.press(KEY_E)
	var left: Array[String] = await d.drive_ui([Flow.GREET] as Array[String], Flow.phase_is(c, "GREETING"))
	assert_eq(left, [] as Array[String], label + ": the greeting was picked")
	var gone: bool = await d.env.hold(&"move_down", func() -> bool: return c.is_torn_down(), 6000)
	assert_true(gone, label + ": walking away with a held key ended the encounter")


func test_peaceful_and_leaving_curious() -> void:
	var label: String = "peaceful and leaving (curious)"
	var d: DayEnv = await _begin(0, label)
	await _peaceful_walk_away(d, label)
	await _assert_encounter(d, label, "CALM_OBSERVATION", ["approached_gradually", "walked_away"])
	var out: Dictionary = await d.complete_walk(self, label)
	assert_true(out["ok"], label + ": the walk ended")
	var lines: Array = out["lines"]
	_line_has(lines, 0, "walked away from Emma and Cooper", label)
	assert_false(str(lines[1]).contains("stayed calm") or str(lines[1]).contains("nothing was pushed"), label + ": CALM_OBSERVATION alone never licenses a calm claim")
	_assert_no_discovery_claim(lines, label)
	await _end(d, label)


func test_peaceful_and_leaving_playful_walks_to_the_park_without_engaging() -> void:
	var label: String = "peaceful, no engagement (playful)"
	var d: DayEnv = await _begin(2, label)
	assert_true(await d.walk_to_emma(), label + ": the player reached Emma and chose to leave her alone")
	assert_eq(GameState.get_flag("walk.arrived_park", false), true, label + ": the park was reached")
	assert_false(GameState.is_encounter_completed(Flow.ID), label + ": nothing was engaged")
	var out: Dictionary = await d.complete_walk(self, label)
	assert_true(out["ok"], label + ": the walk ended")
	var lines: Array = out["lines"]
	_line_has(lines, 0, "all the way to the park", label)
	assert_false(str(lines[0]).contains("dogs"), label + ": no claim about the dogs")
	_line_has(lines, 3, "say hello to Emma and Cooper", label)
	_assert_no_discovery_claim(lines, label)
	await _end(d, label)

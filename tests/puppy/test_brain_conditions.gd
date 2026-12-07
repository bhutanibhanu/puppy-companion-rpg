## puppy-m2 T4: PuppyBrain conditions. The `stressed` flag (stay close, "uneasy" idle emote) and
## the `tired` flag (one lie_down after the delay, the idle_lie_down activity), both IDLE only.
## Pure and deterministic: time passes through explicit tick(dt, ctx) calls, no nodes, no awaits.
## Timings come from the shipped behavior.json, flavors from the shipped temperaments.json.
extends "res://tests/test_case.gd"

const PuppyBrain := preload("res://scripts/puppy/puppy_brain.gd")
const BehaviorData := preload("res://scripts/puppy/behavior_data.gd")
const NeedsData := preload("res://scripts/puppy/needs_data.gd")

const TEMPERAMENTS_PATH: String = "res://data/puppy/temperaments.json"
const SETTLED: Dictionary = {"leader_moving": false, "settled": true}
const MOVING: Dictionary = {"leader_moving": true, "settled": false}
const FOLLOW: int = PuppyBrain.State.FOLLOW
const IDLE: int = PuppyBrain.State.IDLE
const HELD: int = PuppyBrain.State.HELD
const IDS: Array[String] = ["curious", "cautious", "playful"]
## What each shipped temperament does while idle and not stressed.
const OWN_ACTION: Dictionary = {"curious": "sniff_out", "cautious": "face_leader", "playful": "hop"}

var _data: BehaviorData = BehaviorData.load_default()


func _t(key: String) -> float:
	return _data.get_timing(key)


func _flavor(id: String) -> Dictionary:
	var root: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TEMPERAMENTS_PATH))
	for temperament: Dictionary in root["temperaments"]:
		if temperament["id"] == id:
			return temperament["flavor"]
	assert_true(false, "temperament %s exists" % id)
	return {}


## A flavor whose idle actions are far apart, so a test sees the lie-down countdown alone.
func _slow_flavor(action: String = "stay_close") -> Dictionary:
	return {"idle_action": action, "idle_look_around_interval_s": 100.0, "reaction_emote": "curious"}


func _brain(flavor: Dictionary) -> PuppyBrain:
	var brain: PuppyBrain = PuppyBrain.new()
	brain.configure(flavor, _data)
	return brain


func _idle_brain(flavor: Dictionary) -> PuppyBrain:
	var brain: PuppyBrain = _brain(flavor)
	brain.tick(_t("idle_delay_s"), SETTLED)
	assert_eq(brain.get_state(), IDLE, "reached IDLE")
	return brain


func _types(actions: Array[Dictionary]) -> Array[String]:
	var out: Array[String] = []
	for action: Dictionary in actions:
		out.append(action["type"])
	return out


# --- set_conditions and the delay setter --------------------------------------------------------

func test_set_conditions_changes_no_state_and_emits_nothing() -> void:
	var brain: PuppyBrain = _idle_brain(_flavor("cautious"))
	var state: int = brain.get_state()
	var key: String = brain.describe_key()
	brain.set_conditions(true, true)
	assert_true(brain.is_stressed(), "stressed stored")
	assert_true(brain.is_tired(), "tired stored")
	assert_eq(brain.get_state(), state, "state unchanged")
	assert_eq(brain.describe_key(), key, "describe unchanged")
	assert_eq(brain.get_activity(), "", "no activity started")
	assert_eq(brain.get_emote_kind(), "", "no emote started")
	brain.set_conditions(false, false)
	assert_false(brain.is_stressed(), "stressed cleared")
	assert_false(brain.is_tired(), "tired cleared")


func test_lie_down_delay_defaults_to_the_needs_data_and_validates() -> void:
	var brain: PuppyBrain = PuppyBrain.new()
	assert_eq(brain.get_lie_down_after(), NeedsData.load_default().get_energy("lie_down_after_s"),
			"default matches needs.json")
	assert_true(brain.set_lie_down_after(1.5), "a valid delay is taken")
	assert_eq(brain.get_lie_down_after(), 1.5, "stored")
	for bad: float in [-1.0, NAN, INF]:
		assert_false(brain.set_lie_down_after(bad), "%s is refused" % bad)
	assert_eq(brain.get_lie_down_after(), 1.5, "refused values change nothing")


func test_conditions_do_nothing_in_follow() -> void:
	var brain: PuppyBrain = _brain(_flavor("curious"))
	brain.set_conditions(true, true)
	for i: int in 20:
		assert_eq(brain.tick(1.0, MOVING), [] as Array[Dictionary], "no action while following")
	assert_eq(brain.get_state(), FOLLOW, "still FOLLOW")
	assert_eq(brain.describe_key(), "follow", "describes following")


# --- stressed ----------------------------------------------------------------------------------

func test_stressed_idle_action_is_stay_close_for_every_temperament() -> void:
	for id: String in IDS:
		var brain: PuppyBrain = _idle_brain(_flavor(id))
		brain.set_conditions(true, false)
		var actions: Array[Dictionary] = brain.tick(brain.get_interval(), SETTLED)
		assert_eq(_types(actions), ["face_leader"] as Array[String], "%s stays close when stressed" % id)
		assert_eq(brain.get_activity(), "stay_close", "%s activity" % id)
		assert_eq(brain.describe_key(), "idle_stay_close", "%s describes staying close" % id)


func test_stressed_idle_emote_is_uneasy_on_every_second_action() -> void:
	for id: String in IDS:
		var brain: PuppyBrain = _idle_brain(_flavor(id))
		brain.set_conditions(true, false)
		brain.tick(brain.get_interval(), SETTLED)
		assert_eq(brain.get_emote_kind(), "", "%s: no emote on the first action" % id)
		brain.tick(brain.get_interval(), SETTLED)
		assert_eq(brain.get_emote_kind(), "uneasy", "%s: uneasy on the second action" % id)
		assert_eq(brain.get_state(), IDLE, "%s: the idle emote is not REACT" % id)
		brain.tick(_t("react_s"), SETTLED)
		assert_eq(brain.get_emote_kind(), "", "%s: the emote runs for react_s" % id)


func test_clearing_stress_restores_the_temperament_from_the_next_cycle() -> void:
	for id: String in IDS:
		var brain: PuppyBrain = _idle_brain(_flavor(id))
		var interval: float = brain.get_interval()
		var own_emote: String = BehaviorData.flavor_reaction_emote(_flavor(id))
		brain.set_conditions(true, false)
		brain.tick(interval, SETTLED)
		brain.tick(interval, SETTLED)
		assert_eq(brain.get_emote_kind(), "uneasy", "%s: stressed emote" % id)
		brain.set_conditions(false, false)
		assert_eq(brain.get_emote_kind(), "uneasy", "%s: clearing cancels nothing already shown" % id)
		var third: Array[Dictionary] = brain.tick(interval, SETTLED)
		assert_eq(_types(third), [OWN_ACTION[id]] as Array[String], "%s own action is back" % id)
		brain.sniff_result(false)  # a no-op unless the own action was a sniff
		var fourth: Array[Dictionary] = brain.tick(interval, SETTLED)
		assert_eq(_types(fourth), [OWN_ACTION[id]] as Array[String], "%s own action again" % id)
		assert_eq(brain.get_emote_kind(), own_emote, "%s own emote is back" % id)


func test_stressed_cautious_in_follow_then_idle_starts_stay_close_at_once() -> void:
	# Turning stress on mid-stretch affects the next action only; nothing is emitted by the flag.
	var brain: PuppyBrain = _idle_brain(_flavor("playful"))
	brain.tick(brain.get_interval(), SETTLED)
	assert_eq(brain.get_activity(), "hop", "an unstressed playful puppy hopped")
	brain.set_conditions(true, false)
	assert_eq(brain.get_activity(), "hop", "the flag alone changes nothing")
	var actions: Array[Dictionary] = brain.tick(brain.get_interval(), SETTLED)
	assert_eq(_types(actions), ["face_leader"] as Array[String], "the next action is stay close")


# --- tired: the delay --------------------------------------------------------------------------

func test_tired_just_under_the_delay_does_not_lie_down() -> void:
	var brain: PuppyBrain = _idle_brain(_slow_flavor())
	brain.set_conditions(false, true)
	var delay: float = brain.get_lie_down_after()
	assert_eq(brain.tick(delay - 0.01, SETTLED), [] as Array[Dictionary], "just under: nothing")
	assert_eq(brain.get_activity(), "", "no activity yet")
	assert_eq(brain.describe_key(), "idle", "still plain idle")


func test_tired_exactly_at_the_delay_lies_down_once() -> void:
	var brain: PuppyBrain = _idle_brain(_slow_flavor())
	brain.set_conditions(false, true)
	var actions: Array[Dictionary] = brain.tick(brain.get_lie_down_after(), SETTLED)
	assert_eq(actions, [{"type": "lie_down"}] as Array[Dictionary], "exactly one lie_down at the delay")
	assert_eq(brain.get_activity(), "lie_down", "activity lie_down")
	assert_eq(brain.describe_key(), "idle_lie_down", "describes lying down")
	assert_eq(brain.get_emote_kind(), "sleepy", "yawns")
	assert_eq(brain.get_state(), IDLE, "the sleepy idle emote is not REACT")


func test_tired_over_the_delay_lies_down_once() -> void:
	var brain: PuppyBrain = _idle_brain(_slow_flavor())
	brain.set_conditions(false, true)
	var actions: Array[Dictionary] = brain.tick(brain.get_lie_down_after() + 0.5, SETTLED)
	assert_eq(actions, [{"type": "lie_down"}] as Array[Dictionary], "one lie_down when overshooting")


func test_tired_in_small_steps_lies_down_at_the_delay() -> void:
	var brain: PuppyBrain = _idle_brain(_slow_flavor())
	brain.set_conditions(false, true)
	var emitted: Array[String] = []
	var elapsed: float = 0.0
	var lay_down_at: float = -1.0
	for i: int in 40:
		elapsed += 0.1
		var types: Array[String] = _types(brain.tick(0.1, SETTLED))
		emitted.append_array(types)
		if "lie_down" in types and lay_down_at < 0.0:
			lay_down_at = elapsed
	assert_eq(emitted, ["lie_down"] as Array[String], "exactly one lie_down over 4 s")
	assert_true(absf(lay_down_at - brain.get_lie_down_after()) < 0.11, "lay down at about the delay")


func test_custom_delay_is_used() -> void:
	var brain: PuppyBrain = _idle_brain(_slow_flavor())
	brain.set_lie_down_after(0.5)
	brain.set_conditions(false, true)
	assert_eq(brain.tick(0.4, SETTLED), [] as Array[Dictionary], "under the custom delay")
	assert_eq(_types(brain.tick(0.1, SETTLED)), ["lie_down"] as Array[String], "at the custom delay")


func test_tired_turned_on_later_counts_from_then() -> void:
	var brain: PuppyBrain = _idle_brain(_slow_flavor())
	brain.tick(5.0, SETTLED)  # long idle while rested
	brain.set_conditions(false, true)
	var delay: float = brain.get_lie_down_after()
	assert_eq(brain.tick(delay - 0.01, SETTLED), [] as Array[Dictionary], "the count starts when tired starts")
	assert_eq(_types(brain.tick(0.01, SETTLED)), ["lie_down"] as Array[String], "then lies down at the delay")


func test_rested_puppy_never_lies_down() -> void:
	for id: String in IDS:
		var brain: PuppyBrain = _idle_brain(_flavor(id))
		for i: int in 40:
			var types: Array[String] = _types(brain.tick(0.5, SETTLED))
			assert_false("lie_down" in types, "%s never lies down while rested" % id)
			brain.sniff_result(false)
		assert_false(brain.describe_key() == "idle_lie_down", "%s never describes lying" % id)


func test_a_tired_flag_that_clears_before_the_delay_resets_the_count() -> void:
	var brain: PuppyBrain = _idle_brain(_slow_flavor())
	var delay: float = brain.get_lie_down_after()
	brain.set_conditions(false, true)
	brain.tick(delay - 0.5, SETTLED)
	brain.set_conditions(false, false)
	brain.tick(1.0, SETTLED)  # rested: not counted
	brain.set_conditions(false, true)
	assert_eq(brain.tick(delay - 0.01, SETTLED), [] as Array[Dictionary], "the count restarted")
	assert_eq(_types(brain.tick(0.01, SETTLED)), ["lie_down"] as Array[String], "and completes")


# --- tired: while lying ------------------------------------------------------------------------

func test_lying_emits_no_further_idle_action_and_the_emote_ends() -> void:
	var brain: PuppyBrain = _idle_brain(_flavor("playful"))
	brain.set_lie_down_after(0.5)
	brain.set_conditions(false, true)
	assert_eq(_types(brain.tick(0.5, SETTLED)), ["lie_down"] as Array[String], "lay down")
	for i: int in 20:
		assert_eq(brain.tick(1.0, SETTLED), [] as Array[Dictionary], "no further idle action (tick %d)" % i)
	assert_eq(brain.get_emote_kind(), "", "the sleepy emote lasted react_s")
	assert_eq(brain.describe_key(), "idle_lie_down", "still lying")
	assert_eq(brain.get_base_state(), IDLE, "still IDLE")


func test_sleepy_emote_lasts_react_s() -> void:
	var brain: PuppyBrain = _idle_brain(_slow_flavor())
	brain.set_conditions(false, true)
	brain.tick(brain.get_lie_down_after(), SETTLED)
	brain.tick(_t("react_s") - 0.1, SETTLED)
	assert_eq(brain.get_emote_kind(), "sleepy", "still yawning just before react_s")
	brain.tick(0.1, SETTLED)
	assert_eq(brain.get_emote_kind(), "", "done at react_s")


func test_leader_moving_stands_it_up_and_the_next_stretch_lies_down_again() -> void:
	var brain: PuppyBrain = _idle_brain(_slow_flavor())
	brain.set_conditions(false, true)
	brain.tick(brain.get_lie_down_after(), SETTLED)
	assert_eq(brain.describe_key(), "idle_lie_down", "lying")
	var actions: Array[Dictionary] = brain.tick(0.1, MOVING)
	assert_eq(actions, [] as Array[Dictionary], "standing up emits nothing")
	assert_eq(brain.get_base_state(), FOLLOW, "back to FOLLOW")
	assert_eq(brain.get_activity(), "", "the activity ended")
	assert_eq(brain.get_emote_kind(), "", "the emote ended")
	assert_eq(brain.describe_key(), "follow", "describes following")
	brain.tick(_t("idle_delay_s"), SETTLED)
	assert_eq(brain.get_base_state(), IDLE, "idle again")
	assert_eq(brain.describe_key(), "idle", "a fresh stretch is not lying yet")
	var delay: float = brain.get_lie_down_after()
	assert_eq(brain.tick(delay - 0.01, SETTLED), [] as Array[Dictionary], "the count restarted")
	assert_eq(_types(brain.tick(0.01, SETTLED)), ["lie_down"] as Array[String], "one new lie_down")


func test_an_unsettled_dog_also_ends_the_stretch() -> void:
	var brain: PuppyBrain = _idle_brain(_slow_flavor())
	brain.set_conditions(false, true)
	brain.tick(brain.get_lie_down_after(), SETTLED)
	brain.tick(0.1, {"leader_moving": false, "settled": false})
	assert_eq(brain.get_base_state(), FOLLOW, "disturbance returns to FOLLOW")
	assert_eq(brain.get_activity(), "", "the activity ended")


func test_lying_persists_if_tired_clears_while_lying() -> void:
	var brain: PuppyBrain = _idle_brain(_flavor("playful"))
	brain.set_lie_down_after(0.5)
	brain.set_conditions(false, true)
	brain.tick(0.5, SETTLED)
	brain.set_conditions(false, false)
	for i: int in 10:
		assert_eq(brain.tick(1.0, SETTLED), [] as Array[Dictionary], "still lying, no action (tick %d)" % i)
	assert_eq(brain.describe_key(), "idle_lie_down", "stays down until the stretch ends")


# --- tired: a sniff finishes first ---------------------------------------------------------------

func test_a_sniff_finishes_before_lying_down() -> void:
	var brain: PuppyBrain = _idle_brain(_flavor("curious"))
	brain.set_lie_down_after(0.5)
	var out: Array[Dictionary] = brain.tick(brain.get_interval(), SETTLED)
	assert_eq(_types(out), ["sniff_out"] as Array[String], "the sniff starts")
	brain.set_conditions(false, true)
	assert_eq(brain.tick(0.6, SETTLED), [] as Array[Dictionary], "unanswered sniff_out: no lie_down")
	brain.sniff_result(true)
	assert_eq(brain.tick(0.4, SETTLED), [] as Array[Dictionary], "sniff_back pending: no lie_down yet")
	var back: Array[Dictionary] = brain.tick(_t("sniff_s") - 0.4, SETTLED)
	assert_eq(_types(back), ["sniff_back"] as Array[String], "the sniff_back comes first")
	assert_eq(brain.tick(0.6, SETTLED), [] as Array[Dictionary], "the sniff step isn't over: no lie_down")
	assert_eq(brain.describe_key(), "idle_sniff", "still sniffing")
	assert_true(brain.end_activity("sniff"), "the controller reports the sniff over")
	assert_eq(brain.tick(0.4, SETTLED), [] as Array[Dictionary], "the count starts after the sniff")
	assert_eq(_types(brain.tick(0.1, SETTLED)), ["lie_down"] as Array[String], "then lies down")
	assert_eq(brain.describe_key(), "idle_lie_down", "describes lying down")


func test_an_in_place_sniff_does_not_block_lying_down() -> void:
	var brain: PuppyBrain = _idle_brain(_flavor("curious"))
	brain.set_lie_down_after(0.5)
	brain.tick(brain.get_interval(), SETTLED)
	brain.sniff_result(false)
	brain.set_conditions(false, true)
	assert_eq(_types(brain.tick(0.5, SETTLED)), ["lie_down"] as Array[String], "no movement mid-flight to wait for")
	assert_eq(brain.get_activity(), "lie_down", "the activity is lying")


# --- tired: REACT, HELD ------------------------------------------------------------------------

func test_react_pauses_the_lie_down_countdown() -> void:
	var brain: PuppyBrain = _idle_brain(_slow_flavor())
	brain.set_lie_down_after(0.5)
	brain.set_conditions(false, true)
	assert_true(brain.react("happy"), "a reaction starts")
	assert_eq(brain.tick(0.5, SETTLED), [] as Array[Dictionary], "paused during REACT")
	assert_eq(brain.tick(0.5, SETTLED), [] as Array[Dictionary], "paused during REACT, still")
	assert_eq(brain.get_state(), PuppyBrain.State.REACT, "still reacting")
	assert_eq(brain.tick(0.2, SETTLED), [] as Array[Dictionary], "the reaction ends; only its last 0.2 s counts")
	assert_eq(brain.get_state(), IDLE, "back to IDLE")
	assert_eq(brain.tick(0.2, SETTLED), [] as Array[Dictionary], "0.4 s counted: under the delay")
	assert_eq(_types(brain.tick(0.1, SETTLED)), ["lie_down"] as Array[String], "lies down once 0.5 s are counted")


func test_react_over_lying_shows_the_reaction_then_lying_again() -> void:
	var brain: PuppyBrain = _idle_brain(_slow_flavor())
	brain.set_conditions(false, true)
	brain.tick(brain.get_lie_down_after(), SETTLED)
	brain.react("excited")
	assert_eq(brain.describe_key(), "react_excited", "the reaction is shown")
	brain.tick(_t("react_s"), SETTLED)
	assert_eq(brain.describe_key(), "idle_lie_down", "lying again after it")
	assert_eq(brain.tick(1.0, SETTLED), [] as Array[Dictionary], "and still no new action")


func test_held_ignores_both_flags() -> void:
	var brain: PuppyBrain = _idle_brain(_flavor("curious"))
	brain.hold()
	brain.set_conditions(true, true)
	for i: int in 20:
		assert_eq(brain.tick(1.0, SETTLED), [] as Array[Dictionary], "HELD emits nothing (tick %d)" % i)
	assert_eq(brain.get_base_state(), HELD, "still HELD")
	assert_eq(brain.get_activity(), "", "no activity while held")
	assert_eq(brain.describe_key(), "held", "describes being held")
	assert_eq(brain.get_emote_kind(), "", "no emote while held")


func test_held_then_released_starts_a_clean_tired_stretch() -> void:
	var brain: PuppyBrain = _idle_brain(_slow_flavor())
	brain.set_conditions(false, true)
	brain.tick(brain.get_lie_down_after(), SETTLED)
	brain.hold()
	assert_eq(brain.get_activity(), "", "holding ends lying")
	brain.tick(10.0, SETTLED)
	assert_true(brain.release(), "released")
	brain.tick(_t("idle_delay_s"), SETTLED)
	assert_eq(brain.get_base_state(), IDLE, "idle again")
	var delay: float = brain.get_lie_down_after()
	assert_eq(brain.tick(delay - 0.01, SETTLED), [] as Array[Dictionary], "a fresh count")
	assert_eq(_types(brain.tick(0.01, SETTLED)), ["lie_down"] as Array[String], "lies down again")


# --- both flags --------------------------------------------------------------------------------

func test_both_flags_lie_down_wins() -> void:
	var brain: PuppyBrain = _idle_brain(_slow_flavor("hop"))
	brain.set_lie_down_after(1.0)
	brain.set_conditions(true, true)
	assert_eq(_types(brain.tick(1.0, SETTLED)), ["lie_down"] as Array[String], "lie_down, not stay close")
	assert_eq(brain.get_emote_kind(), "sleepy", "sleepy, not uneasy")
	assert_eq(brain.describe_key(), "idle_lie_down", "lying")
	for i: int in 10:
		assert_eq(brain.tick(5.0, SETTLED), [] as Array[Dictionary], "stay close is moot while lying")


func test_both_flags_stay_close_until_the_delay_when_actions_come_first() -> void:
	var brain: PuppyBrain = _idle_brain(_flavor("curious"))  # first action at 2.0 s, delay 2.5 s
	brain.set_conditions(true, true)
	assert_eq(_types(brain.tick(2.0, SETTLED)), ["face_leader"] as Array[String], "stay close first")
	assert_eq(_types(brain.tick(0.5, SETTLED)), ["lie_down"] as Array[String], "then lie_down at the delay")
	assert_eq(brain.tick(10.0, SETTLED), [] as Array[Dictionary], "and nothing more")


# --- flags off equal the old behavior; determinism ----------------------------------------------

## Drives `brain` through a fixed script and returns what happened, one line per tick.
func _run(brain: PuppyBrain, touch_flags: bool, conditions: Callable = Callable()) -> Array[String]:
	var log: Array[String] = []
	for i: int in 60:
		if conditions.is_valid():
			conditions.call(brain, i)
		elif touch_flags:
			brain.set_conditions(false, false)
		var ctx: Dictionary = MOVING if (i >= 20 and i < 22) else SETTLED
		var actions: Array[Dictionary] = brain.tick(0.5, ctx)
		for action: Dictionary in actions:
			if action["type"] == "sniff_out":
				brain.sniff_result(i % 2 == 0)
			elif action["type"] == "sniff_back":
				brain.end_activity("sniff")
			elif action["type"] == "hop":
				brain.end_activity("hop")
		if i == 30:
			brain.react("excited")
		log.append("%s|%s|%s|%s|%s" % [i, JSON.stringify(actions), brain.describe_key(),
				brain.get_emote_kind(), brain.get_state()])
	return log


func test_flags_off_behaves_like_never_setting_them() -> void:
	for id: String in IDS:
		var untouched: Array[String] = _run(_brain(_flavor(id)), false)
		var cleared: Array[String] = _run(_brain(_flavor(id)), true)
		assert_eq(cleared, untouched, "%s: flags false equals no flags" % id)
		var seen_action: bool = false
		for line: String in untouched:
			if line.contains(OWN_ACTION[id]):
				seen_action = true
		assert_true(seen_action, "%s: the script exercised its own idle action" % id)
		for line: String in untouched:
			assert_false(line.contains("lie_down"), "%s: never lies down by itself" % id)


func test_same_ticks_same_actions_with_conditions() -> void:
	for id: String in IDS:
		var script: Callable = func(brain: PuppyBrain, i: int) -> void:
			brain.set_conditions(i % 20 >= 4 and i % 20 < 10, i % 30 >= 8)
		var first: Array[String] = _run(_brain(_flavor(id)), false, script)
		var second: Array[String] = _run(_brain(_flavor(id)), false, script)
		assert_eq(second, first, "%s: two brains, same ticks, same log" % id)
		var lay_down: bool = false
		for line: String in first:
			if line.contains("lie_down"):
				lay_down = true
		assert_true(lay_down, "%s: the script did reach lie_down" % id)

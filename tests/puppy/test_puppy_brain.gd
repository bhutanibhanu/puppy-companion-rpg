## puppy-m1 T3: PuppyBrain, the pure puppy FSM. Every test drives time with explicit dt through
## tick(); no nodes, timers or awaits. Timings come from the shipped behavior.json (loaded once
## per test), flavors from the shipped temperaments.json, so the tests track the data.
## choose_sniff_cell() is tested on a WorldGrid built with from_cells().
extends "res://tests/test_case.gd"

const PuppyBrain := preload("res://scripts/puppy/puppy_brain.gd")
const BehaviorData := preload("res://scripts/puppy/behavior_data.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

const TEMPERAMENTS_PATH: String = "res://data/puppy/temperaments.json"
const SETTLED: Dictionary = {"leader_moving": false, "settled": true}
const MOVING: Dictionary = {"leader_moving": true, "settled": false}
const UNSETTLED: Dictionary = {"leader_moving": false, "settled": false}
const NO_CELL: Vector2i = WorldGrid.NO_CELL
const BOUNDS: Rect2i = Rect2i(0, 0, 10, 10)
const FOLLOW: int = PuppyBrain.State.FOLLOW
const IDLE: int = PuppyBrain.State.IDLE
const REACT: int = PuppyBrain.State.REACT
const HELD: int = PuppyBrain.State.HELD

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


func _brain(flavor: Dictionary) -> PuppyBrain:
	var brain: PuppyBrain = PuppyBrain.new()
	brain.configure(flavor, _data)
	return brain


## A brain of temperament `id`, ticked into IDLE.
func _idle_brain(id: String) -> PuppyBrain:
	var brain: PuppyBrain = _brain(_flavor(id))
	brain.tick(_t("idle_delay_s"), SETTLED)
	assert_eq(brain.get_state(), IDLE, "%s reached IDLE" % id)
	return brain


func _types(actions: Array[Dictionary]) -> Array[String]:
	var out: Array[String] = []
	for action: Dictionary in actions:
		out.append(action["type"])
	return out


func _cells(list: Array) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for c: Vector2i in list:
		out.append(c)
	return out


# --- FOLLOW <-> IDLE ---------------------------------------------------------------------------

func test_starts_in_follow() -> void:
	var brain: PuppyBrain = _brain({})
	assert_eq(brain.get_state(), FOLLOW)
	assert_eq(brain.get_base_state(), FOLLOW)
	assert_false(brain.is_held())
	assert_eq(brain.describe_key(), "follow")
	assert_eq(brain.get_emote_kind(), "")


func test_follow_to_idle_after_idle_delay_not_before() -> void:
	var brain: PuppyBrain = _brain(_flavor("cautious"))
	var delay: float = _t("idle_delay_s")
	assert_eq(brain.tick(delay * 0.5, SETTLED), [] as Array[Dictionary])
	assert_eq(brain.get_state(), FOLLOW, "half the delay")
	brain.tick(delay * 0.25, SETTLED)
	assert_eq(brain.get_state(), FOLLOW, "three quarters of the delay")
	brain.tick(delay * 0.25, SETTLED)
	assert_eq(brain.get_state(), IDLE, "the full delay")
	assert_eq(brain.get_base_state(), IDLE)
	assert_eq(brain.describe_key(), "idle", "no idle activity yet")


func test_unsettled_or_moving_resets_the_still_timer() -> void:
	var delay: float = _t("idle_delay_s")
	for ctx: Dictionary in [MOVING, UNSETTLED, {}]:
		var brain: PuppyBrain = _brain({})
		brain.tick(delay * 0.75, SETTLED)
		brain.tick(0.0, ctx)
		brain.tick(delay * 0.5, SETTLED)
		assert_eq(brain.get_state(), FOLLOW, "still timer reset by %s" % [ctx])
		brain.tick(delay * 0.5, SETTLED)
		assert_eq(brain.get_state(), IDLE, "then idle after a full delay (%s)" % [ctx])


func test_leader_moving_from_idle_goes_to_follow_at_once() -> void:
	for ctx: Dictionary in [MOVING, UNSETTLED]:
		var brain: PuppyBrain = _idle_brain("playful")
		assert_eq(brain.tick(0.01, ctx), [] as Array[Dictionary])
		assert_eq(brain.get_state(), FOLLOW, "%s" % [ctx])
		assert_eq(brain.describe_key(), "follow")


func test_leader_moving_cancels_pending_sniff_back() -> void:
	var brain: PuppyBrain = _idle_brain("curious")
	assert_eq(_types(brain.tick(brain.get_interval(), SETTLED)), ["sniff_out"] as Array[String])
	brain.sniff_result(true)
	brain.tick(_t("sniff_s") * 0.5, SETTLED)
	brain.tick(0.01, MOVING)
	assert_eq(brain.get_state(), FOLLOW)
	brain.tick(_t("idle_delay_s"), SETTLED)
	assert_eq(brain.get_state(), IDLE, "idle again")
	assert_eq(brain.describe_key(), "idle", "fresh idle stretch")
	# The idle interval (2 s) is longer than sniff_s, so any action here would be a stale sniff_back.
	assert_eq(brain.tick(_t("sniff_s"), SETTLED), [] as Array[Dictionary], "no stale sniff_back")


# --- Idle actions ------------------------------------------------------------------------------

func test_each_idle_action_at_the_interval_with_alternate_emotes() -> void:
	var expected: Dictionary = {"curious": "sniff_out", "cautious": "face_leader", "playful": "hop"}
	var emotes: Dictionary = {"curious": "curious", "cautious": "uneasy", "playful": "excited"}
	var describes: Dictionary = {
		"curious": "idle_sniff_in_place", "cautious": "idle_stay_close", "playful": "idle_hop",
	}
	for id: String in expected:
		var brain: PuppyBrain = _idle_brain(id)
		var interval: float = brain.get_interval()
		assert_eq(interval, float(_flavor(id)["idle_look_around_interval_s"]), id)
		var types: Array[String] = []
		types.append(expected[id])
		# Cycle 1: no emote.
		assert_eq(brain.tick(interval - 0.25, SETTLED), [] as Array[Dictionary], "%s before" % id)
		assert_eq(_types(brain.tick(0.25, SETTLED)), types, "%s cycle 1" % id)
		if id == "curious":
			brain.sniff_result(false)
		assert_eq(brain.get_emote_kind(), "", "%s no emote on cycle 1" % id)
		assert_eq(brain.describe_key(), describes[id], "%s describe" % id)
		# Cycle 2: an idle emote, but the state stays IDLE.
		assert_eq(_types(brain.tick(interval, SETTLED)), types, "%s cycle 2" % id)
		if id == "curious":
			brain.sniff_result(false)
		assert_eq(brain.get_emote_kind(), emotes[id], "%s emote on cycle 2" % id)
		assert_eq(brain.get_state(), IDLE, "%s idle emote is not REACT" % id)
		assert_eq(brain.describe_key(), describes[id], "%s describe during idle emote" % id)
		brain.tick(_t("react_s") - 0.05, SETTLED)
		assert_eq(brain.get_emote_kind(), emotes[id], "%s emote still showing" % id)
		brain.tick(0.1, SETTLED)
		assert_eq(brain.get_emote_kind(), "", "%s emote over after react_s" % id)
		# Cycle 3: none; cycle 4: emote again.
		assert_eq(_types(brain.tick(interval - _t("react_s") - 0.05, SETTLED)), types, "%s cycle 3" % id)
		if id == "curious":
			brain.sniff_result(false)
		assert_eq(brain.get_emote_kind(), "", "%s no emote on cycle 3" % id)
		assert_eq(_types(brain.tick(interval, SETTLED)), types, "%s cycle 4" % id)
		assert_eq(brain.get_emote_kind(), emotes[id], "%s emote on cycle 4" % id)


func test_sniff_out_then_sniff_back_after_sniff_s() -> void:
	var brain: PuppyBrain = _idle_brain("curious")
	var sniff_s: float = _t("sniff_s")
	assert_eq(brain.tick(brain.get_interval(), SETTLED), [{"type": "sniff_out", "index": 0}] as Array[Dictionary])
	assert_eq(brain.describe_key(), "idle_sniff", "sniffing while the result is outstanding")
	brain.sniff_result(true)
	assert_eq(brain.describe_key(), "idle_sniff")
	assert_eq(brain.tick(sniff_s - 0.1, SETTLED), [] as Array[Dictionary], "not yet")
	assert_eq(brain.tick(0.1, SETTLED), [{"type": "sniff_back"}] as Array[Dictionary])
	assert_eq(brain.tick(sniff_s, SETTLED), [] as Array[Dictionary], "sniff_back only once")
	assert_eq(brain.describe_key(), "idle_sniff")
	# Next cycle: the next sniff index.
	assert_eq(brain.tick(brain.get_interval(), SETTLED), [{"type": "sniff_out", "index": 1}] as Array[Dictionary])


func test_sniff_that_cannot_move_is_stationary() -> void:
	var brain: PuppyBrain = _idle_brain("curious")
	brain.tick(brain.get_interval(), SETTLED)
	brain.sniff_result(false)
	assert_eq(brain.describe_key(), "idle_sniff_in_place")
	assert_eq(brain.tick(_t("sniff_s") - 0.1, SETTLED), [] as Array[Dictionary], "no sniff_back")
	assert_eq(brain.describe_key(), "idle_sniff_in_place", "sniffing in place for sniff_s")
	assert_eq(brain.tick(0.1, SETTLED), [] as Array[Dictionary], "no sniff_back")
	assert_eq(brain.get_state(), IDLE)
	assert_eq(brain.describe_key(), "idle", "in-place sniff over after sniff_s (F2)")
	assert_eq(brain.get_activity(), "")


# --- Activity in progress (F2: describe matches what is visible) ------------------------------

func test_moved_sniff_describes_sniffing_until_end_activity() -> void:
	var brain: PuppyBrain = _idle_brain("curious")
	brain.tick(brain.get_interval(), SETTLED)
	assert_eq(brain.describe_key(), "idle_sniff")
	assert_false(brain.end_activity("sniff"), "not over while the sniff_out is unanswered")
	brain.sniff_result(true)
	assert_false(brain.end_activity("sniff"), "not over while the sniff_back is pending")
	assert_eq(brain.describe_key(), "idle_sniff", "out sniffing")
	assert_eq(brain.tick(_t("sniff_s"), SETTLED), [{"type": "sniff_back"}] as Array[Dictionary])
	assert_eq(brain.describe_key(), "idle_sniff", "walking back")
	brain.tick(0.1, SETTLED)
	assert_eq(brain.describe_key(), "idle_sniff", "no timer ends a moved sniff")
	assert_false(brain.end_activity("hop"), "another activity: ignored")
	assert_eq(brain.describe_key(), "idle_sniff")
	assert_true(brain.end_activity("sniff"), "the controller reports the sniff over")
	assert_eq(brain.describe_key(), "idle", "back on the rest cell")
	assert_false(brain.end_activity("sniff"), "already over")
	assert_eq(brain.get_state(), IDLE)
	# The next sniff describes sniffing again.
	assert_eq(_types(brain.tick(brain.get_interval(), SETTLED)), ["sniff_out"] as Array[String])
	assert_eq(brain.describe_key(), "idle_sniff")


func test_hop_describes_hopping_until_end_activity_or_the_safety_net() -> void:
	var brain: PuppyBrain = _idle_brain("playful")
	assert_eq(_types(brain.tick(brain.get_interval(), SETTLED)), ["hop"] as Array[String])
	assert_eq(brain.describe_key(), "idle_hop")
	assert_false(brain.end_activity("sniff"), "another activity: ignored")
	brain.tick(0.1, SETTLED)
	assert_eq(brain.describe_key(), "idle_hop", "mid-hop")
	assert_true(brain.end_activity("hop"), "the tween ended")
	assert_eq(brain.describe_key(), "idle")
	# Safety net: no end_activity at all.
	assert_eq(_types(brain.tick(brain.get_interval() - 0.1, SETTLED)), ["hop"] as Array[String])
	brain.tick(PuppyBrain.HOP_MAX_S - 0.05, SETTLED)
	assert_eq(brain.describe_key(), "idle_hop", "before HOP_MAX_S")
	brain.tick(0.05, SETTLED)
	assert_eq(brain.describe_key(), "idle", "the brain ends a hop after HOP_MAX_S")
	assert_false(brain.end_activity("hop"), "a late tween end changes nothing")
	assert_eq(brain.describe_key(), "idle")


func test_stay_close_is_a_standing_posture_for_the_idle_stretch() -> void:
	var brain: PuppyBrain = _idle_brain("cautious")
	assert_eq(_types(brain.tick(brain.get_interval(), SETTLED)), ["face_leader"] as Array[String])
	assert_eq(brain.describe_key(), "idle_stay_close")
	brain.tick(brain.get_interval() - 0.25, SETTLED)
	assert_eq(brain.describe_key(), "idle_stay_close", "no timer ends it")
	assert_false(brain.end_activity("hop"))
	assert_eq(brain.describe_key(), "idle_stay_close")
	brain.tick(0.01, MOVING)
	assert_eq(brain.describe_key(), "follow", "leaving IDLE ends it")
	brain.tick(_t("idle_delay_s"), SETTLED)
	assert_eq(brain.describe_key(), "idle", "a fresh idle stretch")


func test_reaction_over_an_activity_then_the_activity_status() -> void:
	# A hop that ends during a reaction: the reaction shows, then the generic idle text.
	var hop: PuppyBrain = _idle_brain("playful")
	hop.tick(hop.get_interval(), SETTLED)
	hop.react("excited")
	assert_eq(hop.describe_key(), "react_excited")
	assert_true(hop.end_activity("hop"))
	assert_eq(hop.describe_key(), "react_excited", "the reaction still shows")
	hop.tick(_t("react_s"), SETTLED)
	assert_eq(hop.describe_key(), "idle", "after it: the hop is over")
	# An in-place sniff: its timer pauses with the other idle timers during a reaction.
	var sniff: PuppyBrain = _idle_brain("curious")
	sniff.tick(sniff.get_interval(), SETTLED)
	sniff.sniff_result(false)
	sniff.tick(_t("sniff_s") * 0.5, SETTLED)
	sniff.react("curious")
	sniff.tick(_t("react_s") - 0.05, SETTLED)
	assert_eq(sniff.describe_key(), "react_curious")
	sniff.tick(0.05, SETTLED)  # the reaction ends; idle timers resume for this 0.05
	assert_eq(sniff.describe_key(), "idle_sniff_in_place", "after it: still sniffing in place")
	sniff.tick(_t("sniff_s") * 0.5 - 0.1, SETTLED)
	assert_eq(sniff.describe_key(), "idle_sniff_in_place", "the timer paused during the reaction")
	sniff.tick(0.1, SETTLED)
	assert_eq(sniff.describe_key(), "idle", "then over")


func test_sniff_result_without_an_outstanding_sniff_is_ignored() -> void:
	var brain: PuppyBrain = _idle_brain("curious")
	brain.sniff_result(true)
	assert_eq(brain.describe_key(), "idle")
	assert_eq(brain.tick(_t("sniff_s"), SETTLED), [] as Array[Dictionary], "no sniff_back")
	# A result arriving after the dog left IDLE is ignored too.
	brain.tick(brain.get_interval(), SETTLED)
	brain.tick(0.01, MOVING)
	brain.sniff_result(true)
	brain.tick(_t("idle_delay_s"), SETTLED)
	assert_eq(brain.tick(_t("sniff_s"), SETTLED), [] as Array[Dictionary], "no sniff_back")


func test_unknown_or_empty_flavor_falls_back() -> void:
	var bad_flavors: Array[Dictionary] = [
		{},
		{"idle_action": "dance", "reaction_emote": "angry", "idle_look_around_interval_s": -1.0},
		{"idle_action": 3, "reaction_emote": null, "idle_look_around_interval_s": "2"},
		{"idle_action": "", "reaction_emote": "", "idle_look_around_interval_s": true},
		{"idle_look_around_interval_s": 0},
	]
	for flavor: Dictionary in bad_flavors:
		var brain: PuppyBrain = _brain(flavor)
		assert_eq(brain.get_idle_action(), "stay_close", "%s" % [flavor])
		assert_eq(brain.get_reaction_emote(), "curious", "%s" % [flavor])
		assert_eq(brain.get_interval(), PuppyBrain.FALLBACK_INTERVAL_S, "%s" % [flavor])
		brain.tick(_t("idle_delay_s"), SETTLED)
		assert_eq(_types(brain.tick(3.0, SETTLED)), ["face_leader"] as Array[String], "%s" % [flavor])
	var int_interval: PuppyBrain = _brain({"idle_look_around_interval_s": 2})
	assert_eq(int_interval.get_interval(), 2.0, "an int interval is accepted")


func test_configure_without_data_loads_the_default_file() -> void:
	var brain: PuppyBrain = PuppyBrain.new()
	brain.configure(_flavor("playful"))
	assert_eq(brain.get_data().get_timing("react_s"), _t("react_s"))
	assert_eq(brain.get_idle_action(), "hop")
	assert_eq(brain.get_reaction_emote(), "excited")
	assert_eq(brain.get_interval(), 3.0)


# --- REACT overlay -----------------------------------------------------------------------------

func test_react_in_follow_then_back_to_follow() -> void:
	var brain: PuppyBrain = _brain({})
	assert_true(brain.react("excited"))
	assert_eq(brain.get_state(), REACT)
	assert_eq(brain.get_base_state(), FOLLOW)
	assert_eq(brain.describe_key(), "react_excited")
	assert_eq(brain.get_emote_kind(), "excited")
	brain.tick(_t("react_s") - 0.05, MOVING)
	assert_eq(brain.get_state(), REACT, "before react_s")
	brain.tick(0.05, MOVING)
	assert_eq(brain.get_state(), FOLLOW, "after react_s")
	assert_eq(brain.get_emote_kind(), "")
	assert_eq(brain.describe_key(), "follow")


func test_react_in_idle_pauses_idle_actions() -> void:
	var brain: PuppyBrain = _idle_brain("playful")
	var interval: float = brain.get_interval()
	brain.tick(interval - 0.5, SETTLED)
	assert_true(brain.react("curious"))
	assert_eq(brain.get_state(), REACT)
	assert_eq(brain.get_base_state(), IDLE)
	assert_eq(brain.tick(_t("react_s") - 0.05, SETTLED), [] as Array[Dictionary], "paused")
	assert_eq(brain.get_state(), REACT)
	assert_eq(brain.tick(0.05, SETTLED), [] as Array[Dictionary], "idle timer resumed, not elapsed")
	assert_eq(brain.get_state(), IDLE, "back to IDLE")
	assert_eq(brain.describe_key(), "idle")
	assert_eq(brain.tick(0.4, SETTLED), [] as Array[Dictionary])
	assert_eq(_types(brain.tick(0.05, SETTLED)), ["hop"] as Array[String], "the paused remainder")


func test_react_pauses_pending_sniff_back() -> void:
	var brain: PuppyBrain = _idle_brain("curious")
	brain.tick(brain.get_interval(), SETTLED)
	brain.sniff_result(true)
	brain.tick(_t("sniff_s") - 0.25, SETTLED)
	brain.react("excited")
	assert_eq(brain.tick(_t("react_s") - 0.05, SETTLED), [] as Array[Dictionary], "paused")
	assert_eq(brain.tick(0.125, SETTLED), [] as Array[Dictionary], "resumed")
	assert_eq(brain.tick(0.125, SETTLED), [{"type": "sniff_back"}] as Array[Dictionary])


func test_reaction_ends_in_the_reevaluated_base_state() -> void:
	var brain: PuppyBrain = _idle_brain("cautious")
	brain.react("uneasy")
	brain.tick(0.1, MOVING)
	assert_eq(brain.get_state(), REACT, "following never pauses, but the reaction shows")
	assert_eq(brain.get_base_state(), FOLLOW, "base re-evaluated")
	brain.tick(_t("react_s"), MOVING)
	assert_eq(brain.get_state(), FOLLOW)


func test_react_in_held_stays_held() -> void:
	var brain: PuppyBrain = _brain({})
	brain.hold()
	assert_true(brain.react("uneasy"))
	assert_eq(brain.get_state(), REACT)
	assert_eq(brain.get_base_state(), HELD)
	assert_eq(brain.describe_key(), "react_uneasy")
	assert_eq(brain.tick(_t("react_s") + 1.0, MOVING), [] as Array[Dictionary])
	assert_eq(brain.get_state(), HELD, "reaction expiry never leaves HELD")
	assert_eq(brain.describe_key(), "held")


func test_new_react_replaces_a_running_one() -> void:
	var brain: PuppyBrain = _brain({})
	brain.react("curious")
	brain.tick(_t("react_s") - 0.1, MOVING)
	assert_true(brain.react("excited"))
	brain.tick(0.2, MOVING)
	assert_eq(brain.get_state(), REACT, "the new reaction runs a full react_s")
	assert_eq(brain.get_emote_kind(), "excited")
	assert_eq(brain.describe_key(), "react_excited")
	brain.tick(_t("react_s"), MOVING)
	assert_eq(brain.get_state(), FOLLOW)


func test_invalid_react_kind_changes_nothing() -> void:
	var brain: PuppyBrain = _idle_brain("cautious")
	var changes: Array = []
	brain.state_changed.connect(func(old_state: int, new_state: int) -> void:
		changes.append([old_state, new_state]))
	for kind: String in ["angry", "", "Curious"]:
		assert_false(brain.react(kind), kind)
	assert_eq(brain.get_state(), IDLE)
	assert_eq(brain.get_emote_kind(), "")
	assert_eq(brain.describe_key(), "idle")
	assert_eq(changes, [], "no signal")


# --- HELD --------------------------------------------------------------------------------------

func test_hold_cancels_pending_sniff_back_and_never_leaves_held() -> void:
	var brain: PuppyBrain = _idle_brain("curious")
	brain.tick(brain.get_interval(), SETTLED)
	brain.sniff_result(true)
	brain.hold()
	assert_eq(brain.get_state(), HELD)
	assert_true(brain.is_held())
	assert_eq(brain.describe_key(), "held")
	for i: int in 20:
		var ctx: Dictionary = [SETTLED, MOVING, UNSETTLED][i % 3]
		assert_eq(brain.tick(1.0, ctx), [] as Array[Dictionary], "tick %d emits nothing" % i)
		assert_eq(brain.get_state(), HELD, "tick %d stays HELD" % i)
	brain.sniff_result(true)
	assert_eq(brain.tick(_t("sniff_s"), SETTLED), [] as Array[Dictionary], "no late sniff_back")


func test_hold_cancels_the_idle_emote() -> void:
	var brain: PuppyBrain = _idle_brain("cautious")
	brain.tick(brain.get_interval(), SETTLED)
	brain.tick(brain.get_interval(), SETTLED)
	assert_eq(brain.get_emote_kind(), "uneasy", "idle emote running")
	brain.hold()
	assert_eq(brain.get_emote_kind(), "")


func test_held_actions_describe() -> void:
	var brain: PuppyBrain = _brain({})
	assert_false(brain.set_held_action("approach"), "ignored unless HELD")
	assert_eq(brain.describe_key(), "follow")
	brain.hold()
	assert_true(brain.set_held_action("approach"))
	assert_eq(brain.describe_key(), "held_approach")
	assert_true(brain.set_held_action("retreat"))
	assert_eq(brain.describe_key(), "held_retreat")
	assert_false(brain.set_held_action("bogus"))
	assert_eq(brain.describe_key(), "held_retreat", "unknown kind ignored")
	assert_true(brain.set_held_action("hold"))
	assert_eq(brain.describe_key(), "held")
	brain.set_held_action("approach")
	brain.hold()
	assert_eq(brain.describe_key(), "held", "hold() resets the held action")


func test_release() -> void:
	var brain: PuppyBrain = _brain({})
	var delay: float = _t("idle_delay_s")
	assert_false(brain.release(), "not held")
	brain.tick(delay * 0.75, SETTLED)
	brain.hold()
	brain.set_held_action("retreat")
	assert_true(brain.release())
	assert_eq(brain.get_state(), FOLLOW)
	assert_false(brain.is_held())
	assert_eq(brain.describe_key(), "follow")
	assert_false(brain.release(), "already released")
	brain.tick(delay * 0.5, SETTLED)
	assert_eq(brain.get_state(), FOLLOW, "timers were reset")
	brain.tick(delay * 0.5, SETTLED)
	assert_eq(brain.get_state(), IDLE, "then IDLE once settled")


# --- describe, signal, determinism -------------------------------------------------------------

func test_describe_key_is_always_a_known_key() -> void:
	var seen: Dictionary = {}
	for id: String in ["curious", "cautious", "playful"]:
		var brain: PuppyBrain = _brain(_flavor(id))
		seen[brain.describe_key()] = true
		brain.tick(_t("idle_delay_s"), SETTLED)
		seen[brain.describe_key()] = true
		brain.tick(brain.get_interval(), SETTLED)
		if id == "curious":
			seen[brain.describe_key()] = true
			brain.sniff_result(false)
		seen[brain.describe_key()] = true
		for kind: String in BehaviorData.DOG_EMOTE_KINDS:
			brain.react(kind)
			seen[brain.describe_key()] = true
		brain.tick(_t("react_s"), MOVING)  # let the last reaction expire
		brain.hold()
		for action: String in PuppyBrain.HELD_ACTIONS:
			brain.set_held_action(action)
			seen[brain.describe_key()] = true
	# puppy-m2 T4: a tired puppy lying down reaches idle_lie_down.
	var tired_brain: PuppyBrain = _idle_brain("curious")
	tired_brain.set_conditions(false, true)
	tired_brain.tick(tired_brain.get_lie_down_after(), SETTLED)
	seen[tired_brain.describe_key()] = true
	var keys: Array = seen.keys()
	keys.sort()
	var expected: Array = []
	expected.append_array(BehaviorData.DESCRIBE_KEYS)
	# The homecoming poses are a describe override on the dog (puppy-m2 T3 added the keys), not
	# something the brain produces.
	for key: String in ["pose_lie_down", "pose_sit"]:
		expected.erase(key)
	expected.sort()
	assert_eq(keys, expected, "every describe key is reachable and nothing else")


func test_state_changed_signal() -> void:
	var brain: PuppyBrain = _brain({})
	var changes: Array = []
	brain.state_changed.connect(func(old_state: int, new_state: int) -> void:
		changes.append([old_state, new_state]))
	brain.react("curious")
	brain.react("excited")  # REACT -> REACT: no change
	brain.tick(_t("react_s"), MOVING)
	brain.tick(_t("idle_delay_s"), SETTLED)
	brain.hold()
	brain.react("uneasy")
	brain.tick(_t("react_s"), MOVING)
	brain.release()
	brain.tick(0.01, MOVING)  # FOLLOW -> FOLLOW: no change
	assert_eq(changes, [
		[FOLLOW, REACT], [REACT, FOLLOW], [FOLLOW, IDLE], [IDLE, HELD], [HELD, REACT],
		[REACT, HELD], [HELD, FOLLOW],
	])


func test_state_name() -> void:
	assert_eq(PuppyBrain.state_name(PuppyBrain.State.FOLLOW), "FOLLOW")
	assert_eq(PuppyBrain.state_name(PuppyBrain.State.IDLE), "IDLE")
	assert_eq(PuppyBrain.state_name(PuppyBrain.State.REACT), "REACT")
	assert_eq(PuppyBrain.state_name(PuppyBrain.State.HELD), "HELD")
	assert_eq(PuppyBrain.state_name(99), "UNKNOWN")


func _run_script(brain: PuppyBrain) -> Array:
	var entries: Array = []
	var ctxs: Array[Dictionary] = [SETTLED, SETTLED, SETTLED, MOVING, SETTLED, SETTLED, UNSETTLED]
	for i: int in 120:
		var actions: Array[Dictionary] = brain.tick(0.25, ctxs[posmod(floori(i / 17.0), ctxs.size())])
		for action: Dictionary in actions:
			if action["type"] == "sniff_out":
				brain.sniff_result(action["index"] % 3 != 2)
		if i == 40:
			brain.react("excited")
		entries.append([actions, brain.get_state(), brain.describe_key(), brain.get_emote_kind()])
	return entries


func test_determinism_same_inputs_same_actions() -> void:
	for id: String in ["curious", "cautious", "playful"]:
		var a: Array = _run_script(_brain(_flavor(id)))
		var b: Array = _run_script(_brain(_flavor(id)))
		assert_eq(a, b, id)
		var action_count: int = 0
		for entry: Array in a:
			action_count += entry[0].size()
		assert_true(action_count > 0, "%s emitted actions" % id)


# --- choose_sniff_cell -------------------------------------------------------------------------

func test_choose_sniff_cell_cycles_from_the_index() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var dog := RefCounted.new()
	assert_true(grid.occupy(dog, Vector2i(5, 5)))
	var leader: Vector2i = Vector2i(5, 4)  # up of the dog: always skipped
	var none: Array[Vector2i] = []
	var expected: Array[Vector2i] = _cells([
		Vector2i(5, 6), Vector2i(5, 6), Vector2i(4, 5), Vector2i(6, 5),
		Vector2i(5, 6), Vector2i(5, 6), Vector2i(4, 5), Vector2i(6, 5),
	])
	for index: int in expected.size():
		assert_eq(PuppyBrain.choose_sniff_cell(grid, Vector2i(5, 5), leader, none, dog, index),
				expected[index], "index %d" % index)


func test_choose_sniff_cell_skips_excluded_solid_and_occupied() -> void:
	var dog_cell: Vector2i = Vector2i(5, 5)
	var leader: Vector2i = Vector2i(5, 4)
	var dog := RefCounted.new()
	var other := RefCounted.new()
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS, _cells([Vector2i(4, 5)]))
	assert_true(grid.occupy(dog, dog_cell))
	assert_true(grid.occupy(other, Vector2i(6, 5)))
	var none: Array[Vector2i] = []
	var door: Array[Vector2i] = _cells([Vector2i(5, 6)])
	assert_eq(PuppyBrain.choose_sniff_cell(grid, dog_cell, leader, door, dog, 1),
			NO_CELL, "door, solid, occupied, leader: boxed in")
	assert_eq(PuppyBrain.choose_sniff_cell(grid, dog_cell, leader, none, dog, 2),
			Vector2i(5, 6), "solid left, occupied right: wraps to down")
	assert_eq(PuppyBrain.choose_sniff_cell(grid, dog_cell, leader, door, other, 1),
			Vector2i(6, 5), "a cell held by the actor itself doesn't block it")
	grid.vacate(other)
	assert_eq(PuppyBrain.choose_sniff_cell(grid, dog_cell, leader, door, dog, 1),
			Vector2i(6, 5), "door and solid skipped")


func test_choose_sniff_cell_skips_out_of_bounds() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var none: Array[Vector2i] = []
	var dog_cell: Vector2i = Vector2i(0, 0)
	var leader: Vector2i = Vector2i(1, 0)
	assert_eq(PuppyBrain.choose_sniff_cell(grid, dog_cell, leader, none, null, 0), Vector2i(0, 1))
	assert_eq(PuppyBrain.choose_sniff_cell(grid, dog_cell, leader, none, null, 2), Vector2i(0, 1),
			"left out of bounds, right is the leader, up out of bounds")


func test_choose_sniff_cell_stays_within_two_of_the_leader() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var none: Array[Vector2i] = []
	var dog_cell: Vector2i = Vector2i(5, 5)
	var leader: Vector2i = Vector2i(5, 3)  # two above
	for index: int in 4:
		assert_eq(PuppyBrain.choose_sniff_cell(grid, dog_cell, leader, none, null, index),
				Vector2i(5, 4), "only up is within 2 (index %d)" % index)
	var blocked: WorldGrid = WorldGrid.from_cells(BOUNDS, _cells([Vector2i(5, 4)]))
	assert_eq(PuppyBrain.choose_sniff_cell(blocked, dog_cell, leader, none, null, 0), NO_CELL,
			"everything else is too far")


func test_choose_sniff_cell_boxed_in_is_no_cell() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS, _cells([Vector2i(4, 5), Vector2i(6, 5)]))
	var door: Array[Vector2i] = _cells([Vector2i(5, 6)])
	for index: int in 4:
		assert_eq(PuppyBrain.choose_sniff_cell(grid, Vector2i(5, 5), Vector2i(5, 4), door, null, index),
				NO_CELL, "index %d" % index)

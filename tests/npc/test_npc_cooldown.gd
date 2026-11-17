## npc-m2 T11: the greeting cooldown (design §8, PD-5 option (a)) end to end through the real
## NpcRoutine, with the routine numbers of the shipped Emma written out here (radius 2, notice cap
## 6 s, cooldown 8 s, resume delay 0.5 s; data/npcs/emma.json is not loaded). Emma is held still
## at a dwell waypoint, and the player's position and "interacting" are scripted as functions of
## time. Times are seconds from the FIRST bubble (the tick that emits it), the tick is 0.1 s and
## times are checked with a +-0.2 s tolerance. The tests assert behavior: when bubbles fire, and
## the cooldown / armed flags at checkpoints. No nodes, timers or awaits.
extends "res://tests/test_case.gd"

const NpcRoutine := preload("res://scripts/npc/npc_routine.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

const DT: float = 0.1
const TOL: float = 0.2
const EPS: float = 0.0001
const EMMA: Vector2i = Vector2i(5, 5)
## Manhattan distance 2: inside notice_radius 2.
const NEAR: Vector2i = Vector2i(7, 5)
## Manhattan distance 10: far outside it.
const FAR: Vector2i = Vector2i(15, 5)
const BUBBLE_TEXT: String = "Oh, hello!"
const ROUTINE: Dictionary = {
	"notice_radius": 2,
	"notice_max_s": 6.0,
	"cooldown_s": 8.0,
	"resume_delay_s": 0.5,
}


## True while `t` is in [from, until): the player is away in that window.
static func _in(t: float, from: float, until: float) -> bool:
	return t >= from - EPS and t < until - EPS


## Runs the scripted timeline for `seconds` (from the first tick) and returns
## {"bubbles": [times from the first bubble], "log": [per-tick records], "first": absolute time of
## the first bubble, "falls": [times (from the first bubble) when the cooldown ran out]}.
## player_at(t) -> Vector2i and talking_at(t) -> bool take the time from the first tick; the player
## must be NEAR at t = 0 so the first bubble fires on the first tick.
func _run(seconds: float, player_at: Callable, talking_at: Callable) -> Dictionary:
	var grid := WorldGrid.from_cells(Rect2i(0, 0, 30, 12))
	var waypoints: Array[Dictionary] = [
		{"cell": EMMA, "wait_s": 100000.0, "activity": "stand", "face": "down"}]
	var routine := NpcRoutine.new()
	assert_true(routine.setup(waypoints, ROUTINE, grid, [], 0, BUBBLE_TEXT), "setup succeeds")
	var facing: Vector2i = Vector2i.DOWN
	var bubbles_abs: Array[float] = []
	var log: Array[Dictionary] = []
	var falls_abs: Array[float] = []
	var was_cooling: bool = false
	for i: int in range(int(round(seconds / DT)) + 1):
		var t: float = float(i) * DT
		var ctx := {"cell": EMMA, "moving": false, "facing": facing,
			"player_cell": player_at.call(t), "interacting": talking_at.call(t)}
		for action: Dictionary in routine.tick(DT, ctx):
			if action.has("bubble"):
				assert_eq(action["bubble"], BUBBLE_TEXT, "the bubble text at %.1f s" % t)
				bubbles_abs.append(t)
			elif action.has("face"):
				facing = action["face"]
		var cooling: bool = routine.is_on_cooldown()
		if was_cooling and not cooling:
			falls_abs.append(t)
		was_cooling = cooling
		log.append({"t": t, "cd": cooling, "cd_left": routine.get_cooldown_left(),
			"armed": routine.is_greeting_armed(), "state": routine.get_state()})
	var first: float = bubbles_abs[0] if not bubbles_abs.is_empty() else -1.0
	assert_true(first >= 0.0 and first < TOL, "the first bubble comes on the first tick (at %.2f s)" % first)
	var bubbles: Array[float] = []
	for b: float in bubbles_abs:
		bubbles.append(b - first)
	var falls: Array[float] = []
	for f: float in falls_abs:
		falls.append(f - first)
	return {"bubbles": bubbles, "log": log, "first": first, "falls": falls}


## The record after the tick at `t` seconds (from the first tick).
func _at(result: Dictionary, t: float) -> Dictionary:
	var log: Array = result["log"]
	return log[clampi(int(round(t / DT)), 0, log.size() - 1)]


func _near_time(actual: float, expected: float) -> bool:
	return absf(actual - expected) <= TOL


## Bubble times (from the first bubble) inside [from, until].
func _bubbles_between(result: Dictionary, from: float, until: float) -> Array[float]:
	var found: Array[float] = []
	for b: float in result["bubbles"]:
		if b >= from - EPS and b <= until + EPS:
			found.append(b)
	return found


func _never_talking(_t: float) -> bool:
	return false


## 1. Staying nearby: one bubble, the notice ends at 6, the cooldown at 8 (not 14), no repeat.
func test_staying_nearby() -> void:
	var r := _run(40.0, func(_t: float) -> Vector2i: return NEAR, _never_talking)
	var bubbles: Array = r["bubbles"]
	assert_eq(bubbles.size(), 1, "one bubble in 40 s beside her, got %s" % [bubbles])
	assert_eq(_at(r, 0.0)["state"], NpcRoutine.State.NOTICING_PLAYER, "noticing on the first tick")
	assert_true(_at(r, 0.0)["cd"], "the cooldown starts at the bubble")
	assert_false(_at(r, 0.0)["armed"], "disarmed by the greeting")
	# The notice (cap 6 s) ends at 6, and ending it does not restart the timer.
	assert_eq(_at(r, 5.5)["state"], NpcRoutine.State.NOTICING_PLAYER, "still watching at 5.5")
	assert_true(_at(r, 6.5)["state"] != NpcRoutine.State.NOTICING_PLAYER, "watching ended by 6.5")
	assert_true(_at(r, 6.5)["cd"], "the cooldown still runs after the notice ended (6.5 s)")
	assert_true(_at(r, 7.5)["cd"], "the cooldown still runs at 7.5 s")
	assert_false(_at(r, 8.5)["cd"], "the cooldown is over by 8.5 s")
	var falls: Array = r["falls"]
	assert_eq(falls.size(), 1, "the cooldown runs out once, got %s" % [falls])
	if not falls.is_empty():
		assert_true(_near_time(falls[0], 8.0), "the cooldown ends near 8 s (not 14), got %.2f" % falls[0])
	assert_false(_at(r, 20.0)["armed"], "never armed again while she stays within the radius")
	assert_false(_at(r, 40.0)["armed"], "never armed again, at 40 s")


## 2. Early return (leave at 3, back at 6), then stay, then leave again and return.
func test_early_return_then_stay_then_leave_and_return() -> void:
	var player := func(t: float) -> Vector2i:
		return FAR if (_in(t, 3.0, 6.0) or _in(t, 12.0, 13.0)) else NEAR
	var r := _run(25.0, player, _never_talking)
	var bubbles: Array = r["bubbles"]
	assert_eq(_bubbles_between(r, 5.0, 9.0).size(), 0, "no bubble on the return at 6 or at 8, got %s" % [bubbles])
	assert_true(_at(r, 3.5)["state"] != NpcRoutine.State.NOTICING_PLAYER, "the notice ended when she left")
	assert_true(_at(r, 3.5)["cd"], "the cooldown still runs while she is away (3.5 s)")
	assert_true(_at(r, 7.5)["cd"], "still cooling down at 7.5 s")
	assert_false(_at(r, 7.5)["armed"], "not armed at 7.5 s")
	assert_false(_at(r, 8.5)["cd"], "the cooldown is over by 8.5 s")
	assert_false(_at(r, 8.5)["armed"], "not armed at 8.5 s: she is beside her")
	assert_false(_at(r, 11.5)["armed"], "still not armed at 11.5 s")
	# The cooldown ended at ~8 (the first fall): not 11, which is when a restart at 3 would end.
	var falls: Array = r["falls"]
	assert_true(not falls.is_empty() and _near_time(falls[0], 8.0),
		"the cooldown ends near 8 s (not 11), got %s" % [falls])
	# Away at 12.x: armed again; back at 13: exactly one bubble.
	assert_true(_at(r, 12.5)["armed"], "armed once she is away with no cooldown (12.5 s)")
	assert_eq(_bubbles_between(r, 9.0, 25.0).size(), 1, "exactly one bubble after 9 s, got %s" % [bubbles])
	assert_eq(bubbles.size(), 2, "two bubbles in all, got %s" % [bubbles])
	if bubbles.size() == 2:
		assert_true(_near_time(bubbles[1], 13.0), "the second bubble is on the return at 13 s, got %.2f" % bubbles[1])


## 3. Late return (leave at 3, back at 12): armed from 8, the bubble fires on re-entering.
func test_late_return() -> void:
	var player := func(t: float) -> Vector2i: return FAR if _in(t, 3.0, 12.0) else NEAR
	var r := _run(30.0, player, _never_talking)
	var bubbles: Array = r["bubbles"]
	assert_true(_at(r, 7.5)["cd"], "cooling down at 7.5 s")
	assert_false(_at(r, 7.5)["armed"], "not armed at 7.5 s")
	assert_false(_at(r, 8.5)["cd"], "the cooldown is over at 8.5 s")
	assert_true(_at(r, 8.5)["armed"], "armed from 8 while the player is away (8.5 s)")
	assert_true(_at(r, 11.5)["armed"], "still armed while away (11.5 s)")
	var falls: Array = r["falls"]
	assert_true(not falls.is_empty() and _near_time(falls[0], 8.0),
		"the cooldown ends near 8 s, got %s" % [falls])
	assert_eq(bubbles.size(), 2, "two bubbles: the first and one on the return, got %s" % [bubbles])
	if bubbles.size() == 2:
		assert_true(_near_time(bubbles[1], 12.0), "the bubble fires on re-entering at 12 s, got %.2f" % bubbles[1])
	assert_eq(_bubbles_between(r, 9.0, 11.9).size(), 0, "no bubble while she is away")
	assert_false(_at(r, 13.0)["armed"], "disarmed again after the greeting")


## 4. Talking (bubble at 0, talk 1 to 4): a FRESH full cooldown from 4, ending at 12.
func test_talking_restarts_the_cooldown() -> void:
	var talk := func(t: float) -> bool: return _in(t, 1.0, 4.0)
	# (a) Standing beside her the whole time.
	var stay := _run(40.0, func(_t: float) -> Vector2i: return NEAR, talk)
	assert_false(_at(stay, 3.5)["armed"], "disarmed while talking")
	assert_true(_at(stay, 4.5)["cd"], "cooling down just after the talk")
	assert_true(_near_time(_at(stay, 4.5)["cd_left"], 7.5),
		"a fresh full 8 s from the talk's end: %.2f s left at 4.5 s" % _at(stay, 4.5)["cd_left"])
	assert_true(_at(stay, 11.5)["cd"], "still cooling down at 11.5 s (the first timer would be over at 8)")
	assert_false(_at(stay, 12.5)["cd"], "over by 12.5 s")
	var stay_falls: Array = stay["falls"]
	assert_eq(stay_falls.size(), 1, "the cooldown runs out once, got %s" % [stay_falls])
	if not stay_falls.is_empty():
		assert_true(_near_time(stay_falls[0], 12.0), "the cooldown ends near 12 s, got %.2f" % stay_falls[0])
	var stay_bubbles: Array = stay["bubbles"]
	assert_eq(stay_bubbles.size(), 1, "standing there gives no second bubble, got %s" % [stay_bubbles])
	assert_false(_at(stay, 30.0)["armed"], "never armed while she stays within the radius")
	# (b) Leave at 5, back at 10 (before 12): nothing, even after the cooldown ends.
	var early := _run(30.0, func(t: float) -> Vector2i: return FAR if _in(t, 5.0, 10.0) else NEAR, talk)
	var early_bubbles: Array = early["bubbles"]
	assert_eq(early_bubbles.size(), 1, "back at 10 (cooldown to 12): no bubble, got %s" % [early_bubbles])
	assert_true(_at(early, 9.5)["cd"], "still cooling down at 9.5 s while away")
	assert_false(_at(early, 9.5)["armed"], "not armed at 9.5 s")
	# (c) Leave at 5, back at 13 (after 12): armed from 12, one bubble on the return.
	var late := _run(30.0, func(t: float) -> Vector2i: return FAR if _in(t, 5.0, 13.0) else NEAR, talk)
	var late_bubbles: Array = late["bubbles"]
	assert_false(_at(late, 11.5)["armed"], "not armed at 11.5 s")
	assert_true(_at(late, 12.5)["armed"], "armed from 12 while away (12.5 s)")
	assert_eq(late_bubbles.size(), 2, "one bubble on the return, got %s" % [late_bubbles])
	if late_bubbles.size() == 2:
		assert_true(_near_time(late_bubbles[1], 13.0), "the bubble comes at 13 s, got %.2f" % late_bubbles[1])


## 5. Earliest repeat: leave at 0.2, return at 8.1 gives a bubble ~8 s after the first, not at 7.5.
func test_earliest_repeat() -> void:
	var back_at_8_1 := _run(20.0, func(t: float) -> Vector2i: return FAR if _in(t, 0.2, 8.1) else NEAR,
		_never_talking)
	var b: Array = back_at_8_1["bubbles"]
	assert_eq(b.size(), 2, "a second bubble when she returns at 8.1 s, got %s" % [b])
	if b.size() == 2:
		assert_true(b[1] >= 8.0 - EPS and b[1] <= 8.4 + EPS,
			"the second bubble comes 8.0 to 8.4 s after the first, got %.2f" % b[1])
	assert_true(_near_time(back_at_8_1["falls"][0] if not back_at_8_1["falls"].is_empty() else -1.0, 8.0),
		"the cooldown ends near 8 s, got %s" % [back_at_8_1["falls"]])
	var back_at_7_5 := _run(20.0, func(t: float) -> Vector2i: return FAR if _in(t, 0.2, 7.5) else NEAR,
		_never_talking)
	var b2: Array = back_at_7_5["bubbles"]
	assert_eq(b2.size(), 1, "no second bubble when she returns at 7.5 s, got %s" % [b2])
	assert_true(_at(back_at_7_5, 7.5)["cd"], "still cooling down when she returns at 7.5 s")


# --- QA fix F1: re-arm while NOTICING (one large tick, notice_max_s > cooldown_s) ---

## Drives a fresh routine (Emma held still at a dwell waypoint) through `steps`, each
## [dt: float, player_cell: Vector2i, repeat: int] (the same tick `repeat` times), and returns the
## number of bubbles. `numbers` are the routine numbers. No interaction.
func _count_bubbles(numbers: Dictionary, steps: Array) -> int:
	var grid := WorldGrid.from_cells(Rect2i(0, 0, 30, 12))
	var waypoints: Array[Dictionary] = [
		{"cell": EMMA, "wait_s": 100000.0, "activity": "stand", "face": "down"}]
	var routine := NpcRoutine.new()
	assert_true(routine.setup(waypoints, numbers, grid, [], 0, BUBBLE_TEXT), "setup succeeds")
	var facing: Vector2i = Vector2i.DOWN
	var bubbles: int = 0
	for step: Array in steps:
		for _i: int in range(step[2]):
			var ctx := {"cell": EMMA, "moving": false, "facing": facing,
				"player_cell": step[1], "interacting": false}
			for action: Dictionary in routine.tick(step[0], ctx):
				if action.has("bubble"):
					bubbles += 1
				elif action.has("face"):
					facing = action["face"]
	return bubbles


## One huge tick (>= cooldown_s) while NOTICING with the player away: the cooldown runs out, the
## notice ends in the same tick, and the player's return on the next tick gets ONE new greeting.
func test_large_tick_while_noticing_and_away_rearms_for_the_return() -> void:
	var one_bubble: int = _count_bubbles(ROUTINE, [[DT, NEAR, 1]])
	assert_eq(one_bubble, 1, "the first tick greets")
	var total: int = _count_bubbles(ROUTINE, [
		[DT, NEAR, 1],     # the greeting; NOTICING begins, the cooldown (8 s) starts
		[9.0, FAR, 1],     # one huge tick: cooldown over, player away, the notice ends
		[DT, NEAR, 40],    # she returns: stays near for 4 s
	])
	assert_eq(total, 2, "exactly one more bubble for the new approach, got %d in total" % total)


## The same huge tick with the player staying near: no repeat greeting, ever.
func test_large_tick_while_noticing_and_near_gives_no_second_bubble() -> void:
	var total: int = _count_bubbles(ROUTINE, [
		[DT, NEAR, 1],
		[9.0, NEAR, 1],    # cooldown over, but the player never left
		[DT, NEAR, 100],   # and keeps standing there for 10 s
	])
	assert_eq(total, 1, "no second bubble while she stays, got %d" % total)


## notice_max_s (12) greater than cooldown_s (4): the cooldown runs out while NOTICING with the
## player near the whole time. No repeat bubble. Leaving and coming back gives exactly one.
func test_cooldown_running_out_during_a_long_notice_gives_no_repeat() -> void:
	var numbers := {"notice_radius": 2, "notice_max_s": 12.0, "cooldown_s": 4.0,
		"resume_delay_s": 0.5}
	var staying: int = _count_bubbles(numbers, [[DT, NEAR, 200]])
	assert_eq(staying, 1, "staying near for 20 s gives one bubble, got %d" % staying)
	var back: int = _count_bubbles(numbers, [
		[DT, NEAR, 200],   # 20 s: the cooldown ran out at 4 s, the notice ended at 12 s
		[DT, FAR, 10],     # leaves for 1 s
		[DT, NEAR, 100],   # returns and stays 10 s
	])
	assert_eq(back, 2, "leaving and returning gives exactly one more, got %d" % back)

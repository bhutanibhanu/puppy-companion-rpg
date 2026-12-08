## npc-m5 T1 (D-191): the routine's greeting authorizer. The routine asks a `greeting_authorizer` Callable at the one instant it would
## enter NOTICING; GRANT greets as before, HOLD consumes nothing, FORFEIT spends the approach with no cooldown, an invalid or foreign
## answer is a HOLD (never a silent grant), and no key at all is today's behavior. Also wants_greeting, end_notice and
## revoke_greeting. The routine is held still at a dwell waypoint (the numbers of the shipped Emma: radius 2, notice cap 6 s, cooldown 8 s);
## time and the player are scripted. No nodes, timers or awaits.
extends "res://tests/test_case.gd"

const NpcRoutine := preload("res://scripts/npc/npc_routine.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

const DT: float = 0.1
const SPOT: Vector2i = Vector2i(5, 5)
const NEAR: Vector2i = Vector2i(7, 5)  # Manhattan 2
const FAR: Vector2i = Vector2i(15, 5)
const BUBBLE: String = "Oh, hello!"
const ROUTINE: Dictionary = {"notice_radius": 2, "notice_max_s": 6.0, "cooldown_s": 8.0, "resume_delay_s": 0.5}
const GRANT: int = NpcRoutine.Greet.GRANT
const HOLD: int = NpcRoutine.Greet.HOLD
const FORFEIT: int = NpcRoutine.Greet.FORFEIT


## A scripted authorizer: answers `answer` and counts its calls.
class Auth:
	var answer: Variant = 0
	var calls: int = 0

	func ask() -> Variant:
		calls += 1
		return answer


func _routine(wait_s: float = 100000.0, bubble: String = BUBBLE) -> NpcRoutine:
	var grid := WorldGrid.from_cells(Rect2i(0, 0, 30, 12))
	var waypoints: Array[Dictionary] = [{"cell": SPOT, "wait_s": wait_s, "activity": "stand", "face": "down"}]
	var r := NpcRoutine.new()
	assert_true(r.setup(waypoints, ROUTINE, grid, [], 0, bubble), "setup succeeds")
	return r


## One tick at SPOT with the player at `player`; `auth` (null = no key). Returns the actions.
func _tick(r: NpcRoutine, player: Vector2i, auth: Auth = null, extra: Dictionary = {}) -> Array[Dictionary]:
	var ctx: Dictionary = {"cell": SPOT, "moving": false, "facing": Vector2i.DOWN, "player_cell": player,
			"interacting": false}
	if auth != null:
		ctx[NpcRoutine.KEY_AUTHORIZER] = Callable(auth, "ask")
	ctx.merge(extra, true)
	return r.tick(DT, ctx)


func _bubbles(actions: Array[Dictionary]) -> int:
	var n: int = 0
	for a: Dictionary in actions:
		if a.has("bubble"):
			n += 1
	return n


# --- No key: today's behavior ---------------------------------------------------------------------------------------

func test_no_authorizer_key_greets_on_the_first_tick_as_before() -> void:
	var r := _routine()
	var actions := _tick(r, NEAR)
	assert_eq(_bubbles(actions), 1, "one bubble")
	assert_eq(r.get_state(), NpcRoutine.State.NOTICING_PLAYER, "noticing")
	assert_true(r.is_on_cooldown(), "the cooldown started at the bubble")
	assert_false(r.is_greeting_armed(), "disarmed")


# --- GRANT, HOLD, FORFEIT -------------------------------------------------------------------------------------------

func test_grant_greets_exactly_like_no_key() -> void:
	var r := _routine()
	var auth := Auth.new()
	auth.answer = GRANT
	var actions := _tick(r, NEAR, auth)
	assert_eq(_bubbles(actions), 1, "one bubble")
	assert_eq(auth.calls, 1, "asked once")
	assert_eq(r.get_state(), NpcRoutine.State.NOTICING_PLAYER, "noticing")
	assert_true(r.is_on_cooldown(), "cooldown started on the grant")


func test_hold_consumes_nothing_and_a_later_grant_greets_once() -> void:
	var r := _routine()
	var auth := Auth.new()
	auth.answer = HOLD
	for i: int in 50:
		var actions := _tick(r, NEAR, auth)
		assert_eq(_bubbles(actions), 0, "no bubble while held (tick %d)" % i)
	assert_eq(auth.calls, 50, "asked on every tick while near, armed and off cooldown")
	assert_false(r.is_on_cooldown(), "a held greeting starts no cooldown")
	assert_true(r.is_greeting_armed(), "still armed")
	assert_false(r.get_state() == NpcRoutine.State.NOTICING_PLAYER, "not noticing")
	auth.answer = GRANT
	assert_eq(_bubbles(_tick(r, NEAR, auth)), 1, "the next tick greets once")
	assert_eq(r.get_state(), NpcRoutine.State.NOTICING_PLAYER, "noticing now")
	assert_true(r.is_on_cooldown(), "the cooldown starts on the grant")
	assert_eq(_bubbles(_tick(r, NEAR, auth)), 0, "and not again")


func test_forfeit_spends_the_approach_without_a_cooldown_until_the_player_leaves() -> void:
	var r := _routine()
	var auth := Auth.new()
	auth.answer = FORFEIT
	assert_eq(_bubbles(_tick(r, NEAR, auth)), 0, "no bubble")
	assert_false(r.is_greeting_armed(), "the approach is spent")
	assert_false(r.is_on_cooldown(), "no cooldown")
	assert_eq(auth.calls, 1, "asked once")
	auth.answer = GRANT
	for i: int in 300:
		assert_eq(_bubbles(_tick(r, NEAR, auth)), 0, "never greets while the player stays (tick %d)" % i)
	assert_eq(auth.calls, 1, "not asked again while unarmed")
	_tick(r, FAR, auth)  # the player leaves: re-arms (cooldown is 0)
	assert_true(r.is_greeting_armed(), "re-armed once the player is away")
	assert_eq(_bubbles(_tick(r, NEAR, auth)), 1, "a fresh approach greets")


func test_a_held_npc_keeps_walking() -> void:
	var grid := WorldGrid.from_cells(Rect2i(0, 0, 30, 12))
	var waypoints: Array[Dictionary] = [
		{"cell": Vector2i(2, 5)}, {"cell": Vector2i(6, 5), "wait_s": 100000.0, "activity": "stand"}]
	var r := NpcRoutine.new()
	assert_true(r.setup(waypoints, ROUTINE, grid, [], 0, BUBBLE), "setup")
	var auth := Auth.new()
	auth.answer = HOLD
	var cell := Vector2i(2, 5)
	var steps: int = 0
	for i: int in 40:
		var ctx := {"cell": cell, "moving": false, "facing": Vector2i.RIGHT, "player_cell": Vector2i(5, 6),
				NpcRoutine.KEY_AUTHORIZER: Callable(auth, "ask"), "interacting": false}
		for a: Dictionary in r.tick(DT, ctx):
			assert_false(a.has("bubble"), "no bubble while held")
			if a.has("step"):
				cell += a["step"]
				steps += 1
				r.step_result(true)
	assert_eq(cell, Vector2i(6, 5), "she walked to her stop while every greeting was held")
	assert_true(steps >= 4, "by real steps")
	assert_false(r.is_on_cooldown(), "no cooldown")


# --- When it is (not) asked ----------------------------------------------------------------------------------------

func test_the_authorizer_is_asked_only_where_a_greeting_would_start() -> void:
	var auth := Auth.new()
	auth.answer = HOLD
	# Far: never asked.
	var r := _routine()
	_tick(r, FAR, auth)
	assert_eq(auth.calls, 0, "not asked when the player is far")
	# Moving: not asked.
	_tick(r, NEAR, auth, {"moving": true})
	assert_eq(auth.calls, 0, "not asked while mid-step")
	# Interacting: not asked.
	_tick(r, NEAR, auth, {"interacting": true})
	assert_eq(auth.calls, 0, "not asked while interacting")
	assert_eq(r.get_state(), NpcRoutine.State.INTERACTING, "interacting wins")
	# Unarmed (after a forfeit) and on cooldown (after a grant): not asked.
	var r2 := _routine()
	auth.answer = FORFEIT
	_tick(r2, NEAR, auth)
	assert_eq(auth.calls, 1, "asked once")
	_tick(r2, NEAR, auth)
	assert_eq(auth.calls, 1, "not asked while unarmed")
	var r3 := _routine()
	auth.answer = GRANT
	_tick(r3, NEAR, auth)
	assert_eq(auth.calls, 2, "asked for the grant")
	_tick(r3, NEAR, auth)
	assert_eq(auth.calls, 2, "not asked while noticing / on cooldown")


func test_an_invalid_or_foreign_answer_is_a_hold_never_a_grant() -> void:
	var r := _routine()
	# A key with no valid callable.
	var ctx := {"cell": SPOT, "moving": false, "facing": Vector2i.DOWN, "player_cell": NEAR, "interacting": false,
			NpcRoutine.KEY_AUTHORIZER: Callable()}
	assert_eq(_bubbles(r.tick(DT, ctx)), 0, "an empty Callable does not greet")
	assert_true(r.is_greeting_armed() and not r.is_on_cooldown(), "and consumed nothing")
	# A key that is not a Callable.
	ctx[NpcRoutine.KEY_AUTHORIZER] = "yes"
	assert_eq(_bubbles(r.tick(DT, ctx)), 0, "a non-Callable does not greet")
	# A callable returning something that is not a Greet value, or a non-int.
	var auth := Auth.new()
	for bad: Variant in [7, -1, "grant", null, 1.0, true]:
		auth.answer = bad
		assert_eq(_bubbles(_tick(r, NEAR, auth)), 0, "answer %s does not greet" % [bad])
	assert_true(r.is_greeting_armed() and not r.is_on_cooldown(), "nothing was consumed by any of them")
	# A callable whose object was freed is invalid.
	var node := Node.new()
	ctx[NpcRoutine.KEY_AUTHORIZER] = Callable(node, "get_name")
	node.free()
	assert_eq(_bubbles(r.tick(DT, ctx)), 0, "a freed target does not greet")
	assert_true(r.is_greeting_armed() and not r.is_on_cooldown(), "consumed nothing")


# --- wants_greeting -------------------------------------------------------------------------------------------------

func test_wants_greeting_is_true_exactly_when_the_routine_would_ask() -> void:
	var r := _routine()
	assert_false(r.wants_greeting(SPOT, FAR), "far")
	assert_false(r.wants_greeting(SPOT, WorldGrid.NO_CELL), "no player")
	assert_true(r.wants_greeting(SPOT, NEAR), "near, armed, off cooldown")
	var auth := Auth.new()
	auth.answer = HOLD
	_tick(r, NEAR, auth)
	assert_true(r.wants_greeting(SPOT, NEAR), "still after a hold")
	auth.answer = FORFEIT
	_tick(r, NEAR, auth)
	assert_false(r.wants_greeting(SPOT, NEAR), "not after a forfeit (unarmed)")
	var r2 := _routine()
	_tick(r2, NEAR)  # a grant: noticing, on cooldown
	assert_false(r2.wants_greeting(SPOT, NEAR), "not while noticing or on cooldown")
	assert_false(NpcRoutine.new().wants_greeting(SPOT, NEAR), "never set up")


func test_wants_greeting_matches_what_the_routine_does_across_states() -> void:
	# For a sweep of players and scripted states, a tick asks the authorizer exactly when wants_greeting said so.
	for player: Vector2i in [FAR, NEAR, Vector2i(5, 7), Vector2i(8, 5), Vector2i(6, 6)]:
		for armed_first: bool in [true, false]:
			var r := _routine()
			if not armed_first:
				var forfeit := Auth.new()
				forfeit.answer = FORFEIT
				_tick(r, NEAR, forfeit)
			var predicted: bool = r.wants_greeting(SPOT, player)
			var auth := Auth.new()
			auth.answer = HOLD
			_tick(r, player, auth)
			assert_eq(auth.calls == 1, predicted, "player %s armed %s: asked iff predicted" % [player, armed_first])


# --- end_notice and revoke_greeting --------------------------------------------------------------------------------

func test_end_notice_leaves_noticing_and_keeps_the_cooldown_running() -> void:
	var r := _routine()
	_tick(r, NEAR)
	assert_eq(r.get_state(), NpcRoutine.State.NOTICING_PLAYER, "noticing")
	var left: float = r.get_cooldown_left()
	r.end_notice()
	assert_eq(r.get_state(), NpcRoutine.State.RETURNING_TO_ROUTINE, "returning")
	assert_eq(r.get_cooldown_left(), left, "the cooldown is neither restarted nor cleared")
	assert_false(r.is_greeting_armed(), "still disarmed")


func test_end_notice_does_nothing_in_other_states() -> void:
	var r := _routine()
	r.end_notice()
	assert_eq(r.get_state(), NpcRoutine.State.IDLE, "a fresh routine is unchanged")
	_tick(r, NEAR, null, {"interacting": true})
	assert_eq(r.get_state(), NpcRoutine.State.INTERACTING, "interacting")
	r.end_notice()
	assert_eq(r.get_state(), NpcRoutine.State.INTERACTING, "the speaker's own talk is never ended")


func test_revoke_greeting_undoes_exactly_this_ticks_grant() -> void:
	var r := _routine()
	var auth := Auth.new()
	auth.answer = GRANT
	_tick(r, NEAR, auth)
	assert_eq(r.get_state(), NpcRoutine.State.NOTICING_PLAYER, "granted")
	assert_true(r.revoke_greeting(), "revoked")
	assert_false(r.is_on_cooldown(), "the cooldown is gone")
	assert_true(r.is_greeting_armed(), "armed again")
	assert_false(r.get_state() == NpcRoutine.State.NOTICING_PLAYER, "back to the routine state")
	assert_false(r.revoke_greeting(), "a second revoke does nothing")
	assert_eq(_bubbles(_tick(r, NEAR, auth)), 1, "it asks again on the next tick and can greet then")


func test_revoke_restores_a_running_cooldown_it_found() -> void:
	# A grant can never happen on cooldown, but revoke must restore exactly what it saved.
	var r := _routine()
	var auth := Auth.new()
	auth.answer = GRANT
	_tick(r, NEAR, auth)
	assert_true(r.revoke_greeting(), "revoked")
	assert_eq(r.get_cooldown_left(), 0.0, "restored to the cooldown it had (none)")


func test_revoke_is_only_valid_between_that_tick_and_the_next() -> void:
	var r := _routine()
	_tick(r, NEAR)
	_tick(r, NEAR)  # a later tick
	assert_false(r.revoke_greeting(), "too late")
	assert_eq(r.get_state(), NpcRoutine.State.NOTICING_PLAYER, "unchanged")
	assert_false(_routine().revoke_greeting(), "nothing to revoke on a fresh routine")

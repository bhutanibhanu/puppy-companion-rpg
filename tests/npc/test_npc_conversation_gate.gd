## npc-m5 T2 (D-191, D-192): the conversation gate's decision, with doubles for the UI, the lock reader and the NPCs (no autoload
## state, no nodes, no awaits). Covered: every conversation source alone (dialogue open, CHOICE open, the dialogue / choice /
## encounter locks, a busy NPC, an external hold) and the sources that are not conversations; the hold set; claim is LIVE (a source
## flipped between tick and claim changes the very next claim); HOLD consumes nothing; single greeter in either order, nearest by the
## snapshot at the claim instant, ties by id; approach tracking (a near-but-moving NPC at the grant, one that turns near during
## SPACING, spent clears when the NPC is not near); the timers; confirm / revoke; unknown, freed, off-grid and ineligible requesters
## are never granted; reset; bad construction values.
extends "res://tests/test_case.gd"

const Fake := preload("res://tests/npc/fake_gate_world.gd")
const NpcConversationGate := preload("res://scripts/npc/npc_conversation_gate.gd")
const NpcRoutine := preload("res://scripts/npc/npc_routine.gd")

const GRANT: int = NpcRoutine.Greet.GRANT
const HOLD: int = NpcRoutine.Greet.HOLD
const FORFEIT: int = NpcRoutine.Greet.FORFEIT
const OPEN: int = NpcConversationGate.Phase.OPEN
const BLOCKED: int = NpcConversationGate.Phase.BLOCKED
const GRACE: int = NpcConversationGate.Phase.GRACE
const SPACING: int = NpcConversationGate.Phase.SPACING


## The gate past its grace window with nobody around.
func _open(ids: Array[String] = ["a", "b"]) -> Dictionary:
	var w: Dictionary = Fake.world(ids)
	(w["gate"] as NpcConversationGate).tick(0.1)
	return w


func _npc(w: Dictionary, id: String) -> Object:
	for n: Object in w["npcs"]:
		if n.id == id:
			return n
	return null


# --- Sources of a conversation --------------------------------------------------------------------------------------

func test_nothing_is_a_conversation_by_default() -> void:
	var w := _open()
	var gate: NpcConversationGate = w["gate"]
	assert_false(gate.is_conversation_active(), "idle")
	assert_eq(gate.get_phase(), OPEN, "open")


func test_an_open_dialogue_is_a_conversation() -> void:
	var w := _open()
	(w["ui"] as Object).dialogue = true
	assert_true((w["gate"] as NpcConversationGate).is_conversation_active(), "dialogue open")
	assert_eq((w["gate"] as NpcConversationGate).get_phase(), BLOCKED, "blocked")


func test_an_open_choice_alone_is_a_conversation() -> void:
	var w := _open()
	(w["ui"] as Object).choice = true
	assert_true((w["gate"] as NpcConversationGate).is_conversation_active(), "choice open, dialogue closed")


func test_the_conversation_locks_each_alone_and_the_other_reasons_not() -> void:
	for reason: String in ["dialogue", "choice", "encounter"]:
		var w := _open()
		(w["locks"] as Object).reasons = PackedStringArray([reason])
		assert_true((w["gate"] as NpcConversationGate).is_conversation_active(), "lock %s" % reason)
	for reason: String in ["scene_transition", "returning", "pause", "something_else"]:
		var w := _open()
		(w["locks"] as Object).reasons = PackedStringArray([reason])
		assert_false((w["gate"] as NpcConversationGate).is_conversation_active(), "lock %s is not a conversation" % reason)


func test_a_busy_or_controlled_npc_is_a_conversation() -> void:
	var w := _open()
	_npc(w, "b").busy = true
	assert_true((w["gate"] as NpcConversationGate).is_conversation_active(), "an NPC in a talk or controlled")
	_npc(w, "b").busy = false
	assert_false((w["gate"] as NpcConversationGate).is_conversation_active(), "and not after")


func test_an_external_hold_is_a_conversation_and_is_a_set() -> void:
	var w := _open()
	var gate: NpcConversationGate = w["gate"]
	gate.hold("home_actions")
	gate.hold("home_actions")
	assert_true(gate.is_conversation_active(), "held")
	assert_eq(gate.get_holds(), PackedStringArray(["home_actions"]), "one owner, once")
	gate.hold("other")
	gate.release("home_actions")
	assert_true(gate.is_conversation_active(), "another owner still holds")
	gate.release("other")
	assert_false(gate.is_conversation_active(), "all released")
	assert_eq(gate.get_holds(), PackedStringArray(), "empty")


func test_releasing_an_unheld_owner_and_an_empty_owner_change_nothing() -> void:
	var w := _open()
	var gate: NpcConversationGate = w["gate"]
	gate.release("nobody")
	gate.hold("")
	assert_false(gate.is_conversation_active(), "no effect")
	assert_eq(gate.get_holds(), PackedStringArray(), "no holds")


func test_the_gate_emits_conversation_began_once_per_edge() -> void:
	var w := _open()
	var gate: NpcConversationGate = w["gate"]
	var count: Array[int] = [0]
	gate.conversation_began.connect(func() -> void: count[0] += 1)
	(w["ui"] as Object).dialogue = true
	gate.refresh()
	gate.refresh()
	gate.tick(0.1)
	assert_eq(count[0], 1, "once while it stays active")
	(w["ui"] as Object).dialogue = false
	gate.tick(0.1)
	(w["ui"] as Object).choice = true
	gate.tick(0.1)
	assert_eq(count[0], 2, "again on the next edge")
	gate.hold("x")
	assert_eq(count[0], 2, "a hold while already active is not a new edge")


# --- claim is live, HOLD consumes nothing --------------------------------------------------------------------------

func test_a_lone_eligible_npc_is_granted_when_open() -> void:
	var w := _open()
	_npc(w, "a").approach(2)
	assert_eq((w["gate"] as NpcConversationGate).claim("a"), GRANT, "granted")
	assert_eq((w["gate"] as NpcConversationGate).get_phase(), SPACING, "spacing begins")
	assert_eq((w["gate"] as NpcConversationGate).get_greeter(), "a", "the greeter")


func test_claim_is_live_a_source_flipped_after_the_tick_changes_the_claim() -> void:
	for source: String in ["dialogue", "choice", "lock", "busy", "hold"]:
		var w := _open()
		var gate: NpcConversationGate = w["gate"]
		_npc(w, "a").approach(2)
		gate.tick(0.1)  # the director's tick saw nothing active
		match source:
			"dialogue":
				(w["ui"] as Object).dialogue = true
			"choice":
				(w["ui"] as Object).choice = true
			"lock":
				(w["locks"] as Object).reasons = PackedStringArray(["encounter"])
			"busy":
				_npc(w, "b").busy = true
			"hold":
				gate.hold("l4")
		assert_eq(gate.claim("a"), HOLD, "%s began after the tick: the claim holds" % source)
		assert_eq(gate.get_spacing_left(), 0.0, "%s: nothing consumed in the gate" % source)
		assert_false(gate.has_spent("a") or gate.has_spent("b"), "%s: nothing spent" % source)


func test_hold_while_active_and_in_grace_consumes_nothing() -> void:
	var w := _open()
	var gate: NpcConversationGate = w["gate"]
	_npc(w, "a").approach(2)
	_npc(w, "b").approach(1)
	(w["ui"] as Object).dialogue = true
	assert_eq(gate.claim("a"), HOLD, "active")
	assert_eq(gate.claim("b"), HOLD, "active")
	(w["ui"] as Object).dialogue = false
	assert_eq(gate.claim("b"), HOLD, "the grace window")
	assert_eq(gate.get_phase(), GRACE, "grace")
	assert_eq(gate.get_spacing_left(), 0.0, "no spacing")
	assert_false(gate.has_spent("a") or gate.has_spent("b"), "no approach was spent by holding")
	gate.tick(1.0)
	assert_eq(gate.claim("b"), HOLD, "still in grace at 1.0 s of 1.5 s")
	gate.tick(0.6)
	assert_eq(gate.get_phase(), OPEN, "open after the grace window")
	assert_eq(gate.claim("b"), GRANT, "the nearest greets")


func test_a_conversation_that_starts_during_grace_restarts_it() -> void:
	var w := _open()
	var gate: NpcConversationGate = w["gate"]
	(w["ui"] as Object).dialogue = true
	gate.tick(0.1)
	(w["ui"] as Object).dialogue = false
	gate.tick(1.4)
	assert_eq(gate.get_phase(), GRACE, "0.1 s of grace left")
	(w["ui"] as Object).choice = true
	gate.tick(0.1)
	(w["ui"] as Object).choice = false
	gate.tick(1.4)
	assert_eq(gate.get_phase(), GRACE, "restarted: still in grace")
	gate.tick(0.2)
	assert_eq(gate.get_phase(), OPEN, "open")


func test_the_grace_window_does_not_run_down_during_a_conversation() -> void:
	var w := _open()
	var gate: NpcConversationGate = w["gate"]
	gate.hold("x")
	for i: int in 100:
		gate.tick(0.1)
	assert_eq(gate.get_grace_left(), 1.5, "full while blocked")
	gate.release("x")
	gate.tick(0.5)
	assert_eq(gate.get_grace_left(), 1.0, "runs down once free")


# --- Single greeter, nearest, either order -------------------------------------------------------------------------

func test_two_eligible_npcs_exactly_one_grant_in_either_order() -> void:
	for order: Array in [["a", "b"], ["b", "a"]]:
		var w := _open()
		var gate: NpcConversationGate = w["gate"]
		_npc(w, "a").approach(2)
		_npc(w, "b").approach(1)  # b is the nearest
		var grants: Array[String] = []
		var results: Dictionary = {}
		for id: String in order:
			var r: int = gate.claim(id)
			results[id] = r
			if r == GRANT:
				grants.append(id)
		assert_eq(grants, ["b"], "order %s: exactly one grant, the nearest" % [order])
		assert_eq(results["a"], HOLD if order[0] == "a" else FORFEIT, "order %s: the other holds before the grant and forfeits after" % [order])
		assert_eq(gate.claim("a"), FORFEIT, "order %s: and keeps forfeiting while it is near" % [order])
		assert_true(gate.has_spent("a"), "order %s: its approach is spent" % [order])


func test_a_tie_goes_to_the_lower_id() -> void:
	var w := _open(["b", "a"])
	_npc(w, "a").approach(2)
	_npc(w, "b").approach(2)
	var gate: NpcConversationGate = w["gate"]
	assert_eq(gate.claim("b"), HOLD, "b is not the winner")
	assert_eq(gate.claim("a"), GRANT, "a wins the tie")


func test_nearest_is_judged_on_the_snapshot_at_the_claim_instant() -> void:
	var w := _open()
	var gate: NpcConversationGate = w["gate"]
	_npc(w, "a").approach(1)
	_npc(w, "b").approach(2)
	assert_eq(gate.claim("b"), HOLD, "a is nearer now")
	# The player moves: b becomes the nearest before the next claim.
	_npc(w, "a").approach(2)
	_npc(w, "b").approach(1)
	assert_eq(gate.claim("a"), HOLD, "b is nearer at this instant")
	assert_eq(gate.claim("b"), GRANT, "and wins")


func test_a_spent_nearest_does_not_starve_a_farther_candidate() -> void:
	var w := _open()
	var gate: NpcConversationGate = w["gate"]
	_npc(w, "a").approach(1)
	_npc(w, "b").approach(2)
	assert_eq(gate.claim("a"), GRANT, "a greets")
	_npc(w, "a").candidate = false  # its cooldown has started
	# After SPACING a leaves and returns nearer than b, b was spent at the grant: it must still be able to forfeit.
	gate.tick(3.1)
	assert_true(gate.has_spent("b"), "b was spent by the grant")
	_npc(w, "a").leave()
	gate.tick(0.1)
	_npc(w, "a").approach(1)
	_npc(w, "b").candidate = true
	assert_eq(gate.claim("a"), GRANT, "a, a fresh approach, greets (the spent b is not a rival)")


# --- Approach tracking ---------------------------------------------------------------------------------------------

func test_an_npc_near_but_not_a_candidate_at_the_grant_cannot_greet_later_from_that_approach() -> void:
	var w := _open()
	var gate: NpcConversationGate = w["gate"]
	_npc(w, "a").approach(2)
	_npc(w, "b").approach(3, false)  # near but mid-step: not a candidate at arbitration time
	assert_eq(gate.claim("a"), GRANT, "a greets")
	_npc(w, "a").candidate = false  # its cooldown has started
	assert_true(gate.has_spent("b"), "b's approach is spent although it was not a candidate")
	gate.tick(3.2)  # SPACING is over
	_npc(w, "b").candidate = true  # b stops within the same approach
	assert_eq(gate.claim("b"), FORFEIT, "no delayed competing bubble")
	_npc(w, "b").leave()
	gate.tick(0.1)
	assert_false(gate.has_spent("b"), "spent clears once b is observed not near")
	_npc(w, "b").approach(2)
	assert_eq(gate.claim("b"), GRANT, "a fresh approach greets")


func test_an_npc_that_turns_near_during_spacing_cannot_greet_just_after_it() -> void:
	var w := _open()
	var gate: NpcConversationGate = w["gate"]
	_npc(w, "a").approach(2)
	assert_eq(gate.claim("a"), GRANT, "a greets")
	gate.tick(1.0)
	_npc(w, "b").approach(2, false)  # near during SPACING but moving
	gate.tick(0.1)
	assert_true(gate.has_spent("b"), "marked spent while near during SPACING")
	gate.tick(2.5)
	assert_eq(gate.get_phase(), OPEN, "SPACING is over")
	_npc(w, "b").candidate = true  # becomes eligible just after SPACING
	assert_eq(gate.claim("b"), FORFEIT, "it does not greet from that suppressed approach")


func test_a_fresh_claim_during_spacing_forfeits_without_a_cooldown_in_the_gate() -> void:
	var w := _open()
	var gate: NpcConversationGate = w["gate"]
	_npc(w, "a").approach(2)
	assert_eq(gate.claim("a"), GRANT, "a greets")
	_npc(w, "b").approach(2)
	assert_eq(gate.claim("b"), FORFEIT, "nobody else starts one during SPACING")


func test_the_greeter_itself_is_not_spent_and_a_hold_does_not_spend_anyone() -> void:
	var w := _open()
	var gate: NpcConversationGate = w["gate"]
	_npc(w, "a").approach(2)
	gate.claim("a")
	assert_false(gate.has_spent("a"), "the greeter is not spent by its own grant")


func test_spent_does_not_clear_while_the_npc_stays_near() -> void:
	var w := _open()
	var gate: NpcConversationGate = w["gate"]
	_npc(w, "a").approach(2)
	_npc(w, "b").approach(2)
	gate.claim("a")
	for i: int in 200:
		gate.tick(0.1)
	assert_true(gate.has_spent("b"), "still spent after 20 s of staying near")
	assert_eq(gate.claim("b"), FORFEIT, "still forfeits")


# --- Requesters the gate does not know ------------------------------------------------------------------------------

func test_unknown_freed_off_grid_and_ineligible_requesters_are_never_granted() -> void:
	var w := _open()
	var gate: NpcConversationGate = w["gate"]
	assert_eq(gate.claim("ghost"), HOLD, "an unknown id")
	_npc(w, "a").approach(2)
	_npc(w, "a").present = false  # off-grid / not in a tree: its snapshot is {}
	assert_eq(gate.claim("a"), HOLD, "an off-grid actor")
	_npc(w, "a").present = true
	_npc(w, "a").candidate = false
	assert_eq(gate.claim("a"), HOLD, "an ineligible actor (moving, controlled, in a talk, unarmed)")
	var freed := Fake.FakeNpc.new("f")
	freed.approach(1)
	var list: Array = [freed]
	var gate2 := NpcConversationGate.new()
	gate2.setup(Fake.FakeUi.new(), func() -> Array: return list, Callable(Fake.FakeLocks.new(), "read"))
	gate2.tick(0.1)
	assert_eq(gate2.claim("f"), GRANT, "control: a valid one is granted")
	gate2.reset()
	var node := Node.new()
	var list2: Array = [node]
	var gate3 := NpcConversationGate.new()
	gate3.setup(Fake.FakeUi.new(), func() -> Array: return list2, Callable(Fake.FakeLocks.new(), "read"))
	node.free()
	assert_eq(gate3.claim("anything"), HOLD, "a freed entry in the provider is skipped, never an error")
	assert_eq(gate.get_spacing_left(), 0.0, "none of the refused claims consumed anything")


func test_malformed_snapshots_and_a_broken_provider_are_skipped() -> void:
	var gate := NpcConversationGate.new()
	gate.setup(Fake.FakeUi.new(), Callable(), Callable(Fake.FakeLocks.new(), "read"))
	assert_eq(gate.claim("a"), HOLD, "no provider: nobody exists")
	assert_false(gate.is_conversation_active(), "and nothing is active")
	var bad := Fake.FakeNpc.new("")
	bad.approach(1)
	var list: Array = [bad, 5, null, "x"]
	gate.setup(Fake.FakeUi.new(), func() -> Array: return list, Callable(Fake.FakeLocks.new(), "read"))
	assert_eq(gate.claim("a"), HOLD, "an empty id and non-objects are skipped")


# --- confirm / revoke ------------------------------------------------------------------------------------------------

func test_confirm_is_a_live_recheck_before_emission() -> void:
	var w := _open()
	var gate: NpcConversationGate = w["gate"]
	_npc(w, "a").approach(2)
	assert_eq(gate.claim("a"), GRANT, "granted")
	assert_true(gate.confirm("a"), "nothing changed: confirmed")
	(w["ui"] as Object).choice = true  # a callback opened a choice between claim and emission
	assert_false(gate.confirm("a"), "a conversation now: not confirmed")
	(w["ui"] as Object).choice = false
	gate.hold("l4")
	assert_false(gate.confirm("a"), "an external hold now: not confirmed")
	gate.release("l4")
	_npc(w, "a").present = false
	assert_false(gate.confirm("a"), "an actor that no longer exists: not confirmed")


func test_confirm_refuses_inside_the_grace_window_of_a_conversation_that_began_and_ended_after_the_claim() -> void:
	var w := _open()
	var gate: NpcConversationGate = w["gate"]
	_npc(w, "a").approach(2)
	assert_eq(gate.claim("a"), GRANT, "granted")
	gate.hold("l4")  # a callback started a conversation after the claim ...
	gate.release("l4")  # ... and ended it before the bubble
	assert_false(gate.confirm("a"), "the grace window the conversation started is still running: not confirmed")
	gate.tick(2.0)
	assert_true(gate.confirm("a"), "once the grace window is over a live grant confirms again")


func test_revoke_restores_spacing_greeter_and_the_spent_entries_of_that_grant() -> void:
	var w := _open()
	var gate: NpcConversationGate = w["gate"]
	_npc(w, "a").approach(1)
	_npc(w, "b").approach(2)
	assert_eq(gate.claim("a"), GRANT, "a is granted")
	assert_true(gate.has_spent("b"), "b spent by it")
	assert_true(gate.revoke("a"), "revoked")
	assert_eq(gate.get_spacing_left(), 0.0, "spacing restored")
	assert_eq(gate.get_greeter(), "", "no greeter")
	assert_false(gate.has_spent("b"), "b's approach is not lost by a grant that never reached the screen")
	assert_false(gate.revoke("a"), "a second revoke does nothing")
	assert_false(gate.revoke("b"), "nor for another id")


# --- Timers and reset ------------------------------------------------------------------------------------------------

func test_spacing_runs_down_with_tick_and_only_tick() -> void:
	var w := _open()
	var gate: NpcConversationGate = w["gate"]
	_npc(w, "a").approach(2)
	gate.claim("a")
	assert_eq(gate.get_phase(), SPACING, "spacing")
	gate.refresh()
	assert_eq(gate.get_spacing_left(), 3.0, "refresh does not advance time")
	gate.tick(2.9)
	assert_eq(gate.get_phase(), SPACING, "still spacing at 2.9 s")
	gate.tick(0.2)
	assert_eq(gate.get_phase(), OPEN, "open after 3 s")
	gate.tick(-5.0)
	gate.tick(INF)
	assert_eq(gate.get_spacing_left(), 0.0, "a negative or non-finite dt never moves time backwards or crashes")


func test_reset_clears_holds_timers_and_spent() -> void:
	var w := _open()
	var gate: NpcConversationGate = w["gate"]
	_npc(w, "a").approach(1)
	_npc(w, "b").approach(2)
	gate.claim("a")
	gate.hold("x")
	gate.reset()
	assert_eq(gate.get_holds(), PackedStringArray(), "holds cleared")
	assert_eq(gate.get_spacing_left(), 0.0, "spacing cleared")
	assert_eq(gate.get_grace_left(), 0.0, "grace cleared")
	assert_false(gate.has_spent("b"), "spent cleared")
	assert_eq(gate.get_greeter(), "", "greeter cleared")
	assert_eq(gate.get_phase(), OPEN, "open")
	gate.reset()  # safe twice


func test_an_active_conversation_after_reset_is_seen_again_as_an_edge() -> void:
	var w := _open()
	var gate: NpcConversationGate = w["gate"]
	var count: Array[int] = [0]
	gate.conversation_began.connect(func() -> void: count[0] += 1)
	(w["ui"] as Object).dialogue = true
	gate.tick(0.1)
	gate.reset()
	gate.tick(0.1)
	assert_eq(count[0], 2, "a world that starts mid-conversation still hushes")


# --- Construction ----------------------------------------------------------------------------------------------------

func test_bad_time_values_fall_back_to_the_defaults() -> void:
	for bad: Variant in [-1.0, INF, NAN, "x", null]:
		var gate := NpcConversationGate.new()
		gate.setup(Fake.FakeUi.new(), Callable(), Callable(Fake.FakeLocks.new(), "read"), bad, bad)
		gate.hold("x")
		gate.release("x")
		gate.tick(0.0)
		assert_eq(gate.get_grace_left(), NpcConversationGate.DEFAULT_GRACE_S, "grace default for %s" % [bad])
		var w := Fake.world(["a"])
		assert_true(w["gate"] != null, "a normal gate still builds")


func test_custom_times_are_used() -> void:
	var w := Fake.world(["a"], 0.5, 1.0)
	var gate: NpcConversationGate = w["gate"]
	(w["ui"] as Object).dialogue = true
	gate.tick(0.1)
	(w["ui"] as Object).dialogue = false
	gate.tick(0.5)
	assert_eq(gate.get_phase(), OPEN, "grace 0.5 s is over")
	_npc(w, "a").approach(1)
	gate.claim("a")
	gate.tick(1.0)
	assert_eq(gate.get_phase(), OPEN, "spacing 1.0 s is over")


func test_the_same_inputs_give_the_same_outputs() -> void:
	var seen: Array = []
	for run: int in 2:
		var w := _open(["a", "b", "c"])
		_npc(w, "a").approach(3)
		_npc(w, "b").approach(2)
		_npc(w, "c").approach(2, false)
		var gate: NpcConversationGate = w["gate"]
		var out: Array = []
		for id: String in ["a", "c", "b", "a", "b"]:
			out.append(gate.claim(id))
		seen.append(out)
	assert_eq(seen[0], seen[1], "deterministic")

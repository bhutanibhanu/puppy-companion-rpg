## npc-m5 T3 (D-191): the NPC conversation gate across the REAL session lifecycle (real Main in MENU mode, real New Game screens with real
## keys, tests/day/day_env.gd). Game 1 starts; stale gate state is made on the director's REAL gate (an external hold, then its release leaves
## a grace window pending); the real `Main.return_to_title()` runs; the title is up and the gate is clean (no holds, OPEN, no grace, no
## spacing, no spent approach, no greeter); a SECOND New Game starts and its gate is clean too and still the director's one gate, usable by
## a hold of its own. Setup shortcuts, named: the stale state is created through the gate's public hold/release/tick (what L4's home actions
## would do), nothing is written to a lock or flag by hand.
extends "res://tests/test_case.gd"

const DayEnv := preload("res://tests/day/day_env.gd")
const NpcConversationGate := preload("res://scripts/npc/npc_conversation_gate.gd")

const GAME_ONE: Dictionary = {"player_name": "Mara", "preset": 0, "name": "Maple", "breed": 1, "fur": 1, "pick": 2}
const GAME_TWO: Dictionary = {"player_name": "Ravi", "preset": 1, "name": "Rex", "breed": 0, "fur": 1, "pick": 0}


func _assert_clean(gate: NpcConversationGate, label: String) -> void:
	assert_eq(gate.get_holds().size(), 0, label + ": no hold")
	assert_eq(gate.get_phase(), NpcConversationGate.Phase.OPEN, label + ": open")
	assert_eq(gate.get_grace_left(), 0.0, label + ": no grace")
	assert_eq(gate.get_spacing_left(), 0.0, label + ": no spacing")
	assert_eq(gate.get_greeter(), "", label + ": no greeter")
	assert_false(gate.has_spent("emma"), label + ": no spent approach (emma)")
	assert_false(gate.has_spent("mrs_wilson"), label + ": no spent approach (mrs_wilson)")


func test_return_to_title_and_a_second_new_game_start_with_a_clean_gate() -> void:
	var d := DayEnv.new()
	var settings: String = "user://gate_reset_settings_%d.cfg" % Time.get_ticks_usec()
	assert_true(await d.boot_title(settings), "the title is up")
	assert_true(await d.create_game(GAME_ONE), "game 1 started")
	var gate: NpcConversationGate = d.main().get_npc_director().get_conversation_gate()
	assert_true(gate != null, "the director's gate exists")
	# Stale state: a hold, a tick under it (the grace window arms), then the release (a grace window is left pending).
	gate.hold("stale_l4")
	gate.tick(0.1)
	gate.release("stale_l4")
	assert_true(gate.get_grace_left() > 0.0, "game 1 really has grace pending (the precondition)")
	assert_true(await d.main().return_to_title(), "the real return to the title ran")
	_assert_clean(gate, "at the title")
	assert_true(await d.create_game(GAME_TWO), "game 2 (a second New Game) started")
	var gate2: NpcConversationGate = d.main().get_npc_director().get_conversation_gate()
	assert_true(gate2 == gate, "still the director's one gate")
	# Game 2's own intro line was a real dialogue, so a grace window after it is right (not stale): no hold, no spent approach, no greeter,
	# and after the window has run out the gate is fully open again.
	assert_eq(gate2.get_holds().size(), 0, "in game 2: no hold carried over")
	assert_false(gate2.has_spent("emma"), "in game 2: no spent approach")
	gate2.tick(3.0)
	_assert_clean(gate2, "in game 2 after its own grace window")
	gate2.hold("game2_hold")
	assert_eq(gate2.get_phase(), NpcConversationGate.Phase.BLOCKED, "and it works for game 2")
	gate2.release("game2_hold")
	assert_eq(d.errors.errors, [] as Array[String], "no push_error and no SCRIPT ERROR")
	await d.finish()
	if FileAccess.file_exists(settings):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(settings))

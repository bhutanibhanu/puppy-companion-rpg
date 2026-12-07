## Owner playtest 2 (art-pass-1 follow-up, D-074): after the Emma and Cooper meeting was over, walking away
## and coming back made Emma show her proximity bubble again, and its text is the encounter's own opening
## line ("Aww, is that your puppy? He's adorable!"). The bubble is her ROUTINE's, so it did not know the
## encounter was completed. Every test here keeps Emma's routine ACTIVE (a real NpcRoutine, ticked, not parked
## and not bypassed) and moves the player the way a player does: a real walk away, a real return.
## Covered: the first approach still gets the bubble (nothing about the first greeting changed); a decline
## completes the encounter and the same Emma, same routine, then notices the returning player silently
## (she still stops and faces; no bubble); a re-entry with the encounter already completed is silent too
## (the director silences the new Emma); the actor override survives a fresh place_on; a never-completed
## encounter and an NPC without the override keep their bubble.
extends "res://tests/test_case.gd"

const EncounterDirector := preload("res://scripts/encounter/encounter_director.gd")
const EncounterController := preload("res://scripts/encounter/encounter_controller.gd")
const EncounterFixture := preload("res://tests/encounter/encounter_fixture.gd")
const Flow := preload("res://tests/encounter/encounter_flow.gd")
const NpcRoutine := preload("res://scripts/npc/npc_routine.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

const ID: String = "emma_cooper"
const INVITATION: String = "Aww, is that your puppy? He's adorable!"
const FAR: Vector2i = Vector2i(2, 2)


func _cell(actor: Node) -> Vector2i:
	return Flow.cell(actor)


## A walkable cell next to Emma that nobody stands on (so the player can arrive beside her).
func _beside(f: Dictionary) -> Vector2i:
	var grid: WorldGrid = f["grid"]
	var at: Vector2i = _cell(f["emma"])
	for next: Vector2i in WorldGrid.neighbors4(at):
		if grid.in_bounds(next) and not grid.is_blocked(next):
			return next
	return WorldGrid.NO_CELL


## Emma's routine runs for `seconds` of game time in 0.25 s ticks (a real tick each: movement, cooldown,
## notice) and the frames in between; returns true when she showed a bubble at any tick.
func _run(f: Dictionary, seconds: float) -> bool:
	var emma: Node = f["emma"]
	var showed: bool = false
	for i: int in int(seconds / 0.25):
		emma.tick(0.25)
		await EncounterFixture.wait_frames(self, 1)
		if f["ui"].get_bubble(emma) != null:
			showed = true
	return showed


## The player leaves (a long way from Emma, the cooldown runs out) and comes back next to her.
func _leave_and_return(f: Dictionary) -> bool:
	var player: Node = f["player"]
	player.get_mover().place(FAR, Vector2i.DOWN)
	await _run(f, 12.0)  # the 8 s cooldown runs out while she walks her route and the player is away
	var beside: Vector2i = _beside(f)
	assert_true(beside != WorldGrid.NO_CELL, "a free cell next to Emma")
	player.get_mover().place(beside, Vector2i.UP)
	return await _run(f, 3.0)


func test_the_first_approach_still_gets_the_greeting_bubble() -> void:
	var f: Dictionary = await EncounterFixture.build(self, {"emma_ticks": true})
	var emma: Node = f["emma"]
	assert_true(emma.get_routine() is NpcRoutine, "her real routine is in use")
	assert_eq(emma.get_notice_bubble(), INVITATION, "the def's text is the notice bubble before any meeting")
	assert_false(GameState.is_encounter_completed(ID))
	f["player"].get_mover().place(FAR, Vector2i.DOWN)
	await _run(f, 1.0)
	var beside: Vector2i = _beside(f)
	f["player"].get_mover().place(beside, Vector2i.UP)
	assert_true(await _run(f, 3.0), "the first greeting bubble is shown, as before")
	await Flow.end(f)


func test_after_a_declined_meeting_the_returning_player_gets_no_invitation_bubble() -> void:
	var f: Dictionary = await EncounterFixture.build(self, {"emma_ticks": true, "dogs_tick": true})
	var emma: Node = f["emma"]
	var c: EncounterController = Flow.controller(self, f)
	# The player stands beside Emma and talks to her, then declines (real UI drive, as the player would).
	f["player"].get_mover().place(_beside(f), Vector2i.UP)
	EncounterFixture.press_e(f)
	var left: Array[String] = await EncounterFixture.drive_ui(self, f["ui"], [Flow.DECLINE] as Array[String],
			func() -> bool: return c.is_torn_down(), Flow.BUDGET_S)
	assert_eq(left, [] as Array[String], "the decline was picked")
	assert_true(c.is_torn_down(), "the meeting is over")
	assert_eq(c.get_teardown_reason(), "completed")
	assert_true(GameState.is_encounter_completed(ID), "recorded as completed")
	assert_eq(emma.get_notice_bubble(), "", "her notice bubble is turned off once the meeting is completed")
	assert_false(emma.is_controlled(), "she is free again")
	# A real walk away and back, her routine running: she notices (stops and faces) but shows no bubble.
	var noticed: bool = false
	var player: Node = f["player"]
	player.get_mover().place(FAR, Vector2i.DOWN)
	await _run(f, 12.0)
	var beside: Vector2i = _beside(f)
	player.get_mover().place(beside, Vector2i.UP)
	var bubbled: bool = false
	for i: int in 12:
		emma.tick(0.25)
		await EncounterFixture.wait_frames(self, 1)
		bubbled = bubbled or f["ui"].get_bubble(emma) != null
		noticed = noticed or emma.get_state() == NpcRoutine.State.NOTICING_PLAYER
	assert_true(noticed, "she still notices the player (the routine is unchanged)")
	assert_false(bubbled, "but the invitation bubble is not shown again")
	await Flow.end(f, c)


func test_a_new_emma_on_re_entry_is_silent_when_the_encounter_is_already_completed() -> void:
	var f: Dictionary = await EncounterFixture.build(self, {"emma_ticks": true})
	assert_true(GameState.record_encounter(ID, "DECLINED"), "recorded as completed (an earlier visit)")
	var d: EncounterDirector = EncounterDirector.new()
	d.name = "EncounterDirector"
	d.router = f["router"]
	d.ui = f["ui"]
	d.npc_director = (f["main"] as Node).get_npc_director()
	d.puppy = f["puppy"]
	(f["main"] as Node).add_child(d)
	assert_eq(f["emma"].get_notice_bubble(), INVITATION, "a fresh Emma starts with the def's text")
	assert_false(d.build_for_current_world(), "nothing is built for a completed encounter")
	assert_eq(f["emma"].get_notice_bubble(), "", "but she no longer replays the invitation")
	assert_eq(f["emma"].get_routine().get_notice_bubble(), "", "the running routine has it too")
	assert_false(await _leave_and_return(f), "a returning player gets no bubble")
	d.free()
	await Flow.end(f)


func test_the_override_survives_a_fresh_routine_and_does_not_touch_the_data() -> void:
	var f: Dictionary = await EncounterFixture.build(self, {"emma_ticks": false})
	var emma: Node = f["emma"]
	emma.set_notice_bubble("")
	assert_eq(emma.get_notice_bubble(), "")
	assert_true(emma.place_on(f["grid"], _cell(emma)), "placed again: a fresh routine")
	assert_eq(emma.get_routine().get_notice_bubble(), "", "the fresh routine honors the override")
	assert_eq(emma.get_def().get("notice_bubble"), INVITATION, "the loaded def is untouched")
	emma.set_notice_bubble("Hi again!")
	assert_eq(emma.get_routine().get_notice_bubble(), "Hi again!", "any text can be set")
	await Flow.end(f)


func test_silence_notice_ignores_things_that_are_not_npcs() -> void:
	EncounterController.silence_notice(null)
	var plain := Node.new()
	EncounterController.silence_notice(plain)
	plain.free()
	var gone := Node2D.new()
	gone.free()
	EncounterController.silence_notice(gone)
	assert_true(true, "no crash for null, a plain node or a freed one")

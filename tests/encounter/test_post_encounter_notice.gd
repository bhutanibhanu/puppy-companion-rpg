## Owner playtest 2 (art-pass-1 follow-up, D-074): after the Emma and Cooper meeting was over, walking away
## and coming back made Emma show her proximity bubble again, and its text is the encounter's own opening
## line ("Aww, is that your puppy? He's adorable!"). The bubble is her ROUTINE's, so it did not know the
## encounter was completed. The four behaviour tests (first approach, decline, walked away, round trip) keep
## Emma's routine ACTIVE (a real NpcRoutine, ticked, not parked and not bypassed) and move the player with
## REAL STEPS (PlayerController.try_move, which honors the input locks), never with place() for the walks. The
## last two tests are unit-style (the override API on a parked Emma, and silence_notice on non-NPC nodes).
## Covered: the first approach still gets the bubble (nothing about the first greeting changed); a decline
## through the real UI completes the encounter and the same Emma, same routine, then notices the player who
## walked away and came back silently (she still stops and faces; no bubble); the same after the player walked
## away mid-encounter (the walked_away resolve); a REAL scene round trip (house and back, through the router,
## with the NPC director spawning a new Emma and the encounter director connected to scene_changed) with the
## encounter already completed gives a new, silent Emma; the actor override survives a fresh place_on; a
## never-completed encounter keeps its bubble.
extends "res://tests/test_case.gd"

const EncounterDirector := preload("res://scripts/encounter/encounter_director.gd")
const EncounterController := preload("res://scripts/encounter/encounter_controller.gd")
const EncounterFixture := preload("res://tests/encounter/encounter_fixture.gd")
const Flow := preload("res://tests/encounter/encounter_flow.gd")
const GridPath := preload("res://scripts/npc/grid_path.gd")
const NpcRoutine := preload("res://scripts/npc/npc_routine.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

const ID: String = "emma_cooper"
const INVITATION: String = "Aww, is that your puppy? He's adorable!"
## Emma's notice radius (data/npcs/emma.json): the player must get farther than this for her to re-arm.
const NOTICE_RADIUS: int = 2
## "Away": clearly outside it, so her greeting re-arms once the cooldown is over.
const AWAY: int = NOTICE_RADIUS + 3


func _cell(actor: Node) -> Vector2i:
	return Flow.cell(actor)


func _distance(f: Dictionary) -> int:
	return WorldGrid.manhattan(_cell(f["player"]), _cell(f["emma"]))


## The cell next to Emma that the player can reach in the fewest steps (nobody stands on it), or NO_CELL.
func _beside(f: Dictionary) -> Vector2i:
	var grid: WorldGrid = f["grid"]
	var from: Vector2i = _cell(f["player"])
	var best: Vector2i = WorldGrid.NO_CELL
	var best_len: int = 1 << 30
	for next: Vector2i in WorldGrid.neighbors4(_cell(f["emma"])):
		if not grid.in_bounds(next) or grid.is_blocked(next):
			continue
		var path: Array[Vector2i] = GridPath.find_path(grid, from, next)
		if path.is_empty() and next != from:
			continue
		if path.size() < best_len:
			best_len = path.size()
			best = next
	return best


## Emma's routine runs for `seconds` of game time in 0.25 s ticks (a real tick each: movement, cooldown,
## notice) and the frames in between. Returns {bubble: bool, noticed: bool}.
func _run(f: Dictionary, seconds: float) -> Dictionary:
	var emma: Node = f["emma"]
	var seen: Dictionary = {"bubble": false, "noticed": false}
	var gate: Variant = f["main"].get_npc_director().get_conversation_gate()
	for i: int in int(seconds / 0.25):
		gate.tick(0.25)  # npc-m5 (D-191): this loop runs Emma's clock 4x faster than real frames, so the gate's clock runs with it
		emma.tick(0.25)
		await EncounterFixture.wait_frames(self, 1)
		var bubble: Control = f["ui"].get_bubble(emma)
		if bubble != null:
			# Only the INVITATION counts: the walked_away goodbye is a different (and wanted) bubble.
			for label: Node in bubble.find_children("*", "Label", true, false):
				if (label as Label).text == INVITATION:
					seen["bubble"] = true
		if emma.get_state() == NpcRoutine.State.NOTICING_PLAYER:
			seen["noticed"] = true
	return seen


## Real steps away from Emma until the player is clearly outside her notice radius (at least AWAY cells).
## Returns true when it got there (also when the player already was).
func _walk_away(f: Dictionary) -> bool:
	for i: int in 60:
		if _distance(f) >= AWAY:
			return true
		var from: Vector2i = _cell(f["player"])
		var away: Vector2i = from - _cell(f["emma"])
		var dirs: Array[Vector2i] = []
		if absi(away.x) >= absi(away.y):
			dirs = [Vector2i(signi(away.x) if away.x != 0 else 1, 0), Vector2i(0, 1), Vector2i(0, -1)]
		else:
			dirs = [Vector2i(0, signi(away.y)), Vector2i(1, 0), Vector2i(-1, 0)]
		for dir: Vector2i in dirs:
			if await EncounterFixture.step_player(f, dir):
				break
	return _distance(f) >= AWAY


## Real steps toward Emma, planned again before every step (she and the puppy move), until the player is
## on a cell next to her. Returns true when it got there.
func _walk_beside(f: Dictionary, budget_steps: int = 120) -> bool:
	var grid: WorldGrid = f["grid"]
	for i: int in budget_steps:
		if _distance(f) == 1:
			return true
		# The park-arrival moment (world-m2) opens a modal line at the park gate on the fixture's UI; a player
		# closes it with E, so the walk does too.
		var ui: Node = f["ui"]
		if ui.is_dialogue_open():
			ui.advance()
			await EncounterFixture.wait_frames(self, 2)
			continue
		var target: Vector2i = _beside(f)
		var at: Vector2i = _cell(f["player"])
		var path: Array[Vector2i] = GridPath.find_path(grid, at, target) if target != WorldGrid.NO_CELL else []
		if path.is_empty():
			await EncounterFixture.wait_frames(self, 5)
			continue
		await EncounterFixture.step_player(f, path[0] - at)
	return _distance(f) == 1


## The player walks away, the 8 s cooldown runs out while Emma's routine runs, and the player walks back to
## stand next to her. Returns what Emma did once the player was beside her again.
func _leave_and_return(f: Dictionary) -> Dictionary:
	assert_true(await _walk_away(f), "the player walked away on real steps")
	await _run(f, 12.0)
	assert_true(await _walk_beside(f), "the player walked back next to Emma")
	return await _run(f, 3.0)


func test_the_first_approach_still_gets_the_greeting_bubble() -> void:
	var f: Dictionary = await EncounterFixture.build(self, {"emma_ticks": true})
	var emma: Node = f["emma"]
	assert_true(emma.get_routine() is NpcRoutine, "her real routine is in use")
	assert_eq(emma.get_notice_bubble(), INVITATION, "the def's text is the notice bubble before any meeting")
	assert_false(GameState.is_encounter_completed(ID))
	assert_true(await _walk_away(f), "the player starts away from her")
	await _run(f, 1.0)
	assert_true(await _walk_beside(f), "the player walked up to Emma")
	var seen: Dictionary = await _run(f, 3.0)
	assert_true(seen["bubble"], "the first greeting bubble is shown, as before")
	await Flow.end(f)


func test_after_a_declined_meeting_the_returning_player_gets_no_invitation_bubble() -> void:
	var f: Dictionary = await EncounterFixture.build(self, {"emma_ticks": true, "dogs_tick": true})
	var emma: Node = f["emma"]
	var c: EncounterController = Flow.controller(self, f)
	assert_true(await _walk_beside(f), "the player walked up to Emma")
	f["player_mover"].place(_cell(f["player"]), _cell(emma) - _cell(f["player"]))  # turn to face her, in place
	# E on Emma, then the decline (the real UI drive, as the player would).
	EncounterFixture.press_e(f)
	var left: Array[String] = await EncounterFixture.drive_ui(self, f["ui"], [Flow.DECLINE] as Array[String],
			func() -> bool: return c.is_torn_down(), Flow.BUDGET_S)
	assert_eq(left, [] as Array[String], "the decline was picked")
	assert_true(c.is_torn_down(), "the meeting is over")
	assert_eq(c.get_teardown_reason(), "completed")
	assert_true(GameState.is_encounter_completed(ID), "recorded as completed")
	assert_eq(emma.get_notice_bubble(), "", "her notice bubble is turned off once the meeting is completed")
	assert_false(emma.is_controlled(), "she is free again")
	var seen: Dictionary = await _leave_and_return(f)
	assert_true(seen["noticed"], "she still notices the player (the routine is unchanged)")
	assert_false(seen["bubble"], "but the invitation bubble is not shown again")
	await Flow.end(f, c)


func test_after_the_player_walked_away_mid_encounter_the_return_is_silent_too() -> void:
	var f: Dictionary = await EncounterFixture.build(self, {"emma_ticks": true, "dogs_tick": true})
	var emma: Node = f["emma"]
	var c: EncounterController = Flow.controller(self, f)
	await Flow.start(self, f, c, Flow.GREET, "GREETING")
	var steps: int = 0
	while steps < 20 and not c.is_torn_down() and not c.get_session().is_resolved():
		await EncounterFixture.step_player(f, Vector2i.DOWN)
		await EncounterFixture.wait_frames(self, 2)
		steps += 1
	assert_true(c.get_session().is_resolved(), "walking away resolved the encounter (the walked_away resolve)")
	await EncounterFixture.wait_until(self, func() -> bool: return c.is_torn_down(), 4.0)
	assert_true(c.is_torn_down(), "the encounter ended")
	assert_true(GameState.is_encounter_completed(ID), "recorded as completed")
	assert_eq(emma.get_notice_bubble(), "", "the walked_away completion silences her notice bubble too")
	var seen: Dictionary = await _leave_and_return(f)
	assert_false(seen["bubble"], "no invitation bubble on the return")
	await Flow.end(f, c)


func test_a_real_scene_round_trip_with_the_encounter_completed_gives_a_silent_new_emma() -> void:
	var f: Dictionary = await EncounterFixture.build(self, {"emma_ticks": true})
	var router: Node = f["router"]
	var old_emma: Node = f["emma"]
	# The encounter director is connected to the router's scene_changed before the swaps, as in the game.
	var d: EncounterDirector = EncounterDirector.new()
	d.name = "EncounterDirector"
	d.router = router
	d.ui = f["ui"]
	d.npc_director = (f["main"] as Node).get_npc_director()
	d.puppy = f["puppy"]
	(f["main"] as Node).add_child(d)
	assert_true(GameState.record_encounter(ID, "DECLINED"), "recorded as completed (an earlier visit)")
	assert_true(await EncounterFixture.go_to(self, router, "house", "from_outside"), "went home")
	assert_true(await EncounterFixture.go_to(self, router, "neighborhood", "from_house"), "went outside again")
	var emma: Node = (f["main"] as Node).get_npc_director().get_npc("emma")
	assert_true(emma != null and emma != old_emma, "the NPC director spawned a NEW Emma for the new visit")
	assert_eq(emma.get_notice_bubble(), "", "the encounter director silenced her on scene_changed")
	assert_true(d.get_controller() == null, "no encounter is rebuilt")
	# The real walk from the doorstep to her, her routine running: she notices, with no bubble.
	f["emma"] = emma
	f["grid"] = router.get_world().call("get_grid")
	f["world"] = router.get_world()
	EncounterFixture.inject_park_arrival_ui(f["world"], f["ui"])  # the new world's ParkArrival, off the autoload
	emma.auto_tick = true
	var walked: bool = await _walk_beside(f)
	assert_true(walked, "the player walked from the door to Emma on real steps")
	var seen: Dictionary = await _run(f, 3.0)
	assert_false(seen["bubble"], "the returning player gets no invitation bubble")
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

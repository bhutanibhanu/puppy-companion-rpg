## encounter-emma-cooper T20: clean-up after every teardown reason, one Cooper per world across a scene
## re-entry, the REAL BOOT PATH (Main's own EncounterDirector), the director's rebuild rules after a
## swap, and a documented known limit. REAL controllers and a REAL EncounterDirector through the shared
## fixture (tests/encounter/encounter_fixture.gd) and flow helpers (tests/encounter/encounter_flow.gd).
## What T11 (test_controller_core: lock, step, talk, puppy per reason) and T19 (test_encounter_camera:
## camera per reason) already prove is not repeated in depth; the table below adds the rest per reason
## through the director: the swap partner and a real swap with the puppy, Emma's routine, Cooper as
## Emma's bound follower, and whether Emma's override is cleared (E gives her normal line) or rebuilt
## (E starts the encounter again), as designed.
##
## Reason -> what the director does -> test:
##   completed         nothing rebuilt, Emma talks normally   -> test_cleanup_completed
##   cancelled         rebuilt next frame, E restarts it      -> test_cleanup_cancelled
##   scene_changed     real swap to the house and back: a new world, a new Emma, a fresh controller
##                                                            -> test_cleanup_scene_changed
##   world_detached    Emma leaves and re-enters the tree: rebuilt once the router is idle
##                                                            -> test_cleanup_world_detached
##   world_freed       Emma is gone: nothing to rebuild with  -> test_cleanup_world_freed
##   controller_freed  nothing rebuilt, Emma talks normally   -> test_cleanup_controller_freed
## Also: test_one_cooper_per_world_across_a_scene_reentry (house and back, he vacates the old grid
## before the old world is freed), test_the_real_boot_path_decline_completes_through_mains_director,
## test_no_rebuild_after_a_failed_swap_when_the_encounter_is_completed, and
## test_known_limit_freeing_the_controller_mid_conversation_leaves_emmas_interactable_busy.
## GameState is restored by EncounterFixture.dispose. Every await has a frame or time budget.
extends "res://tests/test_case.gd"

const EncounterDirector := preload("res://scripts/encounter/encounter_director.gd")
const EncounterController := preload("res://scripts/encounter/encounter_controller.gd")
const EncounterFixture := preload("res://tests/encounter/encounter_fixture.gd")
const Flow := preload("res://tests/encounter/encounter_flow.gd")
const TempCooper := preload("res://scripts/encounter/temp_cooper_spawner.gd")
const NpcActor := preload("res://scripts/npc/npc_actor.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

const NO_LOCKS: PackedStringArray = []
const NORMAL_LINE: String = "Oh, hi there! Lovely day for a walk."
const ROLLBACK_REGISTRY: String = "res://tests/encounter/rollback_scenes.json"


func _director(f: Dictionary) -> EncounterDirector:
	var d: EncounterDirector = EncounterDirector.new()
	d.name = "EncounterDirector"
	d.router = f["router"]
	d.ui = f["ui"]
	d.npc_director = (f["main"] as Node).get_npc_director()
	d.puppy = f["puppy"]
	(f["main"] as Node).add_child(d)
	return d


## A fixture, a director and a live GREETING encounter. Returns {f, d, c, old_id}.
func _engaged() -> Dictionary:
	var f: Dictionary = await EncounterFixture.build(self)  # the dogs do not tick: nothing wanders
	assert_true(f["ok"], "fixture built")
	var d: EncounterDirector = _director(f)
	assert_true(d.build_for_current_world(), "the director built the encounter")
	var c: EncounterController = d.get_controller()
	await Flow.start(self, f, c, Flow.GREET, "GREETING")
	return {"f": f, "d": d, "c": c, "old_id": c.get_instance_id()}


func _cooper_count(world: Node) -> int:
	var n: int = 0
	for child: Node in world.get_node("Actors").get_children():
		if child.name.begins_with("Cooper") and not child.is_queued_for_deletion():
			n += 1
	return n


## After a round trip the fixture's references are stale: look the new world's actors up again.
func _refresh(f: Dictionary) -> void:
	var router: Node = f["router"]
	f["world"] = router.get_world()
	f["grid"] = f["world"].call("get_grid")
	var emma: NpcActor = (f["main"] as Node).get_npc_director().get_npc("emma") as NpcActor
	emma.auto_tick = false  # parked: the test ticks her
	emma.get_mover().step_time = EncounterFixture.STEP_TIME
	f["emma"] = emma
	var cooper: Node = TempCooper.find(f["world"])
	cooper.set("auto_tick", false)
	cooper.get_mover().step_time = EncounterFixture.STEP_TIME
	f["cooper"] = cooper
	# The player arrived on the spawn beside the house door (a step trigger): stand it in open ground.
	f["puppy"].get_mover().place(Flow.START_PUPPY)
	f["player_mover"].place(Flow.START_PLAYER, Vector2i.RIGHT)
	f["puppy"].follow.reset()


func _player_can_step(f: Dictionary) -> bool:
	for dir: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		if await EncounterFixture.step_player(f, dir):
			return true
	return false


## The swap works again: the partner is the puppy, and stepping into the puppy trades places.
func _assert_swap_works(f: Dictionary, label: String) -> void:
	var puppy: Node = f["puppy"]
	var pm: Object = f["player_mover"]
	assert_true(pm.swap_partner == puppy.get_mover(), label + ": the swap partner is the puppy again")
	var grid: WorldGrid = f["grid"]
	var behind: Vector2i = pm.cell + Vector2i.LEFT
	if grid.is_blocked(behind, puppy.get_mover()) and grid.get_occupant(behind) != puppy:
		return  # nothing to trade with here: the partner check above is the proof
	if grid.get_occupant(behind) != puppy:
		puppy.get_mover().place(behind)
		puppy.follow.reset()
	var player_cell: Vector2i = pm.cell
	assert_true(await EncounterFixture.step_player(f, Vector2i.LEFT), label + ": the player stepped into the puppy")
	await EncounterFixture.wait_frames(self, 2)
	assert_eq(pm.cell, behind, label + ": the player took the puppy's cell")
	assert_eq(puppy.get_mover().cell, player_cell, label + ": the puppy took the player's cell (a swap)")


func _assert_emma_talks_normally(f: Dictionary, label: String) -> void:
	var ui: Node = f["ui"]
	EncounterFixture.press_e(f)
	assert_true(ui.is_dialogue_open(), label + ": E opened her dialogue")
	assert_eq(ui.get_current_line().get("text"), NORMAL_LINE, label + ": her normal line")
	await EncounterFixture.drive_ui(self, ui, [], func() -> bool: return not ui.is_dialogue_open())
	assert_false(ui.is_dialogue_open(), label + ": the normal talk closed")


## What every reason leaves behind. `expect`: "normal" (no controller, E gives her normal line),
## "rebuilt" (a new live controller, E starts the encounter) or "gone" (Emma is gone).
func _assert_controls(f: Dictionary, d: EncounterDirector, old_id: int, expect: String, label: String) -> void:
	assert_false(Flow.has_lock(), label + ": no encounter lock")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, label + ": no lock at all")
	assert_true(Flow.camera_on_player(f), label + ": the camera is on the player at zoom 1")
	assert_false(f["puppy"].is_held(), label + ": the puppy is not held")
	assert_true(f["puppy"].follow.is_bound() and f["puppy"].follow.get_leader() == f["player_mover"],
			label + ": the puppy follows the player")
	assert_true(await _player_can_step(f), label + ": the player moves")
	await _assert_swap_works(f, label)
	if is_instance_valid(f["cooper"]):
		assert_false(f["cooper"].is_held(), label + ": Cooper is not held")
	if expect == "gone":
		var kept: EncounterController = d.get_controller()
		assert_true(kept == null or kept.is_torn_down(), label + ": nothing live was rebuilt")
		return
	var emma: NpcActor = f["emma"]
	var cooper: Node = f["cooper"]
	assert_false(emma.is_controlled(), label + ": Emma is not controlled")
	assert_true(cooper.get_mover().get_grid() == f["grid"] and f["grid"].has_actor(cooper), label + ": Cooper is on the grid")
	assert_true(cooper.follow.is_bound() and cooper.follow.get_leader() == emma.get_mover(),
			label + ": Cooper is a bound follower of Emma")
	assert_eq(_cooper_count(f["world"]), 1, label + ": one Cooper")
	await Flow.assert_routine_runs(self, f, label)
	if expect == "normal":
		assert_false(emma.has_talk_override(), label + ": her override is cleared")
		var c: EncounterController = d.get_controller()
		assert_true(c == null or c.is_torn_down(), label + ": no live controller")
		await _assert_emma_talks_normally(f, label)
	else:
		var fresh: EncounterController = d.get_controller()
		assert_true(fresh != null and fresh.get_instance_id() != old_id and not fresh.is_torn_down(),
				label + ": a fresh live controller")
		assert_true(emma.has_talk_override(), label + ": her override is rebuilt")
		EncounterFixture.press_e(f)
		assert_true(d.is_active(), label + ": E starts the encounter again")
		assert_eq(fresh.get_phase_name(), "CONVERSATION", label + ": ... at its conversation")
		assert_eq(d.get_errors(), PackedStringArray(), label + ": no director error")


func _wait_rebuilt(d: EncounterDirector, old_id: int) -> bool:
	return await EncounterFixture.wait_until(self, func() -> bool:
		var c: EncounterController = d.get_controller()
		return c != null and c.get_instance_id() != old_id and not c.is_torn_down(), 3.0)


# --- Each teardown reason ------------------------------------------------------------------------------------------

func test_cleanup_completed() -> void:
	var s: Dictionary = await _engaged()
	await Flow.finish(self, s["f"], s["c"])
	await EncounterFixture.wait_frames(self, 4)
	await _assert_controls(s["f"], s["d"], s["old_id"], "normal", "completed")
	await Flow.end(s["f"], s["d"])


func test_cleanup_cancelled() -> void:
	var s: Dictionary = await _engaged()
	(s["c"] as EncounterController).teardown("cancelled")
	assert_true(await _wait_rebuilt(s["d"], s["old_id"]), "cancelled: rebuilt")
	await _assert_controls(s["f"], s["d"], s["old_id"], "rebuilt", "cancelled")
	assert_false(GameState.is_encounter_completed(Flow.ID), "cancelled: nothing recorded")
	await Flow.end(s["f"], s["d"])


func test_cleanup_scene_changed() -> void:
	var s: Dictionary = await _engaged()
	var f: Dictionary = s["f"]
	var router: Node = f["router"]
	assert_true(await EncounterFixture.go_to(self, router, "house", "from_outside"), "scene_changed: walked home mid-encounter")
	assert_true(await EncounterFixture.go_to(self, router, "neighborhood", "from_house"), "scene_changed: and out again")
	assert_true(await _wait_rebuilt(s["d"], s["old_id"]), "scene_changed: a fresh controller for the new world")
	await EncounterFixture.wait_frames(self, 3)  # the old world is freed by now
	_refresh(f)
	await EncounterFixture.settle(f)
	assert_false(GameState.is_encounter_completed(Flow.ID), "scene_changed: nothing recorded")
	await _assert_controls(f, s["d"], s["old_id"], "rebuilt", "scene_changed")
	await Flow.end(f, s["d"])


func test_cleanup_world_detached() -> void:
	var s: Dictionary = await _engaged()
	var f: Dictionary = s["f"]
	var emma: Node = f["emma"]
	var parent: Node = emma.get_parent()
	parent.remove_child(emma)
	assert_true((s["c"] as EncounterController).is_torn_down(), "world_detached: torn down as Emma left")
	assert_eq((s["c"] as EncounterController).get_teardown_reason(), "world_detached")
	parent.add_child(emma)
	assert_true(await _wait_rebuilt(s["d"], s["old_id"]), "world_detached: rebuilt once Emma is back on the grid")
	assert_false(GameState.is_encounter_completed(Flow.ID), "world_detached: nothing recorded")
	await _assert_controls(f, s["d"], s["old_id"], "rebuilt", "world_detached")
	await Flow.end(f, s["d"])


func test_cleanup_world_freed() -> void:
	var s: Dictionary = await _engaged()
	var f: Dictionary = s["f"]
	var c: EncounterController = s["c"]
	f["emma"].queue_free()
	await EncounterFixture.wait_frames(self, 4)
	assert_true(c.is_torn_down() and c.get_teardown_reason() == "world_freed", "world_freed: torn down")
	assert_false(GameState.is_encounter_completed(Flow.ID), "world_freed: nothing recorded")
	await _assert_controls(f, s["d"], s["old_id"], "gone", "world_freed")
	await Flow.end(f, s["d"])


func test_cleanup_controller_freed() -> void:
	var s: Dictionary = await _engaged()
	var f: Dictionary = s["f"]
	(s["c"] as EncounterController).free()
	await EncounterFixture.wait_frames(self, 4)
	assert_true(s["d"].get_controller() == null, "controller_freed: the director has none")
	assert_false(GameState.is_encounter_completed(Flow.ID), "controller_freed: nothing recorded")
	await _assert_controls(f, s["d"], s["old_id"], "normal", "controller_freed")
	await Flow.end(f, s["d"])


# --- One Cooper per world --------------------------------------------------------------------------------------------

func test_one_cooper_per_world_across_a_scene_reentry() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	assert_true(f["ok"], "fixture built")
	var d: EncounterDirector = _director(f)
	assert_true(d.build_for_current_world(), "built")
	var router: Node = f["router"]
	var old_world: Node = f["world"]
	var old_grid: WorldGrid = f["grid"]
	var old_cooper: Node = f["cooper"]
	var old_cooper_id: int = old_cooper.get_instance_id()
	var old_world_id: int = old_world.get_instance_id()
	assert_eq(_cooper_count(old_world), 1, "one Cooper before")
	assert_true(old_grid.has_actor(old_cooper), "he stands on the old grid")
	# While the swap announces itself (scene_changed, the router still transitioning) the old world is only
	# queued for deletion: Cooper has to be off its grid already, and still alive.
	var seen: Dictionary = {}
	var on_changed: Callable = func(_id: String) -> void:
		seen["alive"] = is_instance_valid(old_cooper) and not old_cooper.is_inside_tree()
		seen["on_old_grid"] = old_grid.has_actor(old_cooper) if is_instance_valid(old_cooper) else true
		seen["old_world_valid"] = is_instance_id_valid(old_world_id)
	Events.scene_changed.connect(on_changed)
	assert_true(await EncounterFixture.go_to(self, router, "house", "from_outside"), "went home")
	Events.scene_changed.disconnect(on_changed)
	assert_eq(seen.get("old_world_valid"), true, "the old world was not freed yet when the swap announced itself")
	assert_eq(seen.get("alive"), true, "Cooper was alive and out of the tree")
	assert_eq(seen.get("on_old_grid"), false, "he had vacated the old grid before the old world was freed")
	assert_true(await EncounterFixture.wait_until(self, func() -> bool: return not is_instance_id_valid(old_world_id), 3.0),
			"the old world was freed")
	assert_false(is_instance_id_valid(old_cooper_id), "... and Cooper with it")
	assert_true(await EncounterFixture.go_to(self, router, "neighborhood", "from_house"), "went out again")
	await EncounterFixture.settle(f)
	var world: Node = router.get_world()
	assert_true(world != old_world, "a new world")
	assert_eq(_cooper_count(world), 1, "exactly one Cooper in the new world")
	var cooper: Node = TempCooper.find(world)
	assert_true(cooper != null and cooper.get_instance_id() != old_cooper_id, "a new Cooper")
	assert_true(world.call("get_grid").has_actor(cooper), "he is on the new grid")
	var in_tree: int = 0
	for node: Node in (f["main"] as Node).find_children("Cooper", "", true, false):
		in_tree += 1
	assert_eq(in_tree, 1, "one Cooper in the whole tree")
	await Flow.end(f, d)


# --- The real boot path -------------------------------------------------------------------------------------------------

func test_the_real_boot_path_decline_completes_through_mains_director() -> void:
	var f: Dictionary = await EncounterFixture.build(self, {"keep_main_director": true})
	assert_true(f["ok"], "fixture built with Main's own director")
	var d: EncounterDirector = (f["main"] as Node).get_encounter_director()
	assert_true(d != null, "Main installed the director")
	var c: EncounterController = d.get_controller()
	assert_true(c != null and not c.is_torn_down(), "the neighborhood load built the encounter")
	assert_eq(d.get_children().size(), 1, "one controller under Main's director")
	assert_true(f["emma"].has_talk_override(), "Emma's override is set by Main's director")
	assert_eq(TempCooper.find(f["world"]), f["cooper"], "one Cooper, the director's")
	var signals: Array = []
	d.encounter_completed.connect(func(id: String, outcome: String, tags: PackedStringArray) -> void:
		signals.append([id, outcome, Array(tags)]))
	var before: Dictionary = Flow.stats()
	EncounterFixture.press_e(f)
	assert_true(d.is_active(), "E on Emma started the encounter")
	var left: Array[String] = await EncounterFixture.drive_ui(self, f["ui"], [Flow.DECLINE] as Array[String],
			func() -> bool: return c.is_torn_down(), Flow.BUDGET_S)
	assert_eq(left, [] as Array[String], "the decline was picked")
	assert_eq(signals.size(), 1, "one completed signal through Main's director")
	assert_eq(signals[0][1] if signals.size() == 1 else "", "DECLINED", "DECLINED")
	assert_true(GameState.is_encounter_completed(Flow.ID), "recorded once")
	assert_eq(GameState.get_encounter(Flow.ID).get("outcome", ""), "DECLINED", "the recorded outcome")
	assert_eq(GameState.get_flag(Flow.FLAG), ["declined_politely"], "the tags flag is present")
	assert_eq(Flow.stats(), before, "no stat penalty for a decline")
	await EncounterFixture.wait_frames(self, 4)
	assert_eq(signals.size(), 1, "still one signal")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "no lock")
	assert_false(f["emma"].has_talk_override(), "Emma's override is cleared")
	await _assert_emma_talks_normally(f, "boot path")
	await Flow.end(f)


# --- The director after a failed swap ---------------------------------------------------------------------------------

func test_no_rebuild_after_a_failed_swap_when_the_encounter_is_completed() -> void:
	var s: Dictionary = await _engaged()
	var f: Dictionary = s["f"]
	var router: Node = f["router"]
	GameState.record_encounter(Flow.ID, "DECLINED")  # completed elsewhere meanwhile
	assert_true(router.load_registry(ROLLBACK_REGISTRY), "the rollback registry loads")
	assert_false(await EncounterFixture.go_to(self, router, "occupied_room", "start"), "the swap failed and rolled back")
	router.load_registry()
	await EncounterFixture.wait_frames(self, 10)
	var c: EncounterController = s["d"].get_controller()
	assert_true(c == null or c.is_torn_down(), "a completed encounter is not rebuilt after the rollback")
	assert_false(f["emma"].has_talk_override(), "Emma's override stays cleared")
	await Flow.end(f, s["d"])


# --- Known limit (documented, not repaired) ---------------------------------------------------------------------------

## KNOWN LIMIT. Emma's Interactable awaits the talk override (the controller's _on_talk coroutine, through
## NpcActor.play_dialogue). Freeing the controller (or the director that owns it) in the MIDDLE of the
## conversation, while Emma and her world persist, abandons that coroutine: the Interactable never leaves
## `_busy`, so E on Emma does nothing for the rest of the world's life. Main frees the director, Emma and
## the world together, so no real path reaches it today; it is recorded in docs/lanes/encounter.md. This test
## documents what happens, so a future change that repairs it must update the expectation on purpose.
func test_known_limit_freeing_the_controller_mid_conversation_leaves_emmas_interactable_busy() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	assert_true(f["ok"], "fixture built")
	var d: EncounterDirector = _director(f)
	assert_true(d.build_for_current_world(), "built")
	var emma: NpcActor = f["emma"]
	EncounterFixture.press_e(f)
	assert_true(await EncounterFixture.wait_until(self, func() -> bool: return f["ui"].is_dialogue_open() or f["ui"].is_choice_open(), 3.0),
			"the conversation is open")
	assert_true(emma.get_interactable().is_busy(), "Emma's Interactable is busy during the conversation")
	d.free()  # the director alone: Emma, her world and the UI persist
	assert_false(emma.has_talk_override(), "the override was cleared by the teardown")
	assert_false(emma.is_controlled(), "Emma was released")
	assert_eq(GameState.get_input_lock_reasons().has("encounter"), false, "no encounter lock")
	# The UI's own dialogue is still on screen, at the decision menu: the player can answer it to the end.
	assert_true(f["ui"].is_dialogue_open() or f["ui"].is_choice_open(), "the UI is still showing the conversation")
	var left: Array[String] = await EncounterFixture.drive_ui(self, f["ui"], [Flow.DECLINE] as Array[String],
			func() -> bool: return not f["ui"].is_dialogue_open() and not f["ui"].is_choice_open(), 4.0)
	assert_eq(left, [] as Array[String], "the decline pick closed it")
	assert_false(GameState.is_encounter_completed(Flow.ID), "nothing is recorded: the controller is gone")
	await EncounterFixture.wait_frames(self, 5)
	var busy: bool = emma.get_interactable().is_busy()
	assert_true(busy, "KNOWN LIMIT: the Interactable stays busy forever (E on Emma is dead)")
	EncounterFixture.press_e(f)
	assert_false(f["ui"].is_dialogue_open(), "KNOWN LIMIT: E on Emma opens nothing")
	await Flow.end(f)

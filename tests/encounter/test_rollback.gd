## encounter-emma-cooper T20: a scene swap in the middle of the encounter, FORCED to fail and roll back
## (the owner's checkpoint-2 requirement, design §9 "Scene change" and §10), and the same restoration
## after a successful swap. REAL controllers through the shared fixture (tests/encounter/
## encounter_fixture.gd) with a REAL EncounterDirector under the fixture's Main, a fresh router and UI.
##
## How the rollback is forced: the fixture router loads tests/encounter/rollback_scenes.json (the real
## neighborhood plus `occupied_room`, the router test's world whose start spawn is claimed by a node in
## its _ready, tests/fixtures/scenes/ready_occupied_spawn_world.tscn). `go_to("occupied_room", "start")`
## passes the router's up-front validation, swaps the worlds, and then the player's setup is refused, so
## the router frees the new world and RE-ADDS the old one (scene_router.gd "Rollback and NPCs"). The
## swap runs in the real order: Emma's tree_exiting tears the controller down (`scene_changed`, the
## router is transitioning), Cooper (a plain DogController) is released from the grid, the old world
## comes back, Emma re-registers herself (D-038), the router re-places the player and the puppy, and the
## CompanionKeeper puts Cooper back beside Emma one frame later. Recording that Cooper stayed off the grid
## is a FAILURE here, not a result.
##
## Acceptance (progress.md T20, the rollback and the router-swap lines) -> test:
##   swap mid-encounter, torn down, nothing recorded, everything restored
##        -> test_a_successful_swap_mid_encounter_restores_everything_and_records_nothing
##   forced failed swap, safe restoration: nothing recorded, no stat, no signal
##        -> test_forced_rollback_while_observing / _while_greeting / _with_a_checkpoint_menu_open
##   Emma back on the grid on her routine, not controlled, not stuck interacting
##        -> _assert_restored (grid, is_controlled, Interactable busy) + Flow.assert_routine_runs
##   Cooper back on the grid as her bound follower, not held
##        -> _assert_restored (has_actor, follow leader, is_held), test_companion_keeper_*
##   puppy placed and released, following the player; no "encounter" lock; swap partner restored
##        -> _assert_restored
##   the player able to move and to talk to Emma normally; camera back on the player at zoom 1
##        -> _assert_restored + _assert_encounter_starts_again
## GameState is restored by EncounterFixture.dispose. Every await has a frame or time budget. The
## push_error lines of the failed swap ("player setup failed") are expected.
extends "res://tests/test_case.gd"

const EncounterDirector := preload("res://scripts/encounter/encounter_director.gd")
const EncounterController := preload("res://scripts/encounter/encounter_controller.gd")
const EncounterFixture := preload("res://tests/encounter/encounter_fixture.gd")
const Flow := preload("res://tests/encounter/encounter_flow.gd")
const NpcCompanion := preload("res://scripts/npc/npc_companion.gd")
const CompanionKeeper := preload("res://scripts/npc/companion_keeper.gd")
const NpcActor := preload("res://scripts/npc/npc_actor.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

const ROLLBACK_REGISTRY: String = "res://tests/encounter/rollback_scenes.json"
const NO_LOCKS: PackedStringArray = []


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


## A real director under the fixture's Main, bound to the fixture's router, UI, NPC director, puppy.
func _director(f: Dictionary) -> EncounterDirector:
	var d: EncounterDirector = EncounterDirector.new()
	d.name = "EncounterDirector"
	d.router = f["router"]
	d.ui = f["ui"]
	d.npc_director = (f["main"] as Node).get_npc_director()
	d.puppy = f["puppy"]
	(f["main"] as Node).add_child(d)
	return d


## What the encounter engages with, per scenario. Returns {f, d, c, completions, before}.
func _engaged(scenario: String) -> Dictionary:
	var f: Dictionary = await EncounterFixture.build(self, {"dogs_tick": true})
	assert_true(f["ok"], scenario + ": fixture built")
	var d: EncounterDirector = _director(f)
	assert_true(d.build_for_current_world(), scenario + ": the director built the encounter")
	var c: EncounterController = d.get_controller()
	var completions: Array = []
	var reasons: Array[String] = []
	c.teardown_done.connect(func(reason: String) -> void: reasons.append(reason))
	d.encounter_completed.connect(func(id: String, outcome: String, tags: PackedStringArray) -> void:
		completions.append([id, outcome, Array(tags)]))
	var choice: String = Flow.WATCH if scenario == "observing" else Flow.GREET
	await Flow.start(self, f, c, choice, "OBSERVING" if scenario == "observing" else "GREETING")
	assert_false(c.is_torn_down(), scenario + ": the encounter is live")
	if scenario == "menu":
		assert_true(await Flow.walk_to_menu(self, f, c), "a checkpoint menu is open")
	# The old controller is freed by the director once it rebuilds: keep its id and its teardown reasons.
	return {"f": f, "d": d, "c": c, "old_id": c.get_instance_id(), "reasons": reasons,
			"completions": completions, "before": Flow.stats()}


## Forces the failed swap and waits for go_to to return. Returns go_to's result (false expected).
func _force_failed_swap(f: Dictionary) -> bool:
	var router: Node = f["router"]
	assert_true(router.load_registry(ROLLBACK_REGISTRY), "the rollback registry loads")
	# The helper returns the router's real bool (false expected: the swap fails and rolls back); only a
	# stall fails the test.
	var ok: bool = await EncounterFixture.go_to(self, router, "occupied_room", "start", 6.0)
	assert_true(router.load_registry(), "the shipped registry is back")
	return ok


## Everything a safe restoration leaves behind (acceptance of T20), checked once the rollback and the
## director's rebuild are over.
func _assert_restored(f: Dictionary, d: EncounterDirector, reasons: Array[String], completions: Array,
		before: Dictionary, emma_cell: Vector2i, label: String) -> void:
	var emma: NpcActor = f["emma"]
	var cooper: Node = f["cooper"]
	var puppy: Node = f["puppy"]
	var grid: WorldGrid = f["grid"]
	# The world is the old one, nothing was recorded, no signal.
	assert_true(f["router"].get_world() == f["world"], label + ": back in the old world")
	assert_eq(f["router"].get_current_scene_id(), "neighborhood", label + ": still the neighborhood")
	assert_eq(reasons, ["scene_changed"] as Array[String], label + ": the old controller tore down once, as Emma left the tree")
	assert_false(GameState.is_encounter_completed(Flow.ID), label + ": nothing recorded")
	assert_true(GameState.get_flag(Flow.FLAG) == null, label + ": no tags flag")
	assert_eq(Flow.stats(), before, label + ": no stat changed")
	assert_eq(completions.size(), 0, label + ": no completed signal")
	# Emma: on the grid at her cell, free, on her routine.
	assert_true(emma.is_placed() and grid.has_actor(emma), label + ": Emma is back on the grid")
	assert_eq(grid.get_cell(emma), emma_cell, label + ": at her cell")
	assert_false(emma.is_controlled(), label + ": Emma is not controlled")
	assert_false(emma.get_interactable().is_busy(), label + ": Emma is not stuck interacting")
	# Cooper: back on the grid as her bound follower, not held. (The strong requirement.)
	assert_true(is_instance_valid(cooper) and cooper.is_inside_tree(), label + ": Cooper is in the world")
	assert_true(cooper.get_mover().get_grid() == grid, label + ": COOPER IS BACK ON THE GRID (his grid)")
	assert_true(grid.has_actor(cooper), label + ": COOPER IS BACK ON THE GRID (registered)")
	assert_false(cooper.is_held(), label + ": Cooper is not held")
	assert_true(cooper.follow.is_bound(), label + ": Cooper is bound")
	assert_true(cooper.follow.get_leader() == emma.get_mover(), label + ": ... to Emma")
	assert_true(cooper.follow.is_follower_placed(), label + ": ... and placed")
	assert_true(WorldGrid.manhattan(grid.get_cell(cooper), grid.get_cell(emma)) <= cooper.follow.leash_max,
			label + ": ... within his leash of Emma")
	assert_eq(NpcCompanion.find(f["world"], "Cooper"), cooper, label + ": still exactly one Cooper")
	assert_eq(_cooper_count(f["world"]), 1, label + ": one Cooper node")
	assert_eq(cooper.get_node(CompanionKeeper.NODE_NAME).get_errors(), PackedStringArray(), label + ": no keeper error")
	# The puppy: placed, released, following the player. The player's swap partner is back.
	assert_true(puppy.get_mover().get_grid() == grid and grid.has_actor(puppy), label + ": the puppy is on the grid")
	assert_false(puppy.is_held(), label + ": the puppy is not held")
	assert_true(puppy.follow.is_bound() and puppy.follow.get_leader() == f["player_mover"],
			label + ": the puppy follows the player")
	assert_true(f["player_mover"].swap_partner == puppy.get_mover(), label + ": the swap partner is restored")
	assert_true(grid.has_actor(f["player"]), label + ": the player is on the grid")
	# Locks, camera.
	assert_false(GameState.get_input_lock_reasons().has("encounter"), label + ": no encounter lock")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, label + ": no lock at all")
	assert_true(Flow.camera_on_player(f), label + ": the camera is on the player at zoom 1")
	assert_eq(d.get_errors(), PackedStringArray(), label + ": the director reported nothing")


func _cooper_count(world: Node) -> int:
	var n: int = 0
	for child: Node in world.get_node("Actors").get_children():
		if child.name.begins_with("Cooper") and not child.is_queued_for_deletion():
			n += 1
	return n


## The player steps for real, E on Emma starts the encounter again from AVAILABLE and a decline ends it.
func _assert_encounter_starts_again(f: Dictionary, d: EncounterDirector, old_id: int,
		completions: Array, label: String) -> void:
	var fresh: EncounterController = d.get_controller()
	assert_true(fresh != null and fresh.get_instance_id() != old_id, label + ": a NEW controller exists")
	assert_false(fresh.is_torn_down(), label + ": ... and it is live")
	assert_eq(fresh.get_phase_name(), "AVAILABLE", label + ": ... in AVAILABLE")
	assert_true(f["emma"].has_talk_override(), label + ": Emma's talk override is back")
	assert_true(await _player_can_step(f), label + ": the player can take a real step")
	EncounterFixture.press_e(f)
	assert_true(d.is_active(), label + ": E on Emma starts the encounter again")
	var left: Array[String] = await EncounterFixture.drive_ui(self, f["ui"], [Flow.DECLINE] as Array[String],
			func() -> bool: return fresh.is_torn_down(), Flow.BUDGET_S)
	assert_eq(left, [] as Array[String], label + ": the decline pick was used")
	assert_eq(completions.size(), 1, label + ": completed once, after the restart")
	assert_eq(GameState.get_encounter(Flow.ID).get("outcome", ""), "DECLINED", label + ": recorded as DECLINED")
	assert_false(f["emma"].has_talk_override(), label + ": the override is cleared on completion")


func _player_can_step(f: Dictionary) -> bool:
	for dir: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		if await EncounterFixture.step_player(f, dir):
			return true
	return false


## The whole forced-rollback check for one scenario.
func _check_rollback(scenario: String) -> void:
	var s: Dictionary = await _engaged(scenario)
	var f: Dictionary = s["f"]
	var d: EncounterDirector = s["d"]
	var old: EncounterController = s["c"]
	var old_id: int = s["old_id"]
	var emma_cell: Vector2i = Flow.cell(f["emma"])
	if scenario == "menu":
		assert_true(Flow.menu_open(f), "the menu is open during the swap")
	assert_false(await _force_failed_swap(f), scenario + ": the swap failed after the new world was added")
	assert_true(old.is_torn_down(), scenario + ": the controller is torn down as soon as go_to returns")
	assert_eq(old.get_teardown_reason(), "scene_changed")
	assert_eq(GameState.get_input_lock_reasons().has("encounter"), false, scenario + ": no encounter lock right away")
	# The director waits for the router and rebuilds; the keeper re-registers Cooper a frame after the re-entry.
	assert_true(await EncounterFixture.wait_until(self, func() -> bool:
			return d.get_controller() != null and d.get_controller().get_instance_id() != old_id and f["cooper"].get_mover().get_grid() != null, 3.0),
			scenario + ": the encounter was rebuilt and Cooper is back on the grid")
	if scenario == "menu":
		# The teardown closed the checkpoint menu itself (it used to stay open until answered, with its input
		# lock): nothing to dismiss, and no UI lock left.
		assert_true(await EncounterFixture.wait_until(self, func() -> bool: return not Flow.menu_open(f), 2.0),
				"the menu was closed by the teardown")
		assert_eq(GameState.get_input_lock_reasons().has("choice"), false, "no choice lock is left")
	await _assert_restored(f, d, s["reasons"], s["completions"], s["before"], emma_cell, scenario)
	await Flow.assert_routine_runs(self, f, scenario)
	await _assert_encounter_starts_again(f, d, old_id, s["completions"], scenario)
	await Flow.end(f, d)


func test_forced_rollback_while_observing() -> void:
	await _check_rollback("observing")


func test_forced_rollback_while_greeting() -> void:
	await _check_rollback("greeting")


func test_forced_rollback_with_a_checkpoint_menu_open() -> void:
	await _check_rollback("menu")


func test_a_successful_swap_mid_encounter_restores_everything_and_records_nothing() -> void:
	var s: Dictionary = await _engaged("greeting")
	var f: Dictionary = s["f"]
	var d: EncounterDirector = s["d"]
	var old_id: int = s["old_id"]
	var router: Node = f["router"]
	var old_world: Node = f["world"]
	assert_true(await EncounterFixture.go_to(self, router, "house", "from_outside"), "walked home mid-encounter")
	assert_eq(s["reasons"], ["scene_changed"] as Array[String], "the swap tore it down, once")
	assert_false(GameState.is_encounter_completed(Flow.ID), "nothing recorded")
	assert_true(GameState.get_flag(Flow.FLAG) == null, "no tags flag")
	assert_eq(Flow.stats(), s["before"], "no stat changed")
	assert_eq((s["completions"] as Array).size(), 0, "no completed signal")
	await EncounterFixture.wait_frames(self, 4)  # the director waits for the swap to end, then sees a new world
	assert_true(d.get_controller() == null, "no controller in the house (nothing rebuilt after a successful swap)")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "no lock at all")
	assert_false(f["puppy"].is_held(), "the puppy is not held")
	assert_true(f["puppy"].follow.is_bound() and f["puppy"].follow.get_leader() == f["player_mover"], "the puppy follows the player")
	assert_true(f["player_mover"].swap_partner == f["puppy"].get_mover(), "the swap partner is restored")
	assert_true(Flow.camera_on_player(f), "the camera is on the player at zoom 1")
	assert_true(await _player_can_step(f), "the player steps in the house")
	assert_false(is_instance_valid(f["emma"]) and f["emma"].is_inside_tree(), "Emma left with her world")
	# Back outside: a fresh world, exactly one Cooper, a fresh controller, the encounter starts again.
	assert_true(await EncounterFixture.go_to(self, router, "neighborhood", "from_house"), "went outside again")
	var world: Node = router.get_world()
	assert_true(world != old_world, "a new neighborhood")
	assert_eq(_cooper_count(world), 1, "exactly one Cooper in it")
	var fresh: EncounterController = d.get_controller()
	assert_true(fresh != null and fresh.get_instance_id() != old_id and not fresh.is_torn_down(), "a fresh live controller")
	await EncounterFixture.wait_frames(self, 2)
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "still no lock")
	await Flow.end(f, d)


# --- The CompanionKeeper on its own -------------------------------------------------------------------------------

func test_companion_keeper_is_idempotent_and_never_errors_when_emma_or_cooper_is_freed() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	assert_true(f["ok"], "fixture built")
	var cooper: Node = f["cooper"]
	var keeper: Node = cooper.get_node_or_null(CompanionKeeper.NODE_NAME)
	assert_true(keeper != null, "NpcCompanion.spawn attached a keeper")
	assert_true(CompanionKeeper.attach(cooper, f["emma"]) == keeper, "attach again returns the same keeper")
	assert_eq(cooper.get_children().filter(func(n: Node) -> bool: return n.get_script() == CompanionKeeper).size(), 1,
			"one keeper")
	# Re-entering while already on a grid changes nothing.
	var grid: WorldGrid = f["grid"]
	var cell: Vector2i = grid.get_cell(cooper)
	var parent: Node = cooper.get_parent()
	cooper.get_mover().place(cell)  # still on the grid
	keeper.call("_restore")
	await EncounterFixture.wait_frames(self, 2)
	assert_eq(grid.get_cell(cooper), cell, "an idempotent restore leaves him where he is")
	# Emma freed while Cooper is off the grid: no error, no crash, he stays off.
	parent.remove_child(cooper)
	assert_false(grid.has_actor(cooper), "off the grid outside the tree")
	f["emma"].free()
	parent.add_child(cooper)
	await EncounterFixture.wait_frames(self, 3)
	assert_eq(keeper.get_errors(), PackedStringArray(), "no error when Emma is gone")
	# Cooper freed right after re-entering: the deferred call never runs on a freed node.
	parent.remove_child(cooper)
	parent.add_child(cooper)
	cooper.free()
	await EncounterFixture.wait_frames(self, 3)
	await Flow.end(f)

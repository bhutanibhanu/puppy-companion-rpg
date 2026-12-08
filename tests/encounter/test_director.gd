## encounter-emma-cooper T17: the EncounterDirector (scripts/encounter/encounter_director.gd) with
## REAL controllers through the shared fixture (tests/encounter/encounter_fixture.gd). The fixture's
## Main already ran with a fresh router and UI, so each test creates a director, injects the fixture's
## router, ui, NpcDirector and puppy, and adds it under the fixture's Main. Covered: the build (one
## controller under the director, one Cooper, Emma's override), a real swap out and back, a completed
## encounter building nothing, the one-frame Emma retry (a stub NpcDirector), Q and Space (right states
## only, handled flags, locks), another router's swap ignored, the completed signal forwarded once with
## a consistent state, a cancelled conversation rebuilt, and teardown when the director leaves the tree.
## GameState is restored by EncounterFixture.dispose. Every await has a frame or time budget. The
## push_error lines of the "Emma never appears" test are expected.
extends "res://tests/test_case.gd"

const EncounterDirector := preload("res://scripts/encounter/encounter_director.gd")
const EncounterController := preload("res://scripts/encounter/encounter_controller.gd")
const EncounterSession := preload("res://scripts/encounter/encounter_session.gd")
const EncounterFixture := preload("res://tests/encounter/encounter_fixture.gd")
const NpcCompanion := preload("res://scripts/npc/npc_companion.gd")
const SceneRouterScript := preload("res://scripts/core/scene_router.gd")
const EncounterDB := preload("res://scripts/encounter/encounter_db.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")

const ID: String = "emma_cooper"
const DECLINE: String = "No thanks, let's give them space"
const WATCH: String = "Let's just watch from a distance"
const BUDGET_S: float = 12.0
const NO_LOCKS: PackedStringArray = []


## A stand-in NpcDirector: get_npc returns null until the `misses`-th call has passed.
class StubNpcDirector extends Node:
	var emma: Node = null
	var misses: int = 1
	var calls: int = 0

	func get_npc(_id: String) -> Node:
		calls += 1
		return null if calls <= misses else emma


## A stand-in router: the real world, but no player, so the controller's setup fails after Cooper spawned.
class StubRouter extends Node:
	var world: Node = null

	func get_world() -> Node:
		return world

	func get_player() -> Node:
		return null

	func is_transitioning() -> bool:
		return false


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _director(f: Dictionary, extra: Dictionary = {}, attach: bool = true) -> EncounterDirector:
	var d: EncounterDirector = EncounterDirector.new()
	d.name = "EncounterDirector"
	d.router = f["router"]
	d.ui = f["ui"]
	d.npc_director = (f["main"] as Node).get_npc_director()
	d.puppy = f["puppy"]
	for key: String in extra:
		d.set(key, extra[key])
	if attach:
		(f["main"] as Node).add_child(d)
	return d


func _end(f: Dictionary, d: Node = null) -> void:
	if d != null and is_instance_valid(d):
		d.free()
	await EncounterFixture.dispose(f)


func _action(name: String, pressed: bool = true) -> InputEventAction:
	var ev: InputEventAction = InputEventAction.new()
	ev.action = name
	ev.pressed = pressed
	return ev


func _handled_after(d: EncounterDirector, ev: InputEvent) -> bool:
	# push_input resets the flag at its start; emulate that with a viewport push of a no-op event.
	var vp: Viewport = d.get_viewport()
	vp.push_input(_action("ui_noop_probe", false), false)
	d._unhandled_input(ev)
	return vp.is_input_handled()


func _cooper_count(world: Node) -> int:
	var n: int = 0
	for child: Node in world.get_node("Actors").get_children():
		if child.name.begins_with("Cooper") and not child.is_queued_for_deletion():
			n += 1
	return n


func _wait_controller(d: EncounterDirector, budget_s: float = 3.0) -> bool:
	return await EncounterFixture.wait_until(self, func() -> bool: return d.get_controller() != null, budget_s)


# --- Building ----------------------------------------------------------------------------------

func test_build_makes_one_controller_under_the_director_with_one_cooper() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	assert_true(f["ok"], "fixture built")
	var d: EncounterDirector = _director(f)
	assert_true(d.get_controller() == null, "nothing before a build")
	assert_false(d.is_active(), "not active without a controller")
	assert_true(d.build_for_current_world(), "built")
	var c: EncounterController = d.get_controller()
	assert_true(c != null, "a controller exists")
	assert_eq(c.get_parent(), d, "the controller is a child of the director")
	assert_false(f["world"].is_ancestor_of(c), "...never under the world")
	assert_eq(_cooper_count(f["world"]), 1, "one Cooper")
	assert_eq(NpcCompanion.find(f["world"], "Cooper"), f["cooper"], "the fixture's Cooper is the one")
	assert_eq(f["emma"].get_companion(), f["cooper"], "...and he is Emma's companion")
	assert_true(f["emma"].has_talk_override(), "Emma's talk override is set")
	assert_true(d.build_for_current_world(), "a second build is a no-op")
	assert_eq(d.get_controller(), c, "still the same controller")
	assert_eq(d.get_children().size(), 1, "one controller child")
	assert_eq(_cooper_count(f["world"]), 1, "still one Cooper")
	assert_false(d.is_active(), "not active before the conversation")
	assert_eq(d.get_errors(), PackedStringArray(), "no errors")
	await _end(f, d)


func test_a_real_swap_out_and_back_builds_a_fresh_controller_each_entry() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var router: Node = f["router"]
	var d: EncounterDirector = _director(f)
	assert_true(d.build_for_current_world(), "built in the fixture's world")
	var first: EncounterController = d.get_controller()
	var first_world: Node = f["world"]
	var first_id: int = first.get_instance_id()
	assert_true(await EncounterFixture.go_to(self, router, "house", "from_outside"), "went home")
	assert_true(await EncounterFixture.wait_until(self, func() -> bool: return not is_instance_id_valid(first_id), 3.0),
			"the old controller was freed on the swap")
	assert_true(d.get_controller() == null, "no controller in the house")
	assert_true(await EncounterFixture.go_to(self, router, "neighborhood", "from_house"), "went outside again")
	var world: Node = router.get_world()
	assert_true(world != first_world, "a new world")
	var second: EncounterController = d.get_controller()
	assert_true(second != null, "a controller for the new world")
	if second != null:
		assert_eq(second.get_parent(), d, "under the director")
		assert_false(world.is_ancestor_of(second), "not under the world")
	assert_eq(d.get_children().size(), 1, "exactly one controller")
	assert_eq(_cooper_count(world), 1, "one Cooper in the new world")
	var emma: Node = (f["main"] as Node).get_npc_director().get_npc("emma")
	assert_true(emma != null and emma.has_talk_override(), "the new Emma has the override")
	assert_false(d.is_active(), "not active until E")
	assert_eq(d.get_errors(), PackedStringArray(), "no errors")
	await _end(f, d)


func test_completed_encounter_builds_nothing() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var world: Node = f["world"]
	var cooper: Node = f["cooper"]
	assert_true(NpcCompanion.find(world, "Cooper") == cooper, "Cooper is there before")
	assert_true(GameState.record_encounter(ID, "DECLINED"), "recorded as completed")
	var d: EncounterDirector = _director(f)
	assert_false(d.build_for_current_world(), "nothing built")
	assert_true(d.get_controller() == null, "no controller")
	assert_eq(d.get_children().size(), 0, "no controller node")
	assert_true(NpcCompanion.find(world, "Cooper") == cooper, "Cooper stays: he is Emma's, not the encounter's")
	assert_eq(_cooper_count(world), 1, "...and there is still exactly one")
	assert_false(f["emma"].has_talk_override(), "no override")
	await EncounterFixture.wait_frames(self, 3)
	assert_true(d.get_controller() == null, "still none after frames")
	await _end(f, d)


func test_a_completed_encounter_builds_nothing_on_a_real_swap_either() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var router: Node = f["router"]
	var d: EncounterDirector = _director(f)
	assert_true(GameState.record_encounter(ID, "CALM_OBSERVATION"), "recorded")
	assert_true(await EncounterFixture.go_to(self, router, "house", "from_outside"), "went home")
	assert_true(await EncounterFixture.go_to(self, router, "neighborhood", "from_house"), "went outside")
	assert_true(d.get_controller() == null, "no controller")
	var emma: Node = (f["main"] as Node).get_npc_director().get_npc("emma")
	assert_true(emma != null and not emma.has_talk_override(), "Emma talks normally")
	var cooper: Node = emma.get_companion() if emma != null else null
	assert_true(cooper != null, "Cooper is in the new world with Emma, after completion and re-entry")
	assert_eq(_cooper_count(router.get_world()), 1, "exactly one")
	if cooper != null:
		assert_true(cooper.get_mover().get_grid() != null, "on the grid")
		assert_eq(cooper.follow.get_leader(), emma.get_mover(), "following Emma")
	await _end(f, d)


func test_emma_found_on_the_next_frame_still_builds() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var stub: StubNpcDirector = StubNpcDirector.new()
	stub.emma = f["emma"]
	stub.misses = 1
	(f["main"] as Node).add_child(stub)
	var d: EncounterDirector = _director(f, {"npc_director": stub})
	assert_false(d.build_for_current_world(), "Emma is not there yet: false now")
	assert_true(d.get_controller() == null, "no controller yet")
	assert_true(await _wait_controller(d), "the retry built one on the next frame")
	assert_eq(stub.calls, 2, "looked twice")
	assert_true(f["emma"].has_talk_override(), "override set")
	assert_eq(_cooper_count(f["world"]), 1, "one Cooper")
	assert_eq(d.get_errors(), PackedStringArray(), "no errors")
	stub.free()
	await _end(f, d)


func test_emma_that_never_appears_retries_once_and_builds_nothing() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var stub: StubNpcDirector = StubNpcDirector.new()
	stub.emma = f["emma"]
	stub.misses = 99
	(f["main"] as Node).add_child(stub)
	var d: EncounterDirector = _director(f, {"npc_director": stub})
	assert_false(d.build_for_current_world())
	await EncounterFixture.wait_frames(self, 5)
	assert_eq(stub.calls, 2, "one retry only")
	assert_true(d.get_controller() == null, "no controller")
	assert_eq(d.get_errors().size(), 1, "one error kept")
	stub.free()
	await _end(f, d)


func _read_json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path)) as Dictionary


func test_invalid_encounter_data_builds_no_controller_and_the_director_never_spawns_a_cooper() -> void:
	for scenario: String in ["tuning", "everything"]:
		var f: Dictionary = await EncounterFixture.build(self)
		(NpcCompanion.find(f["world"], "Cooper") as Node).free()  # no Cooper at all before the build (he is the npc lane's to spawn)
		assert_eq(_cooper_count(f["world"]), 0, scenario + ": no Cooper before")
		var bad: EncounterDB
		if scenario == "tuning":
			var tuning: Dictionary = _read_json(EncounterDB.DEFAULT_TUNING)
			tuning["zones"] = "not a table"
			bad = EncounterDB.from_data(_read_json(EncounterDB.DEFAULT_ENCOUNTER), tuning, "bad.json")
		else:
			bad = EncounterDB.from_data([], 5, "bad.json")
		assert_false(bad.is_valid(), scenario + ": the injected data is invalid")
		var d: EncounterDirector = _director(f, {"db": bad})
		assert_false(d.build_for_current_world(), scenario + ": no build")
		await EncounterFixture.wait_frames(self, 3)  # a retry, if any, would have run
		assert_eq(_cooper_count(f["world"]), 0, scenario + ": NO Cooper was spawned")
		assert_true(d.get_controller() == null, scenario + ": no controller")
		assert_eq(d.get_children().size(), 0, scenario + ": no controller node")
		assert_false(f["emma"].has_talk_override(), scenario + ": Emma's override is untouched")
		assert_true(d.get_errors().size() >= 1, scenario + ": an error was recorded")
		assert_true(" ".join(d.get_errors()).contains("not valid"), scenario + ": the error says the data is not valid")
		await _end(f, d)


func test_a_setup_failure_leaves_emmas_cooper_alone() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var grid: WorldGrid = f["grid"]
	var cooper: Node = f["cooper"]
	var cooper_cell: Vector2i = (cooper.call("get_mover") as GridMover).cell
	var stub: StubRouter = StubRouter.new()
	stub.world = f["world"]
	(f["main"] as Node).add_child(stub)
	var d: EncounterDirector = _director(f, {"router": stub})
	assert_false(d.build_for_current_world(), "setup failed, so no build")
	assert_eq(_cooper_count(f["world"]), 1, "Cooper is Emma's: the failed build does not free him")
	assert_true(NpcCompanion.find(f["world"], "Cooper") == cooper, "the same dog")
	assert_true(grid.has_actor(cooper), "still on the grid")
	assert_eq((cooper.call("get_mover") as GridMover).cell, cooper_cell, "and where he was")
	assert_true(d.get_controller() == null, "no controller")
	assert_eq(d.get_children().size(), 0, "no controller node left under the director")
	assert_true(d.get_errors().size() >= 1, "an error was recorded")
	stub.free()
	await _end(f, d)


func test_an_emma_without_a_companion_builds_no_encounter_and_says_so() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	(f["cooper"] as Node).free()  # the dog is gone: get_companion() is null
	assert_true(f["emma"].get_companion() == null, "Emma reports no companion")
	var d: EncounterDirector = _director(f)
	assert_false(d.build_for_current_world(), "nothing built")
	assert_true(d.get_controller() == null, "no controller")
	assert_false(f["emma"].has_talk_override(), "no override")
	assert_eq(d.get_errors().size(), 1, "one error")
	assert_true(" ".join(d.get_errors()).contains("no companion"), "it says Emma has no companion")
	assert_eq(_cooper_count(f["world"]), 0, "the director spawned nobody")
	await _end(f, d)

func test_a_setup_failure_leaves_a_cooper_that_already_existed() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var existing: Node = f["cooper"]
	var stub: StubRouter = StubRouter.new()
	stub.world = f["world"]
	(f["main"] as Node).add_child(stub)
	var d: EncounterDirector = _director(f, {"router": stub})
	assert_false(d.build_for_current_world(), "setup failed, so no build")
	assert_true(is_instance_valid(existing) and not existing.is_queued_for_deletion(), "the existing Cooper stays")
	assert_eq(_cooper_count(f["world"]), 1)
	assert_true(d.get_controller() == null, "no controller")
	stub.free()
	await _end(f, d)


func test_the_npc_director_and_puppy_default_to_the_parents() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var d: EncounterDirector = EncounterDirector.new()
	d.router = f["router"]
	d.ui = f["ui"]  # npc_director and puppy stay null: Main supplies them
	(f["main"] as Node).add_child(d)
	assert_true(d.build_for_current_world(), "built from Main's NpcDirector and puppy")
	assert_true(d.get_controller() != null)
	await _end(f, d)


func test_another_routers_swap_is_ignored() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var d: EncounterDirector = _director(f)
	assert_true(d.build_for_current_world())
	var c: EncounterController = d.get_controller()
	var other: SceneRouterScript = SceneRouterScript.new()
	_tree().root.add_child(other)
	assert_false(other.is_transitioning())
	assert_false(f["router"].is_transitioning())
	Events.scene_changed.emit("house")  # nobody is transitioning: not ours
	Events.scene_changed.emit("neighborhood")
	assert_eq(d.get_controller(), c, "the same controller: nothing freed, nothing rebuilt")
	assert_false(c.is_torn_down(), "the controller did not tear down")
	assert_eq(d.get_children().size(), 1)
	other.free()
	await _end(f, d)


# --- Input -------------------------------------------------------------------------------------

func test_q_near_shows_a_toast_emits_once_and_sets_observed_first() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var ui: Node = f["ui"]
	var d: EncounterDirector = _director(f)
	assert_true(d.build_for_current_world())
	var c: EncounterController = d.get_controller()
	var seen: Array[int] = []
	var on_observe: Callable = func() -> void: seen.append(1)
	Events.observe_requested.connect(on_observe)
	var before: Dictionary = GameState.to_dict()
	assert_false(c.get_session().get_history()["observed_before_decision"])
	assert_true(c.is_observing_allowed(), "Emma and Cooper are near")
	assert_true(_handled_after(d, _action("observe")), "Q was handled")
	Events.observe_requested.disconnect(on_observe)
	assert_eq(seen.size(), 1, "observe_requested once")
	assert_true(ui.is_toast_visible(), "a toast")
	assert_eq(ui.get_toast_text(), " ".join(c.observe_lines()), "the toast is the observation lines")
	assert_false(ui.get_toast_text().is_empty())
	assert_true(c.get_session().get_history()["observed_before_decision"], "observed before the decision")
	assert_eq(GameState.to_dict(), before, "Q changed no state")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "no lock")
	await _end(f, d)


func test_q_far_from_emma_does_nothing_and_is_not_handled() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var ui: Node = f["ui"]
	var d: EncounterDirector = _director(f)
	assert_true(d.build_for_current_world())
	var c: EncounterController = d.get_controller()
	assert_true(f["player_mover"].place(Vector2i(2, 16), Vector2i.RIGHT), "the player stands far away")
	assert_false(c.is_observing_allowed(), "out of observe range")
	var seen: Array[int] = []
	var on_observe: Callable = func() -> void: seen.append(1)
	Events.observe_requested.connect(on_observe)
	assert_false(_handled_after(d, _action("observe")), "not handled")
	Events.observe_requested.disconnect(on_observe)
	assert_eq(seen.size(), 0, "no event")
	assert_false(ui.is_toast_visible(), "no toast")
	assert_false(c.get_session().get_history()["observed_before_decision"], "no fact recorded")
	await _end(f, d)


func test_q_and_space_without_a_controller_do_nothing() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var d: EncounterDirector = _director(f)  # nothing built
	assert_false(_handled_after(d, _action("observe")))
	assert_false(_handled_after(d, _action("actions")))
	assert_false(f["ui"].is_toast_visible())
	assert_false(f["ui"].is_choice_open())
	await _end(f, d)


func test_space_before_the_conversation_does_nothing() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var d: EncounterDirector = _director(f)
	assert_true(d.build_for_current_world())
	assert_false(_handled_after(d, _action("actions")), "AVAILABLE: Space is not handled")
	assert_false(f["ui"].is_choice_open(), "no menu")
	await _end(f, d)


func test_echo_and_release_events_are_ignored() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var d: EncounterDirector = _director(f)
	assert_true(d.build_for_current_world())
	var echo: InputEventKey = InputEventKey.new()
	echo.physical_keycode = KEY_Q
	echo.pressed = true
	echo.echo = true
	assert_false(_handled_after(d, echo), "an echo is ignored")
	assert_false(_handled_after(d, _action("observe", false)), "a release is ignored")
	assert_false(f["ui"].is_toast_visible())
	await _end(f, d)


func test_in_observing_q_toasts_without_the_fact_and_space_opens_the_menu() -> void:
	var f: Dictionary = await EncounterFixture.build(self, {"dogs_tick": true})
	var ui: Node = f["ui"]
	var d: EncounterDirector = _director(f)
	assert_true(d.build_for_current_world())
	var c: EncounterController = d.get_controller()
	EncounterFixture.press_e(f)
	assert_true(d.is_active(), "active from the conversation on")
	var left: Array[String] = await EncounterFixture.drive_ui(self, ui, [WATCH] as Array[String],
			func() -> bool: return c.get_phase_name() == "OBSERVING", BUDGET_S)
	assert_eq(left, [] as Array[String], "the watch pick was used")
	assert_true(await EncounterFixture.wait_until(self, func() -> bool:
			return not c.is_busy() and not GameState.is_input_locked(), 6.0), "staging finished, controls free")
	assert_eq(c.get_phase_name(), "OBSERVING")
	assert_true(d.is_active(), "active while observing")
	assert_false(c.get_session().get_history()["observed_before_decision"], "decided long ago")
	var seen: Array[int] = []
	var on_observe: Callable = func() -> void: seen.append(1)
	Events.observe_requested.connect(on_observe)
	assert_true(_handled_after(d, _action("observe")), "Q handled in OBSERVING")
	Events.observe_requested.disconnect(on_observe)
	assert_eq(seen.size(), 1, "event once")
	assert_false(ui.get_toast_text().is_empty(), "toast shown")
	assert_false(c.get_session().get_history()["observed_before_decision"], "too late to set the fact")
	assert_false(ui.is_choice_open())
	assert_true(_handled_after(d, _action("actions")), "Space handled in OBSERVING")
	assert_true(ui.is_choice_open(), "the menu is open")
	await EncounterFixture.wait_frames(self, 2)
	assert_false(_handled_after(d, _action("actions")), "Space again while it is open: not handled")
	await _end(f, d)


func test_keys_do_nothing_while_input_is_locked() -> void:
	var f: Dictionary = await EncounterFixture.build(self, {"dogs_tick": true})
	var ui: Node = f["ui"]
	var d: EncounterDirector = _director(f)
	assert_true(d.build_for_current_world())
	var c: EncounterController = d.get_controller()
	GameState.push_input_lock("director_test")
	assert_true(GameState.is_input_locked())
	var seen: Array[int] = []
	var on_observe: Callable = func() -> void: seen.append(1)
	Events.observe_requested.connect(on_observe)
	assert_false(_handled_after(d, _action("observe")), "Q locked")
	assert_false(_handled_after(d, _action("actions")), "Space locked")
	Events.observe_requested.disconnect(on_observe)
	assert_eq(seen.size(), 0, "no event")
	assert_false(ui.is_toast_visible(), "no toast")
	assert_false(c.get_session().get_history()["observed_before_decision"], "no fact recorded")
	GameState.pop_input_lock("director_test")
	assert_true(_handled_after(d, _action("observe")), "unlocked: Q works again")
	await _end(f, d)


func test_a_real_input_event_reaches_the_director() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var d: EncounterDirector = _director(f)
	assert_true(d.build_for_current_world())
	var seen: Array[int] = []
	var on_observe: Callable = func() -> void: seen.append(1)
	Events.observe_requested.connect(on_observe)
	Input.parse_input_event(_action("observe"))
	await EncounterFixture.wait_frames(self, 2)
	Input.parse_input_event(_action("observe", false))
	await EncounterFixture.wait_frames(self, 1)
	Events.observe_requested.disconnect(on_observe)
	assert_eq(seen.size(), 1, "one Q press reached the director through the real input path")
	assert_false(f["ui"].get_toast_text().is_empty(), "toast shown")
	await _end(f, d)


# --- Completion, cancellation, teardown --------------------------------------------------------

func test_completion_is_forwarded_once_with_a_consistent_state() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var ui: Node = f["ui"]
	var d: EncounterDirector = _director(f)
	assert_true(d.build_for_current_world())
	var c: EncounterController = d.get_controller()
	var seen: Array[Dictionary] = []
	d.encounter_completed.connect(func(id: String, outcome: String, tags: PackedStringArray) -> void:
		seen.append({
			"id": id, "outcome": outcome, "tags": tags,
			"recorded": GameState.is_encounter_completed(id),
			"record_outcome": GameState.get_encounter(id).get("outcome", ""),
			"flag": GameState.get_flag("encounter.emma_cooper.tags"),
		}))
	EncounterFixture.press_e(f)
	assert_true(d.is_active(), "active during the encounter")
	var left: Array[String] = await EncounterFixture.drive_ui(self, ui, [DECLINE] as Array[String],
			func() -> bool: return c.is_torn_down())
	assert_eq(left, [] as Array[String], "the decline was used")
	assert_eq(c.get_teardown_reason(), "completed")
	assert_eq(seen.size(), 1, "forwarded exactly once")
	if seen.size() == 1:
		assert_eq(seen[0]["id"], ID)
		assert_eq(seen[0]["outcome"], "DECLINED")
		assert_eq(Array(seen[0]["tags"]), ["declined_politely"])
		assert_true(seen[0]["recorded"], "recorded inside the handler")
		assert_eq(seen[0]["record_outcome"], "DECLINED")
		assert_eq(seen[0]["flag"], ["declined_politely"], "the tags flag was set inside the handler")
	assert_false(d.is_active(), "not active after completion")
	await EncounterFixture.wait_frames(self, 4)
	assert_eq(seen.size(), 1, "still once")
	assert_eq(d.get_controller(), c, "a completed encounter is not rebuilt")
	assert_eq(d.get_children().size(), 1, "no second controller")
	assert_false(f["emma"].has_talk_override(), "no override left")
	await _end(f, d)


func test_a_cancelled_conversation_rebuilds_a_working_controller() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var ui: Node = f["ui"]
	var d: EncounterDirector = _director(f)
	assert_true(d.build_for_current_world())
	var first: EncounterController = d.get_controller()
	var seen: Array[int] = []
	d.encounter_completed.connect(func(_id: String, _o: String, _t: PackedStringArray) -> void: seen.append(1))
	EncounterFixture.press_e(f)
	await EncounterFixture.drive_ui(self, ui, [], func() -> bool: return ui.is_choice_open())
	assert_true(ui.is_choice_open(), "the decision menu is open")
	var first_id: int = first.get_instance_id()
	# Interrupt the talk the way a closing UI does: it leaves the tree (and comes back, still the
	# fixture's UI), so the trail has no decision and the controller cancels itself.
	var parent: Node = ui.get_parent()
	parent.remove_child(ui)
	parent.add_child(ui)
	assert_true(await EncounterFixture.wait_until(self, func() -> bool: return not is_instance_id_valid(first_id), 3.0),
			"the cancelled controller was replaced")
	assert_false(GameState.is_encounter_completed(ID), "nothing recorded")
	assert_true(await EncounterFixture.wait_until(self, func() -> bool:
			return d.get_controller() != null and d.get_controller().get_instance_id() != first_id, 3.0), "rebuilt")
	var second: EncounterController = d.get_controller()
	assert_eq(second.get_parent(), d)
	assert_false(second.is_torn_down(), "a live controller")
	assert_true(f["emma"].has_talk_override(), "Emma's override is back")
	assert_false(f["emma"].is_controlled(), "Emma is free")
	assert_eq(_cooper_count(f["world"]), 1, "still one Cooper")
	assert_eq(seen.size(), 0, "no completion signal for a cancellation")
	# A second E works end to end.
	await EncounterFixture.wait_frames(self, 2)
	EncounterFixture.press_e(f)
	assert_true(d.is_active(), "the second E started the encounter")
	var left: Array[String] = await EncounterFixture.drive_ui(self, ui, [DECLINE] as Array[String],
			func() -> bool: return second.is_torn_down())
	assert_eq(left, [] as Array[String], "decline used")
	assert_eq(seen.size(), 1, "completed once")
	assert_eq(GameState.get_encounter(ID).get("outcome"), "DECLINED")
	await EncounterFixture.wait_frames(self, 4)
	assert_eq(d.get_controller(), second, "no rebuild after completion")
	await _end(f, d)


## scene_changed and world_detached DO rebuild when the world and Emma survive (a rolled-back swap, T20):
## see tests/encounter/test_rollback.gd and test_cleanup.gd.
func test_other_teardown_reasons_do_not_rebuild() -> void:
	for reason: String in ["world_freed", "controller_freed"]:
		var f: Dictionary = await EncounterFixture.build(self)
		var d: EncounterDirector = _director(f)
		assert_true(d.build_for_current_world(), reason + ": built")
		var c: EncounterController = d.get_controller()
		c.teardown(reason)
		await EncounterFixture.wait_frames(self, 4)
		assert_eq(d.get_controller(), c, reason + ": the torn-down controller stays, nothing rebuilt")
		assert_eq(d.get_children().size(), 1, reason + ": no second controller")
		await _end(f, d)


func test_freeing_the_director_tears_the_controller_down() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var d: EncounterDirector = _director(f)
	assert_true(d.build_for_current_world())
	var c: EncounterController = d.get_controller()
	var reasons: Array[String] = []
	c.teardown_done.connect(func(reason: String) -> void: reasons.append(reason))
	EncounterFixture.press_e(f)
	assert_true(f["emma"].is_controlled(), "Emma under control mid-encounter")
	assert_true(d.is_active())
	d.free()
	assert_eq(reasons, ["controller_freed"] as Array[String], "torn down once, as controller_freed")
	assert_false(f["emma"].has_talk_override(), "override cleared")
	assert_false(f["emma"].is_controlled(), "Emma released")
	assert_false(GameState.get_input_lock_reasons().has("encounter"), "no encounter lock")
	assert_false(GameState.is_encounter_completed(ID), "nothing recorded")
	await _end(f)


func test_removing_the_director_from_the_tree_tears_down_and_disconnects() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var d: EncounterDirector = _director(f)
	assert_true(d.build_for_current_world())
	var c: EncounterController = d.get_controller()
	(f["main"] as Node).remove_child(d)
	assert_true(c.is_torn_down(), "torn down")
	assert_eq(c.get_teardown_reason(), "controller_freed")
	assert_false(f["emma"].has_talk_override(), "override cleared")
	assert_false(d.is_active())
	assert_false(Events.scene_changed.is_connected(d._on_scene_changed), "disconnected")
	await _end(f, d)

## npc-m5 T6 (D-193): the encounter's staging with ANOTHER NPC in the world (Mrs. Wilson), and staging availability at every one of Emma's stops.
## 1. Avoidance: a real NpcActor stands on the first cell of the stage path computed without her: the controller plans another path (Stage.find ignores
##    non-listed NPC cells, so the controller adds them to `avoid`), the encounter stages, and she is exactly where she was.
## 2. Moving in after the plan: the same real actor steps onto the planned path after Emma's walk started (the walk is slow here): the walk retries, then
##    either completes by the existing one re-plan (never through her cell) or aborts to the existing no-room menu; her cell is never changed by the
##    controller (no push, no teleport); the conversation gate is BLOCKED the whole time Emma is controlled; after the encounter is released her
##    routine ticks again and she greets at most once.
## 3. Availability: Stage.find with the shipped tuning has a stage for each of Emma's eight stops and each plausible approach (the player beside her or
##    2-3 cells away along a walkable line, the puppy a cell behind the player, Cooper beside her); the three NEW stops (loops 2 and 3, sidewalk_east)
##    also stage through the REAL controller (fixture `emma_cell`) up to the GREETING phase.
extends "res://tests/test_case.gd"

const EncounterFixture := preload("res://tests/encounter/encounter_fixture.gd")
const Flow := preload("res://tests/encounter/encounter_flow.gd")
const EncounterController := preload("res://scripts/encounter/encounter_controller.gd")
const EncounterDB := preload("res://scripts/encounter/encounter_db.gd")
const Stage := preload("res://scripts/encounter/stage.gd")
const NpcDB := preload("res://scripts/npc/npc_db.gd")
const NpcActor := preload("res://scripts/npc/npc_actor.gd")
const NpcConversationGate := preload("res://scripts/npc/npc_conversation_gate.gd")
const NpcRoutine := preload("res://scripts/npc/npc_routine.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")
const AsciiMap := preload("res://scripts/world/ascii_map.gd")
const NeighborhoodScene := preload("res://scenes/world/neighborhood.tscn")

const NEIGHBORHOOD_PATH: String = "res://data/maps/neighborhood.json"
const NEW_STOPS: Dictionary = {
	"waypoint:path_loop_2": [Vector2i(18, 16), Vector2i(17, 16)],
	"waypoint:path_loop_3": [Vector2i(18, 23), Vector2i(17, 23)],
	"waypoint:sidewalk_east": [Vector2i(24, 12), Vector2i(23, 12)],
}


func _wilson(f: Dictionary) -> NpcActor:
	var wilson: NpcActor = f["main"].get_npc_director().get_npc("mrs_wilson") as NpcActor
	assert_true(wilson != null, "Mrs. Wilson is outside")
	if wilson != null:
		wilson.auto_tick = false
	return wilson


func _park(npc: NpcActor) -> void:
	var settings: Variant = npc.get_def().get("routine", {})
	var stops: Array[Dictionary] = [{"cell": npc.get_mover().cell, "wait_s": 100000.0, "activity": "stand"}]
	var parked := NpcRoutine.new()
	assert_true(parked.setup(stops, settings if settings is Dictionary else {}, npc.get_grid(), [] as Array[Vector2i], 0,
			npc.get_notice_bubble()), "%s parked" % npc.get_npc_id())
	npc.routine = parked


# --- 1. Avoidance ---------------------------------------------------------------------------------------------------------------

func test_a_second_npc_on_the_first_stage_cell_makes_staging_plan_another_path() -> void:
	var f: Dictionary = await EncounterFixture.build(self, {"dogs_tick": true})
	var c: EncounterController = Flow.controller(self, f)
	var plain: Dictionary = c.call("_find_stage", [] as Array[Vector2i])
	assert_false(plain.is_empty(), "there is a stage without her")
	var first: Vector2i = plain["path"][0]
	var wilson: NpcActor = _wilson(f)
	assert_true(wilson.get_mover().place(first), "Mrs. Wilson stands on the first cell of the plain path %s" % [first])
	_park(wilson)
	var avoided: Dictionary = c.call("_find_stage", [] as Array[Vector2i])
	assert_false(avoided.is_empty(), "there is still a stage")
	assert_false(first in avoided["path"], "the new path does not run through her cell")
	assert_false(first == avoided["emma_cell"], "and the stage is not her cell")
	await Flow.start(self, f, c, Flow.GREET, "GREETING")
	assert_eq(c.get_phase_name(), "GREETING", "the encounter staged")
	assert_eq(wilson.get_mover().cell, first, "she was not pushed or moved")
	assert_false(first in c.get_stage_result()["path"], "the walk Emma took avoids her cell")
	await Flow.end(f, c)


func test_an_npc_that_is_not_in_the_world_or_is_emma_or_cooper_adds_no_avoid_cells() -> void:
	var f: Dictionary = await EncounterFixture.build(self, {"dogs_tick": true})
	var c: EncounterController = Flow.controller(self, f)
	var cells: Array = c.call("_other_npc_cells", f["grid"])
	var wilson: NpcActor = _wilson(f)
	assert_eq(cells, [wilson.get_mover().cell] as Array, "only Mrs. Wilson's cell: neither Emma nor Cooper")
	wilson.get_mover().release()  # off the grid
	assert_eq(c.call("_other_npc_cells", f["grid"]), [] as Array, "an actor off the grid adds nothing")
	await Flow.end(f, c)


# --- 2. Moving in after the plan --------------------------------------------------------------------------------------------------

func test_an_npc_stepping_onto_the_path_after_the_walk_started_is_never_pushed_and_greets_at_most_once_afterwards() -> void:
	var f: Dictionary = await EncounterFixture.build(self, {"dogs_tick": true, "step_time": 0.2})
	var c: EncounterController = Flow.controller(self, f)
	var plan: Dictionary = c.call("_find_stage", [] as Array[Vector2i])
	var path: Array[Vector2i] = plan["path"]
	assert_true(path.size() >= 3, "a walk of at least 3 cells to interfere with (%d)" % path.size())
	var wilson: NpcActor = _wilson(f)
	wilson.get_mover().step_time = 0.02
	var target: Vector2i = path[mini(2, path.size() - 1)]
	var start_cell: Vector2i = WorldGrid.NO_CELL
	var toward: Vector2i = Vector2i.ZERO
	var grid: WorldGrid = f["grid"]
	for n: Vector2i in WorldGrid.neighbors4(target):
		if not n in path and not grid.is_blocked(n) and n != f["player_mover"].cell and n != f["emma"].get_mover().cell:
			start_cell = n
			toward = target - n
			break
	assert_true(start_cell != WorldGrid.NO_CELL, "a free cell beside the path cell %s for the bystander" % [target])
	assert_true(wilson.get_mover().place(start_cell), "the bystander stands beside the path")
	_park(wilson)
	var gate: NpcConversationGate = f["main"].get_npc_director().get_conversation_gate()
	var emma: NpcActor = f["emma"]
	var seen: Dictionary = {"stepped": false, "blocked_phases": 0, "samples": 0, "emma_on_her": false}
	var stop: Callable = func() -> bool:
		if emma.is_controlled():
			seen["samples"] += 1
			if gate.get_phase() == NpcConversationGate.Phase.BLOCKED:
				seen["blocked_phases"] += 1
			if not seen["stepped"] and emma.get_mover().is_moving():
				seen["stepped"] = true
				wilson.get_mover().try_step(toward)  # a real step onto the planned path, after the walk started
		if emma.get_mover().cell == wilson.get_mover().cell:
			seen["emma_on_her"] = true
		return c.get_phase_name() == "GREETING" or (f["ui"].is_choice_open() && f["ui"].get_choice_options().has(Flow.WATCH_HERE))
	EncounterFixture.press_e(f)
	await EncounterFixture.drive_ui(self, f["ui"], [Flow.GREET] as Array[String], stop, Flow.BUDGET_S)
	assert_true(seen["stepped"], "the bystander stepped in after the walk started")
	assert_false(seen["emma_on_her"], "Emma never stood on her cell")
	assert_true(seen["samples"] > 0 and seen["blocked_phases"] == seen["samples"], "the gate was BLOCKED at every sample while Emma was controlled (%d of %d)" % [seen["blocked_phases"], seen["samples"]])
	var staged: bool = c.get_phase_name() == "GREETING"
	var no_room: bool = (f["ui"].is_choice_open() && f["ui"].get_choice_options().has(Flow.WATCH_HERE))
	assert_true(staged or no_room, "the walk completed by the existing re-plan or aborted to the existing no-room menu (staged %s, menu %s)" % [staged, no_room])
	# The controller never moved her: she is on her own step's target (the path cell) or beside the path where she started.
	assert_true(wilson.get_mover().cell in [target, start_cell], "her cell is hers: %s" % [wilson.get_mover().cell])
	# Release: the encounter is torn down, Emma is free, the gate opens, and her routine ticks again: at most one greeting.
	c.teardown("cancelled")
	await EncounterFixture.wait_frames(self, 3)
	assert_false(emma.is_controlled(), "Emma is released")
	var director: Node = f["main"].get_npc_director()
	director.set_process(false)
	var player: GridMover = f["player_mover"]
	var beside: Vector2i = WorldGrid.NO_CELL
	for n: Vector2i in WorldGrid.neighbors4(wilson.get_mover().cell):
		if not grid.is_blocked(n) and n != emma.get_mover().cell:
			beside = n
			break
	assert_true(beside != WorldGrid.NO_CELL and player.place(beside), "the player walks up to her")
	var ui: Node = f["ui"]
	var bubbles: int = 0
	var seen_bubble: bool = false
	for i: int in 80:  # 8 simulated seconds: the grace window, then her chance
		gate.tick(0.1)
		wilson.tick(0.1)
		var shown: bool = ui.get_bubble(wilson) != null and not ui.get_bubble(wilson).is_queued_for_deletion()
		if shown and not seen_bubble:
			bubbles += 1
		seen_bubble = shown
	assert_true(bubbles <= 1, "at most one greeting after the release (%d)" % bubbles)
	await Flow.end(f, c)


# --- 3. Availability at every Emma stop --------------------------------------------------------------------------------------------

func _tuning() -> Dictionary:
	var db: EncounterDB = EncounterDB.load_default()
	var t: Dictionary = db.get_tuning("staging")
	t["leave_radius"] = db.get_tuning("leave_radius")
	for key: Variant in t.keys():
		if str(key).begins_with("_"):
			t.erase(key)
	return t


func _walkable(grid: WorldGrid, cell: Vector2i) -> bool:
	return grid.in_bounds(cell) and not grid.is_solid(cell)


func test_every_emma_stop_has_a_stage_for_each_plausible_approach() -> void:
	var map: AsciiMap = AsciiMap.load_file(NEIGHBORHOOD_PATH)
	var solid: Array[Vector2i] = []
	for y: int in map.get_size().y:
		for x: int in map.get_size().x:
			if map.is_solid(Vector2i(x, y)):
				solid.append(Vector2i(x, y))
	var grid: WorldGrid = WorldGrid.from_cells(map.get_rect(), solid)
	var doors: Array[Vector2i] = []
	for marker: String in map.get_markers():
		if marker.begins_with("door:"):
			doors.append_array(map.get_marker_cells(marker))
	var world: Node = NeighborhoodScene.instantiate()
	var def: Dictionary = NpcDB.load_default().get_def("emma")
	var route: Dictionary = NpcDB.resolve_route(def, world)
	world.free()
	assert_true(route["ok"], "Emma's route resolves")
	var stops: Array[Vector2i] = []
	for wp: Dictionary in route["waypoints"]:
		if not wp["cell"] in stops:
			stops.append(wp["cell"])
	assert_eq(stops.size(), 8, "eight distinct stops")
	var tuning: Dictionary = _tuning()
	var checked: int = 0
	var failures: Array[String] = []
	for emma: Vector2i in stops:
		var players: Array[Vector2i] = []
		for dir: Vector2i in WorldGrid.DIRECTIONS_4:
			for dist: int in [1, 2, 3]:
				var p: Vector2i = emma + dir * dist
				var line_ok: bool = true
				for k: int in range(1, dist + 1):
					if not _walkable(grid, emma + dir * k):
						line_ok = false
				if line_ok:
					players.append(p)
		for player: Vector2i in players:
			var away: Vector2i = (player - emma)
			var step: Vector2i = Vector2i(signi(away.x), signi(away.y))
			var puppy: Vector2i = player + step
			if not _walkable(grid, puppy):
				puppy = WorldGrid.NO_CELL
				for n: Vector2i in WorldGrid.neighbors4(player):
					if _walkable(grid, n) and n != emma:
						puppy = n
						break
			var cooper: Vector2i = WorldGrid.NO_CELL
			for n: Vector2i in WorldGrid.neighbors4(emma):
				if _walkable(grid, n) and n != player and n != puppy:
					cooper = n
					break
			if puppy == WorldGrid.NO_CELL or cooper == WorldGrid.NO_CELL:
				continue
			checked += 1
			var stage: Dictionary = Stage.find(grid, {"emma": emma, "player": player, "puppy": puppy, "cooper": cooper}, tuning, doors)
			if stage.is_empty():
				failures.append("emma %s player %s puppy %s cooper %s" % [emma, player, puppy, cooper])
	print("[staging_availability] %d approaches over %d stops, %d without a stage" % [checked, stops.size(), failures.size()])
	assert_true(checked >= 40, "a real number of approaches was checked (%d)" % checked)
	assert_eq(failures, [] as Array[String], "every plausible approach at every stop has a stage")


func _staged_at(stop: String) -> void:
	var cells: Array = NEW_STOPS[stop]
	var world: Node = NeighborhoodScene.instantiate()
	var emma_cell: Vector2i = world.call("get_marker_cell", stop)
	world.free()
	var f: Dictionary = await EncounterFixture.build(self, {"dogs_tick": true, "emma_cell": emma_cell,
			"player_cell": cells[0], "puppy_cell": cells[1]})
	assert_true(f["ok"], "%s: the fixture built with Emma on %s" % [stop, emma_cell])
	if not f["ok"]:
		await EncounterFixture.dispose(f)
		return
	var c: EncounterController = Flow.controller(self, f)
	await Flow.start(self, f, c, Flow.GREET, "GREETING")
	assert_eq(c.get_phase_name(), "GREETING", "%s: the real controller staged the encounter" % stop)
	assert_false(c.get_stage_result().is_empty(), "%s: a stage result is in force" % stop)
	await Flow.end(f, c)


func test_the_real_controller_stages_at_path_loop_2() -> void:
	await _staged_at("waypoint:path_loop_2")


func test_the_real_controller_stages_at_path_loop_3() -> void:
	await _staged_at("waypoint:path_loop_3")


func test_the_real_controller_stages_at_sidewalk_east() -> void:
	await _staged_at("waypoint:sidewalk_east")

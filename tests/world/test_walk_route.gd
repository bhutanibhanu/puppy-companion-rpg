## World M2 T3: the six new solid props change neither Emma's route nor the Emma and Cooper staging
## on the real neighborhood map, and the route to the park stays short (design §3, §6).
##
## The real grid comes from the instantiated neighborhood scene. The BASELINE grid has the same
## bounds and solid cells except the six prop cells (five discoveries + park sign), made walkable.
## Both are checked against the same reserved cells (NpcActor.reserved_cells) and door cells.
##
## Measured on the real map (2026-12-06). Each bound is measured + MARGIN (2) and stays inside the plan caps
## (spawn -> gate 16, outside detour 4, inside distance 14):
##   spawn:from_house -> nearest gate cell (area:park_arrival): 12 steps   -> bound 14
##   outside detours (spawn -> reach cell -> gate, minus spawn -> gate):
##     hedgehog 2 -> bound 4, cat 0 -> bound 2
##   inside distances (best reach cell -> nearest gate cell):
##     duckling 5 -> bound 7, frog 8 -> bound 10, bunny 10 -> bound 12
##   Emma's route: 5 legs, the same length on both grids. Staging cases checked: 18 (at least 10 asserted).
## A reach cell is a walkable 4-neighbour of the prop cell, the best one is taken. A map change that
## pushes a value past its bound fails the test and the message names the discovery.
## Failure messages name the leg, the stop and the player cell that broke.
extends "res://tests/test_case.gd"

const WorldGrid := preload("res://scripts/core/world_grid.gd")
const GridPath := preload("res://scripts/npc/grid_path.gd")
const Stage := preload("res://scripts/encounter/stage.gd")
const NpcActor := preload("res://scripts/npc/npc_actor.gd")
const DogController := preload("res://scripts/puppy/dog_controller.gd")
const NeighborhoodScene := preload("res://scenes/world/neighborhood.tscn")

const EMMA_PATH: String = "res://data/npcs/emma.json"
const TUNING_PATH: String = "res://data/encounters/emma_cooper/tuning.json"
const SPAWN: String = "spawn:from_house"
const GATE: String = "area:park_arrival"
const NONE := Vector2i(-1000, -1000)

const OUTSIDE: Array[String] = ["object:discovery_hedgehog", "object:discovery_cat"]
const INSIDE: Array[String] = ["object:discovery_duckling", "object:discovery_frog", "object:discovery_bunny"]
const PROPS: Array[String] = ["object:discovery_hedgehog", "object:discovery_cat", "object:discovery_duckling",
	"object:discovery_frog", "object:discovery_bunny", "object:park_sign"]

const MARGIN: int = 2
const SPAWN_TO_GATE_MAX: int = 12 + MARGIN
## Per discovery: the measured detour (outside) or reach -> gate distance (inside), plus MARGIN.
const BOUNDS: Dictionary = {
	"object:discovery_hedgehog": 2 + MARGIN,
	"object:discovery_cat": 0 + MARGIN,
	"object:discovery_duckling": 5 + MARGIN,
	"object:discovery_frog": 8 + MARGIN,
	"object:discovery_bunny": 10 + MARGIN,
}
const CHECKED_MIN: int = 10


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _spawn_world() -> Node:
	var world: Node = NeighborhoodScene.instantiate()
	_tree().root.add_child(world)
	await _tree().process_frame
	return world


func _free_world(world: Node) -> void:
	world.queue_free()
	await _tree().process_frame


## The baseline grid: the real grid's bounds and solid cells, the six prop cells walkable again.
func _baseline(world: Node, grid: WorldGrid) -> WorldGrid:
	var prop_cells: Dictionary = {}
	for name in PROPS:
		for c: Vector2i in world.call("get_marker_cells", name):
			prop_cells[c] = true
	var bounds: Rect2i = grid.get_bounds()
	var solids: Array[Vector2i] = []
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			var cell := Vector2i(x, y)
			if grid.is_solid(cell) and not prop_cells.has(cell):
				solids.append(cell)
	return WorldGrid.from_cells(bounds, solids)


func _route_cells(world: Node) -> Array[Vector2i]:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(EMMA_PATH))
	var out: Array[Vector2i] = []
	for stop: Dictionary in data["route"]:
		out.append(world.call("get_marker_cell", str(stop["marker"])))
	return out


func _route_names() -> Array[String]:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(EMMA_PATH))
	var out: Array[String] = []
	for stop: Dictionary in data["route"]:
		out.append(str(stop["marker"]))
	return out


func _tuning() -> Dictionary:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	var tuning: Dictionary = {}
	for key: String in ["walk_max", "observe_min", "staging_margin", "lead_reach", "back_room"]:
		tuning[key] = int(raw["staging"][key])
	tuning["leave_radius"] = int(raw["leave_radius"])
	return tuning


## BFS step counts from `sources` over walkable cells: cell -> steps.
func _distances(grid: WorldGrid, sources: Array[Vector2i]) -> Dictionary:
	var dist: Dictionary = {}
	var queue: Array[Vector2i] = []
	for s in sources:
		dist[s] = 0
		queue.append(s)
	var head: int = 0
	while head < queue.size():
		var cell: Vector2i = queue[head]
		head += 1
		for next in WorldGrid.neighbors4(cell):
			if not dist.has(next) and grid.in_bounds(next) and not grid.is_solid(next):
				dist[next] = dist[cell] + 1
				queue.append(next)
	return dist


func _free_neighbour(grid: WorldGrid, cell: Vector2i, not_cells: Array[Vector2i]) -> Vector2i:
	for n in WorldGrid.neighbors4(cell):
		if grid.in_bounds(n) and not grid.is_solid(n) and not n in not_cells:
			return n
	return NONE


func test_the_baseline_differs_from_the_real_grid_only_in_the_prop_cells() -> void:
	var world: Node = await _spawn_world()
	var grid: WorldGrid = world.call("get_grid")
	var base: WorldGrid = _baseline(world, grid)
	var diff: Array[Vector2i] = []
	var bounds: Rect2i = grid.get_bounds()
	assert_eq(base.get_bounds(), bounds, "same bounds")
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			var cell := Vector2i(x, y)
			if grid.is_solid(cell) != base.is_solid(cell):
				diff.append(cell)
	assert_eq(diff.size(), PROPS.size(), "exactly the six prop cells differ")
	for name in PROPS:
		var cell: Vector2i = world.call("get_marker_cell", name)
		assert_true(grid.is_solid(cell) and not base.is_solid(cell), "%s is solid on the real grid and open on the baseline" % name)
	await _free_world(world)


func test_emmas_route_legs_have_the_same_length_with_and_without_the_props() -> void:
	var world: Node = await _spawn_world()
	var grid: WorldGrid = world.call("get_grid")
	var base: WorldGrid = _baseline(world, grid)
	var avoid: Array[Vector2i] = NpcActor.reserved_cells(world)
	var names: Array[String] = _route_names()
	var cells: Array[Vector2i] = _route_cells(world)
	assert_eq(cells.size(), 8, "Emma's route has eight stops")
	for i in cells.size():
		var leg: String = "%s -> %s" % [names[i], names[(i + 1) % cells.size()]]
		var a: Vector2i = cells[i]
		var b: Vector2i = cells[(i + 1) % cells.size()]
		var p_base: Array[Vector2i] = GridPath.find_path(base, a, b, avoid)
		var p_real: Array[Vector2i] = GridPath.find_path(grid, a, b, avoid)
		assert_false(p_base.is_empty(), "baseline leg %s has a path" % leg)
		assert_false(p_real.is_empty(), "real leg %s has a path" % leg)
		assert_eq(p_real.size(), p_base.size(), "leg %s: same length on both grids" % leg)
	await _free_world(world)


func test_staging_at_every_stop_is_not_lost_or_moved_by_the_props() -> void:
	var world: Node = await _spawn_world()
	var grid: WorldGrid = world.call("get_grid")
	var base: WorldGrid = _baseline(world, grid)
	var avoid: Array[Vector2i] = NpcActor.reserved_cells(world)
	var doors: Array[Vector2i] = DogController.door_cells(world)
	var tuning: Dictionary = _tuning()
	var names: Array[String] = _route_names()
	var cells: Array[Vector2i] = _route_cells(world)
	var checked: int = 0
	for i in cells.size():
		var emma: Vector2i = cells[i]
		for player in WorldGrid.neighbors4(emma):
			if not base.in_bounds(player) or base.is_solid(player) or player in avoid:
				continue
			var puppy: Vector2i = _free_neighbour(base, player, [emma] as Array[Vector2i])
			if puppy == NONE:
				continue
			var cooper: Vector2i = _free_neighbour(base, emma, [player, puppy] as Array[Vector2i])
			if cooper == NONE:
				continue
			var actors: Dictionary = {"emma": emma, "player": player, "puppy": puppy, "cooper": cooper}
			var s_base: Dictionary = Stage.find(base, actors, tuning, doors, avoid)
			if s_base.is_empty():
				continue
			checked += 1
			var where: String = "stop %s %s, player cell %s (puppy %s, cooper %s)" % [names[i], emma, player, puppy, cooper]
			var s_real: Dictionary = Stage.find(grid, actors, tuning, doors, avoid)
			assert_false(s_real.is_empty(), "staging lost at %s" % where)
			if s_real.is_empty():
				continue
			assert_true(s_real["path"].size() <= int(tuning["walk_max"]),
				"walk %d exceeds walk_max %d at %s" % [s_real["path"].size(), int(tuning["walk_max"]), where])
			assert_eq(s_real["emma_cell"], s_base["emma_cell"], "stage cell moved at %s" % where)
	print("[walk_route] staging cases checked: %d" % checked)
	assert_true(checked >= CHECKED_MIN, "checked %d staging cases (need at least %d)" % [checked, CHECKED_MIN])
	await _free_world(world)


func test_the_route_to_the_park_is_short_and_each_discovery_is_a_small_detour() -> void:
	var world: Node = await _spawn_world()
	var grid: WorldGrid = world.call("get_grid")
	var spawn: Vector2i = world.call("get_marker_cell", SPAWN)
	var gates: Array[Vector2i] = world.call("get_marker_cells", GATE)
	assert_eq(gates.size(), 2, "two gate cells")
	var from_spawn: Dictionary = _distances(grid, [spawn] as Array[Vector2i])
	var to_gate: Dictionary = _distances(grid, gates)
	assert_true(to_gate.has(spawn), "a path exists from %s to a gate cell" % SPAWN)
	var spawn_to_gate: int = int(to_gate.get(spawn, 9999))
	print("[walk_route] spawn -> nearest gate: %d steps" % spawn_to_gate)
	assert_true(spawn_to_gate <= SPAWN_TO_GATE_MAX, "%s -> gate is %d steps (max %d)" % [SPAWN, spawn_to_gate, SPAWN_TO_GATE_MAX])
	for name in OUTSIDE + INSIDE:
		var cell: Vector2i = world.call("get_marker_cell", name)
		var best_detour: int = 9999
		var best_gate: int = 9999
		for r in WorldGrid.neighbors4(cell):
			if not from_spawn.has(r) or not to_gate.has(r):
				continue
			best_detour = mini(best_detour, int(from_spawn[r]) + int(to_gate[r]) - spawn_to_gate)
			best_gate = mini(best_gate, int(to_gate[r]))
		print("[walk_route] %s: detour %d, reach -> gate %d" % [name, best_detour, best_gate])
		assert_true(best_gate < 9999, "%s has a reachable walkable neighbour" % name)
		if name in OUTSIDE:
			assert_true(best_detour <= int(BOUNDS[name]),
				"%s detour %d steps over the park route (max %d)" % [name, best_detour, int(BOUNDS[name])])
		else:
			assert_true(best_gate <= int(BOUNDS[name]),
				"%s is %d steps from the gate (max %d)" % [name, best_gate, int(BOUNDS[name])])
	await _free_world(world)

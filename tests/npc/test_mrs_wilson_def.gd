## npc-m4 T1 (design §6): Mrs. Wilson's NPC data on the REAL neighborhood. Her def loads beside Emma's, her route resolves
## to the two street-map markers near her house (no map change, D-162), her art is mapped by her id, and the NpcDirector
## spawns her together with Emma and Cooper without an error. The world is instantiated directly (no router), so nothing
## here touches GameState.
extends "res://tests/test_case.gd"

const NpcDB := preload("res://scripts/npc/npc_db.gd")
const NpcDirector := preload("res://scripts/npc/npc_director.gd")
const NpcActor := preload("res://scripts/npc/npc_actor.gd")
const UIScript := preload("res://scripts/core/ui.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

const HOOD_PATH: String = "res://scenes/world/neighborhood.tscn"
const ART_MAP: String = "res://assets/characters/npcs.json"
const PLANTS: Vector2i = Vector2i(14, 7)  # waypoint:porch_plants
## npc-m5 (D-190): her north-side route, west to east, after the porch plants.
const FRONT_YARD: Vector2i = Vector2i(10, 7)  # waypoint:front_yard
const NORTH_SIDEWALK: Vector2i = Vector2i(22, 9)  # waypoint:north_sidewalk
const FLOWER_BEDS: Vector2i = Vector2i(27, 8)  # waypoint:flower_beds
const GATE: Array[Vector2i] = [Vector2i(10, 13), Vector2i(11, 13)]  # area:park_arrival


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _hood() -> Node:
	var world: Node = (load(HOOD_PATH) as PackedScene).instantiate()
	world.name = "TestMrsWilsonHood"
	_tree().root.add_child(world)
	return world


func test_her_def_loads_beside_emma() -> void:
	var db: NpcDB = NpcDB.load_default()
	assert_eq(db.get_errors(), PackedStringArray(), "data/npcs loads with no error")
	assert_eq(db.list_ids(), PackedStringArray(["emma", "mrs_wilson"]))
	var def: Dictionary = db.get_def("mrs_wilson")
	assert_eq(def["name"], "Mrs. Wilson")
	assert_eq(def["scene"], "neighborhood")
	assert_eq(def["dialogue_id"], "npc.mrs_wilson", "her conversation is the npc.mrs_wilson dialogue")
	assert_false((def["lines"] as Array).is_empty(), "a fallback line exists")
	assert_false(str(def["notice_bubble"]).is_empty(), "she notices the puppy with a bubble")
	assert_false(str(def["repeat_notice_bubble"]).is_empty(), "and has a short repeat bubble")
	assert_eq(def["step_time_s"], 0.30, "Emma's comfortable pace")
	assert_false(def.has("companion"), "no dog")
	assert_eq(def["routine"]["notice_radius"], 2, "the confirmed notice distance")
	assert_eq(def["routine"]["cooldown_s"], 8.0, "the PD-5 cooldown")
	assert_eq(def["route"].size(), 10, "npc-m5: four porch/front-yard round trips, then the east walk")
	assert_eq(def["route"][0]["marker"], "waypoint:porch_plants")
	assert_eq(def["route"][0]["activity"], "stand")
	assert_eq(def["route"][0]["face"], "up", "facing the plants")
	assert_eq(def["route"][1]["marker"], "waypoint:front_yard")
	assert_eq(def["route"][1]["activity"], "look_around")
	for i: int in 8:
		assert_eq(def["route"][i]["marker"], "waypoint:porch_plants" if i % 2 == 0 else "waypoint:front_yard", "stop %d" % i)
	assert_eq(def["route"][8]["marker"], "waypoint:north_sidewalk")
	assert_eq(def["route"][8]["activity"], "look_around")
	assert_eq(def["route"][9]["marker"], "waypoint:flower_beds")
	assert_eq(def["route"][9]["activity"], "stand")
	assert_eq(def["route"][9]["face"], "up", "facing the flower beds")


func test_her_art_is_mapped_by_her_id() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(ART_MAP))
	assert_true(parsed is Dictionary, "the art map parses")
	if parsed is Dictionary:
		assert_eq(str((parsed as Dictionary)["npcs"].get("mrs_wilson", "")), "res://assets/characters/npc_mrs_wilson")


func test_her_route_resolves_on_the_real_map() -> void:
	var world: Node = _hood()
	var def: Dictionary = NpcDB.load_default().get_def("mrs_wilson")
	var route: Dictionary = NpcDB.resolve_route(def, world)
	assert_true(route["ok"], "the route resolves")
	assert_eq(route["errors"], PackedStringArray())
	var cells: Array = []
	for wp: Dictionary in route["waypoints"]:
		cells.append(wp["cell"])
		assert_eq(wp["source"], "marker", "marker-contract map")
	assert_eq(cells, [PLANTS, FRONT_YARD, PLANTS, FRONT_YARD, PLANTS, FRONT_YARD, PLANTS, FRONT_YARD, NORTH_SIDEWALK, FLOWER_BEDS])
	var grid: WorldGrid = world.call("get_grid")
	for cell: Vector2i in cells:
		assert_false(grid.is_solid(cell), "%s is walkable" % [cell])
		assert_false(cell in GATE, "%s is not a park gate cell" % [cell])
	world.free()


func test_the_director_spawns_her_with_emma_and_cooper() -> void:
	var world: Node = _hood()
	var ui: UIScript = UIScript.new()
	ui.name = "TestMrsWilsonUI"
	_tree().root.add_child(ui)
	var director: NpcDirector = NpcDirector.new()
	director.name = "TestMrsWilsonDirector"
	director.ui = ui
	_tree().root.add_child(director)
	var spawned: Array = director.spawn_for("neighborhood", world)
	var ids: Array = []
	for npc: Node in spawned:
		ids.append(npc.call("get_npc_id"))
	ids.sort()
	assert_eq(ids, ["emma", "mrs_wilson"], "both NPCs spawn")
	assert_eq(director.get_errors(), PackedStringArray(), "no spawn, reachability or data error")
	var wilson: Node = director.get_npc("mrs_wilson")
	assert_true(wilson != null, "she is found by id")
	if wilson != null:
		var grid: WorldGrid = world.call("get_grid")
		assert_eq(grid.get_cell(wilson), PLANTS, "she starts at the porch plants")
		assert_eq(wilson.call("get_mover").facing, Vector2i.UP, "facing the plants")
		assert_eq(wilson.call("get_companion"), null, "no companion")
	var emma: Node = director.get_npc("emma")
	assert_true(emma != null and emma.call("get_companion") != null, "Emma still has Cooper")
	world.free()
	director.free()
	ui.free()

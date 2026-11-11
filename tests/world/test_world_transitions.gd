## world-m1 T6: the shipped doors work both ways on the real maps and registry.
##  - Reciprocity: every door in data/scenes.json leads to a spawn that sits 4-adjacent to a
##    door in the target scene leading back to the source scene, and the arrival facing points
##    away from that door (facing == spawn_cell - door_cell). Cells come from each scene's own
##    map markers (the world scene is instantiated, never added to the tree, and freed).
##  - Round trip: a FRESH SceneRouter (tiny fade_time, its own world parent, an injected player
##    with a tiny step_time) starts in the house; the player steps onto door:front through the
##    controller's try_move, lands on neighborhood spawn:from_house, steps onto
##    door:player_house and lands back on house spawn:from_outside.
## The SceneRouter and UI autoloads stay idle: each loaded world's Interactables get a FRESH UI
## (tests/core/test_ui_queue.gd asserts the UI autoload is idle). GameState is only touched by
## the router's own input lock, which the test checks is released. Every wait has a time budget;
## everything created is freed. Patterns from tests/core/test_scene_router.gd.
extends "res://tests/test_case.gd"

const SceneRouterScript := preload("res://scripts/core/scene_router.gd")
const UIScript := preload("res://scripts/core/ui.gd")
const Interactable := preload("res://scripts/core/interactable.gd")
const PlayerScene := preload("res://scenes/actors/player/player.tscn")
const PlayerController := preload("res://scripts/core/player_controller.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")

const REGISTRY_PATH: String = "res://data/scenes.json"
const FADE: float = 0.01
const STEP: float = 0.02
const WAIT_MS: int = 3000
const DIRS: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
const NO_LOCKS: PackedStringArray = []

var _host: Node2D = null
var _ui: UIScript = null


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


## A fresh router in the tree with its own world parent, an injected fast player and a fresh UI.
func _router() -> SceneRouterScript:
	var router: SceneRouterScript = SceneRouterScript.new()
	router.fade_time = FADE
	_tree().root.add_child(router)
	router.load_registry(REGISTRY_PATH)
	_host = Node2D.new()
	_host.name = "TransitionTestWorldHost"
	_tree().root.add_child(_host)
	router.set_world_parent(_host)
	var player: PlayerController = PlayerScene.instantiate()
	player.get_mover().step_time = STEP
	router.set_player(player)
	_ui = UIScript.new()
	_ui.name = "TransitionTestUI"
	_tree().root.add_child(_ui)
	return router


func _cleanup(router: Node) -> void:
	if is_instance_valid(_host):
		_host.queue_free()
	if is_instance_valid(_ui):
		_ui.queue_free()
	router.queue_free()
	await _tree().process_frame


## Points every Interactable in the tree (the router's current world) at the fresh UI.
func _inject_ui() -> void:
	for node: Node in _tree().get_nodes_in_group(Interactable.GROUP):
		node.set("ui", _ui)


## Waits (frames) until `cond` is true or WAIT_MS passes. Returns the final value of `cond`.
func _wait_until(cond: Callable) -> bool:
	var deadline: int = Time.get_ticks_msec() + WAIT_MS
	while not cond.call() and Time.get_ticks_msec() < deadline:
		await _tree().process_frame
	return cond.call()


func _frames(n: int) -> void:
	for i: int in n:
		await _tree().process_frame


## Runs router.go_to with a time budget. Returns its result (false on timeout, plus a failure).
func _go(router: SceneRouterScript, scene_id: String, spawn_id: String) -> bool:
	var state: Dictionary = {"done": false, "ok": false}
	var run := func() -> void:
		state["ok"] = await router.go_to(scene_id, spawn_id)
		state["done"] = true
	run.call()
	var finished: bool = await _wait_until(func() -> bool: return state["done"])
	assert_true(finished, "go_to(%s, %s) finished in time" % [scene_id, spawn_id])
	return state["ok"]


## Marker cells of every registered scene, read from the scene's own world_map (not in the tree).
func _scene_markers(router: SceneRouterScript) -> Dictionary:
	var out: Dictionary = {}
	for scene_id: String in router.get_scene_ids():
		var packed: PackedScene = load(router.get_scene_path(scene_id)) as PackedScene
		assert_true(packed != null, "%s scene loads" % scene_id)
		if packed == null:
			continue
		var world: Node = packed.instantiate()
		out[scene_id] = world.call("get_markers")
		world.free()
	return out


func _cells(markers: Dictionary, scene_id: String, marker: String) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var scene_markers: Dictionary = markers.get(scene_id, {})
	for cell: Vector2i in scene_markers.get(marker, []):
		out.append(cell)
	return out


# --- Registry reciprocity ---

func test_every_door_target_spawn_sits_beside_a_door_back_and_faces_away() -> void:
	var router: SceneRouterScript = SceneRouterScript.new()
	assert_true(router.load_registry(REGISTRY_PATH), "shipped registry loads")
	assert_eq(router.get_errors(), PackedStringArray(), "no registry errors")
	var markers: Dictionary = _scene_markers(router)
	var checked: int = 0
	for source: String in router.get_scene_ids():
		for door: Dictionary in router.get_doors(source):
			var target: String = door["to_scene"]
			var spawn_id: String = door["to_spawn"]
			var label: String = "%s %s -> %s/%s" % [source, door["marker"], target, spawn_id]
			assert_true(router.has_scene(target), "%s: target scene registered" % label)
			assert_true(router.has_spawn(target, spawn_id), "%s: target spawn registered" % label)
			assert_eq(_cells(markers, source, door["marker"]).is_empty(), false,
					"%s: door marker in the source map" % label)
			var spawn_cells: Array[Vector2i] = _cells(markers, target, "spawn:" + spawn_id)
			assert_eq(spawn_cells.size(), 1, "%s: exactly one spawn marker" % label)
			if spawn_cells.size() != 1:
				continue
			var spawn_cell: Vector2i = spawn_cells[0]
			var facing: Vector2i = router.get_spawn_facing(target, spawn_id)
			# A door in the target scene that leads back to the source, with a cell beside the spawn.
			var back_cell: Vector2i = Vector2i(-9999, -9999)
			var found: bool = false
			for back: Dictionary in router.get_doors(target):
				if back["to_scene"] != source:
					continue
				for cell: Vector2i in _cells(markers, target, back["marker"]):
					if (spawn_cell - cell) in DIRS:
						back_cell = cell
						found = true
						break
				if found:
					break
			assert_true(found, "%s: spawn %s is 4-adjacent to a door back to %s" % [label, spawn_cell, source])
			if not found:
				continue
			assert_eq(facing, spawn_cell - back_cell,
					"%s: arrival facing points away from the door at %s" % [label, back_cell])
			checked += 1
	assert_eq(checked, 2, "house door:front and neighborhood door:player_house checked")
	router.free()


# --- Round trip through the real doors ---

func test_step_doors_round_trip_house_neighborhood_house() -> void:
	var router: SceneRouterScript = _router()
	var markers: Dictionary = _scene_markers(router)
	var player: PlayerController = router.get_player() as PlayerController
	var mover: GridMover = player.get_mover()

	# Start in the house beside the front door (spawn:from_outside sits next to door:front).
	assert_true(await _go(router, "house", "from_outside"), "start in the house")
	_inject_ui()
	assert_eq(router.get_current_scene_id(), "house")
	var house_door: Vector2i = _cells(markers, "house", "door:front")[0]
	var from_outside: Vector2i = _cells(markers, "house", "spawn:from_outside")[0]
	assert_eq(mover.cell, from_outside, "player on spawn:from_outside")
	var to_house_door: Vector2i = house_door - mover.cell
	assert_true(to_house_door in DIRS, "the front door is 4-adjacent to the player")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "no lock before stepping")

	# House -> neighborhood.
	assert_true(player.try_move(to_house_door), "step onto door:front")
	assert_true(await _wait_until(func() -> bool:
		return router.get_current_scene_id() == "neighborhood" and not router.is_transitioning()),
		"door:front led to the neighborhood")
	_inject_ui()
	var hood_door: Vector2i = _cells(markers, "neighborhood", "door:player_house")[0]
	assert_eq(mover.cell, _cells(markers, "neighborhood", "spawn:from_house")[0], "player on spawn:from_house")
	assert_eq(mover.facing, router.get_spawn_facing("neighborhood", "from_house"), "arrival facing")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "no lock after arriving outside")
	await _frames(3)
	assert_eq(router.get_current_scene_id(), "neighborhood", "arriving beside the door doesn't re-trigger it")

	# Neighborhood -> house.
	var to_hood_door: Vector2i = hood_door - mover.cell
	assert_true(to_hood_door in DIRS, "door:player_house is 4-adjacent to the player")
	assert_true(player.try_move(to_hood_door), "step onto door:player_house")
	assert_true(await _wait_until(func() -> bool:
		return router.get_current_scene_id() == "house" and not router.is_transitioning()),
		"door:player_house led back into the house")
	_inject_ui()
	assert_eq(mover.cell, from_outside, "player back on spawn:from_outside")
	assert_eq(mover.facing, router.get_spawn_facing("house", "from_outside"), "arrival facing inside")
	await _frames(3)
	assert_eq(router.get_current_scene_id(), "house", "still in the house")
	assert_false(router.is_transitioning(), "not transitioning")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "no input lock left")
	await _cleanup(router)

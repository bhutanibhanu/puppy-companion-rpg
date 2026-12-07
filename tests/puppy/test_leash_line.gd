## puppy-m2 T15: LeashLine, the outdoor leash line (design.md §4.9). Fixtures: a FakeRouter (the methods the dog
## calls, a scene id and a player the test sets), a world whose Actors node is offset from the origin (so the
## local-space conversion is really exercised), a bare player actor with a GridMover, a dog with auto_tick =
## false and an injected leash state (a GameState-shaped fake: no autoload, nothing to restore). The only awaits
## are bounded frame waits for GridMover tweens.
extends "res://tests/test_case.gd"

const DogController := preload("res://scripts/puppy/dog_controller.gd")
const DogScene := preload("res://scenes/actors/dog/dog.tscn")
const Leash := preload("res://scripts/puppy/leash.gd")
const LeashLine := preload("res://scripts/puppy/leash_line.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const PuppyState := preload("res://scripts/core/puppy_state.gd")

const BOUNDS: Rect2i = Rect2i(0, 0, 12, 8)
const STEP: float = 0.02
const R: Vector2i = Vector2i.RIGHT
const L: Vector2i = Vector2i.LEFT
const U: Vector2i = Vector2i.UP
const D: Vector2i = Vector2i.DOWN
const LEADER_CELL: Vector2i = Vector2i(5, 3)
const DOG_CELL: Vector2i = Vector2i(4, 3)
const OUTDOORS: String = "neighborhood"
const INDOORS: String = "house"
const ACTORS_OFFSET: Vector2 = Vector2(100, 50)
const ROUTE: Array[Vector2i] = [R, R, D, D, L, U, R, R]


class FakeState extends RefCounted:
	var flags: Dictionary = {}

	func get_flag(id: String, default: Variant = null) -> Variant:
		return flags.get(id, default)

	func set_flag(id: String, value: Variant = true) -> void:
		flags[id] = value


class FakePlayer extends Node2D:
	func get_mover() -> Node:
		return get_node("GridMover")


class FakeRouter extends Node:
	var scene_id: String = ""
	var world: Node = null
	var player: Node = null
	var transitioning: bool = false

	func add_persistent_actor(_actor: Node) -> void:
		pass

	func remove_persistent_actor(_actor: Node) -> void:
		pass

	func get_world() -> Node:
		return world

	func get_player() -> Node:
		return player

	func is_transitioning() -> bool:
		return transitioning

	func get_current_scene_id() -> String:
		return scene_id


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


## Options: scene (default OUTDOORS), attach (default true), router (default true), npc (default false),
## placed (default true). Returns {world, actors, router, leader, mover, dog, grid, leash}.
func _setup(opts: Dictionary = {}) -> Dictionary:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var leash := FakeState.new()
	leash.flags[Leash.COLLECTED_FLAG] = true
	var world := Node.new()
	var actors := Node2D.new()
	actors.name = "Actors"
	actors.position = ACTORS_OFFSET
	world.add_child(actors)
	_tree().root.add_child(world)
	var leader := FakePlayer.new()
	var mover: GridMover = GridMover.new()
	mover.name = "GridMover"
	mover.step_time = STEP
	leader.add_child(mover)
	actors.add_child(leader)
	assert_true(mover.setup(grid, LEADER_CELL, R), "leader set up")
	var router := FakeRouter.new()
	router.scene_id = opts.get("scene", OUTDOORS)
	router.world = world
	router.player = leader
	_tree().root.add_child(router)
	var dog: DogController = DogScene.instantiate()
	dog.auto_tick = false
	dog.state = PuppyState.from_balance()
	dog.leash_state = leash
	dog.encounter_probe = func() -> bool: return false
	dog.get_mover().step_time = STEP
	if opts.get("npc", false):
		dog.configure("Rex", "curious", Color(0.5, 0.5, 0.5))
	actors.add_child(dog)
	if opts.get("placed", true):
		assert_true(dog.setup_follow(mover, grid, DOG_CELL, R), "dog set up")
	if opts.get("router", true):
		dog._router = router
	if opts.get("attach", true):
		assert_true(Leash.attach(leash), "the leash attaches")
	return {"world": world, "actors": actors, "router": router, "leader": leader, "mover": mover, "dog": dog,
			"grid": grid, "leash": leash}


func _free(p: Dictionary) -> void:
	for key: String in ["dog", "leader", "router", "world"]:
		if p.has(key) and is_instance_valid(p[key]):
			(p[key] as Node).free()


func _line(p: Dictionary) -> Node2D:
	return (p["dog"] as DogController).get_node_or_null("LeashLine") as Node2D


## Refreshes the line and returns its node visibility, which must agree with the dog's answer.
func _shown(p: Dictionary) -> bool:
	var dog: DogController = p["dog"]
	dog.refresh_leash_line()
	var line: Node2D = _line(p)
	if line == null:
		return false
	assert_eq(line.visible, dog.is_leash_line_visible(), "the node and the dog agree")
	return line.visible


func _frames(n: int) -> void:
	for i: int in n:
		await _tree().process_frame


func _wait_still(p: Dictionary) -> void:
	var frames: int = 0
	while frames < 90 and ((p["mover"] as GridMover).is_moving() or (p["dog"] as DogController).get_mover().is_moving()):
		await _tree().process_frame
		frames += 1


# --- the node ------------------------------------------------------------------------------------------

func test_the_players_puppy_builds_a_leash_line_node_with_no_physics() -> void:
	var p: Dictionary = _setup()
	var line: Node2D = _line(p)
	assert_true(line != null, "a LeashLine child exists")
	assert_eq(line.get_script(), LeashLine, "it uses leash_line.gd")
	assert_eq(line.name, &"LeashLine", "its name")
	assert_eq(line.get_parent(), p["dog"], "a child of the dog")
	assert_false(line is CollisionObject2D or line is CollisionShape2D, "no collision")
	assert_eq(line.get_child_count(), 0, "no children")
	assert_false((p["grid"] as WorldGrid).has_actor(line), "no grid presence")
	_free(p)


func test_an_npc_dog_has_no_leash_line_and_is_never_visible() -> void:
	var p: Dictionary = _setup({"npc": true})
	var dog: DogController = p["dog"]
	assert_false(dog.has_node("LeashLine"), "no LeashLine on an NPC dog")
	assert_false(dog.is_leash_line_visible(), "never visible")
	_free(p)


func test_configure_on_a_dog_that_already_built_the_line_removes_it() -> void:
	var p: Dictionary = _setup()
	var dog: DogController = p["dog"]
	assert_true(_line(p) != null, "built first")
	dog.configure("Rex", "curious", Color(0.5, 0.5, 0.5))
	assert_false(dog.has_node("LeashLine"), "removed by configure")
	assert_false(dog.is_leash_line_visible(), "an NPC dog is never visible")
	dog.refresh_leash_line()  # a no-op, no error
	_free(p)


# --- the visibility matrix -----------------------------------------------------------------------------

func test_visible_when_attached_outdoors_and_placed() -> void:
	var p: Dictionary = _setup()
	assert_true(_shown(p), "attached, outdoors, placed, switch on")
	_free(p)


func test_hidden_when_not_attached_or_detached() -> void:
	var p: Dictionary = _setup({"attach": false})
	assert_false(_shown(p), "never attached")
	assert_true(Leash.attach(p["leash"]), "attach")
	assert_true(_shown(p), "attached")
	assert_true(Leash.detach(p["leash"]), "detach")
	assert_false(_shown(p), "detached hides it")
	_free(p)


func test_hidden_when_the_leash_was_never_collected() -> void:
	var p: Dictionary = _setup({"attach": false})
	(p["leash"] as FakeState).flags.erase(Leash.COLLECTED_FLAG)
	assert_false(Leash.attach(p["leash"]), "attach refused")
	assert_false(_shown(p), "nothing attached, nothing shown")
	_free(p)


func test_hidden_indoors_and_in_any_scene_that_is_not_outdoor() -> void:
	var p: Dictionary = _setup({"scene": INDOORS})
	assert_false(_shown(p), "indoors")
	(p["router"] as FakeRouter).scene_id = ""
	assert_false(_shown(p), "no scene yet")
	(p["router"] as FakeRouter).scene_id = "park"
	assert_false(_shown(p), "a scene that is not listed")
	(p["router"] as FakeRouter).scene_id = OUTDOORS
	assert_true(_shown(p), "outdoors again")
	_free(p)


func test_the_outdoor_scenes_come_from_the_needs_data() -> void:
	var p: Dictionary = _setup()
	var dog: DogController = p["dog"]
	var scenes: Array[String] = dog.needs.get_outdoor_scenes()
	assert_has(scenes, OUTDOORS, "the shipped data lists the neighborhood")
	for scene: String in scenes:
		(p["router"] as FakeRouter).scene_id = scene
		assert_true(_shown(p), "visible in %s" % scene)
	_free(p)


func test_hidden_without_a_router() -> void:
	var p: Dictionary = _setup({"router": false})
	assert_false(_shown(p), "no router, hidden")
	assert_true(p["dog"].get_leash_anchor() != null, "the leader still gives an endpoint")
	_free(p)


func test_hidden_when_unplaced() -> void:
	var p: Dictionary = _setup({"placed": false})
	assert_true((p["dog"] as DogController).get_mover().get_grid() == null, "the dog is on no grid")
	assert_false(_shown(p), "unplaced")
	_free(p)


func test_hidden_when_the_dog_is_not_placed_after_leaving_its_grid() -> void:
	var p: Dictionary = _setup()
	assert_true(_shown(p), "placed")
	(p["dog"] as DogController).get_mover().release()
	assert_false(_shown(p), "off its grid, hidden")
	_free(p)


func test_hidden_with_no_player_endpoint() -> void:
	var p: Dictionary = _setup()
	var dog: DogController = p["dog"]
	(p["router"] as FakeRouter).player = null
	dog.follow.unbind()
	assert_true(dog.get_leash_anchor() == null, "no endpoint")
	assert_false(_shown(p), "no endpoint, hidden")
	_free(p)


func test_the_switch_off_is_never_shown_even_after_a_reattach() -> void:
	var p: Dictionary = _setup()
	var dog: DogController = p["dog"]
	assert_true(_shown(p), "shown first")
	dog.leash_line_enabled = false
	assert_false(dog.is_leash_line_visible(), "switch off")
	assert_false(_line(p).visible, "the node hides at once")
	assert_true(Leash.detach(p["leash"]), "detach")
	assert_true(Leash.attach(p["leash"]), "re-attach")
	await _frames(2)  # the node's own _process runs too
	assert_false(_shown(p), "still hidden after a re-attach")
	(p["router"] as FakeRouter).scene_id = INDOORS
	(p["router"] as FakeRouter).scene_id = OUTDOORS
	await _frames(2)
	assert_false(_line(p).visible, "never re-shown by a scene change")
	dog.leash_line_enabled = true
	assert_true(_shown(p), "back on, shown again")
	_free(p)


func test_a_non_bool_flag_is_not_attached() -> void:
	var p: Dictionary = _setup({"attach": false})
	(p["leash"] as FakeState).flags[Leash.FLAG] = "true"
	assert_false(_shown(p), "a String is not attached")
	(p["leash"] as FakeState).flags[Leash.FLAG] = 1
	assert_false(_shown(p), "an int is not attached")
	_free(p)


func test_the_nodes_own_process_applies_the_state_without_a_manual_refresh() -> void:
	var p: Dictionary = _setup()
	await _frames(2)
	assert_true(_line(p).visible, "shown by _process")
	Leash.detach(p["leash"])
	await _frames(2)
	assert_false(_line(p).visible, "hidden by _process")
	_free(p)


# --- endpoints -----------------------------------------------------------------------------------------

func test_the_end_is_the_players_position_in_the_dogs_local_space() -> void:
	var p: Dictionary = _setup()
	var dog: DogController = p["dog"]
	var leader: Node2D = p["leader"]
	assert_true(_shown(p), "visible")
	var line: LeashLine = _line(p) as LeashLine
	assert_eq(line.position, Vector2.ZERO, "the line starts at the body centre")
	var expected: Vector2 = leader.global_position - dog.global_position
	assert_eq(line.get_end(), expected, "end = the player's local position")
	assert_eq(line.get_end(), WorldGrid.cell_to_world(LEADER_CELL) - WorldGrid.cell_to_world(DOG_CELL), "one cell to the right")
	_free(p)


func test_the_end_moves_when_the_player_moves() -> void:
	var p: Dictionary = _setup()
	var leader: Node2D = p["leader"]
	var dog: DogController = p["dog"]
	var line: LeashLine = _line(p) as LeashLine
	assert_true(_shown(p), "visible")
	var before: Vector2 = line.get_end()
	assert_true((p["mover"] as GridMover).try_step(U), "the player steps up")
	await _frames(2)
	dog.refresh_leash_line()
	assert_true(line.get_end() != before, "the end moved with the player")
	assert_eq(line.get_end(), leader.global_position - dog.global_position, "and is still the player's local position")
	await _wait_still(p)
	dog.refresh_leash_line()
	assert_eq(line.get_end(), leader.global_position - dog.global_position, "settled")
	_free(p)


func test_the_end_follows_the_dog_moving_too() -> void:
	var p: Dictionary = _setup()
	var dog: DogController = p["dog"]
	var leader: Node2D = p["leader"]
	var line: LeashLine = _line(p) as LeashLine
	assert_true(_shown(p), "visible")
	assert_true((p["mover"] as GridMover).try_step(R), "the player steps right")
	await _wait_still(p)
	dog.refresh_leash_line()
	assert_eq(line.get_end(), leader.global_position - dog.global_position, "the dog followed, the end is relative to it")
	_free(p)


func test_the_anchor_is_the_players_actor() -> void:
	var p: Dictionary = _setup()
	assert_eq((p["dog"] as DogController).get_leash_anchor(), p["leader"], "router player")
	_free(p)


func test_the_anchor_falls_back_to_the_leader_actor_without_the_router_player() -> void:
	var p: Dictionary = _setup()
	var dog: DogController = p["dog"]
	(p["router"] as FakeRouter).player = null
	assert_eq(dog.get_leash_anchor(), p["leader"], "follow.get_leader()'s actor")
	assert_true(_shown(p), "still visible")
	_free(p)


# --- held puppies keep the line -----------------------------------------------------------------------

func test_hold_keeps_the_line_while_follow_has_no_leader() -> void:
	var p: Dictionary = _setup()
	var dog: DogController = p["dog"]
	assert_true(_shown(p), "visible before")
	dog.hold()
	assert_true(dog.is_held(), "held")
	assert_true(dog.follow.get_leader() == null, "follow has no leader while held")
	assert_eq(dog.get_leash_anchor(), p["leader"], "the anchor is still the player")
	assert_true(_shown(p), "the line stays visible")
	assert_eq((_line(p) as LeashLine).get_end(), (p["leader"] as Node2D).global_position - dog.global_position, "and ends at the player")
	assert_true(dog.release(), "release")
	assert_true(_shown(p), "visible after")
	_free(p)


func test_a_held_puppy_keeps_the_line_with_no_router_player_via_the_remembered_leader() -> void:
	var p: Dictionary = _setup()
	var dog: DogController = p["dog"]
	dog.hold()
	(p["router"] as FakeRouter).player = null
	assert_true(dog.follow.get_leader() == null, "unbound")
	assert_eq(dog.get_leash_anchor(), p["leader"], "the remembered leader's actor")
	assert_true(_shown(p), "visible")
	_free(p)


func test_an_internal_hold_keeps_the_line() -> void:
	var p: Dictionary = _setup()
	var dog: DogController = p["dog"]
	for owner: String in ["homecoming", "discovery"]:
		assert_true(dog._hold_for(owner), "%s takes the hold" % owner)
		assert_true(dog.is_held(), "held")
		assert_true(_shown(p), "visible during the %s hold" % owner)
		assert_true(dog._release_own(owner), "%s gives it back" % owner)
		assert_true(_shown(p), "visible after")
	_free(p)


func test_an_encounter_style_external_hold_keeps_the_line() -> void:
	var p: Dictionary = _setup()
	var dog: DogController = p["dog"]
	dog.hold()  # the encounter's hold
	dog.approach(LEADER_CELL)
	await _wait_still(p)
	assert_true(_shown(p), "visible while staging")
	dog.retreat(LEADER_CELL)
	await _wait_still(p)
	assert_true(_shown(p), "visible while retreating")
	dog.release()
	_free(p)


func test_a_scene_change_placement_of_a_held_puppy_keeps_the_line() -> void:
	var p: Dictionary = _setup()
	var dog: DogController = p["dog"]
	dog.hold()
	var router: FakeRouter = p["router"]
	router.transitioning = true
	Events.scene_changed.emit(OUTDOORS)
	router.transitioning = false
	assert_true(dog.is_held(), "still held after the swap")
	assert_eq(dog.get_mover().get_grid(), p["grid"], "placed on the grid")
	assert_true(_shown(p), "the line is shown after the placement")
	assert_eq(dog.get_leash_anchor(), p["leader"], "the player")
	_free(p)


func test_the_anchor_survives_follow_unbind() -> void:
	var p: Dictionary = _setup()
	var dog: DogController = p["dog"]
	dog.follow.unbind()
	assert_true(dog.follow.get_leader() == null, "unbound")
	assert_eq(dog.get_leash_anchor(), p["leader"], "the router's player")
	assert_true(_shown(p), "still visible")
	_free(p)


func test_detach_hides_a_held_puppys_line() -> void:
	var p: Dictionary = _setup()
	var dog: DogController = p["dog"]
	dog.hold()
	assert_true(_shown(p), "shown while held")
	Leash.detach(p["leash"])
	assert_false(_shown(p), "detached hides it")
	_free(p)


# --- following is unchanged ---------------------------------------------------------------------------

## Walks the player ROUTE and records, in event order, every leader and dog step plus the dog's cell and
## trail at each. Returns {log, dog_cell, trail, seen_visible, end_ok}.
func _walk(attach: bool) -> Dictionary:
	var p: Dictionary = _setup({"attach": attach})
	var dog: DogController = p["dog"]
	var mover: GridMover = p["mover"]
	var dog_mover: GridMover = dog.get_mover()
	var log: Array = []
	var seen: Dictionary = {"visible": false, "end_ok": true}
	mover.step_started.connect(func(from: Vector2i, to: Vector2i) -> void:
		log.append(["leader", from, to, dog_mover.cell, dog.follow.get_trail().duplicate()]))
	dog_mover.step_started.connect(func(from: Vector2i, to: Vector2i) -> void:
		log.append(["dog", from, to, mover.cell, dog.follow.get_trail().duplicate()]))
	dog_mover.step_finished.connect(func(cell: Vector2i) -> void:
		log.append(["dog_done", cell, dog.follow.get_trail().duplicate()]))
	var queue: Array[Vector2i] = ROUTE.duplicate()
	mover.step_finished.connect(func(_cell: Vector2i) -> void:
		dog.refresh_leash_line()
		if _line(p).visible:
			seen["visible"] = true
			if (_line(p) as LeashLine).get_end() != (p["leader"] as Node2D).global_position - dog.global_position:
				seen["end_ok"] = false
		if not queue.is_empty():
			mover.try_step(queue.pop_front()))
	assert_true(mover.try_step(queue.pop_front()), "the walk starts")
	var frames: int = 0
	while frames < 400 and (not queue.is_empty() or mover.is_moving() or dog_mover.is_moving() or not dog.follow.get_trail().is_empty()):
		await _tree().process_frame
		frames += 1
	await _wait_still(p)
	var out: Dictionary = {"log": log, "dog_cell": dog_mover.cell, "leader_cell": mover.cell,
			"trail": dog.follow.get_trail().duplicate(), "seen_visible": seen["visible"], "end_ok": seen["end_ok"],
			"facing": dog_mover.facing, "occupied": (p["grid"] as WorldGrid).get_occupant(dog_mover.cell) == dog}
	_free(p)
	return out


func test_a_scripted_walk_is_identical_with_and_without_the_leash() -> void:
	var with_leash: Dictionary = await _walk(true)
	var without: Dictionary = await _walk(false)
	assert_true(with_leash["seen_visible"], "the line really was shown during the attached walk")
	assert_true(with_leash["end_ok"], "and always ended at the player")
	assert_false(without["seen_visible"], "and never during the detached walk")
	var a: Array = with_leash["log"]
	var b: Array = without["log"]
	assert_true(a.size() >= ROUTE.size() * 2, "both actors really walked (%d events)" % a.size())
	assert_eq(a.size(), b.size(), "the same number of events")
	for i: int in mini(a.size(), b.size()):
		assert_eq(a[i], b[i], "event %d: who stepped, the cells and the trail match" % i)
	assert_eq(with_leash["dog_cell"], without["dog_cell"], "same final dog cell")
	assert_eq(with_leash["leader_cell"], without["leader_cell"], "same final player cell")
	assert_eq(with_leash["trail"], without["trail"], "same final trail")
	assert_eq(with_leash["facing"], without["facing"], "same dog facing")
	assert_true(with_leash["occupied"] and without["occupied"], "the dog occupies its cell in both")


func test_the_line_never_changes_body_pose_cue_facing_or_occupancy() -> void:
	var p: Dictionary = _setup({"attach": false})
	var dog: DogController = p["dog"]
	var grid: WorldGrid = p["grid"]
	var body: ColorRect = dog.get_body()
	var cue: ColorRect = dog.get_node("PoseCue") as ColorRect
	var before: Dictionary = {"body_pos": body.position, "body_size": body.size, "body_color": body.color,
			"cue_visible": cue.visible, "cue_pos": cue.position, "cue_size": cue.size, "pose": dog.get_pose(),
			"facing": dog.get_mover().facing, "cell": dog.get_mover().cell, "occupant": grid.get_occupant(dog.get_mover().cell),
			"leader_cell_occupant": grid.get_occupant(LEADER_CELL), "state": dog.get_state(), "emote": dog.get_emote_text(),
			"trail": dog.follow.get_trail().duplicate(), "pos": dog.position}
	assert_true(Leash.attach(p["leash"]), "attach")
	dog.refresh_leash_line()
	await _frames(3)
	assert_true(_line(p).visible, "the line is shown")
	assert_eq(body.position, before["body_pos"], "Body position")
	assert_eq(body.size, before["body_size"], "Body size")
	assert_eq(body.color, before["body_color"], "Body color")
	assert_eq(cue.visible, before["cue_visible"], "PoseCue visibility")
	assert_eq(cue.position, before["cue_pos"], "PoseCue position")
	assert_eq(cue.size, before["cue_size"], "PoseCue size")
	assert_eq(dog.get_pose(), before["pose"], "pose")
	assert_eq(dog.get_mover().facing, before["facing"], "facing")
	assert_eq(dog.get_mover().cell, before["cell"], "cell")
	assert_eq(dog.position, before["pos"], "position")
	assert_eq(grid.get_occupant(dog.get_mover().cell), before["occupant"], "the dog's cell occupant")
	assert_eq(grid.get_occupant(LEADER_CELL), before["leader_cell_occupant"], "the player's cell occupant")
	assert_eq(dog.get_state(), before["state"], "brain state")
	assert_eq(dog.get_emote_text(), before["emote"], "emote")
	assert_eq(dog.follow.get_trail(), before["trail"], "trail")
	assert_false(grid.has_actor(_line(p)), "the line is not on the grid")
	var occupied: int = 0
	for x: int in BOUNDS.size.x:
		for y: int in BOUNDS.size.y:
			if grid.get_occupant(Vector2i(x, y)) != null:
				occupied += 1
	assert_eq(occupied, 2, "exactly the player and the dog occupy cells")
	_free(p)


func test_the_line_sits_above_body_and_below_the_pose_cue() -> void:
	var p: Dictionary = _setup()
	var dog: DogController = p["dog"]
	var line: Node2D = _line(p)
	assert_true(line.get_index() > dog.get_body().get_index(), "above Body")
	assert_true(line.get_index() < dog.get_node("PoseCue").get_index(), "below PoseCue")
	_free(p)

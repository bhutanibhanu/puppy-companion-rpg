## World M2 T8: the ParkArrival node (scripts/world/park_arrival.gd, design §4, D-071).
## It is hosted by a REAL neighborhood world (the gate is area:park_arrival at (10,13),(11,13),
## the entrance waypoint:park_entrance is (10,14)). Tests inject a fake UI, a fake encounter
## director and a fresh game_state.gd for flags, and drive the node with
## `Events.player_moved.emit(cell)` and `tick(dt)` (auto_tick is off). The only touch on the GameState
## AUTOLOAD is its input lock (the "test_block" reason, pushed and popped); its flags and lock set
## are compared before and after every test. Every await has a frame budget; every node is freed.
extends "res://tests/test_case.gd"

const ParkArrival := preload("res://scripts/world/park_arrival.gd")
const GameStateScript := preload("res://scripts/core/game_state.gd")
const NeighborhoodScene := preload("res://scenes/world/neighborhood.tscn")

const SCRIPT_PATH: String = "res://scripts/world/park_arrival.gd"
const DIALOGUE_ID: String = "neighborhood.park_arrival"
const GATE_A := Vector2i(10, 13)
const GATE_B := Vector2i(11, 13)
const INSIDE := Vector2i(10, 14)
const OUTSIDE_SIDEWALK := Vector2i(12, 12)
const FAR_CELL := Vector2i(5, 6)
const CHECK: float = 0.25


## A fake UI. `open` is what is_dialogue_open() reports. play_dialogue records its arguments and
## the flag's value at the moment it runs, then lets one frame pass.
class FakeUI extends Node:
	var open: bool = false
	var calls: Array = []
	var flag_at_play: Array = []
	var state: Object = null

	func is_dialogue_open() -> bool:
		return open

	func play_dialogue(dialogue_id: String, speaker: String, lines: PackedStringArray,
			fallback_id: String = "", source: Node = null) -> void:
		calls.append({"dialogue_id": dialogue_id, "speaker": speaker, "lines": lines,
			"fallback_id": fallback_id, "source": source})
		if state != null:
			flag_at_play.append(state.call("get_flag", "walk.arrived_park", "unset"))
		await (Engine.get_main_loop() as SceneTree).process_frame


## A fake encounter director with a settable is_active().
class FakeDirector extends Node:
	var active: bool = false

	func is_active() -> bool:
		return active


## A fake main scene whose get_encounter_director() returns `director` (may be null).
class FakeMain extends Node:
	var director: Node = null

	func get_encounter_director() -> Node:
		return director


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _frames(n: int) -> void:
	for i: int in n:
		await _tree().process_frame


## What the test must leave unchanged on the autoload: [flags, lock reasons].
func _snap() -> Array:
	return [GameState.flags.duplicate(true), GameState.get_input_lock_reasons()]


func _assert_autoload_unchanged(before: Array) -> void:
	assert_eq(GameState.flags, before[0], "the GameState autoload flags are untouched")
	assert_eq(GameState.get_input_lock_reasons(), before[1], "the autoload lock set is restored")


func _connections() -> int:
	return Events.player_moved.get_connections().size()


## A real neighborhood with a ParkArrival in it. `with_director` assigns the fake director.
## Returns {world, pa, ui, state, director}.
func _rig(with_director: bool = true) -> Dictionary:
	var world: Node = NeighborhoodScene.instantiate()
	_tree().root.add_child(world)
	# Defensive: a scene-owned ParkArrival (T9) would also hear the emits and use the autoload.
	for child: Node in world.get_children():
		if child.get_script() == ParkArrival:
			world.remove_child(child)
			child.free()
	var state: Object = GameStateScript.new()
	var ui := FakeUI.new()
	ui.state = state
	var director := FakeDirector.new()
	var pa: Node = ParkArrival.new()
	pa.auto_tick = false
	pa.state = state
	pa.ui = ui
	if with_director:
		pa.encounter_director = director
	world.add_child(ui)
	world.add_child(director)
	world.add_child(pa)
	return {"world": world, "pa": pa, "ui": ui, "state": state, "director": director}


func _free_rig(rig: Dictionary) -> void:
	(rig["world"] as Node).free()
	(rig["state"] as Node).free()
	await _frames(1)


func _flag(rig: Dictionary) -> Variant:
	return (rig["state"] as Object).call("get_flag", "walk.arrived_park", false)


func _play_count(rig: Dictionary) -> int:
	return (rig["ui"] as FakeUI).calls.size()


# --- 1. Plays at the gate, once --------------------------------------------------------------

func test_steps_onto_the_gate_plays_once_flag_first() -> void:
	var before: Array = _snap()
	var conns: int = _connections()
	var rig: Dictionary = _rig()
	assert_eq(_connections(), conns + 1, "connected to player_moved while in the tree")
	var pa: Node = rig["pa"]
	var ui: FakeUI = rig["ui"]
	assert_false(pa.is_pending())
	Events.player_moved.emit(GATE_A)
	assert_eq(ui.calls.size(), 1, "played at the gate")
	var call: Dictionary = ui.calls[0]
	assert_eq(call["dialogue_id"], DIALOGUE_ID)
	assert_eq(call["fallback_id"], DIALOGUE_ID)
	assert_eq(call["speaker"], "")
	assert_eq(call["lines"], pa.lines, "the lines are passed")
	assert_eq(call["lines"].size(), 2, "two placeholder lines")
	assert_true(call["source"] == pa, "the source is the node")
	assert_eq(ui.flag_at_play, [true], "the flag was already set when play_dialogue ran")
	assert_eq(_flag(rig), true)
	assert_false(pa.is_pending(), "no longer pending")
	assert_true(pa.has_arrived())
	await _frames(3)
	assert_false(pa.is_playing(), "the dialogue finished within budget")
	Events.player_moved.emit(GATE_B)
	Events.player_moved.emit(GATE_A)
	pa.tick(CHECK)
	pa.tick(CHECK)
	await _frames(2)
	assert_eq(ui.calls.size(), 1, "a second gate step and more ticks play nothing more")
	assert_eq((rig["state"] as Object).get("flags"), {"walk.arrived_park": true})
	assert_eq(pa.get_errors(), PackedStringArray())
	await _free_rig(rig)
	assert_eq(_connections(), conns, "no leftover connection after freeing")
	_assert_autoload_unchanged(before)


# --- 2. Blocked at the gate, then plays after the clear with no new gate step ----------------

func test_blocked_by_an_autoload_input_lock_then_plays_after_clear() -> void:
	var before: Array = _snap()
	var rig: Dictionary = _rig()
	var pa: Node = rig["pa"]
	GameState.push_input_lock("test_block")
	Events.player_moved.emit(GATE_A)
	assert_true(pa.is_pending(), "pending while blocked")
	assert_eq(_play_count(rig), 0)
	pa.tick(CHECK)
	assert_eq(_play_count(rig), 0, "still blocked at the re-check")
	assert_eq(_flag(rig), false, "the flag stays unset")
	GameState.pop_input_lock("test_block")
	assert_eq(GameState.get_input_lock_reasons(), before[1], "the autoload lock set is restored")
	Events.player_moved.emit(INSIDE)
	assert_eq(_play_count(rig), 1, "the player_moved inside the park re-checks and plays")
	assert_eq(_flag(rig), true)
	await _frames(3)
	Events.player_moved.emit(GATE_A)
	pa.tick(CHECK)
	assert_eq(_play_count(rig), 1, "once only")
	await _free_rig(rig)
	_assert_autoload_unchanged(before)


func test_blocked_by_an_open_dialogue_then_plays_on_tick_without_a_gate_step() -> void:
	var before: Array = _snap()
	var rig: Dictionary = _rig()
	var pa: Node = rig["pa"]
	var ui: FakeUI = rig["ui"]
	ui.open = true
	Events.player_moved.emit(GATE_B)
	assert_true(pa.is_pending())
	pa.tick(CHECK)
	assert_eq(_play_count(rig), 0)
	assert_eq(_flag(rig), false)
	ui.open = false
	pa.tick(0.1)
	assert_eq(_play_count(rig), 0, "not due yet (0.1 s since the last check)")
	pa.tick(0.15)
	assert_eq(_play_count(rig), 1, "plays at the next 0.25 s check, no new gate step")
	assert_eq(_flag(rig), true)
	await _frames(3)
	pa.tick(1.0)
	assert_eq(_play_count(rig), 1)
	await _free_rig(rig)
	_assert_autoload_unchanged(before)


func test_blocked_by_an_active_encounter_then_plays_after_the_clear() -> void:
	var before: Array = _snap()
	var rig: Dictionary = _rig()
	var pa: Node = rig["pa"]
	var director: FakeDirector = rig["director"]
	director.active = true
	Events.player_moved.emit(GATE_A)
	assert_true(pa.is_pending())
	pa.tick(CHECK)
	assert_eq(_play_count(rig), 0, "nothing plays while the encounter is active")
	assert_eq(_flag(rig), false)
	director.active = false
	pa.tick(CHECK)
	assert_eq(_play_count(rig), 1, "plays once the encounter ends, the player still in the park")
	assert_eq(_flag(rig), true)
	await _frames(3)
	pa.tick(CHECK)
	assert_eq(_play_count(rig), 1)
	await _free_rig(rig)
	_assert_autoload_unchanged(before)


# --- 3. Leaving the park cancels --------------------------------------------------------------

func test_leaving_the_park_cancels_and_stepping_on_the_gate_again_rearms() -> void:
	var before: Array = _snap()
	var rig: Dictionary = _rig()
	var pa: Node = rig["pa"]
	var ui: FakeUI = rig["ui"]
	ui.open = true
	Events.player_moved.emit(GATE_A)
	assert_true(pa.is_pending())
	Events.player_moved.emit(INSIDE)
	assert_true(pa.is_pending(), "an interior cell keeps it pending")
	Events.player_moved.emit(OUTSIDE_SIDEWALK)
	assert_false(pa.is_pending(), "a cell outside the park cancels")
	ui.open = false
	pa.tick(CHECK)
	pa.tick(CHECK)
	Events.player_moved.emit(OUTSIDE_SIDEWALK)
	assert_eq(_play_count(rig), 0, "nothing plays after the cancel")
	assert_eq(_flag(rig), false, "the flag stays unset")
	Events.player_moved.emit(GATE_B)
	assert_eq(_play_count(rig), 1, "stepping on the gate again re-arms and plays")
	assert_eq(_flag(rig), true)
	await _frames(3)
	await _free_rig(rig)
	_assert_autoload_unchanged(before)


func test_the_spawn_cell_is_outside_the_park() -> void:
	var before: Array = _snap()
	var rig: Dictionary = _rig()
	var pa: Node = rig["pa"]
	var world: Node = rig["world"]
	(rig["ui"] as FakeUI).open = true
	Events.player_moved.emit(GATE_A)
	assert_true(pa.is_pending())
	Events.player_moved.emit(world.call("get_marker_cell", "spawn:from_house"))
	assert_false(pa.is_pending(), "the house spawn is outside the park")
	await _free_rig(rig)
	_assert_autoload_unchanged(before)


# --- 4. Other cells never arm it -------------------------------------------------------------

func test_a_cell_outside_the_marker_never_makes_it_pending() -> void:
	var before: Array = _snap()
	var rig: Dictionary = _rig()
	var pa: Node = rig["pa"]
	for cell: Vector2i in [FAR_CELL, INSIDE, OUTSIDE_SIDEWALK]:
		Events.player_moved.emit(cell)
		assert_false(pa.is_pending(), "cell %s does not arm it" % cell)
	pa.tick(CHECK)
	pa.tick(CHECK)
	assert_eq(_play_count(rig), 0)
	assert_eq(_flag(rig), false)
	await _free_rig(rig)
	_assert_autoload_unchanged(before)


# --- 5. Flag already set ----------------------------------------------------------------------

func test_flag_already_set_never_pending_never_plays() -> void:
	var before: Array = _snap()
	var rig: Dictionary = _rig()
	var pa: Node = rig["pa"]
	(rig["state"] as Object).call("set_flag", "walk.arrived_park", true)
	assert_true(pa.has_arrived())
	Events.player_moved.emit(GATE_A)
	assert_false(pa.is_pending())
	Events.player_moved.emit(GATE_B)
	pa.tick(CHECK)
	assert_eq(_play_count(rig), 0)
	assert_eq((rig["state"] as Object).get("flags"), {"walk.arrived_park": true})
	await _free_rig(rig)
	_assert_autoload_unchanged(before)


# --- 6. Two blocks stacked --------------------------------------------------------------------

func test_dialogue_open_and_encounter_active_play_only_when_both_clear() -> void:
	var before: Array = _snap()
	var rig: Dictionary = _rig()
	var pa: Node = rig["pa"]
	var ui: FakeUI = rig["ui"]
	var director: FakeDirector = rig["director"]
	ui.open = true
	director.active = true
	Events.player_moved.emit(GATE_A)
	pa.tick(CHECK)
	assert_eq(_play_count(rig), 0)
	ui.open = false
	pa.tick(CHECK)
	assert_eq(_play_count(rig), 0, "the encounter still blocks")
	director.active = false
	ui.open = true
	pa.tick(CHECK)
	assert_eq(_play_count(rig), 0, "the dialogue still blocks")
	ui.open = false
	pa.tick(CHECK)
	assert_eq(_play_count(rig), 1, "plays once both are clear")
	assert_eq(_flag(rig), true)
	await _frames(3)
	await _free_rig(rig)
	_assert_autoload_unchanged(before)


func test_all_three_blocks_stacked() -> void:
	var before: Array = _snap()
	var rig: Dictionary = _rig()
	var pa: Node = rig["pa"]
	var ui: FakeUI = rig["ui"]
	var director: FakeDirector = rig["director"]
	GameState.push_input_lock("test_block")
	ui.open = true
	director.active = true
	Events.player_moved.emit(GATE_A)
	GameState.pop_input_lock("test_block")
	pa.tick(CHECK)
	assert_eq(_play_count(rig), 0)
	ui.open = false
	pa.tick(CHECK)
	assert_eq(_play_count(rig), 0)
	director.active = false
	pa.tick(CHECK)
	assert_eq(_play_count(rig), 1)
	await _frames(3)
	await _free_rig(rig)
	_assert_autoload_unchanged(before)


# --- 7. The encounter-director fallback -------------------------------------------------------

func test_fallback_director_comes_from_the_current_scene() -> void:
	var before: Array = _snap()
	var tree: SceneTree = _tree()
	var previous: Node = tree.current_scene
	var main := FakeMain.new()
	var director := FakeDirector.new()
	main.director = director
	tree.root.add_child(main)
	tree.current_scene = main

	var rig: Dictionary = _rig(false)
	var pa: Node = rig["pa"]
	assert_true(pa.encounter_director == null, "no injected director")
	director.active = true
	Events.player_moved.emit(GATE_A)
	pa.tick(CHECK)
	assert_eq(_play_count(rig), 0, "an active fallback director blocks")
	assert_eq(_flag(rig), false)
	director.active = false
	pa.tick(CHECK)
	assert_eq(_play_count(rig), 1, "an inactive fallback director plays")
	await _frames(3)
	await _free_rig(rig)

	main.director = null
	var rig2: Dictionary = _rig(false)
	Events.player_moved.emit(GATE_B)
	assert_eq(_play_count(rig2), 1, "a main scene that returns null director: not active, plays")
	await _frames(3)
	await _free_rig(rig2)

	tree.current_scene = previous
	assert_true(tree.current_scene == previous, "current_scene restored")
	main.free()
	director.free()
	_assert_autoload_unchanged(before)


func test_fallback_with_no_current_scene_or_no_method_plays() -> void:
	var before: Array = _snap()
	var tree: SceneTree = _tree()
	var previous: Node = tree.current_scene
	tree.current_scene = null
	var rig: Dictionary = _rig(false)
	Events.player_moved.emit(GATE_A)
	assert_eq(_play_count(rig), 1, "no current scene: not active, plays")
	await _frames(3)
	await _free_rig(rig)

	var plain := Node.new()
	tree.root.add_child(plain)
	tree.current_scene = plain
	var rig2: Dictionary = _rig(false)
	Events.player_moved.emit(GATE_A)
	assert_eq(_play_count(rig2), 1, "a main scene with no get_encounter_director: plays")
	await _frames(3)
	await _free_rig(rig2)

	tree.current_scene = previous
	plain.free()
	assert_true(tree.current_scene == previous, "current_scene restored")
	_assert_autoload_unchanged(before)


# --- 8. No world / no cells -------------------------------------------------------------------

func test_no_world_never_pending_no_crash() -> void:
	var before: Array = _snap()
	var host := Node.new()
	_tree().root.add_child(host)
	var state: Object = GameStateScript.new()
	var ui := FakeUI.new()
	var pa: Node = ParkArrival.new()
	pa.auto_tick = false
	pa.state = state
	pa.ui = ui
	host.add_child(ui)
	host.add_child(pa)
	Events.player_moved.emit(GATE_A)
	assert_false(pa.is_pending())
	pa.tick(CHECK)
	assert_eq(ui.calls.size(), 0)
	assert_eq(state.call("get_flag", "walk.arrived_park", false), false)
	host.free()
	state.free()
	await _frames(1)
	_assert_autoload_unchanged(before)


func test_a_marker_with_no_cells_never_pending() -> void:
	var before: Array = _snap()
	var rig: Dictionary = _rig()
	var pa: Node = rig["pa"]
	pa.marker = "area:does_not_exist"
	Events.player_moved.emit(GATE_A)
	Events.player_moved.emit(INSIDE)
	assert_false(pa.is_pending())
	pa.tick(CHECK)
	assert_eq(_play_count(rig), 0)
	assert_eq(pa.get_errors().size(), 1, "one error, kept in get_errors()")
	await _free_rig(rig)
	_assert_autoload_unchanged(before)


# --- 9. Placeholder lines ---------------------------------------------------------------------

func test_placeholder_lines_are_two_neutral_lines() -> void:
	var pa: Node = ParkArrival.new()
	assert_eq(pa.marker, "area:park_arrival")
	assert_eq(pa.dialogue_id, DIALOGUE_ID)
	assert_eq(pa.entrance_marker, "waypoint:park_entrance")
	assert_true(pa.auto_tick)
	assert_eq(pa.lines.size(), 2)
	for line: String in pa.lines:
		assert_false(line.is_empty())
	pa.free()


# --- Processing -------------------------------------------------------------------------------

func test_processing_is_off_unless_pending() -> void:
	var before: Array = _snap()
	var rig: Dictionary = _rig()
	var pa: Node = rig["pa"]
	pa.auto_tick = true
	assert_false(pa.is_processing(), "off when not pending")
	(rig["ui"] as FakeUI).open = true
	Events.player_moved.emit(GATE_A)
	assert_true(pa.is_pending())
	assert_true(pa.is_processing(), "on while pending with auto_tick")
	Events.player_moved.emit(OUTSIDE_SIDEWALK)
	assert_false(pa.is_processing(), "off again after the cancel")
	Events.player_moved.emit(GATE_A)
	(rig["ui"] as FakeUI).open = false
	var waited: int = 0
	while _play_count(rig) == 0 and waited < 60:
		await _frames(1)
		waited += 1
	assert_eq(_play_count(rig), 1, "auto_tick plays from _process within budget")
	assert_false(pa.is_processing(), "off after playing")
	await _frames(3)
	await _free_rig(rig)
	_assert_autoload_unchanged(before)


# --- 10. Source scan --------------------------------------------------------------------------

func test_source_has_no_puppy_contact_and_no_emit() -> void:
	var file: FileAccess = FileAccess.open(SCRIPT_PATH, FileAccess.READ)
	assert_true(file != null, "the script is readable")
	if file == null:
		return
	var code: PackedStringArray = PackedStringArray()
	for line: String in file.get_as_text().split("\n"):
		if not line.strip_edges().begins_with("#"):
			code.append(line)
	var text: String = "\n".join(code)
	for banned: String in ["react", "get_persistent_actors", "\"puppy\"", ".puppy", "apply(", ".emit("]:
		assert_false(text.contains(banned), "the code has no '%s'" % banned)
	assert_true(text.contains("Events.player_moved"), "Events is used for player_moved")

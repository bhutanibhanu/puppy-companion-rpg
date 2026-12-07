## world-m2 T5: the Discovery node (scripts/world/discovery.gd, design §2). It plays its dialogue
## through the injected UI seam and records `walk.discovered.<id>` once, only after the dialogue
## returns. It calls nothing on a puppy (a puppy double fails on any call, plus a source scan),
## stays an Interactable, and never touches the GameState autoload (a fresh game_state.gd instance
## is injected as `state`; the autoload's flags are compared before and after every test).
## The UI is a fake Node with a coroutine `play_dialogue` that records the flag value at the
## moment it runs. Every await has a frame budget and every node is freed.
extends "res://tests/test_case.gd"

const Discovery := preload("res://scripts/world/discovery.gd")
const GameStateScript := preload("res://scripts/core/game_state.gd")

const SCRIPT_PATH: String = "res://scripts/world/discovery.gd"
const INTERACTABLE_PATH: String = "res://scripts/core/interactable.gd"
const WAIT_FRAMES: int = 30


## A fake UI facade. `hold_frames` frames pass inside play_dialogue (0 = no await at all).
## `watch` is the Discovery + state the flag is read from at the moment play_dialogue runs.
class FakeUI extends Node:
	var hold_frames: int = 0
	var calls: Array = []
	var flag_at_play: Array = []
	var state: Object = null
	var flag: String = ""

	func play_dialogue(dialogue_id: String, speaker: String, lines: PackedStringArray,
			fallback_id: String = "", source: Node = null) -> void:
		calls.append({"dialogue_id": dialogue_id, "speaker": speaker, "lines": lines,
			"fallback_id": fallback_id, "source": source})
		if state != null:
			flag_at_play.append(state.call("get_flag", flag, "unset"))
		for i: int in hold_frames:
			await (Engine.get_main_loop() as SceneTree).process_frame


## A puppy double: any of these being called is a failure. It sits in the tree as a sibling,
## in the "puppy" group, and is never handed to the Discovery.
class PuppyDouble extends Node:
	var calls: Array = []

	func react(kind: Variant = null) -> void:
		calls.append("react")

	func apply(a: Variant = null, b: Variant = null) -> void:
		calls.append("apply")

	func add_confidence(a: Variant = null) -> void:
		calls.append("add_confidence")

	func set_stat(a: Variant = null, b: Variant = null) -> void:
		calls.append("set_stat")

	func notice(a: Variant = null) -> void:
		calls.append("notice")

	func get_stats() -> Dictionary:
		calls.append("get_stats")
		return {}


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _frames(n: int) -> void:
	for i: int in n:
		await _tree().process_frame


## A Discovery with a fresh state and a FakeUI, in the tree under `host` next to a puppy double.
## Returns [discovery, ui, state, puppy, host].
func _rig(id: String, hold: int = 0) -> Array:
	var host := Node.new()
	_tree().root.add_child(host)
	var puppy := PuppyDouble.new()
	puppy.name = "Puppy"
	puppy.add_to_group("puppy")
	host.add_child(puppy)
	var state: Object = GameStateScript.new()
	var ui := FakeUI.new()
	ui.hold_frames = hold
	ui.state = state
	var d: Discovery = Discovery.new()
	d.discovery_id = id
	d.interaction_id = "test.discovery.%s" % id
	d.dialogue_id = "test.discovery.%s" % id
	d.speaker = "Narrator"
	d.lines = PackedStringArray(["A line."])
	d.ui = ui
	d.state = state
	ui.flag = d.flag_name()
	host.add_child(ui)
	host.add_child(d)
	return [d, ui, state, puppy, host]


func _done(rig: Array) -> void:
	var puppy: PuppyDouble = rig[3]
	assert_eq(puppy.calls, [], "the puppy was never called")
	var state: Object = rig[2]
	if state is Node:
		(state as Node).free()
	(rig[4] as Node).free()
	await _frames(1)


func _autoload_snapshot() -> Dictionary:
	return GameState.flags.duplicate(true)


func _flags(state: Object) -> Dictionary:
	return (state.get("flags") as Dictionary).duplicate(true)


# --- First visit ---------------------------------------------------------------------------

func test_first_visit_sets_the_flag_only_after_the_dialogue_returns() -> void:
	var before: Dictionary = _autoload_snapshot()
	var rig: Array = _rig("hedgehog", 3)
	var d: Discovery = rig[0]
	var ui: FakeUI = rig[1]
	var state: Object = rig[2]
	assert_eq(d.flag_name(), "walk.discovered.hedgehog")
	assert_false(d.is_discovered())
	d.interact()
	assert_eq(ui.calls.size(), 1, "the dialogue started")
	assert_true(d.is_busy())
	assert_false(d.is_discovered(), "unset while the dialogue plays")
	await _frames(1)
	assert_false(d.is_discovered(), "still unset mid-dialogue")
	var waited: int = 0
	while d.is_busy() and waited < WAIT_FRAMES:
		await _frames(1)
		waited += 1
	assert_false(d.is_busy(), "the dialogue finished within budget")
	assert_eq(ui.flag_at_play, ["unset"], "the flag was unset at the moment play_dialogue ran")
	assert_true(d.is_discovered(), "true after play_dialogue returned")
	assert_eq(state.call("get_flag", "walk.discovered.hedgehog"), true)
	assert_eq(_flags(state), {"walk.discovered.hedgehog": true})
	assert_eq(GameState.flags, before, "the GameState autoload is untouched")
	await _done(rig)


func test_the_dialogue_goes_through_the_base_class_seam() -> void:
	var rig: Array = _rig("cat")
	var d: Discovery = rig[0]
	var ui: FakeUI = rig[1]
	d.interact()
	await _frames(1)
	assert_eq(ui.calls.size(), 1)
	var call: Dictionary = ui.calls[0]
	assert_eq(call["dialogue_id"], "test.discovery.cat")
	assert_eq(call["speaker"], "Narrator")
	assert_eq(call["lines"], PackedStringArray(["A line."]))
	assert_eq(call["fallback_id"], "test.discovery.cat")
	assert_eq(call["source"], d)
	await _done(rig)


func test_placeholder_lines_with_a_plain_ui_still_set_the_flag_once() -> void:
	var rig: Array = _rig("duckling")
	var d: Discovery = rig[0]
	var ui: FakeUI = rig[1]
	d.dialogue_id = ""  # no data dialogue: placeholder lines only
	d.lines = PackedStringArray(["One.", "Two."])
	d.interact()
	await _frames(1)
	assert_false(d.is_busy())
	assert_eq(ui.calls.size(), 1)
	assert_eq(ui.calls[0]["lines"], PackedStringArray(["One.", "Two."]))
	assert_eq(ui.calls[0]["dialogue_id"], "")
	assert_true(d.is_discovered())
	assert_eq(_flags(rig[2]), {"walk.discovered.duckling": true}, "set once")
	await _done(rig)


# --- Repeat visit and busy -----------------------------------------------------------------

func test_a_repeat_visit_plays_again_and_changes_nothing() -> void:
	var rig: Array = _rig("frog", 1)
	var d: Discovery = rig[0]
	var ui: FakeUI = rig[1]
	var state: Object = rig[2]
	d.interact()
	await _frames(3)
	assert_true(d.is_discovered())
	var snapshot: Dictionary = _flags(state)
	d.interact()
	assert_eq(ui.calls.size(), 2, "the dialogue plays again")
	assert_true(d.is_busy())
	await _frames(3)
	assert_false(d.is_busy())
	assert_eq(ui.flag_at_play, ["unset", true], "second visit saw the flag already set")
	assert_eq(_flags(state), snapshot, "the flags dictionary is exactly unchanged")
	await _done(rig)


func test_a_second_interact_while_busy_is_ignored() -> void:
	var rig: Array = _rig("bunny", 4)
	var d: Discovery = rig[0]
	var ui: FakeUI = rig[1]
	var state: Object = rig[2]
	d.interact()
	d.interact()
	await _frames(1)
	d.interact()
	assert_eq(ui.calls.size(), 1, "play_dialogue called once")
	var waited: int = 0
	while d.is_busy() and waited < WAIT_FRAMES:
		await _frames(1)
		waited += 1
	assert_false(d.is_busy())
	assert_eq(ui.calls.size(), 1, "still once")
	assert_eq(ui.flag_at_play.size(), 1)
	assert_eq(_flags(state), {"walk.discovered.bunny": true}, "one flag write")
	await _done(rig)


func test_a_flag_set_during_the_dialogue_is_not_overwritten() -> void:
	var rig: Array = _rig("hedgehog", 3)
	var d: Discovery = rig[0]
	var state: Object = rig[2]
	d.interact()
	await _frames(1)
	state.call("set_flag", "walk.discovered.hedgehog", true)
	var snapshot: Dictionary = _flags(state)
	var waited: int = 0
	while d.is_busy() and waited < WAIT_FRAMES:
		await _frames(1)
		waited += 1
	assert_eq(_flags(state), snapshot, "the flag was already set: nothing more written")
	await _done(rig)


func test_is_discovered_needs_exactly_true() -> void:
	var rig: Array = _rig("cat")
	var d: Discovery = rig[0]
	var state: Object = rig[2]
	for odd: Variant in [1, "true", 1.0, null, false]:
		state.call("set_flag", "walk.discovered.cat", odd)
		assert_false(d.is_discovered(), "%s is not discovered" % var_to_str(odd))
	state.call("set_flag", "walk.discovered.cat", true)
	assert_true(d.is_discovered())
	await _done(rig)


# --- Empty id and independence -------------------------------------------------------------

func test_empty_discovery_id_sets_no_flag_reports_once_and_still_plays() -> void:
	var rig: Array = _rig("")
	var d: Discovery = rig[0]
	var ui: FakeUI = rig[1]
	var state: Object = rig[2]
	var before: Dictionary = _flags(state)
	assert_eq(d.get_errors().size(), 0)
	d.interact()
	await _frames(1)
	assert_false(d.is_busy())
	assert_eq(ui.calls.size(), 1, "the dialogue still plays")
	assert_eq(_flags(state), before, "no flag written")
	assert_eq(d.get_errors().size(), 1, "one error reported")
	assert_true("test.discovery." in d.get_errors()[0], "it names the node's interaction_id")
	d.interact()
	await _frames(1)
	assert_eq(ui.calls.size(), 2, "plays again")
	assert_eq(d.get_errors().size(), 1, "still only one error")
	assert_eq(_flags(state), before)
	assert_false(d.is_discovered())
	await _done(rig)


func test_two_discoveries_never_touch_each_others_flag() -> void:
	var rig: Array = _rig("hedgehog")
	var a: Discovery = rig[0]
	var state: Object = rig[2]
	var host: Node = rig[4]
	var b: Discovery = Discovery.new()
	b.discovery_id = "cat"
	b.interaction_id = "test.discovery.cat"
	b.ui = rig[1]
	b.state = state
	host.add_child(b)
	assert_eq(b.flag_name(), "walk.discovered.cat")
	a.interact()
	await _frames(1)
	assert_true(a.is_discovered())
	assert_false(b.is_discovered(), "the other is untouched")
	assert_eq(_flags(state), {"walk.discovered.hedgehog": true})
	b.interact()
	await _frames(1)
	assert_true(b.is_discovered())
	assert_eq(_flags(state), {"walk.discovered.hedgehog": true, "walk.discovered.cat": true})
	await _done(rig)


# --- Still an Interactable -----------------------------------------------------------------

func test_it_stays_an_interactable() -> void:
	var d: Discovery = Discovery.new()
	assert_eq(d.get_script().get_base_script().resource_path, INTERACTABLE_PATH)
	assert_eq(d.get_script().resource_path, SCRIPT_PATH)
	assert_eq(d.marker, "")
	d.cells = [Vector2i(3, 8)] as Array[Vector2i]
	assert_eq(d.get_cells(), [Vector2i(3, 8)] as Array[Vector2i])
	assert_true(d.has_cell(Vector2i(3, 8)))
	assert_false(d.has_cell(Vector2i(4, 8)))
	d.interaction_id = "neighborhood.discovery.hedgehog"
	assert_eq(d.get_dialogue_key(), "neighborhood.discovery.hedgehog")
	d.dialogue_id = "x.y"
	assert_eq(d.get_dialogue_key(), "x.y")
	assert_true(d.get_groups().is_empty(), "in no group by itself outside the tree")
	d.free()
	var rig: Array = _rig("cat")
	var inside: Discovery = rig[0]
	var groups: Array = []
	for g: StringName in inside.get_groups():
		if not str(g).begins_with("_"):
			groups.append(g)
	assert_eq(groups, [&"interactables"], "only the base class's own group; the scene adds the rest")
	await _done(rig)


func test_find_at_finds_a_discovery_by_cell() -> void:
	var rig: Array = _rig("cat")
	var d: Discovery = rig[0]
	d.cells = [Vector2i(2, 2)] as Array[Vector2i]
	var world := Node2D.new()
	world.set_script(_world_stub())
	_tree().root.add_child(world)
	d.reparent(world)
	assert_eq(Discovery.find_at(world, Vector2i(2, 2)), d)
	assert_eq(Discovery.find_at(world, Vector2i(3, 2)), null)
	world.free()
	await _done(rig)


func _world_stub() -> GDScript:
	var s := GDScript.new()
	s.source_code = "extends Node2D\nfunc get_grid():\n\treturn null\nfunc get_marker_cells(_m):\n\treturn [] as Array[Vector2i]\n"
	s.reload()
	return s


# --- No puppy ------------------------------------------------------------------------------

func test_source_has_no_puppy_reaction_or_signal() -> void:
	var text: String = FileAccess.get_file_as_string(SCRIPT_PATH)
	assert_false(text.is_empty(), "the script is readable")
	var code: PackedStringArray = PackedStringArray()
	for line: String in text.split("\n"):
		if not line.strip_edges().begins_with("#"):
			code.append(line)
	var joined: String = "\n".join(code)
	for banned: String in ["react", "get_persistent_actors", "Events.", "emit(", "\"puppy\"", ".puppy", "apply("]:
		assert_false(banned in joined, "the code must not contain '%s'" % banned)

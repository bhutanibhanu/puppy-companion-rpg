## puppy-m2 T9: kneel to reassure with cooldown feedback (design.md §4.5, §4.1a, owner correction C4).
## E near the puppy lowers only Stress (by relief scaled with Bond), turns the puppy to the player,
## shows `happy` and a toast, and starts a cooldown that only tick(dt) advances. E while it cools down
## changes nothing and shows one non-numeric line at most once per feedback_every_s. A prop, an NPC or an
## interact-trigger door in front of the player always wins and the event stays unhandled.
## The UI is a fake Node recording toast(); stats come from an injected PuppyState; the world is a tiny
## fake exposing get_grid / get_marker_cells so Interactable.find_at works. Events are driven through
## the dog's `_on_interact_event` (its decision, returns "handled") and, once, a real root.push_input.
## No awaits.
extends "res://tests/test_case.gd"

const DogController := preload("res://scripts/puppy/dog_controller.gd")
const DogScene := preload("res://scenes/actors/dog/dog.tscn")
const Interactable := preload("res://scripts/core/interactable.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const PuppyState := preload("res://scripts/core/puppy_state.gd")
const NeedsData := preload("res://scripts/puppy/needs_data.gd")
const BehaviorData := preload("res://scripts/puppy/behavior_data.gd")

const BOUNDS: Rect2i = Rect2i(0, 0, 12, 8)
const LEADER_CELL: Vector2i = Vector2i(5, 3)
const DOG_CELL: Vector2i = Vector2i(4, 3)
const FRONT_CELL: Vector2i = Vector2i(6, 3)
const R: Vector2i = Vector2i.RIGHT
const EPS: float = 0.000001
const LOCK_REASON: String = "test_dog_kneel"
const NAME: String = "Biscuit"
const FLAG: String = "day1.met_puppy"


class FakePlayer extends Node2D:
	func get_mover() -> Node:
		return get_node("GridMover")


class FakeWorld extends Node:
	var grid: WorldGrid = null

	func get_grid() -> WorldGrid:
		return grid

	func get_marker_cells(_marker: String) -> Array[Vector2i]:
		return []


class FakeUI extends Node:
	var toasts: Array[String] = []

	func toast(text: String, _secs: float = 2.0) -> void:
		toasts.append(text)


class FakeDoor extends Node:
	var cells: Array[Vector2i] = []
	var trigger: bool = true

	func is_interact_trigger() -> bool:
		return trigger


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _press() -> InputEventAction:
	var event := InputEventAction.new()
	event.action = &"interact"
	event.pressed = true
	return event


func _key_e(echo: bool = false) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_E
	event.pressed = true
	event.echo = echo
	return event


## Everything one test needs: a world, the leader at LEADER_CELL facing right, the dog at DOG_CELL, a
## fake UI and a fresh stat block (Stress 50, Bond 0). `met` sets the day1.met_puppy flag.
## Returns {saved, world, leader, mover, dog, stats, ui, extras}.
func _setup(met: bool = true) -> Dictionary:
	var saved: Dictionary = GameState.to_dict()
	GameState.set_flag(FLAG, met)
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var world := FakeWorld.new()
	world.grid = grid
	var actors := Node.new()
	actors.name = "Actors"
	world.add_child(actors)
	_tree().root.add_child(world)
	var leader := FakePlayer.new()
	var mover: GridMover = GridMover.new()
	mover.name = "GridMover"
	mover.step_time = 0.02
	leader.add_child(mover)
	actors.add_child(leader)
	assert_true(mover.setup(grid, LEADER_CELL, R), "leader set up")
	var stats: PuppyState = PuppyState.from_balance()
	stats.set_stat("stress", 50.0)
	stats.set_stat("bond", 0.0)
	stats.temperament_id = "curious"
	var ui := FakeUI.new()
	_tree().root.add_child(ui)
	var dog: DogController = DogScene.instantiate()
	dog.auto_tick = false
	dog.state = stats
	dog.ui = ui
	dog.encounter_probe = func() -> bool: return false
	actors.add_child(dog)
	dog.dog_name = NAME
	assert_true(dog.setup_follow(mover, grid, DOG_CELL, R), "dog set up")
	return {"saved": saved, "world": world, "leader": leader, "mover": mover, "dog": dog, "stats": stats,
			"ui": ui, "extras": []}


func _free(p: Dictionary) -> void:
	for node: Node in p["extras"]:
		if is_instance_valid(node):
			node.free()
	for key: String in ["dog", "world", "ui"]:
		if is_instance_valid(p[key]):
			(p[key] as Node).free()
	GameState.new_game()
	GameState.from_dict(p["saved"])


func _snapshot(stats: PuppyState) -> Dictionary:
	var out: Dictionary = {}
	for stat: String in PuppyState.STATS:
		out[stat] = stats.get_stat(stat)
	return out


func _near(actual: float, expected: float, msg: String) -> void:
	assert_true(absf(actual - expected) < EPS, "%s (got %s, expected %s)" % [msg, actual, expected])


func _has_digit(text: String) -> bool:
	for i: int in text.length():
		if text[i] >= "0" and text[i] <= "9":
			return true
	return false


## An Interactable (a prop) on `cell` under the fake world.
func _prop(p: Dictionary, cell: Vector2i) -> Interactable:
	var prop := Interactable.new()
	prop.cells = [cell]
	(p["world"] as Node).add_child(prop)
	(p["extras"] as Array).append(prop)
	return prop


## Asserts a press did nothing at all: not handled, no stat, no toast, no cooldown.
## `also_kneel` also checks kneel() is false (not for the facing-priority cases: that check belongs to the
## key press, so kneel() itself would still relieve).
func _assert_silent(p: Dictionary, label: String, also_kneel: bool = true) -> void:
	var dog: DogController = p["dog"]
	var before: Dictionary = _snapshot(p["stats"])
	var handled: bool = dog._on_interact_event(_press())
	assert_false(handled, "%s: not handled" % label)
	assert_eq(_snapshot(p["stats"]), before, "%s: no stat changed" % label)
	assert_eq((p["ui"] as FakeUI).toasts.size(), 0, "%s: no toast" % label)
	_near(dog.get_kneel_cooldown(), 0.0, "%s: no cooldown" % label)
	if also_kneel:
		assert_false(dog.kneel(), "%s: kneel() is false too" % label)


# --- The effect ----------------------------------------------------------------------------------

func test_relief_scales_with_bond() -> void:
	var cases: Array = [[0.0, 42.0], [50.0, 38.0], [100.0, 34.0]]
	for case: Array in cases:
		var p: Dictionary = _setup()
		var stats: PuppyState = p["stats"]
		stats.set_stat("bond", case[0])
		assert_true((p["dog"] as DogController).kneel(), "kneel at Bond %s" % case[0])
		_near(stats.stress, case[1], "Stress after a kneel at Bond %s" % case[0])
		_free(p)


func test_a_kneel_changes_only_stress_and_reacts() -> void:
	var p: Dictionary = _setup()
	var dog: DogController = p["dog"]
	var stats: PuppyState = p["stats"]
	var ui: FakeUI = p["ui"]
	stats.set_stat("bond", 50.0)
	dog.get_mover().place(DOG_CELL, Vector2i.UP)
	var before: Dictionary = _snapshot(stats)
	assert_true(dog._on_interact_event(_press()), "the press is handled")
	var after: Dictionary = _snapshot(stats)
	for stat: String in PuppyState.STATS:
		if stat != "stress":
			assert_eq(after[stat], before[stat], "%s is unchanged" % stat)
	assert_true(after["stress"] < before["stress"], "Stress went down")
	assert_eq(dog.get_mover().facing, R, "the puppy turned to the player")
	assert_eq(dog.get_emote_text(), dog.data.get_emote("happy"), "the puppy shows happy")
	assert_eq(ui.toasts, [dog.data.get_kneel_text("curious", NAME)] as Array[String], "the kneel toast")
	_near(dog.get_kneel_cooldown(), float(dog.needs.get_kneel("cooldown_s")), "the cooldown started")
	_free(p)


func test_the_toast_uses_the_fallback_name_and_has_no_digit() -> void:
	var p: Dictionary = _setup()
	var dog: DogController = p["dog"]
	dog.dog_name = ""
	assert_true(dog.kneel(), "kneel")
	var text: String = (p["ui"] as FakeUI).toasts[0]
	assert_eq(text, dog.data.get_kneel_text("curious", DogController.FALLBACK_NAME), "the fallback name")
	assert_false(_has_digit(text), "no digit in the kneel text: %s" % text)
	_free(p)


func test_stress_zero_still_reacts_and_starts_the_cooldown() -> void:
	var p: Dictionary = _setup()
	var dog: DogController = p["dog"]
	var stats: PuppyState = p["stats"]
	stats.set_stat("stress", 0.0)
	var before: Dictionary = _snapshot(stats)
	assert_true(dog.kneel(), "the kneel still happens at Stress 0")
	assert_eq(_snapshot(stats), before, "no stat changed")
	assert_eq(dog.get_emote_text(), dog.data.get_emote("happy"), "the puppy still shows happy")
	assert_eq((p["ui"] as FakeUI).toasts.size(), 1, "the toast still shows")
	assert_true(dog.get_kneel_cooldown() > 0.0, "the cooldown started")
	_free(p)


# --- The cooldown ---------------------------------------------------------------------------------

func test_the_cooldown_is_driven_by_tick() -> void:
	var p: Dictionary = _setup()
	var dog: DogController = p["dog"]
	var full: float = float(dog.needs.get_kneel("cooldown_s"))
	_near(dog.get_kneel_cooldown(), 0.0, "ready at the start")
	assert_true(dog.kneel(), "first kneel")
	_near(dog.get_kneel_cooldown(), full, "cooldown is full")
	dog.tick(5.0)
	_near(dog.get_kneel_cooldown(), full - 5.0, "tick(5) took 5 s")
	assert_false(dog.kneel(), "no kneel while cooling down")
	dog.tick(full)
	_near(dog.get_kneel_cooldown(), 0.0, "ready again, never negative")
	var stress: float = (p["stats"] as PuppyState).stress
	assert_true(dog.kneel(), "kneels again once ready")
	assert_true((p["stats"] as PuppyState).stress < stress, "and relieves again")
	_free(p)


func test_the_cooldown_advances_while_held_and_inside_an_encounter() -> void:
	var p: Dictionary = _setup()
	var dog: DogController = p["dog"]
	assert_true(dog.kneel(), "kneel")
	var full: float = dog.get_kneel_cooldown()
	dog.hold()
	dog.tick(2.0)
	_near(dog.get_kneel_cooldown(), full - 2.0, "held tick path advances it")
	dog.encounter_probe = func() -> bool: return true
	dog.tick(3.0)
	_near(dog.get_kneel_cooldown(), full - 5.0, "an encounter tick advances it too")
	_free(p)


# --- The cooling feedback --------------------------------------------------------------------------

func test_feedback_is_shown_once_then_rate_limited_then_again() -> void:
	var p: Dictionary = _setup()
	var dog: DogController = p["dog"]
	var stats: PuppyState = p["stats"]
	var ui: FakeUI = p["ui"]
	var window: float = float(dog.needs.get_kneel("feedback_every_s"))
	var full: float = float(dog.needs.get_kneel("cooldown_s"))
	assert_true(dog.kneel(), "kneel")
	dog.tick(5.0)  # the happy reaction runs out
	var cooling: String = dog.data.get_kneel_cooling("curious", NAME)
	var emote_before: String = dog.get_emote_text()
	assert_true(emote_before != dog.data.get_emote("happy"), "the happy reaction is over")
	var snapshot: Dictionary = _snapshot(stats)
	dog.get_mover().place(DOG_CELL, Vector2i.UP)
	assert_true(dog._on_interact_event(_press()), "feedback press is handled")
	assert_eq(ui.toasts.size(), 2, "kneel text plus one feedback line")
	assert_eq(ui.toasts[1], cooling, "the cooling line")
	assert_false(_has_digit(cooling), "no digit in the cooling line: %s" % cooling)
	assert_eq(dog.get_mover().facing, R, "the puppy turned to the player")
	assert_eq(_snapshot(stats), snapshot, "no stat changed by the feedback")
	assert_eq(dog.get_emote_text(), emote_before, "no happy emote on feedback")
	_near(dog.get_kneel_cooldown(), full - 5.0, "the cooldown was not touched")
	# Presses inside the window are silent but handled, and turn the puppy.
	dog.get_mover().place(DOG_CELL, Vector2i.UP)
	assert_true(dog._on_interact_event(_press()), "an early press is still handled")
	assert_true(dog._on_interact_event(_press()), "so is another")
	assert_eq(ui.toasts.size(), 2, "still one feedback line")
	assert_eq(dog.get_mover().facing, R, "the puppy still turns")
	dog.tick(window - 0.1)
	assert_true(dog._on_interact_event(_press()), "handled just before the window ends")
	assert_eq(ui.toasts.size(), 2, "still silent just before the window ends")
	dog.tick(0.2)
	assert_true(dog._on_interact_event(_press()), "handled after the window")
	assert_eq(ui.toasts.size(), 3, "the line shows again after feedback_every_s")
	assert_eq(ui.toasts[2], cooling, "the same line")
	assert_eq(_snapshot(stats), snapshot, "still no stat change")
	_near(dog.get_kneel_cooldown(), full - 5.0 - (window - 0.1) - 0.2, "presses never extended the cooldown")
	_free(p)


func test_every_temperament_line_has_no_digit() -> void:
	var data: BehaviorData = BehaviorData.load_default()
	for id: String in ["curious", "cautious", "playful", "", "unknown"]:
		assert_false(_has_digit(data.get_kneel_text(id, NAME)), "kneel text for '%s'" % id)
		assert_false(_has_digit(data.get_kneel_cooling(id, NAME)), "cooling text for '%s'" % id)


# --- Priority ---------------------------------------------------------------------------------------

func test_a_prop_in_front_wins() -> void:
	var p: Dictionary = _setup()
	var prop: Interactable = _prop(p, FRONT_CELL)
	_assert_silent(p, "prop in front", false)
	prop.cells = [Vector2i(9, 6)]
	assert_true((p["dog"] as DogController)._on_interact_event(_press()), "the prop moved away: the kneel acts")
	_free(p)


func test_a_prop_beside_the_faced_cell_does_not_block() -> void:
	var p: Dictionary = _setup()
	_prop(p, LEADER_CELL + Vector2i.DOWN)
	assert_true((p["dog"] as DogController)._on_interact_event(_press()), "only the faced cell matters")
	_free(p)


func test_an_npc_in_front_wins() -> void:
	var p: Dictionary = _setup()
	var npc := Node2D.new()
	var mover: GridMover = GridMover.new()
	mover.name = "GridMover"
	npc.add_child(mover)
	var interactable := Interactable.new()
	interactable.follow_owner_cell = true
	npc.add_child(interactable)
	(p["world"] as Node).get_node("Actors").add_child(npc)
	(p["extras"] as Array).append(npc)
	assert_true(mover.setup((p["world"] as FakeWorld).grid, FRONT_CELL, R), "npc set up")
	_assert_silent(p, "npc in front", false)
	_free(p)


func test_an_interact_door_in_front_wins_and_a_plain_door_does_not() -> void:
	var p: Dictionary = _setup()
	var door := FakeDoor.new()
	door.cells = [FRONT_CELL]
	door.add_to_group(&"doors")
	(p["world"] as Node).add_child(door)
	(p["extras"] as Array).append(door)
	_assert_silent(p, "interact door in front", false)
	door.trigger = false
	assert_true((p["dog"] as DogController)._on_interact_event(_press()), "a walk-through door does not block")
	_free(p)


func test_the_real_input_path_marks_handled_only_when_it_acts() -> void:
	var p: Dictionary = _setup()
	var root: Window = _tree().root
	var prop: Interactable = _prop(p, FRONT_CELL)
	root.push_input(_key_e())
	assert_false(root.is_input_handled(), "a prop in front: the dog leaves the event unhandled")
	assert_eq((p["ui"] as FakeUI).toasts.size(), 0, "and shows nothing")
	prop.cells = [Vector2i(9, 6)]
	root.push_input(_key_e())
	assert_true(root.is_input_handled(), "the kneel handled the real key press")
	assert_eq((p["ui"] as FakeUI).toasts.size(), 1, "and showed its toast")
	_free(p)


# --- Gates -------------------------------------------------------------------------------------------

func test_before_met_puppy_the_press_is_silent_and_after_it_works() -> void:
	var p: Dictionary = _setup(false)
	_assert_silent(p, "flag false")
	GameState.flags.erase(FLAG)
	_assert_silent(p, "flag missing")
	GameState.set_flag(FLAG, "yes")
	_assert_silent(p, "flag not a bool true")
	GameState.set_flag(FLAG, true)
	assert_true((p["dog"] as DogController)._on_interact_event(_press()), "after day1.met_puppy it acts")
	_free(p)


func test_locked_input_is_silent() -> void:
	var p: Dictionary = _setup()
	GameState.push_input_lock(LOCK_REASON)
	_assert_silent(p, "locked")
	GameState.pop_input_lock(LOCK_REASON)
	assert_true((p["dog"] as DogController)._on_interact_event(_press()), "unlocked it acts")
	_free(p)


func test_an_echo_and_other_events_do_nothing() -> void:
	var p: Dictionary = _setup()
	var dog: DogController = p["dog"]
	assert_false(dog._on_interact_event(_key_e(true)), "an echo")
	var release := InputEventAction.new()
	release.action = &"interact"
	release.pressed = false
	assert_false(dog._on_interact_event(release), "a release")
	var other := InputEventAction.new()
	other.action = &"move_up"
	other.pressed = true
	assert_false(dog._on_interact_event(other), "another action")
	assert_eq((p["ui"] as FakeUI).toasts.size(), 0, "no toast")
	_near(dog.get_kneel_cooldown(), 0.0, "no cooldown")
	assert_true(dog._on_interact_event(_key_e()), "the real key press acts")
	_free(p)


func test_the_leader_must_be_idle() -> void:
	var p: Dictionary = _setup()
	var mover: GridMover = p["mover"]
	assert_true(mover.try_step(Vector2i.DOWN), "the player starts a step")
	assert_true(mover.is_moving(), "mid-step")
	_assert_silent(p, "player mid-step")
	_free(p)


func test_range_is_manhattan_two_cells() -> void:
	var p: Dictionary = _setup()
	var dog: DogController = p["dog"]
	dog.get_mover().place(Vector2i(3, 3), R)  # 2 cells away
	assert_true(dog._on_interact_event(_press()), "2 cells: in range")
	_free(p)
	p = _setup()
	dog = p["dog"]
	dog.get_mover().place(Vector2i(4, 2), R)  # diagonal neighbour: Manhattan 2
	assert_true(dog._on_interact_event(_press()), "a diagonal neighbour is 2 by Manhattan: in range")
	_free(p)
	p = _setup()
	dog = p["dog"]
	dog.get_mover().place(Vector2i(2, 3), R)  # 3 cells away
	_assert_silent(p, "3 cells")
	dog.get_mover().place(Vector2i(3, 2), R)  # Manhattan 3 as well
	_assert_silent(p, "3 cells diagonal")
	_free(p)


func test_a_held_puppy_is_silent() -> void:
	var p: Dictionary = _setup()
	(p["dog"] as DogController).hold()
	_assert_silent(p, "held")
	assert_true((p["dog"] as DogController).release(), "released")
	assert_true((p["dog"] as DogController)._on_interact_event(_press()), "after release it acts")
	_free(p)


func test_an_unplaced_puppy_is_silent() -> void:
	var p: Dictionary = _setup()
	var dog: DogController = p["dog"]
	dog.follow.unbind()
	_assert_silent(p, "unbound")
	_free(p)


func test_an_npc_dog_never_kneels() -> void:
	var p: Dictionary = _setup()
	(p["dog"] as DogController).configure("Rex", "curious", Color.RED)
	_assert_silent(p, "npc dog")
	_free(p)


func test_during_the_encounter_the_press_is_entirely_silent() -> void:
	var p: Dictionary = _setup()
	var dog: DogController = p["dog"]
	assert_true(dog.kneel(), "a kneel before the encounter")
	var cooldown: float = dog.get_kneel_cooldown()
	var toasts: int = (p["ui"] as FakeUI).toasts.size()
	var snapshot: Dictionary = _snapshot(p["stats"])
	dog.encounter_probe = func() -> bool: return true
	assert_false(dog._on_interact_event(_press()), "no feedback press during the encounter")
	assert_eq((p["ui"] as FakeUI).toasts.size(), toasts, "no toast")
	assert_eq(_snapshot(p["stats"]), snapshot, "no stat")
	_near(dog.get_kneel_cooldown(), cooldown, "no cooldown change")
	dog.tick(30.0)
	assert_false(dog.kneel(), "kneel() is false during the encounter")
	assert_false(dog._on_interact_event(_press()), "ready cooldown, still silent")
	dog.encounter_probe = func() -> bool: return false
	assert_true(dog._on_interact_event(_press()), "and it works again after the encounter, nothing spent")
	_free(p)

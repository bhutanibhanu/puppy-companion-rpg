## DayFlow finish (day-flow T10): the confirmed sequence after "Yes". Once and in this order (lock, walk_finished,
## RETURN_HOME through the world phase object, detach, homecoming, narration, playtime, card hand-off, unlock,
## walk_finished); the verified `home` for each outcome (bed, beside, sit, and none for an empty return, a timeout,
## a moving or mismatched puppy, a missing player and a freed dog); what stays set and what is read-only; lock
## accounting on every path (done, reset, tree exit, freed node, freed dog); the pause; the serial; the playtime
## line (temp path, no name, a failing path does not break the sequence). Fakes: state (with a lock log), world phase,
## dog (with a mover), player, UI (a held line), director-free. One test runs the real UI facade (a fresh ui.gd) from
## the real prompt to the card hand-off. A fresh Events instance is the bus. The sequence is driven by calling
## `_process(delta)` on the node, like the engine would; ticks are unpaused seconds.
## A scripted run's duration is never natural playtime (OQ-D60): the tests only assert that the clock counts.
extends "res://tests/test_case.gd"

const DayFlow := preload("res://scripts/day/day_flow.gd")
const DayData := preload("res://scripts/day/day_data.gd")
const EndCard := preload("res://scripts/day/end_card.gd")
const Outing := preload("res://scripts/day/outing.gd")
const UIScript := preload("res://scripts/core/ui.gd")
const EventsScript := preload("res://scripts/core/events.gd")

const HOUSE: String = "house"
const LOG_PATH: String = "user://test_day_flow_finish_playtime.log"
const FRAME_BUDGET: int = 30


class FakeState:
	extends RefCounted
	const WORLD_PHASES: Array[String] = ["FIRST_EXIT", "EXPLORING", "LATER_WALK", "RETURN_HOME"]
	var flags: Dictionary = {}
	var completed: Dictionary = {}
	var encounters: Dictionary = {}
	var world_phase: String = "FIRST_EXIT"
	var writes: Array = []
	var log: Array = []

	func get_flag(id: String, default: Variant = null) -> Variant:
		return flags.get(id, default)

	func set_flag(id: String, value: Variant = true) -> void:
		writes.append(id)
		log.append("flag:" + id)
		flags[id] = value

	func is_encounter_completed(id: String) -> bool:
		return completed.get(id, false) == true

	func get_encounter(id: String) -> Variant:
		return encounters.get(id, null)


## The same state with the lock API, so DayFlow takes its lock here (the real GameState shape).
class FakeLockState:
	extends FakeState
	var pushes: Array = []
	var pops: Array = []
	var held: Dictionary = {}

	func push_input_lock(reason: String) -> void:
		pushes.append(reason)
		log.append("lock:+" + reason)
		held[reason] = true

	func pop_input_lock(reason: String) -> void:
		pops.append(reason)
		log.append("lock:-" + reason)
		held.erase(reason)

	func is_input_locked() -> bool:
		return not held.is_empty()


class FakeWorldPhase:
	extends RefCounted
	var state: FakeState = null

	func set_phase(phase: Variant) -> bool:
		state.log.append("phase:" + str(phase))
		state.world_phase = str(phase)
		return true


class FakeRouter:
	extends RefCounted

	func is_transitioning() -> bool:
		return false


class FakeDB:
	extends RefCounted

	func has(_id: String) -> bool:
		return false


class FakeMover:
	extends RefCounted
	var cell: Vector2i = Vector2i.ZERO
	var moving: bool = false

	func is_moving() -> bool:
		return moving


class FakePlayer:
	extends RefCounted
	var mover: FakeMover = FakeMover.new()

	func get_mover() -> FakeMover:
		return mover


class FakePuppyState:
	extends RefCounted
	var name: String = "Biscuit"
	var values: Dictionary = {"stress": 10.0, "energy": 20.0, "confidence": 30.0, "social_comfort": 40.0, "bond": 50.0}
	var reads: int = 0

	func get_stat(stat: String) -> float:
		reads += 1
		return values.get(stat, 0.0)


class FakeDog:
	extends Node
	var state: Object = null
	var mover: FakeMover = FakeMover.new()
	var log: Array = []
	var homecoming_return: String = "lie_down"
	var pose: String = "lie_down"
	var rest: Vector2i = Vector2i(0, -1)
	var homecoming_calls: int = 0

	func play_homecoming() -> String:
		homecoming_calls += 1
		log.append("homecoming")
		return homecoming_return

	func get_pose() -> String:
		return pose

	func get_rest_toward() -> Vector2i:
		return rest

	func get_mover() -> FakeMover:
		return mover


## A held line like UI.say: it returns when `advance()` dismisses it.
class FakeUI:
	extends RefCounted
	signal line_done
	var log: Array = []
	var open: bool = false
	var open_id: String = ""
	var texts: Array = []
	var choose_calls: int = 0

	func say(_speaker: String, text: String, id: String = "") -> void:
		texts.append(text)
		open = true
		open_id = id
		log.append("say:" + id)
		await line_done
		open = false
		open_id = ""

	func is_dialogue_open() -> bool:
		return open

	func get_dialogue_id() -> String:
		return open_id

	func advance() -> void:
		if open:
			line_done.emit()

	func is_choice_open() -> bool:
		return false

	func handle_action(_action: StringName) -> void:
		pass

	func choose(_options: PackedStringArray, _allow_cancel: bool = false) -> int:
		choose_calls += 1
		return -1


## The same held line, through the UI's `play_dialogue` seam (the real UI has it): it records the `source` it was given.
class FakePlayUI:
	extends FakeUI
	var sources: Array = []
	var ids: Array = []

	func play_dialogue(_dialogue_id: String, speaker: String, lines: PackedStringArray, fallback_id: String = "",
			source: Node = null) -> void:
		sources.append(source)
		ids.append(fallback_id)
		await say(speaker, lines[0], fallback_id)


class Rig:
	extends RefCounted
	var flow: Node = null
	var events: Node = null
	var state: Object = null
	var ui: Object = null
	var dog: FakeDog = null
	var player: FakePlayer = null
	var log: Array = []
	var cards: Array = []
	var requested: Array = []
	var finished: int = 0
	var prompted: int = 0

	func free_all() -> void:
		if ui is FakeUI:
			ui.advance()
		if flow != null and is_instance_valid(flow):
			if flow.is_inside_tree():
				flow.get_parent().remove_child(flow)
			flow.free()
		if dog != null and is_instance_valid(dog):
			dog.free()
		if ui is Node and is_instance_valid(ui):
			if ui.is_inside_tree():
				ui.get_parent().remove_child(ui)
			ui.free()
		if events != null and is_instance_valid(events):
			events.free()
		if FileAccess.file_exists(LOG_PATH):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(LOG_PATH))


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _frames(n: int) -> void:
	for i: int in n:
		await _tree().process_frame


## DayFlow with fakes in the tree. `cfg` keys: dog (bool, default true), return, pose, rest, dog_cell, player_cell (a
## Vector2i, or null for no player), real_ui, locks (a FakeLockState, default true), path (the playtime log path).
func _rig(cfg: Dictionary = {}) -> Rig:
	var r := Rig.new()
	r.events = EventsScript.new()
	r.state = FakeLockState.new() if cfg.get("locks", true) else FakeState.new()
	r.state.log = r.log
	r.state.flags[Outing.WALK_STARTED_FLAG] = true
	r.state.flags["leash.attached"] = true
	r.state.flags["day1.has_leash"] = true
	r.state.flags["day1.met_puppy"] = true
	r.state.flags["day1.fed_puppy"] = true
	r.state.flags["opening.goal_given"] = true
	r.state.encounters["emma_cooper"] = {"outcome": "calm_observation"}
	if cfg.get("real_ui", false):
		r.ui = UIScript.new()
		r.ui.name = "TestUI"
		_tree().root.add_child(r.ui)
	else:
		r.ui = FakeUI.new()
		r.ui.log = r.log
	r.player = FakePlayer.new()
	var player_cell: Variant = cfg.get("player_cell", Vector2i(5, 5))
	if player_cell is Vector2i:
		r.player.mover.cell = player_cell
	r.flow = DayFlow.new()
	r.flow.events = r.events
	r.flow.state = r.state
	r.flow.router = FakeRouter.new()
	r.flow.ui = r.ui
	var fake_phase := FakeWorldPhase.new()
	fake_phase.state = r.state
	r.flow.world_phase = fake_phase
	r.flow.npc_db = FakeDB.new()
	r.flow.playtime_log_path = cfg.get("path", LOG_PATH)
	r.flow.player_getter = func() -> Variant: return r.player if player_cell is Vector2i else null
	if cfg.get("dog", true):
		r.dog = FakeDog.new()
		r.dog.state = FakePuppyState.new()
		r.dog.log = r.log
		r.dog.homecoming_return = cfg.get("return", "lie_down")
		r.dog.pose = cfg.get("pose", "lie_down")
		r.dog.rest = cfg.get("rest", Vector2i(0, -1))
		r.dog.mover.cell = cfg.get("dog_cell", Vector2i(5, 6))
		r.dog.mover.moving = cfg.get("moving", false)
		r.flow.dog = r.dog
	r.flow.show_card = func(title: String, lines: Array[String]) -> void:
		r.log.append("show_card")
		r.cards.append({"title": title, "lines": lines, "locked": r.state.get("held") != null and r.state.held.has(DayFlow.LOCK_FINISH)})
	r.flow.end_card_requested.connect(func(title: String, lines: Array[String]) -> void:
		r.log.append("signal:end_card_requested")
		r.requested.append({"title": title, "lines": lines}))
	r.flow.walk_finished.connect(func() -> void:
		r.log.append("signal:walk_finished")
		r.finished += 1)
	r.flow.finish_prompted.connect(func() -> void: r.prompted += 1)
	_tree().root.add_child(r.flow)
	return r


func _confirm(r: Rig) -> void:
	r.flow.finish_confirmed.emit()


## Ticks the node by hand, in `steps` steps of `delta` unpaused seconds.
func _drive(r: Rig, delta: float = 0.1, steps: int = 1) -> void:
	for i: int in steps:
		r.flow._process(delta)


## The narration the player reads: the authored line with {puppy} filled in (the rig's puppy is "Biscuit").
func _line_for_missing_puppy(home: String) -> String:
	# With no puppy there is no name to read: the slot falls back to "your puppy" ("Your puppy" at the start of a
	# sentence, and every authored homecoming line starts with the slot).
	var line: String = DayData.load_default().get_homecoming_line(home)
	assert_true(line.begins_with("{puppy}"), "the helper assumes the slot opens the line")
	return line.replace("{puppy}", "Your puppy")


func _line_for(home: String) -> String:
	return DayData.load_default().get_homecoming_line(home).replace("{puppy}", "Biscuit")


## Confirms with `cfg`, ticks 7 s (past the 6 s cap), and returns the one narration text that was said.
func _home_said(cfg: Dictionary) -> String:
	var r := _rig(cfg)
	_confirm(r)
	_drive(r, 1.0, 7)
	assert_eq(r.ui.texts.size(), 1, "exactly one narration line for %s" % str(cfg))
	var text: String = r.ui.texts[0] if r.ui.texts.size() > 0 else ""
	r.free_all()
	return text


# --- Order and the one run ---------------------------------------------------------------------------

func test_the_sequence_runs_once_and_in_order() -> void:
	var r := _rig()
	r.state.world_phase = "LATER_WALK"
	_confirm(r)
	assert_eq(r.log, [
		"lock:+day_finish",
		"flag:day1.walk_finished",
		"phase:RETURN_HOME",
		"flag:leash.attached",
		"homecoming",
		"say:day_homecoming",
	], "lock, flag, phase, detach, homecoming, narration, in that order, all in the confirming frame")
	assert_true(r.flow.is_finish_running(), "the sequence waits for the player to dismiss the line")
	assert_eq(r.cards.size(), 0, "no card yet")
	r.ui.advance()
	_drive(r)
	assert_eq(r.log, [
		"lock:+day_finish",
		"flag:day1.walk_finished",
		"phase:RETURN_HOME",
		"flag:leash.attached",
		"homecoming",
		"say:day_homecoming",
		"flag:day1.play_seconds",
		"show_card",
		"signal:end_card_requested",
		"lock:-day_finish",
		"signal:walk_finished",
	], "narration, playtime, the card hand-off, the unlock and the end signal")
	assert_eq(r.dog.homecoming_calls, 1, "play_homecoming ran once")
	assert_eq(r.finished, 1, "walk_finished once")
	assert_false(r.flow.is_finish_running(), "done")
	assert_false(r.flow.is_finish_pending(), "the confirmation is cleared")
	r.free_all()


func test_the_card_gets_the_title_and_four_lines_and_the_lock_is_still_held_while_show_card_runs() -> void:
	var r := _rig()
	_confirm(r)
	r.ui.advance()
	_drive(r)
	assert_eq(r.cards.size(), 1, "show_card ran once")
	assert_eq(r.requested.size(), 1, "the signal fired once")
	var card: Dictionary = r.cards[0]
	assert_eq(card["title"], "Biscuit's first walk", "the title comes from the card data with {puppy} expanded")
	assert_false(String(card["title"]).contains("{"), "no raw slot reaches the card")
	assert_eq(card["lines"].size(), 4, "four lines")
	for line: String in card["lines"]:
		assert_false(line.is_empty(), "a line is never empty")
	assert_eq(r.requested[0]["lines"], card["lines"], "the signal carries the same lines")
	assert_eq(r.requested[0]["title"], card["title"], "and the same title")
	assert_true(card["locked"], "day_finish is held until show_card returned (no gap before the card's own lock)")
	assert_false(r.state.held.has(DayFlow.LOCK_FINISH), "and released right after")
	r.free_all()


func test_no_show_card_callable_is_fine_the_signal_still_fires() -> void:
	var r := _rig()
	r.flow.show_card = Callable()
	_confirm(r)
	r.ui.advance()
	_drive(r)
	assert_eq(r.requested.size(), 1, "the signal fired")
	assert_eq(r.finished, 1, "finished")
	assert_eq(r.state.pops, [DayFlow.LOCK_FINISH], "the lock was popped once")
	r.free_all()


func test_the_world_phase_goes_through_the_world_phase_object() -> void:
	var r := _rig()
	_confirm(r)
	assert_eq(r.state.world_phase, "RETURN_HOME", "the phase is RETURN_HOME")
	assert_eq(r.log.count("phase:RETURN_HOME"), 1, "set once")
	r.free_all()


func test_the_connection_is_made_once_even_after_a_tree_reentry() -> void:
	var r := _rig()
	var count := func() -> int:
		var n: int = 0
		for c: Dictionary in r.flow.finish_confirmed.get_connections():
			if (c["callable"] as Callable).get_method() == &"_on_finish_confirmed":
				n += 1
		return n
	assert_eq(count.call(), 1, "one connection after the first enter")
	_tree().root.remove_child(r.flow)
	_tree().root.add_child(r.flow)
	assert_eq(count.call(), 1, "still one after a re-entry")
	_confirm(r)
	assert_eq(r.dog.homecoming_calls, 1, "one sequence from one confirmation")
	r.free_all()


func test_a_second_confirmation_while_running_or_after_finishing_starts_nothing() -> void:
	var r := _rig()
	_confirm(r)
	var size: int = r.log.size()
	_confirm(r)
	assert_eq(r.log.size(), size, "a confirmation while running is ignored")
	r.ui.advance()
	_drive(r)
	var done_size: int = r.log.size()
	_confirm(r)
	assert_eq(r.log.size(), done_size, "a confirmation after the walk finished is ignored")
	assert_eq(r.dog.homecoming_calls, 1, "one homecoming in all")
	assert_eq(r.state.pushes, [DayFlow.LOCK_FINISH], "one lock push in all")
	assert_false(r.flow.is_finish_pending(), "nothing left pending")
	r.free_all()


func test_with_the_sequence_disabled_yes_only_emits_the_signal() -> void:
	var r := _rig()
	r.flow.finish_sequence_enabled = false
	_confirm(r)
	assert_eq(r.log, [], "nothing ran")
	assert_eq(r.state.pushes, [], "no lock")
	r.free_all()


# --- The verified home --------------------------------------------------------------------------------

func test_each_home_outcome_gives_its_own_narration_line() -> void:
	var lines: Dictionary = {}
	for h: String in DayData.HOMES:
		lines[_line_for(h)] = h
	assert_eq(lines.size(), DayData.HOMES.size(), "the four homecoming lines are distinct, so the text proves the home")
	var none_text: String = _line_for("none").to_lower()
	for claim: String in ["bed", "curl", "settled", "sat "]:
		assert_false(none_text.contains(claim), "the none line makes no %s claim: %s" % [claim, none_text])


func test_a_settled_lie_down_with_a_rest_direction_is_bed() -> void:
	var text: String = _home_said({"return": "lie_down", "pose": "lie_down", "rest": Vector2i(0, -1), "dog_cell": Vector2i(0, 0)})
	assert_eq(text, _line_for("bed"), "bed, wherever the player is")


func test_a_settled_lie_down_without_a_rest_direction_near_the_player_is_beside() -> void:
	var text: String = _home_said({"return": "lie_down", "pose": "lie_down", "rest": Vector2i.ZERO,
			"dog_cell": Vector2i(6, 6), "player_cell": Vector2i(5, 5)})
	assert_eq(text, _line_for("beside"), "two cells away (manhattan) is beside")


func test_a_lie_down_without_a_rest_direction_three_cells_away_is_none() -> void:
	var text: String = _home_said({"return": "lie_down", "pose": "lie_down", "rest": Vector2i.ZERO,
			"dog_cell": Vector2i(7, 6), "player_cell": Vector2i(5, 5)})
	assert_eq(text, _line_for("none"), "three cells away is not beside, and not a bed")


func test_a_settled_sit_within_two_cells_of_the_player_is_sit() -> void:
	var text: String = _home_said({"return": "sit", "pose": "sit", "rest": Vector2i.ZERO,
			"dog_cell": Vector2i(5, 7), "player_cell": Vector2i(5, 5)})
	assert_eq(text, _line_for("sit"), "a sit two cells away")
	var same: String = _home_said({"return": "sit", "pose": "sit", "rest": Vector2i.ZERO,
			"dog_cell": Vector2i(5, 5), "player_cell": Vector2i(5, 5)})
	assert_eq(same, _line_for("sit"), "and on the player's cell")


func test_a_sit_never_becomes_a_bed_even_with_a_rest_direction() -> void:
	var text: String = _home_said({"return": "sit", "pose": "sit", "rest": Vector2i(0, -1),
			"dog_cell": Vector2i(5, 6), "player_cell": Vector2i(5, 5)})
	assert_eq(text, _line_for("sit"), "bed needs a lie_down")


func test_a_sit_far_from_the_player_is_none() -> void:
	var text: String = _home_said({"return": "sit", "pose": "sit", "dog_cell": Vector2i(9, 9), "player_cell": Vector2i(5, 5)})
	assert_eq(text, _line_for("none"), "a sit three or more cells away is none")


func test_no_player_means_no_beside_and_no_sit() -> void:
	var beside: String = _home_said({"return": "lie_down", "pose": "lie_down", "rest": Vector2i.ZERO, "player_cell": null})
	assert_eq(beside, _line_for("none"), "beside needs a known player cell")
	var sit: String = _home_said({"return": "sit", "pose": "sit", "player_cell": null})
	assert_eq(sit, _line_for("none"), "sit needs a known player cell")
	var bed: String = _home_said({"return": "lie_down", "pose": "lie_down", "rest": Vector2i(0, 1), "player_cell": null})
	assert_eq(bed, _line_for("bed"), "bed does not need the player")


func test_an_empty_homecoming_return_is_none_without_waiting() -> void:
	var r := _rig({"return": "", "pose": "lie_down", "rest": Vector2i(0, -1)})
	_confirm(r)
	assert_eq(r.ui.texts, [_line_for("none")], "none, said at once, with no wait for a puppy that never moved")
	assert_eq(r.dog.homecoming_calls, 1, "play_homecoming was asked")
	r.free_all()


func test_a_puppy_that_never_settles_times_out_to_none_after_the_cap() -> void:
	var r := _rig({"return": "lie_down", "pose": "stand", "rest": Vector2i(0, -1)})
	_confirm(r)
	_drive(r, 1.0, 5)
	assert_eq(r.ui.texts.size(), 0, "still waiting at 5 s")
	assert_true(r.flow.is_finish_running(), "running")
	_drive(r, 1.0, 2)
	assert_eq(r.ui.texts, [_line_for("none")], "none after the 6 s cap, whatever the rest direction says")
	r.free_all()


func test_a_puppy_that_is_still_moving_is_not_settled() -> void:
	var r := _rig({"return": "lie_down", "pose": "lie_down", "rest": Vector2i(0, -1), "moving": true})
	_confirm(r)
	_drive(r, 1.0, 3)
	assert_eq(r.ui.texts.size(), 0, "waiting while the puppy moves")
	r.dog.mover.moving = false
	_drive(r)
	assert_eq(r.ui.texts, [_line_for("bed")], "the moment it stops, the verified bed")
	r.free_all()


func test_a_pose_that_arrives_late_is_waited_for() -> void:
	var r := _rig({"return": "sit", "pose": "stand", "dog_cell": Vector2i(5, 6)})
	_confirm(r)
	_drive(r, 1.0, 2)
	assert_eq(r.ui.texts.size(), 0, "not yet")
	r.dog.pose = "sit"
	_drive(r)
	assert_eq(r.ui.texts, [_line_for("sit")], "sit once the pose arrived")
	r.free_all()


func test_no_puppy_at_all_is_none_and_nothing_is_raised() -> void:
	var r := _rig({"dog": false})
	_confirm(r)
	assert_eq(r.ui.texts, [_line_for_missing_puppy("none")], "none")
	r.ui.advance()
	_drive(r)
	assert_eq(r.finished, 1, "the sequence still finishes")
	r.free_all()


func test_a_dog_freed_before_the_sequence_is_none_and_the_sequence_finishes() -> void:
	var r := _rig()
	r.dog.free()
	_confirm(r)
	assert_eq(r.ui.texts, [_line_for_missing_puppy("none")], "none")
	r.ui.advance()
	_drive(r)
	assert_eq(r.finished, 1, "finished")
	assert_eq(r.state.pops, [DayFlow.LOCK_FINISH], "the lock was popped once")
	r.free_all()


func test_a_dog_freed_during_the_wait_ends_it_at_once_as_none() -> void:
	var r := _rig({"return": "lie_down", "pose": "stand"})
	_confirm(r)
	_drive(r, 1.0, 2)
	r.dog.free()
	_drive(r)
	assert_eq(r.ui.texts, [_line_for_missing_puppy("none")], "none, without waiting for the cap")
	r.ui.advance()
	_drive(r)
	assert_eq(r.finished, 1, "finished")
	assert_eq(r.state.pops, [DayFlow.LOCK_FINISH], "popped once")
	r.free_all()


# --- Narration ---------------------------------------------------------------------------------------

func test_a_narration_line_nobody_dismisses_is_dismissed_after_its_cap() -> void:
	var r := _rig()
	_confirm(r)
	_drive(r, 1.0, 19)
	assert_true(r.ui.is_dialogue_open(), "the line is up at 19 s")
	assert_eq(r.cards.size(), 0, "no card yet")
	_drive(r, 1.0, 2)
	assert_false(r.ui.is_dialogue_open(), "the sequence dismissed it itself")
	assert_eq(r.cards.size(), 1, "and went on to the card")
	assert_eq(r.state.pops, [DayFlow.LOCK_FINISH], "lock popped once")
	r.free_all()


func test_the_narration_is_said_under_its_own_dialogue_id() -> void:
	var r := _rig()
	_confirm(r)
	assert_eq(r.ui.get_dialogue_id(), "day_homecoming", "the id")
	r.free_all()


## T14 (seen in a frame): the narration said without a `source` left the box at the bottom, over a puppy resting at its bed in
## the 2x house. Through `play_dialogue` with the player as `source`, the UI moves the box to the top when the player is low.
func test_the_narration_goes_through_play_dialogue_with_the_player_as_its_source() -> void:
	var r := _rig()
	r.ui = FakePlayUI.new()
	r.ui.log = r.log
	r.flow.ui = r.ui
	var player := Node2D.new()
	r.flow.player_getter = func() -> Variant: return player
	_confirm(r)
	assert_eq(r.ui.ids, ["day_homecoming"], "one narration through play_dialogue, under its own id")
	assert_eq(r.ui.sources.size(), 1, "one source")
	assert_true(r.ui.sources[0] == player, "the player is the source")
	assert_eq(r.ui.texts.size(), 1, "one line said")
	assert_true(r.ui.is_dialogue_open(), "held until dismissed")
	r.ui.advance()
	_drive(r)
	assert_eq(r.cards.size(), 1, "and the card follows")
	player.free()
	r.free_all()


func test_the_narration_without_a_player_still_plays_with_no_source() -> void:
	var r := _rig({"player_cell": null})
	r.ui = FakePlayUI.new()
	r.ui.log = r.log
	r.flow.ui = r.ui
	_confirm(r)
	assert_eq(r.ui.sources, [null], "no player: a null source, the line still plays")
	assert_eq(r.ui.ids, ["day_homecoming"], "under its own id")
	r.free_all()


# --- What stays set, what is read only -----------------------------------------------------------------

func test_the_day_flags_stay_set_the_leash_is_off_and_nothing_else_was_written() -> void:
	var r := _rig()
	var puppy_state: FakePuppyState = r.dog.state
	var stats_before: Dictionary = puppy_state.values.duplicate()
	_confirm(r)
	r.ui.advance()
	_drive(r)
	for id: String in ["day1.met_puppy", "day1.fed_puppy", "day1.has_leash", "opening.goal_given"]:
		assert_eq(r.state.flags.get(id), true, "%s is still set" % id)
	assert_eq(r.state.flags.get("leash.attached"), false, "the leash is off")
	assert_eq(r.state.flags.get(Outing.WALK_FINISHED_FLAG), true, "the walk is finished")
	assert_eq(r.state.world_phase, "RETURN_HOME", "RETURN_HOME")
	assert_eq(r.state.writes, [Outing.WALK_FINISHED_FLAG, "leash.attached", Outing.PLAY_SECONDS_FLAG],
			"the only writes are the day flags and the detach")
	assert_eq(puppy_state.values, stats_before, "no puppy stat changed")
	assert_eq(r.state.encounters, {"emma_cooper": {"outcome": "calm_observation"}}, "the encounter record is untouched")
	assert_eq(r.state.completed, {}, "no encounter was completed or recorded")
	r.free_all()


func test_a_second_house_entry_after_the_sequence_does_not_prompt() -> void:
	var r := _rig()
	_confirm(r)
	r.ui.advance()
	_drive(r)
	r.events.scene_changed.emit(HOUSE)
	_drive(r, 0.5, 4)
	assert_false(r.flow.is_prompt_active(), "no prompt wait")
	assert_eq(r.prompted, 0, "never prompted")
	assert_eq(r.ui.choose_calls, 0, "no question was asked")
	r.free_all()


# --- Locks -------------------------------------------------------------------------------------------

func test_a_complete_run_pushes_and_pops_the_lock_exactly_once() -> void:
	var r := _rig()
	_confirm(r)
	assert_eq(r.state.pushes, [DayFlow.LOCK_FINISH], "pushed on the confirming frame")
	assert_eq(r.state.pops, [], "not popped yet")
	r.ui.advance()
	_drive(r)
	assert_eq(r.state.pops, [DayFlow.LOCK_FINISH], "popped once at the end")
	r.flow.reset()
	_tree().root.remove_child(r.flow)
	assert_eq(r.state.pops, [DayFlow.LOCK_FINISH], "a later reset or tree exit pops nothing more")
	r.free_all()


func test_a_tree_exit_mid_wait_pops_the_lock_once_and_the_sequence_stops() -> void:
	var r := _rig({"return": "lie_down", "pose": "stand"})
	_confirm(r)
	_tree().root.remove_child(r.flow)
	assert_eq(r.state.pops, [DayFlow.LOCK_FINISH], "popped on the exit")
	r.dog.pose = "lie_down"
	_drive(r, 1.0, 8)
	await _frames(2)
	assert_eq(r.ui.texts.size(), 0, "nothing was said after the exit")
	assert_eq(r.cards.size(), 0, "no card")
	assert_eq(r.finished, 0, "not finished")
	assert_eq(r.state.pops, [DayFlow.LOCK_FINISH], "still exactly one pop")
	assert_eq(r.state.pushes, [DayFlow.LOCK_FINISH], "and one push")
	r.free_all()


func test_a_tree_exit_during_the_narration_dismisses_the_line_and_pops_once() -> void:
	var r := _rig()
	_confirm(r)
	assert_true(r.ui.is_dialogue_open(), "the line is up")
	_tree().root.remove_child(r.flow)
	assert_false(r.ui.is_dialogue_open(), "the line was dismissed")
	assert_eq(r.state.pops, [DayFlow.LOCK_FINISH], "popped once")
	assert_eq(r.cards.size(), 0, "no card")
	_drive(r, 1.0, 3)
	assert_eq(r.state.pops, [DayFlow.LOCK_FINISH], "and nothing resumed")
	r.free_all()


func test_freeing_the_node_mid_sequence_pops_the_lock_once_without_error() -> void:
	var r := _rig({"return": "lie_down", "pose": "stand"})
	_confirm(r)
	r.flow.free()
	assert_eq(r.state.pops, [DayFlow.LOCK_FINISH], "popped when the node was freed")
	assert_eq(r.cards.size(), 0, "no card")
	r.free_all()


func test_a_reset_mid_wait_stops_the_sequence_and_the_old_coroutine_does_nothing() -> void:
	var r := _rig({"return": "lie_down", "pose": "stand"})
	_confirm(r)
	_drive(r, 1.0, 2)
	r.flow.reset()
	assert_eq(r.state.pops, [DayFlow.LOCK_FINISH], "popped on the reset")
	assert_false(r.flow.is_finish_running(), "not running")
	r.dog.pose = "lie_down"
	_drive(r, 1.0, 8)
	await _frames(2)
	assert_eq(r.ui.texts.size(), 0, "the stale serial said nothing")
	assert_eq(r.cards.size(), 0, "no card")
	assert_eq(r.finished, 0, "not finished")
	assert_eq(r.state.pops, [DayFlow.LOCK_FINISH], "one pop in all")
	r.free_all()


func test_a_reset_during_the_narration_dismisses_it_and_pops_once() -> void:
	var r := _rig()
	_confirm(r)
	r.flow.reset()
	assert_false(r.ui.is_dialogue_open(), "the line was dismissed")
	assert_eq(r.state.pops, [DayFlow.LOCK_FINISH], "popped once")
	_drive(r, 1.0, 3)
	assert_eq(r.cards.size(), 0, "no card from the old session")
	r.free_all()


func test_a_half_run_sequence_never_replays_after_a_reset() -> void:
	var r := _rig({"return": "lie_down", "pose": "stand"})
	_confirm(r)
	r.flow.reset()
	var size: int = r.log.size()
	_confirm(r)
	assert_eq(r.log.size(), size, "walk_finished is already true, so a new confirmation starts nothing")
	assert_eq(r.state.pushes, [DayFlow.LOCK_FINISH], "no second lock")
	assert_eq(r.dog.homecoming_calls, 1, "no second homecoming")
	r.free_all()


func test_with_the_state_lacking_a_lock_api_the_game_state_lock_is_used_and_popped() -> void:
	var r := _rig({"locks": false, "dog": false})
	var before: Array = Array(GameState.get_input_lock_reasons())
	_confirm(r)
	assert_has(Array(GameState.get_input_lock_reasons()), DayFlow.LOCK_FINISH, "held on the GameState lock set")
	r.ui.advance()
	_drive(r)
	assert_eq(Array(GameState.get_input_lock_reasons()), before, "released, and nothing else changed")
	r.free_all()


# --- The pause and the serial ------------------------------------------------------------------------

func test_a_paused_tree_advances_nothing_of_the_sequence_or_the_clock() -> void:
	var r := _rig({"return": "lie_down", "pose": "stand"})
	r.flow.on_game_started(true)
	await _frames(2)
	_confirm(r)
	await _frames(2)
	var seconds: float = r.flow.get_session_seconds()
	var played: float = r.flow.get_clock().seconds()
	var log_size: int = r.log.size()
	_tree().paused = true
	await _frames(8)
	var paused_seconds: float = r.flow.get_session_seconds()
	var paused_played: float = r.flow.get_clock().seconds()
	var paused_log: int = r.log.size()
	var paused_running: bool = r.flow.is_finish_running()
	_tree().paused = false
	assert_eq(paused_seconds, seconds, "the session clock did not tick while paused")
	assert_eq(paused_played, played, "the playtime clock did not tick while paused")
	assert_eq(paused_log, log_size, "no effect ran while paused")
	assert_true(paused_running, "still waiting")
	r.dog.pose = "lie_down"
	var said: bool = false
	for i: int in FRAME_BUDGET:
		await _frames(1)
		if r.ui.texts.size() > 0:
			said = true
			break
	assert_true(said, "unpaused, the real tick lets the sequence go on")
	r.free_all()


func test_the_cap_counts_unpaused_seconds_only() -> void:
	var r := _rig({"return": "lie_down", "pose": "stand"})
	_confirm(r)
	_drive(r, 1.0, 5)
	_tree().paused = true
	await _frames(6)
	_tree().paused = false
	_drive(r, 0.5)
	assert_eq(r.ui.texts.size(), 0, "5.5 unpaused seconds is still inside the cap")
	_drive(r, 1.0)
	assert_eq(r.ui.texts, [_line_for("none")], "past 6 unpaused seconds it reads none")
	r.free_all()


# --- Playtime ----------------------------------------------------------------------------------------

func test_the_playtime_is_recorded_stopped_at_the_confirmation_and_logged_without_a_name() -> void:
	var r := _rig()
	r.flow.on_game_started(true)
	_drive(r, 1.0, 12)
	var before: float = r.flow.get_clock().seconds()
	assert_true(before >= 12.0, "the clock counted the ticks")
	_confirm(r)
	_drive(r, 1.0, 3)  # the wait and the narration do not count
	assert_eq(r.flow.get_clock().seconds(), before, "the clock stopped at the confirmation")
	r.ui.advance()
	_drive(r)
	assert_eq(r.state.flags.get(Outing.PLAY_SECONDS_FLAG), before, "day1.play_seconds is the unpaused count")
	assert_true(FileAccess.file_exists(LOG_PATH), "the log was written")
	var text: String = FileAccess.get_file_as_string(LOG_PATH)
	var lines: PackedStringArray = text.strip_edges().split("\n")
	assert_eq(lines.size(), 1, "one line")
	assert_true(lines[0].begins_with("play="), "the line starts with the play time: %s" % lines[0])
	assert_true(lines[0].contains("outcome=calm_observation"), "it carries the outcome id: %s" % lines[0])
	assert_false(lines[0].contains("Biscuit"), "no puppy name")
	assert_false(lines[0].to_lower().contains("emma"), "no NPC name")
	r.free_all()


func test_the_clock_starts_at_the_first_exit_when_the_game_start_was_never_announced() -> void:
	var r := _rig()
	r.state.flags.erase(Outing.WALK_STARTED_FLAG)
	r.events.scene_changed.emit("neighborhood")
	_drive(r, 1.0, 4)
	assert_true(r.flow.get_clock().seconds() >= 4.0, "counting from the first exit")
	r.free_all()


func test_a_failing_log_path_does_not_break_the_sequence() -> void:
	var r := _rig({"path": "user://test_day_flow_finish_no_such_dir/deeper/playtime.log"})
	_confirm(r)
	r.ui.advance()
	_drive(r)
	assert_eq(r.cards.size(), 1, "the card was still handed over")
	assert_eq(r.finished, 1, "and the sequence finished")
	assert_eq(r.state.pops, [DayFlow.LOCK_FINISH], "the lock was popped once")
	assert_true(r.state.flags.has(Outing.PLAY_SECONDS_FLAG), "the flag was still recorded")
	r.free_all()


# --- The real UI and prompt, end to end ---------------------------------------------------------------

func test_from_the_real_prompt_yes_runs_the_sequence_over_the_real_ui_locks() -> void:
	var r := _rig({"real_ui": true, "locks": false, "dog": false})
	var before: Array = Array(GameState.get_input_lock_reasons())
	r.events.scene_changed.emit(HOUSE)
	_drive(r)
	assert_true(r.ui.is_choice_open(), "the question is open")
	await _frames(1)
	r.ui.handle_action(&"choice_1")
	var held: Array = Array(GameState.get_input_lock_reasons())
	assert_has(held, DayFlow.LOCK_FINISH, "day_finish is held in the frame the prompt closed")
	assert_false(held.has("choice"), "the choice lock was popped")
	assert_true(r.ui.is_dialogue_open(), "the narration line is up")
	assert_eq(r.ui.get_dialogue_id(), "day_homecoming", "under its id")
	assert_eq(r.state.flags.get(Outing.WALK_FINISHED_FLAG), true, "the walk is finished")
	await _frames(1)
	r.ui.advance()
	_drive(r)
	assert_eq(r.cards.size(), 1, "the card was handed over")
	assert_eq(Array(GameState.get_input_lock_reasons()), before, "every lock is popped")
	r.free_all()


# --- reflection-m2 T8: the pages hand-off ------------------------------------------------------------------------
## A stand-in card that has `set_pages`: records the call and what was held when it came.
class PagedStub:
	extends Node
	var calls: Array = []
	var accept: bool = true
	var log: Array = []
	var state: Object = null

	func set_pages(pages: Array, _options: Dictionary = {}) -> bool:
		log.append("set_pages")
		calls.append({"pages": pages, "locked": state != null and state.get("held") != null and state.held.has(DayFlow.LOCK_FINISH)})
		return accept


func _paged_rig(stub: PagedStub) -> Rig:
	var r := _rig()
	stub.log = r.log
	stub.state = r.state
	_tree().root.add_child(stub)
	r.flow.show_card = func(title: String, lines: Array[String]) -> Node:
		r.log.append("show_card")
		r.cards.append({"title": title, "lines": lines})
		return stub
	r.flow.end_card_pages_requested.connect(func(title: String, pages: Array[Dictionary]) -> void:
		r.log.append("signal:end_card_pages_requested")
		r.cards.append({"pages_title": title, "pages": pages}))
	return r


func _free_paged(r: Rig, stub: PagedStub) -> void:
	r.free_all()
	if is_instance_valid(stub):
		stub.free()


func test_the_pages_go_to_a_card_that_takes_them_in_the_same_frame_and_the_summary_is_unchanged() -> void:
	var stub := PagedStub.new()
	var r := _paged_rig(stub)
	_confirm(r)
	r.ui.advance()
	_drive(r)
	var tail: Array = r.log.slice(r.log.find("show_card"))
	assert_eq(tail, ["show_card", "set_pages", "signal:end_card_requested", "signal:end_card_pages_requested", "lock:-day_finish", "signal:walk_finished"], "show_card, then the pages in the same frame, then both signals, then the unlock")
	assert_eq(stub.calls.size(), 1, "set_pages once")
	assert_true(stub.calls[0]["locked"], "day_finish is still held while the pages are handed over (no gap)")
	var pages: Array = stub.calls[0]["pages"]
	assert_true(pages.size() >= 1 and pages.size() <= 4, "one to four pages")
	assert_eq(pages[-1]["id"], "looking", "Looking back is last")
	for page: Dictionary in pages:
		assert_true(page.has("id") and page.has("title") and page.has("lines"), "the page shape")
		assert_false((page["lines"] as Array).is_empty())
	assert_eq(r.requested.size(), 1, "end_card_requested fired once")
	assert_eq(r.requested[0]["lines"].size(), 4, "the legacy summary is still exactly four lines")
	var signal_pages: Dictionary = r.cards[-1]
	assert_eq(signal_pages["pages"], pages, "the signal carries the same pages")
	assert_eq(signal_pages["pages_title"], r.requested[0]["title"], "and the same title")
	assert_eq(r.finished, 1)
	_free_paged(r, stub)


func test_a_card_that_refuses_the_pages_leaves_the_summary_and_the_flow_finishes() -> void:
	var stub := PagedStub.new()
	stub.accept = false
	var r := _paged_rig(stub)
	_confirm(r)
	r.ui.advance()
	_drive(r)
	assert_eq(stub.calls.size(), 1, "it was offered the pages")
	assert_eq(r.requested.size(), 1)
	assert_eq(r.finished, 1, "the sequence still finishes")
	assert_eq(r.state.pops, [DayFlow.LOCK_FINISH], "the lock popped once")
	_free_paged(r, stub)


func test_a_card_without_set_pages_is_left_on_the_summary() -> void:
	var r := _rig()
	var plain := Node.new()
	_tree().root.add_child(plain)
	r.flow.show_card = func(_title: String, _lines: Array[String]) -> Node: return plain
	var seen: Array = []
	r.flow.end_card_pages_requested.connect(func(_t: String, pages: Array[Dictionary]) -> void: seen.append(pages.size()))
	_confirm(r)
	r.ui.advance()
	_drive(r)
	assert_eq(r.finished, 1)
	assert_eq(seen.size(), 1, "the pages signal still fires once")
	r.flow.reset()
	r.free_all()
	if is_instance_valid(plain):
		plain.free()


func test_a_reset_inside_the_summary_signal_stops_the_pages_signal_and_pops_nothing_twice() -> void:
	var stub := PagedStub.new()
	var r := _paged_rig(stub)
	r.flow.end_card_requested.connect(func(_t: String, _l: Array[String]) -> void: r.flow.reset())
	_confirm(r)
	r.ui.advance()
	_drive(r)
	assert_false(r.log.has("signal:end_card_pages_requested"), "no pages signal after a reset")
	assert_eq(r.finished, 0, "and no walk_finished")
	assert_true(r.state.pops.count(DayFlow.LOCK_FINISH) <= 1, "the lock is never popped twice")
	_free_paged(r, stub)


func test_the_real_end_card_is_paged_by_the_flow() -> void:
	var r := _rig()
	var holder: Array = []
	r.flow.show_card = func(title: String, lines: Array[String]) -> Node:
		var card: EndCard = EndCard.new()
		_tree().root.add_child(card)
		card.show(title, lines, {"state": r.state})
		holder.append(card)
		return card
	_confirm(r)
	r.ui.advance()
	_drive(r)
	assert_eq(holder.size(), 1)
	var card: EndCard = holder[0]
	assert_true(card.is_paged(), "DayFlow paged the real card")
	assert_eq(card.get_beat(), 1, "still beat 1")
	assert_true(card.get_page_count() >= 1)
	assert_true(r.state.held.has(EndCard.LOCK_END), "the card holds its own lock")
	card.close()
	holder.clear()
	r.free_all()

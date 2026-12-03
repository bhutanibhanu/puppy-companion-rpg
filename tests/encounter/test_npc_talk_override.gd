## encounter-emma-cooper T8: NpcActor talk override (set_talk_override, clear_talk_override,
## has_talk_override, play_dialogue; design §7, S4). On a real NpcActor on the npc-m1 fixture
## world. A fresh ui.gd is injected as actor.ui (no UI autoload is used). Interaction goes through
## Events.interaction_requested like the player's E. Every await has a time budget; everything
## created is freed.
extends "res://tests/test_case.gd"

const NpcActor := preload("res://scripts/npc/npc_actor.gd")
const NpcScene := preload("res://scenes/actors/npc/npc.tscn")
const NpcDB := preload("res://scripts/npc/npc_db.gd")
const UIScript := preload("res://scripts/core/ui.gd")
const FixtureWorld := preload("res://tests/fixtures/npc/fixture_world.tscn")

const WAIT_MS: int = 2000
const A: Vector2i = Vector2i(1, 1)  # waypoint:a


## Counts calls and can hold the override coroutine open until release() is called.
class Probe extends RefCounted:
	signal released
	var calls: int = 0
	var hold: bool = false
	var finished: int = 0

	func run() -> void:
		calls += 1
		if hold:
			await released
		finished += 1

	func release() -> void:
		released.emit()


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _ui() -> UIScript:
	var ui: UIScript = UIScript.new()
	ui.name = "TestTalkOverrideUI"
	_tree().root.add_child(ui)
	return ui


func _world() -> Node2D:
	var world: Node2D = FixtureWorld.instantiate()
	_tree().root.add_child(world)
	return world


func _free(nodes: Array) -> void:
	for n: Variant in nodes:
		if is_instance_valid(n):
			(n as Node).free()


func _def() -> Dictionary:
	var data: Dictionary = {
		"id": "tester", "name": "Tess", "scene": "npc_fixture", "color": "#336699",
		"dialogue_id": "npc.tester", "lines": ["Hi."], "notice_bubble": "Hi!",
		"route": [
			{"marker": "waypoint:a", "wait_s": 0.5, "activity": "stand", "face": "down"},
			{"marker": "waypoint:c", "wait_s": 0.5},
		],
		"routine": {"notice_radius": 1, "notice_max_s": 2.0, "cooldown_s": 3.0,
				"resume_delay_s": 0.25, "blocked_retry_s": 0.25, "blocked_retries": 2},
	}
	var db: NpcDB = NpcDB.from_data(data, "<test_npc_talk_override>")
	assert_eq(db.get_errors(), PackedStringArray(), "the test def loads")
	return db.get_def("tester")


func _npc(world: Node, ui: Node, cell: Vector2i = A) -> NpcActor:
	var def: Dictionary = _def()
	var npc: NpcActor = NpcScene.instantiate()
	npc.auto_tick = false
	npc.ui = ui
	var route: Dictionary = NpcDB.resolve_route(def, world)
	assert_true(route["ok"], "route resolves")
	npc.configure(def, route["waypoints"], NpcActor.reserved_cells(world), 0)
	world.get_node("Actors").add_child(npc)
	assert_true(npc.place_on(world.call("get_grid"), cell, Vector2i.DOWN), "npc placed")
	return npc


func _wait_until(cond: Callable) -> bool:
	var deadline: int = Time.get_ticks_msec() + WAIT_MS
	while not cond.call() and Time.get_ticks_msec() < deadline:
		await _tree().process_frame
	return cond.call()


## Presses E on the NPC the way the player controller does.
func _talk(npc: NpcActor) -> void:
	Events.interaction_requested.emit(npc.get_interactable())


# --- wiring ---------------------------------------------------------------------------------------

func test_no_override_wiring_is_the_old_wiring() -> void:
	var ui: UIScript = _ui()
	var world: Node2D = _world()
	var npc: NpcActor = _npc(world, ui)
	assert_false(npc.has_talk_override(), "no override by default")
	assert_true(npc.get_interactable().ui == ui, "interactable.ui is actor.ui")
	# A freshly configured actor with the same ui wires the same.
	var other: NpcActor = _npc(world, ui, Vector2i(8, 1))
	assert_true(other.get_interactable().ui == other.ui, "fresh actor: interactable.ui is actor.ui")
	assert_true(other.get_interactable().ui == npc.get_interactable().ui, "same wiring")
	_free([npc, other, world, ui])


func test_no_override_wiring_with_null_ui() -> void:
	var world: Node2D = _world()
	var npc: NpcActor = _npc(world, null)
	assert_true(npc.get_interactable().ui == null, "null ui stays null (UI autoload fallback)")
	npc.set_talk_override(func() -> void: pass)
	assert_true(npc.get_interactable().ui == npc, "override points the interactable at the actor")
	npc.clear_talk_override()
	assert_true(npc.get_interactable().ui == null, "cleared: back to null")
	_free([npc, world])


func test_set_wires_actor_clear_restores() -> void:
	var ui: UIScript = _ui()
	var world: Node2D = _world()
	var npc: NpcActor = _npc(world, ui)
	var probe: Probe = Probe.new()
	npc.set_talk_override(probe.run)
	assert_true(npc.has_talk_override(), "has override")
	assert_true(npc.get_interactable().ui == npc, "interactable.ui is the actor")
	npc.clear_talk_override()
	assert_false(npc.has_talk_override(), "no override")
	assert_true(npc.get_interactable().ui == npc.ui, "restored to actor.ui")
	npc.clear_talk_override()  # idempotent
	assert_false(npc.has_talk_override(), "still none")
	assert_true(npc.get_interactable().ui == ui, "still actor.ui")
	_free([npc, world, ui])


func test_clear_without_override_leaves_an_external_ui_alone() -> void:
	var ui: UIScript = _ui()
	var other: UIScript = _ui()
	var world: Node2D = _world()
	var npc: NpcActor = _npc(world, ui)
	npc.get_interactable().ui = other
	npc.clear_talk_override()
	assert_true(npc.get_interactable().ui == other, "nothing touched when no override was set")
	_free([npc, world, ui, other])


func test_set_twice_replaces() -> void:
	var ui: UIScript = _ui()
	var world: Node2D = _world()
	var npc: NpcActor = _npc(world, ui)
	var first: Probe = Probe.new()
	var second: Probe = Probe.new()
	npc.set_talk_override(first.run)
	npc.set_talk_override(second.run)
	_talk(npc)
	assert_true(await _wait_until(func() -> bool: return second.finished == 1), "second ran")
	assert_eq(first.calls, 0, "the replaced override never ran")
	assert_eq(second.calls, 1, "the new override ran once")
	_free([npc, world, ui])


func test_setting_actor_ui_keeps_override() -> void:
	var ui: UIScript = _ui()
	var ui2: UIScript = _ui()
	var world: Node2D = _world()
	var npc: NpcActor = _npc(world, ui)
	var probe: Probe = Probe.new()
	npc.set_talk_override(probe.run)
	npc.ui = ui2
	assert_true(npc.has_talk_override(), "override kept")
	assert_true(npc.get_interactable().ui == npc, "still wired to the actor")
	npc.clear_talk_override()
	assert_true(npc.get_interactable().ui == ui2, "restores the NEW ui")
	_free([npc, world, ui, ui2])


# --- talking --------------------------------------------------------------------------------------

func test_override_runs_instead_of_dialogue() -> void:
	var ui: UIScript = _ui()
	var world: Node2D = _world()
	var npc: NpcActor = _npc(world, ui)
	var probe: Probe = Probe.new()
	npc.set_talk_override(probe.run)
	_talk(npc)
	assert_true(await _wait_until(func() -> bool: return probe.finished == 1), "override finished")
	assert_eq(probe.calls, 1, "override called once")
	assert_false(ui.is_dialogue_open(), "her dialogue never opened")
	assert_eq(ui.get_dialogue_id(), "", "no dialogue id on the ui")
	assert_false(npc.get_interactable().is_busy(), "interactable free again")
	_free([npc, world, ui])


func test_override_may_be_a_plain_function() -> void:
	var ui: UIScript = _ui()
	var world: Node2D = _world()
	var npc: NpcActor = _npc(world, ui)
	var hits: Array[int] = [0]
	npc.set_talk_override(func() -> void: hits[0] += 1)
	npc.get_interactable().interact()
	assert_eq(hits[0], 1, "a non-coroutine override runs")
	assert_false(npc.get_interactable().is_busy(), "not busy afterwards")
	assert_false(ui.is_dialogue_open(), "no dialogue")
	_free([npc, world, ui])


func test_clearing_the_override_mid_talk_frees_the_interactable() -> void:
	# The owner-playtest bug: an override whose owner is torn down mid-talk (F8 during the conversation)
	# never returned, so her Interactable stayed busy and E did nothing, ever again.
	var ui: UIScript = _ui()
	var world: Node2D = _world()
	var npc: NpcActor = _npc(world, ui)
	var probe: Probe = Probe.new()
	probe.hold = true
	npc.set_talk_override(probe.run)
	_talk(npc)
	assert_true(npc.get_interactable().is_busy(), "busy while the override runs")
	npc.clear_talk_override()
	await _tree().process_frame
	assert_false(npc.get_interactable().is_busy(), "free as soon as the override is cleared, though it never finished")
	assert_eq(probe.finished, 0, "the held override really never returned")
	_talk(npc)  # her normal dialogue is usable again
	assert_true(ui.is_dialogue_open(), "E opens her own dialogue again")
	while ui.is_dialogue_open() and ui.advance():
		await _tree().process_frame
	assert_false(ui.is_dialogue_open(), "her normal dialogue closed")
	assert_false(npc.get_interactable().is_busy(), "free after her normal dialogue")
	_free([npc, world, ui])


func test_replacing_the_override_mid_talk_frees_the_old_talk() -> void:
	var ui: UIScript = _ui()
	var world: Node2D = _world()
	var npc: NpcActor = _npc(world, ui)
	var old: Probe = Probe.new()
	old.hold = true
	npc.set_talk_override(old.run)
	_talk(npc)
	assert_true(npc.get_interactable().is_busy(), "busy with the old override")
	var fresh: Probe = Probe.new()
	npc.set_talk_override(fresh.run)
	await _tree().process_frame
	assert_false(npc.get_interactable().is_busy(), "the old talk stopped waiting")
	_talk(npc)
	assert_eq(fresh.calls, 1, "E runs the new override")
	assert_true(await _wait_until(func() -> bool: return fresh.finished == 1), "the new talk finished")
	assert_false(npc.get_interactable().is_busy(), "free afterwards")
	_free([npc, world, ui])


func test_second_request_ignored_while_override_pending() -> void:
	var ui: UIScript = _ui()
	var world: Node2D = _world()
	var npc: NpcActor = _npc(world, ui)
	var probe: Probe = Probe.new()
	probe.hold = true
	npc.set_talk_override(probe.run)
	_talk(npc)
	assert_eq(probe.calls, 1, "override started")
	assert_true(npc.get_interactable().is_busy(), "interactable busy while pending")
	_talk(npc)
	_talk(npc)
	await _tree().process_frame
	assert_eq(probe.calls, 1, "second and third E ignored")
	probe.release()
	assert_true(await _wait_until(func() -> bool: return probe.finished == 1), "finished after release")
	assert_false(npc.get_interactable().is_busy(), "free after it ends")
	assert_eq(probe.calls, 1, "ran exactly once")
	_free([npc, world, ui])


func test_normal_dialogue_without_override() -> void:
	var ui: UIScript = _ui()
	var world: Node2D = _world()
	var npc: NpcActor = _npc(world, ui)
	_talk(npc)
	assert_true(ui.is_dialogue_open(), "dialogue opens through the injected ui")
	assert_eq(ui.get_current_line(), {"speaker": "Tess", "text": "Hi.", "id": "npc.tester"},
			"her normal line")
	ui.advance()
	assert_true(await _wait_until(func() -> bool: return not npc.get_interactable().is_busy()),
			"talk ended")
	_free([npc, world, ui])


func test_clear_restores_normal_dialogue() -> void:
	var ui: UIScript = _ui()
	var world: Node2D = _world()
	var npc: NpcActor = _npc(world, ui)
	var probe: Probe = Probe.new()
	npc.set_talk_override(probe.run)
	npc.clear_talk_override()
	_talk(npc)
	assert_eq(probe.calls, 0, "cleared override not called")
	assert_true(ui.is_dialogue_open(), "her dialogue opened")
	assert_eq(ui.get_current_line(), {"speaker": "Tess", "text": "Hi.", "id": "npc.tester"})
	ui.advance()
	assert_true(await _wait_until(func() -> bool: return not npc.get_interactable().is_busy()),
			"talk ended")
	_free([npc, world, ui])


func test_play_dialogue_forwards_when_override_is_stale() -> void:
	var ui: UIScript = _ui()
	var world: Node2D = _world()
	var npc: NpcActor = _npc(world, ui)
	var probe: Probe = Probe.new()
	npc.set_talk_override(probe.run)
	probe = null  # the callable's RefCounted target is gone: the override is no longer valid
	assert_false(npc.has_talk_override(), "a callable on a freed target is not an override")
	assert_true(npc.get_interactable().ui == npc, "the wiring is still in place")
	_talk(npc)
	assert_true(ui.is_dialogue_open(), "falls through to the real ui")
	ui.advance()
	assert_true(await _wait_until(func() -> bool: return not npc.get_interactable().is_busy()),
			"talk ended")
	_free([npc, world, ui])


# --- tree ----------------------------------------------------------------------------------------

func test_leaving_tree_clears_override_and_reentry_keeps_normal_wiring() -> void:
	var ui: UIScript = _ui()
	var world: Node2D = _world()
	var npc: NpcActor = _npc(world, ui)
	var probe: Probe = Probe.new()
	npc.set_talk_override(probe.run)
	var actors: Node = npc.get_parent()
	actors.remove_child(npc)
	assert_false(npc.has_talk_override(), "override cleared on leaving the tree")
	assert_true(npc.get_interactable().ui == ui, "interactable.ui is actor.ui while out")
	actors.add_child(npc)
	await _tree().process_frame
	assert_false(npc.has_talk_override(), "still none after re-entry")
	assert_true(npc.get_interactable().ui == ui, "normal wiring after re-entry")
	_talk(npc)
	assert_eq(probe.calls, 0, "old override never runs")
	assert_true(ui.is_dialogue_open(), "normal dialogue plays after re-entry")
	ui.advance()
	assert_true(await _wait_until(func() -> bool: return not npc.get_interactable().is_busy()),
			"talk ended")
	_free([npc, world, ui])


func test_leaving_tree_does_not_touch_control() -> void:
	var ui: UIScript = _ui()
	var world: Node2D = _world()
	var npc: NpcActor = _npc(world, ui)
	assert_true(npc.take_control(), "controlled")
	var probe: Probe = Probe.new()
	npc.set_talk_override(probe.run)
	var actors: Node = npc.get_parent()
	actors.remove_child(npc)
	assert_true(npc.is_controlled(), "control state untouched by leaving the tree")
	actors.add_child(npc)
	await _tree().process_frame
	assert_true(npc.is_controlled(), "control state untouched by re-entry")
	_free([npc, world, ui])


func test_freed_actor_with_pending_override_does_not_error() -> void:
	var ui: UIScript = _ui()
	var world: Node2D = _world()
	var npc: NpcActor = _npc(world, ui)
	var probe: Probe = Probe.new()
	probe.hold = true
	npc.set_talk_override(probe.run)
	_talk(npc)
	assert_eq(probe.calls, 1, "override pending")
	npc.free()
	await _tree().process_frame
	probe.release()
	await _tree().process_frame
	assert_true(is_instance_valid(world), "world survives")
	_free([world, ui])

## world-m2 T10: the walk's props and the park arrival, end to end through the REAL dialogue director.
## A real neighborhood scene is instantiated under the tree root (no router). Its OWN Discovery nodes
## (the five animals), its park sign and its OWN ParkArrival node are the nodes under test. A DialogueDirector
## is registered on a FRESH UI with the real data/dialogue/ and a FRESH game_state.gd instance, which is
## also injected as `state` into the Discovery and ParkArrival nodes (and the fresh UI as their `ui`).
## Discoveries are started by pressing the E key through a real PlayerController facing the prop from a
## walkable neighbour of its marker cell; panels are advanced with E too. The arrival is driven by
## `Events.player_moved.emit(cell)` and `tick(dt)` (auto_tick off) with a fake encounter director.
##
## The ParkArrival reads input locks from the GameState AUTOLOAD by design, and the fresh UI pushes its
## locks there. So every test snapshots the autoload's flags and lock reasons, asserts no lock reason is
## left, restores it (new_game() + from_dict(saved)), and asserts its flags are unchanged. Neither the
## UI nor the SceneRouter autoload is driven. Every await has a frame or time budget; every node is freed.
## Puppy behaviour is puppy-m2's and is not tested here.
extends "res://tests/test_case.gd"

const UIScript := preload("res://scripts/core/ui.gd")
const Interactable := preload("res://scripts/core/interactable.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const DialogueDB := preload("res://scripts/dialogue/dialogue_db.gd")
const DialogueDirector := preload("res://scripts/dialogue/dialogue_director.gd")
const GameStateScript := preload("res://scripts/core/game_state.gd")
const PlayerScene := preload("res://scenes/actors/player/player.tscn")
const PlayerController := preload("res://scripts/core/player_controller.gd")
const NeighborhoodScene := preload("res://scenes/world/neighborhood.tscn")

const WAIT_MS: int = 2000
const MAX_PRESSES: int = 20
const NO_LOCKS: PackedStringArray = []
const IDS: Array[String] = ["hedgehog", "cat", "duckling", "frog", "bunny"]
const ARRIVAL_ID: String = "neighborhood.park_arrival"
const ARRIVED_FLAG: String = "walk.arrived_park"
const GATE_A := Vector2i(10, 13)
const GATE_B := Vector2i(11, 13)
const INSIDE := Vector2i(10, 14)
const OUTSIDE_SIDEWALK := Vector2i(12, 12)
const CHECK: float = 0.25


## A fake encounter director with a settable is_active().
class FakeDirector extends Node:
	var active: bool = false

	func is_active() -> bool:
		return active


# --- Helpers ---

func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _frames(n: int) -> void:
	for i: int in n:
		await _tree().process_frame


func _wait_until(cond: Callable) -> bool:
	var deadline: int = Time.get_ticks_msec() + WAIT_MS
	while not cond.call() and Time.get_ticks_msec() < deadline:
		await _tree().process_frame
	return cond.call()


func _free(node: Node) -> void:
	if is_instance_valid(node):
		node.queue_free()
	await _tree().process_frame


func _key_e() -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_E
	event.pressed = true
	return event


func _line(ui: UIScript) -> String:
	return ui.get_current_line().get("text", "")


func _discovery_dialogue(id: String) -> String:
	return "neighborhood.discovery." + id


func _flag_name(id: String) -> String:
	return "walk.discovered." + id


## What the test must leave unchanged on the autoload: [flags, lock reasons, saved dict].
func _snap() -> Array:
	return [GameState.flags.duplicate(true), GameState.get_input_lock_reasons(), GameState.to_dict()]


## The text panels of `node_id` in dialogue `id` (a string or an array in the data), as an array.
func _data_panels(db: DialogueDB, id: String, node_id: String) -> Array:
	var d: Dictionary = db.get_dialogue(id)
	if d.is_empty():
		return []
	var node: Dictionary = (d["nodes"] as Dictionary).get(node_id, {})
	var text: Variant = node.get("text", "")
	return [text] if text is String else (text as Array).duplicate()


func _data_speaker(db: DialogueDB, id: String, node_id: String) -> String:
	var d: Dictionary = db.get_dialogue(id)
	if d.is_empty():
		return "?"
	return String(((d["nodes"] as Dictionary).get(node_id, {}) as Dictionary).get("speaker", ""))


func _find(world: Node, interaction_id: String) -> Interactable:
	for child: Node in world.get_children():
		if child is Node and child.get("interaction_id") == interaction_id:
			return child as Interactable
	return null


## A walkable, unoccupied 4-neighbour of `cell` that is not a door cell. (-1, -1) if there is none.
func _front_cell(world: Node, cell: Vector2i) -> Vector2i:
	var grid: WorldGrid = world.call("get_grid")
	var doors: Array[Vector2i] = []
	var markers: Dictionary = world.call("get_markers")
	for name: String in markers:
		if name.begins_with("door:"):
			for c: Vector2i in markers[name]:
				doors.append(c)
	for n: Vector2i in WorldGrid.neighbors4(cell):
		if grid.in_bounds(n) and not grid.is_blocked(n) and not n in doors:
			return n
	return Vector2i(-1, -1)


## The real neighborhood, a fresh UI + director (real data, fresh state), the scene's own
## Discovery / ParkArrival nodes pointed at them, and a fake encounter director on the arrival.
func _setup() -> Dictionary:
	var snap: Array = _snap()
	var conns: int = Events.player_moved.get_connections().size()
	var ui: UIScript = UIScript.new()
	ui.name = "WalkFlowTestUI"
	_tree().root.add_child(ui)
	var world: Node = NeighborhoodScene.instantiate()
	_tree().root.add_child(world)
	var gs: Node = GameStateScript.new()
	var db: DialogueDB = DialogueDB.load_default()
	assert_eq(db.get_errors(), PackedStringArray(), "data/dialogue loads with no errors")
	var d: DialogueDirector = DialogueDirector.new()
	d.name = "WalkFlowTestDirector"
	d.ui = ui
	d.db = db
	d.state = gs
	_tree().root.add_child(d)
	assert_true(ui.has_dialogue_handler(), "the director registered on the fresh UI")
	var fake := FakeDirector.new()
	world.add_child(fake)
	# Every Interactable (the signs too) and the ParkArrival use the fresh UI; those with flags use the fresh state.
	for child: Node in world.get_children():
		if "ui" in child:
			child.set("ui", ui)
		if "state" in child:
			child.set("state", gs)
	var pa: Node = world.get_node("ParkArrival")
	pa.set("auto_tick", false)
	pa.set("encounter_director", fake)
	var log: Array = []
	var on_started := func(k: String) -> void: log.append("started:" + k)
	var on_ended := func(k: String) -> void: log.append("ended:" + k)
	Events.dialogue_started.connect(on_started)
	Events.dialogue_ended.connect(on_ended)
	return {"ui": ui, "world": world, "state": gs, "director": d, "db": db, "fake": fake, "pa": pa,
		"player": null, "log": log, "on_started": on_started, "on_ended": on_ended,
		"snap": snap, "conns": conns}


func _teardown(env: Dictionary) -> void:
	Events.dialogue_started.disconnect(env["on_started"])
	Events.dialogue_ended.disconnect(env["on_ended"])
	_remove_player(env)
	await _free(env["director"])
	await _free(env["world"])
	await _free(env["ui"])
	(env["state"] as Node).free()
	await _frames(1)
	var snap: Array = env["snap"]
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "no input lock reason left on the autoload")
	assert_false(UI.has_dialogue_handler(), "the UI autoload was never given a handler")
	assert_false(UI.is_dialogue_open(), "the UI autoload stayed idle")
	assert_eq(Events.player_moved.get_connections().size(), env["conns"], "no player_moved connection leaked")
	GameState.new_game()
	GameState.from_dict(snap[2])
	assert_eq(GameState.flags, snap[0], "the GameState autoload flags are what they were")
	assert_eq(GameState.get_input_lock_reasons(), snap[1], "the autoload lock set is what it was")


func _remove_player(env: Dictionary) -> void:
	var player: Node = env["player"]
	if player != null and is_instance_valid(player):
		(player as PlayerController).get_mover().release()
		player.get_parent().remove_child(player)
		player.free()
	env["player"] = null


## A real PlayerController on a walkable neighbour of the prop's marker cell, facing it.
func _place_player(env: Dictionary, marker: String) -> void:
	_remove_player(env)
	var world: Node = env["world"]
	var cell: Vector2i = world.call("get_marker_cell", marker)
	var front: Vector2i = _front_cell(world, cell)
	assert_true(front != Vector2i(-1, -1), "%s at %s has a walkable neighbour" % [marker, cell])
	var player: PlayerController = PlayerScene.instantiate()
	world.get_node("Actors").add_child(player)
	assert_true(player.setup(world.call("get_grid"), front, cell - front), "player at %s facing %s" % [front, marker])
	env["player"] = player


## Presses E (the UI's _input first, then the player's _unhandled_input).
func _press_e() -> void:
	_tree().root.push_input(_key_e())


## Reads and advances the open dialogue to its end with E. Returns one entry per panel:
## {text, speaker, probe} where probe is `probe.call()` taken while that panel was open.
func _read_panels(env: Dictionary, probe: Callable) -> Array:
	var ui: UIScript = env["ui"]
	var panels: Array = []
	var presses: int = 0
	while ui.is_dialogue_open() and presses < MAX_PRESSES:
		var line: Dictionary = ui.get_current_line()
		var text: String = line.get("text", "")
		panels.append({"text": text, "speaker": line.get("speaker", ""), "probe": probe.call()})
		await _frames(2)  # the UI ignores input in the frame a line opened
		_press_e()
		presses += 1
		var changed: bool = await _wait_until(func() -> bool:
			return not ui.is_dialogue_open() or _line(ui) != text)
		assert_true(changed, "pressing E moved past the panel '%s'" % text)
	return panels


func _flag_probe(env: Dictionary, flag: String) -> Callable:
	var gs: Node = env["state"]
	return func() -> Variant: return gs.call("get_flag", flag, "unset")


## Faces `id`'s discovery, presses E, and plays it to the end. Returns {panels, it}.
func _visit(env: Dictionary, id: String) -> Dictionary:
	var dialogue_id: String = _discovery_dialogue(id)
	var it: Interactable = _find(env["world"], dialogue_id)
	assert_true(it != null, "%s is in the scene" % dialogue_id)
	if it == null:
		return {"panels": [], "it": null}
	_place_player(env, "object:discovery_" + id)
	var ui: UIScript = env["ui"]
	_press_e()
	assert_true(await _wait_until(func() -> bool: return ui.is_dialogue_open()), "%s: E opened it" % dialogue_id)
	assert_true((env["director"] as DialogueDirector).is_running(), "%s: the director runs it" % dialogue_id)
	var panels: Array = await _read_panels(env, _flag_probe(env, _flag_name(id)))
	assert_true(await _wait_until(func() -> bool: return not it.is_busy()), "%s: free again" % dialogue_id)
	assert_false(ui.is_dialogue_open(), "%s: the panel closed" % dialogue_id)
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "%s: no input lock left" % dialogue_id)
	return {"panels": panels, "it": it}


func _texts(panels: Array) -> Array:
	var out: Array = []
	for p: Dictionary in panels:
		out.append(p["text"])
	return out


func _probes(panels: Array) -> Array:
	var out: Array = []
	for p: Dictionary in panels:
		out.append(p["probe"])
	return out


func _started(env: Dictionary, dialogue_id: String) -> int:
	return (env["log"] as Array).count("started:" + dialogue_id)


func _gate(env: Dictionary) -> void:
	Events.player_moved.emit(GATE_A)


func _arrived(env: Dictionary) -> Variant:
	return (env["state"] as Node).call("get_flag", ARRIVED_FLAG, "unset")


## Asserts the arrival dialogue is open with the data's two panels, then plays it out.
## The flag must already be true at every panel.
func _play_out_arrival(env: Dictionary, label: String) -> void:
	var ui: UIScript = env["ui"]
	var db: DialogueDB = env["db"]
	var expected: Array = _data_panels(db, ARRIVAL_ID, "arrive")
	assert_true(await _wait_until(func() -> bool: return ui.is_dialogue_open()), "%s: the arrival opened" % label)
	assert_eq(_line(ui), expected[0], "%s: the first panel is the data text" % label)
	var panels: Array = await _read_panels(env, _flag_probe(env, ARRIVED_FLAG))
	assert_eq(_texts(panels), expected, "%s: the arrival shows the data's two panels" % label)
	assert_eq(expected.size(), 2, "%s: the data has two panels" % label)
	assert_eq(_probes(panels), [true, true], "%s: walk.arrived_park was already true while the panel was open" % label)
	assert_eq(panels[0]["speaker"], "", "%s: no speaker" % label)
	var pa: Node = env["pa"]
	assert_true(await _wait_until(func() -> bool: return not pa.call("is_playing")), "%s: the arrival finished" % label)
	assert_false(ui.is_dialogue_open(), "%s: the panel closed" % label)
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "%s: no input lock left" % label)


# --- 1. First visit: the real data dialogue, flag only after it ends -------------------------------

func test_each_discovery_plays_its_data_dialogue_and_sets_its_flag_only_after_it_ends() -> void:
	for id: String in IDS:
		var env: Dictionary = await _setup()
		var db: DialogueDB = env["db"]
		var dialogue_id: String = _discovery_dialogue(id)
		var expected: Array = _data_panels(db, dialogue_id, "first")
		assert_eq(expected.size(), 2, "%s: the data has two first-visit panels" % id)
		var gs: Node = env["state"]
		var r: Dictionary = await _visit(env, id)
		var panels: Array = r["panels"]
		assert_eq(_texts(panels), expected, "%s: the real first-visit panels, in order" % id)
		assert_eq(String(panels[0]["text"]), String(expected[0]), "%s: the first panel is the first data panel" % id)
		for p: Dictionary in panels:
			assert_eq(p["speaker"], "", "%s: no speaker" % id)
		assert_eq(_probes(panels), ["unset", "unset"], "%s: the flag was unset while each panel was open" % id)
		assert_eq(gs.call("get_flag", _flag_name(id), false), true, "%s: the flag is true after it ended" % id)
		assert_eq(gs.get("flags"), {_flag_name(id): true}, "%s: nothing else was set" % id)
		assert_eq(env["log"], ["started:" + dialogue_id, "ended:" + dialogue_id], "%s: one dialogue" % id)
		assert_eq((r["it"] as Node).call("get_errors"), PackedStringArray(), "%s: no errors" % id)
		await _teardown(env)


# --- 2. Second visit: the repeat line, nothing more written ----------------------------------------

func test_a_second_visit_shows_the_repeat_line_and_changes_nothing() -> void:
	for id: String in IDS:
		var env: Dictionary = await _setup()
		var db: DialogueDB = env["db"]
		var dialogue_id: String = _discovery_dialogue(id)
		var gs: Node = env["state"]
		await _visit(env, id)
		var flags_before: Dictionary = (gs.get("flags") as Dictionary).duplicate(true)
		assert_eq(flags_before, {_flag_name(id): true}, "%s: visited once" % id)
		var r: Dictionary = await _visit(env, id)
		var panels: Array = r["panels"]
		var again: Array = _data_panels(db, dialogue_id, "again")
		assert_eq(again.size(), 1, "%s: the data has one repeat line" % id)
		assert_eq(_texts(panels), again, "%s: the repeat line from the data (the variants entry)" % id)
		assert_eq(panels[0]["speaker"], "", "%s: no speaker on the repeat line" % id)
		assert_eq(gs.get("flags"), flags_before, "%s: the flags are exactly unchanged by the second visit" % id)
		assert_eq(env["log"], ["started:" + dialogue_id, "ended:" + dialogue_id,
				"started:" + dialogue_id, "ended:" + dialogue_id], "%s: two dialogues" % id)
		await _teardown(env)


# --- 3. Different discoveries keep to their own flags ----------------------------------------------

func test_two_different_discoveries_set_only_their_own_flags() -> void:
	var env: Dictionary = await _setup()
	var gs: Node = env["state"]
	await _visit(env, "hedgehog")
	assert_eq(gs.get("flags"), {_flag_name("hedgehog"): true}, "only the hedgehog's flag after the hedgehog")
	await _visit(env, "frog")
	assert_eq(gs.get("flags"), {_flag_name("hedgehog"): true, _flag_name("frog"): true},
			"the hedgehog's and the frog's flags only")
	for id: String in ["cat", "duckling", "bunny"]:
		assert_eq(gs.call("get_flag", _flag_name(id), "unset"), "unset", "%s stays unset" % id)
	assert_eq(gs.call("get_flag", ARRIVED_FLAG, "unset"), "unset", "no arrival flag from a discovery")
	await _teardown(env)


# --- 4. The park sign ------------------------------------------------------------------------------

func test_the_park_sign_plays_its_data_dialogue_and_sets_no_flag() -> void:
	var env: Dictionary = await _setup()
	var db: DialogueDB = env["db"]
	var gs: Node = env["state"]
	var id: String = "neighborhood.park_sign"
	var it: Interactable = _find(env["world"], id)
	assert_true(it != null, "the park sign is in the scene")
	_place_player(env, "object:park_sign")
	var ui: UIScript = env["ui"]
	_press_e()
	assert_true(await _wait_until(func() -> bool: return ui.is_dialogue_open()), "E opened the sign")
	var expected: Array = _data_panels(db, id, "read")
	assert_eq(expected.size(), 1)
	assert_eq(_data_speaker(db, id, "read"), "Sign")
	var panels: Array = await _read_panels(env, func() -> Variant: return (gs.get("flags") as Dictionary).size())
	assert_eq(_texts(panels), expected, "the real sign text from the data")
	assert_eq(panels[0]["speaker"], "Sign", "the speaker is Sign")
	assert_eq(_probes(panels), [0], "no flag while it was open")
	assert_true(await _wait_until(func() -> bool: return not it.is_busy()), "the sign is free again")
	assert_eq(gs.get("flags"), {}, "the sign set no flag")
	assert_eq(env["log"], ["started:" + id, "ended:" + id])
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "no input lock left")
	await _teardown(env)


# --- 5. Arrival at the gate ------------------------------------------------------------------------

func test_arrival_plays_once_at_the_gate_through_the_real_director() -> void:
	var env: Dictionary = await _setup()
	var pa: Node = env["pa"]
	var gs: Node = env["state"]
	assert_eq(_arrived(env), "unset", "the arrival flag starts unset")
	Events.player_moved.emit(GATE_A)
	assert_eq(_arrived(env), true, "the flag is already set as the dialogue opens")
	assert_eq(_started(env, ARRIVAL_ID), 1, "the arrival dialogue started")
	await _play_out_arrival(env, "gate")
	assert_eq(env["log"], ["started:" + ARRIVAL_ID, "ended:" + ARRIVAL_ID], "one arrival dialogue")
	Events.player_moved.emit(GATE_B)
	Events.player_moved.emit(GATE_A)
	pa.call("tick", CHECK)
	pa.call("tick", CHECK)
	await _frames(2)
	assert_false((env["ui"] as UIScript).is_dialogue_open(), "a later gate step opens nothing")
	assert_eq(_started(env, ARRIVAL_ID), 1, "still one arrival")
	assert_eq(gs.get("flags"), {ARRIVED_FLAG: true})
	assert_eq(pa.call("get_errors"), PackedStringArray())
	await _teardown(env)


# --- 6. Deferred by an active encounter ------------------------------------------------------------

func test_arrival_deferred_by_an_active_encounter_plays_once_when_it_ends_without_a_new_gate_step() -> void:
	var env: Dictionary = await _setup()
	var pa: Node = env["pa"]
	var fake: FakeDirector = env["fake"]
	var ui: UIScript = env["ui"]
	fake.active = true
	Events.player_moved.emit(GATE_A)
	assert_true(pa.call("is_pending"), "pending")
	assert_false(ui.is_dialogue_open(), "nothing opened with the encounter active")
	assert_eq(_arrived(env), "unset", "the flag is unset")
	Events.player_moved.emit(INSIDE)
	pa.call("tick", CHECK)
	assert_false(ui.is_dialogue_open(), "still nothing while the encounter is active and the player is in the park")
	assert_eq(_arrived(env), "unset")
	fake.active = false
	pa.call("tick", CHECK)
	assert_eq(_started(env, ARRIVAL_ID), 1, "the arrival opened without another gate step")
	await _play_out_arrival(env, "deferred")
	pa.call("tick", CHECK)
	pa.call("tick", CHECK)
	await _frames(2)
	assert_eq(_started(env, ARRIVAL_ID), 1, "once only")
	assert_eq(env["log"], ["started:" + ARRIVAL_ID, "ended:" + ARRIVAL_ID])
	await _teardown(env)


# --- 7. Cancelled by leaving the park --------------------------------------------------------------

func test_arrival_cancelled_by_leaving_the_park_then_plays_once_on_a_new_gate_step() -> void:
	var env: Dictionary = await _setup()
	var pa: Node = env["pa"]
	var fake: FakeDirector = env["fake"]
	var ui: UIScript = env["ui"]
	fake.active = true
	Events.player_moved.emit(GATE_A)
	assert_true(pa.call("is_pending"), "pending")
	Events.player_moved.emit(OUTSIDE_SIDEWALK)
	assert_false(pa.call("is_pending"), "leaving the park cancelled it")
	fake.active = false
	pa.call("tick", CHECK)
	pa.call("tick", CHECK)
	await _frames(2)
	assert_false(ui.is_dialogue_open(), "nothing opened after the cancel")
	assert_eq(_started(env, ARRIVAL_ID), 0)
	assert_eq(_arrived(env), "unset", "the flag stayed unset")
	Events.player_moved.emit(GATE_B)
	assert_eq(_started(env, ARRIVAL_ID), 1, "stepping on the gate again plays it")
	await _play_out_arrival(env, "re-armed")
	Events.player_moved.emit(GATE_A)
	pa.call("tick", CHECK)
	await _frames(2)
	assert_eq(_started(env, ARRIVAL_ID), 1, "once only")
	await _teardown(env)


# --- 8. Blocked by an open discovery dialogue ------------------------------------------------------

func test_arrival_waits_for_an_open_discovery_dialogue_then_plays_on_a_tick() -> void:
	var env: Dictionary = await _setup()
	var pa: Node = env["pa"]
	var ui: UIScript = env["ui"]
	var it: Interactable = _find(env["world"], _discovery_dialogue("cat"))
	_place_player(env, "object:discovery_cat")
	_press_e()
	assert_true(await _wait_until(func() -> bool: return ui.is_dialogue_open()), "the cat dialogue opened")
	assert_true(GameState.is_input_locked(), "the autoload lock is held while it is open")
	var cat_first: String = _line(ui)
	Events.player_moved.emit(GATE_A)
	assert_true(pa.call("is_pending"), "the gate step is pending")
	assert_eq(_started(env, ARRIVAL_ID), 0, "no arrival opened over the discovery")
	assert_eq(_arrived(env), "unset", "the flag is unset")
	assert_eq(_line(ui), cat_first, "the discovery panel is still the one showing")
	assert_eq(env["log"], ["started:" + _discovery_dialogue("cat")], "only the discovery is open")
	pa.call("tick", CHECK)
	assert_eq(_started(env, ARRIVAL_ID), 0, "still blocked at the re-check")
	var panels: Array = await _read_panels(env, _flag_probe(env, _flag_name("cat")))
	assert_eq(panels.size(), 2, "the cat dialogue played out")
	assert_true(await _wait_until(func() -> bool: return not it.is_busy()), "the cat is free again")
	assert_eq(_started(env, ARRIVAL_ID), 0, "ending the discovery does not itself play the arrival")
	assert_true(pa.call("is_pending"), "still pending")
	pa.call("tick", CHECK)
	assert_eq(_started(env, ARRIVAL_ID), 1, "the arrival plays at the next check, the player still in the park")
	await _play_out_arrival(env, "after discovery")
	assert_eq((env["state"] as Node).get("flags"), {_flag_name("cat"): true, ARRIVED_FLAG: true})
	await _teardown(env)

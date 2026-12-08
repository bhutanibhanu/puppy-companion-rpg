## npc-m4 T6 (acceptance of the approved scope): Mrs. Wilson's scene in the REAL boot path with real keys. A real Main (fresh
## router and UI injected, EncounterFixture), its own NpcDirector and NpcMemoryWiring, the real neighborhood, Mrs. Wilson,
## Emma and Cooper spawned by the director, the real puppy DogController. The player walks to her on real steps and talks
## with real key events (`interact`, `move_down`, `confirm`, `cancel` through Input.parse_input_event).
## Covered: all three choices for all three temperaments, in a comfortable and an uneasy state, each ending cleanly (the
## dialogue closed, no input lock, the expected puppy emote, the record written once, stats moved once or not at all);
## her routine resumes after a talk; a second talk gives the one remembered line and records nothing; Esc and an
## interruption mid-talk are retried without a duplicate record or reward; a scene round trip (house and back) keeps the
## record, sets her repeat bubble and a third talk still gives the remembered line; Emma and Cooper are present beside
## her and the park gate and the house door stay reachable while she stands at either waypoint.
## Evidence kind: scripted (a test drives the keys), not a human playthrough. Every await has a frame or time budget.
## GameState is restored by EncounterFixture.dispose; the dialogue director's ui is put back on the autoload before Main
## is freed so its handler is cleared there.
extends "res://tests/test_case.gd"

const EncounterFixture := preload("res://tests/encounter/encounter_fixture.gd")
const NpcMemoryWiring := preload("res://scripts/npc/npc_memory_wiring.gd")
const Interactable := preload("res://scripts/core/interactable.gd")
const GridPath := preload("res://scripts/npc/grid_path.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

const ID: String = "mrs_wilson"
const EVENT: String = "mrs_wilson_petting"
const TALK_BUDGET_MS: int = 10000
const PLANTS: Vector2i = Vector2i(14, 7)
## npc-m5 (D-190): her other three stops (front yard, north sidewalk, flower beds).
const OTHER_STOPS: Array[Vector2i] = [Vector2i(10, 7), Vector2i(22, 9), Vector2i(27, 8)]
const DOOR: Vector2i = Vector2i(5, 5)
const GATE: Vector2i = Vector2i(10, 13)
const FROM_HOUSE: Vector2i = Vector2i(5, 6)

const ASK: String = "Oh, aren't you precious! May I pet your puppy?"
const ASK_AGAIN: String = "Oh, hello again! May I pet your puppy now?"
const SLOW: String = "Sure. Please go slowly."
const SNIFF: String = "Could you let it sniff your hand first?"
const NO: String = "Sorry, not today. It's still settling in."
const REPEAT_ENJOYED: String = "Hello again, you two! Thank you for letting me say hello earlier. Such soft ears!"
const REPEAT_DECLINED: String = "Hello again, you two! Enjoy your walk."
const REPEAT_BUBBLE: String = "Hello again, you two!"
const FIRST_BUBBLE: String = "Oh! Hello there, little one."
const COMFORTABLE_EMOTE: Dictionary = {"curious": "curious", "cautious": "happy", "playful": "excited"}


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


# --- Setup and teardown ------------------------------------------------------------------------------------------------

## The real boot path, her routine parked (a test turns it on where it needs her walking), Emma parked at her bench.
func _build(temperament: String) -> Dictionary:
	var f: Dictionary = await EncounterFixture.build(self, {"keep_main_director": true, "emma_ticks": false,
			"dogs_tick": false})
	assert_true(f["ok"], "the real boot path built")
	if not f["ok"]:
		return f
	var main: Node = f["main"]
	var dd: Node = main.get_dialogue_director()
	assert_true(dd != null and dd.db != null, "the dialogue director has the wiring's DB")
	dd.ui = f["ui"]
	(f["ui"] as Node).set_dialogue_handler(dd.handle)
	assert_true(dd.db.has("npc.mrs_wilson"), "her dialogue is in that DB")
	GameState.puppy.temperament_id = temperament
	_find_wilson(f)
	assert_true(f["wilson"] != null, "Mrs. Wilson is outside")
	if f["wilson"] != null:
		f["wilson"].auto_tick = false
		f["wilson"].get_mover().step_time = 0.05
	return f


func _find_wilson(f: Dictionary) -> void:
	f["wilson"] = (f["main"] as Node).get_npc_director().get_npc(ID)


func _dispose(f: Dictionary) -> void:
	var main: Node = f.get("main")
	if main != null and is_instance_valid(main) and main.get_dialogue_director() != null:
		main.get_dialogue_director().ui = UI
	await EncounterFixture.dispose(f)


## A clean slate for one scenario: her memory and the puppy's stats.
func _reset(stress: float, confidence: float) -> void:
	GameState.npcs.erase(ID)
	GameState.puppy.set_stat("bond", 50.0)
	GameState.puppy.set_stat("stress", stress)
	GameState.puppy.set_stat("confidence", confidence)


# --- Real keys ----------------------------------------------------------------------------------------------------------

func _key(action: StringName) -> void:
	var events: Array[InputEvent] = InputMap.action_get_events(action)
	assert_false(events.is_empty(), "the action %s has a key" % action)
	if events.is_empty():
		return
	var down: InputEvent = events[0].duplicate()
	down.set("pressed", true)
	Input.parse_input_event(down)
	await EncounterFixture.wait_frames(self, 1)
	var up: InputEvent = events[0].duplicate()
	up.set("pressed", false)
	Input.parse_input_event(up)
	await EncounterFixture.wait_frames(self, 1)


## Presses the keys through the open conversation: `interact` dismisses a line; a menu is answered with the next of
## `picks` (move_down to its index, then confirm); an empty `picks` answers a menu with Esc (`cancel`). Returns
## {lines, menus}. Stops when the dialogue closes or the budget ends.
func _converse(f: Dictionary, picks: Array[String]) -> Dictionary:
	var ui: Node = f["ui"]
	var seen: Dictionary = {"lines": [], "menus": []}
	var left: Array[String] = picks.duplicate()
	var deadline: int = Time.get_ticks_msec() + TALK_BUDGET_MS
	await EncounterFixture.wait_frames(self, 2)
	while ui.is_dialogue_open() and Time.get_ticks_msec() < deadline:
		var text: String = str(ui.get_current_line().get("text", ""))
		if seen["lines"].is_empty() or seen["lines"][-1] != text:
			seen["lines"].append(text)
		if ui.is_choice_open():
			var options: PackedStringArray = ui.get_choice_options()
			seen["menus"].append(Array(options))
			if left.is_empty():
				await _key(&"cancel")
				continue
			var index: int = options.find(left[0])
			if index < 0:
				break
			left.pop_front()
			for i: int in index:
				await _key(&"move_down")
			await _key(&"confirm")
		else:
			await _key(&"interact")
	return seen


# --- Walking ------------------------------------------------------------------------------------------------------------

func _cell(f: Dictionary, actor: Node) -> Vector2i:
	return (f["grid"] as WorldGrid).get_cell(actor)


func _distance(f: Dictionary) -> int:
	return WorldGrid.manhattan(_cell(f, f["player"]), _cell(f, f["wilson"]))


## The free cell next to her that the player reaches in the fewest steps.
func _beside(f: Dictionary) -> Vector2i:
	var grid: WorldGrid = f["grid"]
	var from: Vector2i = _cell(f, f["player"])
	var best: Vector2i = WorldGrid.NO_CELL
	var best_len: int = 1 << 30
	for next: Vector2i in WorldGrid.neighbors4(_cell(f, f["wilson"])):
		if not grid.in_bounds(next) or grid.is_blocked(next):
			continue
		var path: Array[Vector2i] = GridPath.find_path(grid, from, next)
		if path.is_empty() and next != from:
			continue
		if path.size() < best_len:
			best_len = path.size()
			best = next
	return best


## Real steps until the player stands next to her, then a blocked real step toward her (it only turns).
func _approach(f: Dictionary, budget_steps: int = 160) -> bool:
	var grid: WorldGrid = f["grid"]
	var reached: bool = false
	for i: int in budget_steps:
		if _distance(f) == 1:
			reached = true
			break
		var ui: Node = f["ui"]
		if ui.is_dialogue_open():
			await _key(&"interact")
			continue
		var target: Vector2i = _beside(f)
		var at: Vector2i = _cell(f, f["player"])
		var path: Array[Vector2i] = GridPath.find_path(grid, at, target) if target != WorldGrid.NO_CELL else []
		if path.is_empty():
			await EncounterFixture.wait_frames(self, 5)
			continue
		await EncounterFixture.step_player(f, path[0] - at)
	assert_true(reached or _distance(f) == 1, "the player walked up to Mrs. Wilson on real steps")
	if _distance(f) != 1:
		return false
	var toward: Vector2i = _cell(f, f["wilson"]) - _cell(f, f["player"])
	if f["player_mover"].facing != toward:
		await EncounterFixture.step_player(f, toward)
	await EncounterFixture.settle(f)
	return true


## Puts the player and the puppy on the sidewalk below her house, away from her, ready to walk up.
func _start_on_the_sidewalk(f: Dictionary) -> void:
	await EncounterFixture.settle(f)
	assert_true(f["player_mover"].place(Vector2i(17, 9), Vector2i.LEFT), "player placed")
	assert_true(f["puppy"].get_mover().place(Vector2i(18, 9)), "puppy placed")
	f["puppy"].follow.reset()
	f["emma"].get_mover().place(Vector2i(14, 16))


func _open(f: Dictionary) -> bool:
	await _key(&"interact")
	var ui: Node = f["ui"]
	return await EncounterFixture.wait_until(self, func() -> bool: return ui.is_dialogue_open(), 3.0)


## Walks up (if needed), presses E, answers with `picks`. Returns the conversation.
func _talk(f: Dictionary, picks: Array[String], label: String) -> Dictionary:
	if _distance(f) != 1 or f["player_mover"].facing != _cell(f, f["wilson"]) - _cell(f, f["player"]):
		if not await _approach(f):
			return {"lines": [], "menus": []}
	if not await _open(f):
		assert_true(false, label + ": E opened her conversation")
		return {"lines": [], "menus": []}
	var seen: Dictionary = await _converse(f, picks)
	await _assert_clean_end(f, label)
	return seen


func _assert_clean_end(f: Dictionary, label: String) -> void:
	var ui: Node = f["ui"]
	assert_false(ui.is_dialogue_open(), label + ": the dialogue closed")
	assert_false(ui.is_choice_open(), label + ": no menu left open")
	await EncounterFixture.wait_frames(self, 2)
	assert_false(GameState.is_input_locked(), label + ": no input lock left (%s)" % [GameState.get_input_lock_reasons()])
	assert_false(f["wilson"].get_interactable().is_busy(), label + ": her interactable is free")


func _record() -> Dictionary:
	return (GameState.npcs.get(ID, {}) as Dictionary).duplicate(true)


func _emote(f: Dictionary) -> String:
	return f["puppy"].brain.get_emote_kind()


# --- The three choices, three temperaments, two states ----------------------------------------------------------------------

func test_every_choice_for_every_temperament_ends_cleanly() -> void:
	for t: String in ["curious", "cautious", "playful"]:
		var f: Dictionary = await _build(t)
		if not f["ok"] or f["wilson"] == null:
			await _dispose(f)
			return
		await _start_on_the_sidewalk(f)
		# [pick, stress, confidence, outcome, expected emote ("" = the puppy's own), bond, confidence after]
		var cases: Array = [
			[SLOW, 0.0, 50.0, "petted_slowly", COMFORTABLE_EMOTE[t], 51.0, 51.0],
			[SNIFF, 0.0, 50.0, "petted_after_sniff", COMFORTABLE_EMOTE[t], 51.0, 51.0],
			[SLOW, 70.0, 50.0, "puppy_avoided_petting", "uneasy", 50.0, 50.0],
			[SNIFF, 0.0, 10.0, "puppy_avoided_petting", "uneasy", 50.0, 10.0],
			[NO, 0.0, 50.0, "declined_politely", "", 50.0, 50.0],
		]
		for c: Array in cases:
			var label: String = "%s %s (stress %s, confidence %s)" % [t, c[0], c[1], c[2]]
			_reset(c[1], c[2])
			var seen: Dictionary = await _talk(f, [c[0]] as Array[String], label)
			assert_eq(seen["lines"][0], ASK, label + ": she asks first")
			assert_eq(seen["menus"], [[SLOW, SNIFF, NO]], label + ": the three choices")
			var record: Dictionary = _record()
			assert_eq(record["last_outcome"]["id"], c[3], label + ": the recorded outcome")
			assert_eq(record["interactions"], 1, label + ": one interaction")
			assert_eq(record["completed"], [EVENT], label + ": the one stable event id")
			assert_true(record["met"], label + ": met")
			assert_eq(record["concerns"], {}, label + ": never a concern")
			assert_eq(GameState.puppy.get_stat("bond"), c[5], label + ": bond")
			assert_eq(GameState.puppy.get_stat("confidence"), c[6], label + ": confidence")
			if c[4] != "":
				assert_eq(_emote(f), c[4], label + ": the puppy's emote in its style")
			assert_eq(str(f["wilson"].get_routine().get_notice_bubble()), REPEAT_BUBBLE, label + ": her repeat bubble")
			f["wilson"].set_notice_bubble(FIRST_BUBBLE)
		await _dispose(f)


# --- Routine, remembered line, Esc, interruption -----------------------------------------------------------------------------

func test_she_resumes_her_routine_and_remembers_it_in_the_same_visit() -> void:
	var f: Dictionary = await _build("cautious")
	if not f["ok"] or f["wilson"] == null:
		await _dispose(f)
		return
	_reset(0.0, 50.0)
	await _start_on_the_sidewalk(f)
	var wilson: Node = f["wilson"]
	wilson.auto_tick = true
	var start_cell: Vector2i = _cell(f, wilson)
	assert_eq(start_cell, PLANTS, "she begins at her porch plants")
	# Esc first: nothing recorded, no failure.
	var first: Dictionary = await _talk(f, [] as Array[String], "esc")
	assert_eq(first["lines"][0], ASK)
	assert_eq(_record().get("interactions", 0), 0, "Esc recorded nothing")
	assert_eq(GameState.puppy.get_stat("bond"), 50.0, "and changed no stat")
	# The retry asks again and she accepts the sniff.
	var second: Dictionary = await _talk(f, [SNIFF] as Array[String], "retry")
	assert_eq(second["lines"][0], ASK_AGAIN, "asks again after Esc")
	assert_eq(_record()["interactions"], 1)
	assert_eq(GameState.puppy.get_stat("bond"), 51.0)
	assert_eq(GameState.puppy.get_stat("confidence"), 51.0)
	# Her routine resumes: she leaves the porch plants for the sidewalk (her dwell is 6 s).
	var left_plants: bool = await EncounterFixture.wait_until(self, func() -> bool: return _cell(f, wilson) != PLANTS, 12.0)
	assert_true(left_plants, "she resumed her routine and walked on")
	assert_true(wilson.get_routine().get_state() != wilson.get_routine().State.INTERACTING, "no longer interacting")
	# A second approach in the same visit: the one remembered line, nothing recorded.
	wilson.auto_tick = false
	await EncounterFixture.wait_until(self, func() -> bool: return not wilson.get_mover().is_moving(), 2.0)
	var before: Dictionary = _record()
	var stats: Dictionary = GameState.puppy.to_dict()
	var again: Dictionary = await _talk(f, [] as Array[String], "second talk")
	assert_eq(again["lines"], [REPEAT_ENJOYED], "the remembered line, no question")
	assert_eq(again["menus"], [], "she does not ask again")
	assert_eq(_record(), before, "the record is unchanged")
	assert_eq(_without_energy(GameState.puppy.to_dict()), _without_energy(stats), "no stat moved (the walk costs Energy only)")
	await _dispose(f)


func _without_energy(puppy: Dictionary) -> Dictionary:
	var out: Dictionary = puppy.duplicate(true)
	(out["stats"] as Dictionary).erase("energy")
	return out


func test_an_interruption_mid_talk_is_retried_without_a_duplicate() -> void:
	var f: Dictionary = await _build("playful")
	if not f["ok"] or f["wilson"] == null:
		await _dispose(f)
		return
	_reset(0.0, 50.0)
	await _start_on_the_sidewalk(f)
	assert_true(await _approach(f))
	var dd: Node = (f["main"] as Node).get_dialogue_director()
	# Before the answer: the dialogue director leaves the tree with the menu open.
	assert_true(await _open(f), "E opens the question")
	await EncounterFixture.wait_until(self, func() -> bool: return f["ui"].is_choice_open(), 3.0)
	var parent: Node = dd.get_parent()
	parent.remove_child(dd)
	await EncounterFixture.wait_frames(self, 3)
	await _assert_clean_end(f, "interrupted before the answer")
	assert_eq(_record().get("interactions", 0), 0, "nothing recorded")
	parent.add_child(dd)
	dd.ui = f["ui"]
	(f["ui"] as Node).set_dialogue_handler(dd.handle)
	await EncounterFixture.wait_frames(self, 2)
	# After the answer: interrupted while the narration or her reply is on screen.
	assert_true(await _open(f), "E opens the question again")
	await EncounterFixture.wait_until(self, func() -> bool: return f["ui"].is_choice_open(), 3.0)
	await _key(&"confirm")  # the first option: "Sure. Please go slowly."
	await EncounterFixture.wait_frames(self, 2)
	assert_eq(_record()["interactions"], 1, "the answer was recorded once")
	parent.remove_child(dd)
	await EncounterFixture.wait_frames(self, 3)
	await _assert_clean_end(f, "interrupted after the answer")
	parent.add_child(dd)
	dd.ui = f["ui"]
	(f["ui"] as Node).set_dialogue_handler(dd.handle)
	await EncounterFixture.wait_frames(self, 2)
	assert_eq(GameState.puppy.get_stat("bond"), 51.0, "one reward")
	var again: Dictionary = await _talk(f, [] as Array[String], "after the interruption")
	assert_eq(again["lines"], [REPEAT_ENJOYED], "the retry gives the remembered line, no second reward")
	assert_eq(_record()["interactions"], 1)
	assert_eq(GameState.puppy.get_stat("bond"), 51.0)
	await _dispose(f)


# --- Round trip and coexistence ----------------------------------------------------------------------------------------------

func test_the_record_survives_a_house_round_trip_and_she_remembers() -> void:
	var f: Dictionary = await _build("curious")
	if not f["ok"] or f["wilson"] == null:
		await _dispose(f)
		return
	_reset(0.0, 50.0)
	await _start_on_the_sidewalk(f)
	await _talk(f, [NO] as Array[String], "decline")
	var record: Dictionary = _record()
	var puppy_state: Dictionary = GameState.puppy.to_dict()
	assert_eq(record["last_outcome"]["id"], "declined_politely")
	# Leave and come back: a new world, a new Mrs. Wilson, a new Emma with Cooper.
	var router: Node = f["router"]
	assert_true(await EncounterFixture.go_to(self, router, "house", "from_outside"), "went home")
	assert_true(await EncounterFixture.go_to(self, router, "neighborhood", "from_house"), "came back")
	f["world"] = router.get_world()
	f["grid"] = f["world"].call("get_grid")
	EncounterFixture.inject_park_arrival_ui(f["world"], f["ui"])
	for node: Node in _tree().get_nodes_in_group(Interactable.GROUP):
		if f["world"].is_ancestor_of(node):
			node.set("ui", f["ui"])
	_find_wilson(f)
	f["emma"] = (f["main"] as Node).get_npc_director().get_npc("emma")
	assert_true(f["wilson"] != null and f["emma"] != null, "both neighbors spawned anew")
	if f["wilson"] == null or f["emma"] == null:
		await _dispose(f)
		return
	assert_true(f["emma"].get_companion() != null, "Emma has Cooper")
	f["wilson"].auto_tick = false
	f["emma"].auto_tick = false
	await EncounterFixture.wait_frames(self, 4)
	assert_eq(_record(), record, "her memory survived the scene change")
	assert_eq(str(f["wilson"].get_routine().get_notice_bubble()), REPEAT_BUBBLE, "her notice bubble is the repeat one")
	assert_eq(GameState.puppy.to_dict(), puppy_state, "no stat moved by the round trip")
	f["player_mover"].place(Vector2i(17, 9), Vector2i.LEFT)
	f["puppy"].get_mover().place(Vector2i(18, 9))
	f["puppy"].follow.reset()
	f["emma"].get_mover().place(Vector2i(14, 16))
	var third: Dictionary = await _talk(f, [] as Array[String], "after the round trip")
	assert_eq(third["lines"], [REPEAT_DECLINED], "she does not ask again after a decline")
	assert_eq(third["menus"], [])
	assert_eq(_record()["interactions"], 1, "still exactly one completed interaction")
	assert_eq(_record()["completed"], [EVENT])
	await _dispose(f)


func test_the_gate_and_the_door_stay_reachable_and_the_neighbors_coexist() -> void:
	var f: Dictionary = await _build("curious")
	if not f["ok"] or f["wilson"] == null:
		await _dispose(f)
		return
	var grid: WorldGrid = f["grid"]
	assert_true(f["emma"] != null and f["emma"].get_companion() != null, "Emma and Cooper are outside with her")
	assert_eq(_cell_of(grid, f["wilson"]), PLANTS, "she stands at her plants")
	for stand: Vector2i in [PLANTS] + OTHER_STOPS:
		for target: Vector2i in [DOOR, GATE, Vector2i(11, 13)]:
			var path: Array[Vector2i] = GridPath.find_path(grid, FROM_HOUSE, target, [stand] as Array[Vector2i])
			assert_false(path.is_empty() and target != FROM_HOUSE, "%s is reachable from the house door with her on %s" % [target, stand])
	for stop: Vector2i in OTHER_STOPS:
		assert_true(grid.in_bounds(stop) and not grid.is_solid(stop), "her stop %s is on open ground" % [stop])
	# Both neighbors keep walking their routes together for a while without an error or an overlap.
	f["wilson"].auto_tick = true
	f["emma"].auto_tick = true
	await EncounterFixture.wait_frames(self, 60)
	assert_true(_cell_of(grid, f["wilson"]) != _cell_of(grid, f["emma"]), "no overlap")
	assert_eq((f["main"] as Node).get_npc_director().get_errors(), PackedStringArray(), "the director reports no error")
	await _dispose(f)


func _cell_of(grid: WorldGrid, actor: Node) -> Vector2i:
	return grid.get_cell(actor)

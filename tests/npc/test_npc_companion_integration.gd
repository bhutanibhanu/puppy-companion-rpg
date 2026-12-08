## npc-m3 T9, AC-8: the whole slice in the REAL boot path, with real keys (design §7). A real Main (fresh router and
## UI injected, EncounterFixture), its own NpcDirector (and so its NpcMemoryWiring), its own EncounterDirector, the
## real neighborhood, Emma with her routine RUNNING (emma_ticks: true) and Cooper as her permanent companion. The
## player walks to Emma on real steps and talks to her with real key events (`interact`, `move_down`, `confirm`
## through Input.parse_input_event, so the UI facade's `_input` and the player's `_unhandled_input` do the work).
## Covered: a real DECLINED encounter is remembered once (one `emma_cooper` record, no stat change from it) and
## then the repeat meeting plays by keyboard with its follow-up menu; every outcome (recovered and unrecovered
## OVERWHELMED included) gets its own repeat line after a scene re-entry; Cooper stays on the grid as Emma's follower
## right after completion, after leaving and re-entering, and after a forced rollback, and re-entering shows the
## repeat line again; repeat talks change no stat; a to_dict / JSON / from_dict round trip keeps the variant.
## Every await has a frame or time budget. GameState is restored by EncounterFixture.dispose; the dialogue director's
## ui is put back on the autoload before Main is freed so its handler is cleared there.
extends "res://tests/test_case.gd"

const EncounterFixture := preload("res://tests/encounter/encounter_fixture.gd")
const Flow := preload("res://tests/encounter/encounter_flow.gd")
const EncounterRules := preload("res://scripts/encounter/encounter_rules.gd")
const NpcCompanion := preload("res://scripts/npc/npc_companion.gd")
const NpcEncounterMemory := preload("res://scripts/npc/npc_encounter_memory.gd")
const NpcMemory := preload("res://scripts/npc/npc_memory.gd")
const NpcMemoryWiring := preload("res://scripts/npc/npc_memory_wiring.gd")
const Interactable := preload("res://scripts/core/interactable.gd")
const GridPath := preload("res://scripts/npc/grid_path.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

const ID: String = "emma_cooper"
const ROLLBACK_REGISTRY: String = "res://tests/encounter/rollback_scenes.json"
const TALK_BUDGET_MS: int = 10000

const MENU_PROMPT: String = "Anything you wanted to ask?"
const HOW_IS_COOPER: String = "How's Cooper doing?"
const JUST_HI: String = "Just saying hi."
const GOODBYE: String = "Always nice to see you two. Enjoy the walk!"
const OPENING_DECLINED: String = "Hey, it's you two again! Don't worry, I'll keep Cooper over here."
const REPLY_DECLINED: String = "He's doing great, just a bit bouncy, as usual. He's happy as long as he's out walking."
const SETTLED: String = "Hi again. Cooper's calmer now, but I'm still keeping him close."

## [outcome, tags, first line of the repeat meeting]
const CASES: Array = [
	["POSITIVE_GREETING", ["greeted"], "There's our little friend! Cooper, look who's here!"],
	["CALM_OBSERVATION", ["watched_from_distance"], "Hi again! Thanks for letting the dogs take their time earlier."],
	["SUCCESSFUL_INTERVENTION", ["noticed_discomfort"], "Hey, you two! You noticed when it got to be too much, and you said something. Thank you."],
	["DECLINED", ["declined_politely"], OPENING_DECLINED],
	["OVERWHELMED", ["pushed_past_discomfort"], "Oh, hey. I'm so sorry about Cooper earlier. He got way too worked up."],
	["OVERWHELMED", ["pushed_past_discomfort", "recovered"], "There you two are! Thank you for giving Cooper room earlier."],
]


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


# --- Setup and teardown ---------------------------------------------------------------------------------------------

## The real boot path on the fixture's fresh router and UI, with Main's own EncounterDirector kept and Emma's
## routine running. The dialogue director presents on the fixture's UI so a conversation is data-driven (npc.emma).
func _build() -> Dictionary:
	var f: Dictionary = await EncounterFixture.build(self, {"keep_main_director": true, "emma_ticks": true,
			"dogs_tick": true})
	assert_true(f["ok"], "the real boot path built")
	if f["ok"]:
		var dd: Node = (f["main"] as Node).get_dialogue_director()
		assert_true(dd != null and dd.db != null, "the dialogue director has the wiring's DB")
		dd.ui = f["ui"]
		(f["ui"] as Node).set_dialogue_handler(dd.handle)
		assert_true((f["main"] as Node).get_npc_director().get_node_or_null(NpcMemoryWiring.NODE_NAME) != null,
				"Main's NpcDirector has the memory wiring")
	return f


func _dispose(f: Dictionary) -> void:
	var main: Node = f.get("main")
	if main != null and is_instance_valid(main) and main.get_dialogue_director() != null:
		main.get_dialogue_director().ui = UI  # so its exit clears the handler it registered on the autoload
	await EncounterFixture.dispose(f)


# --- Real keys ----------------------------------------------------------------------------------------------------------

## One real key press and release for `action`, through the input pipeline.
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
## `picks` (move_down to its index, then confirm). Returns {lines: every distinct line shown, menus: every option
## list, left: the picks not used}. Stops when the dialogue closes, a menu has no pick left, or the budget ends.
func _converse(f: Dictionary, picks: Array[String]) -> Dictionary:
	var ui: Node = f["ui"]
	var seen: Dictionary = {"lines": [], "menus": [], "left": picks.duplicate()}
	var deadline: int = Time.get_ticks_msec() + TALK_BUDGET_MS
	await EncounterFixture.wait_frames(self, 2)
	while ui.is_dialogue_open() and Time.get_ticks_msec() < deadline:
		var text: String = str(ui.get_current_line().get("text", ""))
		if seen["lines"].is_empty() or seen["lines"][-1] != text:
			seen["lines"].append(text)
		if ui.is_choice_open():
			var options: PackedStringArray = ui.get_choice_options()
			seen["menus"].append(Array(options))
			if seen["left"].is_empty():
				break
			var index: int = options.find(seen["left"][0])
			if index < 0:
				break
			seen["left"].pop_front()
			for i: int in index:
				await _key(&"move_down")
			await _key(&"confirm")
		else:
			await _key(&"interact")
	return seen


# --- Walking ----------------------------------------------------------------------------------------------------------------

func _cell(actor: Node) -> Vector2i:
	return Flow.cell(actor)


func _distance(f: Dictionary) -> int:
	return WorldGrid.manhattan(_cell(f["player"]), _cell(f["emma"]))


## The cell next to Emma that the player reaches in the fewest steps, or NO_CELL.
func _beside(f: Dictionary) -> Vector2i:
	var grid: WorldGrid = f["grid"]
	var from: Vector2i = _cell(f["player"])
	var best: Vector2i = WorldGrid.NO_CELL
	var best_len: int = 1 << 30
	for next: Vector2i in WorldGrid.neighbors4(_cell(f["emma"])):
		if not grid.in_bounds(next) or grid.is_blocked(next):
			continue
		var path: Array[Vector2i] = GridPath.find_path(grid, from, next)
		if path.is_empty() and next != from:
			continue
		if path.size() < best_len:
			best_len = path.size()
			best = next
	return best


## Real steps toward Emma (planned again before each: she and the puppy move) until the player stands next to her.
func _walk_beside(f: Dictionary, budget_steps: int = 220) -> bool:
	var grid: WorldGrid = f["grid"]
	for i: int in budget_steps:
		if _distance(f) == 1:
			return true
		var ui: Node = f["ui"]
		if ui.is_dialogue_open():  # the park-arrival line: closed with E, like a player
			await _key(&"interact")
			continue
		var target: Vector2i = _beside(f)
		var at: Vector2i = _cell(f["player"])
		var path: Array[Vector2i] = GridPath.find_path(grid, at, target) if target != WorldGrid.NO_CELL else []
		if path.is_empty():
			await EncounterFixture.wait_frames(self, 5)
			continue
		await EncounterFixture.step_player(f, path[0] - at)
	return _distance(f) == 1


## Walks up to Emma on real steps and turns toward her with a blocked real step (a blocked move only turns).
func _approach(f: Dictionary) -> bool:
	var ok: bool = await _walk_beside(f)
	assert_true(ok, "the player walked up to Emma on real steps")
	if not ok:
		return false
	var toward: Vector2i = _cell(f["emma"]) - _cell(f["player"])
	if f["player_mover"].facing != toward:
		await EncounterFixture.step_player(f, toward)
	return true


## Presses `interact` (a real key) facing Emma. True when a conversation opened.
func _open(f: Dictionary) -> bool:
	await _key(&"interact")
	var ui: Node = f["ui"]
	return await EncounterFixture.wait_until(self, func() -> bool: return ui.is_dialogue_open(), 3.0)


## A whole repeat meeting: approach, E, answer with `picks`. Asserts the talk itself changed no stat, flag or
## encounter (the walk to her costs the puppy energy, so the snapshot is taken right before E) AND that Emma's memory
## changed only by the one intended acknowledgment (`expect_ack`: the check-in or recovery line acknowledges
## puppy_overwhelmed; every other talk changes nothing at all).
func _talk(f: Dictionary, picks: Array[String], label: String, expect_ack: bool = false) -> Dictionary:
	var empty: Dictionary = {"lines": [""], "menus": [], "left": picks}
	if not await _approach(f):
		return empty
	var before: Dictionary = _without_npcs()
	var memory_before: Dictionary = GameState.npcs.duplicate(true)
	if not await _open(f):
		assert_true(false, label + ": E opened her conversation")
		return empty
	var seen: Dictionary = await _converse(f, picks)
	assert_false(f["ui"].is_dialogue_open(), label + ": the conversation closed")
	assert_eq(_without_npcs(), before, label + ": the talk changed no stat, flag or encounter")
	_assert_only_the_acknowledgment(memory_before, label, expect_ack)
	return seen


## Emma's record may differ from `before` only by `acknowledged` flipping on puppy_overwhelmed (when `expect_ack`):
## no other NPC record, no new interaction, tag, outcome, familiarity, completed id or concern.
func _assert_only_the_acknowledgment(before: Dictionary, label: String, expect_ack: bool) -> void:
	var after: Dictionary = GameState.npcs.duplicate(true)
	assert_eq(after.keys(), before.keys(), label + ": no other NPC record appeared")
	var was: Dictionary = (before.get("emma", {}) as Dictionary).duplicate(true)
	var now: Dictionary = (after.get("emma", {}) as Dictionary).duplicate(true)
	var flipped: Array = []
	var concerns: Dictionary = now.get("concerns", {})
	for id: String in concerns:
		var was_ack: Variant = (was.get("concerns", {}) as Dictionary).get(id, {}).get("acknowledged")
		if concerns[id].get("acknowledged") != was_ack:
			flipped.append(id)
			concerns[id]["acknowledged"] = was_ack  # undo the one allowed difference, then compare the rest
	assert_eq(now, was, label + ": nothing but an acknowledgment changed in her memory")
	assert_eq(flipped, ["puppy_overwhelmed"] if expect_ack else [], label + ": the acknowledgment is exactly the intended one")


## Leaves for the house and comes back, the way the player does: Emma and Cooper are spawned anew.
func _leave_and_return(f: Dictionary) -> bool:
	var router: Node = f["router"]
	if not await EncounterFixture.go_to(self, router, "house", "from_outside"):
		return false
	if not await EncounterFixture.go_to(self, router, "neighborhood", "from_house"):
		return false
	f["world"] = router.get_world()
	f["grid"] = f["world"].call("get_grid")
	EncounterFixture.inject_park_arrival_ui(f["world"], f["ui"])
	for node: Node in _tree().get_nodes_in_group(Interactable.GROUP):
		if f["world"].is_ancestor_of(node):
			node.set("ui", f["ui"])
	f["emma"] = (f["main"] as Node).get_npc_director().get_npc("emma")
	assert_true(f["emma"] != null, "a new Emma after the re-entry")
	f["cooper"] = f["emma"].get_companion() if f["emma"] != null else null
	await EncounterFixture.wait_frames(self, 3)
	return f["emma"] != null


# --- Assertions -------------------------------------------------------------------------------------------------------------

func _assert_cooper_follows(f: Dictionary, label: String) -> void:
	var emma: Node = f["emma"]
	var cooper: Node = emma.get_companion() if is_instance_valid(emma) else null
	assert_true(cooper != null, label + ": Emma has her companion")
	if cooper == null:
		return
	var grid: WorldGrid = f["router"].get_world().call("get_grid")
	assert_true(grid.has_actor(cooper), label + ": Cooper is on the grid")
	assert_false(cooper.is_held(), label + ": Cooper is not held")
	assert_true(cooper.follow.get_leader() == emma.get_mover(), label + ": and bound to Emma")
	assert_eq(NpcCompanion.find(f["router"].get_world(), "Cooper"), cooper, label + ": the one Cooper")


## Cooper keeps his own personality cues (a playful idle "!" is expected) but nothing of the encounter: not held, the
## encounter's dark emote backing removed, and a cue he shows is one of his idle ones.
func _assert_no_encounter_leftovers(f: Dictionary, label: String) -> void:
	var cooper: Node = f["emma"].get_companion()
	if cooper == null:
		return
	assert_false(cooper.is_held(), label + ": Cooper is not held")
	assert_false(cooper.get_node("Emote").has_theme_stylebox_override("normal"), label + ": no encounter emote backing left on Cooper")
	assert_false(f["puppy"].get_node("Emote").has_theme_stylebox_override("normal"), label + ": nor on the puppy")
	var kind: String = cooper.brain.get_emote_kind()
	assert_true(kind in ["", "excited", "curious"], label + ": any cue he shows is his own idle cue, got '%s'" % kind)


func _stats() -> Dictionary:
	return Flow.stats()


func _emma_records() -> int:
	return 1 if GameState.npcs.has("emma") else 0


## GameState without the NPC memory, for "a repeat talk changed no stat, flag or encounter".
func _without_npcs() -> Dictionary:
	var d: Dictionary = GameState.to_dict()
	d.erase("npcs")
	return d


# --- A real declined encounter, then the repeat meeting by keyboard ---------------------------------------------------------------

func test_a_real_declined_encounter_is_remembered_once_and_the_repeat_meeting_is_keyboard_driven() -> void:
	var f: Dictionary = await _build()
	if not f["ok"]:
		await _dispose(f)
		return
	var stats_before: Dictionary = _stats()
	assert_eq(GameState.npcs, {}, "Emma has no memory before the meeting")
	# The real encounter: E on Emma by key, the decline by keys, her closing line.
	assert_true(await _approach(f), "walked up to Emma")
	assert_true(await _open(f), "the encounter's conversation opened")
	var left: Array = (await _converse(f, [Flow.DECLINE] as Array[String]))["left"]
	assert_eq(left, [], "the decline pick was used")
	assert_true(await EncounterFixture.wait_until(self, func() -> bool: return GameState.is_encounter_completed(ID), 5.0),
			"the encounter completed")
	await EncounterFixture.wait_frames(self, 3)
	assert_eq(GameState.get_encounter(ID).get("outcome"), "DECLINED")
	assert_eq(_stats(), stats_before, "a decline changes no stat")
	# One memory record, written through npc-m2's API by the wiring (signal path).
	assert_eq(GameState.npcs.keys(), ["emma"], "one NPC record")
	var record: Dictionary = NpcMemory.new().get_record("emma")
	assert_eq(record["interactions"], 1, "one interaction for the encounter")
	assert_eq(record["completed"], [ID], "the encounter id")
	assert_eq(record["last_outcome"], {"id": "DECLINED", "tone": "calm"})
	assert_eq(record["concerns"], {}, "a decline is never a concern")
	assert_true(record["tags"].has("greeting_declined_politely"), "the boundary tag")
	assert_eq(GameState.encounters.keys(), [ID], "one encounter record, not touched by the memory")
	_assert_cooper_follows(f, "right after completion")
	_assert_no_encounter_leftovers(f, "right after completion")
	# The repeat meeting: real steps, real keys, Emma's routine running.
	assert_true(f["emma"].get_routine() != null and f["emma"].auto_tick, "Emma's routine is active")
	var first: Dictionary = await _talk(f, [JUST_HI] as Array[String], "repeat 1")
	assert_eq(first["lines"][0], OPENING_DECLINED, "the DECLINED repeat line")
	assert_eq(first["menus"], [[HOW_IS_COOPER, JUST_HI]], "the follow-up menu, answered with the choice keys")
	assert_has(first["lines"], GOODBYE, "Just saying hi ends in the goodbye")
	var second: Dictionary = await _talk(f, [HOW_IS_COOPER] as Array[String], "repeat 2")
	assert_has(second["lines"], REPLY_DECLINED, "How's Cooper doing? gets the declined-path reply")
	assert_eq(NpcMemory.new().get_record("emma")["interactions"], 1, "repeat talks add no interaction")
	assert_eq(GameState.npcs.keys(), ["emma"], "still one record")
	# Cooper after leaving and re-entering, and the repeat line again.
	assert_true(await _leave_and_return(f), "left and came back")
	assert_eq(GameState.npcs.keys(), ["emma"], "re-entry added no record")
	assert_eq(NpcMemory.new().get_record("emma")["interactions"], 1, "and recorded nothing twice")
	_assert_cooper_follows(f, "after re-entry")
	var again: Dictionary = await _talk(f, [JUST_HI] as Array[String], "after re-entry")
	assert_eq(again["lines"][0], OPENING_DECLINED, "the repeat line again")
	# A forced rollback leaves him on the grid.
	var router: Node = f["router"]
	assert_true(router.load_registry(ROLLBACK_REGISTRY), "the rollback registry loads")
	await EncounterFixture.go_to(self, router, "occupied_room", "start", 6.0)
	assert_true(router.load_registry(), "the shipped registry is back")
	await EncounterFixture.wait_frames(self, 12)
	f["emma"] = (f["main"] as Node).get_npc_director().get_npc("emma")
	assert_true(f["emma"] != null, "Emma is still there after the rollback")
	_assert_cooper_follows(f, "after a forced rollback")
	assert_true(await _leave_and_return(f), "and a normal re-entry works")
	var last: Dictionary = await _talk(f, [JUST_HI] as Array[String], "after rollback")
	assert_eq(last["lines"][0], OPENING_DECLINED, "the repeat line after the rollback and re-entry")
	await _dispose(f)


# --- Every outcome's repeat line, by keyboard ------------------------------------------------------------------------------------

func test_every_outcome_gets_its_repeat_line_by_keyboard_after_a_scene_re_entry() -> void:
	for c: Array in CASES:
		var outcome: String = c[0]
		var tags: Array = c[1]
		var label: String = "%s %s" % [outcome, tags]
		var f: Dictionary = await _build()
		if not f["ok"]:
			await _dispose(f)
			continue
		# The encounter is completed (what EncounterRules.complete stores, no stat deltas); the scene entry's sync
		# of the real wiring writes Emma's memory.
		assert_true(EncounterRules.complete(GameState, ID, outcome, NpcEncounterMemory.tags_flag(ID), tags, {}),
				label + ": completed")
		assert_true(await _leave_and_return(f), label + ": re-entered")
		var record: Dictionary = NpcMemory.new().get_record("emma")
		assert_eq(record["interactions"], 1, label + ": one record from the scene-entry sync")
		assert_eq(record["last_outcome"]["id"], outcome, label)
		_assert_cooper_follows(f, label)
		var talk: Dictionary = await _talk(f, [JUST_HI] as Array[String], label, outcome == "OVERWHELMED")
		assert_eq(talk["lines"][0], c[2], label + ": the repeat line")
		assert_eq(talk["menus"].size(), 1, label + ": the follow-up menu")
		if outcome == "OVERWHELMED":
			# The check-in or the recovery is due once; the next talk is the settled line.
			var settled: Dictionary = await _talk(f, [JUST_HI] as Array[String], label + " (second)")
			assert_eq(settled["lines"][0], SETTLED, label + ": once, then the settled line")
		assert_eq(NpcMemory.new().get_record("emma")["interactions"], 1, label + ": still one interaction")
		await _dispose(f)


# --- Serialization ---------------------------------------------------------------------------------------------------------------

func test_a_save_round_trip_keeps_the_variant_and_does_not_record_again() -> void:
	var f: Dictionary = await _build()
	if not f["ok"]:
		await _dispose(f)
		return
	assert_true(EncounterRules.complete(GameState, ID, "OVERWHELMED", NpcEncounterMemory.tags_flag(ID),
			["pushed_past_discomfort", "recovered"], {}), "completed")
	assert_true(await _leave_and_return(f), "re-entered: the sync wrote the memory")
	var before: Dictionary = NpcMemory.new().select_variant("emma")
	assert_eq(before["variant"], "concern_resolved", "the recovery line is due")
	var through_json: Variant = JSON.parse_string(JSON.stringify(GameState.to_dict()))
	assert_true(through_json is Dictionary, "the save survives JSON")
	GameState.from_dict(through_json)
	assert_eq(NpcMemory.new().select_variant("emma"), before, "the same variant after the round trip")
	assert_true(await _leave_and_return(f), "re-entered after the restore")
	assert_eq(NpcMemory.new().get_record("emma")["interactions"], 1, "the restored state is not recorded again")
	assert_eq(NpcMemory.new().select_variant("emma"), before, "and the variant is still due")
	await _dispose(f)

## day-flow T18: the WHOLE CYCLE on the real `Main` (design §10 and §11): game 1 with puppy A to the end card by the real route
## (real keys and real held-key movement), "Back to the menu" on the card with real keys, the title, then New Game through the real
## creation screens with a DIFFERENT puppy B (name, breed, fur and an injected, different temperament), played to its first prompt
## and to its own end card. Run for two different B puppies and for a game 1 ended with an encounter (decline) and without one.
## Asserted after the return and again once game 2 started (each line fails if its claim were false):
##   - the title is up; no world, scene id, player placement or puppy in the tree; the old puppy node, world, Emma and Cooper are
##     freed; the router holds a NEW puppy as its one persistent actor;
##   - GameState has no `day1.*`, `walk.*`, `puppy.discovered.*`, `opening.*`, `encounter.*` flag and no `leash.attached`, no
##     encounter record, no NPC memory, phase FIRST_EXIT (and game 1 really HAD all of them: the precondition is asserted);
##   - the locks equal what the title flow itself holds (captured at the first title), no `pause` lock, the pause menu is
##     disabled at the title and opens and closes with the real Esc in game 2;
##   - the new puppy is B in name, breed, fur colour and temperament (GameState and the node), and none of A's hold (and hold
##     owner), brain state, kneel cooldown, recognition memory or homecoming pose came along (A really had each: asserted first);
##   - game 2 has exactly one Emma and one Cooper, a NEW encounter controller that is not completed, a player on the spawn with the
##     registry facing and no held key;
##   - the connection count of every `Events` signal and of Main's own signals equals the first title's after the cycle (and the
##     in-house count after the opening equals game 1's), a fake audio-like listener sees `returning_to_title` and
##     `returned_to_title` once each, non-default Music and SFX bus volumes are unchanged, the AudioDirector is on the home music
##     and disarmed at the title and armed again by game 2's `game_started`;
##   - nothing of game 1 happens late: a gate hint coroutine suspended through the return, the DayFlow token, a quiet window of
##     frames; no push_error, no SCRIPT ERROR and no warning about a lock that is not held;
##   - game 2's card is built from game 2's facts only (title with B's name, no claim of game 1's encounter) and its prompt works.
## Test-setup shortcuts, each named where used: Emma's routine is parked (DayEnv.prepare_neighborhood); the kneel is called as
## the method (`puppy.kneel()`, the key's own gates apply) to give A a cooldown; the gate hint is started through HomeGates'
## private `_block` with a fake UI whose `play_dialogue` waits on a signal (a real hint cannot be left suspended through the
## opening); private fields (`_hold_owner`, `_recog`, `_home_pose`, `_serial`, `_back_cell`, `_step_voices`, `_cue_voices`) are
## read with `get()` ONLY to assert; a DayFlow token is checked with its `_is_current`. Nothing here writes a flag, a lock or a record.
extends "res://tests/test_case.gd"

const DayEnv := preload("res://tests/day/day_env.gd")
const Env := preload("res://tests/opening/opening_env.gd")
const Flow := preload("res://tests/encounter/encounter_flow.gd")
const Main := preload("res://scripts/core/main.gd")
const DogController := preload("res://scripts/puppy/dog_controller.gd")
const ContentDB := preload("res://scripts/core/content_db.gd")
const PuppyState := preload("res://scripts/core/puppy_state.gd")
const NpcMemory := preload("res://scripts/npc/npc_memory.gd")
const HomeGates := preload("res://scripts/menus/home_gates.gd")
const EndCard := preload("res://scripts/day/end_card.gd")

const NO_LOCKS: PackedStringArray = []
const GAMEPLAY: PackedStringArray = ["interact", "good", "encounter_done", "door", "step_wood", "step_grass"]
const STALE_PREFIXES: Array[String] = ["day1.", "walk.", "puppy.discovered.", "opening.", "encounter."]
const BUSES: Array[String] = ["Music", "SFX"]
const ODD_DB: Array[float] = [-9.5, -4.5]

## Puppy A (game 1) and the B puppies (game 2): every one differs from the others in name, breed and fur.
## Breeds: 0 retriever, 1 corgi, 2 beagle; each has two furs. Temperaments by pick: 0 curious, 1 cautious, 2 playful.
const A_ENCOUNTER: Dictionary = {"player_name": "Mara", "preset": 0, "name": "Maple", "breed": 1, "fur": 1, "pick": 2}
const A_PLAIN: Dictionary = {"player_name": "Ola", "preset": 0, "name": "Pepper", "breed": 2, "fur": 0, "pick": 1}
const B_ONE: Dictionary = {"player_name": "Ravi", "preset": 1, "name": "Rex", "breed": 0, "fur": 1, "pick": 0}
const B_TWO: Dictionary = {"player_name": "Kim", "preset": 1, "name": "Tilly", "breed": 1, "fur": 0, "pick": 2}
const B_THREE: Dictionary = {"player_name": "Noor", "preset": 2, "name": "Juno", "breed": 2, "fur": 1, "pick": 1}


## A UI stand-in for HomeGates whose hint never returns until the test says so (see the header).
class FakeHintUi extends Node:
	signal release
	var started: int = 0

	func play_dialogue(_id: String, _speaker: String, _fallback: PackedStringArray, _again: String, _source: Variant) -> void:
		started += 1
		await release


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


# --- The runs ---------------------------------------------------------------------------------------------------------------

func test_cycle_encounter_then_a_different_puppy_one() -> void:
	await _cycle("cycle 1 (encounter, B one)", A_ENCOUNTER, true, B_ONE, true)


func test_cycle_no_encounter_then_a_different_puppy_two() -> void:
	await _cycle("cycle 2 (no encounter, B two)", A_PLAIN, false, B_TWO, false)


func test_cycle_encounter_then_a_different_puppy_three() -> void:
	await _cycle("cycle 3 (encounter, B three)", A_ENCOUNTER, true, B_THREE, false)


# --- Helpers ----------------------------------------------------------------------------------------------------------------

func _events_counts() -> Dictionary:
	var out: Dictionary = {}
	for sig: Dictionary in Events.get_signal_list():
		out[sig["name"]] = Signal(Events, sig["name"]).get_connections().size()
	return out


func _main_counts(main: Main) -> Dictionary:
	var out: Dictionary = {}
	for sig: Dictionary in main.get_signal_list():
		out[sig["name"]] = Signal(main, sig["name"]).get_connections().size()
	return out


func _bus_state() -> Dictionary:
	var out: Dictionary = {}
	for i: int in AudioServer.bus_count:
		out[AudioServer.get_bus_name(i)] = [AudioServer.get_bus_volume_db(i), AudioServer.is_bus_mute(i)]
	return out


func _gameplay_ids(director: Node) -> Array[String]:
	var out: Array[String] = []
	for entry: Dictionary in director.get_play_log():
		if GAMEPLAY.has(str(entry["id"])):
			out.append(str(entry["id"]))
	return out


func _stale_flags() -> Array[String]:
	var out: Array[String] = []
	for key: Variant in GameState.flags.keys():
		var flag: String = str(key)
		var stale: bool = flag == "leash.attached"
		for prefix: String in STALE_PREFIXES:
			stale = stale or flag.begins_with(prefix)
		if stale:
			out.append(flag)
	return out


func _npc_dogs(world: Node) -> Array[DogController]:
	var out: Array[DogController] = []
	for node: Node in world.find_children("*", "", true, false):
		if node is DogController and (node as DogController).npc_mode:
			out.append(node)
	return out


func _emmas(world: Node) -> Array[Node]:
	var out: Array[Node] = []
	for node: Node in world.find_children("*", "", true, false):
		if node.has_method("get_npc_id") and str(node.call("get_npc_id")) == "emma":
			out.append(node)
	return out


func _expected(db: ContentDB, spec: Dictionary) -> Dictionary:
	var breed: Dictionary = db.list_breeds()[int(spec["breed"])]
	var fur: Dictionary = breed["furs"][int(spec["fur"])]
	var temperament: Dictionary = db.list_temperaments()[int(spec["pick"])]
	return {"breed": str(breed["id"]), "fur": str(fur["id"]), "temperament": str(temperament["id"]),
			"flavor": temperament["flavor"], "color": DogController.fur_color(db, str(breed["id"]), str(fur["id"]))}


## The puppy is `spec` in GameState and on the node: name, breed, fur colour, temperament (the brain's flavor numbers).
func _assert_puppy_is(d: DayEnv, db: ContentDB, spec: Dictionary, label: String) -> void:
	var want: Dictionary = _expected(db, spec)
	assert_eq(GameState.puppy.name, str(spec["name"]), label + ": GameState name")
	assert_eq(GameState.puppy.breed_id, want["breed"], label + ": GameState breed")
	assert_eq(GameState.puppy.fur_id, want["fur"], label + ": GameState fur")
	assert_eq(GameState.puppy.temperament_id, want["temperament"], label + ": GameState temperament (the injected pick)")
	assert_eq(GameState.player.name, str(spec["player_name"]), label + ": the player's name")
	var puppy: DogController = d.puppy()
	assert_eq(puppy.dog_name, str(spec["name"]), label + ": the node's name")
	assert_eq(puppy.get_body().color, want["color"], label + ": the node's fur colour")
	var flavor: Dictionary = want["flavor"]
	assert_eq(puppy.brain.get_idle_action(), str(flavor["idle_action"]), label + ": the brain's idle action is the temperament's")
	assert_eq(puppy.brain.get_reaction_emote(), str(flavor["reaction_emote"]), label + ": the brain's reaction is the temperament's")
	assert_eq(puppy.brain.get_interval(), float(flavor["idle_look_around_interval_s"]), label + ": the brain's interval is the temperament's")


## The new puppy carries nothing of a finished game (read through public getters; `_hold_owner`, `_recog` and `_home_pose` through
## get(), to assert only).
func _assert_puppy_fresh(d: DayEnv, label: String, opening_hold: bool = false) -> void:
	var puppy: DogController = d.puppy()
	assert_eq(puppy.is_held(), opening_hold, label + ": held only by the opening's own hold (%s)" % opening_hold)
	assert_eq(str(puppy.get("_hold_owner")), "external" if opening_hold else "", label + ": no hold owner but the opening's")
	# home-actions T7: the held puppy of a new opening waits sitting (the opening's own unleased waiting pose); no hold means standing. Either way no homecoming pose.
	assert_eq(puppy.get_pose(), "sit" if opening_hold else DogController.POSE_STAND, label + ": the opening's waiting pose or the standing pose, no homecoming pose")
	assert_eq(str(puppy.get("_home_pose")), "", label + ": no homecoming plan")
	assert_eq(puppy.get_rest_toward(), Vector2i.ZERO, label + ": no resting direction")
	assert_eq(puppy.get_kneel_cooldown(), 0.0, label + ": no kneel cooldown")
	assert_true((puppy.get("_recog") as Dictionary).is_empty(), label + ": no recognition memory")
	assert_eq(puppy.brain.is_held(), opening_hold, label + ": the brain is held only by the opening")


## GameState holds nothing of a game (the list of stale flags is what a failure prints).
func _assert_clean_state(label: String) -> void:
	assert_eq(_stale_flags(), [] as Array[String], label + ": no day1.*, walk.*, puppy.discovered.*, opening.*, encounter.* flag and no leash.attached")
	assert_eq(GameState.encounters, {}, label + ": no encounter record")
	assert_eq(GameState.npcs, {}, label + ": no NPC memory")
	assert_eq(GameState.world_phase, "FIRST_EXIT", label + ": the phase is FIRST_EXIT")
	assert_false(GameState.get_input_lock_reasons().has("pause"), label + ": no pause lock")


# --- The cycle ---------------------------------------------------------------------------------------------------------------

func _cycle(label: String, a: Dictionary, a_encounter: bool, b: Dictionary, b_not_yet: bool) -> void:
	var db: ContentDB = ContentDB.load_default()
	var d := DayEnv.new()
	d.card_returns_to_title = true
	var settings: String = "user://t18_settings_%d.cfg" % Time.get_ticks_usec()
	var base: Dictionary = {}
	var heard: Dictionary = {"returning": 0, "returned": 0}
	var bus_originals: Dictionary = {}

	# --- The first title: baselines, a fake audio-like listener, odd bus volumes.
	var booted: bool = await d.boot_title(settings, func() -> void:
		var main: Main = d.main()
		main.returning_to_title.connect(func() -> void: heard["returning"] += 1)
		main.returned_to_title.connect(func() -> void: heard["returned"] += 1)
		base["events"] = _events_counts()
		base["main"] = _main_counts(main)
		base["locks"] = GameState.get_input_lock_reasons()
		for i: int in BUSES.size():
			var bus: int = AudioServer.get_bus_index(BUSES[i])
			bus_originals[BUSES[i]] = [bus, AudioServer.get_bus_volume_db(bus)] if bus >= 0 else [-1, 0.0]
			if bus >= 0:
				AudioServer.set_bus_volume_db(bus, ODD_DB[i])
		base["buses"] = _bus_state())
	assert_true(booted, label + ": booted to the title")
	if not booted:
		await _cleanup(d, bus_originals, settings)
		return
	var main: Main = d.main()
	var router: Node = d.env.router
	var director: Node = main.get_audio_director()
	for bus_name: String in BUSES:
		assert_true(int(bus_originals[bus_name][0]) >= 0, label + ": the %s bus exists" % bus_name)
	assert_true(director != null, label + ": Main installed the audio director")
	assert_false(main.get_opening().get_pause_menu().enabled, label + ": the pause menu is disabled at the first title")

	# --- Game 1 with puppy A.
	var spawn: Dictionary = {}
	var at_intro: Callable = func() -> void:
		var world: Node = router.get_world()
		spawn["cell"] = world.call("get_marker_cells", "spawn:start")[0] if world != null else Vector2i(-1, -1)
		spawn["player_cell"] = d.env.player_cell()
		spawn["facing"] = d.env.facing()
		spawn["want_facing"] = router.get_spawn_facing("house", "start")
		spawn["held"] = _held_direction(d.env.player)
	assert_true(await d.create_game(a, at_intro), label + ": game 1 was created through the real screens")
	assert_eq(d.picks, [3] as Array[int], label + ": the picker was offered three temperaments")
	_assert_puppy_is(d, db, a, label + " A")
	assert_eq(spawn["player_cell"], spawn["cell"], label + " game 1: the player starts on the spawn")
	assert_eq(spawn["facing"], spawn["want_facing"], label + " game 1: with the registry facing")
	var started_locks_1: PackedStringArray = GameState.get_input_lock_reasons()
	var start_counts_1: Dictionary = {"events": _events_counts(), "main": _main_counts(main)}
	assert_true(main.get_opening().is_holding_puppy(), label + " game 1 started: the opening holds puppy A (its own hold)")
	_assert_puppy_fresh(d, label + " game 1 started", true)
	assert_true(await d.play_opening(), label + " game 1: the opening was played with real keys")
	var house_counts_1: Dictionary = {"events": _events_counts(), "main": _main_counts(main)}
	assert_true(await d.leave_house(), label + " game 1: out of the door")
	d.prepare_neighborhood()
	var world_1: Node = router.get_world()
	var controller_1: Object = d.controller()
	assert_true(controller_1 != null, label + " game 1: the neighborhood has an encounter controller")
	var controller_1_id: int = controller_1.get_instance_id() if controller_1 != null else 0
	var phase_1: String = controller_1.get_phase_name() if controller_1 != null else ""
	var emma_1: Node = d.emma()
	var cooper_1: Node = d.emma().get_companion() if d.emma() != null else null
	var npc_count_1: int = main.get_npc_director().get_npcs().size()
	assert_eq(_emmas(world_1).size(), 1, label + " game 1: one Emma")
	assert_eq(_npc_dogs(world_1).size(), 1, label + " game 1: one Cooper")
	assert_true(cooper_1 is DogController, label + " game 1: Emma has her companion Cooper")
	var cooper_name: String = (cooper_1 as DogController).dog_name if cooper_1 is DogController else ""
	var neighborhood_ref: WeakRef = weakref(world_1)
	var emma_ref: WeakRef = weakref(emma_1)
	var cooper_ref: WeakRef = weakref(cooper_1) if cooper_1 != null else null
	var puppy_a: DogController = d.puppy()
	puppy_a.ui = d.env.ui  # the kneel's toast goes to this test's UI, not to the autoload
	if a_encounter:
		assert_true(await d.walk_to_emma(), label + " game 1: at Emma, facing her")
		var c: Node = d.controller()
		var left: Array[String] = await d.talk_to_emma([Flow.DECLINE] as Array[String], func() -> bool: return c.is_torn_down())
		assert_eq(left, [] as Array[String], label + " game 1: the decline was picked with the number key")
		assert_true(GameState.is_encounter_completed(Flow.ID), label + " game 1: the encounter is recorded")
		await d.env.wait_until(func() -> bool: return GameState.get_input_lock_reasons().is_empty())
		# Test setup: the puppy is told Emma and Cooper are "met" through the published NpcMemory API (a decline raises no
		# familiarity by itself), so that standing beside them gives it a recognition memory, which the return must not carry over.
		var memory := NpcMemory.new()
		memory.raise_familiarity("emma", "emma", NpcMemory.FAMILIARITY_MET)
		memory.raise_familiarity("emma", "cooper", NpcMemory.FAMILIARITY_MET)
		assert_eq(memory.get_familiarity("emma", "emma"), NpcMemory.FAMILIARITY_MET, label + " game 1: the puppy knows Emma")
		await _wait_ms(func() -> bool: return not (puppy_a.get("_recog") as Dictionary).is_empty(), 4000)
	# A kneel cooldown (the key's gates apply; retried while the puppy settles).
	var kneeled: bool = false
	for attempt: int in 120:
		if puppy_a.kneel():
			kneeled = true
			break
		await d.env.frames(1)
	assert_true(kneeled, label + " game 1: the puppy was reassured (a kneel cooldown now runs)")
	var prompt_locks_1: Array = [NO_LOCKS]
	var out_1: Dictionary = await d.complete_walk(self, label + " game 1", func() -> void:
		prompt_locks_1[0] = GameState.get_input_lock_reasons())
	assert_true(out_1["ok"], label + " game 1: the walk ended on the end card")
	if not out_1["ok"]:
		await _cleanup(d, bus_originals, settings)
		return

	# --- What game 1 holds at the card: the preconditions the "none carried over" claims need.
	var a_lines: Array = out_1["lines"]
	var a_title: String = str(out_1["title"])
	assert_eq(a_title, "%s's first walk" % str(a["name"]), label + " game 1: the card title names puppy A")
	if a_encounter:
		assert_true(str(a_lines[0]).contains("some space from Cooper"), label + " game 1: the card claims the declined encounter: " + str(a_lines[0]))
	else:
		assert_true(str(a_lines[0]).contains("fed it") and str(a_lines[0]).contains("clipped the leash on it"), label + " game 1: the card claims the home actions that really completed: " + str(a_lines[0]))
	assert_true(_stale_flags().size() >= 5, label + " game 1: the game holds day1, walk and opening flags: " + str(_stale_flags()))
	assert_has(_stale_flags(), "day1.walk_finished", label + " game 1: the walk is finished")
	assert_eq(GameState.encounters.is_empty(), not a_encounter, label + " game 1: an encounter record exists exactly when it was played")
	assert_eq(GameState.npcs.is_empty(), not a_encounter, label + " game 1: NPC memory exists exactly when the encounter was played (npc-m3 writes it once)")
	assert_true(puppy_a.is_held() and str(puppy_a.get("_hold_owner")) == "homecoming", label + " game 1: the puppy is held by the homecoming")
	assert_true(puppy_a.get_pose() != DogController.POSE_STAND and str(puppy_a.get("_home_pose")) == puppy_a.get_pose(), label + " game 1: a homecoming pose: " + puppy_a.get_pose())
	assert_true(puppy_a.get_kneel_cooldown() > 0.0, label + " game 1: a kneel cooldown is running")
	var recog_1: Dictionary = (puppy_a.get("_recog") as Dictionary).duplicate(true)
	if a_encounter:
		assert_false(recog_1.is_empty(), label + " game 1: the puppy has a recognition memory (%s)" % [recog_1])
	var puppy_a_id: int = puppy_a.get_instance_id()
	var a_state: int = puppy_a.get_state()
	var refs: Dictionary = {
		"puppy": weakref(puppy_a), "world": weakref(router.get_world()), "neighborhood": neighborhood_ref, "emma": emma_ref,
		"cooper": cooper_ref,
	}
	assert_eq(router.get_current_scene_id(), "house", label + " game 1: the card is up in the house (the neighborhood world is already gone)")
	assert_true(d.env.player.is_inside_tree() and d.env.player.get_mover().get_grid() != null, label + " game 1: the player is placed in the world")
	assert_eq(d.read_log().count("\n"), 1, label + " game 1: one playtime line in the temp log")

	# A gate hint suspended through the return, and the DayFlow token (see the header).
	var gates: HomeGates = main.get_opening().get_gates()
	var fake := FakeHintUi.new()
	gates.ui = fake
	var hints: Array = [0]
	gates.hint_started.connect(func(_id: String) -> void: hints[0] += 1)
	assert_true(gates.is_armed(), label + " game 1: the gate is armed (the next block plays a hint)")
	var door_cells: Array = router.get_world().call("get_marker_cells", HomeGates.DOOR_MARKER)
	assert_false(door_cells.is_empty(), label + " game 1: the house has a front door")
	var missing: Array[String] = ["leash"]
	gates.call("_block", door_cells[0], missing)
	assert_true(gates.is_active() and hints[0] == 1 and fake.started == 1, label + " game 1: a gate hint is under way (suspended in its dialogue)")
	assert_has(GameState.get_input_lock_reasons(), HomeGates.LOCK_GATE, label + " game 1: the gate holds its lock")
	var gates_serial: int = int(gates.get("_serial"))
	var day: Node = d.day()
	var day_serial: int = day.get_session_serial()

	# --- "Back to the menu" with real keys.
	assert_true(d.card_open() and d.card().get_beat() == 1, label + " game 1: beat 1 of the card is up")
	# reflection-m2: the card is paged now. Real Enter presses walk the pages (the first press of a page completes its reveal,
	# the next advances; tick() stands in for the time between key presses), then the Thanks entries wait out their guard.
	var presses: int = 0
	while d.card().get_beat() == 1 and presses < 20:
		presses += 1
		d.card().tick(0.5)
		await d.env.press_real(KEY_ENTER)  # Continue
	assert_true(presses >= 2, label + " game 1: more than one page was walked (%d presses)" % presses)
	d.card().tick(0.5)
	assert_eq(d.card().get_beat(), 2, label + " game 1: beat 2")
	assert_eq(d.card().get_list().get_current_id(), "back", label + " game 1: the cursor is on Back to the menu")
	await d.env.press_real(KEY_ENTER)  # Back to the menu
	assert_true(await d.env.wait_until(func() -> bool: return heard["returned"] == 1), label + ": returned_to_title arrived")
	await d.env.frames(3)

	# --- The title after the return.
	_assert_returned(d, db, label, base, refs, puppy_a_id, a, cooper_1 != null)
	assert_eq(heard, {"returning": 1, "returned": 1}, label + ": the fake audio listener saw each signal exactly once")
	assert_eq(d.quit_calls, 0, label + ": nothing quit")
	var after_return: Dictionary = GameState.to_dict()
	# Game 1's late callbacks: the suspended gate hint resumes, the DayFlow token is stale, a quiet window passes.
	fake.release.emit()
	await d.env.frames(20)
	assert_false(gates.is_active(), label + ": the stale gate hint did nothing: the gate is not active")
	assert_true(gates.is_armed(), label + ": and it is armed again")
	assert_eq(gates.get("_back_cell"), HomeGates.NO_CELL, label + ": the resumed hint did not start a step back")
	assert_true(int(gates.get("_serial")) != gates_serial, label + ": the gate's serial moved on")
	assert_eq(hints[0], 1, label + ": no second hint")
	assert_true(day.get_session_serial() != day_serial, label + ": DayFlow's session serial changed")
	assert_false(day.call("_is_current", day_serial), label + ": game 1's DayFlow token is stale")
	assert_eq(GameState.to_dict(), after_return, label + ": nothing late changed GameState")
	assert_eq(GameState.get_input_lock_reasons(), base["locks"], label + ": nothing late touched a lock")
	assert_false(d.day().is_finish_running(), label + ": no sequence runs")
	assert_eq(d.read_log().count("\n"), 1, label + ": no late playtime line")
	assert_true(heard["returning"] == 1 and heard["returned"] == 1, label + ": no late signal")

	# --- Game 2 with puppy B, through the real screens.
	d.reset_cards()
	var spawn_1: Dictionary = spawn.duplicate()
	spawn.clear()
	director.clear_play_log()
	assert_true(await d.create_game(b, at_intro), label + ": game 2 was created through the real screens")
	assert_eq(d.picks, [3, 3] as Array[int], label + ": the picker was offered three temperaments again")
	_assert_puppy_is(d, db, b, label + " B")
	assert_true(str(b["name"]) != str(a["name"]) and GameState.puppy.name != str(a["name"]), label + ": B's name is not A's")
	assert_true(_expected(db, b)["breed"] != _expected(db, a)["breed"] and _expected(db, b)["fur"] != _expected(db, a)["fur"], label + ": B's breed and fur are not A's")
	assert_true(_expected(db, b)["temperament"] != _expected(db, a)["temperament"], label + ": B's temperament is not A's")
	assert_true(d.puppy().get_instance_id() != puppy_a_id, label + ": B is not A's node")
	assert_eq(spawn["player_cell"], spawn["cell"], label + " game 2: the player starts on the spawn")
	assert_eq(spawn["facing"], spawn["want_facing"], label + " game 2: with the registry facing")
	assert_eq(spawn["facing"], spawn_1["facing"], label + " game 2: the same facing as game 1")
	assert_eq(spawn["held"], Vector2i.ZERO, label + " game 2: no held key")
	assert_eq(spawn["held"], spawn_1["held"], label + " game 2: as in game 1")
	_assert_clean_state(label + " game 2 started")
	assert_true(main.get_opening().is_holding_puppy(), label + " game 2 started: the opening holds puppy B (its own hold, as for A)")
	_assert_puppy_fresh(d, label + " game 2 started", true)
	assert_eq(GameState.get_input_lock_reasons(), started_locks_1, label + " game 2 started: the locks are what game 1's start held")
	assert_true(director.is_armed(), label + " game 2 started: game_started armed the gameplay sounds again")
	assert_eq(_events_counts(), start_counts_1["events"], label + " game 2 started: every Events signal has the connection count it had when game 1 started")
	assert_eq(_main_counts(main), start_counts_1["main"], label + " game 2 started: so has every Main signal")
	assert_eq(_bus_state(), base["buses"], label + " game 2 started: bus volumes unchanged")
	assert_true(main.get_opening().get_pause_menu().enabled and main.get_opening().get_pause_menu().can_open(), label + " game 2: the pause menu is enabled and can open")
	await d.env.press_real(KEY_ESCAPE)
	assert_true(d.pause_menu().is_open() and _tree().paused, label + " game 2: Esc opened the pause menu and paused the tree")
	assert_has(GameState.get_input_lock_reasons(), "pause", label + " game 2: the pause lock is held while it is open")
	await d.env.press_real(KEY_ESCAPE)
	assert_false(d.pause_menu().is_open() or _tree().paused, label + " game 2: Esc closed it")
	assert_false(GameState.get_input_lock_reasons().has("pause"), label + " game 2: the pause lock is gone")

	assert_true(await d.play_opening(), label + " game 2: the opening was played with real keys")
	assert_eq(_events_counts(), house_counts_1["events"], label + " game 2: in the house after the opening, every Events signal has game 1's count")
	assert_eq(_main_counts(main), house_counts_1["main"], label + " game 2: and every Main signal")
	assert_true(_gameplay_ids(director).has("step_wood"), label + " game 2: a step is heard")
	assert_true(await d.leave_house(), label + " game 2: out of the door")
	d.prepare_neighborhood()
	var world_2: Node = router.get_world()
	assert_true(world_2 != null and refs["neighborhood"].get_ref() == null and refs["world"].get_ref() == null, label + " game 2: a new world, game 1's worlds are gone")
	assert_eq(_emmas(world_2).size(), 1, label + " game 2: exactly one Emma in the world")
	assert_eq(_npc_dogs(world_2).size(), 1, label + " game 2: exactly one Cooper in the world")
	assert_eq(main.get_npc_director().get_npcs().size(), npc_count_1, label + " game 2: the NPC director has game 1's count of NPCs, no duplicates")
	assert_true(d.emma() != null and d.emma().get_companion() != null, label + " game 2: Emma has her companion")
	assert_true(d.emma().get_companion() is DogController and (d.emma().get_companion() as DogController).dog_name == cooper_name, label + " game 2: Cooper")
	assert_true(refs["emma"].get_ref() == null and (refs["cooper"] == null or refs["cooper"].get_ref() == null), label + " game 2: game 1's Emma and Cooper are freed")
	var controller_2: Object = d.controller()
	assert_true(controller_2 != null and controller_2.get_instance_id() != controller_1_id, label + " game 2: a NEW encounter controller")
	assert_false(GameState.is_encounter_completed(Flow.ID), label + " game 2: the encounter is not completed")
	if controller_2 != null:
		assert_false(controller_2.is_torn_down(), label + " game 2: the controller is not torn down")
		assert_false(controller_2.is_active(), label + " game 2: and not running")
		assert_eq(controller_2.get_phase_name(), phase_1, label + " game 2: it starts where game 1's started")
	assert_eq(GameState.encounters, {}, label + " game 2: no encounter record")
	assert_eq(GameState.npcs, {}, label + " game 2: no NPC memory")

	var prompt_locks_2: Array = [NO_LOCKS]
	var out_2: Dictionary = await d.complete_walk(self, label + " game 2", func() -> void:
		prompt_locks_2[0] = GameState.get_input_lock_reasons()
		_assert_puppy_fresh(d, label + " game 2 at the prompt")
		_assert_puppy_is(d, db, b, label + " B at the prompt")
		assert_eq(GameState.get_input_lock_reasons(), prompt_locks_1[0], label + " game 2 at the prompt: the locks are game 1's at its prompt")
		if b_not_yet:
			await d.answer_prompt(1)  # "Not yet", the real key
			await d.env.frames(6)
			assert_false(d.prompt_open(), label + " game 2: Not yet closed the prompt")
			assert_false(GameState.get_flag("day1.walk_finished", false) == true, label + " game 2: Not yet finished nothing")
			assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, label + " game 2: Not yet left the player free")
			assert_true(await d.env.walk_to(d.HOUSE_ABOVE_DOOR), label + " game 2: back to the door")
			assert_true(await d.step_out_again(), label + " game 2: out again")
			assert_true(await d.enter_house(), label + " game 2: in again")
			assert_true(await d.wait_prompt(), label + " game 2: the prompt asks again"))
	assert_true(out_2["ok"], label + " game 2: the walk ended on the end card by Yes")

	# --- Game 2's card is built from game 2's facts only.
	if out_2["ok"]:
		var b_lines: Array = out_2["lines"]
		assert_eq(str(out_2["title"]), "%s's first walk" % str(b["name"]), label + " game 2: the card title names puppy B")
		assert_false(str(out_2["title"]).contains(str(a["name"])), label + " game 2: and not puppy A")
		for line: Variant in b_lines:
			assert_false(str(line).contains(str(a["name"])), label + " game 2: no line names puppy A: " + str(line))
		assert_true(str(b_lines[0]).contains("fed it") and str(b_lines[0]).contains("clipped the leash on it"), label + " game 2: line 1 names the home actions of game 2 (no encounter): " + str(b_lines[0]))
		for index: int in 3:
			assert_false(str(b_lines[index]).contains("dogs") or str(b_lines[index]).contains("Emma"), label + " game 2: line %d claims no dogs: %s" % [index + 1, b_lines[index]])
		assert_true(str(b_lines[3]).contains("say hello to Emma and Cooper"), label + " game 2: line 4 is the no-encounter close: " + str(b_lines[3]))
		if a_encounter:
			for index: int in 3:
				assert_false(a_lines.has(b_lines[index]), label + " game 2: line %d is not one of game 1's encounter lines: %s" % [index + 1, b_lines[index]])
			assert_true(a_lines[0] != b_lines[0], label + " game 2: line 1 differs from game 1's")
		assert_eq(GameState.get_flag("leash.attached", false), false, label + " game 2: the leash is off")
		assert_eq(GameState.world_phase, "RETURN_HOME", label + " game 2: the phase")
		assert_eq(d.read_log().count("\n"), 2, label + " game 2: exactly two playtime lines in the temp log (one per game, none late)")
		assert_eq(d.quit_calls, 0, label + " game 2: nothing quit")
		assert_true(d.puppy().is_held() and str(d.puppy().get("_hold_owner")) == "homecoming", label + " game 2: its own homecoming holds the puppy")

	assert_eq(d.errors.warnings.filter(func(w: String) -> bool: return w.contains("not held")), [] as Array, label + ": no warning about a lock that is not held")
	gates.ui = null
	fake.free()
	await _cleanup(d, bus_originals, settings)
	# The recognition memory game 1 may have had is reported, not hidden.
	print("T18 %s: A's recognition memory at the card: %s; A's state %d" % [label, recog_1, a_state])


## The title after a return (§10 inventory), compared with the first title's baselines.
func _assert_returned(d: DayEnv, db: ContentDB, label: String, base: Dictionary, refs: Dictionary, a_id: int, a: Dictionary,
		had_cooper: bool) -> void:
	var main: Main = d.main()
	var router: Node = d.env.router
	var title: Node = main.get_opening().get_title()
	assert_true(title != null and (title.get_parent().get_parent() as CanvasLayer).visible, label + " title: the title is up")
	assert_true(router.get_world() == null, label + " title: the router has no world")
	assert_eq(router.get_current_scene_id(), "", label + " title: and no scene id")
	assert_false(router.is_transitioning(), label + " title: the router is idle")
	assert_eq(router.get_fade_alpha(), 0.0, label + " title: faded in")
	assert_true(refs["world"].get_ref() == null, label + " title: game 1's house world node is freed")
	assert_true(refs["neighborhood"].get_ref() == null, label + " title: game 1's neighborhood world is freed")
	assert_true(refs["emma"].get_ref() == null, label + " title: game 1's Emma is freed")
	if had_cooper:
		assert_true(refs["cooper"].get_ref() == null, label + " title: game 1's Cooper is freed")
	assert_true(not d.env.player.is_inside_tree(), label + " title: the player is not in the tree")
	assert_true(d.env.player.get_mover().get_grid() == null, label + " title: the player has no grid placement")
	assert_eq(_held_direction(d.env.player), Vector2i.ZERO, label + " title: no held direction on the player")
	assert_true(refs["puppy"].get_ref() == null, label + " title: A's puppy node is freed")
	var puppy: DogController = main.get_puppy()
	assert_true(puppy != null and puppy.get_instance_id() != a_id, label + " title: the puppy is a NEW node")
	assert_false(puppy.is_inside_tree(), label + " title: the new puppy waits outside the tree")
	assert_true(puppy.get_mover().get_grid() == null, label + " title: and has no placement")
	assert_eq(router.get_persistent_actors(), [puppy] as Array[Node], label + " title: the router's one persistent actor is the new puppy")
	assert_true(main.get_opening().dog == puppy, label + " title: the opening flow holds the new puppy")
	assert_eq(main.get_npc_director().get_npcs().size(), 0, label + " title: no NPC survives")
	assert_true(main.get_encounter_director().get_controller() == null and not main.get_encounter_director().is_active(), label + " title: no encounter controller")
	assert_eq(GameState.flags, {}, label + " title: GameState has no flag at all")
	_assert_clean_state(label + " title")
	assert_eq(GameState.puppy.stress, PuppyState.from_balance().stress, label + " title: a fresh puppy state (stress)")
	assert_eq(GameState.puppy.energy, PuppyState.from_balance().energy, label + " title: a fresh puppy state (energy)")
	assert_eq(GameState.puppy.name, "", label + " title: no puppy name")
	_assert_puppy_fresh(d, label + " title (the new node)")
	assert_eq(GameState.get_input_lock_reasons(), base["locks"], label + " title: the locks are the first title's (no stale lock)")
	var pause: Node = main.get_opening().get_pause_menu()
	assert_false(pause.enabled, label + " title: the pause menu is disabled")
	assert_false(pause.can_open(), label + " title: and cannot open")
	assert_false(pause.open(), label + " title: opening it does nothing")
	assert_false(_tree().paused or pause.is_open(), label + " title: the tree is running")
	assert_false(main.can_return_to_title(), label + " title: no game is running")
	assert_eq(_events_counts(), base["events"], label + " title: every Events signal has the connection count of the first title")
	assert_eq(_main_counts(main), base["main"], label + " title: so has every Main signal")
	assert_eq(_bus_state(), base["buses"], label + " title: the non-default bus volumes are unchanged")
	var director: Node = main.get_audio_director()
	assert_false(director.is_armed(), label + " title: the gameplay sounds are disarmed")
	assert_eq(director.get_current_music(), "home", label + " title: the home music is current")
	assert_true(director.get_music_player().playing, label + " title: and playing")
	var voices: Array = []
	voices.append_array(director.get("_step_voices"))
	voices.append_array(director.get("_cue_voices"))
	var live: int = 0
	for voice: AudioStreamPlayer in voices:
		if voice.playing and bool(voice.get_meta("gameplay", false)):
			live += 1
	assert_eq(live, 0, label + " title: no gameplay voice is playing")
	assert_eq(d.errors.errors, [] as Array[String], label + " title: no push_error and no SCRIPT ERROR so far")


## The player's held direction (Vector2i(9, 9) when an input action is pressed on the Input singleton as well).
func _held_direction(player: Node) -> Vector2i:
	for action: StringName in [&"move_up", &"move_down", &"move_left", &"move_right"]:
		if Input.is_action_pressed(action):
			return Vector2i(9, 9)
	return player.directions.current()


## Polls `cond` for up to `ms` real milliseconds (frames); no assertion.
func _wait_ms(cond: Callable, ms: int) -> void:
	var deadline: int = Time.get_ticks_msec() + ms
	while not cond.call() and Time.get_ticks_msec() < deadline:
		await _tree().process_frame


func _cleanup(d: DayEnv, bus_originals: Dictionary, settings: String) -> void:
	assert_eq(d.errors.errors, [] as Array[String], "no push_error and no SCRIPT ERROR in the log")
	for bus_name: String in bus_originals:
		var entry: Array = bus_originals[bus_name]
		if int(entry[0]) >= 0:
			AudioServer.set_bus_volume_db(int(entry[0]), float(entry[1]))
	await d.finish()
	for path: String in [settings]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

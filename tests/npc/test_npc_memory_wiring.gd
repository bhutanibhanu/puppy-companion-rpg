## npc-m3 T7: NpcMemoryWiring (scripts/npc/npc_memory_wiring.gd; design §5.1, §5.2; D-112): the dialogue DB with the
## `npc` rules, `met` from the end of an NPC's conversation, the encounter's memory record by signal and by scene
## entry (once), the short "Hi again!" bubble that wins over the encounter's silence, safe standalone or injected use,
## and clean teardown. Fresh GameState/Events/NpcMemory instances are injected wherever a record is written; the
## autoload GameState is only compared. A fake encounter director (fake_encounter_director.gd) stands in for the real
## one (the real boot path is tests/npc/test_npc_companion_integration.gd, T9). Everything created is freed.
extends "res://tests/test_case.gd"

const NpcMemoryWiring := preload("res://scripts/npc/npc_memory_wiring.gd")
const NpcDirector := preload("res://scripts/npc/npc_director.gd")
const NpcActor := preload("res://scripts/npc/npc_actor.gd")
const NpcDB := preload("res://scripts/npc/npc_db.gd")
const NpcMemory := preload("res://scripts/npc/npc_memory.gd")
const NpcEncounterMemory := preload("res://scripts/npc/npc_encounter_memory.gd")
const FakeEncounterDirector := preload("res://tests/npc/fake_encounter_director.gd")
const DialogueDirector := preload("res://scripts/dialogue/dialogue_director.gd")
const DialogueDB := preload("res://scripts/dialogue/dialogue_db.gd")
const EncounterRules := preload("res://scripts/encounter/encounter_rules.gd")
const SceneRouterScript := preload("res://scripts/core/scene_router.gd")
const PlayerScene := preload("res://scenes/actors/player/player.tscn")
const UIScript := preload("res://scripts/core/ui.gd")
const GameStateScript := preload("res://scripts/core/game_state.gd")
const EventsScript := preload("res://scripts/core/events.gd")
const Interactable := preload("res://scripts/core/interactable.gd")

const ENCOUNTER: String = "emma_cooper"
const ID_ENC: String = ENCOUNTER
const STEP: float = 0.02
const FADE: float = 0.01
const WAIT_MS: int = 5000

## A router that is always mid-transition: lets a test call the wiring's scene handler directly.
class FakeRouter extends Node:
	func is_transitioning() -> bool:
		return true

	func get_world() -> Node:
		return null


## A router that is never mid-transition (another router's swap, as far as the wiring is concerned).
class IdleRouter extends Node:
	func is_transitioning() -> bool:
		return false


var _nodes: Array[Node] = []


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for node: Node in _nodes:
			if is_instance_valid(node):
				node.free()


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


## Frees everything a test made (directors leave the tree, so their Events connections go).
func _cleanup() -> void:
	for node: Node in _nodes:
		if is_instance_valid(node):
			node.free()
	_nodes.clear()


func _frames(n: int) -> void:
	for i: int in n:
		await _tree().process_frame


func _wait_until(cond: Callable) -> bool:
	var deadline: int = Time.get_ticks_msec() + WAIT_MS
	while not cond.call() and Time.get_ticks_msec() < deadline:
		await _tree().process_frame
	return cond.call()


## {director, wiring, memory, state, events, fake_router, encounter} in the tree. The wiring is added to the director
## BEFORE the director enters the tree, so its injectables are set before its `_enter_tree` (NpcDirector._ready then
## finds it and does not make a second). `extra` sets more wiring injectables (dialogue_director ...).
func _setup(extra: Dictionary = {}, with_encounter: bool = true) -> Dictionary:
	var state: Node = GameStateScript.new()
	var events: Node = EventsScript.new()
	_nodes.append(state)
	_nodes.append(events)
	var memory: NpcMemory = NpcMemory.new(state, events)
	var fake_router: Node = FakeRouter.new()
	_nodes.append(fake_router)
	var director: NpcDirector = NpcDirector.new()
	director.name = "TestWiringDirector"
	director.router = fake_router
	var wiring: Node = NpcMemoryWiring.new()
	wiring.name = NpcMemoryWiring.NODE_NAME
	wiring.set("memory", memory)
	wiring.set("state", state)
	wiring.set("npc_db", NpcDB.load_default())
	var encounter: Node = null
	if with_encounter:
		encounter = FakeEncounterDirector.new()
		encounter.set("state", state)
		wiring.set("encounter_director", encounter)
		_nodes.append(encounter)
	for key: String in extra:
		wiring.set(key, extra[key])
	director.add_child(wiring)
	_tree().root.add_child(director)
	_nodes.append(director)
	if encounter != null:
		_tree().root.add_child(encounter)
	return {"director": director, "wiring": wiring, "memory": memory, "state": state, "events": events,
			"fake_router": fake_router, "encounter": encounter}


func _complete(state: Node, outcome: String, tags: Array) -> void:
	assert_true(EncounterRules.complete(state, ENCOUNTER, outcome, NpcEncounterMemory.tags_flag(ENCOUNTER), tags, {}),
			"the encounter completes")


# --- Item 1: rules and DB ------------------------------------------------------------------------------------------

func test_a_director_makes_exactly_one_wiring_child() -> void:
	var director: NpcDirector = NpcDirector.new()
	director.name = "TestWiringPlainDirector"
	_tree().root.add_child(director)
	var found: Array = director.get_children().filter(func(n: Node) -> bool: return n.get_script() == NpcMemoryWiring)
	assert_eq(found.size(), 1, "one NpcMemoryWiring")
	assert_eq(String(found[0].name), NpcMemoryWiring.NODE_NAME)
	assert_eq(NpcMemoryWiring.attach(director), found[0], "attach again returns the same node")
	assert_eq(director.get_children().size(), 1, "and adds nothing")
	director.free()
	_cleanup()


func test_a_standalone_director_never_errors_and_its_db_has_the_real_data_and_rules() -> void:
	var s: Dictionary = _setup({}, false)
	var wiring: Node = s["wiring"]
	var db: DialogueDB = wiring.call("get_db")
	assert_eq(db.get_errors(), PackedStringArray(), "the real dialogue data loads with zero errors")
	assert_true(db.list_ids().size() > 0, "the dialogue files are loaded")
	assert_true(db.get_rules().has_condition("npc"), "the npc condition is registered")
	assert_true(db.get_rules().has_effect("npc_event"), "the npc_event effect is registered")
	assert_eq(wiring.call("get_db"), db, "built once")
	assert_eq(wiring.call("get_errors"), PackedStringArray())
	_cleanup()


func test_the_dialogue_directors_empty_db_is_filled_before_its_lazy_load() -> void:
	var dd: DialogueDirector = DialogueDirector.new()
	_nodes.append(dd)
	assert_eq(dd.db, null, "no DB yet")
	var s: Dictionary = _setup({"dialogue_director": dd}, false)
	assert_true(dd.db != null, "the wiring assigned its DB")
	assert_eq(dd.db, s["wiring"].call("get_db"), "the wiring's own DB")
	assert_true(dd.db.get_rules().has_condition("npc"), "with the npc rules")
	assert_eq(dd.db.get_errors(), PackedStringArray())
	_cleanup()


func test_a_dialogue_director_that_has_a_db_is_left_alone() -> void:
	var dd: DialogueDirector = DialogueDirector.new()
	_nodes.append(dd)
	var own: DialogueDB = DialogueDB.load_files(PackedStringArray())
	dd.db = own
	var s: Dictionary = _setup({"dialogue_director": dd}, false)
	assert_eq(dd.db, own, "not overwritten")
	assert_eq(s["wiring"].get("_db"), null, "the wiring did not even load the files")
	_cleanup()


func test_a_freed_dialogue_director_is_not_an_error() -> void:
	var dd: DialogueDirector = DialogueDirector.new()
	dd.free()
	var s: Dictionary = _setup({"dialogue_director": dd}, false)
	assert_true(is_instance_valid(s["wiring"]), "the wiring is fine")
	assert_eq(s["wiring"].get("_db"), null, "and built nothing")
	_cleanup()


# --- Item 2: met ---------------------------------------------------------------------------------------------------

func test_the_end_of_an_npcs_conversation_records_met_once() -> void:
	var s: Dictionary = _setup({}, false)
	var memory: NpcMemory = s["memory"]
	var seen: Array = []
	s["events"].npc_event_recorded.connect(func(id: String, tag: String) -> void: seen.append([id, tag]))
	assert_false(memory.has_met("emma"))
	Events.dialogue_ended.emit("npc.emma")
	assert_true(memory.has_met("emma"), "met")
	assert_eq(memory.get_relationship("emma"), "acquaintance")
	assert_eq(memory.get_record("emma")["interactions"], 0, "met is not an interaction")
	assert_eq(seen, [["emma", "met_player"]], "one met_player event")
	var before: Dictionary = s["state"].npcs["emma"].duplicate(true)
	Events.dialogue_ended.emit("npc.emma")
	assert_eq(s["state"].npcs["emma"], before, "a second conversation changes nothing")
	assert_eq(seen.size(), 1, "and emits nothing")
	_cleanup()


func test_other_dialogues_and_unknown_npcs_record_nothing() -> void:
	var s: Dictionary = _setup({}, false)
	for id: String in ["house.start", "puppy.name", "emma_cooper.opening", "npc.nobody", "npc.", "npc", "emma", "xnpc.emma"]:
		Events.dialogue_ended.emit(id)
	assert_eq(s["state"].npcs, {}, "no record was created")
	_cleanup()


# --- Item 3: S7 -----------------------------------------------------------------------------------------------------

func test_the_completion_signal_records_the_encounter_once() -> void:
	var s: Dictionary = _setup()
	var wiring: Node = s["wiring"]
	var memory: NpcMemory = s["memory"]
	var fake: Node = s["encounter"]
	wiring.call("_on_scene_changed", "neighborhood")  # connects, nothing completed yet
	assert_eq(s["state"].npcs, {}, "nothing to record before the encounter")
	_complete(s["state"], "POSITIVE_GREETING", ["greeted"])
	fake.emit_signal("encounter_completed", ENCOUNTER, "POSITIVE_GREETING", PackedStringArray(["greeted"]))
	var record: Dictionary = memory.get_record("emma")
	assert_eq(record["interactions"], 1, "recorded at once")
	assert_eq(record["last_outcome"]["id"], "POSITIVE_GREETING")
	assert_eq(memory.get_familiarity("emma", "cooper"), "comfortable")
	fake.emit_signal("encounter_completed", ENCOUNTER, "POSITIVE_GREETING", PackedStringArray(["greeted"]))
	wiring.call("_on_scene_changed", "neighborhood")
	wiring.call("_on_scene_changed", "neighborhood")
	assert_eq(memory.get_record("emma")["interactions"], 1, "a duplicate signal and two re-entries add nothing")
	assert_eq(memory.get_errors(), PackedStringArray())
	_cleanup()


func test_a_scene_entry_records_an_encounter_whose_signal_was_missed() -> void:
	var s: Dictionary = _setup()
	_complete(s["state"], "OVERWHELMED", ["pushed_past_discomfort", "recovered"])
	assert_false(s["state"].npcs.has("emma"), "no record yet")
	s["wiring"].call("_on_scene_changed", "neighborhood")
	assert_eq(s["memory"].select_variant("emma")["variant"], "concern_resolved", "healed: the recovery variant")
	s["wiring"].call("_on_scene_changed", "neighborhood")
	assert_eq(s["memory"].get_record("emma")["interactions"], 1, "and only once")
	_cleanup()


func test_a_scene_change_of_another_router_is_ignored() -> void:
	var s: Dictionary = _setup()
	var idle: Node = IdleRouter.new()
	_nodes.append(idle)
	s["director"].router = idle
	_complete(s["state"], "CALM_OBSERVATION", [])
	s["wiring"].call("_on_scene_changed", "neighborhood")
	assert_false(s["state"].npcs.has("emma"), "a scene change while this router is idle records nothing")
	assert_eq(s["wiring"].get("_encounter"), null, "and connects nothing")
	_cleanup()


# --- Teardown and connection hygiene ---------------------------------------------------------------------------------

func test_one_connection_each_however_often_the_scene_changes() -> void:
	var s: Dictionary = _setup()
	var wiring: Node = s["wiring"]
	var fake: Node = s["encounter"]
	for i: int in 3:
		wiring.call("_on_scene_changed", "neighborhood")
	assert_eq(fake.get_signal_connection_list("encounter_completed").size(), 1, "one encounter_completed connection")
	assert_eq(fake.get_signal_connection_list("tree_exiting").filter(
			func(c: Dictionary) -> bool: return (c["callable"] as Callable).get_object() == wiring).size(), 1,
			"one tree_exiting connection")
	_cleanup()


func test_leaving_the_tree_disconnects_everything() -> void:
	var s: Dictionary = _setup()
	var wiring: Node = s["wiring"]
	var fake: Node = s["encounter"]
	wiring.call("_on_scene_changed", "neighborhood")
	assert_true(Events.dialogue_ended.is_connected(wiring._on_dialogue_ended), "connected while in the tree")
	assert_true(Events.scene_changed.is_connected(wiring._on_scene_changed))
	assert_true(fake.is_connected("encounter_completed", wiring._on_encounter_completed))
	s["director"].remove_child(wiring)
	assert_false(Events.dialogue_ended.is_connected(wiring._on_dialogue_ended), "dialogue_ended disconnected")
	assert_false(Events.scene_changed.is_connected(wiring._on_scene_changed), "scene_changed disconnected")
	assert_false(fake.is_connected("encounter_completed", wiring._on_encounter_completed), "encounter signal disconnected")
	assert_false(fake.is_connected("tree_exiting", wiring._on_encounter_exiting), "and the tree_exiting hook")
	s["director"].add_child(wiring)  # back in: it connects again, once
	assert_true(Events.dialogue_ended.is_connected(wiring._on_dialogue_ended), "re-entering reconnects")
	assert_eq(Events.dialogue_ended.get_connections().filter(
			func(c: Dictionary) -> bool: return (c["callable"] as Callable).get_object() == wiring).size(), 1)
	_cleanup()


func test_a_freed_encounter_director_is_dropped_and_a_new_one_is_found() -> void:
	var s: Dictionary = _setup()
	var wiring: Node = s["wiring"]
	var first: Node = s["encounter"]
	wiring.call("_on_scene_changed", "neighborhood")
	assert_true(first.is_connected("encounter_completed", wiring._on_encounter_completed))
	first.free()
	assert_eq(wiring.get("_encounter"), null, "the wiring let go of it")
	wiring.call("_on_scene_changed", "neighborhood")  # nothing to find: no error
	var second: Node = FakeEncounterDirector.new()
	second.set("state", s["state"])
	_nodes.append(second)
	_tree().root.add_child(second)
	wiring.set("encounter_director", second)
	wiring.call("_on_scene_changed", "neighborhood")
	assert_true(second.is_connected("encounter_completed", wiring._on_encounter_completed), "the new one is followed")
	_complete(s["state"], "DECLINED", ["declined_politely"])
	second.emit_signal("encounter_completed", ENCOUNTER, "DECLINED", PackedStringArray(["declined_politely"]))
	assert_eq(s["memory"].get_record("emma")["interactions"], 1)
	_cleanup()


func test_freeing_the_director_leaves_no_connection_behind() -> void:
	var s: Dictionary = _setup()
	var wiring: Node = s["wiring"]
	var fake: Node = s["encounter"]
	wiring.call("_on_scene_changed", "neighborhood")
	var wiring_id: int = wiring.get_instance_id()
	s["director"].free()
	assert_false(is_instance_id_valid(wiring_id), "the wiring went with its director")
	assert_eq(fake.get_signal_connection_list("encounter_completed").size(), 0, "no encounter connection left")
	assert_eq(Events.dialogue_ended.get_connections().filter(
			func(c: Dictionary) -> bool: return (c["callable"] as Callable).get_method() == &"_on_dialogue_ended").size(), 0,
			"no dialogue_ended connection left")
	_cleanup()


# --- Item 4: the "Hi again!" bubble ------------------------------------------------------------------------------------

func _router_setup() -> Dictionary:
	var router: SceneRouterScript = SceneRouterScript.new()
	router.name = "TestWiringRouter"
	router.fade_time = FADE
	_tree().root.add_child(router)
	assert_true(router.load_registry(), "default registry loads")
	var host := Node2D.new()
	host.name = "TestWiringHost"
	_tree().root.add_child(host)
	router.set_world_parent(host)
	var player: Node2D = PlayerScene.instantiate()
	player.call("get_mover").step_time = STEP
	router.set_player(player)
	return {"router": router, "host": host, "player": player}


func _go(router: SceneRouterScript, scene_id: String, spawn_id: String) -> bool:
	var result: Dictionary = {"done": false, "ok": false}
	var run := func() -> void:
		result["ok"] = await router.go_to(scene_id, spawn_id)
		result["done"] = true
	run.call()
	assert_true(await _wait_until(func() -> bool: return result["done"]), "go_to(%s) finished in time" % scene_id)
	return result["ok"]


func _inject_ui(world: Node, ui: Node) -> void:
	for node: Node in _tree().get_nodes_in_group(Interactable.GROUP):
		if world.is_ancestor_of(node):
			node.set("ui", ui)


## Walks into the real neighborhood with the wiring and a silencing fake encounter director. Returns Emma's
## notice bubble text one frame and three frames after the scene change, plus her actor.
func _enter_neighborhood(completed: bool, complete_while_there: bool = false) -> Dictionary:
	var saved: Dictionary = GameState.to_dict()
	var ui: UIScript = UIScript.new()
	ui.name = "TestWiringUI"
	_tree().root.add_child(ui)
	var r: Dictionary = _router_setup()
	var router: SceneRouterScript = r["router"]
	var state: Node = GameStateScript.new()
	var events: Node = EventsScript.new()
	_nodes.append(state)
	_nodes.append(events)
	var director: NpcDirector = NpcDirector.new()
	director.name = "TestWiringBubbleDirector"
	director.router = router
	director.ui = ui
	var wiring: Node = NpcMemoryWiring.new()
	wiring.name = NpcMemoryWiring.NODE_NAME
	wiring.set("memory", NpcMemory.new(state, events))
	wiring.set("state", state)
	director.add_child(wiring)
	_tree().root.add_child(director)
	var fake: Node = FakeEncounterDirector.new()
	fake.set("state", state)
	fake.set("npc_director", director)
	fake.set("silence_on_scene_change", true)
	wiring.set("encounter_director", fake)
	_tree().root.add_child(fake)  # after the NpcDirector and the wiring, like the real encounter director
	if completed:
		_complete(state, "CALM_OBSERVATION", ["watched_from_distance"])
	var out: Dictionary = {"def_bubble": str(director.get_db().get_def("emma").get("notice_bubble", ""))}
	assert_true(await _go(router, "house", "start"), "entered the house")
	_inject_ui(router.get_world(), ui)
	assert_true(await _go(router, "neighborhood", "from_house"), "entered the neighborhood")
	_inject_ui(router.get_world(), ui)
	var found: Node = director.get_npc("emma")
	assert_true(found != null, "Emma is there")
	if found != null:
		out["emma"] = found
		out["at_entry"] = found.call("get_notice_bubble")
		await _frames(1)
		out["after_one_frame"] = found.call("get_notice_bubble")
		await _frames(2)
		out["after_three_frames"] = found.call("get_notice_bubble")
		if complete_while_there:
			# The encounter completes in this visit: the controller silences her, then the signal is emitted.
			_complete(state, "CALM_OBSERVATION", ["watched_from_distance"])
			found.call("set_notice_bubble", "")
			fake.emit_signal("encounter_completed", ID_ENC, "CALM_OBSERVATION", PackedStringArray(["watched_from_distance"]))
			await _frames(3)
			out["after_signal"] = found.call("get_notice_bubble")
	out["recorded"] = state.npcs.has("emma")
	r["host"].queue_free()
	router.queue_free()
	for n: Node in [director, fake, ui]:
		n.queue_free()
	await _frames(2)
	GameState.new_game()
	GameState.from_dict(saved)
	return out


func test_after_the_encounter_emmas_notice_bubble_is_hi_again_and_wins_over_the_silence() -> void:
	var got: Dictionary = await _enter_neighborhood(true)
	assert_eq(got.get("after_three_frames"), "Hi again!", "the short repeat bubble")
	assert_true(str(got.get("after_three_frames")) != got["def_bubble"], "never the first-meeting invitation")
	assert_eq(got.get("recorded"), true, "and the scene-entry sync wrote her memory")


func test_before_the_encounter_the_invitation_bubble_is_untouched() -> void:
	var got: Dictionary = await _enter_neighborhood(false)
	assert_eq(got.get("after_three_frames"), got["def_bubble"], "her invitation bubble stays")
	assert_eq(got.get("recorded"), false, "and nothing is recorded")


func test_completing_the_encounter_in_this_visit_also_gives_the_hi_again_bubble() -> void:
	var got: Dictionary = await _enter_neighborhood(false, true)
	assert_eq(got.get("after_three_frames"), got["def_bubble"], "before the encounter: the invitation")
	assert_eq(got.get("after_signal"), "Hi again!", "after it completes, with no scene change: the short bubble")
	assert_eq(got.get("recorded"), true, "and the signal path wrote her memory")

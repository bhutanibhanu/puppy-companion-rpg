## npc-m5 T3 (D-191): NpcActor with the conversation gate, actor level (the real-Main regressions are in test_npc_gate_integration.gd).
## Covered: no gate = today's behavior; the actor claims through the gate and greets once; greeting_snapshot mirrors the routine; a RE-ENTRANT
## conversation (a facing-changed callback that takes an external hold between the claim and UI.bubble) drops the bubble and revokes the notice
## and the grant, nothing consumed; a gate-backed request that the gate cannot answer never greets; hush removes only the actor's own greeting
## bubble instance (a newer bubble on the same actor survives, a timed-out one is a no-op, the speaker is never hushed).
## World: tests/fixtures/npc/fixture_world.tscn on contract_map.json (10 x 7). The NPCs are parked on their own cell by a one-stop routine, the
## player is a bare GridMover actor, a SpyUI (a fresh ui.gd) records every bubble. Manual ticks only; no awaits except one frame budget.
extends "res://tests/test_case.gd"

const NpcActor := preload("res://scripts/npc/npc_actor.gd")
const NpcScene := preload("res://scenes/actors/npc/npc.tscn")
const NpcRoutine := preload("res://scripts/npc/npc_routine.gd")
const NpcDB := preload("res://scripts/npc/npc_db.gd")
const NpcConversationGate := preload("res://scripts/npc/npc_conversation_gate.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")
const Fake := preload("res://tests/npc/fake_gate_world.gd")
const FixtureWorld := preload("res://tests/fixtures/npc/fixture_world.tscn")

const DT: float = 0.1
const PLAYER_CELL: Vector2i = Vector2i(4, 4)
const FAR_CELL: Vector2i = Vector2i(8, 1)
const ROUTINE: Dictionary = {"notice_radius": 2, "notice_max_s": 6.0, "cooldown_s": 8.0, "resume_delay_s": 0.5}


class SpyUI extends "res://scripts/core/ui.gd":
	var bubbles: Array = []

	func bubble(node: Node2D, text: String, secs: float = 2.0) -> void:
		bubbles.append([node, text])
		super(node, text, secs)


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


## {world, ui, player (Node2D), gate, locks, npcs: Array}
func _scene(with_gate: bool = true) -> Dictionary:
	var world: Node2D = FixtureWorld.instantiate()
	_tree().root.add_child(world)
	var ui: SpyUI = SpyUI.new()
	ui.name = "TestGateUI"
	_tree().root.add_child(ui)
	var player := Node2D.new()
	player.name = "Player"
	var mover := GridMover.new()
	mover.name = "GridMover"
	mover.step_time = 0.02
	player.add_child(mover)
	world.get_node("Actors").add_child(player)
	assert_true(mover.setup(world.call("get_grid"), PLAYER_CELL, Vector2i.DOWN), "player set up")
	var locks := Fake.FakeLocks.new()
	var npcs: Array = []
	var gate := NpcConversationGate.new()
	gate.setup(ui, func() -> Array: return npcs, Callable(locks, "read"))
	return {"world": world, "ui": ui, "player": player, "gate": gate if with_gate else null, "real_gate": gate,
			"locks": locks, "npcs": npcs}


func _free(s: Dictionary) -> void:
	for n: Variant in [s["ui"], s["world"]]:
		if is_instance_valid(n):
			(n as Node).free()


## A parked NPC `npc_id` on `cell` (a one-stop routine that never moves), registered with the scene's gate provider.
func _npc(s: Dictionary, npc_id: String, cell: Vector2i, register: bool = true) -> NpcActor:
	var data: Dictionary = {"id": npc_id, "name": npc_id.capitalize(), "scene": "npc_fixture", "color": "#336699",
			"dialogue_id": "npc.%s" % npc_id, "lines": ["One.", "Two."], "notice_bubble": "Hi from %s!" % npc_id,
			"route": [{"marker": "waypoint:a", "wait_s": 1.0}, {"marker": "waypoint:c", "wait_s": 1.0}],
			"routine": ROUTINE}
	var db: NpcDB = NpcDB.from_data(data, "<test_npc_gate_wiring>")
	assert_eq(db.get_errors(), PackedStringArray(), "the def loads")
	var def: Dictionary = db.get_def(npc_id)
	var world: Node = s["world"]
	var route: Dictionary = NpcDB.resolve_route(def, world)
	var npc: NpcActor = NpcScene.instantiate()
	npc.auto_tick = false
	npc.ui = s["ui"]
	npc.configure(def, route["waypoints"], NpcActor.reserved_cells(world), 0)
	npc.get_mover().step_time = 0.02
	world.get_node("Actors").add_child(npc)
	assert_true(npc.place_on(world.call("get_grid"), cell, Vector2i.DOWN), "%s placed" % npc_id)
	var park := NpcRoutine.new()
	var stops: Array[Dictionary] = [{"cell": cell, "wait_s": 100000.0, "activity": "stand"}]
	assert_true(park.setup(stops, ROUTINE, world.call("get_grid"), [] as Array[Vector2i], 0, npc.get_notice_bubble()), "parked routine")
	npc.routine = park
	npc.watch((s["player"] as Node).get_node("GridMover"))
	npc.gate = s["gate"]
	if register:
		(s["npcs"] as Array).append(npc)
	return npc


func _bubbles(s: Dictionary) -> int:
	return (s["ui"] as SpyUI).bubbles.size()


# --- No gate / the gate in the actor ------------------------------------------------------------------------------------------

func test_without_a_gate_the_actor_greets_as_before() -> void:
	var s := _scene(false)
	var npc := _npc(s, "tester", Vector2i(2, 4))
	assert_true(npc.gate == null, "no gate")
	npc.tick(DT)
	assert_eq(_bubbles(s), 1, "greeted on the first tick, as in npc-m4")
	assert_eq(npc.get_state(), NpcRoutine.State.NOTICING_PLAYER, "noticing")
	_free(s)


func test_with_a_gate_the_actor_claims_and_greets_once() -> void:
	var s := _scene()
	var npc := _npc(s, "tester", Vector2i(2, 4))
	var gate: NpcConversationGate = s["real_gate"]
	gate.tick(DT)
	npc.tick(DT)
	assert_eq(_bubbles(s), 1, "one bubble")
	assert_eq(gate.get_greeter(), "tester", "the gate recorded the greeter")
	assert_true(npc.get_greeting_bubble() != null, "the actor remembers its bubble")
	assert_eq(npc.get_greeting_bubble(), (s["ui"] as SpyUI).get_bubble(npc), "the very instance UI.bubble made")
	for i: int in 30:
		gate.tick(DT)
		npc.tick(DT)
	assert_eq(_bubbles(s), 1, "and no second one while the player stays")
	_free(s)


func test_a_conversation_blocks_the_actors_greeting_and_consumes_nothing() -> void:
	var s := _scene()
	var npc := _npc(s, "tester", Vector2i(2, 4))
	var gate: NpcConversationGate = s["real_gate"]
	gate.hold("l4")
	for i: int in 20:
		gate.tick(DT)
		npc.tick(DT)
	assert_eq(_bubbles(s), 0, "no bubble while held")
	assert_false(npc.routine.is_on_cooldown(), "no cooldown consumed")
	assert_true(npc.routine.is_greeting_armed(), "still armed")
	gate.release("l4")
	for i: int in 14:
		gate.tick(DT)
		npc.tick(DT)
	assert_eq(_bubbles(s), 0, "still none inside the 1.5 s grace window")
	for i: int in 3:
		gate.tick(DT)
		npc.tick(DT)
	assert_eq(_bubbles(s), 1, "greets once after the grace window")
	_free(s)


# --- greeting_snapshot --------------------------------------------------------------------------------------------------------

func test_greeting_snapshot_mirrors_the_routine() -> void:
	var s := _scene()
	var npc := _npc(s, "tester", Vector2i(2, 4))
	var snap: Dictionary = npc.greeting_snapshot()
	assert_eq(snap["id"], "tester", "id")
	assert_true(snap["near"], "near at distance 2")
	assert_eq(snap["dist"], 2, "distance")
	assert_true(snap["candidate"], "eligible")
	assert_false(snap["busy"], "not busy")
	(s["player"] as Node).get_node("GridMover").place(FAR_CELL)
	snap = npc.greeting_snapshot()
	assert_false(snap["near"], "far")
	assert_false(snap["candidate"], "not eligible when far")
	(s["player"] as Node).get_node("GridMover").place(PLAYER_CELL)
	npc.tick(DT)  # a greeting (no gate in this scene's ctx path: the gate is set, claim runs)
	(s["real_gate"] as NpcConversationGate).tick(DT)
	snap = npc.greeting_snapshot()
	assert_false(snap["candidate"], "not eligible while noticing / on cooldown")
	_free(s)


func test_greeting_snapshot_is_busy_while_talking_or_controlled_and_empty_when_unplaced() -> void:
	var s := _scene()
	var npc := _npc(s, "tester", Vector2i(2, 4))
	assert_true(npc.take_control(), "controlled")
	assert_true(npc.greeting_snapshot()["busy"], "controlled = busy")
	assert_false(npc.greeting_snapshot()["candidate"], "and not a candidate")
	npc.release_control()
	npc.get_interactable().interact()  # a talk starts (unawaited) on the SpyUI
	assert_true(npc.greeting_snapshot()["busy"], "in a talk = busy")
	var loose: NpcActor = NpcScene.instantiate()
	assert_eq(loose.greeting_snapshot(), {}, "an unplaced actor has no snapshot")
	loose.free()
	_free(s)


# --- Re-entrant conversation between the claim and the bubble --------------------------------------------------------------

func test_a_reentrant_hold_during_the_facing_callback_drops_the_bubble_and_consumes_nothing() -> void:
	var s := _scene()
	var npc := _npc(s, "tester", Vector2i(2, 4))
	var gate: NpcConversationGate = s["real_gate"]
	gate.tick(DT)
	# NPC faces DOWN, the player is to its right: the face action fires facing_changed AFTER the claim and BEFORE the bubble.
	var fired: Array[int] = [0]
	npc.get_mover().facing_changed.connect(func(_dir: Vector2i) -> void:
		fired[0] += 1
		gate.hold("reentrant"))
	npc.tick(DT)
	assert_eq(fired[0], 1, "the facing callback ran between the claim and the bubble")
	assert_eq(_bubbles(s), 0, "no greeting bubble began during a conversation")
	assert_false(npc.routine.is_on_cooldown(), "the notice was revoked: no cooldown")
	assert_true(npc.routine.is_greeting_armed(), "armed again")
	assert_false(npc.get_state() == NpcRoutine.State.NOTICING_PLAYER, "not noticing")
	assert_eq(gate.get_spacing_left(), 0.0, "the gate's grant was revoked: no spacing")
	assert_eq(gate.get_greeter(), "", "no greeter")
	gate.release("reentrant")
	for i: int in 20:
		gate.tick(DT)
		npc.tick(DT)
	assert_eq(_bubbles(s), 1, "after the conversation and the grace window it greets once")
	_free(s)


func test_a_reentrant_dialogue_during_the_facing_callback_drops_the_bubble() -> void:
	var s := _scene()
	var npc := _npc(s, "tester", Vector2i(2, 4))
	var gate: NpcConversationGate = s["real_gate"]
	gate.tick(DT)
	var ui: SpyUI = s["ui"]
	npc.get_mover().facing_changed.connect(func(_dir: Vector2i) -> void:
		if not ui.is_dialogue_open():
			ui.play_dialogue("other", "Sign", PackedStringArray(["A sign."])))
	npc.tick(DT)
	assert_true(ui.is_dialogue_open(), "a real dialogue opened from the callback")
	assert_eq(_bubbles(s), 0, "so no greeting bubble began")
	assert_false(npc.routine.is_on_cooldown(), "nothing consumed")
	ui.handle_action(&"interact")
	_free(s)


# --- Requests the gate cannot answer --------------------------------------------------------------------------------------

func test_a_gate_backed_request_from_an_unregistered_actor_never_greets() -> void:
	var s := _scene()
	var stranger := _npc(s, "stranger", Vector2i(2, 4), false)  # not in the gate's provider list
	(s["real_gate"] as NpcConversationGate).tick(DT)
	for i: int in 10:
		stranger.tick(DT)
	assert_eq(_bubbles(s), 0, "the gate does not know it: HOLD, never a silent grant")
	assert_false(stranger.routine.is_on_cooldown(), "nothing consumed")
	assert_true(stranger.routine.is_greeting_armed(), "armed")
	_free(s)


func test_an_actor_without_an_id_never_greets_through_a_gate() -> void:
	var s := _scene()
	var npc := _npc(s, "tester", Vector2i(2, 4))
	npc.configure({"id": ""}, npc.get_waypoints(), npc.get_avoid(), 0)  # the id is gone
	(s["real_gate"] as NpcConversationGate).tick(DT)
	npc.tick(DT)
	assert_eq(_bubbles(s), 0, "no id, no greeting")
	_free(s)


# --- hush ---------------------------------------------------------------------------------------------------------------------

func test_hush_removes_the_actors_own_greeting_bubble_and_ends_the_notice() -> void:
	var s := _scene()
	var npc := _npc(s, "tester", Vector2i(2, 4))
	(s["real_gate"] as NpcConversationGate).tick(DT)
	npc.tick(DT)
	var ui: SpyUI = s["ui"]
	assert_true(ui.get_bubble(npc) != null, "greeting on screen")
	npc.hush()
	assert_true(ui.get_bubble(npc) == null or ui.get_bubble(npc).is_queued_for_deletion(), "removed")
	assert_eq(npc.get_state(), NpcRoutine.State.RETURNING_TO_ROUTINE, "the notice ended")
	assert_true(npc.routine.is_on_cooldown(), "the cooldown from the bubble keeps running")
	assert_true(npc.get_greeting_bubble() == null, "nothing remembered")
	_free(s)


func test_hush_never_removes_a_newer_bubble_on_the_same_actor() -> void:
	var s := _scene()
	var npc := _npc(s, "tester", Vector2i(2, 4))
	(s["real_gate"] as NpcConversationGate).tick(DT)
	npc.tick(DT)
	var ui: SpyUI = s["ui"]
	ui.bubble(npc, "A newer, unrelated bubble")  # replaces the greeting bubble (another instance)
	var newer: Control = ui.get_bubble(npc)
	assert_true(newer != null, "the newer bubble")
	npc.hush()
	assert_true(ui.get_bubble(npc) == newer and not newer.is_queued_for_deletion(), "the newer bubble survives the hush")
	_free(s)


func test_hush_with_a_timed_out_bubble_is_a_no_op_and_the_speaker_is_never_hushed() -> void:
	var s := _scene()
	var npc := _npc(s, "tester", Vector2i(2, 4))
	(s["real_gate"] as NpcConversationGate).tick(DT)
	npc.tick(DT)
	var mine: Control = npc.get_greeting_bubble()
	npc.remove_child(mine)  # as UI's own timer does when the bubble times out
	mine.free()
	npc.hush()  # must not error
	assert_true(npc.get_greeting_bubble() == null, "gone")
	# The speaker: in a talk, a showing bubble and the notice are untouched.
	var s2 := _scene()
	var talker := _npc(s2, "tester", Vector2i(2, 4))
	(s2["real_gate"] as NpcConversationGate).tick(DT)
	talker.tick(DT)
	talker.get_interactable().interact()  # a talk begins on the SpyUI
	var bubble: Control = talker.get_greeting_bubble()
	assert_true(bubble != null, "its greeting bubble")
	talker.hush()
	assert_true(talker.get_greeting_bubble() == bubble and (s2["ui"] as SpyUI).get_bubble(talker) == bubble, "the speaker keeps its bubble")
	(s2["ui"] as SpyUI).handle_action(&"interact")
	(s2["ui"] as SpyUI).handle_action(&"interact")
	_free(s)
	_free(s2)

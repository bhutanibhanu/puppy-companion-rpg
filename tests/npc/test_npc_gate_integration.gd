## npc-m5 T3 (D-191, D-192): the conversation gate on the REAL Main (the EncounterFixture: real router, player, puppy, NpcDirector, neighborhood world,
## Emma and Mrs. Wilson spawned by the director, a fresh UI). The director's own gate time is switched off (`set_process(false)`) and the NPCs'
## routines are parked on manual ticks, so each case drives time deterministically: `_tick` advances the gate and both actors by dt, exactly
## like the director's _process and the actors' _process do. Nothing here is a simulation of the outcome: the bubbles, dialogue and locks are
## the real UI's and the real GameState's.
## Cases: every conversation kind (a dialogue, a choice, the "encounter" lock, an external hold) opening BEFORE an NPC's greeting tick means no
## bubble and nothing consumed; two NPCs near the player greet at most once whichever ticks first; a conversation starting while another NPC's
## greeting shows removes that bubble at once and leaves the speaker's own alone; an approach made during a conversation never produces a late
## bubble but a fresh approach does; the D-046 cooldown still applies; a house round trip clears holds/spent/grace; the director's Events
## connections are gone after it is freed.
extends "res://tests/test_case.gd"

const EncounterFixture := preload("res://tests/encounter/encounter_fixture.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")
const NpcActor := preload("res://scripts/npc/npc_actor.gd")
const NpcRoutine := preload("res://scripts/npc/npc_routine.gd")
const NpcConversationGate := preload("res://scripts/npc/npc_conversation_gate.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

const DT: float = 0.1
const FAR_CELL: Vector2i = Vector2i(14, 20)


## Replaces the NPC's routine with a one-stop "stand here" routine on its current cell (its own def settings, radius, cooldown and bubble):
## it never walks away, so a long manual tick span keeps it next to the approach cells. Test setup only; the gate path is the real one.
func _park(npc: NpcActor) -> void:
	var settings: Variant = npc.get_def().get("routine", {})
	var stops: Array[Dictionary] = [{"cell": npc.get_mover().cell, "wait_s": 100000.0, "activity": "stand"}]
	var parked := NpcRoutine.new()
	assert_true(parked.setup(stops, settings if settings is Dictionary else {}, npc.get_grid(), [] as Array[Vector2i], 0,
			npc.get_notice_bubble()), "%s parked" % npc.get_npc_id())
	npc.routine = parked


## The fixture with Emma parked on her bench cell, the player beside her, the director's gate on manual time and every NPC on manual ticks.
func _build() -> Dictionary:
	var f: Dictionary = await EncounterFixture.build(self, {})
	assert_true(f["ok"], "the fixture built")
	var director = f["main"].get_npc_director()
	director.set_process(false)
	for npc: Variant in director.get_npcs():
		(npc as NpcActor).auto_tick = false
	_park(f["emma"])
	f["director"] = director
	f["gate"] = director.get_conversation_gate()
	f["wilson"] = director.get_npc("mrs_wilson")
	return f


func _tick(f: Dictionary, seconds: float, actors: Array = []) -> void:
	var gate: NpcConversationGate = f["gate"]
	var list: Array = actors if not actors.is_empty() else [f["emma"]]
	var steps: int = int(round(seconds / DT))
	for i: int in steps:
		gate.tick(DT)
		for a: Variant in list:
			(a as NpcActor).tick(DT)


func _bubble(f: Dictionary, npc: Node) -> Control:
	var b: Control = (f["ui"] as Node).call("get_bubble", npc) as Control
	return b if b != null and not b.is_queued_for_deletion() else null


func _place_player(f: Dictionary, cell: Vector2i) -> void:
	assert_true(f["player_mover"].place(cell), "player placed on %s" % [cell])


## Puts the player on the first free cell within Emma's notice radius (the puppy follower may sit on any one of them). True when placed.
func _approach(f: Dictionary) -> bool:
	for c: Vector2i in [Vector2i(13, 16), Vector2i(13, 15), Vector2i(15, 16), Vector2i(14, 15), Vector2i(12, 16), Vector2i(13, 17), Vector2i(15, 15)]:
		if f["player_mover"].place(c):
			return true
	assert_true(false, "a free cell within Emma's notice radius for the player")
	return false


func _free_neighbor(f: Dictionary, around: Vector2i, not_cells: Array) -> Vector2i:
	for c: Vector2i in WorldGrid.neighbors4(around):
		if not c in not_cells and not EncounterFixture.grid_of(f).is_blocked(c, null) and not c in NpcActor.reserved_cells(f["world"]):
			return c
	return Vector2i(-1, -1)


func _assert_unconsumed(f: Dictionary, label: String) -> void:
	var emma: NpcActor = f["emma"]
	assert_true(_bubble(f, emma) == null, "%s: no greeting bubble" % label)
	assert_false(emma.get_routine().is_on_cooldown(), "%s: no cooldown consumed" % label)
	assert_true(emma.get_routine().is_greeting_armed(), "%s: still armed" % label)
	assert_false(emma.get_state() == NpcRoutine.State.NOTICING_PLAYER, "%s: not noticing" % label)


func _close_conversations(f: Dictionary) -> void:
	var ui: Node = f["ui"]
	while ui.call("is_dialogue_open") or ui.call("is_choice_open"):
		await EncounterFixture.wait_frames(self, 2)
		if ui.call("is_choice_open"):
			ui.call("handle_action", &"confirm")
		else:
			ui.call("handle_action", &"interact")


# --- Sanity ------------------------------------------------------------------------------------------------------------------

func test_the_director_gives_every_npc_the_one_gate_and_an_open_gate_greets() -> void:
	var f := await _build()
	var gate: NpcConversationGate = f["gate"]
	assert_true(gate != null, "the director publishes its gate")
	for npc: Variant in f["director"].get_npcs():
		assert_true((npc as NpcActor).gate == gate, "%s shares it" % (npc as NpcActor).get_npc_id())
	assert_eq(gate.get_phase(), NpcConversationGate.Phase.OPEN, "open")
	_tick(f, 0.3)
	var emma: NpcActor = f["emma"]
	assert_true(_bubble(f, emma) != null, "Emma greets the player beside her (an open gate)")
	assert_eq(gate.get_greeter(), "emma", "the gate recorded it")
	await EncounterFixture.dispose(f)


# --- A conversation that opens BEFORE the greeting tick ----------------------------------------------------------------------

func test_a_dialogue_opened_before_the_tick_blocks_the_greeting() -> void:
	var f := await _build()
	var ui: Node = f["ui"]
	ui.call("play_dialogue", "t3.sign", "Sign", PackedStringArray(["A sign."]))
	assert_true(ui.call("is_dialogue_open"), "a real dialogue is open")
	_tick(f, 2.0)
	_assert_unconsumed(f, "dialogue")
	assert_eq(f["gate"].get_phase(), NpcConversationGate.Phase.BLOCKED, "blocked")
	await _close_conversations(f)
	await EncounterFixture.dispose(f)


func test_a_choice_opened_before_the_tick_blocks_the_greeting() -> void:
	var f := await _build()
	var ui: Node = f["ui"]
	ui.call("choose", PackedStringArray(["Yes", "No"]))
	assert_true(ui.call("is_choice_open"), "a real choice is open")
	_tick(f, 2.0)
	_assert_unconsumed(f, "choice")
	await _close_conversations(f)
	await EncounterFixture.dispose(f)


func test_the_encounter_lock_blocks_the_greeting() -> void:
	var f := await _build()
	GameState.push_input_lock("encounter")
	_tick(f, 2.0)
	_assert_unconsumed(f, "encounter lock")
	assert_eq(f["gate"].get_phase(), NpcConversationGate.Phase.BLOCKED, "blocked")
	GameState.pop_input_lock("encounter")
	await EncounterFixture.dispose(f)


func test_an_external_hold_blocks_the_greeting_until_released_plus_the_grace_window() -> void:
	var f := await _build()
	var gate: NpcConversationGate = f["gate"]
	gate.hold("home_actions")
	_tick(f, 2.0)
	_assert_unconsumed(f, "external hold")
	gate.release("home_actions")
	_tick(f, 1.0)
	_assert_unconsumed(f, "inside the grace window")
	_tick(f, 1.0)
	assert_true(_bubble(f, f["emma"]) != null, "greets once after the grace window")
	await EncounterFixture.dispose(f)


# --- A conversation that starts INSIDE the greeting tick (QA round 1) -------------------------------------------------------------

## Emma turned away from the player, a one-shot `facing_changed` listener that runs `action` the first time she turns to greet. Returns a
## Dictionary whose "fired" is true once the listener ran, so a test proves it exercised the path.
func _turn_trap(f: Dictionary, action: Callable) -> Dictionary:
	var emma: NpcActor = f["emma"]
	var mover: GridMover = emma.get_mover()
	var player: Vector2i = f["player_mover"].cell
	var toward: Vector2i = NpcRoutine.face_toward(mover.cell, player)
	assert_true(toward != Vector2i.ZERO, "Emma has a direction toward the player")
	mover.place(mover.cell, -toward)
	var trap: Dictionary = {"fired": false}
	mover.facing_changed.connect(func(_dir: Vector2i) -> void:
		if not trap["fired"]:
			trap["fired"] = true
			action.call(), CONNECT_ONE_SHOT)
	return trap


func test_a_hold_started_while_the_greeting_turns_keeps_the_cooldown_and_shows_nothing() -> void:
	var f := await _build()
	var gate: NpcConversationGate = f["gate"]
	_approach(f)
	var trap := _turn_trap(f, func() -> void: gate.hold("home_actions"))
	_tick(f, DT)
	assert_true(trap["fired"], "the hold started inside the greeting tick")
	_assert_unconsumed(f, "hold started in the turn")
	_tick(f, 1.0)
	_assert_unconsumed(f, "while the hold lasts")
	gate.release("home_actions")
	_tick(f, 1.0)
	_assert_unconsumed(f, "inside the grace window")
	_tick(f, 1.0)
	assert_true(_bubble(f, f["emma"]) != null, "greets once after the grace window")
	await EncounterFixture.dispose(f)


func test_a_hold_started_and_released_while_the_greeting_turns_still_waits_out_the_grace_window() -> void:
	var f := await _build()
	var gate: NpcConversationGate = f["gate"]
	_approach(f)
	var trap := _turn_trap(f, func() -> void:
		gate.hold("home_actions")
		gate.release("home_actions"))
	_tick(f, DT)
	assert_true(trap["fired"], "the hold started and ended inside the greeting tick")
	_assert_unconsumed(f, "hold started and ended in the turn")
	_tick(f, 1.0)
	_assert_unconsumed(f, "inside the grace window")
	_tick(f, 1.0)
	assert_true(_bubble(f, f["emma"]) != null, "greets once after the grace window")
	await EncounterFixture.dispose(f)


func test_a_dialogue_opened_while_the_greeting_turns_keeps_the_cooldown_and_shows_nothing() -> void:
	var f := await _build()
	var ui: Node = f["ui"]
	_approach(f)
	var trap := _turn_trap(f, func() -> void: ui.call("play_dialogue", "qa1.sign", "Sign", PackedStringArray(["A sign."])))
	_tick(f, DT)
	assert_true(trap["fired"], "the dialogue opened inside the greeting tick")
	assert_true(ui.call("is_dialogue_open"), "a real dialogue is open")
	_assert_unconsumed(f, "dialogue opened in the turn")
	await _close_conversations(f)
	await EncounterFixture.dispose(f)


# --- Two NPCs -----------------------------------------------------------------------------------------------------------------

func _two_near(order_wilson_first: bool) -> void:
	var f := await _build()
	var emma: NpcActor = f["emma"]
	var wilson: NpcActor = f["wilson"]
	assert_true(wilson != null, "Mrs. Wilson spawned outside")
	var cell: Vector2i = _free_neighbor(f, f["player_mover"].cell, [emma.get_mover().cell])
	assert_true(cell != Vector2i(-1, -1), "a free cell beside the player for Mrs. Wilson")
	assert_true(wilson.get_mover().place(cell), "Mrs. Wilson placed beside the player")
	_park(wilson)
	var actors: Array = [wilson, emma] if order_wilson_first else [emma, wilson]
	var greeters: Array[String] = []
	for i: int in 50:  # 5 s with the player staying: every tick checked, not only the end state
		_tick(f, DT, actors)
		for a: NpcActor in [emma, wilson]:
			if _bubble(f, a) != null and not a.get_npc_id() in greeters:
				greeters.append(a.get_npc_id())
	assert_eq(greeters.size(), 1, "exactly one NPC greeted in 5 s (wilson first: %s): %s" % [order_wilson_first, greeters])
	var loser: String = "mrs_wilson" if greeters.has("emma") else "emma"
	assert_true(f["gate"].has_spent(loser), "the other NPC's approach is spent")
	await EncounterFixture.dispose(f)


func test_two_npcs_near_the_player_greet_at_most_once_emma_ticking_first() -> void:
	await _two_near(false)


func test_two_npcs_near_the_player_greet_at_most_once_wilson_ticking_first() -> void:
	await _two_near(true)


func test_an_npc_that_was_moving_during_the_grant_gets_no_late_bubble_but_a_fresh_approach_greets_it() -> void:
	var f := await _build()
	var emma: NpcActor = f["emma"]
	var wilson: NpcActor = f["wilson"]
	var cell: Vector2i = _free_neighbor(f, f["player_mover"].cell, [emma.get_mover().cell])
	assert_true(wilson.get_mover().place(cell), "Mrs. Wilson placed near the player")
	_park(wilson)
	var step_dir: Vector2i = Vector2i.ZERO
	for d: Vector2i in WorldGrid.neighbors4(cell):
		if d != f["player_mover"].cell and d != emma.get_mover().cell and not EncounterFixture.grid_of(f).is_blocked(d, wilson):
			step_dir = d - cell
			break
	wilson.get_mover().step_time = 0.5  # a slow step: she is still moving at the grant
	assert_true(wilson.get_mover().try_step(step_dir), "Mrs. Wilson is mid-step")
	_tick(f, DT, [emma, wilson])
	assert_true(_bubble(f, emma) != null, "Emma (stopped) was granted the greeting")
	await EncounterFixture.wait_until(self, func() -> bool: return not wilson.get_mover().is_moving(), 2.0)
	_park(wilson)  # she is now standing still on her new cell
	var wilson_bubbles: int = 0
	for i: int in 40:
		_tick(f, DT, [emma, wilson])
		if _bubble(f, wilson) != null:
			wilson_bubbles += 1
	assert_eq(wilson_bubbles, 0, "no delayed competing bubble from the NPC that was moving at the grant")
	assert_true(f["gate"].has_spent("mrs_wilson"), "her approach is spent")
	_place_player(f, FAR_CELL)
	_tick(f, 4.0, [emma, wilson])
	assert_false(f["gate"].has_spent("mrs_wilson"), "leaving the radius clears it")
	_approach(f)
	_tick(f, 0.5, [emma, wilson])
	assert_true(_bubble(f, wilson) != null or _bubble(f, emma) != null, "a fresh approach greets once (Emma is on her cooldown, so Mrs. Wilson)")
	await EncounterFixture.dispose(f)


func test_gated_things_are_only_ambient_greetings() -> void:
	var f := await _build()
	var gate: NpcConversationGate = f["gate"]
	var ui: Node = f["ui"]
	gate.hold("l4")
	ui.call("bubble", f["puppy"], "Woof!")  # a puppy reaction bubble is not a greeting: untouched by the hold
	_tick(f, 1.0)
	var puppy_bubble: Control = ui.call("get_bubble", f["puppy"]) as Control
	assert_true(puppy_bubble != null and not puppy_bubble.is_queued_for_deletion(), "the puppy's bubble shows during a hold")
	f["emma"].get_interactable().interact()  # the player's own talk to Emma opens during the hold: the speaker's dialogue is never gated
	assert_true(ui.call("is_dialogue_open") or f["emma"].get_interactable().is_busy(), "the speaker's own talk starts")
	await _close_conversations(f)
	await EncounterFixture.dispose(f)


func test_a_second_talk_works_and_leaves_no_input_lock_behind() -> void:
	var f := await _build()
	var emma: NpcActor = f["emma"]
	for round_number: int in 2:
		emma.get_interactable().interact()
		await EncounterFixture.wait_frames(self, 2)
		await _close_conversations(f)
		await EncounterFixture.wait_until(self, func() -> bool: return not emma.get_interactable().is_busy(), 3.0)
		assert_false(emma.get_interactable().is_busy(), "talk %d is over" % (round_number + 1))
	assert_false(GameState.get_input_lock_reasons().has("dialogue"), "no dialogue lock left")
	assert_false(GameState.get_input_lock_reasons().has("choice"), "no choice lock left")
	_tick(f, 3.0)
	assert_eq(f["gate"].get_holds().size(), 0, "the gate holds nothing")
	await EncounterFixture.dispose(f)


# --- A conversation that starts while a greeting shows --------------------------------------------------------------------------

func test_a_dialogue_starting_removes_a_bystanders_visible_bubble_at_once() -> void:
	var f := await _build()
	var emma: NpcActor = f["emma"]
	_tick(f, 0.3)
	var shown: Control = _bubble(f, emma)
	assert_true(shown != null, "Emma's greeting is showing")
	(f["ui"] as Node).call("play_dialogue", "t3.sign", "Sign", PackedStringArray(["A sign."]))
	assert_true(_bubble(f, emma) == null, "removed in the very frame the dialogue began")
	assert_true(emma.get_routine().is_on_cooldown(), "its cooldown from the greeting keeps running")
	assert_false(emma.get_state() == NpcRoutine.State.NOTICING_PLAYER, "and its notice ended")
	await EncounterFixture.wait_frames(self, 3)
	assert_true(_bubble(f, emma) == null, "and no bubble returns while the dialogue is open")
	await _close_conversations(f)
	await EncounterFixture.dispose(f)


func test_the_speakers_own_bubble_is_left_alone() -> void:
	var f := await _build()
	var emma: NpcActor = f["emma"]
	_tick(f, 0.3)
	var shown: Control = _bubble(f, emma)
	assert_true(shown != null, "Emma's greeting is showing")
	emma.get_interactable().interact()  # the player talks to Emma herself
	assert_true(emma.get_interactable().is_busy(), "in a talk")
	assert_true(_bubble(f, emma) == shown, "her own bubble stays: she is the speaker")
	await _close_conversations(f)
	await EncounterFixture.dispose(f)


# --- Approaches ---------------------------------------------------------------------------------------------------------------

func test_an_approach_made_during_a_conversation_waits_for_the_grace_window_and_never_comes_late() -> void:
	var f := await _build()
	var gate: NpcConversationGate = f["gate"]
	var emma: NpcActor = f["emma"]
	_place_player(f, FAR_CELL)
	_tick(f, 0.5)
	gate.hold("l4")
	_approach(f)  # walks up to Emma during the conversation
	_tick(f, 1.0)
	assert_true(_bubble(f, emma) == null, "nothing during the conversation")
	gate.release("l4")
	_tick(f, 0.5)
	assert_true(_bubble(f, emma) == null, "nothing inside the grace window")
	_place_player(f, FAR_CELL)  # the player walks away before the grace window ends
	_tick(f, 6.0)
	assert_true(_bubble(f, emma) == null, "no late greeting for an approach that is over")
	assert_false(emma.get_routine().is_on_cooldown(), "and nothing was consumed")
	_approach(f)
	_tick(f, 0.5)
	assert_true(_bubble(f, emma) != null, "a fresh approach greets")
	await EncounterFixture.dispose(f)


func test_the_greeting_cooldown_still_applies_between_approaches() -> void:
	var f := await _build()
	var emma: NpcActor = f["emma"]
	_tick(f, 0.3)
	assert_true(_bubble(f, emma) != null, "greeted")
	_place_player(f, FAR_CELL)
	_tick(f, 1.0)
	_approach(f)
	_tick(f, 4.0)  # back inside the 8 s cooldown, past the 3 s spacing
	assert_eq(emma.get_state() == NpcRoutine.State.NOTICING_PLAYER, false, "not noticing again inside the cooldown")
	_place_player(f, FAR_CELL)
	_tick(f, 8.0)
	_approach(f)
	var greeted: bool = false
	for i: int in 20:
		_tick(f, DT)
		if emma.get_state() == NpcRoutine.State.NOTICING_PLAYER:
			greeted = true
			break
	assert_true(greeted, "after the cooldown a new approach greets again")
	await EncounterFixture.dispose(f)


# --- Lifecycle ----------------------------------------------------------------------------------------------------------------

func test_a_house_round_trip_clears_stale_holds_spent_marks_and_grace() -> void:
	var f := await _build()
	var gate: NpcConversationGate = f["gate"]
	gate.hold("stale")
	_tick(f, 0.3)
	assert_eq(gate.get_phase(), NpcConversationGate.Phase.BLOCKED, "blocked by the hold")
	assert_true(await EncounterFixture.go_to(self, f["router"], "house", "start"), "went inside")
	assert_true(await EncounterFixture.go_to(self, f["router"], "neighborhood", "from_house"), "and back out")
	var after: NpcConversationGate = f["director"].get_conversation_gate()
	assert_true(after == gate, "the same gate object")
	assert_eq(after.get_holds().size(), 0, "the stale hold is gone")
	assert_eq(after.get_phase(), NpcConversationGate.Phase.OPEN, "open again")
	assert_false(after.has_spent("emma"), "nothing spent")
	assert_eq(after.get_grace_left(), 0.0, "no grace left")
	assert_eq(after.get_spacing_left(), 0.0, "no spacing left")
	var emma: NpcActor = f["director"].get_npc("emma")
	assert_true(emma != null and emma.gate == after, "the new Emma uses the gate")
	await EncounterFixture.dispose(f)


func test_the_directors_events_connections_are_gone_once_it_is_freed() -> void:
	var before_dialogue: int = Events.dialogue_started.get_connections().size()
	var before_locks: int = Events.input_lock_changed.get_connections().size()
	var f := await _build()
	assert_true(Events.dialogue_started.get_connections().size() > before_dialogue, "the director listens for dialogue_started")
	await EncounterFixture.dispose(f)
	await EncounterFixture.wait_frames(self, 2)
	assert_eq(Events.dialogue_started.get_connections().size(), before_dialogue, "dialogue_started: no leftover connection")
	assert_eq(Events.input_lock_changed.get_connections().size(), before_locks, "input_lock_changed: no leftover connection")

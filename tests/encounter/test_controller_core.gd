## encounter-emma-cooper T11: the EncounterController core (wiring, the conversation, locks,
## teardown, the no-swap guard), with the REAL controllers through the shared fixture
## (tests/encounter/encounter_fixture.gd): a fresh SceneRouter and UI injected into Main, the real
## player, puppy DogController, Emma NpcActor and Cooper on the real neighborhood. Nothing is
## mocked. GameState is restored by EncounterFixture.dispose in every test. The conversation
## tests drive the fresh UI the way test_encounter_talk.gd does. Completion (T15) is covered
## by test_completion.gd. Every await has a frame or time budget.
extends "res://tests/test_case.gd"

const EncounterController := preload("res://scripts/encounter/encounter_controller.gd")
const EncounterSession := preload("res://scripts/encounter/encounter_session.gd")
const EncounterFixture := preload("res://tests/encounter/encounter_fixture.gd")
const DogController := preload("res://scripts/puppy/dog_controller.gd")

const ENCOUNTER: String = "encounter"
const DECLINE: String = "No thanks, let's give them space"
const WATCH: String = "Let's just watch from a distance"
const ASK_EXPERIENCE: String = "Has Cooper met puppies before?"
const ASK_EXCITED: String = "Why is Cooper so excited?"
const NORMAL_LINE: String = "Oh, hello there! Cooper and I are just out for a walk."
const L: Vector2i = Vector2i.LEFT
const NO_LOCKS: PackedStringArray = []


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _controller(f: Dictionary, extra: Dictionary = {}) -> EncounterController:
	var c: EncounterController = EncounterController.new()
	c.name = "TestEncounterController"
	_tree().root.add_child(c)
	var args: Dictionary = {
		"world": f["world"], "emma": f["emma"], "cooper": f["cooper"], "puppy": f["puppy"],
		"player": f["player"], "router": f["router"], "ui": f["ui"],
	}
	args.merge(extra, true)
	assert_true(c.setup(args), "the controller set up")
	return c


func _end(f: Dictionary, c: Node) -> void:
	if is_instance_valid(c):
		c.free()
	await EncounterFixture.dispose(f)


func _has_lock() -> bool:
	return GameState.get_input_lock_reasons().has(ENCOUNTER)


## Puts every part of the encounter in play, as T12 to T14 will: Emma controlled, both dogs held,
## the no-swap guard on, and the "encounter" lock pushed.
func _engage(f: Dictionary, c: EncounterController) -> void:
	assert_true(f["emma"].take_control(), "Emma under control")
	f["puppy"].hold()
	f["cooper"].hold()
	c.set_no_swap(true)
	c._push_lock()


## Presses E, drives the UI through Emma's normal one-line talk and checks she says it.
func _assert_emma_talks_normally(f: Dictionary) -> void:
	var ui: Node = f["ui"]
	EncounterFixture.press_e(f)
	assert_true(ui.is_dialogue_open(), "E opened her dialogue")
	assert_eq(ui.get_current_line().get("text"), NORMAL_LINE, "her normal line")
	await EncounterFixture.drive_ui(self, ui, [], func() -> bool: return not ui.is_dialogue_open())
	assert_false(ui.is_dialogue_open(), "the normal talk closed")


## True when some direction lets the player take a real step (and waits for it to finish).
func _player_can_step(f: Dictionary) -> bool:
	for dir: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		if await EncounterFixture.step_player(f, dir):
			return true
	return false


## Everything a teardown must leave behind (design §5.7). `emma_alive`: Emma is still in the tree.
func _assert_clean(f: Dictionary, label: String, emma_alive: bool = true) -> void:
	assert_false(_has_lock(), label + ": no encounter lock")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, label + ": no lock at all")
	assert_true(await _player_can_step(f), label + ": the player can still step")
	assert_false(f["puppy"].is_held(), label + ": the puppy is not held")
	if is_instance_valid(f["cooper"]):
		assert_false(f["cooper"].is_held(), label + ": Cooper is not held")
	if emma_alive:
		assert_false(f["emma"].is_controlled(), label + ": Emma is not controlled")
		assert_false(f["emma"].has_talk_override(), label + ": the override is cleared")
		await _assert_emma_talks_normally(f)


# --- Setup ---------------------------------------------------------------------------------------

func test_setup_wires_the_override_session_and_priority() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	assert_true(f["ok"], "fixture built")
	assert_false(f["emma"].has_talk_override(), "no override before setup")
	var c: EncounterController = _controller(f)
	assert_true(f["emma"].has_talk_override(), "setup set Emma's talk override")
	assert_true(c.get_session() != null, "a session exists")
	assert_eq(c.get_session().get_state(), EncounterSession.AVAILABLE)
	assert_eq(c.get_phase_name(), "AVAILABLE")
	assert_false(c.is_active(), "not active before the conversation")
	assert_false(c.is_torn_down())
	assert_eq(c.get_teardown_reason(), "")
	assert_false(c.holds_lock())
	assert_false(c.is_no_swap())
	assert_eq(c.process_priority, -100, "the guard runs before the player's _process")
	assert_false(c.is_processing(), "no per-frame work while the guard is off")
	assert_false(f["emma"].is_controlled(), "setup alone does not take control")
	await _end(f, c)


func test_session_is_configured_from_the_puppy_and_the_data() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	GameState.puppy.temperament_id = "playful"
	var c: EncounterController = _controller(f)
	# A tier-0 reading shows the playful interest emote, so the temperament reached the session.
	var s: EncounterSession = c.get_session()
	s.handle({"type": "talk_started"})
	s.handle({"type": "decision", "choice": "watch"})
	s.handle({"type": "staged"})
	var cmds: Array[Dictionary] = s.handle({"type": "zone", "zone": "approach",
			"stats": {"stress": 10, "confidence": 80, "social_comfort": 80, "energy": 80},
			"has_room_behind": true})
	assert_eq(cmds[0]["type"], "react")
	assert_eq(cmds[0]["reaction"]["emote"], "excited", "playful temperament")
	await _end(f, c)


func test_setup_rejects_bad_arguments_and_wires_nothing() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var good: Dictionary = {"world": f["world"], "emma": f["emma"], "cooper": f["cooper"],
			"puppy": f["puppy"], "player": f["player"], "router": f["router"], "ui": f["ui"]}
	for key: String in ["world", "emma", "cooper", "puppy", "player"]:
		var args: Dictionary = good.duplicate()
		args.erase(key)
		var c: EncounterController = EncounterController.new()
		assert_false(c.setup(args), "missing " + key)
		assert_true(c.get_session() == null, "no session without " + key)
		assert_false(f["emma"].has_talk_override(), "nothing wired without " + key)
		c.free()
	var wrong: Dictionary = good.duplicate()
	wrong["emma"] = f["puppy"]  # a DogController is not an NpcActor
	var c2: EncounterController = EncounterController.new()
	assert_false(c2.setup(wrong), "wrong Emma type")
	c2.free()
	var ok: EncounterController = _controller(f)
	assert_false(ok.setup(good), "a second setup is refused")
	assert_true(f["emma"].has_talk_override(), "the first wiring is untouched")
	await _end(f, ok)


# --- Conversation --------------------------------------------------------------------------------

func test_e_runs_the_conversation_and_decline_completes_without_recording() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var ui: Node = f["ui"]
	var c: EncounterController = _controller(f)
	var reasons: Array[String] = []
	c.teardown_done.connect(func(reason: String) -> void: reasons.append(reason))
	EncounterFixture.press_e(f)
	assert_true(c.is_active(), "active from the start of the conversation")
	assert_eq(c.get_phase_name(), "CONVERSATION")
	assert_true(f["emma"].is_controlled(), "Emma under control")
	assert_eq(f["emma"].get_mover().facing, L, "Emma faces the player (west of her)")
	assert_true(ui.is_dialogue_open(), "Emma's talk is on the fresh ui")
	assert_eq(ui.get_current_line().get("text"), "Aww, is that your puppy? He's adorable!")
	EncounterFixture.press_e(f)  # a second E while the talk runs: ignored
	assert_true(f["emma"].get_interactable().is_busy(), "still the one talk")
	var left: Array[String] = await EncounterFixture.drive_ui(self, ui, [DECLINE] as Array[String],
			func() -> bool: return c.is_torn_down())
	assert_eq(left, [] as Array[String], "the decline pick was used")
	assert_true(c.is_torn_down(), "the encounter ended")
	assert_eq(c.get_teardown_reason(), "completed")
	assert_eq(reasons, ["completed"] as Array[String], "teardown_done once")
	assert_false(c.is_active())
	var s: EncounterSession = c.get_session()
	assert_eq(s.get_state(), EncounterSession.COMPLETE)
	assert_eq(s.get_outcome(), "DECLINED")
	assert_eq(s.get_history()["decision"], "decline")
	assert_true(GameState.is_encounter_completed("emma_cooper"), "T15: DECLINED is recorded")
	assert_eq(GameState.get_flag("encounter.emma_cooper.tags"), ["declined_politely"], "T15: the tags flag")
	assert_false(f["emma"].is_controlled(), "Emma released")
	assert_false(f["emma"].has_talk_override(), "override cleared")
	assert_false(_has_lock(), "no encounter lock")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "nothing locked after the talk")
	await _assert_emma_talks_normally(f)
	await _end(f, c)


func test_asked_questions_are_read_from_the_trail() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var c: EncounterController = _controller(f)
	EncounterFixture.press_e(f)
	var picks: Array[String] = [ASK_EXPERIENCE, ASK_EXCITED, DECLINE]
	var left: Array[String] = await EncounterFixture.drive_ui(self, f["ui"], picks,
			func() -> bool: return c.is_torn_down())
	assert_eq(left, [] as Array[String], "every pick used")
	var h: Dictionary = c.get_session().get_history()
	assert_true(h["asked_experience"], "experience question recorded")
	assert_true(h["asked_excited"], "excited question recorded")
	assert_eq(h["decision"], "decline")
	await _end(f, c)


func test_watch_decision_reaches_the_staging_seam_and_teardown_cleans_up() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var c: EncounterController = _controller(f)
	EncounterFixture.press_e(f)
	await EncounterFixture.drive_ui(self, f["ui"], [WATCH] as Array[String],
			func() -> bool: return c.get_phase_name() == "SETUP")
	assert_eq(c.get_phase_name(), "SETUP", "the stage command is T12's: the session waits in SETUP")
	assert_true(c.is_active(), "still active")
	assert_false(c.is_torn_down(), "an unimplemented command never tears down")
	assert_true(f["emma"].is_controlled(), "Emma still held for T12")
	await EncounterFixture.drive_ui(self, f["ui"], [], func() -> bool: return not f["ui"].is_dialogue_open())
	c.teardown("cancelled")
	assert_eq(c.get_session().get_state(), EncounterSession.COMPLETE)
	assert_false(c.get_session().is_resolved(), "cancelled: nothing resolved")
	assert_false(GameState.is_encounter_completed("emma_cooper"))
	await _assert_clean(f, "after a watch decision")
	await _end(f, c)


func test_cancelled_conversation_tears_down_with_nothing_recorded() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var ui: Node = f["ui"]
	var c: EncounterController = _controller(f)
	var reasons: Array[String] = []
	c.teardown_done.connect(func(reason: String) -> void: reasons.append(reason))
	EncounterFixture.press_e(f)
	await EncounterFixture.drive_ui(self, ui, [], func() -> bool: return ui.is_choice_open())
	assert_true(ui.is_choice_open(), "the decision menu is open")
	ui.free()  # the talk is interrupted: no decision in the trail
	assert_true(await EncounterFixture.wait_until(self, func() -> bool: return c.is_torn_down()),
			"the interrupted talk ended the encounter")
	assert_eq(c.get_teardown_reason(), "cancelled")
	assert_eq(reasons, ["cancelled"] as Array[String])
	assert_eq(c.get_session().get_state(), EncounterSession.COMPLETE)
	assert_false(c.get_session().is_resolved(), "no outcome")
	assert_eq(c.get_session().get_history()["decision"], "", "no decision recorded")
	assert_false(GameState.is_encounter_completed("emma_cooper"))
	assert_eq(GameState.get_flag("encounter.emma_cooper.tags"), null)
	assert_false(f["emma"].is_controlled(), "Emma released")
	assert_false(f["emma"].has_talk_override())
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	await _end(f, c)


func test_a_talk_outside_available_does_nothing() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var c: EncounterController = _controller(f)
	c.teardown("cancelled")
	var state: int = c.get_session().get_state()
	await c._on_talk()
	assert_eq(c.get_session().get_state(), state, "a torn-down controller ignores the talk")
	assert_false(f["emma"].is_controlled())
	assert_false(c.is_active())
	await _end(f, c)


# --- Teardown ------------------------------------------------------------------------------------

func test_teardown_completed_and_cancelled_leave_everything_clean() -> void:
	for reason: String in ["completed", "cancelled"]:
		var f: Dictionary = await EncounterFixture.build(self)
		var c: EncounterController = _controller(f)
		_engage(f, c)
		assert_true(_has_lock(), reason + ": lock held before")
		c.teardown(reason)
		assert_true(c.is_torn_down())
		assert_eq(c.get_teardown_reason(), reason)
		await _assert_clean(f, reason)
		await _end(f, c)


func test_teardown_world_detached_when_emma_leaves_the_tree() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var c: EncounterController = _controller(f)
	_engage(f, c)
	var emma: Node = f["emma"]
	var parent: Node = emma.get_parent()
	parent.remove_child(emma)
	assert_true(c.is_torn_down(), "Emma's tree_exiting tore it down")
	assert_eq(c.get_teardown_reason(), "world_detached")
	parent.add_child(emma)  # the world is attached again
	await EncounterFixture.wait_frames(self, 2)
	assert_true(f["emma"].get_mover().get_grid() != null, "Emma is back on the grid")
	await _assert_clean(f, "world_detached")
	await _end(f, c)


func test_teardown_world_freed_when_emma_is_queued_for_deletion() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var c: EncounterController = _controller(f)
	_engage(f, c)
	f["emma"].queue_free()
	await EncounterFixture.wait_frames(self, 2)
	assert_true(c.is_torn_down())
	assert_eq(c.get_teardown_reason(), "world_freed")
	await _assert_clean(f, "world_freed", false)
	await _end(f, c)


func test_teardown_scene_changed_during_a_real_router_swap() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var c: EncounterController = _controller(f)
	_engage(f, c)
	assert_true(await EncounterFixture.go_to(self, f["router"], "house", "from_outside"), "walked back inside")
	assert_true(c.is_torn_down(), "the swap tore the encounter down")
	assert_eq(c.get_teardown_reason(), "scene_changed")
	assert_false(f["puppy"].is_held(), "the puppy was released")
	assert_false(_has_lock(), "no encounter lock")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "the router popped its own lock too")
	await EncounterFixture.settle(f)
	assert_true(await _player_can_step(f), "the player steps in the house")
	await _end(f, c)


func test_scene_changed_handler_ignores_a_swap_that_is_not_ours() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var c: EncounterController = _controller(f)
	assert_false(f["router"].is_transitioning())
	c._on_scene_changed("house")  # the injected router is idle: another router's swap
	Events.scene_changed.emit("house")
	assert_false(c.is_torn_down(), "not our router's swap")
	assert_true(f["emma"].has_talk_override(), "still wired")
	await _end(f, c)


func test_teardown_controller_freed() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var c: EncounterController = _controller(f)
	_engage(f, c)
	c.free()  # leaves the tree: _exit_tree tears down
	await _assert_clean(f, "controller_freed")
	await EncounterFixture.dispose(f)


func test_controller_freed_outside_the_tree_still_cleans_up() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var c: EncounterController = EncounterController.new()
	assert_true(c.setup({"world": f["world"], "emma": f["emma"], "cooper": f["cooper"],
			"puppy": f["puppy"], "player": f["player"], "router": f["router"], "ui": f["ui"]}))
	assert_true(f["emma"].has_talk_override())
	f["emma"].take_control()
	f["puppy"].hold()
	c.free()  # never in the tree: NOTIFICATION_PREDELETE tears down
	await _assert_clean(f, "freed outside the tree")
	await EncounterFixture.dispose(f)


func test_teardown_is_idempotent() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var c: EncounterController = _controller(f)
	var reasons: Array[String] = []
	c.teardown_done.connect(func(reason: String) -> void: reasons.append(reason))
	_engage(f, c)
	c.teardown("cancelled")
	# Someone else takes the same lock and Emma again after the first teardown: a second call
	# must touch neither (and must not warn about an unheld lock).
	GameState.push_input_lock(ENCOUNTER)
	f["emma"].take_control()
	c.teardown("completed")
	c.teardown("scene_changed")
	assert_eq(reasons, ["cancelled"] as Array[String], "one teardown_done")
	assert_eq(c.get_teardown_reason(), "cancelled", "the first reason stays")
	assert_true(_has_lock(), "the second call did not pop a lock it does not own")
	assert_true(f["emma"].is_controlled(), "nor release Emma again")
	GameState.pop_input_lock(ENCOUNTER)
	f["emma"].release_control()
	await _end(f, c)


func test_teardown_with_a_lost_lock_does_not_pop_it() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var c: EncounterController = _controller(f)
	c._push_lock()
	GameState.new_game()  # clears every lock behind the controller's back
	c.teardown("cancelled")
	assert_false(c.holds_lock(), "the held flag is cleared")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	await _end(f, c)


func test_teardown_survives_freed_dogs() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var c: EncounterController = _controller(f)
	_engage(f, c)
	f["cooper"].free()
	c.teardown("world_detached")
	assert_true(c.is_torn_down(), "a freed Cooper did not stop it")
	assert_false(f["emma"].is_controlled())
	assert_false(f["puppy"].is_held())
	await _end(f, c)


# --- Locks ---------------------------------------------------------------------------------------

func test_lock_helpers_pop_exactly_what_they_push() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var c: EncounterController = _controller(f)
	GameState.push_input_lock("other")
	c._push_lock()
	assert_true(c.holds_lock())
	assert_true(_has_lock())
	c._push_lock()  # a second push is a no-op
	c._pop_lock()
	assert_false(_has_lock(), "the encounter lock is gone")
	assert_false(c.holds_lock())
	assert_eq(GameState.get_input_lock_reasons(), PackedStringArray(["other"]), "another reason untouched")
	c._pop_lock()  # nothing held: no warning, no change
	assert_eq(GameState.get_input_lock_reasons(), PackedStringArray(["other"]))
	c._push_lock()
	c.teardown("cancelled")
	assert_eq(GameState.get_input_lock_reasons(), PackedStringArray(["other"]),
			"teardown popped the controller's lock and left the other one")
	GameState.pop_input_lock("other")
	await _end(f, c)


func test_a_lock_someone_else_holds_under_the_same_reason_is_not_ours() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var c: EncounterController = _controller(f)
	GameState.push_input_lock(ENCOUNTER)
	c._push_lock()
	assert_false(c.holds_lock(), "the controller did not push it")
	c._pop_lock()
	c.teardown("cancelled")
	assert_true(_has_lock(), "someone else's lock is untouched")
	GameState.pop_input_lock(ENCOUNTER)
	await _end(f, c)


# --- No-swap guard -------------------------------------------------------------------------------

func test_no_swap_clears_the_partner_at_once_and_after_every_rebind() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var c: EncounterController = _controller(f)
	var pm: Node = f["player_mover"]
	var puppy: DogController = f["puppy"]
	assert_true(pm.swap_partner == puppy.get_mover(), "precondition: the puppy is the swap partner")
	c.set_no_swap(true)
	assert_true(c.is_no_swap())
	assert_true(pm.swap_partner == null, "cleared at once")
	puppy.hold()
	c._after_rebind()
	assert_true(pm.swap_partner == null, "after hold")
	puppy.release()
	assert_true(pm.swap_partner == puppy.get_mover(), "release rebinds and sets it again (why the guard exists)")
	c._after_rebind()
	assert_true(pm.swap_partner == null, "after release + _after_rebind")
	var mover: Node = puppy.get_mover()
	assert_true(puppy.setup_follow(pm, f["grid"], mover.cell, mover.facing), "setup_follow")
	assert_true(pm.swap_partner == puppy.get_mover(), "setup_follow sets it again")
	c._after_rebind()
	assert_true(pm.swap_partner == null, "after setup_follow + _after_rebind")
	await _end(f, c)


func test_no_swap_is_enforced_every_frame() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var c: EncounterController = _controller(f)
	var pm: Node = f["player_mover"]
	c.set_no_swap(true)
	assert_true(c.is_processing(), "the guard runs each frame")
	assert_true(f["puppy"].follow.bind(pm, f["puppy"].get_mover()), "something re-binds it directly")
	assert_true(pm.swap_partner != null, "the rebind set it")
	await EncounterFixture.wait_frames(self, 2)
	assert_true(pm.swap_partner == null, "the frame guard cleared it again")
	await _end(f, c)


func test_no_swap_player_turns_into_the_puppy_and_swaps_after_it_is_turned_off() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var c: EncounterController = _controller(f)
	var pm: Node = f["player_mover"]
	var puppy: DogController = f["puppy"]
	var player_cell: Vector2i = pm.cell
	var puppy_cell: Vector2i = puppy.get_mover().cell
	assert_eq(puppy_cell, player_cell + L, "precondition: the puppy is right behind (west of) the player")
	c.set_no_swap(true)
	assert_false(await EncounterFixture.step_player(f, L), "no step into the idle puppy")
	assert_eq(pm.cell, player_cell, "the player did not move")
	assert_eq(pm.facing, L, "the player only turned")
	assert_eq(puppy.get_mover().cell, puppy_cell, "the puppy was not moved")
	c.set_no_swap(false)
	assert_true(pm.swap_partner == puppy.get_mover(), "the partner is restored")
	assert_true(await EncounterFixture.step_player(f, L), "now the step swaps")
	await EncounterFixture.settle(f)
	assert_eq(pm.cell, puppy_cell, "the player took the puppy's cell")
	assert_eq(puppy.get_mover().cell, player_cell, "the puppy took the player's")
	await _end(f, c)


func test_teardown_restores_the_swap_partner() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var c: EncounterController = _controller(f)
	var pm: Node = f["player_mover"]
	c.set_no_swap(true)
	assert_true(pm.swap_partner == null)
	c.teardown("cancelled")
	assert_false(c.is_no_swap())
	assert_false(c.is_processing(), "the per-frame guard is off")
	assert_true(pm.swap_partner == f["puppy"].get_mover(), "the puppy is the partner again")
	c.set_no_swap(true)  # too late: the encounter is over
	assert_false(c.is_no_swap(), "no guard after teardown")
	assert_true(pm.swap_partner == f["puppy"].get_mover())
	await _end(f, c)


func test_teardown_restores_null_when_the_puppy_is_not_following() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var c: EncounterController = _controller(f)
	f["puppy"].follow.unbind()  # not bound to the player at all
	c.set_no_swap(false)
	assert_true(f["player_mover"].swap_partner == null, "no follower, no partner")
	await _end(f, c)

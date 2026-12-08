## encounter-emma-cooper owner-playtest fix: E on Emma must keep working after the encounter, through the
## ACTUAL interaction path (PlayerController.try_interact: the faced cell, the Interactable found there,
## Events.interaction_requested, Interactable.interact), and after an F8 restart pressed during or after a
## conversation. Self-contained like test_encounter_test_scene.gd (fresh router and UI, the real Main).
## Every await has a time budget.
extends "res://tests/test_case.gd"

const TestScene := preload("res://scenes/debug/encounter_test.tscn")
const EncounterFixture := preload("res://tests/encounter/encounter_fixture.gd")
const SceneRouterScript := preload("res://scripts/core/scene_router.gd")
const UIScript := preload("res://scripts/core/ui.gd")
const PlayerScene := preload("res://scenes/actors/player/player.tscn")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const EncounterController := preload("res://scripts/encounter/encounter_controller.gd")

const ID: String = "emma_cooper"
const DECLINE: String = "No thanks, let's give them space"
const WATCH: String = "Let's just watch from a distance"
const GREET: String = "A gradual greeting sounds good"
const NORMAL_LINE: String = "Oh, hello there! Cooper and I are just out for a walk."
const BOOT_BUDGET_S: float = 12.0


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _build() -> Dictionary:
	var f: Dictionary = {"saved_state": GameState.to_dict(), "ok": false}
	var tree: SceneTree = _tree()
	var router: SceneRouterScript = SceneRouterScript.new()
	router.name = "TalkAfterRouter"
	router.fade_time = 0.01
	tree.root.add_child(router)
	var player: Node = PlayerScene.instantiate()
	player.get_mover().step_time = 0.02
	router.set_player(player)
	var ui: UIScript = UIScript.new()
	ui.name = "TalkAfterUI"
	tree.root.add_child(ui)
	var scene: Node = TestScene.instantiate()
	scene.auto_boot = true
	scene.router = router
	scene.ui = ui
	f["router"] = router
	f["ui"] = ui
	f["scene"] = scene
	f["main"] = scene  # EncounterFixture.dispose frees the "main" key
	tree.root.add_child(scene)
	var up: bool = await EncounterFixture.wait_until(self, func() -> bool: return scene.is_ready_to_play(), BOOT_BUDGET_S)
	assert_true(up, "the scene finished booting")
	var main: Node = scene.get_main()
	if main == null or scene.get_director() == null:
		return f
	var puppy: Node = main.get_puppy()
	puppy.auto_tick = false
	puppy.get_mover().step_time = 0.02
	var emma: Node = main.get_npc_director().get_npc("emma")
	if emma != null:
		emma.auto_tick = false
		emma.get_mover().step_time = 0.02
	f["director"] = scene.get_director()
	f["emma"] = emma
	f["player"] = player
	f["puppy"] = puppy
	f["ok"] = up and emma != null
	return f


func _end(f: Dictionary) -> void:
	await EncounterFixture.dispose(f)


## The player's own E: the faced cell, then the Interactable on it. Returns what the player targeted.
func _press_e(f: Dictionary) -> Node:
	return (f["player"] as Node).call("try_interact")


## The player stands beside Emma and faces her (the range and facing an E needs).
func _assert_faces_emma(f: Dictionary, label: String) -> void:
	var player_mover: Object = f["player"].call("get_mover")
	var emma_cell: Vector2i = f["emma"].get_mover().cell
	assert_eq(WorldGrid.manhattan(player_mover.cell, emma_cell), 1, label + ": the player is beside Emma")
	assert_eq(player_mover.cell + player_mover.facing, emma_cell, label + ": the player faces Emma")


## E opens a dialogue with Emma, then answers it (dismisses every line, picks `picks`).
func _assert_e_talks(f: Dictionary, label: String, picks: Array[String] = []) -> void:
	var ui: Node = f["ui"]
	_assert_faces_emma(f, label)
	assert_false(f["emma"].get_interactable().is_busy(), label + ": Emma's Interactable is not busy")
	var target: Node = _press_e(f)
	assert_eq(target, f["emma"].get_interactable(), label + ": E targeted Emma")
	assert_true(ui.is_dialogue_open(), label + ": E opened a dialogue")


func _drive_until_closed(f: Dictionary, picks: Array[String]) -> Array[String]:
	var ui: Node = f["ui"]
	return await EncounterFixture.drive_ui(self, ui, picks, func() -> bool: return not ui.is_dialogue_open() and not ui.is_choice_open())


# --- After a completed encounter ---------------------------------------------------------------------

func test_e_gives_her_normal_line_after_a_declined_encounter() -> void:
	var f: Dictionary = await _build()
	assert_true(f["ok"])
	var ui: Node = f["ui"]
	var c: Node = f["director"].get_controller()
	_assert_faces_emma(f, "start")
	assert_true(_press_e(f) == f["emma"].get_interactable(), "the first E targeted Emma")
	var left: Array[String] = await EncounterFixture.drive_ui(self, ui, [DECLINE] as Array[String],
			func() -> bool: return c.is_torn_down())
	assert_eq(left, [] as Array[String], "the decline was used")
	await EncounterFixture.wait_until(self, func() -> bool: return not ui.is_dialogue_open() and not f["emma"].get_interactable().is_busy(), 3.0)
	_assert_faces_emma(f, "after the decline")
	assert_false(f["emma"].get_interactable().is_busy(), "Emma's Interactable is free after the decline")
	assert_true(_press_e(f) == f["emma"].get_interactable(), "the second E targeted Emma")
	assert_true(ui.is_dialogue_open(), "the second E opened a dialogue")
	assert_eq(ui.get_current_line().get("text"), NORMAL_LINE, "her normal line")
	await _end(f)


# --- F8 during a conversation ------------------------------------------------------------------------

func test_f8_with_the_opening_menu_open_leaves_e_working() -> void:
	var f: Dictionary = await _build()
	assert_true(f["ok"])
	var scene: Node = f["scene"]
	var ui: Node = f["ui"]
	assert_true(_press_e(f) == f["emma"].get_interactable(), "E opened the conversation")
	await EncounterFixture.drive_ui(self, ui, [] as Array[String], func() -> bool: return ui.is_choice_open(), 4.0)
	assert_true(ui.is_choice_open(), "the opening menu is open")
	assert_true(await scene.restart_encounter(), "F8 restarted")
	# F8 closes the old conversation by itself (no key press): the menu, the lines and their lock are gone
	assert_true(await EncounterFixture.wait_until(self, func() -> bool:
		return not ui.is_dialogue_open() and not ui.is_choice_open(), 1.0), "the old conversation was closed")
	await EncounterFixture.wait_frames(self, 3)
	assert_eq(GameState.get_input_lock_reasons(), PackedStringArray(), "no lock after F8")
	assert_false(f["emma"].get_interactable().is_busy(), "Emma's Interactable is not stuck busy after F8")
	await EncounterFixture.wait_frames(self, 2)
	_assert_faces_emma(f, "after F8")
	assert_true(_press_e(f) == f["emma"].get_interactable(), "E targets Emma again")
	assert_true(ui.is_dialogue_open() or ui.is_choice_open(), "E opens the conversation again")
	await _end(f)


func test_f8_during_the_staging_walk_leaves_e_working() -> void:
	var f: Dictionary = await _build()
	assert_true(f["ok"])
	var scene: Node = f["scene"]
	var ui: Node = f["ui"]
	var c: Node = f["director"].get_controller()
	assert_true(_press_e(f) == f["emma"].get_interactable(), "E opened the conversation")
	await EncounterFixture.drive_ui(self, ui, [WATCH] as Array[String],
			func() -> bool: return c.is_busy() and f["emma"].is_controlled(), 4.0)
	assert_true(f["emma"].is_controlled(), "Emma is walking (staging)")
	assert_true(await scene.restart_encounter(), "F8 during the staging")
	await EncounterFixture.wait_frames(self, 4)
	assert_false(GameState.is_input_locked(), "no lock after F8")
	assert_false(f["emma"].is_controlled(), "Emma is free")
	assert_false(f["emma"].get_interactable().is_busy(), "Emma's Interactable is not stuck busy after F8")
	_assert_faces_emma(f, "after F8")
	assert_true(_press_e(f) == f["emma"].get_interactable(), "E targets Emma again")
	assert_true(ui.is_dialogue_open() or ui.is_choice_open(), "E opens the conversation again")
	await _end(f)


# --- Aborting an old conversation never touches a newer one ----------------------------------------------

const EncounterTalk := preload("res://scripts/encounter/encounter_talk.gd")
const CONVERSATION: String = "emma_cooper.conversation"


## Plays the encounter conversation un-awaited on `ui`. Returns {"holder", "done", "trail"}.
func _start_talk(ui: UIScript, db: Object) -> Dictionary:
	var talk: Dictionary = {"holder": {}, "done": false, "trail": [] as Array[String]}
	var run := func() -> void:
		talk["trail"] = await EncounterTalk.play(ui, db, CONVERSATION, null, talk["holder"])
		talk["done"] = true
	run.call()
	return talk


func _new_ui() -> UIScript:
	var ui: UIScript = UIScript.new()
	ui.name = "TalkAbortUI"
	_tree().root.add_child(ui)
	return ui


## Frames until `cond`, with a budget.
func _until(cond: Callable, budget_s: float = 4.0) -> bool:
	var deadline: int = Time.get_ticks_msec() + int(budget_s * 1000.0)
	while not cond.call() and Time.get_ticks_msec() < deadline:
		await _tree().process_frame
	return cond.call()


func test_aborting_a_talk_in_the_frame_its_menu_opened_never_touches_the_next_talk() -> void:
	# The owner's F8 then E in quick succession. The old talk's menu ignores presses in the frame it opened,
	# so its closing is retried a frame later, by which time a NEW talk is on the same UI.
	var saved: Dictionary = GameState.to_dict()
	var ui: UIScript = _new_ui()
	var db: Object = EncounterTalk.load_default_db()
	var old: Dictionary = _start_talk(ui, db)
	# dismiss the opening lines until the menu opens
	var opened: Callable = func() -> bool:
		if ui.is_choice_open():
			return true
		if ui.is_dialogue_open():
			ui.handle_action(&"interact")
			return ui.is_choice_open()  # opened by this very press, so in THIS frame
		return false
	assert_true(await _until(opened), "the old talk's menu opened")
	assert_eq(ui._choice_frame, Engine.get_process_frames(), "precondition: the menu opened in THIS frame (it ignores presses)")
	var old_options: PackedStringArray = ui.get_choice_options()
	# F8 then E in the same frame: the old talk aborts, a new one starts on the same UI
	EncounterTalk.abort(old["holder"])
	assert_true(old["done"], "the old talk returned at once")
	var fresh: Dictionary = _start_talk(ui, db)
	await EncounterFixture.wait_frames(self, 8)
	assert_false(fresh["done"], "the new talk was not ended by the old talk's closing")
	assert_true(ui.is_dialogue_open() or ui.is_choice_open(), "the new talk is on screen")
	# bring the new talk to its first menu, WITHOUT touching it more than a line dismissal
	assert_true(await _until(opened), "the new talk reaches its own menu")
	await EncounterFixture.wait_frames(self, 3)
	assert_true(ui.is_choice_open(), "the new menu stays open (the old closing did not answer it)")
	assert_eq(ui.get_choice_options(), old_options, "it is the opening menu")
	assert_eq(ui.get_choice_cursor(), 0, "the cursor was not moved")
	# answer it: the new talk plays out normally and reports exactly the decision made
	var left: Array[String] = await EncounterFixture.drive_ui(self, ui,
			["No thanks, let's give them space"] as Array[String], func() -> bool: return fresh["done"])
	assert_eq(left, [] as Array[String], "the decline was used on the NEW menu")
	assert_true(fresh["done"], "the new talk finished")
	var trail: Array[String] = fresh["trail"]
	assert_eq(trail[trail.size() - 1] if not trail.is_empty() else "", "decide_decline", "its last node is the decision made")
	assert_false(trail.has("ask_experience") or trail.has("ask_excited"), "no unintended question was picked for it")
	await EncounterFixture.wait_frames(self, 3)
	assert_false(ui.is_dialogue_open() or ui.is_choice_open(), "everything closed")
	assert_eq(GameState.get_input_lock_reasons(), PackedStringArray(), "no input lock is left behind")
	ui.free()
	GameState.new_game()
	GameState.from_dict(saved)


func test_aborting_a_talk_leaves_no_lock_and_no_dialogue() -> void:
	var saved: Dictionary = GameState.to_dict()
	var ui: UIScript = _new_ui()
	var db: Object = EncounterTalk.load_default_db()
	var talk: Dictionary = _start_talk(ui, db)
	assert_true(await _until(func() -> bool: return ui.is_dialogue_open()), "the talk opened")
	EncounterTalk.abort(talk["holder"])
	assert_true(talk["done"], "the talk returned at once")
	assert_true(await _until(func() -> bool: return not ui.is_dialogue_open() and not ui.is_choice_open()),
			"the old dialogue closed")
	assert_eq(GameState.get_input_lock_reasons(), PackedStringArray(), "no lock left")
	EncounterTalk.abort(talk["holder"])  # a second abort is a no-op
	ui.free()
	GameState.new_game()
	GameState.from_dict(saved)


# --- After a full greeting, through the real boot path ---------------------------------------------------

const Flow := preload("res://tests/encounter/encounter_flow.gd")


## What F8 (a teardown) must leave behind whatever the encounter was showing.
func _assert_clean_after_teardown(f: Dictionary, label: String) -> void:
	var ui: Node = f["ui"]
	assert_true(await EncounterFixture.wait_until(self, func() -> bool:
		return not ui.is_dialogue_open() and not ui.is_choice_open(), 2.0), label + ": the old dialogue or menu was closed")
	await EncounterFixture.wait_frames(self, 3)
	assert_eq(GameState.get_input_lock_reasons(), PackedStringArray(), label + ": no lock is left")
	assert_false(f["emma"].is_controlled(), label + ": Emma is free")
	assert_false(f["emma"].get_interactable().is_busy(), label + ": Emma's Interactable is free")


func test_teardown_with_a_checkpoint_menu_open_closes_it_and_leaves_no_lock() -> void:
	var s: Dictionary = await Flow.staged(self, {}, "curious", Flow.GREET)
	var f: Dictionary = s["f"]
	var c: EncounterController = s["c"]
	assert_true(await Flow.walk_toward(self, f, c), "a checkpoint menu opened")
	assert_true(f["ui"].is_choice_open(), "the menu is on screen")
	c.teardown("controller_freed")  # what F8 does
	await _assert_clean_after_teardown(f, "checkpoint menu")
	assert_false(GameState.is_encounter_completed(Flow.ID), "nothing was recorded for the aborted menu")
	await Flow.end(f, c)


func test_teardown_during_a_beat_line_closes_it_and_leaves_no_lock() -> void:
	var s: Dictionary = await Flow.staged(self, {}, "curious", Flow.GREET)
	var f: Dictionary = s["f"]
	var c: EncounterController = s["c"]
	assert_true(await Flow.walk_toward(self, f, c), "a checkpoint menu opened")
	assert_true(await Flow.pick(self, f, Flow.GIVE_ROOM), "Give them more room was picked")
	assert_true(await EncounterFixture.wait_until(self, func() -> bool: return f["ui"].is_dialogue_open(), 3.0),
			"Emma's line is on screen")
	c.teardown("controller_freed")
	await _assert_clean_after_teardown(f, "give-room line")
	assert_false(GameState.is_encounter_completed(Flow.ID), "nothing was recorded for the aborted beat")
	await Flow.end(f, c)


func test_the_dogs_emotes_get_a_readable_backing_only_while_the_encounter_runs() -> void:
	# Owner playtest 1: the bare white `!` over the cream fence row could not be read.
	var f: Dictionary = await EncounterFixture.build(self)
	assert_true(f["ok"], "fixture built")
	var c: Node = Flow.controller(self, f)
	for key: String in ["puppy", "cooper"]:
		var label: Label = f[key].get_node("Emote") as Label
		var box: StyleBox = label.get_theme_stylebox("normal")
		assert_true(box is StyleBoxFlat, key + ": the emote has a flat backing during the encounter")
		if box is StyleBoxFlat:
			assert_true((box as StyleBoxFlat).bg_color.a >= 0.8, key + ": the backing is nearly opaque")
			assert_true((box as StyleBoxFlat).bg_color.get_luminance() < 0.15, key + ": the backing is dark")
	c.teardown("cancelled")
	for key: String in ["puppy", "cooper"]:
		var label: Label = f[key].get_node("Emote") as Label
		assert_false(label.has_theme_stylebox_override("normal"), key + ": the dog scene's own look is back after the encounter")
	await Flow.end(f, c)


func test_e_gives_her_normal_line_after_a_positive_greeting() -> void:
	var opts: Dictionary = {"keep_main_director": true, "dogs_tick": true}
	opts.merge(Flow.OPEN, true)
	var f: Dictionary = await EncounterFixture.build(self, opts)
	assert_true(f["ok"], "fixture built")
	var d: Node = (f["main"] as Node).get_encounter_director()
	var c: Node = d.get_controller()
	assert_true(c != null, "the boot path built the encounter")
	EncounterFixture.press_e(f)
	var left: Array[String] = await EncounterFixture.drive_ui(self, f["ui"], [Flow.GREET] as Array[String],
			Flow.phase_is(c, "GREETING"), Flow.BUDGET_S)
	assert_eq(left, [] as Array[String], "the greeting was picked")
	await Flow.greet_to_contact(self, f, c)
	assert_eq(GameState.get_encounter(Flow.ID).get("outcome"), "POSITIVE_GREETING", "greeted")
	await EncounterFixture.wait_until(self, func() -> bool:
		return not GameState.is_input_locked() and not f["ui"].is_dialogue_open(), 4.0)
	assert_false(f["emma"].get_interactable().is_busy(), "Emma's Interactable is free")
	assert_false(f["emma"].has_talk_override(), "no override left")
	var emma_cell: Vector2i = f["emma"].get_mover().cell
	var pm: Object = f["player"].get_mover()
	await EncounterFixture.settle(f)
	f["puppy"].follow.reset()
	for side: Vector2i in [Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN, Vector2i.RIGHT]:
		if pm.place(emma_cell + side, -side):
			break
	f["puppy"].follow.place_near_leader()
	assert_eq(pm.cell + pm.facing, emma_cell, "the player faces Emma from beside her")
	var target: Node = f["player"].call("try_interact")
	assert_eq(target, f["emma"].get_interactable(), "E targeted Emma")
	assert_true(f["ui"].is_dialogue_open(), "E opened a dialogue after the greeting")
	assert_eq(f["ui"].get_current_line().get("text"), NORMAL_LINE, "her normal placeholder line")
	await Flow.end(f)

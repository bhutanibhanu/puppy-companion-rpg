## home-actions T6: the leash action on the PRODUCTION data and the REAL driver (`home_instant = false`, the sequence clock 4 times faster than production,
## steps and motions real). Order: the ask line, the hook shows empty, the puppy comes beside the player, a temporary preview of the leash line shows, THEN
## the guarded commit (day1.has_leash, Leash.attach(), home.leash.result) and only then the text-only result. Interrupted before the clip: nothing written, the
## hook hangs again. Leash first while the opening holds the puppy: the run borrows that hold and the puppy stays held. Leash last: the goal line plays once.
extends "res://tests/test_case.gd"

const Env := preload("res://tests/opening/opening_env.gd")
const Main := preload("res://scripts/core/main.gd")
const HomeActions := preload("res://scripts/menus/home_actions.gd")
const HomeProps := preload("res://scripts/menus/home_props.gd")
const HomeSequences := preload("res://scripts/menus/home_sequences.gd")
const DialogueDB := preload("res://scripts/dialogue/dialogue_db.gd")
const DogController := preload("res://scripts/puppy/dog_controller.gd")
const Leash := preload("res://scripts/puppy/leash.gd")

const NO_LOCKS: PackedStringArray = []
const LEASH_FRONT: Vector2i = Vector2i(7, 8)
const BOWL_FRONT: Vector2i = Vector2i(10, 2)
const WATCH_MS: int = 15000
const SCALE: float = 4.0
const HAS_LEASH: String = "day1.has_leash"


func _quick(env: Env) -> bool:
	env.home_instant = false
	env.home_tick_scale = SCALE
	return await env.boot(func(m: Main) -> void: m.start_mode = Main.StartMode.QUICK)


func _to_the_hook(env: Env) -> void:
	var arrived: bool = await env.walk_to(LEASH_FRONT)
	if not arrived:
		arrived = await env.walk_to(LEASH_FRONT)  # the first test of a process pays the cold-start frames
	assert_true(arrived, "walked to the hook")
	await env.turn_toward(Vector2i.DOWN)


## E on the hook and the acknowledgement line; the run starts when that dialogue ends.
func _ask(env: Env) -> void:
	await env.press(KEY_E)
	var guard: int = 0
	while (env.ui.is_dialogue_open() or env.ui.is_choice_open()) and guard < 12:
		await env.press(KEY_1 if env.ui.is_choice_open() else KEY_E)
		guard += 1
	await env.frames(1)


## Watches the run until it leaves ACTING. Records what the player could see and what had been written at each frame.
func _watch(env: Env, actions: HomeActions) -> Dictionary:
	var probe := HomeProps.new()
	assert_true(probe.bind(env.router.get_world()), "the hook props bind")
	var dog: DogController = env.puppy()
	var out: Dictionary = {"hook_taken_seen": false, "preview_frames": 0, "attached_while_acting": false, "collected_while_acting": false,
			"preview_before_taken": false, "ok": false}
	var deadline: int = Time.get_ticks_msec() + WATCH_MS
	while actions.get_phase() == HomeActions.ACTING and Time.get_ticks_msec() < deadline:
		await env.frames(1)
		if actions.get_phase() != HomeActions.ACTING:
			break  # the commit ran in this frame: what follows belongs to the commit boundary, not to the shown sequence
		if probe.is_hook_taken():
			out["hook_taken_seen"] = true
		if dog.is_leash_line_visible():
			out["preview_frames"] = int(out["preview_frames"]) + 1
			if not probe.is_hook_taken():
				out["preview_before_taken"] = true
		if Leash.is_attached():
			out["attached_while_acting"] = true
		if GameState.get_flag(HAS_LEASH, false) == true:
			out["collected_while_acting"] = true
	out["ok"] = actions.get_phase() != HomeActions.ACTING
	out["phase"] = actions.get_phase()
	out["preview_at_commit"] = dog.is_leash_line_visible()
	out["attached_at_commit"] = Leash.is_attached()
	out["hook_taken_at_end"] = probe.is_hook_taken()
	out["dog_cell"] = dog.get_mover().cell
	out["player_cell"] = env.player_cell()
	return out


func _finish(env: Env) -> PackedStringArray:
	var shown: PackedStringArray = []
	await env.finish_home_action(shown)
	await env.frames(2)
	return shown


func _beside(a: Vector2i, b: Vector2i) -> bool:
	return absi(a.x - b.x) + absi(a.y - b.y) == 1


# --- QUICK: the order of the beats ----------------------------------------------------------------------------

func test_quick_the_hook_empties_the_puppy_comes_the_preview_shows_then_the_commit_attaches() -> void:
	var env := Env.new()
	assert_true(await _quick(env), "QUICK booted")
	var actions: HomeActions = env.main.get_home_actions()
	var puppy: DogController = env.puppy()
	await _to_the_hook(env)
	assert_false(Leash.is_attached())
	await _ask(env)
	assert_eq(actions.get_phase(), HomeActions.ACTING)
	assert_eq(GameState.get_flag(HAS_LEASH), null, "nothing is collected by the ask")
	var w: Dictionary = await _watch(env, actions)
	assert_true(w["ok"], "the run left ACTING in time")
	assert_true(w["hook_taken_seen"], "the hook was shown empty")
	assert_true(int(w["preview_frames"]) >= 3, "the preview line showed for several frames (%d)" % int(w["preview_frames"]))
	assert_false(w["preview_before_taken"], "never before the hook was empty")
	assert_false(w["attached_while_acting"], "nothing is attached while the sequence is shown")
	assert_false(w["collected_while_acting"], "nothing is collected while the sequence is shown")
	assert_true(_beside(w["dog_cell"], w["player_cell"]), "the puppy stands beside the player")
	# At the commit boundary: attached and collected, the fact published, the preview gone BEFORE the result text.
	assert_true(w["attached_at_commit"], "the commit attached the leash")
	assert_false(w["preview_at_commit"], "the preview ended before the result text (indoors the attached line is not drawn)")
	assert_eq(GameState.get_flag(HAS_LEASH), true)
	assert_eq(GameState.get_flag("home.leash.result"), "clipped")
	assert_eq(typeof(GameState.get_flag(Leash.FLAG)), TYPE_BOOL, "written by Leash.attach()")
	var shown: PackedStringArray = await _finish(env)
	assert_true(shown.size() >= 1 and "clip the leash onto" in shown[0], "the result text says it was clipped: %s" % [shown])
	assert_eq(actions.get_last_driver_kind(), "real")
	assert_eq(actions.get_last_outcome(), "committed")
	assert_true(w["hook_taken_at_end"], "the hook stays empty")
	assert_false(puppy.is_held(), "QUICK: the hold was released")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	# The result text was shown once: a second E is the already-clipped line, starts no run and changes nothing.
	var started: int = actions.get_started_count()
	var before: Dictionary = GameState.to_dict()
	var again: PackedStringArray = await env.talk(1)
	assert_true(again.size() >= 1 and "already clipped on" in again[0], "the repeat visit: %s" % [again])
	assert_eq(actions.get_started_count(), started, "no second run")
	assert_eq(GameState.to_dict(), before, "nothing replays")
	# Re-entering the house later derives the hook from the collected flag (a fresh world would show it hanging).
	var probe := HomeProps.new()
	assert_true(probe.bind(env.router.get_world()))
	probe.set_hook_taken(false)
	Events.scene_changed.emit("house")
	assert_true(probe.is_hook_taken(), "entering the house shows the hook empty while the leash is collected")
	await env.free_all()


func test_a_run_interrupted_before_the_clip_restores_the_hook_and_writes_nothing() -> void:
	var env := Env.new()
	assert_true(await _quick(env), "QUICK booted")
	var actions: HomeActions = env.main.get_home_actions()
	await _to_the_hook(env)
	var probe := HomeProps.new()
	assert_true(probe.bind(env.router.get_world()))
	await _ask(env)
	assert_eq(actions.get_phase(), HomeActions.ACTING)
	assert_true(await env.wait_until(func() -> bool: return probe.is_hook_taken()), "the hook was shown empty")
	var flags: Dictionary = GameState.flags.duplicate(true)
	flags.erase("home.request")
	actions.reset()  # a new session / a reset arrives mid-run
	assert_eq(actions.get_phase(), HomeActions.IDLE)
	assert_false(probe.is_hook_taken(), "the hook hangs again")
	assert_false(Leash.is_attached(), "nothing attached")
	assert_eq(GameState.get_flag(HAS_LEASH), null, "nothing collected")
	assert_eq(GameState.get_flag("home.leash.result"), null, "no fact")
	var after: Dictionary = GameState.flags.duplicate(true)
	after.erase("home.request")
	assert_eq(after, flags, "no flag changed")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	assert_false(env.puppy().is_leash_line_visible(), "no preview left")
	await env.free_all()


# --- MENU: the opening holds the puppy ------------------------------------------------------------------------

func test_menu_leash_first_borrows_the_openings_hold_and_gives_it_back() -> void:
	var env := Env.new()
	env.home_instant = false
	env.home_tick_scale = SCALE
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"], "the game started")
	var actions: HomeActions = env.main.get_home_actions()
	var opening: Node = env.main.get_opening()
	var puppy: DogController = env.puppy()
	assert_true(opening.is_holding_puppy() and puppy.is_held(), "the opening holds the puppy (the meeting is pending)")
	await _to_the_hook(env)
	await _ask(env)
	var w: Dictionary = await _watch(env, actions)
	assert_true(w["ok"])
	assert_true(_beside(w["dog_cell"], w["player_cell"]), "the held puppy walked beside the player")
	assert_true(w["attached_at_commit"] and not w["attached_while_acting"])
	await _finish(env)
	assert_eq(actions.get_last_outcome(), "committed")
	assert_eq(GameState.get_flag(HAS_LEASH), true)
	assert_true(Leash.is_attached())
	assert_eq(GameState.get_flag("day1.met_puppy"), null, "the leash is not the meeting")
	assert_true(puppy.is_held() and opening.is_holding_puppy(), "the meeting is still pending and the opening still holds the puppy")
	assert_eq(GameState.get_flag("opening.goal_given"), null, "no goal line yet")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	await env.free_all()


## Meeting, breakfast, then the leash LAST: the goal line plays once, after the attachment, as before the lane.
func test_menu_leash_last_plays_the_goal_line_once_after_the_attachment() -> void:
	var env := Env.new()
	env.home_instant = false
	env.home_tick_scale = SCALE
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"])
	var arrived: bool = await env.walk_to(Vector2i(7, 5))
	if not arrived:
		arrived = await env.walk_to(Vector2i(7, 5))
	assert_true(arrived, "walked to the puppy")
	await env.turn_toward(Vector2i.RIGHT)
	await env.talk(2)
	assert_eq(GameState.get_flag("day1.met_puppy"), true, "met")
	assert_true(await env.walk_to(BOWL_FRONT), "walked to the bowl")
	await env.turn_toward(Vector2i.UP)
	await env.talk(1)
	assert_eq(GameState.get_flag("day1.fed_puppy"), true, "fed")
	assert_false(Leash.is_attached())
	assert_eq(GameState.get_flag("opening.goal_given"), null)
	assert_true(await env.walk_to(LEASH_FRONT), "walked to the hook")
	await env.turn_toward(Vector2i.DOWN)
	var lines: PackedStringArray = await env.talk(1)
	assert_true(Leash.is_attached(), "attached")
	assert_eq(GameState.get_flag("opening.goal_given"), true, "the goal line was given")
	var parks: int = 0
	var clip_at: int = -1
	var goal_at: int = -1
	for i: int in lines.size():
		if "clip the leash onto" in lines[i]:
			clip_at = i
		if "park" in lines[i]:
			parks += 1
			goal_at = i
	assert_true(clip_at >= 0 and goal_at > clip_at, "the goal line comes after the clip-on result: %s" % [lines])
	assert_eq(parks, 1, "once")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	await env.free_all()


# --- the data --------------------------------------------------------------------------------------------------

func test_the_leash_sequence_and_dialogues_agree_for_every_variant() -> void:
	var seqs := HomeSequences.new()
	assert_true(seqs.load_file(), str(seqs.get_errors()))
	var db: DialogueDB = DialogueDB.load_default()
	assert_eq(db.get_errors(), PackedStringArray())
	assert_eq(seqs.validate_against(db), PackedStringArray())
	var rec: Dictionary = seqs.get_sequence("leash")
	assert_eq(rec["ask"], "house.leash")
	assert_eq(rec["result"], "house.leash_clipped")
	assert_eq(rec["done_flag"], HAS_LEASH)
	var shapes: Dictionary = {}
	for temperament: String in ["default", "curious", "cautious", "playful"]:
		var variant: Dictionary = seqs.variant_for("leash", temperament)
		assert_eq(variant["facts"], {"home.leash.result": "clipped"}, "%s: the fact the commit publishes" % temperament)
		var ops: PackedStringArray = []
		for step: Dictionary in variant["steps"]:
			ops.append("%s:%s" % [step["op"], step.get("kind", step.get("state", step.get("to", step.get("toward", ""))))])
		assert_true("prop:taken" in ops and "preview:" in ops, "%s: the hook empties and the preview shows" % temperament)
		assert_true(ops.find("prop:taken") < ops.find("preview:"), "%s: the hook before the preview" % temperament)
		shapes[",".join(ops)] = temperament
	assert_eq(shapes.size(), 4, "four different sequences")

## puppy-m2 T16: encounter suspension against the REAL encounter, with the puppy UNHELD (design.md §4.1a, owner
## correction C1). The encounter does not hold the puppy while it is observing or greeting, and the player keeps
## walking, so "held" and "locked" are not safe tests for "the encounter owns this". These tests stage the real
## EncounterController on the real neighborhood through the shared encounter fixture (read-only:
## tests/encounter/encounter_fixture.gd and encounter_flow.gd) and prove, with the puppy placed, following and
## not held, that every behavior of this lane is suspended: the walking Energy drain, the needs conditions (no
## stay-close override, no lie down), the kneel (no stat, no cooldown, no toast), the recognition emote, the
## discovery reaction and play_homecoming(). Each suspended case is non-vacuous: the same inputs are replayed
## when the encounter has ended (or the probe says "not active") and the behavior then acts.
##
## Acceptance line (progress.md T16) -> test:
##   observing phase, puppy unheld, every behavior suspended -> test_observing_phase_suspends_then_resumes
##   greeting phase, same, plus an investigation in flight   -> test_greeting_phase_cancels_an_investigation_in_flight
##   resume with no catch-up                                  -> both of the above (after Flow.finish) and
##                                                               test_probe_resume_has_no_catch_up
##   the outcome stats apply exactly once, unaltered          -> both of the above (_check_outcome_once)
##   the same cases through the injected encounter_probe      -> test_probe_*
## Cost: the encounter fixture is expensive, so it is built twice (observing, greeting) and each build serves
## every assertion of its test. The puppy of the real fixture is ticked by hand (auto_tick off) and the dog's
## UI is a recorder so a kneel toast is observable. GameState is restored by EncounterFixture.dispose (real)
## or from a saved copy (plain). Every await has a frame or time budget (the flow helpers').
extends "res://tests/test_case.gd"

const DogController := preload("res://scripts/puppy/dog_controller.gd")
const DogScene := preload("res://scenes/actors/dog/dog.tscn")
const PuppyState := preload("res://scripts/core/puppy_state.gd")
const PuppyBrain := preload("res://scripts/puppy/puppy_brain.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const Interactable := preload("res://scripts/core/interactable.gd")
const NpcMemory := preload("res://scripts/npc/npc_memory.gd")
const NeedsData := preload("res://scripts/puppy/needs_data.gd")
const EncounterFixture := preload("res://tests/encounter/encounter_fixture.gd")
const Flow := preload("res://tests/encounter/encounter_flow.gd")

const BOUNDS: Rect2i = Rect2i(0, 0, 12, 8)
const LEADER_CELL: Vector2i = Vector2i(5, 3)
const DOG_CELL: Vector2i = Vector2i(4, 3)
const R: Vector2i = Vector2i.RIGHT
const EPS: float = 0.000001
const TUNING_PATH: String = "res://data/encounters/emma_cooper/tuning.json"
const MET_FLAG: String = "day1.met_puppy"
const SPOT_ID: String = "neighborhood.t16_spot"
const OUTDOORS: String = "neighborhood"


## The kneel's UI: only toast() is called on it by the dog.
class FakeUI extends Node:
	var toasts: Array[String] = []

	func toast(text: String, _secs: float = 2.0) -> void:
		toasts.append(text)


class FakePlayer extends Node2D:
	func get_mover() -> Node:
		return get_node("GridMover")


class FakeWorld extends Node:
	var grid: WorldGrid = null

	func get_grid() -> WorldGrid:
		return grid

	func get_marker_cells(_marker: String) -> Array[Vector2i]:
		return []


class FakeRouter extends Node:
	var world: Node = null
	var player: Node = null

	func add_persistent_actor(_actor: Node) -> void:
		pass

	func remove_persistent_actor(_actor: Node) -> void:
		pass

	func get_world() -> Node:
		return world

	func get_player() -> Node:
		return player

	func is_transitioning() -> bool:
		return false

	func get_current_scene_id() -> String:
		return OUTDOORS


## A discovery target: an id and one cell.
class FakeSpot extends Node:
	var interaction_id: String = SPOT_ID
	var cells: Array[Vector2i] = []


## A person: an NPC id and a real GridMover, nothing else (what the recognition scan reads).
class FakeNpc extends Node2D:
	var npc_id: String = ""

	func get_npc_id() -> String:
		return npc_id

	func get_mover() -> Node:
		return get_node("GridMover")


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


# --- Contexts ------------------------------------------------------------------------------------------

## The context of the real fixture: the puppy is the real Main's puppy on GameState.puppy.
func _real_ctx(f: Dictionary) -> Dictionary:
	var dog: DogController = f["puppy"]
	dog.auto_tick = false  # ticked by hand from here on
	var ui := FakeUI.new()
	_tree().root.add_child(ui)
	dog.ui = ui
	return {"dog": dog, "stats": GameState.puppy, "grid": f["grid"], "actors": dog.get_parent(),
			"leader": f["player_mover"], "router": f["router"], "ui": ui, "nodes": [ui]}


## A plain dog on a small grid with a fake router: the encounter is whatever `active[0]` says.
func _plain_ctx(active: Array) -> Dictionary:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var world := FakeWorld.new()
	world.grid = grid
	var actors := Node.new()
	actors.name = "Actors"
	world.add_child(actors)
	_tree().root.add_child(world)
	var router := FakeRouter.new()
	router.world = world
	_tree().root.add_child(router)
	var leader := FakePlayer.new()
	var mover: GridMover = GridMover.new()
	mover.name = "GridMover"
	mover.step_time = 0.02
	leader.add_child(mover)
	actors.add_child(leader)
	assert_true(mover.setup(grid, LEADER_CELL, R), "plain: leader set up")
	router.player = leader
	var stats: PuppyState = PuppyState.from_balance()
	stats.set_stat("energy", 100.0)
	stats.temperament_id = "curious"
	var ui := FakeUI.new()
	_tree().root.add_child(ui)
	var dog: DogController = DogScene.instantiate()
	dog.auto_tick = false
	dog.state = stats
	dog.ui = ui
	dog.encounter_probe = func() -> bool: return active[0]
	dog.get_mover().step_time = 0.02
	actors.add_child(dog)
	assert_true(dog.setup_follow(mover, grid, DOG_CELL, R), "plain: dog set up")
	dog.attach_to_player(router)
	return {"dog": dog, "stats": stats, "grid": grid, "actors": actors, "leader": mover, "router": router,
			"ui": ui, "nodes": [world, router, ui], "saved": GameState.to_dict()}


func _free_plain(ctx: Dictionary) -> void:
	(ctx["dog"] as DogController)._router = null
	for node: Node in ctx["nodes"]:
		if is_instance_valid(node):
			node.free()
	GameState.new_game()
	GameState.from_dict(ctx["saved"])


# --- Small helpers -------------------------------------------------------------------------------------

func _near(actual: float, expected: float, msg: String) -> void:
	assert_true(absf(actual - expected) < EPS, "%s (got %s, expected %s)" % [msg, actual, expected])


func _cost() -> float:
	return float(NeedsData.load_default().get_energy("walk_cost_per_step"))


func _press() -> InputEventAction:
	var event := InputEventAction.new()
	event.action = &"interact"
	event.pressed = true
	return event


func _stats_of(stats: PuppyState) -> Dictionary:
	var out: Dictionary = {}
	for stat: String in Flow.STATS:
		out[stat] = stats.get_stat(stat)
	return out


func _put_stats(stats: PuppyState, values: Dictionary) -> void:
	for stat: String in values:
		stats.set_stat(stat, float(values[stat]))


## What the player could see or the puppy's state could show now: any behavior of this lane that fired changes it.
func _snap(ctx: Dictionary) -> Dictionary:
	var dog: DogController = ctx["dog"]
	return {"stats": (ctx["stats"] as PuppyState).to_dict(), "held": dog.is_held(), "state": dog.get_state(),
			"emote": dog.brain.get_emote_kind(), "text": dog.get_emote_text(), "facing": dog.get_mover().facing,
			"cell": dog.get_mover().cell, "pose": dog.get_pose(), "activity": dog.brain.get_activity(),
			"owner": dog._hold_owner, "kneel_cd": dog.get_kneel_cooldown(), "toasts": (ctx["ui"] as FakeUI).toasts.size()}


## Lets a running reaction run out without scanning (the recognition countdown is parked).
func _calm(ctx: Dictionary) -> void:
	var dog: DogController = ctx["dog"]
	dog._recog_cd = 100000.0
	for i: int in 10:
		if dog.get_state() != PuppyBrain.State.REACT and dog.brain.get_emote_kind().is_empty():
			break
		dog.tick(0.5)


## One recognition scan now, without advancing time.
func _scan(dog: DogController) -> void:
	dog._recog_cd = 0.0
	dog.tick(0.0)


## A free cell 1 to 2 cells (Manhattan) from `origin`, or NO_CELL.
func _free_cell_near(ctx: Dictionary, origin: Vector2i) -> Vector2i:
	var grid: WorldGrid = ctx["grid"]
	var leader: GridMover = ctx["leader"]
	for offset: Vector2i in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(1, 1),
			Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1), Vector2i(0, 2), Vector2i(0, -2), Vector2i(2, 0)]:
		var cell: Vector2i = origin + offset
		if grid.in_bounds(cell) and not grid.is_blocked(cell) and cell != leader.cell \
				and cell != (ctx["dog"] as DogController).get_mover().cell:
			return cell
	return WorldGrid.NO_CELL


func _person(ctx: Dictionary, npc_id: String) -> FakeNpc:
	var dog: DogController = ctx["dog"]
	var cell: Vector2i = _free_cell_near(ctx, dog.get_mover().cell)
	assert_true(cell != WorldGrid.NO_CELL, "a free cell for %s near the puppy" % npc_id)
	var npc := FakeNpc.new()
	npc.npc_id = npc_id
	var mover: GridMover = GridMover.new()
	mover.name = "GridMover"
	npc.add_child(mover)
	(ctx["actors"] as Node).add_child(npc)
	assert_true(mover.setup(ctx["grid"], cell, R), "%s set up" % npc_id)
	return npc


func _spot(ctx: Dictionary) -> FakeSpot:
	var dog: DogController = ctx["dog"]
	var spot := FakeSpot.new()
	spot.cells = [dog.get_mover().cell + Vector2i(0, 1)] as Array[Vector2i]
	spot.add_to_group(DogController.DISCOVERY_GROUP)
	_tree().root.add_child(spot)
	return spot


## `record` knows `subject` as `level` (raise-only: a repeat call is a no-op that returns false).
func _know(record: String, subject: String, level: String) -> void:
	var memory: NpcMemory = NpcMemory.new()
	memory.raise_familiarity(record, subject, level)
	assert_eq(memory.get_familiarity(record, subject), level, "%s knows %s as %s" % [record, subject, level])


## The player faces no prop, NPC or door, so the kneel's facing priority is not what keeps E quiet.
func _facing_nothing(ctx: Dictionary) -> bool:
	var leader: GridMover = ctx["leader"]
	return Interactable.find_at(Interactable.world_of(leader), leader.cell + leader.facing) == null


## The kneel's own gates are open except the encounter (so a silent E is the encounter's doing).
func _assert_kneel_gates_open_but_encounter(ctx: Dictionary, tag: String) -> void:
	var dog: DogController = ctx["dog"]
	var leader: GridMover = ctx["leader"]
	assert_true(GameState.get_flag(MET_FLAG, false), tag + "met_puppy is set")
	assert_false(GameState.is_input_locked(), tag + "no input lock")
	assert_false(dog.is_held(), tag + "the puppy is not held")
	assert_true(dog.follow.is_follower_placed(), tag + "the puppy is placed")
	assert_false(leader.is_moving(), tag + "the player stands still")
	assert_true(WorldGrid.manhattan(dog.get_mover().cell, leader.cell) <= 2, tag + "the puppy is in kneel range")
	assert_true(_facing_nothing(ctx), tag + "the player faces nothing")


## The puppy a cell or two from the player, free to kneel to (used after the encounter, which may leave it elsewhere).
func _bring_close(ctx: Dictionary) -> void:
	var dog: DogController = ctx["dog"]
	var leader: GridMover = ctx["leader"]
	if WorldGrid.manhattan(dog.get_mover().cell, leader.cell) <= 2:
		return
	var cell: Vector2i = _free_cell_near(ctx, leader.cell)
	assert_true(cell != WorldGrid.NO_CELL and dog.get_mover().place(cell), "the puppy placed beside the player")
	dog.follow.reset()


# --- The suspended case: the same inputs, with the encounter answering "active" -----------------------------

## Every behavior of this lane does nothing. The dog must be placed, following and NOT held (the encounter does
## not hold it in these phases). The stats it started with are restored before returning.
func _assert_suspended(ctx: Dictionary, tag: String) -> void:
	var dog: DogController = ctx["dog"]
	var stats: PuppyState = ctx["stats"]
	var router: Node = ctx["router"]
	var start_stats: Dictionary = _stats_of(stats)
	assert_true(dog._encounter_active(), tag + "the puppy's probe says the encounter is active")
	assert_false(dog.is_held(), tag + "the puppy is NOT held")
	assert_true(dog.follow.is_follower_placed(), tag + "the puppy is placed and following")
	assert_eq(router.call("get_current_scene_id"), OUTDOORS, tag + "outdoors, where the walk costs Energy")
	assert_false(dog.npc_mode, tag + "the player's own puppy")

	# (1) Walking Energy: five player_moved signals charge nothing.
	var energy: float = stats.energy
	for i: int in 5:
		Events.player_moved.emit((ctx["leader"] as GridMover).cell)
	assert_eq(stats.energy, energy, tag + "player_moved charged no Energy")
	assert_eq(_stats_of(stats), start_stats, tag + "no stat moved")

	# (4) Recognition: Emma and a person next to the puppy are comfortable, calm puppy, no emote.
	_calm(ctx)
	assert_false(dog.get_state() == PuppyBrain.State.REACT, tag + "calm before the scan: not reacting")
	assert_eq(dog.brain.get_emote_kind(), "", tag + "calm before the scan: no emote")
	assert_eq(dog.get_pose(), "stand", tag + "calm before the scan: standing")
	_know("emma", "emma", "comfortable")
	var person: FakeNpc = _person(ctx, "tess")
	_know("tess", "tess", "comfortable")
	var before: Dictionary = _snap(ctx)
	_scan(dog)
	assert_true(dog._recog.is_empty(), tag + "nothing was recognized")
	assert_eq(_snap(ctx), before, tag + "the scan showed nothing")
	person.free()

	# (5) Discovery: a discovery in range, E on it (the interaction signal): no reaction, no hold, no flag.
	var spot: FakeSpot = _spot(ctx)
	var disc_before: Dictionary = _snap(ctx)
	Events.interaction_requested.emit(spot)
	assert_eq(_snap(ctx), disc_before, tag + "the discovery changed nothing the player could see")
	assert_false(dog._discovery_busy, tag + "no investigation started")
	assert_false(GameState.get_flag("puppy.discovered." + SPOT_ID, false), tag + "no discovery flag")
	spot.free()

	# (6) Homecoming.
	var home_before: Dictionary = _snap(ctx)
	assert_eq(dog.play_homecoming(), "", tag + "play_homecoming returns the empty string")
	assert_eq(_snap(ctx), home_before, tag + "play_homecoming changed nothing")
	assert_false(dog._home_busy, tag + "no homecoming walk")

	# (2) Needs conditions: a stressed AND tired puppy shows neither a stay-close override nor a lie down.
	stats.set_stat("stress", 80.0)
	stats.set_stat("energy", 10.0)
	for i: int in 12:  # 3 s of idle, past the 2.5 s lie-down delay
		dog.tick(0.25)
	assert_false(dog.brain.is_stressed(), tag + "stress 80 does not make the brain stressed")
	assert_false(dog.brain.is_tired(), tag + "energy 10 does not make the brain tired")
	assert_eq(dog._levels, {"stressed": false, "tired": false}, tag + "the levels stay reset")
	assert_eq(dog.get_pose(), "stand", tag + "the pose stays stand")
	assert_false(dog.brain.get_activity() in ["stay_close", "lie_down"], tag + "no stay-close or lie-down activity")

	# (3) Kneel (stress is high, so a kneel would visibly act): E and kneel() are silent, nothing is spent.
	GameState.set_flag(MET_FLAG, true)
	_assert_kneel_gates_open_but_encounter(ctx, tag + "kneel gates: ")
	var kneel_before: Dictionary = _snap(ctx)
	var stress: float = stats.stress
	assert_false(dog._on_interact_event(_press()), tag + "E is not handled by the kneel")
	assert_false(dog.kneel(), tag + "kneel() is false")
	assert_false(dog._on_interact_event(_press()), tag + "a second E is silent too (no cooldown feedback)")
	assert_eq(stats.stress, stress, tag + "no Stress relief")
	assert_eq(dog.get_kneel_cooldown(), 0.0, tag + "no cooldown spent")
	assert_eq((ctx["ui"] as FakeUI).toasts.size(), 0, tag + "no toast")
	assert_eq(_snap(ctx).get("emote"), kneel_before["emote"], tag + "no kneel emote")
	assert_eq(_snap(ctx).get("held"), false, tag + "still not held")

	_put_stats(stats, start_stats)
	dog.tick(0.0)  # the conditions follow the restored stats
	assert_eq(dog._levels, {"stressed": false, "tired": false}, tag + "levels still off")


# --- The resumed case: the same inputs, the encounter gone --------------------------------------------------

## Every behavior acts again, with no catch-up from the suspended time. The dog is left released and calm.
func _assert_resumed(ctx: Dictionary, tag: String) -> void:
	var dog: DogController = ctx["dog"]
	var stats: PuppyState = ctx["stats"]
	var calm_stats: Dictionary = _stats_of(stats)
	assert_false(dog._encounter_active(), tag + "the encounter is over")
	assert_false(dog.is_held(), tag + "the puppy is released")
	assert_true(dog.follow.is_follower_placed(), tag + "the puppy follows again")
	_bring_close(ctx)

	# Energy: time passing charges nothing (nothing queued), new steps charge once each.
	var energy: float = stats.energy
	for i: int in 3:
		dog.tick(1.0)
	assert_eq(stats.energy, energy, tag + "no catch-up from ticks")
	for i: int in 3:
		Events.player_moved.emit((ctx["leader"] as GridMover).cell)
	_near(stats.energy, energy - 3.0 * _cost(), tag + "only the three new steps are charged")
	stats.set_stat("energy", energy)

	# Recognition: the same comfortable person now draws a `happy`.
	_calm(ctx)
	assert_eq(dog.get_pose(), "stand", tag + "standing before the scan")
	var person: FakeNpc = _person(ctx, "tess")
	_know("tess", "tess", "comfortable")
	_scan(dog)
	assert_eq(dog.brain.get_emote_kind(), "happy", tag + "recognition shows happy")
	assert_true(dog._recog.has("tess"), tag + "the person is recorded as recognized")
	person.free()

	# Discovery: the reaction and an investigation (the puppy goes: Confidence 50, calm).
	_calm(ctx)
	var spot: FakeSpot = _spot(ctx)
	Events.interaction_requested.emit(spot)
	assert_true(dog._discovery_busy, tag + "an investigation started")
	assert_true(dog.is_held(), tag + "the investigation holds the puppy")
	assert_eq(dog._hold_owner, "discovery", tag + "this lane owns that hold")
	spot.free()
	assert_true(dog.release(), tag + "released again")
	assert_false(dog._discovery_busy, tag + "the investigation record is gone")
	assert_false(GameState.get_flag("puppy.discovered." + SPOT_ID, false), tag + "no reward without the sniff")

	# Conditions: stress 80 and energy 10 show on the next tick.
	stats.set_stat("stress", 80.0)
	stats.set_stat("energy", 10.0)
	dog.tick(0.25)
	assert_true(dog.brain.is_stressed(), tag + "stressed shows")
	assert_true(dog.brain.is_tired(), tag + "tired shows")

	# Kneel: relieves the stress, spends the cooldown, one toast.
	GameState.set_flag(MET_FLAG, true)
	_calm(ctx)
	_bring_close(ctx)
	_assert_kneel_gates_open_but_encounter(ctx, tag + "kneel gates: ")
	var stress: float = stats.stress
	assert_true(dog._on_interact_event(_press()), tag + "E kneels")
	assert_true(stats.stress < stress, tag + "the kneel lowered Stress")
	assert_true(dog.get_kneel_cooldown() > 0.0, tag + "the cooldown is spent")
	assert_eq((ctx["ui"] as FakeUI).toasts.size(), 1, tag + "one toast")

	# Homecoming: calm stats give a pose, the puppy is held by this lane.
	_put_stats(stats, calm_stats)
	dog.tick(0.0)
	_calm(ctx)
	var pose: String = dog.play_homecoming()
	assert_true(pose in DogController.POSES, tag + "play_homecoming returns a pose (got \"%s\")" % pose)
	assert_true(dog.is_held(), tag + "the homecoming holds the puppy")
	assert_true(dog.release(), tag + "released again")
	_put_stats(stats, calm_stats)


# --- Outcome stats, applied once and unaltered ---------------------------------------------------------------

## The encounter ends: the stat change equals the data's `consequences[outcome]`, clamped, applied exactly once
## (a second application or an extra Energy charge from this lane would differ from the snapshot taken just before).
func _finish_and_check_outcome(f: Dictionary, c: Variant, outcome: String) -> void:
	var seen: Array = Flow.watch_completed(c)
	var before: Dictionary = Flow.stats()
	await Flow.finish(self, f, c)
	await EncounterFixture.wait_frames(self, 2)
	assert_eq(seen.size(), 1, "the encounter completed exactly once")
	assert_eq(seen[0][1] if seen.size() == 1 else "", outcome, "the outcome")
	var tuning: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TUNING_PATH))
	var delta: Dictionary = tuning["consequences"][outcome]
	for stat: String in Flow.STATS:
		assert_eq(float(delta.get(stat, 0)), float(Flow.TABLE[outcome].get(stat, 0)),
				"the data file and the flow helper's table agree on %s %s" % [outcome, stat])
	var expected: Dictionary = {}
	for stat: String in Flow.STATS:
		expected[stat] = clampf(float(before[stat]) + float(delta.get(stat, 0)),
				GameState.puppy.get_min(stat), GameState.puppy.get_max(stat))
	assert_eq(Flow.stats(), expected, "the stats changed by exactly the encounter's own outcome, once")
	assert_eq(Flow.stats()["energy"], float(before["energy"]) + float(delta.get("energy", 0)),
			"no Energy beyond the encounter's own")


## One real player step (the first direction that starts). True when one started and finished.
func _real_step(f: Dictionary) -> bool:
	for dir: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.RIGHT, Vector2i.LEFT]:
		if await EncounterFixture.step_player(f, dir):
			await EncounterFixture.wait_frames(self, 2)
			return true
	return false


# --- The real encounter: observing ---------------------------------------------------------------------------

func test_observing_phase_suspends_then_resumes() -> void:
	var s: Dictionary = await Flow.staged(self, {}, "curious", Flow.WATCH)
	var f: Dictionary = s["f"]
	var c: Variant = s["c"]
	var ctx: Dictionary = _real_ctx(f)
	var dog: DogController = ctx["dog"]
	# The case the owner called out: the encounter is REALLY active and does NOT hold the puppy.
	assert_eq(c.get_phase_name(), "OBSERVING", "observing")
	assert_true(c.is_active(), "the encounter is active")
	assert_false(c.is_torn_down(), "and not over")
	assert_false(dog.is_held(), "the puppy is not held while observing")
	assert_true(dog.follow.is_follower_placed(), "the puppy is placed and following")
	assert_false(Flow.has_lock(), "the encounter input lock is not held either")
	_assert_suspended(ctx, "observing: ")
	# A REAL player step during the encounter charges nothing either (the signal chain, not an emit).
	var energy: float = GameState.puppy.energy
	assert_true(await _real_step(f), "a real step started during the encounter")
	assert_eq(GameState.puppy.energy, energy, "the real step during the encounter charged no Energy")
	# End it: the outcome stats, once.
	await _finish_and_check_outcome(f, c, "CALM_OBSERVATION")
	assert_false(dog._encounter_active(), "the probe sees the encounter gone")
	# Real steps after the end ARE charged, and only those.
	var after: float = GameState.puppy.energy
	var steps: int = 0
	for i: int in 2:
		if await _real_step(f):
			steps += 1
	assert_true(steps >= 1, "real steps after the encounter started")
	_near(GameState.puppy.energy, after - float(steps) * _cost(), "only the steps taken after the end are charged")
	_assert_resumed(ctx, "observing, resumed: ")
	for node: Node in ctx["nodes"]:
		if is_instance_valid(node):
			node.free()
	await Flow.end(f, c)


# --- The real encounter: greeting, with an investigation in flight --------------------------------------------

func test_greeting_phase_cancels_an_investigation_in_flight() -> void:
	var f: Dictionary = await EncounterFixture.build(self, {"dogs_tick": true})
	assert_true(f["ok"], "fixture built")
	var ctx: Dictionary = _real_ctx(f)
	var dog: DogController = ctx["dog"]
	var stats: PuppyState = GameState.puppy
	stats.temperament_id = "cautious"  # watches 1.5 s before going: still in flight when E on Emma arrives
	var c: Variant = Flow.controller(self, f)
	var owners: Array[String] = []  # who owns the puppy's hold, sampled at every step (consecutive repeats dropped)
	var sample: Callable = func() -> void:
		var now: String = ("held by " + dog._hold_owner) if dog.is_held() else "free"
		if owners.is_empty() or owners[owners.size() - 1] != now:
			owners.append(now)
	var stats_before: Dictionary = _stats_of(stats)

	# An investigation through the normal path: the interaction signal on a discovery, then a tick.
	var spot: FakeSpot = _spot(ctx)
	Events.interaction_requested.emit(spot)
	dog.tick(0.1)
	sample.call()
	assert_true(dog.is_held(), "the investigation holds the puppy")
	assert_eq(dog._hold_owner, "discovery", "this lane owns that hold")
	assert_true(dog._discovery_busy, "the investigation is in flight")
	assert_false(c.is_active(), "the encounter has not begun")

	# The encounter begins (E on Emma): the next tick of the puppy cancels and releases it, before staging.
	EncounterFixture.press_e(f)
	assert_true(await EncounterFixture.wait_until(self, func() -> bool: return c.is_active(), 2.0), "the encounter began")
	assert_true(dog.is_held(), "no tick yet: still the investigation's hold")
	dog.tick(0.1)
	assert_false(dog.is_held(), "this lane released its own hold")
	assert_eq(dog._hold_owner, "", "nobody owns a hold")
	assert_false(dog._discovery_busy, "the investigation record is gone")
	assert_true(dog.follow.is_follower_placed(), "the puppy follows again")
	assert_false(GameState.get_flag("puppy.discovered." + SPOT_ID, false), "no reward")
	assert_eq(_stats_of(stats), stats_before, "no stat moved")
	sample.call()
	spot.free()

	# The encounter's own hold() now behaves as normal: a fresh HELD entry (not a takeover), then its release.
	var reached: Callable = Flow.phase_is(c, "GREETING")
	var left: Array[String] = await EncounterFixture.drive_ui(self, f["ui"], [Flow.GREET] as Array[String],
			func() -> bool:
				sample.call()
				return reached.call(), Flow.BUDGET_S)
	assert_eq(left, [] as Array[String], "the greeting was picked")
	assert_eq(c.get_phase_name(), "GREETING", "greeting")
	sample.call()
	assert_eq(owners, ["held by discovery", "free", "held by external", "free"] as Array[String],
			"the investigation's hold, its release by this lane, then the encounter's own ordinary hold and release")
	assert_true(c.is_active(), "the encounter is active")
	assert_false(dog.is_held(), "the puppy is NOT held while greeting")
	assert_eq(dog._hold_owner, "", "and nobody owns a hold")
	assert_true(dog.follow.is_follower_placed(), "placed and following")
	_assert_suspended(ctx, "greeting: ")
	_put_stats(stats, stats_before)

	await _finish_and_check_outcome(f, c, "CALM_OBSERVATION")
	_assert_resumed(ctx, "greeting, resumed: ")
	for node: Node in ctx["nodes"]:
		if is_instance_valid(node):
			node.free()
	await Flow.end(f, c)


# --- The injected encounter_probe on a plain dog ---------------------------------------------------------------

func test_probe_suspends_every_behavior_then_resumes() -> void:
	var active: Array = [true]
	var ctx: Dictionary = _plain_ctx(active)
	_assert_suspended(ctx, "probe: ")
	active[0] = false
	_assert_resumed(ctx, "probe, resumed: ")
	_free_plain(ctx)


func test_probe_resume_has_no_catch_up() -> void:
	var active: Array = [true]
	var ctx: Dictionary = _plain_ctx(active)
	var dog: DogController = ctx["dog"]
	var stats: PuppyState = ctx["stats"]
	for i: int in 20:
		Events.player_moved.emit(LEADER_CELL)
	assert_eq(stats.energy, 100.0, "twenty steps during the encounter cost nothing")
	active[0] = false
	dog.tick(0.25)
	assert_eq(stats.energy, 100.0, "nothing is charged when it ends, nor by a tick")
	Events.player_moved.emit(LEADER_CELL)
	_near(stats.energy, 100.0 - _cost(), "one new step, one charge")
	active[0] = true
	Events.player_moved.emit(LEADER_CELL)
	_near(stats.energy, 100.0 - _cost(), "active again: nothing")
	_free_plain(ctx)


func test_probe_cancels_and_releases_an_investigation_in_flight() -> void:
	var active: Array = [false]
	var ctx: Dictionary = _plain_ctx(active)
	var dog: DogController = ctx["dog"]
	var stats: PuppyState = ctx["stats"]
	stats.temperament_id = "cautious"
	var before: Dictionary = _stats_of(stats)
	var spot: FakeSpot = _spot(ctx)
	Events.interaction_requested.emit(spot)
	dog.tick(0.1)
	assert_true(dog.is_held(), "the investigation holds the puppy")
	assert_eq(dog._hold_owner, "discovery", "this lane owns the hold")
	active[0] = true  # the encounter begins
	dog.tick(0.1)
	assert_false(dog.is_held(), "the puppy was released by this lane")
	assert_eq(dog._hold_owner, "", "no owner")
	assert_false(dog._discovery_busy, "the record is gone")
	assert_eq(_stats_of(stats), before, "nothing was rewarded")
	assert_false(GameState.get_flag("puppy.discovered." + SPOT_ID, false), "no flag")
	# The encounter's own hold() is then an ordinary hold, and its release an ordinary release.
	dog.hold()
	assert_true(dog.is_held(), "the encounter's hold")
	assert_eq(dog._hold_owner, "external", "owned by the encounter (external)")
	assert_eq(dog.brain.get_base_state(), PuppyBrain.State.HELD, "a real HELD base state")
	dog.tick(5.0)
	assert_true(dog.is_held(), "this lane never releases the encounter's hold")
	assert_true(dog.release(), "the encounter releases it")
	assert_false(dog.is_held(), "free again")
	spot.free()
	_free_plain(ctx)

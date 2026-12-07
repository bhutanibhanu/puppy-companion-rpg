## puppy-m2 T10 + T11: DogController discovery plan, the watch reaction and the investigation sequence
## (design.md §4.4). The ONLY trigger is Events.interaction_requested(target), as for the notice reaction: a
## target in the group `discovery` with a non-empty interaction_id and a first cell gets exactly one reaction
## path, never also the notice reaction. Watch-only (low Confidence or stressed) shows the reaction and nothing
## else. When the plan says go, T11's tick-driven sequence runs: hold, delay, one step, sniff, the once-only
## reward at the END of the sniff, step back, release. Every interruption of the design table is a test here.
## Fixtures: a real scripts/core/interactable.gd node (its dialogue UI is a fake that returns at once), a
## GridMover leader, a dog with an injected PuppyState (no GameState stats), all under the tree root. The dog
## is driven with auto_tick = false and tick(dt); the only awaits are bounded frame waits for a step's tween.
extends "res://tests/test_case.gd"

const DogController := preload("res://scripts/puppy/dog_controller.gd")
const DogScene := preload("res://scenes/actors/dog/dog.tscn")
const PuppyBrain := preload("res://scripts/puppy/puppy_brain.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const Interactable := preload("res://scripts/core/interactable.gd")
const PuppyState := preload("res://scripts/core/puppy_state.gd")
const PuppyNeeds := preload("res://scripts/puppy/puppy_needs.gd")
const CellTarget := preload("res://tests/fixtures/puppy/cell_target.gd")

const BOUNDS: Rect2i = Rect2i(0, 0, 12, 8)
const LEADER_CELL: Vector2i = Vector2i(5, 3)
const DOG_CELL: Vector2i = Vector2i(4, 3)
const R: Vector2i = Vector2i.RIGHT
const D: Vector2i = Vector2i.DOWN
const NAME: String = "Biscuit"
const DISCOVERY_ID: String = "neighborhood.bird_bath"
## temperament -> the watch emote kind the plan chooses (and, for these three, the notice emote too).
const WATCH_KIND: Dictionary = {"curious": "curious", "playful": "excited", "cautious": "uneasy"}
const TEMPERAMENTS: Array[String] = ["curious", "playful", "cautious"]


class FakeUI extends Node:
	var played: int = 0

	func play_dialogue(_dialogue_id: String, _speaker: String, _lines: PackedStringArray, _key: String, _src: Node) -> void:
		played += 1


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


## A dog of `temperament` (state and brain flavor both), following a leader on a small grid, with a fresh
## PuppyState (Confidence `confidence`, Stress `stress`). The default Confidence 20 is BELOW the go line, so the
## T10 watch tests stay watch-only; the investigation tests pass 50. Returns {grid, leader, mover, dog, stats,
## ui, nodes, flags}. `nodes` is everything to free with _free_all(), which also restores GameState.flags.
func _setup(temperament: String = "curious", confidence: float = 20.0, stress: float = 0.0) -> Dictionary:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var leader := Node2D.new()
	var mover: GridMover = GridMover.new()
	mover.name = "GridMover"
	mover.step_time = 0.02
	leader.add_child(mover)
	_tree().root.add_child(leader)
	assert_true(mover.setup(grid, LEADER_CELL, R), "leader set up")
	var stats: PuppyState = PuppyState.from_balance()
	stats.temperament_id = temperament
	stats.set_stat("confidence", confidence)
	stats.set_stat("stress", stress)
	var ui := FakeUI.new()
	_tree().root.add_child(ui)
	var dog: DogController = DogScene.instantiate()
	dog.auto_tick = false
	dog.state = stats
	dog.ui = ui
	dog.get_mover().step_time = 0.02
	_tree().root.add_child(dog)
	assert_true(dog.setup_follow(mover, grid, DOG_CELL, R), "dog set up beside the leader")
	dog.apply_temperament(temperament)
	dog.dog_name = NAME
	return {"grid": grid, "leader": leader, "mover": mover, "dog": dog, "stats": stats, "ui": ui,
			"nodes": [dog, leader, ui], "flags": GameState.flags.duplicate(true)}


## A real Interactable in the group `discovery` at `cell` (id `id`), its dialogue UI faked. Added to
## `ctx.nodes`. `id` "" gives a discovery with no id; `cells` [] one with no cell.
func _spot(ctx: Dictionary, cell: Vector2i, id: String = DISCOVERY_ID, in_group: bool = true) -> Interactable:
	var spot: Interactable = Interactable.new()
	spot.interaction_id = id
	spot.cells = [cell] as Array[Vector2i]
	spot.ui = ctx["ui"]
	if in_group:
		spot.add_to_group(DogController.DISCOVERY_GROUP)
	_tree().root.add_child(spot)
	(ctx["nodes"] as Array).append(spot)
	return spot


func _free_all(ctx: Dictionary) -> void:
	for n: Variant in ctx["nodes"]:
		if is_instance_valid(n):
			(n as Node).free()
	GameState.flags = ctx["flags"]  # the investigation tests write puppy.discovered.* flags


func _emit(target: Node) -> void:
	Events.interaction_requested.emit(target)


## The stat block as a plain dictionary, to prove a reaction changed nothing.
func _snapshot(stats: PuppyState) -> Dictionary:
	return stats.to_dict()


## Asserts the dog shows nothing, faces `facing`, is not held and has not moved.
func _assert_quiet(dog: DogController, facing: Vector2i, what: String) -> void:
	assert_eq(dog.get_emote_text(), "", "%s: no emote" % what)
	assert_false(dog.get_state() == PuppyBrain.State.REACT, "%s: not reacting" % what)
	assert_eq(dog.get_mover().facing, facing, "%s: facing unchanged" % what)
	assert_eq(dog.get_mover().cell, DOG_CELL, "%s: did not move" % what)
	assert_false(dog.get_mover().is_moving(), "%s: no step" % what)


# --- the watch reaction, per temperament -------------------------------------------------------------

func test_each_temperament_turns_and_shows_its_watch_emote() -> void:
	for temperament: String in TEMPERAMENTS:
		var ctx: Dictionary = _setup(temperament)
		var dog: DogController = ctx["dog"]
		var before: Dictionary = _snapshot(ctx["stats"])
		var spot: Interactable = _spot(ctx, DOG_CELL + D * 2)  # two below the dog
		_emit(spot)
		var kind: String = WATCH_KIND[temperament]
		assert_eq(dog.get_mover().facing, D, "%s: turned toward the discovery" % temperament)
		assert_eq(dog.get_mover().cell, DOG_CELL, "%s: turned in place" % temperament)
		assert_false(dog.get_mover().is_moving(), "%s: no step" % temperament)
		assert_eq(dog.get_state(), PuppyBrain.State.REACT, temperament)
		assert_eq(dog.brain.get_emote_kind(), kind, "%s: the plan's watch emote" % temperament)
		assert_eq(dog.get_emote_text(), dog.data.get_emote(kind), temperament)
		assert_eq(dog.describe(), dog.data.describe("react_" + kind, NAME), "%s: describes it" % temperament)
		assert_false(dog.is_held(), "%s: nothing held" % temperament)
		assert_eq(_snapshot(ctx["stats"]), before, "%s: no stat moved" % temperament)
		assert_eq(dog.get_pose(), "stand", temperament)
		assert_eq(GameState.get_flag("puppy.discovered." + DISCOVERY_ID, false), false, "%s: no flag" % temperament)
		_free_all(ctx)


func test_only_the_playful_watch_hops_and_only_after_the_emote() -> void:
	for temperament: String in TEMPERAMENTS:
		var ctx: Dictionary = _setup(temperament)
		var dog: DogController = ctx["dog"]
		_emit(_spot(ctx, DOG_CELL + D))
		assert_eq(dog._hop_tween != null, temperament == "playful", "%s: hop only for the playful puppy" % temperament)
		assert_eq(dog.brain.get_emote_kind(), WATCH_KIND[temperament], "%s: the emote survived the hop start" % temperament)
		_free_all(ctx)


func test_the_discovery_hop_survives_a_tick_outside_idle() -> void:
	# tick() ends a hop once the base state leaves IDLE, but this hop is a deliberate reaction: a ordinary
	# FOLLOW tick must not cut it short.
	var ctx: Dictionary = _setup("playful")
	var dog: DogController = ctx["dog"]
	_emit(_spot(ctx, DOG_CELL + D))
	assert_true(dog._hop_tween != null, "hop started")
	dog.tick(0.01)
	assert_true(dog._hop_tween != null, "still hopping after a tick")
	assert_eq(dog.brain.get_emote_kind(), "excited", "still reacting")
	dog.hold()
	assert_true(dog._hop_tween == null, "a hold still stops it at once")
	assert_eq(dog.get_body().position, Vector2(-8, -8), "Body back at rest")
	_free_all(ctx)


func test_a_discovery_cell_on_the_dogs_own_cell_reacts_without_turning() -> void:
	var ctx: Dictionary = _setup("curious")
	var dog: DogController = ctx["dog"]
	_emit(_spot(ctx, DOG_CELL))
	assert_eq(dog.get_state(), PuppyBrain.State.REACT, "reacts")
	assert_eq(dog.get_mover().facing, R, "no direction to turn to")
	_free_all(ctx)


# --- a discovery has exactly one reaction path -------------------------------------------------------

func test_a_non_discovery_target_still_gets_the_notice_path() -> void:
	var ctx: Dictionary = _setup("cautious")
	var dog: DogController = ctx["dog"]
	var plain: Node = CellTarget.new()
	plain.set("cells_out", [DOG_CELL + D] as Array[Vector2i])
	(ctx["nodes"] as Array).append(plain)
	_emit(plain)
	assert_eq(dog.get_mover().facing, D, "the notice path turned the dog")
	assert_eq(dog.brain.get_emote_kind(), dog.brain.get_reaction_emote(), "the temperament's reaction emote")
	assert_eq(dog.brain.get_emote_kind(), "uneasy", "cautious notices uneasily")
	# An Interactable that is NOT in the discovery group is a plain prop: the notice path too.
	dog.brain.react("curious")
	var prop: Interactable = _spot(ctx, DOG_CELL + Vector2i(0, -1), "house.food_bowl", false)
	_emit(prop)
	assert_eq(dog.get_mover().facing, Vector2i.UP, "notice turned toward the prop")
	assert_eq(dog.brain.get_emote_kind(), "uneasy", "notice emote, not a watch emote")
	_free_all(ctx)


func test_a_discovery_never_also_runs_the_notice_reaction() -> void:
	# The dog's flavor says "cautious" (notice emote uneasy) but the puppy's own temperament is curious, so
	# the plan's watch emote ("curious") differs from the notice emote: exactly one of them may show.
	var ctx: Dictionary = _setup("cautious")
	var dog: DogController = ctx["dog"]
	(ctx["stats"] as PuppyState).temperament_id = "curious"
	assert_eq(dog.brain.get_reaction_emote(), "uneasy", "notice emote differs from the watch emote")
	var entered: Array[int] = []
	dog.behavior_changed.connect(func(_o: int, n: int) -> void: entered.append(n))
	_emit(_spot(ctx, DOG_CELL + D))
	assert_eq(dog.brain.get_emote_kind(), "curious", "the watch emote, not the notice emote")
	assert_eq(dog.get_emote_text(), dog.data.get_emote("curious"))
	assert_eq(dog.describe(), dog.data.describe("react_curious", NAME), "describes the watch reaction only")
	assert_eq(entered.count(PuppyBrain.State.REACT), 1, "exactly one reaction started")
	_free_all(ctx)


func test_a_failed_discovery_does_not_fall_back_to_the_notice_reaction() -> void:
	# The notice path has no encounter gate, the discovery path does: with the encounter active the
	# discovery is refused and the dog must NOT fall back to the notice reaction.
	var ctx: Dictionary = _setup("cautious")
	var dog: DogController = ctx["dog"]
	dog.encounter_probe = func() -> bool: return true
	_emit(_spot(ctx, DOG_CELL + D))
	_assert_quiet(dog, R, "encounter active")
	_free_all(ctx)


# --- ignored discoveries -----------------------------------------------------------------------------

func test_a_discovery_with_no_id_is_ignored_with_a_warning() -> void:
	var ctx: Dictionary = _setup("playful")
	var dog: DogController = ctx["dog"]
	_emit(_spot(ctx, DOG_CELL + D, ""))
	_assert_quiet(dog, R, "no id")
	assert_true(dog._hop_tween == null, "no hop")
	_free_all(ctx)


func test_a_discovery_with_no_cell_is_ignored_with_no_notice() -> void:
	var ctx: Dictionary = _setup("playful")
	var dog: DogController = ctx["dog"]
	var spot: Interactable = _spot(ctx, DOG_CELL + D)
	spot.cells = [] as Array[Vector2i]
	_emit(spot)
	_assert_quiet(dog, R, "no cell")
	_free_all(ctx)


func test_a_discovery_beyond_the_leash_is_ignored() -> void:
	var ctx: Dictionary = _setup("curious")
	var dog: DogController = ctx["dog"]
	var leash: int = dog.follow.leash_max
	_emit(_spot(ctx, DOG_CELL + D * (leash + 1)))
	_assert_quiet(dog, R, "beyond leash_max")
	# Exactly at leash_max still reacts.
	_emit(_spot(ctx, DOG_CELL + D * leash, "neighborhood.mailbox"))
	assert_eq(dog.get_state(), PuppyBrain.State.REACT, "at leash_max it reacts")
	_free_all(ctx)


func test_a_held_puppy_ignores_a_discovery() -> void:
	var ctx: Dictionary = _setup("curious")
	var dog: DogController = ctx["dog"]
	dog.hold()
	_emit(_spot(ctx, DOG_CELL + D))
	_assert_quiet(dog, R, "held")
	assert_true(dog.is_held(), "still held, by its original owner")
	assert_eq(dog._hold_owner, "external", "ownership untouched")
	_free_all(ctx)


func test_an_unplaced_puppy_ignores_a_discovery() -> void:
	var ctx: Dictionary = _setup("curious")
	var dog: DogController = ctx["dog"]
	dog.follow.unbind()
	assert_false(dog.follow.is_follower_placed(), "no longer following")
	_emit(_spot(ctx, DOG_CELL + D))
	_assert_quiet(dog, R, "unplaced")
	_free_all(ctx)


func test_an_npc_dog_never_reacts_to_a_discovery() -> void:
	var ctx: Dictionary = _setup("playful")
	var dog: DogController = ctx["dog"]
	dog.configure("Rex", "playful", Color.WHITE)
	_emit(_spot(ctx, DOG_CELL + D))
	_assert_quiet(dog, R, "npc dog")
	assert_true(dog._hop_tween == null, "no hop")
	_free_all(ctx)


func test_an_active_encounter_suspends_the_discovery_reaction() -> void:
	var ctx: Dictionary = _setup("playful")
	var dog: DogController = ctx["dog"]
	var spot: Interactable = _spot(ctx, DOG_CELL + D)
	dog.encounter_probe = func() -> bool: return true
	_emit(spot)
	_assert_quiet(dog, R, "encounter active")
	assert_true(dog._hop_tween == null, "no hop")
	dog.encounter_probe = func() -> bool: return false
	_emit(spot)
	assert_eq(dog.get_state(), PuppyBrain.State.REACT, "reacts again once the encounter ended (nothing queued)")
	_free_all(ctx)


func test_a_busy_discovery_sequence_ignores_a_new_discovery() -> void:
	# _discovery_busy is T11's flag; this task only honors it.
	var ctx: Dictionary = _setup("curious")
	var dog: DogController = ctx["dog"]
	dog._discovery_busy = true
	_emit(_spot(ctx, DOG_CELL + D))
	_assert_quiet(dog, R, "sequence running")
	_free_all(ctx)


func test_a_null_target_is_ignored() -> void:
	var ctx: Dictionary = _setup("curious")
	var dog: DogController = ctx["dog"]
	_emit(null)
	_assert_quiet(dog, R, "null target")
	_free_all(ctx)


# --- repeat reactions --------------------------------------------------------------------------------

func test_a_second_e_while_a_reaction_runs_reacts_again_without_a_second_path() -> void:
	var ctx: Dictionary = _setup("cautious")
	var dog: DogController = ctx["dog"]
	var changes: Array[int] = []
	dog.behavior_changed.connect(func(_o: int, n: int) -> void: changes.append(n))
	var spot: Interactable = _spot(ctx, DOG_CELL + D)
	_emit(spot)
	assert_eq(dog.brain.get_emote_kind(), "uneasy")
	dog.tick(0.5)  # part of the reaction has run out
	_emit(spot)
	assert_eq(dog.get_state(), PuppyBrain.State.REACT, "still one reaction")
	assert_eq(dog.brain.get_emote_kind(), "uneasy", "the same watch emote")
	assert_eq(changes.count(PuppyBrain.State.REACT), 1, "it entered REACT once (the repeat only refreshed it)")
	assert_false(dog.is_held(), "nothing held by a repeat")
	dog.tick(dog.data.get_timing("react_s") + 0.1)
	assert_false(dog.get_state() == PuppyBrain.State.REACT, "the refreshed reaction ran out")
	_free_all(ctx)


# --- stats decide `go`, temperament only the style ---------------------------------------------------

func test_a_stressed_puppy_only_watches_whatever_its_temperament() -> void:
	for temperament: String in TEMPERAMENTS:
		var ctx: Dictionary = _setup(temperament, 90.0, 80.0)
		var dog: DogController = ctx["dog"]
		dog.tick(0.01)  # feeds the stressed level to the brain
		assert_true(dog.brain.is_stressed(), "%s: stressed" % temperament)
		var plan: Dictionary = PuppyNeeds.discovery_plan(90.0, true, temperament, dog.needs)
		assert_false(plan["go"], "%s: a stressed puppy does not go even at high Confidence" % temperament)
		var before: Dictionary = _snapshot(ctx["stats"])
		_emit(_spot(ctx, DOG_CELL + D))
		assert_eq(dog.brain.get_emote_kind(), WATCH_KIND[temperament], "%s: still shows the watch emote" % temperament)
		assert_false(dog.is_held(), "%s: nothing held" % temperament)
		assert_eq(dog.get_mover().cell, DOG_CELL, "%s: no step" % temperament)
		assert_eq(_snapshot(ctx["stats"]), before, "%s: no stat moved" % temperament)
		_free_all(ctx)


func test_low_confidence_only_watches_whatever_its_temperament() -> void:
	for temperament: String in TEMPERAMENTS:
		var ctx: Dictionary = _setup(temperament, 10.0, 0.0)
		var dog: DogController = ctx["dog"]
		assert_false(PuppyNeeds.discovery_plan(10.0, false, temperament, dog.needs)["go"], "%s: below the line" % temperament)
		var before: Dictionary = _snapshot(ctx["stats"])
		_emit(_spot(ctx, DOG_CELL + D))
		assert_eq(dog.brain.get_emote_kind(), WATCH_KIND[temperament], "%s: watches" % temperament)
		assert_false(dog.is_held(), "%s: nothing held" % temperament)
		assert_eq(_snapshot(ctx["stats"]), before, "%s: no stat moved" % temperament)
		_free_all(ctx)


func test_equal_stats_give_the_same_go_for_every_temperament() -> void:
	var ctx: Dictionary = _setup("curious")
	var needs: Variant = (ctx["dog"] as DogController).needs
	for confidence: float in [0.0, 39.0, 40.0, 41.0, 100.0]:
		for stressed: bool in [false, true]:
			var goes: Array[bool] = []
			for temperament: String in TEMPERAMENTS:
				goes.append(bool(PuppyNeeds.discovery_plan(confidence, stressed, temperament, needs)["go"]))
			assert_eq(goes[0], goes[1], "curious == playful at %s, stressed %s" % [confidence, stressed])
			assert_eq(goes[0], goes[2], "curious == cautious at %s, stressed %s" % [confidence, stressed])
			assert_eq(goes[0], confidence >= 40.0 and not stressed, "go = Confidence >= 40 and calm")
	_free_all(ctx)


# =====================================================================================================
# T11: the investigation sequence (see the dog controller's header). Confidence 50 is above the go line.
# =====================================================================================================

const SceneRouterScript := preload("res://scripts/core/scene_router.gd")
const PlayerScene := preload("res://scenes/actors/player/player.tscn")
const TrailFollow := preload("res://scripts/puppy/trail_follow.gd")
const Phase := DogController.DiscoveryPhase

const GO: float = 50.0
const GAIN: float = 2.0
const SLICE: float = 0.1
const U: Vector2i = Vector2i.UP
const L: Vector2i = Vector2i.LEFT
const FLAG: String = "puppy.discovered." + DISCOVERY_ID
## How many SLICE ticks the style delay takes (the first tick that finds the timer used up starts the step).
const DELAY_TICKS: Dictionary = {"curious": 1, "playful": 4, "cautious": 15}
const PHASES: Array[int] = [Phase.DELAY, Phase.STEP_OUT, Phase.SNIFF, Phase.STEP_BACK]
const KINDS: Array[String] = ["hold", "release", "setup_follow", "leash", "leader_freed", "encounter"]


func _flag(id: String = DISCOVERY_ID) -> Variant:
	return GameState.get_flag("puppy.discovered." + id, false)


## The five stats as a plain dictionary.
func _stats(stats: PuppyState) -> Dictionary:
	var out: Dictionary = {}
	for stat: String in PuppyState.STATS:
		out[stat] = stats.get_stat(stat)
	return out


## Waits (a frame budget) until the dog's own step has finished.
func _settle(dog: DogController) -> void:
	var frames: int = 0
	while is_instance_valid(dog) and dog.get_mover().is_moving() and frames < 60:
		await _tree().process_frame
		frames += 1
	if is_instance_valid(dog):
		assert_false(dog.get_mover().is_moving(), "the step finished within its frame budget")


## Ticks `slice`-second slices until `cond` holds (at most `max_ticks`). Returns how many ticks it took, -1 if never.
func _ticks_until(dog: DogController, cond: Callable, max_ticks: int = 80, slice: float = SLICE) -> int:
	for i: int in max_ticks:
		dog.tick(slice)
		if cond.call():
			return i + 1
	return -1


## Advances `seconds` of dog time in half-second slices (no frames: nothing moves unless the dog starts a step).
func _advance(dog: DogController, seconds: float) -> void:
	for i: int in int(ceil(seconds / 0.5)):
		dog.tick(0.5)


## Runs an investigation to its end (bounded). True when the sequence finished.
func _run_to_end(dog: DogController) -> bool:
	for i: int in 200:
		if not dog._discovery_busy:
			return true
		dog.tick(SLICE)
		await _settle(dog)
	return not dog._discovery_busy


## The dog's grid bookkeeping agrees with the mover: registered, on its cell, and on no other.
func _assert_grid_ok(ctx: Dictionary, what: String) -> void:
	var dog: DogController = ctx["dog"]
	var grid: WorldGrid = ctx["grid"]
	assert_true(grid.has_actor(dog), "%s: the dog is on the grid" % what)
	assert_eq(grid.get_occupant(dog.get_mover().cell), dog, "%s: it occupies its cell" % what)
	var cells: int = 0
	for x: int in BOUNDS.size.x:
		for y: int in BOUNDS.size.y:
			if grid.get_occupant(Vector2i(x, y)) == dog:
				cells += 1
	assert_eq(cells, 1, "%s: on exactly one cell" % what)


func _assert_in_leash(ctx: Dictionary, what: String) -> void:
	var dog: DogController = ctx["dog"]
	var leader: GridMover = ctx["mover"]
	assert_true(WorldGrid.manhattan(dog.get_mover().cell, leader.cell) <= dog.follow.leash_max, "%s: within the leash" % what)


## Drives a fresh sequence (emitted at (4,5), two below the dog) to the START of `phase`. DELAY needs a style
## delay (cautious), the others use curious (no delay). STEP_OUT and STEP_BACK leave the dog mid-step.
func _drive(ctx: Dictionary, phase: int) -> void:
	var dog: DogController = ctx["dog"]
	_emit(_spot(ctx, DOG_CELL + D * 2))
	if phase == Phase.DELAY:
		return
	dog.tick(SLICE)
	if phase == Phase.STEP_OUT:
		return
	await _settle(dog)
	if phase == Phase.SNIFF:
		return
	_ticks_until(dog, func() -> bool: return dog._disc_phase == Phase.STEP_BACK)


func _ctx_for(phase: int) -> Dictionary:
	return _setup("cautious" if phase == Phase.DELAY else "curious", GO)


# --- choose_investigate_cell (pure) ------------------------------------------------------------------

func _blocker(grid: WorldGrid, cell: Vector2i) -> Node2D:
	var node := Node2D.new()
	assert_true(grid.occupy(node, cell), "blocker placed at %s" % [cell])
	return node


func test_choose_investigate_cell_picks_the_step_that_reduces_the_distance() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var actor := Node2D.new()
	var none: Array[Vector2i] = []
	# dog (4,3), leader (5,3): the discovery is below, left, above.
	assert_eq(PuppyBrain.choose_investigate_cell(grid, DOG_CELL, LEADER_CELL, none, actor, Vector2i(4, 6)), Vector2i(4, 4))
	assert_eq(PuppyBrain.choose_investigate_cell(grid, DOG_CELL, LEADER_CELL, none, actor, Vector2i(0, 3)), Vector2i(3, 3))
	assert_eq(PuppyBrain.choose_investigate_cell(grid, DOG_CELL, LEADER_CELL, none, actor, Vector2i(4, 0)), Vector2i(4, 2))
	# Two cells reduce it (diagonal target): the first in DIRECTIONS_4 order (up, down, left, right) wins.
	assert_eq(PuppyBrain.choose_investigate_cell(grid, DOG_CELL, LEADER_CELL, none, actor, Vector2i(3, 4)), Vector2i(4, 4), "down before left")
	assert_eq(PuppyBrain.choose_investigate_cell(grid, DOG_CELL, LEADER_CELL, none, actor, Vector2i(3, 2)), Vector2i(4, 2), "up before left")
	# Already on the target: nothing strictly reduces the distance.
	assert_eq(PuppyBrain.choose_investigate_cell(grid, DOG_CELL, LEADER_CELL, none, actor, DOG_CELL), PuppyBrain.NO_CELL)
	actor.free()


func test_choose_investigate_cell_applies_the_sniff_rules() -> void:
	var actor := Node2D.new()
	var none: Array[Vector2i] = []
	# Never the leader's cell: the only way closer is through the leader.
	var open_grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	assert_eq(PuppyBrain.choose_investigate_cell(open_grid, DOG_CELL, LEADER_CELL, none, actor, Vector2i(9, 3)), PuppyBrain.NO_CELL, "the leader's cell is no step")
	# Never an excluded (door) cell.
	var doors: Array[Vector2i] = [Vector2i(4, 4)]
	assert_eq(PuppyBrain.choose_investigate_cell(open_grid, DOG_CELL, LEADER_CELL, doors, actor, Vector2i(4, 6)), PuppyBrain.NO_CELL, "a door is no step")
	# Never a blocked cell (solid or occupied).
	var solid: Array[Vector2i] = [Vector2i(4, 4)]
	var walled: WorldGrid = WorldGrid.from_cells(BOUNDS, solid)
	assert_eq(PuppyBrain.choose_investigate_cell(walled, DOG_CELL, LEADER_CELL, none, actor, Vector2i(4, 6)), PuppyBrain.NO_CELL, "a wall is no step")
	var busy: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var blocker: Node2D = _blocker(busy, Vector2i(4, 4))
	assert_eq(PuppyBrain.choose_investigate_cell(busy, DOG_CELL, LEADER_CELL, none, actor, Vector2i(4, 6)), PuppyBrain.NO_CELL, "an occupied cell is no step")
	blocker.free()
	# Never farther than 2 from the leader (so the dog can always walk back): leader (6,3), dog (4,3), down is 3 away.
	assert_eq(PuppyBrain.choose_investigate_cell(open_grid, DOG_CELL, Vector2i(6, 3), none, actor, Vector2i(4, 6)), PuppyBrain.NO_CELL, "too far from the leader")
	assert_eq(PuppyBrain.choose_investigate_cell(open_grid, DOG_CELL, Vector2i(5, 3), none, actor, Vector2i(4, 6)), Vector2i(4, 4), "exactly 2 from the leader is fine")
	# It never picks a cell that does not reduce the distance, even when it is the only free one.
	var boxed: Array[Vector2i] = [Vector2i(4, 4), Vector2i(3, 3)]
	var cage: WorldGrid = WorldGrid.from_cells(BOUNDS, boxed)
	assert_eq(PuppyBrain.choose_investigate_cell(cage, DOG_CELL, LEADER_CELL, none, actor, Vector2i(4, 6)), PuppyBrain.NO_CELL, "up would be farther")
	actor.free()


# --- a full run -------------------------------------------------------------------------------------

## One whole investigation of `temperament`. `repeat`: the id was already flagged, so everything runs but the reward.
func _check_full_run(temperament: String, repeat: bool) -> void:
	var what: String = "%s%s" % [temperament, " (repeat)" if repeat else ""]
	var ctx: Dictionary = _setup(temperament, GO)
	var dog: DogController = ctx["dog"]
	var stats: PuppyState = ctx["stats"]
	var mover: GridMover = dog.get_mover()
	var plan: Dictionary = PuppyNeeds.discovery_plan(GO, false, temperament, dog.needs)
	if repeat:
		GameState.set_flag(FLAG, true)
	var before: Dictionary = _stats(stats)

	_emit(_spot(ctx, DOG_CELL + D * 2))
	assert_true(dog.is_held(), "%s: the dog is held at once" % what)
	assert_eq(dog._hold_owner, "discovery", "%s: by the discovery" % what)
	assert_true(dog._discovery_busy, "%s: busy" % what)
	assert_eq(dog._disc_phase, Phase.DELAY, "%s: in the style delay" % what)
	assert_eq(dog.brain.get_emote_kind(), WATCH_KIND[temperament], "%s: the watch reaction showed" % what)
	assert_eq(mover.cell, DOG_CELL, "%s: not moved yet" % what)

	# The style delay.
	var delay_ticks: int = _ticks_until(dog, func() -> bool: return dog._disc_phase != Phase.DELAY)
	assert_eq(delay_ticks, DELAY_TICKS[temperament], "%s: waited its style delay" % what)
	assert_eq(dog._disc_phase, Phase.STEP_OUT, what)
	assert_true(mover.is_moving(), "%s: one step started" % what)
	assert_eq(mover.cell, DOG_CELL + D, "%s: toward the discovery" % what)
	assert_eq(_stats(stats), before, "%s: nothing written before the sniff" % what)
	assert_eq(_flag(), repeat, "%s: no flag before the sniff" % what)
	await _settle(dog)
	assert_eq(dog._disc_phase, Phase.SNIFF, "%s: sniffing on arrival" % what)
	assert_eq(dog.brain.get_emote_kind(), plan["go_emote"], "%s: the go emote shows as it sniffs" % what)
	assert_true(WorldGrid.manhattan(mover.cell, LEADER_CELL) <= PuppyBrain.SNIFF_MAX_LEADER_DISTANCE, "%s: within 2 of the player" % what)
	_assert_in_leash(ctx, what)
	_assert_grid_ok(ctx, what + " out")
	assert_eq(_stats(stats), before, "%s: nothing written on arrival" % what)

	# The sniff: nothing before its END, then the flag and the Confidence in the same tick.
	var sniff_ticks: int = int(round(dog.data.get_timing("sniff_s") / SLICE))
	for i: int in sniff_ticks - 1:
		dog.tick(SLICE)
		assert_eq(dog._disc_phase, Phase.SNIFF, "%s: still sniffing (tick %d)" % [what, i])
		assert_eq(_flag(), repeat, "%s: no flag during the sniff" % what)
		assert_eq(_stats(stats), before, "%s: no stat during the sniff" % what)
	dog.tick(SLICE)
	assert_eq(_flag(), true, "%s: the flag at the end of the sniff" % what)
	var expected: Dictionary = before.duplicate()
	if not repeat:
		expected["confidence"] = before["confidence"] + GAIN
	assert_eq(_stats(stats), expected, "%s: only Confidence moved, once (and not for a repeat)" % what)
	assert_eq(dog._disc_phase, Phase.STEP_BACK, "%s: on its way back" % what)
	assert_true(mover.is_moving(), "%s: stepping back" % what)

	await _settle(dog)
	assert_false(dog.is_held(), "%s: released at the end" % what)
	assert_eq(dog._hold_owner, "", what)
	assert_false(dog._discovery_busy, what)
	assert_eq(dog._disc_phase, Phase.NONE, what)
	assert_eq(mover.cell, DOG_CELL, "%s: back on the rest cell" % what)
	assert_true(TrailFollow.is_adjacent(mover.cell, LEADER_CELL), "%s: beside the leader" % what)
	assert_eq((ctx["mover"] as GridMover).swap_partner, mover, "%s: bound to the leader again" % what)
	assert_eq(ctx["grid"].get_occupant(DOG_CELL + D), null, "%s: the cell it stepped to is free again" % what)
	_assert_grid_ok(ctx, what + " home")
	assert_eq(_stats(stats), expected, what)
	_advance(dog, 10.0)
	assert_eq(_stats(stats), expected, "%s: nothing changes afterwards" % what)
	assert_eq(_flag(), true, what)
	assert_false(dog._discovery_busy, what)
	_free_all(ctx)


func test_a_full_run_for_each_temperament_rewards_once_at_the_end_of_the_sniff() -> void:
	for temperament: String in TEMPERAMENTS:
		await _check_full_run(temperament, false)


func test_a_repeat_of_a_flagged_id_runs_the_whole_sequence_without_a_second_reward() -> void:
	await _check_full_run("curious", true)
	await _check_full_run("playful", true)


func test_investigating_twice_pays_once() -> void:
	var ctx: Dictionary = _setup("curious", GO)
	var dog: DogController = ctx["dog"]
	var stats: PuppyState = ctx["stats"]
	var spot: Interactable = _spot(ctx, DOG_CELL + D * 2)
	_emit(spot)
	assert_true(await _run_to_end(dog), "first run ends")
	assert_eq(stats.confidence, GO + GAIN, "paid once")
	assert_eq(_flag(), true)
	var steps: Array[int] = [0]
	dog.get_mover().step_started.connect(func(_f: Vector2i, _t: Vector2i) -> void: steps[0] += 1)
	_emit(spot)
	assert_true(dog.is_held(), "the repeat investigates again")
	assert_true(await _run_to_end(dog), "second run ends")
	assert_eq(steps[0], 2, "it really walked out and back")
	assert_eq(stats.confidence, GO + GAIN, "not paid again")
	assert_false(dog.is_held())
	_free_all(ctx)


func test_the_sequence_never_takes_the_dog_beyond_the_leash() -> void:
	var ctx: Dictionary = _setup("playful", GO)
	var dog: DogController = ctx["dog"]
	# A discovery at exactly leash_max from the dog: the dog still takes ONE step and no more.
	_emit(_spot(ctx, DOG_CELL + D * dog.follow.leash_max))
	var farthest: int = 0
	for i: int in 200:
		if not dog._discovery_busy:
			break
		dog.tick(SLICE)
		await _settle(dog)
		_assert_in_leash(ctx, "tick %d" % i)
		farthest = maxi(farthest, WorldGrid.manhattan(dog.get_mover().cell, DOG_CELL))
	assert_eq(farthest, 1, "one step out, never more")
	assert_false(dog._discovery_busy)
	assert_eq(dog.get_mover().cell, DOG_CELL)
	_free_all(ctx)


# --- watch only: no sequence ------------------------------------------------------------------------

func test_low_confidence_or_stress_never_starts_a_sequence() -> void:
	for stressed: bool in [false, true]:
		for temperament: String in TEMPERAMENTS:
			var ctx: Dictionary = _setup(temperament, 10.0 if not stressed else 90.0, 0.0 if not stressed else 80.0)
			var dog: DogController = ctx["dog"]
			dog.tick(0.01)
			var before: Dictionary = _stats(ctx["stats"])
			_emit(_spot(ctx, DOG_CELL + D * 2))
			assert_false(dog._discovery_busy, "%s: no sequence" % temperament)
			assert_false(dog.is_held(), "%s: no hold" % temperament)
			assert_eq(dog._hold_owner, "", temperament)
			for i: int in 20:
				dog.tick(0.5)
			assert_false(dog.is_held(), "%s: still nothing after 10 s" % temperament)
			assert_eq(_stats(ctx["stats"]), before, "%s: no stat" % temperament)
			assert_eq(_flag(), false, "%s: no flag" % temperament)
			_free_all(ctx)


# --- a second E ------------------------------------------------------------------------------------

func test_a_second_e_during_the_sequence_is_ignored() -> void:
	var ctx: Dictionary = _setup("curious", GO)
	var dog: DogController = ctx["dog"]
	var spot: Interactable = _spot(ctx, DOG_CELL + D * 2)
	await _drive(ctx, Phase.SNIFF)
	var seq: int = dog._seq_id
	var elapsed: float = dog._disc_elapsed
	var timer: float = dog._disc_timer
	var emote: String = dog.brain.get_emote_kind()
	_emit(spot)
	_emit(_spot(ctx, DOG_CELL + D * 2, "neighborhood.mailbox"))
	assert_eq(dog._seq_id, seq, "no new sequence")
	assert_eq(dog._disc_elapsed, elapsed, "the clock was not restarted")
	assert_eq(dog._disc_timer, timer, "the sniff was not restarted")
	assert_eq(dog.brain.get_emote_kind(), emote, "no new reaction")
	assert_eq(dog._disc_phase, Phase.SNIFF)
	assert_true(await _run_to_end(dog))
	assert_eq((ctx["stats"] as PuppyState).confidence, GO + GAIN, "one reward")
	assert_eq(_flag("neighborhood.mailbox"), false, "the ignored discovery earned nothing")
	_free_all(ctx)


# --- blocked ----------------------------------------------------------------------------------------

func test_a_blocked_first_step_ends_as_blocked_and_a_retry_works() -> void:
	var ctx: Dictionary = _setup("cautious", GO)
	var dog: DogController = ctx["dog"]
	var stats: PuppyState = ctx["stats"]
	var grid: WorldGrid = ctx["grid"]
	var before: Dictionary = _stats(stats)
	# Up, down and left of the dog are taken, right is the leader: nowhere to go.
	var blockers: Array[Node2D] = []
	for cell: Vector2i in [DOG_CELL + U, DOG_CELL + D, DOG_CELL + L]:
		var b: Node2D = _blocker(grid, cell)
		blockers.append(b)
		(ctx["nodes"] as Array).append(b)
	var spot: Interactable = _spot(ctx, DOG_CELL + D * 2)
	_emit(spot)
	assert_true(dog.is_held(), "the attempt starts")
	var ticks: int = _ticks_until(dog, func() -> bool: return not dog._discovery_busy)
	assert_eq(ticks, DELAY_TICKS["cautious"], "it ends right after its delay: no cell")
	assert_false(dog.is_held(), "released")
	assert_eq(dog._hold_owner, "", "nobody owns a hold")
	assert_eq(dog.brain.get_emote_kind(), "curious", "a curious shrug (the watch emote was uneasy)")
	assert_eq(_flag(), false, "no flag")
	assert_eq(_stats(stats), before, "no stat")
	assert_eq(dog.get_mover().cell, DOG_CELL, "it never moved")
	_assert_grid_ok(ctx, "blocked")
	_advance(dog, 10.0)
	assert_eq(_flag(), false, "still nothing later")
	# Retry once the way is free.
	grid.vacate(blockers[1])
	_emit(spot)
	assert_true(dog._discovery_busy, "the player can try again")
	assert_true(await _run_to_end(dog), "the retry completes")
	assert_eq(_flag(), true, "the flag after the completed retry")
	assert_eq(stats.confidence, GO + GAIN, "paid by the retry")
	assert_false(dog.is_held())
	_free_all(ctx)


func test_a_dog_still_finishing_a_step_waits_for_it_instead_of_failing() -> void:
	var ctx: Dictionary = _setup("curious", GO)
	var dog: DogController = ctx["dog"]
	assert_true(dog.get_mover().try_step(U), "the dog is mid-step (as when following the player)")
	_emit(_spot(ctx, DOG_CELL + D * 2))  # three from the dog's new cell: still within the leash
	dog.tick(SLICE)
	assert_true(dog._discovery_busy, "not blocked by its own step")
	assert_eq(dog._disc_phase, Phase.DELAY, "still waiting for its step to end")
	await _settle(dog)
	dog.tick(SLICE)
	assert_eq(dog._disc_phase, Phase.STEP_OUT, "now it steps out")
	assert_true(await _run_to_end(dog))
	assert_eq(_flag(), true)
	_free_all(ctx)


func test_a_step_that_never_finishes_ends_as_blocked_at_max_total_s() -> void:
	var ctx: Dictionary = _setup("cautious", GO)
	var dog: DogController = ctx["dog"]
	var stats: PuppyState = ctx["stats"]
	var before: Dictionary = _stats(stats)
	var limit: float = dog.needs.get_discovery("max_total_s")
	_emit(_spot(ctx, DOG_CELL + D * 2))
	dog.tick(1.5)  # the delay is over: the step starts, and no frame ever finishes it here
	assert_eq(dog._disc_phase, Phase.STEP_OUT)
	assert_true(dog.get_mover().is_moving())
	var elapsed: float = 1.5
	while elapsed + 1.0 <= limit:
		dog.tick(1.0)
		elapsed += 1.0
		assert_true(dog._discovery_busy, "still within max_total_s at %.1f s" % elapsed)
	dog.tick(1.0)  # over the limit
	assert_false(dog._discovery_busy, "timed out")
	assert_false(dog.is_held(), "released")
	assert_eq(dog._hold_owner, "")
	assert_eq(dog.brain.get_emote_kind(), "curious", "a shrug")
	assert_eq(_flag(), false, "no flag")
	assert_eq(_stats(stats), before, "no stat")
	await _settle(dog)  # the orphaned step finishes: nothing acts on it
	assert_false(dog.is_held())
	assert_eq(_flag(), false)
	_advance(dog, 10.0)
	assert_eq(_stats(stats), before)
	assert_eq(_flag(), false)
	_assert_grid_ok(ctx, "timeout")
	_free_all(ctx)


func test_a_stuck_way_back_ends_quietly_and_the_reward_stands() -> void:
	var ctx: Dictionary = _setup("playful", GO)
	var dog: DogController = ctx["dog"]
	_emit(_spot(ctx, DOG_CELL + D * 2))
	_ticks_until(dog, func() -> bool: return dog._disc_phase == Phase.STEP_OUT)
	await _settle(dog)
	_ticks_until(dog, func() -> bool: return dog._disc_phase == Phase.STEP_BACK)
	assert_eq(_flag(), true, "rewarded at the end of the sniff")
	var guard: int = 0
	while dog._discovery_busy and guard < 20:  # the way back never finishes (no frames here)
		dog.tick(1.0)
		guard += 1
	assert_false(dog._discovery_busy, "the timeout ended it")
	assert_false(dog.is_held(), "released")
	assert_true(dog.brain.get_emote_kind() != "curious", "no blocked shrug: it had finished (the playful go emote ran out)")
	assert_eq((ctx["stats"] as PuppyState).confidence, GO + GAIN, "the reward stands")
	assert_eq(_flag(), true)
	await _settle(dog)
	_free_all(ctx)


# --- every interruption ----------------------------------------------------------------------------

## The state after `kind` interrupted a sequence in `phase`. `by_other`: someone else holds the puppy.
func _assert_ended(ctx: Dictionary, by_other: bool, rewarded: bool, what: String) -> void:
	var dog: DogController = ctx["dog"]
	assert_eq(dog.is_held(), by_other, "%s: held state" % what)
	assert_eq(dog._hold_owner, "external" if by_other else "", "%s: owner" % what)
	assert_false(dog._discovery_busy, "%s: sequence over" % what)
	assert_eq(dog._disc_phase, Phase.NONE, "%s: record cleared" % what)
	assert_eq(_flag(), rewarded, "%s: flag" % what)
	assert_eq((ctx["stats"] as PuppyState).confidence, GO + (GAIN if rewarded else 0.0), "%s: Confidence" % what)
	_assert_grid_ok(ctx, what)


func _check_interruption(phase: int, kind: String) -> void:
	var what: String = "%s during phase %d" % [kind, phase]
	var ctx: Dictionary = _ctx_for(phase)
	var dog: DogController = ctx["dog"]
	var stats: PuppyState = ctx["stats"]
	var rewarded: bool = phase == Phase.STEP_BACK
	await _drive(ctx, phase)
	assert_eq(dog._disc_phase, phase, "%s: driven there" % what)
	assert_eq(_flag(), rewarded, "%s: reward only once the sniff is over" % what)
	assert_eq(stats.confidence, GO + (GAIN if rewarded else 0.0), what)
	var by_other: bool = kind == "hold"
	match kind:
		"hold":
			dog.hold()
		"release":
			assert_true(dog.release(), what)
		"setup_follow":
			assert_true(dog.setup_follow(ctx["mover"], ctx["grid"], Vector2i(3, 3), R), what)
		"leash":
			assert_true((ctx["mover"] as GridMover).place(Vector2i(11, 7)), what)
		"leader_freed":
			(ctx["leader"] as Node2D).free()
		"encounter":
			dog.encounter_probe = func() -> bool: return true
	dog.tick(0.01)
	await _settle(dog)
	_assert_ended(ctx, by_other, rewarded, what)
	var after: Dictionary = _stats(stats)
	if by_other:
		assert_true(dog.brain.is_held(), "%s: kept" % what)
	# Ten more seconds change nothing, and a foreign hold is never given back by the discovery.
	_advance(dog, 10.0)
	_assert_ended(ctx, by_other, rewarded, what + " +10 s")
	assert_eq(_stats(stats), after, "%s: no stat later" % what)
	if by_other:
		assert_true(dog.release(), "%s: the foreign owner releases it" % what)
		assert_false(dog.is_held())
	_free_all(ctx)


func test_every_interruption_ends_the_sequence_cleanly_in_every_phase() -> void:
	for phase: int in PHASES:
		for kind: String in KINDS:
			await _check_interruption(phase, kind)


func test_a_foreign_hold_keeps_the_puppy_held_for_good() -> void:
	for phase: int in PHASES:
		var ctx: Dictionary = _ctx_for(phase)
		var dog: DogController = ctx["dog"]
		await _drive(ctx, phase)
		dog.hold()
		assert_true(dog.is_held())
		assert_eq(dog._hold_owner, "external")
		await _settle(dog)
		for i: int in 200:
			dog.tick(0.05)  # ten seconds
		assert_true(dog.is_held(), "phase %d: still HELD after 10 s of ticks" % phase)
		assert_eq(dog._hold_owner, "external", "phase %d: still the foreign owner's" % phase)
		assert_eq(dog.brain.get_base_state(), PuppyBrain.State.HELD)
		assert_false(dog._discovery_busy)
		assert_eq(_flag(), phase == Phase.STEP_BACK, "phase %d: the reward only if the sniff had finished" % phase)
		_assert_grid_ok(ctx, "foreign hold %d" % phase)
		assert_true(dog.release(), "only the foreign owner releases it")
		_free_all(ctx)


func test_a_foreign_release_frees_the_puppy_as_asked_and_nothing_touches_it_later() -> void:
	var ctx: Dictionary = _ctx_for(Phase.SNIFF)
	var dog: DogController = ctx["dog"]
	await _drive(ctx, Phase.SNIFF)
	assert_true(dog.release())
	assert_false(dog.is_held())
	# A foreign hold taken right after is not stolen back or released by the dead sequence.
	dog.hold()
	_advance(dog, 10.0)
	assert_true(dog.is_held(), "the new, foreign hold stays")
	assert_eq(dog._hold_owner, "external")
	assert_eq(_flag(), false)
	_free_all(ctx)


func test_the_encounter_becoming_active_releases_the_discovery_holds_only() -> void:
	var ctx: Dictionary = _ctx_for(Phase.SNIFF)
	var dog: DogController = ctx["dog"]
	await _drive(ctx, Phase.SNIFF)
	dog.encounter_probe = func() -> bool: return true
	dog.tick(0.01)
	assert_false(dog.is_held(), "released for the encounter")
	assert_eq(_flag(), false)
	_free_all(ctx)


# --- detach and tree exit end the sequence's own hold (QA F2) ---------------------------------------------

## A dog driven to the start of `phase` through the real E path, then taken off its leader by `kind`
## ("detach" = detach_from_player(), "exit" = removed from the tree outside a router transition). Nothing may
## stay held, owned or pending, and ten seconds of ticks (also after a re-add) pay and move nothing.
func _check_gone(phase: int, kind: String) -> void:
	var what: String = "%s during phase %d" % [kind, phase]
	var ctx: Dictionary = _ctx_for(phase)
	var dog: DogController = ctx["dog"]
	var stats: PuppyState = ctx["stats"]
	var poses: Array = []
	dog.pose_changed.connect(func(p: String) -> void: poses.append(p))
	await _drive(ctx, phase)
	assert_eq(dog._hold_owner, "discovery", "%s: this lane held it" % what)
	await _settle(dog)
	var before: Dictionary = _stats(stats)
	if kind == "detach":
		dog.detach_from_player()
	else:
		_tree().root.remove_child(dog)
	assert_false(dog.is_held(), "%s: not held" % what)
	assert_eq(dog.brain.get_base_state(), PuppyBrain.State.FOLLOW, what)
	assert_eq(dog._hold_owner, "", "%s: owner empty" % what)
	assert_false(dog._discovery_busy, "%s: sequence over" % what)
	assert_eq(dog._disc_phase, Phase.NONE, "%s: record cleared" % what)
	assert_eq(dog._held_leader, null, "%s: leader forgotten" % what)
	assert_eq(dog.get_pose(), "stand", what)
	assert_eq(poses, [], "%s: a discovery never changed the pose" % what)
	var cell: Vector2i = dog.get_mover().cell
	if kind == "exit":
		_tree().root.add_child(dog)
		assert_true(dog.setup_follow(ctx["mover"], ctx["grid"], cell, R), "%s: re-set up" % what)
	for i: int in 40:
		dog.tick(0.25)
		await _settle(dog)
	assert_false(dog.is_held(), "%s: still free" % what)
	assert_eq(dog.get_mover().cell, cell, "%s: the dead sequence moved nothing" % what)
	assert_eq(_stats(stats), before, "%s: nothing paid" % what)
	assert_eq(_flag(), phase == Phase.STEP_BACK, "%s: no new flag" % what)
	_free_all(ctx)


func test_detach_and_tree_exit_leave_no_discovery_hold_behind() -> void:
	for phase: int in [Phase.STEP_OUT, Phase.SNIFF]:
		for kind: String in ["detach", "exit"]:
			await _check_gone(phase, kind)


# --- scene change, freed dog, cancel after the reward --------------------------------------------------

func test_a_scene_change_mid_sequence_leaves_nothing_held_and_no_reward() -> void:
	var host := Node2D.new()
	host.name = "DogDiscoveryTestWorldHost"
	var router: SceneRouterScript = SceneRouterScript.new()
	router.fade_time = 0.01
	_tree().root.add_child(router)
	router.load_registry()
	_tree().root.add_child(host)
	router.set_world_parent(host)
	var player: Node = PlayerScene.instantiate()
	player.get_mover().step_time = 0.02
	router.set_player(player)
	var flags: Dictionary = GameState.flags.duplicate(true)
	var ui := FakeUI.new()
	_tree().root.add_child(ui)
	var stats: PuppyState = PuppyState.from_balance()
	stats.temperament_id = "cautious"
	stats.set_stat("confidence", GO)
	var dog: DogController = DogScene.instantiate()
	dog.auto_tick = false
	dog.state = stats
	dog.ui = ui
	dog.get_mover().step_time = 0.02
	dog.attach_to_player(router)
	var done: Dictionary = {"v": false}
	var go := func(scene_id: String, spawn: String) -> void:
		done["v"] = false
		var run := func() -> void:
			await router.go_to(scene_id, spawn)
			done["v"] = true
		run.call()
		var frames: int = 0
		while not done["v"] and frames < 400:
			await _tree().process_frame
			frames += 1
		assert_true(done["v"], "go_to(%s) finished" % scene_id)
	await go.call("house", "start")
	dog.apply_temperament("cautious")
	var spot: Interactable = Interactable.new()
	spot.interaction_id = DISCOVERY_ID
	spot.cells = [dog.get_mover().cell + Vector2i(0, 2)] as Array[Vector2i]
	spot.ui = ui
	spot.add_to_group(DogController.DISCOVERY_GROUP)
	_tree().root.add_child(spot)
	_emit(spot)
	assert_true(dog._discovery_busy, "the sequence is running in the house (cautious: in its delay)")
	assert_true(dog.is_held())
	var before: Dictionary = _stats(stats)
	await go.call("neighborhood", "from_house")
	assert_false(dog.is_held(), "nothing is HELD into the next world")
	assert_eq(dog._hold_owner, "")
	assert_false(dog._discovery_busy, "the sequence is gone")
	assert_eq(dog._disc_phase, Phase.NONE)
	assert_eq(dog.get_parent(), router.get_world().get_node("Actors"))
	assert_true(dog.follow.is_bound(), "a follower of the player in the new world")
	assert_eq(_flag(), false, "no reward")
	assert_eq(_stats(stats), before)
	for i: int in 40:
		dog.tick(0.5)  # 20 s: the dead sequence does nothing
	assert_false(dog._discovery_busy)
	assert_eq(_flag(), false)
	assert_eq(stats.confidence, GO)
	dog.detach_from_player()
	spot.free()
	ui.free()
	host.queue_free()
	router.queue_free()
	await _tree().process_frame
	GameState.flags = flags


func test_a_freed_dog_leaves_nothing_behind() -> void:
	for phase: int in PHASES:
		var ctx: Dictionary = _ctx_for(phase)
		var dog: DogController = ctx["dog"]
		var stats: PuppyState = ctx["stats"]
		await _drive(ctx, phase)
		var before: Dictionary = _stats(stats)
		var rewarded: bool = phase == Phase.STEP_BACK
		var cell: Vector2i = dog.get_mover().cell
		var grid: WorldGrid = ctx["grid"]
		dog.free()
		for i: int in 8:
			await _tree().process_frame  # the scene advances: no step callback, tween or timer fires
		assert_eq(grid.get_occupant(cell), null, "phase %d: the dog left the grid" % phase)
		assert_eq(_flag(), rewarded, "phase %d: no reward from a dead dog (only one already given)" % phase)
		assert_eq(_stats(stats), before, "phase %d: no stat" % phase)
		_free_all(ctx)


func test_a_cancel_after_the_reward_keeps_it() -> void:
	for kind: String in ["hold", "release", "encounter"]:
		var ctx: Dictionary = _setup("curious", GO)
		var dog: DogController = ctx["dog"]
		await _drive(ctx, Phase.STEP_BACK)
		assert_eq(_flag(), true, "%s: rewarded" % kind)
		match kind:
			"hold":
				dog.hold()
			"release":
				dog.release()
			"encounter":
				dog.encounter_probe = func() -> bool: return true
		dog.tick(0.01)
		await _settle(dog)
		assert_eq(_flag(), true, "%s: the reward is kept" % kind)
		assert_eq((ctx["stats"] as PuppyState).confidence, GO + GAIN, "%s: and not paid twice" % kind)
		_advance(dog, 10.0)
		assert_eq((ctx["stats"] as PuppyState).confidence, GO + GAIN, kind)
		_free_all(ctx)


# --- a dog already beside the discovery sniffs in place ------------------------------------------------

func _in_place_ctx(temperament: String = "curious") -> Dictionary:
	var ctx: Dictionary = _setup(temperament, GO)
	_emit(_spot(ctx, DOG_CELL + D))  # right beside the dog
	return ctx


func test_an_adjacent_dog_sniffs_in_place_and_is_rewarded_once() -> void:
	for temperament: String in TEMPERAMENTS:
		var ctx: Dictionary = _in_place_ctx(temperament)
		var dog: DogController = ctx["dog"]
		var stats: PuppyState = ctx["stats"]
		var mover: GridMover = dog.get_mover()
		var steps: Array[int] = [0]
		mover.step_started.connect(func(_f: Vector2i, _t: Vector2i) -> void: steps[0] += 1)
		var before: Dictionary = _stats(stats)
		assert_true(dog.is_held(), "%s: held" % temperament)
		var ticks: int = _ticks_until(dog, func() -> bool: return dog._disc_phase == Phase.SNIFF)
		assert_eq(ticks, DELAY_TICKS[temperament], "%s: its style delay, then the sniff" % temperament)
		assert_false(mover.is_moving(), "%s: no step" % temperament)
		assert_eq(mover.facing, D, "%s: turned toward the discovery" % temperament)
		assert_true(dog._discovery_busy, "%s: not blocked" % temperament)
		assert_eq(_flag(), false, "%s: nothing before the end of the sniff" % temperament)
		assert_eq(_stats(stats), before, temperament)
		var sniff_ticks: int = int(round(dog.data.get_timing("sniff_s") / SLICE))
		for i: int in sniff_ticks - 1:
			dog.tick(SLICE)
			assert_eq(_flag(), false, "%s: still sniffing" % temperament)
			assert_eq(stats.confidence, GO, temperament)
		dog.tick(SLICE)
		assert_eq(_flag(), true, "%s: the flag at the end of the sniff" % temperament)
		var expected: Dictionary = before.duplicate()
		expected["confidence"] = GO + GAIN
		assert_eq(_stats(stats), expected, "%s: only Confidence, once" % temperament)
		assert_false(dog.is_held(), "%s: released directly (no way back)" % temperament)
		assert_eq(dog._hold_owner, "", temperament)
		assert_false(dog._discovery_busy, temperament)
		assert_eq(mover.cell, DOG_CELL, "%s: never moved" % temperament)
		assert_eq(steps[0], 0, "%s: not one step" % temperament)
		_assert_grid_ok(ctx, "in place " + temperament)
		_advance(dog, 10.0)
		assert_eq(stats.confidence, GO + GAIN, "%s: no second payment" % temperament)
		_free_all(ctx)


func test_an_adjacent_repeat_gives_no_second_reward() -> void:
	var ctx: Dictionary = _in_place_ctx()
	var dog: DogController = ctx["dog"]
	var stats: PuppyState = ctx["stats"]
	var spot: Interactable = ctx["nodes"][3]
	assert_true(await _run_to_end(dog))
	assert_eq(stats.confidence, GO + GAIN)
	_emit(spot)
	assert_true(dog.is_held(), "it investigates again")
	assert_true(await _run_to_end(dog))
	assert_eq(stats.confidence, GO + GAIN, "not paid twice")
	assert_eq(_flag(), true)
	assert_false(dog.is_held())
	_free_all(ctx)


func test_an_interruption_mid_in_place_sniff_pays_nothing_and_keeps_a_foreign_hold() -> void:
	var ctx: Dictionary = _in_place_ctx()
	var dog: DogController = ctx["dog"]
	var stats: PuppyState = ctx["stats"]
	_ticks_until(dog, func() -> bool: return dog._disc_phase == Phase.SNIFF)
	dog.tick(SLICE)
	assert_eq(_flag(), false)
	dog.hold()
	_advance(dog, 10.0)
	assert_true(dog.is_held(), "the foreign hold is kept")
	assert_eq(dog._hold_owner, "external")
	assert_false(dog._discovery_busy)
	assert_eq(_flag(), false, "no reward")
	assert_eq(stats.confidence, GO)
	assert_true(dog.release())
	_free_all(ctx)
	# The encounter ending it mid-sniff pays nothing either.
	var ctx2: Dictionary = _in_place_ctx()
	var dog2: DogController = ctx2["dog"]
	_ticks_until(dog2, func() -> bool: return dog2._disc_phase == Phase.SNIFF)
	dog2.encounter_probe = func() -> bool: return true
	dog2.tick(SLICE)
	assert_false(dog2.is_held(), "released")
	assert_eq(_flag(), false)
	assert_eq((ctx2["stats"] as PuppyState).confidence, GO)
	_free_all(ctx2)


func test_a_boxed_in_dog_that_is_not_adjacent_is_still_blocked() -> void:
	var ctx: Dictionary = _setup("curious", GO)
	var dog: DogController = ctx["dog"]
	var grid: WorldGrid = ctx["grid"]
	for cell: Vector2i in [DOG_CELL + U, DOG_CELL + D, DOG_CELL + L]:
		(ctx["nodes"] as Array).append(_blocker(grid, cell))
	_emit(_spot(ctx, DOG_CELL + D * 2))  # two away: not adjacent
	dog.tick(SLICE)
	assert_false(dog._discovery_busy, "ended")
	assert_false(dog.is_held())
	assert_eq(dog.brain.get_emote_kind(), "curious", "the shrug")
	assert_eq(_flag(), false)
	assert_eq((ctx["stats"] as PuppyState).confidence, GO)
	_free_all(ctx)

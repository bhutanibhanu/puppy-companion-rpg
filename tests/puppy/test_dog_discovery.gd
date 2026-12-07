## puppy-m2 T10: DogController discovery plan and the watch reaction (design.md §4.4). The ONLY trigger is
## Events.interaction_requested(target), as for the notice reaction: a target in the group `discovery` with a
## non-empty interaction_id and a first cell gets exactly one reaction path (the watch reaction), never also
## the notice reaction. In this task both `go` and watch-only show only the watch reaction: no hold, no step,
## no stat, no flag. T11 extends this file with the investigation sequence, reusing `_setup()` and `_spot()`.
## Fixtures: a real scripts/core/interactable.gd node (its dialogue UI is a fake that returns at once), a
## GridMover leader, a dog with an injected PuppyState (no GameState), all under the tree root. No awaits.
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
## PuppyState (Confidence `confidence`, Stress `stress`). Returns {grid, leader, mover, dog, stats, ui, nodes}.
## `nodes` is everything to free with _free_all().
func _setup(temperament: String = "curious", confidence: float = 50.0, stress: float = 0.0) -> Dictionary:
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
	return {"grid": grid, "leader": leader, "mover": mover, "dog": dog, "stats": stats, "ui": ui, "nodes": [dog, leader, ui]}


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


func test_go_in_this_task_shows_the_watch_reaction_only() -> void:
	# A confident, calm puppy has plan.go: T10 starts nothing (the investigation hook is a stub).
	for temperament: String in TEMPERAMENTS:
		var ctx: Dictionary = _setup(temperament, 80.0, 0.0)
		var dog: DogController = ctx["dog"]
		assert_true(PuppyNeeds.discovery_plan(80.0, false, temperament, dog.needs)["go"], "%s: go" % temperament)
		var before: Dictionary = _snapshot(ctx["stats"])
		_emit(_spot(ctx, DOG_CELL + D))
		assert_eq(dog.brain.get_emote_kind(), WATCH_KIND[temperament], "%s: the watch emote" % temperament)
		assert_false(dog.is_held(), "%s: no hold" % temperament)
		assert_eq(dog._hold_owner, "", "%s: no owner" % temperament)
		assert_eq(dog.get_mover().cell, DOG_CELL, "%s: no step" % temperament)
		assert_eq(_snapshot(ctx["stats"]), before, "%s: no stat" % temperament)
		assert_eq(GameState.get_flag("puppy.discovered." + DISCOVERY_ID, false), false, "%s: no flag" % temperament)
		_free_all(ctx)

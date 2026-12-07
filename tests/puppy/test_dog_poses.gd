## puppy-m2 T6: the DogController's needs conditions (stressed / tired fed to the brain each tick,
## hysteresis, encounter suspension), the pose API (get_pose, pose_changed, POSES) and the
## code-built PoseCue. The published art interface (docs/lanes/puppy.md) is pinned here.
## Time is deterministic: dogs have auto_tick = false and the test calls tick(dt). Stats come from
## an injected PuppyState, so GameState is untouched. No awaits except one budgeted frame wait.
extends "res://tests/test_case.gd"

const DogController := preload("res://scripts/puppy/dog_controller.gd")
const DogScene := preload("res://scenes/actors/dog/dog.tscn")
const GridMover := preload("res://scripts/core/grid_mover.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const PuppyState := preload("res://scripts/core/puppy_state.gd")

const BOUNDS: Rect2i = Rect2i(0, 0, 12, 8)
const LEADER_CELL: Vector2i = Vector2i(5, 3)
const DOG_CELL: Vector2i = Vector2i(4, 3)
const R: Vector2i = Vector2i.RIGHT
const DT: float = 0.25
## Idle stretch long enough for the lie down delay (2.5 s) after the 0.5 s idle_delay_s.
const LIE_TICKS: int = 12


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


## A bare leader (Node2D + GridMover) set up on `grid`.
func _leader(grid: WorldGrid) -> Node2D:
	var actor := Node2D.new()
	var mover: GridMover = GridMover.new()
	mover.name = "GridMover"
	mover.step_time = 0.02
	actor.add_child(mover)
	_tree().root.add_child(actor)
	assert_true(mover.setup(grid, LEADER_CELL, R), "leader set up")
	return actor


## A dog of `temperament` following `leader` on DOG_CELL with its own PuppyState `stats`.
func _dog(grid: WorldGrid, leader: Node2D, temperament: String, stats: PuppyState,
		cell: Vector2i = DOG_CELL) -> DogController:
	var dog: DogController = DogScene.instantiate()
	dog.auto_tick = false
	dog.state = stats
	dog.encounter_probe = func() -> bool: return false
	_tree().root.add_child(dog)
	assert_true(dog.setup_follow(leader.get_node("GridMover") as GridMover, grid, cell, R), "dog set up")
	dog.apply_temperament(temperament)
	return dog


func _free(nodes: Array) -> void:
	for n: Variant in nodes:
		if is_instance_valid(n):
			(n as Node).free()


func _stats(stress: float, energy: float) -> PuppyState:
	var stats := PuppyState.new()
	stats.set_stat("stress", stress)
	stats.set_stat("energy", energy)
	return stats


## Ticks the dog `count` times by DT.
func _ticks(dog: DogController, count: int) -> void:
	for i: int in count:
		dog.tick(DT)


## Records every pose_changed emission with the get_pose() value seen at emission time.
func _record(dog: DogController) -> Array:
	var log: Array = []
	dog.pose_changed.connect(func(pose: String) -> void: log.append([pose, dog.get_pose()]))
	return log


## A tired puppy, cautious (stay_close every 4 s, so the lie down delay is the first thing to
## happen), idle and lying after LIE_TICKS ticks. Returns [grid, leader, dog].
func _lying(stats: PuppyState = null) -> Array:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var leader: Node2D = _leader(grid)
	var dog: DogController = _dog(grid, leader, "cautious", stats if stats != null else _stats(0.0, 20.0))
	_ticks(dog, LIE_TICKS)
	return [grid, leader, dog]


# --- The published constants and defaults -------------------------------------------------------

func test_published_names_and_defaults() -> void:
	assert_eq(DogController.POSES, ["stand", "sit", "lie_down"] as Array[String], "the three pose ids")
	var dog: DogController = DogScene.instantiate()
	dog.auto_tick = false
	assert_true(dog.pose_cue_enabled, "pose_cue_enabled defaults to true")
	assert_true(dog.leash_line_enabled, "leash_line_enabled defaults to true")
	assert_true(dog.has_signal("pose_changed"), "the signal exists")
	assert_eq(dog.get_pose(), "stand", "stand by default")
	assert_eq(dog._plan_pose, "", "no plan pose by default")
	dog.free()


func test_lie_down_delay_comes_from_needs_data() -> void:
	var dog: DogController = DogScene.instantiate()
	dog.auto_tick = false
	assert_eq(dog.brain.get_lie_down_after(), dog.needs.get_energy("lie_down_after_s"), "set once at _init")
	dog.free()


# --- Conditions: stress ------------------------------------------------------------------------

func test_stress_crosses_50_and_clears_at_40() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var leader: Node2D = _leader(grid)
	var stats: PuppyState = _stats(0.0, 100.0)
	var dog: DogController = _dog(grid, leader, "curious", stats)
	dog.tick(0.5)  # idle_delay_s: now IDLE
	assert_eq(dog.get_state(), DogController.PuppyBrain.State.IDLE, "idle")
	assert_false(dog.brain.is_stressed(), "calm")
	stats.set_stat("stress", 49.0)
	dog.tick(0.0)
	assert_false(dog.brain.is_stressed(), "49 is below the line")
	stats.set_stat("stress", 50.0)
	dog.tick(0.0)
	assert_true(dog.brain.is_stressed(), "50 turns it on")
	stats.set_stat("stress", 45.0)
	dog.tick(0.0)
	assert_true(dog.brain.is_stressed(), "45 holds it (hysteresis)")
	stats.set_stat("stress", 40.0)
	dog.tick(0.0)
	assert_false(dog.brain.is_stressed(), "40 clears it")
	assert_false(dog.brain.is_tired(), "never tired at full energy")
	_free([dog, leader])


func test_stress_changes_the_idle_action_and_the_emote() -> void:
	# A curious puppy sniffs when calm: its first idle action (2 s) is a sniff.
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var leader: Node2D = _leader(grid)
	var calm: DogController = _dog(grid, leader, "curious", _stats(0.0, 100.0))
	calm.tick(0.5)
	_ticks(calm, 8)  # 2 s
	assert_eq(calm.brain.get_activity(), "sniff", "calm and curious: sniffs")
	# The same puppy stressed stays close: no sniff, no step, the uneasy idle emote at action 2.
	var stressed: DogController = _dog(grid, leader, "curious", _stats(60.0, 100.0), Vector2i(4, 4))
	var cell: Vector2i = stressed.get_mover().cell
	stressed.tick(0.5)
	_ticks(stressed, 8)  # 2 s: the first action
	assert_eq(stressed.brain.get_activity(), "stay_close", "stressed: stays close instead of sniffing")
	assert_eq(stressed.describe(), stressed.data.describe("idle_stay_close", "The puppy"), "describe says so")
	assert_eq(stressed.get_mover().cell, cell, "it did not wander")
	assert_eq(stressed.get_emote_text(), "", "no emote at the first action")
	_ticks(stressed, 8)  # 4 s: the second action starts the idle emote
	assert_eq(stressed.get_emote_text(), stressed.data.get_emote("uneasy"), "the `...` emote")
	# Clearing the stress brings the temperament's own action back from the next cycle.
	stressed.state.set_stat("stress", 10.0)
	_ticks(stressed, 8)
	assert_false(stressed.brain.is_stressed(), "cleared")
	assert_eq(stressed.brain.get_activity(), "sniff", "curious again")
	_free([calm, stressed, leader])


# --- Conditions: tired and lying down ----------------------------------------------------------

func test_tired_puppy_lies_down_after_the_delay_and_stands_when_the_leader_steps() -> void:
	var parts: Array = _lying()
	var grid: WorldGrid = parts[0]
	var leader: Node2D = parts[1]
	var dog: DogController = parts[2]
	assert_true(dog.brain.is_tired(), "tired at energy 20")
	assert_eq(dog.get_pose(), "lie_down", "lying after the delay")
	assert_eq(dog.describe(), dog.data.describe("idle_lie_down", "The puppy"), "describe says lying")
	assert_eq(dog.get_emote_text(), dog.data.get_emote("sleepy"), "the sleepy emote shows")
	# Not before the delay: a fresh tired puppy is still standing 2 s into its idle stretch.
	var early: DogController = _dog(grid, leader, "cautious", _stats(0.0, 20.0), Vector2i(4, 4))
	early.tick(0.5)
	_ticks(early, 8)
	assert_eq(early.get_pose(), "stand", "2 s of idle is below the 2.5 s delay")
	# The leader steps: the dog stands up.
	var mover: GridMover = leader.get_node("GridMover") as GridMover
	assert_true(mover.try_step(R), "leader steps")
	dog.tick(DT)
	assert_eq(dog.get_pose(), "stand", "up when the leader moves")
	assert_false(dog.brain.get_activity() == "lie_down", "no longer lying")
	_free([early, dog, leader])


func test_a_rested_puppy_never_lies_down() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var leader: Node2D = _leader(grid)
	var dog: DogController = _dog(grid, leader, "cautious", _stats(0.0, 100.0))
	_ticks(dog, 24)
	assert_eq(dog.get_pose(), "stand", "rested: stands")
	_free([dog, leader])


func test_a_reaction_over_a_lying_puppy_still_reports_lie_down() -> void:
	var parts: Array = _lying()
	var dog: DogController = parts[2]
	var log: Array = _record(dog)
	assert_true(dog.react("excited"), "react")
	assert_eq(dog.get_state(), DogController.PuppyBrain.State.REACT, "REACT overlay")
	assert_eq(dog.get_pose(), "lie_down", "still lying")
	dog.tick(DT)
	assert_eq(log.size(), 0, "no pose change for the overlay")
	_free([dog, parts[1]])


# --- pose_changed ------------------------------------------------------------------------------

func test_pose_changed_fires_once_per_change_after_get_pose_returns_it() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var leader: Node2D = _leader(grid)
	var dog: DogController = _dog(grid, leader, "cautious", _stats(0.0, 20.0))
	var log: Array = _record(dog)
	_ticks(dog, 4)
	assert_eq(log.size(), 0, "no change while standing")
	_ticks(dog, LIE_TICKS)  # lies down on the way, then keeps ticking
	assert_eq(log, [["lie_down", "lie_down"]], "once, and get_pose() already said lie_down")
	_ticks(dog, 8)
	assert_eq(log.size(), 1, "never for a repeat")
	assert_true(leader.get_node("GridMover").try_step(R), "leader steps")
	dog.tick(DT)
	dog.tick(DT)
	assert_eq(log, [["lie_down", "lie_down"], ["stand", "stand"]], "once more on standing up")
	_free([dog, leader])


func test_pose_changed_for_a_plan_pose_and_an_invalid_one() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var leader: Node2D = _leader(grid)
	var dog: DogController = _dog(grid, leader, "cautious", _stats(0.0, 100.0))
	var log: Array = _record(dog)
	dog._plan_pose = "fly"
	dog._sync_pose()
	assert_eq(dog.get_pose(), "stand", "an id outside POSES is ignored")
	assert_eq(log.size(), 0, "and reports nothing")
	dog._plan_pose = "sit"
	dog._sync_pose()
	dog._sync_pose()
	assert_eq(dog.get_pose(), "sit", "a plan pose is reported")
	assert_eq(log, [["sit", "sit"]], "once, not again for the repeat sync")
	dog._plan_pose = ""
	dog._sync_pose()
	assert_eq(log, [["sit", "sit"], ["stand", "stand"]], "and back to stand")
	_free([dog, leader])


func test_hold_stands_a_lying_puppy_up_at_once() -> void:
	var parts: Array = _lying()
	var dog: DogController = parts[2]
	var log: Array = _record(dog)
	dog.hold()
	assert_eq(dog.get_pose(), "stand", "held: not lying")
	assert_eq(log, [["stand", "stand"]], "reported at once, without a tick")
	assert_false(dog._pose_cue.visible, "PoseCue followed")
	_free([dog, parts[1]])


func test_conditions_are_fed_while_held_too() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var leader: Node2D = _leader(grid)
	var stats: PuppyState = _stats(0.0, 100.0)
	var dog: DogController = _dog(grid, leader, "cautious", stats)
	dog.hold()
	stats.set_stat("stress", 70.0)
	dog.tick(DT)
	assert_true(dog.brain.is_stressed(), "the held tick path feeds the conditions")
	assert_eq(dog.get_pose(), "stand", "held never lies down")
	_free([dog, leader])


# --- PoseCue -----------------------------------------------------------------------------------

func test_pose_cue_is_built_in_code_with_the_published_geometry() -> void:
	var dog: DogController = DogScene.instantiate()
	dog.auto_tick = false
	assert_false(dog.has_node("PoseCue"), "not in the scene file")
	_tree().root.add_child(dog)
	var cue: ColorRect = dog.get_node("PoseCue") as ColorRect
	assert_true(cue != null, "a ColorRect named PoseCue")
	assert_eq(cue.get_parent(), dog, "child of the dog")
	assert_eq(cue.position, Vector2(-8, 0), "lower half: position")
	assert_eq(cue.size, Vector2(16, 8), "lower half: size")
	assert_eq(cue.mouse_filter, Control.MOUSE_FILTER_IGNORE, "never eats the mouse")
	assert_false(cue.visible, "hidden while standing")
	assert_true(cue.get_index() > dog.get_body().get_index(), "above Body")
	assert_true(cue.get_index() < dog.get_node("FacingIndicator").get_index(), "below the FacingIndicator")
	assert_true(cue.get_index() < dog.get_node("Emote").get_index(), "below the Emote")
	dog.free()


func test_pose_cue_visibility_per_pose_and_with_the_switch_off() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var leader: Node2D = _leader(grid)
	var dog: DogController = _dog(grid, leader, "cautious", _stats(0.0, 100.0))
	var cue: ColorRect = dog.get_node("PoseCue") as ColorRect
	assert_false(cue.visible, "stand: hidden")
	dog._plan_pose = "sit"
	dog._sync_pose()
	assert_true(cue.visible, "sit: shown")
	dog._plan_pose = "lie_down"
	dog._sync_pose()
	assert_true(cue.visible, "lie_down: shown")
	dog.pose_cue_enabled = false
	assert_false(cue.visible, "switched off while shown: hidden at once")
	dog._plan_pose = "sit"
	dog._sync_pose()
	assert_false(cue.visible, "a pose change never re-shows it")
	dog._plan_pose = ""
	dog._sync_pose()
	dog._plan_pose = "lie_down"
	dog._sync_pose()
	assert_false(cue.visible, "not even for a new non-stand pose")
	dog.pose_cue_enabled = true
	assert_true(cue.visible, "switched back on: shown for the current pose")
	dog._plan_pose = ""
	dog._sync_pose()
	assert_false(cue.visible, "stand: hidden again")
	_free([dog, leader])


func test_pose_cue_stays_hidden_when_disabled_before_the_dog_enters_the_tree() -> void:
	var dog: DogController = DogScene.instantiate()
	dog.auto_tick = false
	dog.pose_cue_enabled = false  # art sets it early, in Visual._ready
	_tree().root.add_child(dog)
	dog._plan_pose = "lie_down"
	dog._sync_pose()
	assert_false((dog.get_node("PoseCue") as ColorRect).visible, "never shown")
	dog.free()


func test_a_lying_puppy_shows_the_cue_and_standing_hides_it() -> void:
	var parts: Array = _lying()
	var dog: DogController = parts[2]
	assert_true((dog.get_node("PoseCue") as ColorRect).visible, "lying: shown")
	assert_true((parts[1].get_node("GridMover") as GridMover).try_step(R), "leader steps")
	dog.tick(DT)
	assert_false((dog.get_node("PoseCue") as ColorRect).visible, "standing: hidden")
	_free([dog, parts[1]])


func test_body_and_the_grid_are_untouched_by_a_pose() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var leader: Node2D = _leader(grid)
	var dog: DogController = _dog(grid, leader, "cautious", _stats(0.0, 20.0))
	var body: ColorRect = dog.get_body()
	var position: Vector2 = body.position
	var size: Vector2 = body.size
	var color: Color = body.color
	var mover: GridMover = dog.get_mover()
	var cell: Vector2i = mover.cell
	var facing: Vector2i = mover.facing
	var world_pos: Vector2 = dog.position
	_ticks(dog, LIE_TICKS)
	assert_eq(dog.get_pose(), "lie_down", "lying")
	assert_eq(body.position, position, "Body position")
	assert_eq(body.size, size, "Body size")
	assert_eq(body.color, color, "Body color")
	assert_eq(mover.cell, cell, "grid cell")
	assert_eq(mover.facing, facing, "facing")
	assert_false(mover.is_moving(), "no step")
	assert_eq(dog.position, world_pos, "root position")
	assert_true(grid.is_blocked(cell, leader), "the dog still occupies its cell")
	_free([dog, leader])


# --- Encounter and NPC dogs --------------------------------------------------------------------

func test_encounter_forces_the_conditions_off_and_resets_the_levels() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var leader: Node2D = _leader(grid)
	var stats: PuppyState = _stats(60.0, 20.0)
	var dog: DogController = _dog(grid, leader, "cautious", stats)
	var active: Array = [false]
	dog.encounter_probe = func() -> bool: return active[0]
	dog.tick(DT)
	assert_true(dog.brain.is_stressed() and dog.brain.is_tired(), "both on while allowed")
	active[0] = true
	dog.tick(DT)
	assert_false(dog.brain.is_stressed(), "stress forced off")
	assert_false(dog.brain.is_tired(), "tiredness forced off")
	assert_eq(dog._levels, {"stressed": false, "tired": false}, "levels reset")
	# Between the lines the hysteresis would hold a carried level; a reset level stays off.
	stats.set_stat("stress", 45.0)
	stats.set_stat("energy", 35.0)
	active[0] = false
	dog.tick(DT)
	assert_false(dog.brain.is_stressed(), "nothing carried over: 45 is not enough from a fresh start")
	assert_false(dog.brain.is_tired(), "nor 35")
	_free([dog, leader])


func test_encounter_active_never_lies_down() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var leader: Node2D = _leader(grid)
	var dog: DogController = _dog(grid, leader, "cautious", _stats(0.0, 20.0))
	dog.encounter_probe = func() -> bool: return true
	_ticks(dog, 2 * LIE_TICKS)
	assert_eq(dog.get_pose(), "stand", "no lie down during the encounter")
	_free([dog, leader])


func test_an_encounter_starting_ends_a_lie_down_in_progress() -> void:
	var parts: Array = _lying()
	var dog: DogController = parts[2]
	var active: Array = [false]
	dog.encounter_probe = func() -> bool: return active[0]
	assert_eq(dog.get_pose(), "lie_down", "lying, the player standing still")
	assert_true(dog._pose_cue.visible, "the z cue shows")
	var log: Array = _record(dog)
	active[0] = true
	dog.tick(DT)
	assert_eq(dog.get_pose(), "stand", "up at once for the encounter")
	assert_eq(log, [["stand", "stand"]], "pose_changed fired once, after get_pose() said stand")
	assert_false(dog._pose_cue.visible, "PoseCue hidden")
	assert_false(dog.brain.get_activity() == "lie_down", "the activity ended")
	# Ten seconds of the encounter: never lies down again, no further pose change.
	_ticks(dog, 40)
	assert_eq(dog.get_pose(), "stand", "no new lie down while the encounter is active")
	assert_eq(log.size(), 1, "no further pose_changed")
	# The encounter ends: no catch-up, a fresh idle stretch (2.5 s of it) first.
	active[0] = false
	_ticks(dog, 8)  # 2 s
	assert_eq(dog.get_pose(), "stand", "no immediate lie down after the encounter")
	_ticks(dog, 8)
	assert_eq(dog.get_pose(), "lie_down", "a still-tired puppy lies down again after a fresh stretch")
	assert_eq(log.size(), 2, "one more pose_changed")
	_free([dog, parts[1]])


func test_an_encounter_leaves_a_homecoming_plan_pose_alone() -> void:
	var parts: Array = _lying()
	var dog: DogController = parts[2]
	dog.brain.end_activity("lie_down")
	dog._plan_pose = "lie_down"  # a homecoming's pose is a plan pose, not the idle activity
	dog.encounter_probe = func() -> bool: return true
	dog.tick(DT)
	assert_eq(dog.get_pose(), "lie_down", "the plan pose is not the needs behavior")
	_free([dog, parts[1]])


func test_npc_dog_runs_none_of_it() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var leader: Node2D = _leader(grid)
	var stats: PuppyState = _stats(90.0, 0.0)
	var dog: DogController = DogScene.instantiate()
	dog.auto_tick = false
	dog.state = stats
	dog.configure("Cooper", "cautious", Color.WHITE)
	_tree().root.add_child(dog)
	assert_true(dog.setup_follow(leader.get_node("GridMover") as GridMover, grid, DOG_CELL, R), "npc dog set up")
	var log: Array = _record(dog)
	_ticks(dog, 2 * LIE_TICKS)
	assert_false(dog.brain.is_stressed(), "no stressed condition")
	assert_false(dog.brain.is_tired(), "no tired condition")
	assert_eq(dog.get_pose(), "stand", "pose always stand")
	assert_eq(log.size(), 0, "no pose_changed")
	assert_false((dog.get_node("PoseCue") as ColorRect).visible, "PoseCue never shown")
	dog._plan_pose = "sit"
	dog._sync_pose()
	assert_eq(dog.get_pose(), "stand", "not even with a plan pose")
	_free([dog, leader])

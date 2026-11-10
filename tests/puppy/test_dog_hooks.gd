## puppy-m1 T5: DogController hooks (hold / approach / retreat / release / react), NPC-dog mode,
## describe() and behavior_changed. On a small WorldGrid with a bare leader GridMover, like
## test_dog_controller.gd. Time is deterministic: every dog has auto_tick = false and the test
## calls tick(dt). Only GridMover steps need real frames, and every wait has a time budget
## (_wait_until). Each test frees what it created and restores GameState if it changed it.
extends "res://tests/test_case.gd"

const DogController := preload("res://scripts/puppy/dog_controller.gd")
const DogScene := preload("res://scenes/actors/dog/dog.tscn")
const PuppyBrain := preload("res://scripts/puppy/puppy_brain.gd")
const TrailFollow := preload("res://scripts/puppy/trail_follow.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const SceneRouterScript := preload("res://scripts/core/scene_router.gd")
const PlayerScene := preload("res://scenes/actors/player/player.tscn")
const PlayerController := preload("res://scripts/core/player_controller.gd")

## 12 x 8 cells, (0,0)..(11,7).
const BOUNDS: Rect2i = Rect2i(0, 0, 12, 8)
const STEP: float = 0.02
const FADE: float = 0.01
const WAIT_MS: int = 3000
## Brain tick size for _run (exact in binary).
const DT: float = 0.25
const EPS: float = 0.000001
const R: Vector2i = Vector2i.RIGHT
const L: Vector2i = Vector2i.LEFT
const U: Vector2i = Vector2i.UP
const D: Vector2i = Vector2i.DOWN
## Every test's leader stands here facing right, its dog on DOG_CELL.
const LEADER_CELL: Vector2i = Vector2i(5, 3)
const DOG_CELL: Vector2i = Vector2i(4, 3)
const NAME: String = "Rex"


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


## A bare actor (Node2D + GridMover child) in the tree, set up on `grid` at `cell`.
func _actor(grid: WorldGrid, cell: Vector2i, facing: Vector2i = D) -> Node2D:
	var actor := Node2D.new()
	var mover: GridMover = GridMover.new()
	mover.name = "GridMover"
	mover.step_time = STEP
	actor.add_child(mover)
	_tree().root.add_child(actor)
	assert_true(mover.setup(grid, cell, facing), "setup at %s" % [cell])
	return actor


func _mover(actor: Node) -> GridMover:
	return actor.get_node("GridMover") as GridMover


## A dog in the tree with manual ticking and fast steps. Not following anyone yet.
func _new_dog() -> DogController:
	var dog: DogController = DogScene.instantiate()
	dog.auto_tick = false
	dog.get_mover().step_time = STEP
	_tree().root.add_child(dog)
	return dog


## Leader on LEADER_CELL facing right, a dog named NAME of `temperament` on DOG_CELL (facing
## `dog_facing`) following it. Returns [leader, dog].
func _pair(grid: WorldGrid, temperament: String, dog_facing: Vector2i = R) -> Array:
	var leader: Node2D = _actor(grid, LEADER_CELL, R)
	leader.name = "Leader"
	var dog: DogController = _new_dog()
	assert_true(dog.setup_follow(_mover(leader), grid, DOG_CELL, dog_facing), "dog set up beside the leader")
	dog.apply_temperament(temperament)
	dog.dog_name = NAME
	return [leader, dog]


func _free(nodes: Array) -> void:
	for n: Variant in nodes:
		if is_instance_valid(n):
			(n as Node).free()


## Waits (frames) until `cond` is true or WAIT_MS passes; runs `each_frame` every frame.
func _wait_until(cond: Callable, each_frame: Callable = Callable()) -> bool:
	var deadline: int = Time.get_ticks_msec() + WAIT_MS
	while not cond.call() and Time.get_ticks_msec() < deadline:
		await _tree().process_frame
		if each_frame.is_valid():
			each_frame.call()
	return cond.call()


func _wait_still(mover: GridMover) -> void:
	assert_true(await _wait_until(func() -> bool: return not mover.is_moving()), "step finished in time")


## Ticks `dog` for `seconds` of brain time in DT slices, awaiting (with a budget) any step it
## starts before the next slice.
func _run(dog: DogController, seconds: float) -> void:
	var left: float = seconds
	while left > EPS:
		var d: float = minf(DT, left)
		dog.tick(d)
		left -= d
		if dog.get_mover().is_moving():
			await _wait_still(dog.get_mover())


## Records every step of `mover` as [from, to].
func _record_steps(mover: GridMover, steps: Array) -> void:
	mover.step_started.connect(func(from: Vector2i, to: Vector2i) -> void: steps.append([from, to]))


## Problems with a list of [from, to] steps: a step that isn't one cell, or a jump between steps.
func _step_problems(steps: Array, start: Vector2i) -> Array[String]:
	var out: Array[String] = []
	var at: Vector2i = start
	for s: Array in steps:
		if s[0] != at:
			out.append("jumped from %s to %s" % [at, s[0]])
		if not TrailFollow.is_adjacent(s[0], s[1]):
			out.append("step %s -> %s is not one cell" % [s[0], s[1]])
		at = s[1]
	return out


## Walks `leader` through `dirs` (chained on step_finished) and waits until it and the dog are
## still with an empty trail, ticking the dog every frame. Returns true if it settled in time.
func _walk(leader: Node2D, dog: DogController, dirs: Array[Vector2i]) -> bool:
	var queue: Array[Vector2i] = dirs.duplicate()
	var mover: GridMover = _mover(leader)
	var chain := func(_c: Vector2i) -> void:
		if not queue.is_empty():
			mover.try_step(queue.pop_front())
	mover.step_finished.connect(chain)
	assert_true(mover.try_step(queue.pop_front()), "leader starts walking")
	var ok: bool = await _wait_until(func() -> bool:
		return queue.is_empty() and not mover.is_moving() and not dog.get_mover().is_moving() \
				and dog.follow.get_trail().is_empty(),
		func() -> void: dog.tick(1.0 / 60.0))
	mover.step_finished.disconnect(chain)
	return ok


func _idle_delay(dog: DogController) -> float:
	return dog.data.get_timing("idle_delay_s")


## Ticks a settled dog into IDLE (asserted).
func _to_idle(dog: DogController) -> void:
	dog.tick(_idle_delay(dog))
	assert_eq(dog.get_state(), PuppyBrain.State.IDLE, "IDLE after idle_delay_s")


func _text(dog: DogController, key: String, name_text: String = NAME) -> String:
	return dog.data.describe(key, name_text)


func _has_digit(text: String) -> bool:
	var re := RegEx.new()
	re.compile("[0-9]")
	return re.search(text) != null


# --- hold ---------------------------------------------------------------------------------------

func test_hold_unbinds_the_dog_stays_put_and_never_idles() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var parts: Array = _pair(grid, "curious")  # curious would sniff if idle acted
	var leader: Node2D = parts[0]
	var dog: DogController = parts[1]
	assert_eq(_mover(leader).swap_partner, dog.get_mover(), "bound: the leader can swap into the dog")
	var steps: Array = []
	_record_steps(dog.get_mover(), steps)

	assert_false(dog.is_held())
	dog.hold()
	assert_true(dog.is_held())
	assert_eq(dog.get_state(), PuppyBrain.State.HELD)
	assert_eq(_mover(leader).swap_partner, null, "no swap with the leader while held")
	assert_false(dog.follow.is_bound(), "follow unbound")
	assert_eq(dog.describe(), _text(dog, "held"))

	assert_true(await _walk(leader, dog, [R, R, R] as Array[Vector2i]), "leader walked off")
	assert_eq(_mover(leader).cell, LEADER_CELL + R * 3)
	assert_eq(dog.get_mover().cell, DOG_CELL, "the leader walking away never moves a held dog")
	await _run(dog, _idle_delay(dog) + dog.brain.get_interval() * 2.0 + dog.data.get_timing("sniff_s"))
	assert_eq(steps, [], "no idle step, no follow step")
	assert_eq(dog.get_mover().cell, DOG_CELL)
	assert_eq(dog.brain.get_base_state(), PuppyBrain.State.HELD, "no timer leaves HELD")
	assert_eq(dog.get_state(), PuppyBrain.State.HELD)
	assert_eq(dog.get_emote_text(), "", "no idle emote while held")

	dog.hold()  # idempotent: still held, still remembers the leader
	assert_true(dog.is_held())
	assert_eq(_mover(leader).swap_partner, null)
	# Beyond the leash (4 > 3): release snaps the dog next to the leader at once.
	assert_true(dog.release())
	assert_eq(dog.get_mover().cell, LEADER_CELL + R * 2, "snapped behind the leader")
	assert_eq(dog.position, WorldGrid.cell_to_world(LEADER_CELL + R * 2))
	assert_eq(steps, [], "placed, not walked")
	assert_eq(_mover(leader).swap_partner, dog.get_mover(), "re-bound")
	assert_eq(dog.get_state(), PuppyBrain.State.FOLLOW)
	_free([dog, leader])


# --- approach / retreat -------------------------------------------------------------------------

func test_approach_and_retreat_step_only_while_held() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var parts: Array = _pair(grid, "cautious", D)
	var leader: Node2D = parts[0]
	var dog: DogController = parts[1]
	var steps: Array = []
	_record_steps(dog.get_mover(), steps)
	var spot: Vector2i = Vector2i(4, 0)

	assert_false(dog.approach(spot), "not held: approach refused")
	assert_false(dog.retreat(spot), "not held: retreat refused")
	assert_eq(steps, [], "no movement")
	assert_eq(dog.get_mover().facing, D, "not even a turn")
	assert_eq(dog.describe(), _text(dog, "follow"))

	dog.hold()
	assert_eq(dog.describe(), _text(dog, "held"))
	# Toward (8,3): only RIGHT gets closer, and the leader stands there: turn only.
	assert_false(dog.approach(Vector2i(8, 3)), "blocked: no step")
	assert_eq(dog.get_mover().cell, DOG_CELL)
	assert_eq(dog.get_mover().facing, R, "turned toward the blocked candidate")
	assert_eq(steps, [])
	assert_eq(dog.describe(), _text(dog, "held_approach"))

	assert_true(dog.approach(spot), "one step closer")
	assert_false(dog.approach(spot), "mid-step: refused")
	await _wait_still(dog.get_mover())
	assert_eq(dog.get_mover().cell, Vector2i(4, 2))
	assert_eq(WorldGrid.manhattan(dog.get_mover().cell, spot), 2, "distance 3 -> 2")
	assert_eq(dog.describe(), _text(dog, "held_approach"))

	# Away from (4,0): UP gets closer, DOWN is the first that gets farther.
	assert_true(dog.retreat(spot), "one step away")
	await _wait_still(dog.get_mover())
	assert_eq(dog.get_mover().cell, DOG_CELL)
	assert_eq(dog.describe(), _text(dog, "held_retreat"))

	assert_false(dog.approach(DOG_CELL), "already there: no candidate")
	assert_eq(dog.get_mover().cell, DOG_CELL)
	dog.hold()
	assert_eq(dog.describe(), _text(dog, "held_retreat"), "a repeated hold() keeps the held action (F3)")
	assert_eq(steps, [[DOG_CELL, Vector2i(4, 2)], [Vector2i(4, 2), DOG_CELL]])
	assert_eq(_mover(leader).cell, LEADER_CELL, "nobody displaced")
	assert_eq(_mover(leader).swap_partner, null, "still no swap")
	_free([dog, leader])


func test_retreat_with_every_candidate_blocked_only_turns() -> void:
	var walls: Array[Vector2i] = [DOG_CELL + U, DOG_CELL + D, DOG_CELL + L]
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS, walls)
	var parts: Array = _pair(grid, "cautious", R)
	var leader: Node2D = parts[0]
	var dog: DogController = parts[1]
	dog.hold()
	assert_false(dog.retreat(LEADER_CELL), "boxed in: no step")
	assert_eq(dog.get_mover().cell, DOG_CELL)
	assert_eq(dog.get_mover().facing, U, "turned toward the first candidate (up)")
	assert_false(dog.get_mover().is_moving())
	assert_eq(dog.describe(), _text(dog, "held_retreat"))
	_free([dog, leader])


func test_repeated_hold_is_a_full_no_op() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var parts: Array = _pair(grid, "cautious", D)
	var leader: Node2D = parts[0]
	var dog: DogController = parts[1]
	dog.hold()
	assert_true(dog.approach(Vector2i(4, 0)), "one step closer")
	await _wait_still(dog.get_mover())
	assert_eq(dog.describe(), _text(dog, "held_approach"))
	var events: Array = []
	dog.behavior_changed.connect(func(o: int, n: int) -> void: events.append([o, n]))
	dog.hold()
	assert_true(dog.is_held())
	assert_eq(dog.describe(), _text(dog, "held_approach"), "the held action is kept")
	assert_eq(events, [], "no behavior_changed")
	assert_eq(_mover(leader).swap_partner, null, "still unbound")
	assert_true(dog.release(), "the remembered leader is still there")
	assert_eq(_mover(leader).swap_partner, dog.get_mover(), "re-bound to the original leader")
	_free([dog, leader])


# --- release ------------------------------------------------------------------------------------

func test_release_rebinds_and_a_dog_within_the_leash_walks_back() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var parts: Array = _pair(grid, "cautious")
	var leader: Node2D = parts[0]
	var dog: DogController = parts[1]
	assert_false(dog.release(), "not held: nothing to release")
	assert_eq(dog.get_state(), PuppyBrain.State.FOLLOW)

	dog.hold()
	assert_true(dog.retreat(LEADER_CELL), "one step away from the leader (up)")
	await _wait_still(dog.get_mover())
	var off: Vector2i = DOG_CELL + U
	assert_eq(dog.get_mover().cell, off)
	assert_true(dog.release())
	assert_false(dog.is_held())
	assert_eq(dog.get_state(), PuppyBrain.State.FOLLOW)
	assert_eq(_mover(leader).swap_partner, dog.get_mover(), "re-bound: swap restored")
	assert_eq(dog.get_mover().cell, off, "within the leash: stays put until the leader moves")
	assert_eq(dog.describe(), _text(dog, "follow"))

	var steps: Array = []
	_record_steps(dog.get_mover(), steps)
	assert_true(await _walk(leader, dog, [R, R] as Array[Vector2i]), "settled")
	assert_eq(_mover(leader).cell, LEADER_CELL + R * 2)
	assert_eq(steps, [[off, DOG_CELL], [DOG_CELL, LEADER_CELL], [LEADER_CELL, LEADER_CELL + R]],
			"back through the bridge, then along the trail")
	assert_eq(_step_problems(steps, off), [] as Array[String], "walked, never placed")
	assert_eq(dog.get_mover().cell, LEADER_CELL + R, "adjacent, behind the leader")
	_free([dog, leader])


# --- react --------------------------------------------------------------------------------------

func test_react_shows_the_emote_in_follow_idle_and_held() -> void:
	var cases: Array = [["follow", "curious"], ["idle", "excited"], ["held", "uneasy"]]
	for c: Array in cases:
		var mode: String = c[0]
		var kind: String = c[1]
		var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
		var parts: Array = _pair(grid, "cautious")  # cautious: no grid moves, 4 s interval
		var leader: Node2D = parts[0]
		var dog: DogController = parts[1]
		var label: Label = dog.get_node("Emote") as Label
		match mode:
			"idle":
				_to_idle(dog)
			"held":
				dog.hold()
		var before: int = dog.get_state()
		assert_eq(dog.describe(), _text(dog, mode), "%s: base text before" % mode)
		assert_true(dog.react(kind), "%s: react(%s)" % [mode, kind])
		assert_true(label.visible, "%s: emote shows at once" % mode)
		assert_eq(dog.get_emote_text(), dog.data.get_emote(kind), "%s: the kind's emote" % mode)
		assert_eq(dog.get_state(), PuppyBrain.State.REACT, mode)
		assert_eq(dog.describe(), _text(dog, "react_" + kind), "%s: describes the reaction" % mode)
		await _run(dog, dog.data.get_timing("react_s") - DT)
		assert_true(label.visible, "%s: still showing just before react_s" % mode)
		await _run(dog, DT)
		assert_false(label.visible, "%s: hidden after react_s" % mode)
		assert_eq(dog.get_emote_text(), "")
		# FOLLOW re-evaluates to IDLE meanwhile (settled dog); IDLE and HELD stay.
		var after: int = PuppyBrain.State.IDLE if mode == "follow" else before
		assert_eq(dog.get_state(), after, "%s: base state after the reaction" % mode)
		assert_eq(dog.describe(), dog.data.describe(dog.brain.describe_key(), NAME), "%s: base text after" % mode)
		assert_false(dog.describe() == _text(dog, "react_" + kind))
		if mode == "held":
			assert_true(dog.is_held(), "HELD stays HELD after a reaction")
			assert_eq(dog.describe(), _text(dog, "held"))
		assert_eq(dog.get_mover().cell, DOG_CELL, "%s: never moved" % mode)
		_free([dog, leader])


func test_unknown_reaction_kind_changes_nothing() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var parts: Array = _pair(grid, "cautious")
	var leader: Node2D = parts[0]
	var dog: DogController = parts[1]
	var events: Array = []
	dog.behavior_changed.connect(func(o: int, n: int) -> void: events.append([o, n]))
	assert_false(dog.react("grumpy"), "unknown kind refused")  # warns by design
	assert_false((dog.get_node("Emote") as Label).visible, "nothing visible")
	assert_eq(dog.get_state(), PuppyBrain.State.FOLLOW)
	assert_eq(dog.describe(), _text(dog, "follow"))
	assert_eq(events, [], "no transition")
	_free([dog, leader])


# --- NPC-dog mode -------------------------------------------------------------------------------

func test_npc_dog_follows_its_owner_and_never_touches_game_state() -> void:
	var saved: Dictionary = GameState.to_dict()
	GameState.puppy.name = "Biscuit"
	GameState.puppy.breed_id = "corgi"
	GameState.puppy.fur_id = "corgi_red"
	GameState.puppy.temperament_id = "curious"
	var snapshot: Dictionary = GameState.to_dict()
	var cooper_color: Color = Color.html("#8b5a2b")

	# Configured before entering the tree: _ready must not read GameState.
	var dog: DogController = DogScene.instantiate()
	dog.auto_tick = false
	dog.get_mover().step_time = STEP
	dog.configure("Cooper", "playful", cooper_color)
	_tree().root.add_child(dog)
	assert_true(dog.npc_mode)
	assert_eq(dog.dog_name, "Cooper", "not the player's puppy name")
	assert_eq(dog.get_body().color, cooper_color, "its own color, not the corgi fur")
	assert_eq(dog.brain.get_idle_action(), "hop", "playful, not the player's curious")
	assert_eq(dog.refresh_color(), cooper_color, "refresh_color reads nothing")
	assert_eq(dog.get_body().color, cooper_color)
	assert_eq(dog.dog_name, "Cooper")
	assert_eq(dog.brain.get_idle_action(), "hop")

	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var owner_actor: Node2D = _actor(grid, LEADER_CELL, R)
	assert_true(dog.setup_follow(_mover(owner_actor), grid, DOG_CELL, R), "follows its owner")
	var steps: Array = []
	_record_steps(dog.get_mover(), steps)
	assert_true(await _walk(owner_actor, dog, [R, R, D] as Array[Vector2i]), "scripted owner walked")
	assert_eq(_mover(owner_actor).cell, Vector2i(7, 4))
	assert_eq(steps, [[DOG_CELL, LEADER_CELL], [LEADER_CELL, LEADER_CELL + R], [LEADER_CELL + R, LEADER_CELL + R * 2]],
			"walked the owner's trail")
	assert_eq(dog.get_mover().cell, Vector2i(7, 3), "right behind the owner")
	assert_eq(dog.describe(), _text(dog, "follow", "Cooper"))
	assert_has(dog.describe(), "Cooper")
	_to_idle(dog)
	await _run(dog, dog.brain.get_interval())
	assert_eq(dog.describe(), _text(dog, "idle_hop", "Cooper"), "its own idle flavor")

	# Configured after entering the tree (its _ready read GameState once, as any dog does).
	var late: DogController = _new_dog()
	assert_eq(late.dog_name, "Biscuit")
	late.configure("Cooper", "cautious", cooper_color)
	assert_eq(late.dog_name, "Cooper")
	assert_eq(late.get_body().color, cooper_color)
	assert_eq(late.brain.get_idle_action(), "stay_close")
	assert_eq(late.refresh_color(), cooper_color)
	assert_eq(late.dog_name, "Cooper", "refresh_color doesn't re-read the name")

	assert_eq(GameState.to_dict(), snapshot, "GameState untouched")
	assert_eq(GameState.puppy.name, "Biscuit")
	assert_eq(GameState.puppy.temperament_id, "curious")
	_free([dog, late, owner_actor])
	GameState.new_game()
	GameState.from_dict(saved)


# --- describe -----------------------------------------------------------------------------------

func test_describe_matches_follow_and_every_idle_variant() -> void:
	var expected_variant: Dictionary = {"curious": "idle_sniff", "cautious": "idle_stay_close", "playful": "idle_hop"}
	var seen: Array[String] = []
	for temperament: String in expected_variant:
		var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
		var parts: Array = _pair(grid, temperament)
		var leader: Node2D = parts[0]
		var dog: DogController = parts[1]
		assert_eq(dog.describe(), _text(dog, "follow"), "%s: follow" % temperament)
		seen.append(dog.describe())
		_to_idle(dog)
		assert_eq(dog.describe(), _text(dog, "idle"), "%s: idle, nothing done yet" % temperament)
		seen.append(dog.describe())
		await _run(dog, dog.brain.get_interval())
		assert_eq(dog.describe(), _text(dog, expected_variant[temperament]), "%s: its idle action" % temperament)
		seen.append(dog.describe())
		_free([dog, leader])

	# Boxed in: the curious sniff falls back to sniffing in place.
	var boxed: WorldGrid = WorldGrid.from_cells(BOUNDS, [DOG_CELL + U, DOG_CELL + D] as Array[Vector2i])
	var parts2: Array = _pair(boxed, "curious")
	var leader2: Node2D = parts2[0]
	var dog2: DogController = parts2[1]
	dog2.follow.excluded_cells = [DOG_CELL + L] as Array[Vector2i]  # a door left; the leader right
	_to_idle(dog2)
	await _run(dog2, dog2.brain.get_interval())
	assert_eq(dog2.get_mover().cell, DOG_CELL, "stayed")
	assert_eq(dog2.describe(), _text(dog2, "idle_sniff_in_place"), "describes sniffing in place")
	seen.append(dog2.describe())
	dog2.hold()
	seen.append(dog2.describe())
	for kind: String in ["curious", "excited", "uneasy"]:
		dog2.react(kind)
		seen.append(dog2.describe())

	dog2.dog_name = ""
	dog2.hold()
	await _run(dog2, dog2.data.get_timing("react_s"))
	assert_eq(dog2.describe(), _text(dog2, "held", DogController.FALLBACK_NAME), "no name: the fallback")
	assert_true(dog2.describe().begins_with("The puppy"))

	assert_eq(seen.size(), 14)
	for text: String in seen:
		assert_has(text, NAME, "names the dog: %s" % text)
		assert_false(_has_digit(text), "no numbers: %s" % text)
		assert_false(text.contains("{name}"), "template filled: %s" % text)
	_free([dog2, leader2])


# --- behavior_changed ---------------------------------------------------------------------------

func test_behavior_changed_fires_on_hold_react_and_release() -> void:
	var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
	var parts: Array = _pair(grid, "cautious")
	var leader: Node2D = parts[0]
	var dog: DogController = parts[1]
	var events: Array = []
	dog.behavior_changed.connect(func(o: int, n: int) -> void: events.append([o, n]))
	var F: int = PuppyBrain.State.FOLLOW
	var H: int = PuppyBrain.State.HELD
	var X: int = PuppyBrain.State.REACT
	dog.hold()
	assert_eq(events, [[F, H]], "hold")
	dog.hold()
	assert_eq(events, [[F, H]], "a second hold changes nothing")
	assert_true(dog.react("curious"))
	assert_eq(events, [[F, H], [H, X]], "react while held")
	await _run(dog, dog.data.get_timing("react_s"))
	assert_eq(events, [[F, H], [H, X], [X, H]], "reaction over: back to HELD")
	assert_true(dog.release())
	assert_eq(events, [[F, H], [H, X], [X, H], [H, F]], "release")
	assert_true(dog.react("excited"))
	assert_eq(events, [[F, H], [H, X], [X, H], [H, F], [F, X]], "react while following")
	_free([dog, leader])


# --- scene change while held --------------------------------------------------------------------

func _router(host: Node2D) -> SceneRouterScript:
	var router: SceneRouterScript = SceneRouterScript.new()
	router.fade_time = FADE
	_tree().root.add_child(router)
	router.load_registry()
	_tree().root.add_child(host)
	router.set_world_parent(host)
	var player: PlayerController = PlayerScene.instantiate()
	player.get_mover().step_time = STEP
	router.set_player(player)
	return router


func _go(router: SceneRouterScript, scene_id: String, spawn_id: String) -> bool:
	var state: Dictionary = {"done": false, "ok": false}
	var run := func() -> void:
		state["ok"] = await router.go_to(scene_id, spawn_id)
		state["done"] = true
	run.call()
	assert_true(await _wait_until(func() -> bool: return state["done"]), "go_to(%s, %s) finished in time" % [scene_id, spawn_id])
	return state["ok"]


## The first direction from `from` whose cell is free for `actor` and not in `avoid`, else ZERO.
func _free_dir(grid: WorldGrid, from: Vector2i, actor: Object, avoid: Array[Vector2i]) -> Vector2i:
	for d: Vector2i in WorldGrid.DIRECTIONS_4:
		if not grid.is_blocked(from + d, actor) and not (from + d) in avoid:
			return d
	return Vector2i.ZERO


func test_scene_change_while_held_keeps_held() -> void:
	var host := Node2D.new()
	host.name = "DogHooksTestWorldHost"
	var router: SceneRouterScript = _router(host)
	var player: PlayerController = router.get_player() as PlayerController
	var pm: GridMover = player.get_mover()
	var dog: DogController = DogScene.instantiate()
	dog.auto_tick = false
	dog.get_mover().step_time = STEP
	dog.attach_to_player(router)
	assert_true(await _go(router, "house", "start"))
	dog.hold()
	await _run(dog, dog.data.get_timing("react_s"))  # let the house arrival reaction run out
	assert_true(dog.is_held())
	assert_eq(dog.get_state(), PuppyBrain.State.HELD, "held, no reaction running")
	assert_eq(pm.swap_partner, null, "held: no swap")
	var events: Array = []
	dog.behavior_changed.connect(func(o: int, n: int) -> void: events.append([o, n]))

	assert_true(await _go(router, "neighborhood", "from_house"))
	var world: Node = router.get_world()
	assert_eq(dog.get_parent(), world.get_node("Actors"), "moved into the new world's Actors")
	var grid: WorldGrid = pm.get_grid()
	assert_true(grid != null, "the player is on the new grid")
	assert_eq(dog.get_mover().get_grid(), grid, "the dog is on the new grid")
	assert_eq(grid.get_occupant(dog.get_mover().cell), dog, "and occupies its cell")
	assert_true(TrailFollow.is_adjacent(dog.get_mover().cell, pm.cell), "beside the player")
	var doors: Array[Vector2i] = DogController.door_cells(world)
	assert_false(dog.get_mover().cell in doors, "not on a door")
	assert_eq(dog.position, WorldGrid.cell_to_world(dog.get_mover().cell))
	assert_eq(dog.get_mover().facing, DogController.facing_toward(dog.get_mover().cell, pm.cell), "faces the player")
	assert_true(dog.is_held(), "the scene change kept the hold (only release() leaves HELD)")
	assert_eq(dog.brain.get_base_state(), PuppyBrain.State.HELD)
	assert_eq(dog.get_state(), PuppyBrain.State.HELD, "no arrival reaction while held")
	assert_eq(dog.get_emote_text(), "")
	assert_eq(dog.describe(), dog.data.describe("held", DogController.FALLBACK_NAME if dog.dog_name.is_empty() else dog.dog_name))
	assert_eq(events, [], "no behavior_changed across the scene change")
	assert_eq(pm.swap_partner, null, "still unbound: no swap with the player")
	assert_false(dog.follow.is_bound())

	# The player walking away never moves the held dog.
	var dog_cell: Vector2i = dog.get_mover().cell
	var steps: Array = []
	_record_steps(dog.get_mover(), steps)
	var avoid: Array[Vector2i] = doors.duplicate()  # a door would start another scene change
	avoid.append(dog_cell)
	var away: Vector2i = _free_dir(grid, pm.cell, player, avoid)
	assert_true(away != Vector2i.ZERO, "the player has a free cell to walk to")
	assert_true(pm.try_step(away))
	assert_true(await _wait_until(func() -> bool: return not pm.is_moving(), func() -> void: dog.tick(1.0 / 60.0)))
	await _run(dog, dog.data.get_timing("idle_delay_s") + 1.0)
	assert_eq(router.get_current_scene_id(), "neighborhood", "no door crossed")
	assert_eq(steps, [], "held: no follow step")
	assert_eq(dog.get_mover().cell, dog_cell)
	assert_true(dog.is_held())

	# release() re-binds to the player in the new world and the dog follows its next steps.
	assert_true(dog.release())
	assert_false(dog.is_held())
	assert_eq(dog.get_state(), PuppyBrain.State.FOLLOW)
	assert_eq(pm.swap_partner, dog.get_mover(), "re-bound to the player")
	assert_eq(dog.follow.get_leader(), pm)
	avoid.append(pm.cell - away)
	var next: Vector2i = _free_dir(grid, pm.cell, player, avoid)
	assert_true(next != Vector2i.ZERO, "the player has a free cell to walk on to")
	assert_true(pm.try_step(next), "the player steps on")
	assert_true(await _wait_until(func() -> bool:
		return not pm.is_moving() and not dog.get_mover().is_moving() and dog.follow.get_trail().is_empty(),
		func() -> void: dog.tick(1.0 / 60.0)), "settled")
	assert_eq(router.get_current_scene_id(), "neighborhood", "no door crossed")
	assert_false(steps.is_empty(), "the dog walked after the player")
	assert_eq(_step_problems(steps, dog_cell), [] as Array[String], "walked, never placed")
	assert_true(TrailFollow.is_adjacent(dog.get_mover().cell, pm.cell), "right behind the player again")

	dog.detach_from_player()
	host.queue_free()
	router.queue_free()
	await _tree().process_frame
	assert_false(is_instance_valid(dog), "freed with its world once detached")

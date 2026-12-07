## puppy-m2 T17: integration with the REAL Main (design.md §8). One Main boot per test (a fresh SceneRouter with tiny
## fade and step times, a fresh UI facade, every Interactable and director on that UI so the autoloads stay idle),
## reused across the assertions of that test. The puppy is the real DogController on the real dog.tscn with
## auto_tick off, driven by tick(dt) (nothing but frames is waited for). GameState is restored at the end of each test.
##
##  test_the_real_house_...:  every new member is present (1), the encounter probe finds the REAL Main as its ancestor
##    host and reports not active (1), the leash line is hidden in the house (6), the kneel and its cooldown feedback (4),
##    play_homecoming() for each crafted-stat row on the real house map (5).
##  test_the_real_neighborhood_...: an indoor walk costs no Energy, the real door, the REAL director with its real
##    controller built outdoors (not active, then active), an outdoor walk costs exactly walk_cost_per_step a step (2),
##    a fixture `discovery` Interactable runs to the reward once (3), the leash line shows outdoors and detach hides it (6).
##
##  test_the_real_discovery_nodes_...: the discovery contract against world-m2's REAL `discovery` nodes in the real
##    neighborhood (the real cat, E through the player's try_interact()): the puppy lane's flag and Confidence once, world's
##    own flag written by world, neither lane writes the other's key, a repeat E reacts but pays nothing (see the test).
##
## About "an active encounter": the real EncounterDirector builds its real EncounterController when the puppy goes
## outside, and is_active() reads that controller's conversation flag. The full E-on-Emma conversation is far too
## expensive here and is proven against the puppy by tests/puppy/test_dog_encounter_suspension.gd (T16), so this file sets
## the controller's own `_conversation_started` flag (the REAL director and controller answer is_active(), nothing is
## stubbed) and puts it back, instead of injecting a stand-in director.
extends "res://tests/test_case.gd"

const Main := preload("res://scripts/core/main.gd")
const MainScene := preload("res://scenes/main/main.tscn")
const SceneRouterScript := preload("res://scripts/core/scene_router.gd")
const UIScript := preload("res://scripts/core/ui.gd")
const PlayerScene := preload("res://scenes/actors/player/player.tscn")
const PlayerController := preload("res://scripts/core/player_controller.gd")
const DogController := preload("res://scripts/puppy/dog_controller.gd")
const PuppyNeeds := preload("res://scripts/puppy/puppy_needs.gd")
const PuppyBrain := preload("res://scripts/puppy/puppy_brain.gd")
const Leash := preload("res://scripts/puppy/leash.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")
const Interactable := preload("res://scripts/core/interactable.gd")

const STEP: float = 0.02
const FADE: float = 0.01
const WAIT_MS: int = 3000
const R: Vector2i = Vector2i.RIGHT
const L: Vector2i = Vector2i.LEFT
const U: Vector2i = Vector2i.UP
const D: Vector2i = Vector2i.DOWN
const NO_CELL: Vector2i = WorldGrid.NO_CELL
## Map facts the test relies on (data/maps/house.json, checked in the test).
const HOUSE_BED: Vector2i = Vector2i(1, 8)
const HOUSE_BED_REST: Vector2i = Vector2i(1, 7)
const DISCOVERY_ID: String = "neighborhood.puppy_m2_boot_fixture"
const NEAR: float = 0.0001


## Records toast() and swallows play_dialogue(): the dog's ui and the fixture Interactable's ui.
class FakeUI extends Node:
	var toasts: Array[String] = []
	var played: int = 0

	func toast(text: String, _secs: float = 2.0) -> void:
		toasts.append(text)

	func play_dialogue(_dialogue_id: String, _speaker: String, _lines: PackedStringArray, _key: String, _src: Node) -> void:
		played += 1


## The UI facade the REAL discovery nodes talk to in the contract test: play_dialogue() takes one frame, so the world
## node's flag write (after the dialogue returns) is observable apart from the puppy's own steps. toast() is recorded.
class SlowUI extends Node:
	var toasts: Array[String] = []
	var played: int = 0
	var finished: int = 0

	func toast(text: String, _secs: float = 2.0) -> void:
		toasts.append(text)

	func play_dialogue(_dialogue_id: String, _speaker: String, _lines: PackedStringArray, _key: String, _src: Node) -> void:
		played += 1
		await get_tree().process_frame
		finished += 1


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _frames(n: int) -> void:
	for i: int in n:
		await _tree().process_frame


## Waits (frames) until `cond` is true or WAIT_MS passes. Returns the final value of `cond`.
func _wait_until(cond: Callable) -> bool:
	var deadline: int = Time.get_ticks_msec() + WAIT_MS
	while not cond.call() and Time.get_ticks_msec() < deadline:
		await _tree().process_frame
	return cond.call()


func _near(actual: float, expected: float, msg: String) -> void:
	assert_true(absf(actual - expected) < NEAR, "%s (expected %s, got %s)" % [msg, expected, actual])


func _press() -> InputEventAction:
	var event := InputEventAction.new()
	event.action = &"interact"
	event.pressed = true
	return event


# --- Boot and teardown -----------------------------------------------------------------------------------------

## Boots the real Main on injected router and UI. Returns {saved, router, player, ui, main, puppy, dog_ui}.
func _boot() -> Dictionary:
	var saved: Dictionary = GameState.to_dict()
	var router: SceneRouterScript = SceneRouterScript.new()
	router.name = "PuppyM2BootRouter"
	router.fade_time = FADE
	_tree().root.add_child(router)
	var player: PlayerController = PlayerScene.instantiate()
	player.get_mover().step_time = STEP
	router.set_player(player)
	var ui: UIScript = UIScript.new()
	ui.name = "PuppyM2BootUI"
	_tree().root.add_child(ui)
	var dog_ui := FakeUI.new()
	_tree().root.add_child(dog_ui)

	var main: Main = MainScene.instantiate()
	main.router = router
	_tree().root.add_child(main)  # _ready: new_game, World, puppy, directors, go_to("house")
	var puppy: DogController = main.get_puppy()
	puppy.auto_tick = false  # driven by tick(dt) from here on
	puppy.get_mover().step_time = STEP
	puppy.ui = dog_ui
	main.get_overlay().ui = ui
	main.get_npc_director().ui = ui
	main.get_encounter_director().ui = ui
	var booted: bool = await _wait_until(func() -> bool: return main.is_booted())
	assert_true(booted, "the boot finished in time")
	_inject_ui(router, ui)
	return {"saved": saved, "router": router, "player": player, "ui": ui, "main": main, "puppy": puppy, "dog_ui": dog_ui}


## Points every Interactable in the router's current world at `ui` (keeps the UI autoload idle).
func _inject_ui(router: SceneRouterScript, ui: UIScript) -> void:
	var world: Node = router.get_world()
	if world == null:
		return
	for node: Node in _tree().get_nodes_in_group(Interactable.GROUP):
		if world.is_ancestor_of(node):
			node.set("ui", ui)


func _teardown(c: Dictionary) -> void:
	(c["main"] as Node).queue_free()
	(c["router"] as Node).queue_free()
	(c["ui"] as Node).queue_free()
	(c["dog_ui"] as Node).queue_free()
	await _frames(1)
	GameState.new_game()  # also clears any lock a failed run left behind
	GameState.from_dict(c["saved"])
	assert_false(GameState.is_input_locked(), "no lock left behind")


## One real player step: the first of `dirs` that starts, waited out. True when one started and finished.
func _step(player: PlayerController, dirs: Array[Vector2i]) -> bool:
	for dir: Vector2i in dirs:
		if player.try_move(dir):
			var finished: bool = await _wait_until(func() -> bool: return not player.get_mover().is_moving())
			assert_true(finished, "the step finished in time")
			return true
	return false


## Ticks the dog until `done` holds, one frame between ticks. True when it did within the frame budget.
## `dt` is about one real frame: the dog's own timers (the homecoming walk's safety cap counts tick
## time) must advance at the pace of the mover's real-time tween. A larger dt made the cap race the
## tween and the bed walk ended early now and then.
func _tick_until(dog: DogController, done: Callable, max_frames: int = 900, dt: float = 0.02) -> bool:
	var frames: int = 0
	while not done.call() and frames < max_frames:
		dog.tick(dt)
		await _tree().process_frame
		frames += 1
	return done.call()


func _stats(stress: float, energy: float, confidence: float = -1.0) -> void:
	GameState.puppy.set_stat("stress", stress)
	GameState.puppy.set_stat("energy", energy)
	if confidence >= 0.0:
		GameState.puppy.set_stat("confidence", confidence)


# --- (1) members, (6 indoors), (4), (5) ------------------------------------------------------------------------

func test_the_real_house_members_kneel_and_homecoming() -> void:
	var c: Dictionary = await _boot()
	var main: Main = c["main"]
	var router: SceneRouterScript = c["router"]
	var player: PlayerController = c["player"]
	var puppy: DogController = c["puppy"]
	var dog_ui: FakeUI = c["dog_ui"]
	var stats := GameState.puppy
	assert_eq(router.get_current_scene_id(), "house", "booted into the house")
	assert_eq(puppy.scene_file_path, Main.PUPPY_SCENE_PATH, "the real dog.tscn")
	assert_eq(puppy.get_script(), DogController, "the puppy is the DogController")

	# --- (1) every new member of the public surface ---
	for method: String in ["get_pose", "play_homecoming", "get_rest_toward", "kneel", "get_kneel_cooldown",
			"is_leash_line_visible", "get_leash_anchor", "refresh_leash_line"]:
		assert_true(puppy.has_method(method), "has %s()" % method)
	assert_true(puppy.has_signal(&"pose_changed"), "has pose_changed")
	assert_eq(DogController.POSES, ["stand", "sit", "lie_down"] as Array[String], "POSES")
	# art-pass-1: the art lane switches the graybox cue off while the puppy has real sit and sleep art. Main gives the boot
	# puppy the first fur, a Retriever (main.gd), whose pose art is real, so the cue is off here; the default (on) is
	# pinned in test_dog_poses.gd and the on/off switching in tests/art/test_dog_visual.gd.
	assert_true("pose_cue_enabled" in puppy and puppy.pose_cue_enabled == false, "pose_cue_enabled is off for the Retriever boot puppy")
	assert_true("leash_line_enabled" in puppy and puppy.leash_line_enabled == true, "leash_line_enabled on")
	assert_true(puppy.get_node_or_null("PoseCue") is ColorRect, "a PoseCue child")
	assert_true(puppy.get_node_or_null("LeashLine") is Node2D, "a LeashLine child")
	assert_eq(puppy.get_pose(), "stand", "standing at boot")
	assert_eq(puppy.get_rest_toward(), Vector2i.ZERO, "no rest direction at boot")
	assert_eq(puppy.get_kneel_cooldown(), 0.0, "no kneel cooldown at boot")
	assert_true(puppy.get_leash_anchor() == player, "the leash anchor is the player")

	# --- (1) the encounter probe: the real Main is the ancestor host, nothing is active in the house ---
	assert_false(puppy.encounter_probe.is_valid(), "no injected probe: the real lookup")
	assert_false(puppy._encounter_active(), "no encounter active in the house")
	assert_true(puppy._encounter_host == main, "the host found is the real Main")
	assert_true(main.get_encounter_director() != null and not main.get_encounter_director().is_active(),
			"Main's director is not active")

	# --- (6) the line is not shown in the house even with the leash attached ---
	var follow_before: int = puppy.follow.leash_max
	GameState.set_flag("day1.has_leash", true)
	assert_true(Leash.attach(), "the leash attaches")
	assert_false(puppy.is_leash_line_visible(), "no line in the house")
	puppy.refresh_leash_line()
	assert_false((puppy.get_node("LeashLine") as Node2D).visible, "and the node is hidden")
	assert_eq(puppy.follow.leash_max, follow_before, "following distance unchanged")
	assert_true(Leash.detach(), "detach")

	# --- (4) kneel after day1.met_puppy: Stress once, then the cooldown feedback line once ---
	var pm := player.get_mover()
	assert_false(pm.is_moving(), "the player is still")
	_stats(40.0, 100.0)
	assert_false(puppy._on_interact_event(_press()), "not met yet: the key is not handled")
	assert_eq(stats.stress, 40.0, "no relief before day1.met_puppy")
	GameState.set_flag("day1.met_puppy", true)
	var relief: float = PuppyNeeds.kneel_relief(stats.bond, puppy.needs)
	assert_true(puppy._on_interact_event(_press()), "E kneels and is handled")
	_near(stats.stress, 40.0 - relief, "Stress dropped by the relief, once")
	var kneel_text: String = puppy.data.get_kneel_text(stats.temperament_id, puppy.dog_name)
	assert_eq(dog_ui.toasts, [kneel_text] as Array[String], "the kneel line")
	assert_true(puppy.get_kneel_cooldown() > 0.0, "the cooldown runs")
	var after_kneel: float = stats.stress
	assert_true(puppy._on_interact_event(_press()), "E during the cooldown is handled")
	assert_eq(stats.stress, after_kneel, "no second relief")
	assert_eq(dog_ui.toasts.size(), 2, "one feedback line appeared")
	assert_eq(dog_ui.toasts[1], puppy.data.get_kneel_cooling(stats.temperament_id, puppy.dog_name), "the cooling line")
	assert_true(puppy._on_interact_event(_press()), "a third E")
	assert_eq(dog_ui.toasts.size(), 2, "the feedback is rate limited")
	assert_eq(stats.stress, after_kneel, "still no relief")

	# --- (5) play_homecoming(): the pose per crafted stats on the real house map ---
	var poses: Array[String] = []
	puppy.pose_changed.connect(func(pose: String) -> void: poses.append(pose))
	var world: Node = router.get_world()
	assert_eq(world.call("get_marker_cell", "object:bed"), HOUSE_BED, "map: the bed marker")
	var near_player := func() -> bool:
		return WorldGrid.manhattan(puppy.get_mover().cell, pm.cell) == 1

	_stats(0.0, 100.0)  # otherwise: sit
	assert_eq(puppy.play_homecoming(), "sit", "default stats: sit")
	assert_true(await _tick_until(puppy, func() -> bool: return not puppy._home_busy), "the sit walk ended")
	assert_eq(puppy.get_pose(), "sit", "sitting")
	assert_true(near_player.call(), "beside the player")
	assert_true(puppy.is_held(), "held while posed")
	assert_true(puppy.release(), "released")
	assert_eq(puppy.get_pose(), "stand", "release stands it up")
	assert_false(puppy.is_held(), "not held")

	_stats(70.0, 100.0)  # Stress beats everything: lie down beside the player
	assert_eq(puppy.play_homecoming(), "lie_down", "Stress 70: lie down")
	assert_true(await _tick_until(puppy, func() -> bool: return not puppy._home_busy), "the stress walk ended")
	assert_eq(puppy.get_pose(), "lie_down", "lying down")
	assert_true(near_player.call(), "beside the player")
	assert_eq(puppy.get_rest_toward(), Vector2i.ZERO, "not at the bed")
	assert_true(puppy.release(), "released")
	assert_eq(puppy.get_pose(), "stand", "stands up")

	_stats(0.0, 10.0)  # Tired: lie down at the bed
	assert_eq(puppy.play_homecoming(), "lie_down", "Energy 10: lie down")
	assert_true(await _tick_until(puppy, func() -> bool: return not puppy._home_busy), "the bed walk ended")
	assert_eq(puppy.get_pose(), "lie_down", "lying down at the bed")
	assert_eq(puppy.get_mover().cell, HOUSE_BED_REST, "on the cell above the bed")
	assert_eq(puppy.get_rest_toward(), D, "resting toward the bed (down)")
	assert_true(puppy.release(), "released")
	assert_eq(puppy.get_rest_toward(), Vector2i.ZERO, "no rest direction once released")
	assert_eq(poses, ["sit", "stand", "lie_down", "stand", "lie_down", "stand"] as Array[String], "pose_changed, once per change")

	await _teardown(c)


# --- (2), (3), (6 outdoors) ------------------------------------------------------------------------------------

func test_the_real_neighborhood_walk_discovery_and_leash_line() -> void:
	var c: Dictionary = await _boot()
	var main: Main = c["main"]
	var router: SceneRouterScript = c["router"]
	var player: PlayerController = c["player"]
	var puppy: DogController = c["puppy"]
	var stats := GameState.puppy
	var pm := player.get_mover()
	var moved: Array[Vector2i] = []
	var on_moved := func(cell: Vector2i) -> void: moved.append(cell)
	Events.player_moved.connect(on_moved)
	var cost: float = puppy.needs.get_energy("walk_cost_per_step")
	assert_true(cost > 0.0, "the shipped walk cost is positive")

	# --- (2) an indoor walk costs no Energy, then out through the real door ---
	_stats(0.0, 100.0)
	for dir: Vector2i in [R, D, D, D]:
		assert_true(await _step(player, [dir]), "indoor step %s" % dir)
	assert_eq(pm.cell, Vector2i(6, 8), "above the door")
	assert_eq(moved.size(), 4, "four player_moved events")
	assert_eq(router.get_current_scene_id(), "house", "still indoors")
	assert_eq(stats.energy, 100.0, "an indoor walk costs no Energy")
	assert_true(player.try_move(D), "step onto the door")
	assert_true(await _wait_until(func() -> bool:
		return router.get_current_scene_id() == "neighborhood" and not router.is_transitioning()), "went outside")
	await _frames(2)
	_inject_ui(router, c["ui"])
	var world: Node = router.get_world()
	var grid: WorldGrid = world.call("get_grid")
	assert_eq(puppy.get_parent(), world.get_node("Actors"), "the puppy came out too")
	assert_true(puppy.follow.is_follower_placed(), "and follows")
	assert_false(puppy.is_held(), "not held")
	_stats(0.0, 100.0, 60.0)  # Energy back to full after the door step; Confidence above the go line

	# --- (1) the real director: built outdoors, not active; then active ---
	var director: Node = main.get_encounter_director()
	assert_true(await _wait_until(func() -> bool: return director.get_controller() != null), "the real controller was built outdoors")
	var controller: Node = director.get_controller()
	assert_false(director.is_active(), "an unstarted encounter is not active")
	assert_false(puppy._encounter_active(), "the puppy sees no encounter")
	assert_true(puppy._encounter_host == main, "through the real Main")

	# --- (3) a fixture `discovery` Interactable beside the puppy: the investigation runs to the reward once ---
	var player_cell: Vector2i = pm.cell
	var dog_cell: Vector2i = puppy.get_mover().cell
	var doors: Array[Vector2i] = DogController.door_cells(world)
	var spot_cell: Vector2i = NO_CELL
	for dir: Vector2i in [R, L, D, U]:
		var one: Vector2i = dog_cell + dir
		var two: Vector2i = dog_cell + dir * 2
		if grid.in_bounds(two) and not grid.is_blocked(one) and not grid.is_blocked(two) \
				and not one in [player_cell] and not two in [player_cell] and not one in doors and not two in doors:
			spot_cell = two
			break
	assert_true(spot_cell != NO_CELL, "a free spot two cells from the puppy")
	var spot_ui := FakeUI.new()
	_tree().root.add_child(spot_ui)
	var spot: Interactable = Interactable.new()
	spot.interaction_id = DISCOVERY_ID
	spot.cells = [spot_cell] as Array[Vector2i]
	spot.ui = spot_ui
	spot.add_to_group(DogController.DISCOVERY_GROUP)
	world.add_child(spot)
	var flag: String = DogController.DISCOVERED_FLAG_PREFIX + DISCOVERY_ID
	assert_false(GameState.get_flag(flag, false) == true, "not discovered yet")
	var confidence: float = stats.confidence
	var gain: float = puppy.needs.get_discovery("confidence_gain")
	var farthest: Array[int] = [0]  # an array: a lambda captures plain ints by value
	var stepped_out := func() -> void:
		farthest[0] = maxi(farthest[0], WorldGrid.manhattan(puppy.get_mover().cell, dog_cell))
	Events.interaction_requested.emit(spot)
	assert_eq(spot_ui.played, 1, "the fixture's own interaction ran")
	assert_true(puppy.is_held(), "the investigation holds the puppy")
	assert_eq(puppy._hold_owner, DogController.OWNER_DISCOVERY, "this lane owns the hold")
	var done: bool = await _tick_until(puppy, func() -> bool:
		stepped_out.call()
		return not puppy.is_held())
	assert_true(done, "the investigation ended and released the puppy")
	assert_eq(GameState.get_flag(flag, false), true, "the discovered flag is set")
	_near(stats.confidence, confidence + gain, "Confidence rose by confidence_gain, once")
	assert_true(farthest[0] >= 1, "the puppy stepped out toward it")
	assert_eq(puppy.get_mover().cell, dog_cell, "and came back")
	# A repeat gives nothing.
	var after_reward: float = stats.confidence
	Events.interaction_requested.emit(spot)
	assert_true(await _tick_until(puppy, func() -> bool: return not puppy.is_held()), "the repeat ended")
	assert_eq(stats.confidence, after_reward, "a repeat rewards nothing")
	spot.free()
	spot_ui.free()
	await _frames(1)

	# --- (6) the leash line: shown outdoors while attached, hidden by detach, nothing else changes ---
	var line: Node2D = puppy.get_node("LeashLine") as Node2D
	var max_before: int = puppy.follow.leash_max
	var trail_before: int = puppy.follow.get_trail().size()
	GameState.set_flag("day1.has_leash", true)
	assert_false(puppy.is_leash_line_visible(), "no line before the leash is attached")
	assert_true(Leash.attach(), "the leash attaches")
	puppy.refresh_leash_line()
	assert_true(puppy.is_leash_line_visible(), "the line is visible outdoors")
	assert_true(line.visible, "and the node is shown")
	assert_eq(puppy.follow.leash_max, max_before, "following distance unchanged")
	assert_eq(puppy.follow.get_trail().size(), trail_before, "the trail is unchanged")
	assert_true(Leash.detach(), "detach")
	puppy.refresh_leash_line()
	assert_false(puppy.is_leash_line_visible(), "detach hides the line")
	assert_false(line.visible, "the node is hidden")
	assert_eq(GameState.get_flag("day1.has_leash", false), true, "detach never touches day1.has_leash")
	assert_eq(puppy.follow.leash_max, max_before, "following distance still unchanged")

	# --- (2) walking: no Energy while the real encounter is active, then exactly walk_cost_per_step a step ---
	moved.clear()
	controller.set("_conversation_started", true)  # the real controller, the real director's is_active()
	assert_true(director.is_active(), "the real director reports the encounter active")
	assert_true(puppy._encounter_active(), "so does the puppy's probe")
	assert_true(await _step(player, [D, R, L]), "a step during the encounter")
	assert_eq(stats.energy, 100.0, "no Energy charged while the encounter is active")
	controller.set("_conversation_started", false)
	assert_false(director.is_active(), "the encounter is over again")
	var steps: int = 0
	for i: int in 3:
		if await _step(player, [D, R, L]):
			steps += 1
	assert_eq(steps, 3, "three outdoor steps")
	assert_eq(moved.size(), 4, "four player_moved events outdoors (one during the encounter)")
	_near(stats.energy, 100.0 - cost * float(steps), "each outdoor step cost exactly walk_cost_per_step")
	assert_eq(router.get_current_scene_id(), "neighborhood", "still outdoors")

	Events.player_moved.disconnect(on_moved)
	await _teardown(c)


# --- the puppy-m2 / world-m2 discovery contract, against the REAL discovery nodes ------------------------------------

const REAL_ID: String = "neighborhood.discovery.cat"
const WORLD_FLAG: String = "walk.discovered.cat"


## The real `discovery` node with `interaction_id` in `world`, or null.
func _real_discovery(world: Node, interaction_id: String) -> Node:
	for node: Node in _tree().get_nodes_in_group(DogController.DISCOVERY_GROUP):
		if world.is_ancestor_of(node) and node.get("interaction_id") == interaction_id:
			return node
	return null


## Ticks the dog until it is released; returns the discovery phases seen and the farthest it got from `rest`.
func _run_investigation(puppy: DogController, rest: Vector2i) -> Dictionary:
	var seen: Array[int] = []
	var farthest: Array[int] = [0]
	var done: bool = await _tick_until(puppy, func() -> bool:
		var phase: int = puppy._disc_phase
		if not phase in seen:
			seen.append(phase)
		farthest[0] = maxi(farthest[0], WorldGrid.manhattan(puppy.get_mover().cell, rest))
		return not puppy.is_held())
	return {"done": done, "phases": seen, "farthest": farthest[0]}


## Out of the house through the real door, outside and settled (the puppy came out too). Returns the neighborhood world.
func _exit_outside(c: Dictionary) -> Node:
	var router: SceneRouterScript = c["router"]
	var player: PlayerController = c["player"]
	for dir: Vector2i in [R, D, D, D]:
		assert_true(await _step(player, [dir]), "indoor step %s" % dir)
	assert_true(player.try_move(D), "step onto the door")
	assert_true(await _wait_until(func() -> bool:
		return router.get_current_scene_id() == "neighborhood" and not router.is_transitioning()), "went outside")
	return await _settle_outside(c)


## After arriving in the neighborhood (door or router): frames, then the puppy settled behind the player.
func _settle_outside(c: Dictionary) -> Node:
	var router: SceneRouterScript = c["router"]
	var puppy: DogController = c["puppy"]
	await _frames(2)
	assert_true(await _tick_until(puppy, func() -> bool:
		return puppy.follow.get_trail().is_empty() and not puppy.get_mover().is_moving()), "the puppy settled outside")
	return router.get_world()


## Points every real discovery node of `world` at `slow` (the real nodes, a UI facade that returns after one frame).
func _inject_slow(world: Node, slow: Node) -> void:
	for node: Node in _tree().get_nodes_in_group(DogController.DISCOVERY_GROUP):
		if world.is_ancestor_of(node):
			node.set("ui", slow)


## Puts the player beside the real `cat` facing it and the puppy beside the player (free cells, not doors).
## Returns the puppy's cell (its rest cell); NO_CELL (and a failed assert) when no such spot exists.
func _stand_beside(c: Dictionary, cat: Node) -> Vector2i:
	var router: SceneRouterScript = c["router"]
	var puppy: DogController = c["puppy"]
	var pm: GridMover = (c["player"] as PlayerController).get_mover()
	var world: Node = router.get_world()
	var grid: WorldGrid = world.call("get_grid")
	var target: Vector2i = (cat.call("get_cells") as Array[Vector2i])[0]
	var doors: Array[Vector2i] = DogController.door_cells(world)
	for dir: Vector2i in [D, L, R, U]:
		var front: Vector2i = target + dir
		if not grid.in_bounds(front) or grid.is_blocked(front) or front in doors:
			continue
		var turn := Vector2i(dir.y, dir.x)  # perpendicular to dir
		for side: Vector2i in [turn, -turn, dir]:
			var beside: Vector2i = front + side
			if not grid.in_bounds(beside) or grid.is_blocked(beside) or beside == target or beside in doors:
				continue
			if puppy.get_mover().place(beside) and pm.place(front, -dir):
				return beside
	assert_true(false, "the player and the puppy stand beside the real cat")
	return NO_CELL


func test_the_real_discovery_nodes_honour_the_puppy_contract() -> void:
	var c: Dictionary = await _boot()
	var player: PlayerController = c["player"]
	var puppy: DogController = c["puppy"]
	var stats := GameState.puppy
	var pm := player.get_mover()

	# Out through the real door.
	var world: Node = await _exit_outside(c)

	# (a) the real nodes: group `discovery`, a non-empty unique interaction_id, a real marker cell.
	var ids: Array[String] = []
	var cat: Node = null
	for node: Node in _tree().get_nodes_in_group(DogController.DISCOVERY_GROUP):
		if not world.is_ancestor_of(node):
			continue
		var id: String = str(node.get("interaction_id"))
		assert_false(id.is_empty(), "%s has an interaction_id" % node.name)
		assert_false(id in ids, "%s is unique" % id)
		ids.append(id)
		assert_true(node.has_method("get_cells") and not (node.call("get_cells") as Array).is_empty(), "%s has a cell" % id)
		if id == REAL_ID:
			cat = node
	assert_eq(ids.size(), 5, "the five real discoveries are in the group")
	assert_true(cat != null, "the real cat discovery is there")
	assert_true(cat.is_in_group(Interactable.GROUP), "it is an Interactable too (the real E path)")
	assert_eq(cat.call("flag_name"), WORLD_FLAG, "world's own flag name")
	assert_true(DogController.DISCOVERED_FLAG_PREFIX + REAL_ID != WORLD_FLAG, "the two lanes use different keys")
	var slow := SlowUI.new()
	_tree().root.add_child(slow)
	_inject_slow(world, slow)  # the real nodes, a UI facade that returns after one frame

	# Stand the player beside the real cat facing it, the puppy beside the player.
	var target: Vector2i = (cat.call("get_cells") as Array[Vector2i])[0]
	var rest: Vector2i = _stand_beside(c, cat)
	assert_eq(WorldGrid.manhattan(rest, pm.cell), 1, "the puppy is beside the player")
	assert_eq(pm.cell + pm.facing, target, "the player faces the cat")
	stats.temperament_id = "curious"
	_stats(0.0, 100.0, 50.0)
	assert_false(puppy.is_held(), "free")
	assert_false(GameState.is_input_locked(), "the player can interact")
	var gain: float = puppy.needs.get_discovery("confidence_gain")
	var puppy_flag: String = DogController.DISCOVERED_FLAG_PREFIX + REAL_ID
	var keys_before: Array = GameState.flags.keys()
	assert_false(GameState.get_flag(puppy_flag, false) == true, "not discovered yet (puppy)")
	assert_false(GameState.get_flag(WORLD_FLAG, false) == true, "not discovered yet (world)")

	# (b) the player's E on the real node: world's dialogue starts and the puppy reacts through the one E path.
	assert_true(player.try_interact() == cat, "E reached the real discovery")
	assert_eq(slow.played, 1, "world's own interact() ran its dialogue")
	assert_true(puppy.is_held(), "the puppy is investigating")
	assert_eq(puppy._hold_owner, DogController.OWNER_DISCOVERY, "this lane owns the hold")
	assert_eq(GameState.get_flag(puppy_flag, false), false, "no puppy flag before the sniff")
	# World writes its own flag once its dialogue returns, with the puppy lane not ticked at all.
	assert_true(await _wait_until(func() -> bool: return slow.finished == 1), "the dialogue returned")
	await _frames(1)
	assert_eq(GameState.get_flag(WORLD_FLAG, false), true, "world wrote its own flag")
	assert_eq(GameState.get_flag(puppy_flag, false), false, "the puppy lane had not written anything yet")
	assert_eq(stats.confidence, 50.0, "and had not paid yet")

	var first: Dictionary = await _run_investigation(puppy, rest)
	assert_true(first["done"], "the investigation ended and released the puppy")
	var phases: Array = first["phases"]
	assert_true(DogController.DiscoveryPhase.SNIFF in phases, "it sniffed")
	var adjacent: bool = WorldGrid.manhattan(rest, target) <= 1
	assert_eq(DogController.DiscoveryPhase.STEP_OUT in phases, not adjacent, "one step out unless already adjacent")
	assert_eq(DogController.DiscoveryPhase.STEP_BACK in phases, not adjacent, "and back unless it never left")
	assert_eq(first["farthest"] >= 1, not adjacent, "it left its cell only when it had to")
	assert_eq(puppy.get_mover().cell, rest, "back on its rest cell")
	assert_false(puppy.is_held(), "released")

	# (c) the puppy lane's flag once, Confidence once; world's flag untouched by the puppy, a different key.
	assert_eq(GameState.get_flag(puppy_flag, false), true, "the puppy's flag")
	_near(stats.confidence, 50.0 + gain, "Confidence rose by confidence_gain, once")
	assert_eq(GameState.get_flag(WORLD_FLAG, false), true, "world's flag stays")

	# (d) a second E after the first finished: a reaction, no second reward.
	var after_first: float = stats.confidence
	assert_true(player.try_interact() == cat, "a second E reached the real discovery")
	assert_eq(slow.played, 2, "world's dialogue played again")
	assert_true(puppy.is_held(), "the puppy reacted and investigates again")
	assert_true(puppy.get_emote_text() != "" or puppy.brain.get_state() != PuppyBrain.State.IDLE, "it reacted")
	var second: Dictionary = await _run_investigation(puppy, rest)
	assert_true(second["done"], "the repeat ended")
	assert_true(await _wait_until(func() -> bool: return slow.finished == 2), "the second dialogue returned")
	assert_eq(stats.confidence, after_first, "no second Confidence")
	assert_eq(GameState.get_flag(puppy_flag, false), true, "the puppy's flag unchanged")
	assert_eq(GameState.get_flag(WORLD_FLAG, false), true, "world's flag unchanged")

	# (e) neither lane wrote the other's key: only the two expected keys appeared.
	var added: Array = []
	for key: Variant in GameState.flags.keys():
		if not key in keys_before:
			added.append(key)
	added.sort()
	assert_eq(added, [puppy_flag, WORLD_FLAG] as Array, "exactly the puppy's key and world's key were added")

	slow.queue_free()
	await _teardown(c)


# --- INTERRUPTED investigations on the REAL discovery nodes ------------------------------------------------------
# One Main boot per test, the real cat, the real E path (player.try_interact()). The puppy lane's clock is the test's
# own tick(dt), so "mid-investigation" is exactly where the test stops ticking.

## Boots, goes outside and stands beside the real cat. Returns {c, world, cat, slow, target, rest, gain, puppy_flag, keys_before}.
func _real_cat_setup() -> Dictionary:
	var c: Dictionary = await _boot()
	var puppy: DogController = c["puppy"]
	var world: Node = await _exit_outside(c)
	var cat: Node = _real_discovery(world, REAL_ID)
	assert_true(cat != null, "the real cat discovery is there")
	var slow := SlowUI.new()
	_tree().root.add_child(slow)
	_inject_slow(world, slow)
	var rest: Vector2i = _stand_beside(c, cat)
	GameState.puppy.temperament_id = "curious"
	_stats(0.0, 100.0, 50.0)
	assert_false(puppy.is_held(), "free")
	return {"c": c, "world": world, "cat": cat, "slow": slow, "rest": rest,
			"target": (cat.call("get_cells") as Array[Vector2i])[0],
			"gain": puppy.needs.get_discovery("confidence_gain"),
			"puppy_flag": DogController.DISCOVERED_FLAG_PREFIX + REAL_ID,
			"keys_before": GameState.flags.keys()}


## E on the real cat, then the world dialogue returned (world has written its own flag), plus one frame.
func _press_e_on(player: PlayerController, cat: Node, slow: SlowUI, expected_plays: int) -> void:
	assert_true(player.try_interact() == cat, "E reached the real discovery")
	assert_eq(slow.played, expected_plays, "world's own interact() ran its dialogue")
	assert_true(await _wait_until(func() -> bool: return slow.finished == expected_plays), "the dialogue returned")
	await _frames(1)


## Ticks the investigation until its phase is one of `phases`. True when reached while still live.
func _tick_to_phase(puppy: DogController, phases: Array[int]) -> bool:
	var reached: bool = await _tick_until(puppy, func() -> bool: return puppy._disc_phase in phases, 200)
	return reached and puppy._discovery_busy


## The puppy has no investigation sequence and no hold owner left.
func _assert_clean_sequence(puppy: DogController, what: String) -> void:
	assert_false(puppy._discovery_busy, "%s: no discovery sequence" % what)
	assert_eq(puppy._hold_owner, "", "%s: no hold owner" % what)
	assert_eq(puppy._disc_phase, DogController.DiscoveryPhase.NONE, "%s: no phase" % what)


## Every flag key added since `keys_before`, sorted.
func _added_flags(keys_before: Array) -> Array:
	var added: Array = []
	for key: Variant in GameState.flags.keys():
		if not key in keys_before:
			added.append(key)
	added.sort()
	return added


func test_a_foreign_hold_mid_investigation_cancels_it_and_a_retry_rewards_once() -> void:
	var s: Dictionary = await _real_cat_setup()
	var c: Dictionary = s["c"]
	var player: PlayerController = c["player"]
	var puppy: DogController = c["puppy"]
	var slow: SlowUI = s["slow"]
	var cat: Node = s["cat"]
	var puppy_flag: String = s["puppy_flag"]
	var gain: float = s["gain"]
	var stats := GameState.puppy
	var adjacent: bool = WorldGrid.manhattan(s["rest"], s["target"]) <= 1

	# --- interruption 1: while it steps out toward the cat ---
	await _press_e_on(player, cat, slow, 1)
	assert_true(puppy.is_held(), "the puppy is investigating")
	assert_eq(puppy._hold_owner, DogController.OWNER_DISCOVERY, "this lane owns the hold")
	assert_eq(GameState.get_flag(WORLD_FLAG, false), true, "world wrote its own flag after its dialogue")
	assert_eq(GameState.get_flag(puppy_flag, false), false, "the puppy lane wrote nothing yet")
	var first_phases: Array[int] = [DogController.DiscoveryPhase.STEP_OUT]
	if adjacent:
		first_phases = [DogController.DiscoveryPhase.SNIFF]
	assert_true(await _tick_to_phase(puppy, first_phases), "the investigation reached the step out (or the sniff)")
	if not adjacent:
		assert_true(puppy.get_mover().is_moving(), "stepping")
	puppy.hold()  # the encounter-style foreign hold
	assert_true(puppy.is_held(), "held")
	assert_eq(puppy._hold_owner, DogController.OWNER_EXTERNAL, "the hold transferred to the foreign owner")
	assert_false(puppy._discovery_busy, "the sequence is gone")
	assert_eq(puppy._disc_phase, DogController.DiscoveryPhase.NONE, "no phase")
	assert_true(await _wait_until(func() -> bool: return not puppy.get_mover().is_moving()), "the step ended")
	var held_cell: Vector2i = puppy.get_mover().cell
	# E while held externally: world's dialogue plays, the puppy lane stays out of it.
	await _press_e_on(player, cat, slow, 2)
	for i: int in 500:  # 10 s of ticks: nothing releases it
		puppy.tick(STEP)
	assert_true(puppy.is_held(), "still held after 10 s")
	assert_eq(puppy._hold_owner, DogController.OWNER_EXTERNAL, "still owned by the foreign hold")
	assert_eq(puppy.get_mover().cell, held_cell, "it did not move")
	assert_false(puppy._discovery_busy, "no sequence came back")
	assert_eq(GameState.get_flag(puppy_flag, false), false, "no puppy flag")
	assert_eq(stats.confidence, 50.0, "no Confidence change")
	assert_eq(GameState.get_flag(WORLD_FLAG, false), true, "world's flag is unaffected")
	assert_eq(_added_flags(s["keys_before"]), [WORLD_FLAG] as Array, "only world's key exists so far")

	# --- interruption 2: while it sniffs (a retry after release) ---
	assert_true(puppy.release(), "released")
	_assert_clean_sequence(puppy, "after release")
	assert_true(await _tick_until(puppy, func() -> bool: return not puppy.get_mover().is_moving(), 120), "settled")
	await _press_e_on(player, cat, slow, 3)
	assert_true(puppy.is_held() and puppy._hold_owner == DogController.OWNER_DISCOVERY, "the retry investigates")
	assert_true(await _tick_to_phase(puppy, [DogController.DiscoveryPhase.SNIFF] as Array[int]), "sniffing")
	assert_eq(stats.confidence, 50.0, "no reward before the sniff ends")
	puppy.hold()
	assert_eq(puppy._hold_owner, DogController.OWNER_EXTERNAL, "foreign hold during the sniff")
	for i: int in 500:
		puppy.tick(STEP)
	assert_true(puppy.is_held() and puppy._hold_owner == DogController.OWNER_EXTERNAL, "held after 10 s again")
	assert_false(puppy._discovery_busy, "no sequence")
	assert_eq(GameState.get_flag(puppy_flag, false), false, "still no puppy flag")
	assert_eq(stats.confidence, 50.0, "still no Confidence change")
	assert_true(await _wait_until(func() -> bool: return not puppy.get_mover().is_moving()), "idle")

	# --- the retry: release, a fresh E completes and rewards exactly once ---
	assert_true(puppy.release(), "released again")
	assert_true(await _tick_until(puppy, func() -> bool: return not puppy.get_mover().is_moving(), 120), "settled again")
	var rest: Vector2i = puppy.get_mover().cell
	await _press_e_on(player, cat, slow, 4)
	assert_true(puppy.is_held() and puppy._hold_owner == DogController.OWNER_DISCOVERY, "the fresh E investigates")
	var run: Dictionary = await _run_investigation(puppy, rest)
	assert_true(run["done"], "the retry ended")
	assert_true(DogController.DiscoveryPhase.SNIFF in (run["phases"] as Array), "it sniffed")
	assert_eq(puppy.get_mover().cell, rest, "back on its rest cell")
	_assert_clean_sequence(puppy, "after the retry")
	assert_eq(GameState.get_flag(puppy_flag, false), true, "the puppy's flag, once the retry completes")
	_near(stats.confidence, 50.0 + gain, "Confidence rose by confidence_gain, once in total")
	assert_eq(_added_flags(s["keys_before"]), [puppy_flag, WORLD_FLAG] as Array, "only the two expected keys")
	slow.queue_free()
	await _teardown(c)


func test_a_scene_change_mid_investigation_leaves_nothing_held_and_a_return_rewards_once() -> void:
	var s: Dictionary = await _real_cat_setup()
	var c: Dictionary = s["c"]
	var router: SceneRouterScript = c["router"]
	var player: PlayerController = c["player"]
	var puppy: DogController = c["puppy"]
	var slow: SlowUI = s["slow"]
	var puppy_flag: String = s["puppy_flag"]
	var gain: float = s["gain"]
	var stats := GameState.puppy
	var pm := player.get_mover()
	var adjacent: bool = WorldGrid.manhattan(s["rest"], s["target"]) <= 1

	await _press_e_on(player, s["cat"], slow, 1)
	assert_eq(GameState.get_flag(WORLD_FLAG, false), true, "world wrote its own flag")
	var phases: Array[int] = [DogController.DiscoveryPhase.STEP_OUT]
	if adjacent:
		phases = [DogController.DiscoveryPhase.SNIFF]
	assert_true(await _tick_to_phase(puppy, phases), "mid-investigation")
	assert_true(puppy.is_held() and puppy._hold_owner == DogController.OWNER_DISCOVERY, "this lane holds it")

	assert_true(await router.go_to("house", "from_outside"), "the router went home")
	assert_eq(router.get_current_scene_id(), "house", "in the house")
	assert_false(router.is_transitioning(), "the swap is over")
	assert_false(puppy.is_held(), "nothing left HELD in the new world")
	assert_false(puppy.brain.is_held(), "the brain is free")
	_assert_clean_sequence(puppy, "in the house")
	assert_true(puppy.follow.is_follower_placed(), "the puppy follows again")
	assert_true(puppy.follow.get_leader() == pm, "it follows the player")
	assert_eq(puppy.get_parent(), router.get_world().get_node("Actors"), "in the new world's Actors")
	assert_eq(GameState.get_flag(puppy_flag, false), false, "no puppy flag")
	assert_eq(stats.confidence, 50.0, "no reward")
	assert_false(GameState.is_input_locked(), "the player is free")
	for i: int in 200:  # a dead sequence never revives
		puppy.tick(STEP)
	assert_false(puppy.is_held(), "still free after 4 s of ticks")
	assert_eq(stats.confidence, 50.0, "still no reward")
	assert_eq(GameState.get_flag(puppy_flag, false), false, "still no puppy flag")

	# Back out, a fresh E on the new world's cat rewards once.
	assert_true(await router.go_to("neighborhood", "from_house"), "back outside")
	var world: Node = await _settle_outside(c)
	assert_false(puppy.is_held(), "free outside")
	var cat: Node = _real_discovery(world, REAL_ID)
	assert_true(cat != null and cat != s["cat"], "a fresh world, a fresh cat node")
	_inject_slow(world, slow)
	var rest: Vector2i = _stand_beside(c, cat)
	await _press_e_on(player, cat, slow, 2)
	assert_true(puppy.is_held() and puppy._hold_owner == DogController.OWNER_DISCOVERY, "the fresh E investigates")
	var run: Dictionary = await _run_investigation(puppy, rest)
	assert_true(run["done"], "it ended")
	assert_eq(puppy.get_mover().cell, rest, "back on its rest cell")
	_assert_clean_sequence(puppy, "after the fresh E")
	assert_eq(GameState.get_flag(puppy_flag, false), true, "the puppy's flag")
	_near(stats.confidence, 50.0 + gain, "Confidence rose by confidence_gain, once")
	assert_eq(_added_flags(s["keys_before"]), [puppy_flag, WORLD_FLAG] as Array, "only the two expected keys")
	slow.queue_free()
	await _teardown(c)


func test_walking_away_beyond_the_leash_mid_investigation_releases_without_a_reward() -> void:
	var s: Dictionary = await _real_cat_setup()
	var c: Dictionary = s["c"]
	var player: PlayerController = c["player"]
	var puppy: DogController = c["puppy"]
	var router: SceneRouterScript = c["router"]
	var slow: SlowUI = s["slow"]
	var cat: Node = s["cat"]
	var puppy_flag: String = s["puppy_flag"]
	var gain: float = s["gain"]
	var stats := GameState.puppy
	var pm := player.get_mover()
	var grid: WorldGrid = router.get_world().call("get_grid")
	var doors: Array[Vector2i] = DogController.door_cells(router.get_world())
	var adjacent: bool = WorldGrid.manhattan(s["rest"], s["target"]) <= 1

	# A free cell well beyond the leash from the cat.
	var far: Vector2i = NO_CELL
	var bounds: Rect2i = grid.get_bounds()
	for y: int in range(bounds.position.y, bounds.end.y):
		for x: int in range(bounds.position.x, bounds.end.x):
			var cell := Vector2i(x, y)
			if far == NO_CELL and WorldGrid.manhattan(cell, s["target"]) > puppy.follow.leash_max + 4 \
					and not grid.is_blocked(cell) and not cell in doors:
				far = cell
	assert_true(far != NO_CELL, "a far free cell")

	var rest: Vector2i = s["rest"]
	for round: int in 2:
		# Round 0 walks away while the puppy steps out; round 1 while it sniffs.
		var phases: Array[int] = [DogController.DiscoveryPhase.SNIFF]
		if round == 0 and not adjacent:
			phases = [DogController.DiscoveryPhase.STEP_OUT]
		await _press_e_on(player, cat, slow, round + 1)
		assert_true(puppy.is_held() and puppy._hold_owner == DogController.OWNER_DISCOVERY, "round %d: investigating" % round)
		assert_true(await _tick_to_phase(puppy, phases), "round %d: mid-investigation" % round)
		assert_true(pm.place(far), "round %d: the player is far away" % round)
		assert_true(WorldGrid.manhattan(puppy.get_mover().cell, pm.cell) > puppy.follow.leash_max, "round %d: beyond the leash" % round)
		puppy.tick(STEP)
		assert_false(puppy.is_held(), "round %d: released" % round)
		_assert_clean_sequence(puppy, "round %d" % round)
		assert_eq(GameState.get_flag(puppy_flag, false), false, "round %d: no puppy flag" % round)
		assert_eq(stats.confidence, 50.0, "round %d: no reward" % round)
		for i: int in 200:
			puppy.tick(STEP)
			if i % 20 == 0:
				await _tree().process_frame
		assert_false(puppy.is_held(), "round %d: nothing grabs it again" % round)
		assert_eq(stats.confidence, 50.0, "round %d: still no reward" % round)
		assert_eq(GameState.get_flag(WORLD_FLAG, false), true, "round %d: world's flag stays" % round)
		# Back beside the cat (the walk-away undone) before the next try.
		assert_true(await _tick_until(puppy, func() -> bool: return not puppy.get_mover().is_moving(), 120), "settled")
		rest = _stand_beside(c, cat)

	# The player comes back: a fresh E rewards once.
	await _press_e_on(player, cat, slow, 3)
	var run: Dictionary = await _run_investigation(puppy, rest)
	assert_true(run["done"], "the third E ended")
	assert_eq(puppy.get_mover().cell, rest, "back on its rest cell")
	_assert_clean_sequence(puppy, "after the third E")
	assert_eq(GameState.get_flag(puppy_flag, false), true, "the puppy's flag")
	_near(stats.confidence, 50.0 + gain, "Confidence rose by confidence_gain in total")
	assert_eq(_added_flags(s["keys_before"]), [puppy_flag, WORLD_FLAG] as Array, "only the two expected keys")
	slow.queue_free()
	await _teardown(c)

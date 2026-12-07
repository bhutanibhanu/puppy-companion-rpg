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
const Leash := preload("res://scripts/puppy/leash.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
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
func _tick_until(dog: DogController, done: Callable, max_frames: int = 400, dt: float = 0.1) -> bool:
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
	assert_true("pose_cue_enabled" in puppy and puppy.pose_cue_enabled == true, "pose_cue_enabled on")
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

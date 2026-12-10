## T12: the main boot scene (debug quick-start), its ContentDB-driven defaults, the F3 debug
## overlay's text, and an automated walkthrough of the foundation's manual play check: boot into
## the house, collide with a wall, the puppy trail-follows, E on the food bowl opens / advances /
## closes the dialogue, the door leads outside and back with the right spawns.
## Self-contained: Main gets a FRESH SceneRouter (tiny fade and step times) and the house's
## Interactables and the overlay get a FRESH UI facade, so the SceneRouter and UI autoloads stay
## idle (tests/core/test_ui_queue.gd asserts the UI autoload is idle). Main's DialogueDirector
## registers its handler on the UI autoload only while Main lives (D-031): that builds nothing and
## is cleared when Main is freed, which a test checks. Main's GameState.new_game is undone at the
## end (GameState restored to what the test found, locks cleared). Every wait has a time budget
## (_wait_until), so a broken boot fails instead of hanging the runner.
## puppy-m1 T7: the puppy is the DogController (dog.tscn), ticking itself (auto_tick stays on, so
## this proves the real boot). Its curious idle flavor needs the player still for idle_delay_s +
## the idle interval (0.5 s + 2.0 s in data/puppy/, longer after a reaction) before it sniffs a
## tile away; the walk never stands still that long, so every step keeps the exact "took the
## cell the player left" check. Only the checks after a pause (the wall bump, the dialogue)
## accept a puppy that is idle-sniffing one tile off its spot (_on_or_sniffing_from).
extends "res://tests/test_case.gd"

const Main := preload("res://scripts/core/main.gd")
const MainScene := preload("res://scenes/main/main.tscn")
const DebugOverlay := preload("res://scripts/core/debug_overlay.gd")
const SceneRouterScript := preload("res://scripts/core/scene_router.gd")
const UIScript := preload("res://scripts/core/ui.gd")
const ContentDB := preload("res://scripts/core/content_db.gd")
const PlayerScene := preload("res://scenes/actors/player/player.tscn")
const PlayerController := preload("res://scripts/core/player_controller.gd")
const DogController := preload("res://scripts/puppy/dog_controller.gd")
const PuppyBrain := preload("res://scripts/puppy/puppy_brain.gd")
const TrailFollow := preload("res://scripts/puppy/trail_follow.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const Interactable := preload("res://scripts/core/interactable.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")
const DialogueDirector := preload("res://scripts/dialogue/dialogue_director.gd")
const NpcDirector := preload("res://scripts/npc/npc_director.gd")
const EncounterDirector := preload("res://scripts/encounter/encounter_director.gd")
const HomeActions := preload("res://scripts/menus/home_actions.gd")

const STEP: float = 0.02
const FADE: float = 0.01
const WAIT_MS: int = 3000
const R: Vector2i = Vector2i.RIGHT
const L: Vector2i = Vector2i.LEFT
const U: Vector2i = Vector2i.UP
const D: Vector2i = Vector2i.DOWN
## Map coordinates the hand-written walk relies on (data/maps/*.json, checked in the test).
const HOUSE_START: Vector2i = Vector2i(5, 5)
const HOUSE_BOWL: Vector2i = Vector2i(10, 1)
const HOUSE_DOOR: Vector2i = Vector2i(6, 9)
const HOUSE_FROM_OUTSIDE: Vector2i = Vector2i(6, 8)
const HOOD_FROM_HOUSE: Vector2i = Vector2i(5, 6)
const HOOD_DOOR: Vector2i = Vector2i(5, 5)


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


func _key(keycode: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	event.pressed = true
	return event


# --- Overlay text (pure) -----------------------------------------------------------------------

func test_overlay_text_for_an_empty_snapshot() -> void:
	var text: String = DebugOverlay.build_text({})
	assert_has(text, "scene: -")
	assert_has(text, "player: - facing -")
	assert_has(text, "locks: none")
	assert_has(text, "dialogue: closed  choice: closed")
	assert_has(text, "bond -")
	assert_has(text, "cell -")


func test_overlay_text_shows_every_field() -> void:
	var text: String = DebugOverlay.build_text({
		"scene_id": "house",
		"transitioning": true,
		"player_cell": Vector2i(5, 5),
		"player_facing": Vector2i.DOWN,
		"lock_reasons": PackedStringArray(["dialogue", "scene_transition"]),
		"dialogue_open": true,
		"choice_open": false,
		"puppy": {"name": "Biscuit", "breed_id": "retriever", "fur_id": "retriever_golden",
				"temperament_id": "curious", "health": "HEALTHY",
				"stats": {"bond": 50.0, "confidence": 40.5, "social_comfort": 50.0, "energy": 100.0, "stress": 0.0}},
		"puppy_cell": Vector2i(5, 4),
	})
	assert_has(text, "scene: house (transition)")
	assert_has(text, "player: (5, 5) facing down")
	assert_has(text, "locks: dialogue, scene_transition")
	assert_has(text, "dialogue: open  choice: closed")
	assert_has(text, "puppy: Biscuit  retriever / retriever_golden  curious")
	for part: String in ["bond 50.0", "confidence 40.5", "social_comfort 50.0", "energy 100.0", "stress 0.0", "health HEALTHY"]:
		assert_has(text, part)
	assert_has(text, "cell (5, 4)")
	assert_true(text.split("\n").size() <= 10, "fits the top-left corner")


func test_overlay_facing_names() -> void:
	assert_eq(DebugOverlay.facing_name(Vector2i.UP), "up")
	assert_eq(DebugOverlay.facing_name(Vector2i.LEFT), "left")
	assert_eq(DebugOverlay.facing_name(Vector2i.RIGHT), "right")
	assert_eq(DebugOverlay.facing_name(Vector2i.ZERO), "-")
	assert_eq(DebugOverlay.facing_name(null), "-")


func test_overlay_layer_is_hidden_and_never_blocks_the_mouse() -> void:
	var overlay: DebugOverlay = DebugOverlay.new()
	assert_true(overlay.layer > UIScript.UI_LAYER and overlay.layer < SceneRouterScript.FADE_LAYER,
			"between the UI (10) and the fade (100)")
	assert_false(overlay.visible, "hidden by default")
	var panel: Control = overlay.get_node("Panel") as Control
	assert_eq(panel.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq((overlay.get_node("Panel/Text") as Control).mouse_filter, Control.MOUSE_FILTER_IGNORE)
	overlay.free()


# --- Defaults ----------------------------------------------------------------------------------

func test_defaults_come_from_content_db() -> void:
	var db: ContentDB = ContentDB.load_default()
	var defaults: Dictionary = Main.build_defaults(db)
	var profile: Variant = defaults["profile"]
	var puppy: Variant = defaults["puppy"]
	var preset: Dictionary = db.list_presets()[0]
	var breed: Dictionary = db.list_breeds()[0]
	assert_eq(profile.name, "Sam")
	assert_eq(profile.preset_id, preset["id"])
	assert_eq(profile.top_color, preset["top_color"])
	assert_eq(profile.bottom_color, preset["bottom_color"])
	assert_eq(puppy.name, "Biscuit")
	assert_eq(puppy.breed_id, breed["id"])
	assert_eq(puppy.fur_id, breed["furs"][0]["id"])
	assert_eq(puppy.temperament_id, "curious")
	assert_eq(puppy.bond, puppy.get_stat("bond"), "balance start values")


func test_defaults_without_content_fall_back_without_crashing() -> void:
	var defaults: Dictionary = Main.build_defaults(ContentDB.new())  # empty: nothing loaded
	assert_eq(defaults["profile"].name, "Sam")
	assert_eq(defaults["profile"].preset_id, "")
	assert_eq(defaults["puppy"].name, "Biscuit")
	assert_eq(defaults["puppy"].breed_id, "")
	assert_eq(defaults["puppy"].fur_id, "")
	assert_eq(defaults["puppy"].temperament_id, "")


func test_main_scene_root_runs_main_gd() -> void:
	assert_eq(ProjectSettings.get_setting("application/run/main_scene"), "res://scenes/main/main.tscn")
	var main: Node = MainScene.instantiate()
	assert_eq(main.name, &"Main")
	assert_eq(main.get_script(), Main)
	main.free()  # never entered the tree: no boot, no puppy


# --- Walkthrough -------------------------------------------------------------------------------

## Both movers idle (the dog's own sniff or bridge steps count as moving) and the trail consumed.
func _settled(player: PlayerController, puppy: DogController) -> bool:
	return not player.get_mover().is_moving() and not puppy.get_mover().is_moving() \
			and puppy.follow.get_trail().is_empty()


## True if the puppy is on `cell`, or the brain went IDLE while the test stood still and the
## puppy sniffed one tile off `cell` (curious idle flavor). Only for checks after a pause.
func _on_or_sniffing_from(puppy: DogController, cell: Vector2i) -> bool:
	var at: Vector2i = puppy.get_mover().cell
	if at == cell:
		return true
	return puppy.brain.get_base_state() == PuppyBrain.State.IDLE and TrailFollow.is_adjacent(at, cell)


## Walks `dirs` one step at a time through the controller's decision (try_move, which honors
## input locks). After each step: the puppy took the cell the player just left (trail-follow).
## Exact even if an idle sniff ran before the step: the player's step puts the brain back in
## FOLLOW and the dog walks (bridges) back onto the trail before _settled holds.
func _walk(player: PlayerController, puppy: DogController, dirs: Array[Vector2i], label: String) -> void:
	for dir: Vector2i in dirs:
		var from: Vector2i = player.get_mover().cell
		assert_true(player.try_move(dir), "%s: step %s from %s started" % [label, dir, from])
		assert_true(await _wait_until(func() -> bool: return _settled(player, puppy)), "%s: settled" % label)
		assert_eq(player.get_mover().cell, from + dir, "%s: player moved" % label)
		assert_eq(puppy.get_mover().cell, from, "%s: puppy took the cell the player left" % label)


func _door_cells(world: Node) -> Array[Vector2i]:
	return DogController.door_cells(world)


## The puppy is in `router`'s world, on its grid, next to the player and not on a door.
func _assert_puppy_beside_player(router: SceneRouterScript, puppy: DogController, label: String) -> void:
	var world: Node = router.get_world()
	var grid: WorldGrid = world.call("get_grid")
	var player_cell: Vector2i = (router.get_player() as PlayerController).get_mover().cell
	var cell: Vector2i = puppy.get_mover().cell
	assert_eq(puppy.get_parent(), world.get_node("Actors"), "%s: puppy in the world's Actors" % label)
	assert_true(puppy.get_mover().get_grid() == grid, "%s: puppy on the world's grid" % label)
	assert_eq(grid.get_occupant(cell), puppy, "%s: puppy registered on its cell" % label)
	assert_true(TrailFollow.is_adjacent(cell, player_cell), "%s: puppy %s next to player %s" % [label, cell, player_cell])
	assert_false(cell in _door_cells(world), "%s: puppy not on a door" % label)
	assert_true(puppy.follow.get_leader() == (router.get_player() as PlayerController).get_mover(),
			"%s: following the player" % label)


func test_boot_walkthrough_house_bowl_door_and_back() -> void:
	var saved_state: Dictionary = GameState.to_dict()
	var autoload_router_world: Node = SceneRouter.get_world()
	var autoload_ui_built: bool = UI.is_built()

	var router: SceneRouterScript = SceneRouterScript.new()
	router.name = "BootTestRouter"
	router.fade_time = FADE
	_tree().root.add_child(router)
	var player: PlayerController = PlayerScene.instantiate()
	player.get_mover().step_time = STEP
	router.set_player(player)
	var ui: UIScript = UIScript.new()
	ui.name = "BootTestUI"
	_tree().root.add_child(ui)

	var main: Main = MainScene.instantiate()
	main.router = router
	main.start_mode = Main.StartMode.QUICK  # explicit (opening-flow T3): AUTO would also resolve to QUICK under the runner
	_tree().root.add_child(main)  # _ready: new_game, World, puppy, overlay, go_to("house")
	var puppy: DogController = main.get_puppy()
	puppy.get_mover().step_time = STEP
	var overlay: DebugOverlay = main.get_overlay()
	overlay.ui = ui
	main.get_npc_director().ui = ui  # NPCs spawned outside talk and bubble through the fresh UI (D-039)
	main.get_encounter_director().ui = ui  # the encounter's dialogue and toast use the fresh UI too
	assert_true(main.get_day_flow() == null, "QUICK mode never installs the day flow (day-flow T12)")
	assert_true(await _wait_until(func() -> bool: return main.is_booted()), "boot finished in time")
	await _run_walkthrough(main, router, player, puppy, overlay, ui)

	main.queue_free()  # frees World -> the world scene -> the player and the puppy
	router.queue_free()
	ui.queue_free()
	await _frames(1)
	assert_false(is_instance_valid(puppy), "puppy freed with main")
	assert_false(is_instance_valid(player), "player freed with main")
	GameState.new_game()  # also clears any lock a failed run left behind
	GameState.from_dict(saved_state)
	assert_false(GameState.is_input_locked())
	assert_true(SceneRouter.get_world() == autoload_router_world, "SceneRouter autoload untouched")
	assert_false(SceneRouter.is_transitioning())
	assert_eq(UI.is_built(), autoload_ui_built, "UI autoload untouched")


## D-031: Main installs the dialogue lane's DialogueDirector before the first go_to. Its handler
## lives on the UI autoload only while Main is in the tree, and registering it builds nothing,
## so the autoload is idle again once Main is freed (tests/core/test_ui_queue.gd runs later).
func test_main_installs_the_dialogue_director_while_it_lives() -> void:
	var saved_state: Dictionary = GameState.to_dict()
	var autoload_ui_built: bool = UI.is_built()
	var autoload_ui_children: int = UI.get_child_count()
	assert_false(UI.has_dialogue_handler(), "precondition: no handler on the UI autoload")

	var router: SceneRouterScript = SceneRouterScript.new()
	router.name = "BootTestRouter"
	router.fade_time = FADE
	_tree().root.add_child(router)
	var player: PlayerController = PlayerScene.instantiate()
	player.get_mover().step_time = STEP
	router.set_player(player)
	var ui: UIScript = UIScript.new()
	ui.name = "BootTestUI"
	_tree().root.add_child(ui)

	# Records whether the handler was there when the first go_to swapped in the house.
	var handler_at_swap: Array[bool] = []
	var on_scene_changed := func(_scene_id: String) -> void:
		handler_at_swap.append(UI.has_dialogue_handler())
	Events.scene_changed.connect(on_scene_changed)

	var main: Main = MainScene.instantiate()
	main.router = router
	_tree().root.add_child(main)  # _ready: ... _install_dialogue(), go_to("house")
	main.get_overlay().ui = ui
	var director: Node = main.get_dialogue_director()
	assert_true(director != null, "installed during _ready")
	assert_true(UI.has_dialogue_handler(), "handler registered by _ready")
	assert_true(await _wait_until(func() -> bool: return main.is_booted()), "boot finished in time")
	Events.scene_changed.disconnect(on_scene_changed)
	assert_eq(handler_at_swap, [true] as Array[bool], "installed before the first go_to swapped")

	assert_true(director == main.get_dialogue_director(), "the getter keeps returning it")
	assert_eq(director.get_script(), DialogueDirector)
	assert_eq(director.get_parent(), main, "a child of Main")
	assert_eq(director.name, &"DialogueDirector")
	assert_true(UI.has_dialogue_handler(), "handler registered while Main lives")
	assert_eq(UI.get_meta(DialogueDirector.HANDLER_META, 0), director.get_instance_id(),
			"the handler is this director's")
	assert_false(director.is_running())
	# npc-m3 (D-112): the NpcDirector's memory wiring fills the DB eagerly at boot so the `npc` rules are on it
	# before the director's own lazy default load could run (owner decision D3/D5, no main.gd edit).
	assert_true(director.db != null, "the NpcMemoryWiring filled the DB at boot")
	assert_true(director.db.get_rules().has_condition("npc"), "with the npc condition registered")
	assert_true(director.db.get_rules().has_effect("npc_event"), "and the npc_event effect")
	assert_eq(director.db.get_errors(), PackedStringArray(), "the real dialogue data loads with zero errors")
	assert_eq(UI.is_built(), autoload_ui_built, "registering the handler built nothing")
	assert_eq(UI.get_child_count(), autoload_ui_children)
	main.call("_install_dialogue")
	assert_true(main.get_dialogue_director() == director, "_install_dialogue is idempotent")

	main.queue_free()
	router.queue_free()
	ui.queue_free()
	await _frames(1)
	assert_false(is_instance_valid(director), "freed with Main")
	assert_false(UI.has_dialogue_handler(), "handler cleared when Main left the tree")
	assert_false(UI.has_meta(DialogueDirector.HANDLER_META), "no director meta left on the autoload")
	assert_eq(UI.is_built(), autoload_ui_built, "UI autoload still unbuilt")
	assert_eq(UI.get_child_count(), autoload_ui_children)
	GameState.new_game()
	GameState.from_dict(saved_state)
	assert_false(GameState.is_input_locked())


## D-039 (npc-m1): Main installs the npc lane's NpcDirector, bound to Main's injected router,
## before the first go_to. The house has no NPCs; going outside spawns exactly one Emma
## (data/npcs/emma.json) into the neighborhood's Actors. The director is idempotent and freed
## with Main. The DialogueDirector and the puppy are installed as before.
func test_main_installs_the_npc_director_while_it_lives() -> void:
	var saved_state: Dictionary = GameState.to_dict()
	var autoload_ui_built: bool = UI.is_built()

	var router: SceneRouterScript = SceneRouterScript.new()
	router.name = "BootTestRouter"
	router.fade_time = FADE
	_tree().root.add_child(router)
	var player: PlayerController = PlayerScene.instantiate()
	player.get_mover().step_time = STEP
	router.set_player(player)
	var ui: UIScript = UIScript.new()
	ui.name = "BootTestUI"
	_tree().root.add_child(ui)

	# Records whether the NPC director was in the tree when each swap announced its scene.
	var director_at_swap: Array[bool] = []
	var main: Main = MainScene.instantiate()
	var on_scene_changed := func(_scene_id: String) -> void:
		var d: Node = main.get_npc_director()
		director_at_swap.append(d != null and d.is_inside_tree())
	Events.scene_changed.connect(on_scene_changed)

	main.router = router
	_tree().root.add_child(main)  # _ready: ... _install_dialogue(), _install_npcs(), go_to("house")
	main.get_overlay().ui = ui
	var director: Node = main.get_npc_director()
	assert_true(director != null, "installed during _ready")
	director.set("ui", ui)
	assert_true(main.get_dialogue_director() != null, "the DialogueDirector is still installed")
	assert_true(main.get_puppy() != null, "the puppy is still created")
	assert_true(await _wait_until(func() -> bool: return main.is_booted()), "boot finished in time")
	_inject_ui(router, ui)
	assert_eq(director_at_swap, [true] as Array[bool], "installed before the first go_to swapped")

	assert_true(director == main.get_npc_director(), "the getter keeps returning it")
	assert_eq(director.get_script(), NpcDirector)
	assert_eq(director.get_parent(), main, "a child of Main")
	assert_eq(director.name, &"NpcDirector")
	assert_true(director.call("get_router") == router, "bound to Main's injected router")
	assert_eq(director.call("get_npcs"), [], "no NPCs in the house")
	main.call("_install_npcs")
	assert_true(main.get_npc_director() == director, "_install_npcs is idempotent")
	assert_eq(main.get_children().filter(func(n: Node) -> bool: return n.get_script() == NpcDirector).size(), 1,
			"one director")

	# Outside: exactly one Emma and (npc-m4) one Mrs. Wilson, spawned by Main's director into the neighborhood's Actors.
	assert_true(await router.go_to("neighborhood", "from_house"), "went outside")
	_inject_ui(router, ui)
	var npcs: Array = director.call("get_npcs")
	var ids: Array = npcs.map(func(n: Node) -> String: return str(n.call("get_npc_id")))
	ids.sort()
	assert_eq(ids, ["emma", "mrs_wilson"], "Emma and Mrs. Wilson outside, one each")
	for npc: Node in npcs:
		assert_eq(npc.get_parent(), router.get_world().get_node("Actors"))
	assert_true(main.get_puppy().is_inside_tree(), "the puppy came outside too")
	Events.scene_changed.disconnect(on_scene_changed)

	main.queue_free()
	router.queue_free()
	ui.queue_free()
	await _frames(1)
	assert_false(is_instance_valid(director), "freed with Main")
	assert_eq(UI.is_built(), autoload_ui_built, "UI autoload untouched")
	GameState.new_game()
	GameState.from_dict(saved_state)
	assert_false(GameState.is_input_locked())


## encounter-emma-cooper T18: Main installs the EncounterDirector right after the NpcDirector and
## before the first go_to, bound to Main's injected router. Idempotent, freed with Main, and the
## UI autoload stays idle.
func test_main_installs_the_encounter_director_while_it_lives() -> void:
	var saved_state: Dictionary = GameState.to_dict()
	var autoload_ui_built: bool = UI.is_built()
	var autoload_ui_children: int = UI.get_child_count()

	var router: SceneRouterScript = SceneRouterScript.new()
	router.name = "BootTestRouter"
	router.fade_time = FADE
	_tree().root.add_child(router)
	var player: PlayerController = PlayerScene.instantiate()
	player.get_mover().step_time = STEP
	router.set_player(player)
	var ui: UIScript = UIScript.new()
	ui.name = "BootTestUI"
	_tree().root.add_child(ui)

	# Records whether both directors were in the tree when each swap announced its scene.
	var directors_at_swap: Array[bool] = []
	var main: Main = MainScene.instantiate()
	assert_true(main.get_encounter_director() == null, "no encounter director before _ready")
	var on_scene_changed := func(_scene_id: String) -> void:
		var d: Node = main.get_encounter_director()
		var n: Node = main.get_npc_director()
		directors_at_swap.append(d != null and d.is_inside_tree() and n != null and n.is_inside_tree()
				and n.get_index() < d.get_index())
	Events.scene_changed.connect(on_scene_changed)

	main.router = router
	_tree().root.add_child(main)  # _ready: ... _install_npcs(), _install_encounters(), go_to("house")
	main.get_overlay().ui = ui
	var director: Node = main.get_encounter_director()
	assert_true(director != null, "installed during _ready")
	director.set("ui", ui)
	main.get_npc_director().ui = ui
	assert_true(await _wait_until(func() -> bool: return main.is_booted()), "boot finished in time")
	_inject_ui(router, ui)
	assert_eq(directors_at_swap, [true] as Array[bool],
			"both installed (the NPC director first) before the first go_to swapped")

	assert_true(director == main.get_encounter_director(), "the getter keeps returning it")
	assert_eq(director.get_script(), EncounterDirector)
	assert_eq(director.get_parent(), main, "a child of Main")
	assert_eq(director.name, &"EncounterDirector")
	assert_true(director.call("get_router") == router, "bound to Main's injected router")
	main.call("_install_encounters")
	assert_true(main.get_encounter_director() == director, "_install_encounters is idempotent")
	assert_eq(main.get_children().filter(func(n: Node) -> bool: return n.get_script() == EncounterDirector).size(), 1,
			"one director")
	Events.scene_changed.disconnect(on_scene_changed)

	main.queue_free()
	router.queue_free()
	ui.queue_free()
	await _frames(1)
	assert_false(is_instance_valid(director), "freed with Main")
	assert_eq(UI.is_built(), autoload_ui_built, "UI autoload untouched")
	assert_eq(UI.get_child_count(), autoload_ui_children)
	GameState.new_game()
	GameState.from_dict(saved_state)
	assert_false(GameState.is_input_locked())


## Points every Interactable in the router's current world at `ui` (keeps the UI autoload idle).
func _inject_ui(router: SceneRouterScript, ui: UIScript) -> void:
	var world: Node = router.get_world()
	if world == null:
		return
	for node: Node in _tree().get_nodes_in_group(Interactable.GROUP):
		if world.is_ancestor_of(node):
			node.set("ui", ui)


func _run_walkthrough(main: Main, router: SceneRouterScript, player: PlayerController,
		puppy: DogController, overlay: DebugOverlay, ui: UIScript) -> void:
	# --- Boot state ---
	var db: ContentDB = ContentDB.load_default()
	var breed: Dictionary = db.list_breeds()[0]
	assert_eq(GameState.player.name, "Sam")
	assert_eq(GameState.player.preset_id, db.list_presets()[0]["id"])
	assert_eq(GameState.puppy.name, "Biscuit")
	assert_eq(GameState.puppy.breed_id, breed["id"])
	assert_eq(GameState.puppy.fur_id, breed["furs"][0]["id"])
	assert_eq(GameState.puppy.temperament_id, "curious")
	assert_eq(router.get_current_scene_id(), "house")
	assert_true(router.get_world_parent() == main.get_world_host(), "router uses Main's World")
	assert_eq(main.get_world_host().name, &"World")
	var house: Node = router.get_world()
	if house == null:
		assert_true(false, "no world loaded, walkthrough skipped")
		return
	assert_eq(house.get_parent(), main.get_world_host())
	assert_eq(house.call("get_marker_cell", "spawn:start"), HOUSE_START, "map: start spawn")
	assert_eq(house.call("get_marker_cell", "object:food_bowl"), HOUSE_BOWL, "map: food bowl")
	assert_eq(house.call("get_marker_cell", "door:front"), HOUSE_DOOR, "map: front door")
	assert_eq(house.call("get_marker_cell", "spawn:from_outside"), HOUSE_FROM_OUTSIDE, "map: from_outside")
	var pm: GridMover = player.get_mover()
	assert_eq(pm.cell, HOUSE_START, "player on spawn:start")
	assert_eq(pm.facing, D, "facing down")
	_assert_puppy_beside_player(router, puppy, "boot")
	assert_eq(Main.PUPPY_SCENE_PATH, "res://scenes/actors/dog/dog.tscn")
	assert_eq(puppy.scene_file_path, Main.PUPPY_SCENE_PATH, "Main instanced dog.tscn")
	assert_eq(puppy.get_script(), DogController, "the puppy is the dog controller")
	assert_true(puppy.auto_tick, "the real boot: the dog ticks itself")
	assert_eq((puppy.get_node("Body") as ColorRect).color,
			Color.html(db.get_fur(breed["id"], breed["furs"][0]["id"])["color"]), "puppy in the first fur color")
	assert_eq(puppy.dog_name, "Biscuit", "refresh_color(db) read the name")
	assert_eq(puppy.brain.get_idle_action(), db.get_temperament("curious")["flavor"]["idle_action"],
			"refresh_color(db) applied the curious flavor")
	assert_false(GameState.is_input_locked(), "unlocked after the transition")
	assert_false(overlay.visible, "overlay hidden at boot")

	# Inject the fresh UI into this house's Interactables (the autoload must stay idle).
	var bowl: Interactable = null
	for node: Node in _tree().get_nodes_in_group(Interactable.GROUP):
		if house.is_ancestor_of(node):
			node.set("ui", ui)
			if (node as Interactable).has_cell(HOUSE_BOWL):
				bowl = node as Interactable
	assert_true(bowl != null, "the house has the food bowl")
	if bowl == null:
		return

	# --- Walk right to the east wall, bump it (collision: turn only) ---
	await _walk(player, puppy, [R, R, R, R, R, R, R], "to the east wall")
	var puppy_cell: Vector2i = puppy.get_mover().cell
	assert_false(player.try_move(R), "the wall blocks")
	await _frames(2)
	assert_eq(pm.cell, Vector2i(12, 5), "did not move into the wall")
	assert_eq(pm.facing, R, "only turned")
	assert_false(pm.is_moving())
	assert_true(_on_or_sniffing_from(puppy, puppy_cell), "puppy unaffected by the bump")

	# --- Walk to the bowl's front cell, bump the bowl (it is solid) so the player faces it ---
	await _walk(player, puppy, [U, L, U, U, L], "to the bowl")
	assert_eq(pm.cell, HOUSE_BOWL + D, "in front of the bowl")
	assert_false(player.try_move(U), "the bowl blocks")
	assert_eq(pm.facing, U, "facing the bowl")
	puppy_cell = puppy.get_mover().cell

	# --- E on the bowl: open, advance, close ---
	var requests: Array = []
	var on_request := func(target: Node) -> void: requests.append(target)
	Events.interaction_requested.connect(on_request)
	assert_eq(player.try_interact(), bowl, "interact targets the bowl")
	assert_true(ui.is_dialogue_open(), "dialogue opened")
	assert_eq(ui.get_current_line().get("text"), bowl.lines[0], "the bowl's first line")
	assert_eq(ui.get_current_line().get("speaker"), bowl.speaker)
	assert_has(GameState.get_input_lock_reasons(), UIScript.LOCK_DIALOGUE, "locked while open")
	assert_false(player.try_move(D), "no walking during the dialogue")
	overlay.refresh()
	assert_has(overlay.get_text(), "dialogue: open")
	assert_has(overlay.get_text(), "locks: dialogue")
	var root: Window = _tree().root
	for i: int in range(1, bowl.lines.size()):
		await _frames(1)
		root.push_input(_key(KEY_E))
		assert_eq(ui.get_current_line().get("text"), bowl.lines[i], "E advanced to line %d" % (i + 1))
	await _frames(1)
	root.push_input(_key(KEY_E))
	assert_false(ui.is_dialogue_open(), "E on the last line closed it")
	assert_false(GameState.is_input_locked(), "unlocked after the dialogue")
	await _frames(2)
	assert_eq(requests.size(), 1, "closing did not re-trigger the bowl")
	Events.interaction_requested.disconnect(on_request)
	assert_true(_on_or_sniffing_from(puppy, puppy_cell),
			"puppy stayed by the player through the dialogue (%s, was %s)" % [puppy.get_mover().cell, puppy_cell])
	assert_false(puppy.is_held(), "the dialogue never holds the puppy")

	# --- Walk to the door: house -> neighborhood ---
	await _walk(player, puppy, [D, D, D, D, D, D, L, L, L, L], "to the house door")
	assert_eq(pm.cell, HOUSE_FROM_OUTSIDE, "above the door")
	assert_true(player.try_move(D), "step onto the door")
	assert_true(await _wait_until(func() -> bool:
		return router.get_current_scene_id() == "neighborhood" and not router.is_transitioning()), "door led outside")
	var hood: Node = router.get_world()
	assert_eq(hood.call("get_marker_cell", "spawn:from_house"), HOOD_FROM_HOUSE, "map: from_house")
	assert_eq(hood.call("get_marker_cell", "door:player_house"), HOOD_DOOR, "map: player_house door")
	assert_eq(pm.cell, HOOD_FROM_HOUSE, "player on spawn:from_house")
	assert_eq(pm.facing, D)
	_assert_puppy_beside_player(router, puppy, "neighborhood arrival")
	assert_false(GameState.is_input_locked(), "unlocked after the transition")
	await _frames(1)
	assert_false(is_instance_valid(house), "the house was freed")

	# --- Still following outside, then back through the door: neighborhood -> house ---
	await _walk(player, puppy, [D, R, U, L], "around the neighborhood spawn")
	assert_eq(pm.cell, HOOD_DOOR + D, "below the door")
	assert_true(player.try_move(U), "step onto the neighborhood door")
	assert_true(await _wait_until(func() -> bool:
		return router.get_current_scene_id() == "house" and not router.is_transitioning()), "door led inside")
	assert_eq(pm.cell, HOUSE_FROM_OUTSIDE, "player on spawn:from_outside")
	assert_eq(pm.facing, U)
	_assert_puppy_beside_player(router, puppy, "house return")
	assert_false(GameState.is_input_locked())
	await _walk(player, puppy, [U], "back in the house")

	# --- F3 toggles the overlay ---
	root.push_input(_key(KEY_F3))
	assert_true(overlay.visible, "F3 shows the overlay")
	var text: String = overlay.get_text()
	assert_has(text, "scene: house")
	assert_has(text, "player: (%d, %d) facing up" % [pm.cell.x, pm.cell.y])
	assert_has(text, "locks: none")
	assert_has(text, "puppy: Biscuit")
	assert_has(text, "cell (%d, %d)" % [puppy.get_mover().cell.x, puppy.get_mover().cell.y])
	await _frames(1)
	root.push_input(_key(KEY_F3))
	assert_false(overlay.visible, "F3 hides it again")


## home-actions T4 (approved main.gd edit): Main installs the ONE HomeActions right after the EncounterDirector and before the first go_to, in
## QUICK mode too (the ask dialogues are shared by every mode). Bound to Main's router, its puppy and its dialogue director; the test switch
## `fixture_instant` is off; idempotent, one set of listeners, freed with Main.
func test_main_installs_one_home_actions_in_quick_mode_before_the_first_swap() -> void:
	var saved_state: Dictionary = GameState.to_dict()
	var router: SceneRouterScript = SceneRouterScript.new()
	router.name = "BootTestRouter"
	router.fade_time = FADE
	_tree().root.add_child(router)
	var player: PlayerController = PlayerScene.instantiate()
	player.get_mover().step_time = STEP
	router.set_player(player)
	var ui: UIScript = UIScript.new()
	ui.name = "BootTestUI"
	_tree().root.add_child(ui)
	var seen_at_swap: Array[bool] = []
	var main: Main = MainScene.instantiate()
	assert_true(main.get_home_actions() == null, "none before _ready")
	var on_scene_changed := func(_scene_id: String) -> void:
		var h: Node = main.get_home_actions()
		var e: Node = main.get_encounter_director()
		seen_at_swap.append(h != null and h.is_inside_tree() and e != null and e.get_index() < h.get_index())
	Events.scene_changed.connect(on_scene_changed)
	main.router = router
	main.start_mode = Main.StartMode.QUICK
	var listeners_before: int = Events.dialogue_started.get_connections().size()
	_tree().root.add_child(main)
	main.get_overlay().ui = ui
	main.get_npc_director().ui = ui
	assert_true(await _wait_until(func() -> bool: return main.is_booted()), "boot finished in time")
	_inject_ui(router, ui)
	var actions: HomeActions = main.get_home_actions()
	assert_true(actions != null, "installed during _ready")
	assert_eq(seen_at_swap, [true] as Array[bool], "installed after the encounter director and before the first go_to swapped")
	assert_eq(actions.get_script(), HomeActions)
	assert_eq(actions.get_parent(), main, "a child of Main")
	assert_true(actions.router == router, "bound to Main's injected router")
	assert_true(actions.dog == main.get_puppy(), "bound to Main's puppy")
	assert_true(actions.director == main.get_dialogue_director(), "bound to the dialogue director")
	assert_false(actions.fixture_instant, "production never sets the test switch")
	assert_true(actions.opening == null, "no opening in QUICK mode")
	main.call("_install_home_actions")
	assert_true(main.get_home_actions() == actions, "_install_home_actions is idempotent")
	assert_eq(main.get_children().filter(func(n: Node) -> bool: return n.get_script() == HomeActions).size(), 1, "one executor")
	assert_eq(Events.dialogue_started.get_connections().size() - listeners_before >= 1, true, "its listener is connected")
	var own: int = Events.dialogue_started.get_connections().filter(func(c: Dictionary) -> bool: return (c["callable"] as Callable).get_object() == actions).size()
	assert_eq(own, 1, "exactly one dialogue_started listener of its own")
	Events.scene_changed.disconnect(on_scene_changed)
	main.queue_free()
	router.queue_free()
	ui.queue_free()
	await _frames(1)
	assert_false(is_instance_valid(actions), "freed with Main")
	assert_eq(Events.dialogue_started.get_connections().filter(func(c: Dictionary) -> bool: return not is_instance_valid((c["callable"] as Callable).get_object())).size(), 0, "no stale listener")
	GameState.new_game()
	GameState.from_dict(saved_state)
	assert_false(GameState.is_input_locked())

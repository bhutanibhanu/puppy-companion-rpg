## world-m1 T8: CameraFocus, the encounter camera focus helper. Focus (anchor under the player,
## center, integer zoom, limits refreshed, engine screen center), live tracking, freed targets,
## refocus, release (idempotent), auto-release on a scene change and when the helper leaves the
## tree, bad input, the idle-router default, and the camera outside a focus.
## Uses a FRESH SceneRouter (never the autoload is driven) with its own world host, the real
## neighborhood reached via go_to("neighborhood", "from_house"), a fresh UI injected into the
## world's Interactables, and a fast injected player. Every wait has a frame or time budget and
## each test frees what it created. GameState only sees the router's own lock push/pop.
extends "res://tests/test_case.gd"

const SceneRouterScript := preload("res://scripts/core/scene_router.gd")
const FollowCamera := preload("res://scripts/core/follow_camera.gd")
const CameraFraming := preload("res://scripts/world/camera_framing.gd")
const CameraFocus := preload("res://scripts/world/camera_focus.gd")
const Interactable := preload("res://scripts/core/interactable.gd")
const UIScript := preload("res://scripts/core/ui.gd")
const PlayerScene := preload("res://scenes/actors/player/player.tscn")
const PlayerController := preload("res://scripts/core/player_controller.gd")

const FADE: float = 0.01
const STEP: float = 0.02
const WAIT_MS: int = 3000
const VIEW: Vector2 = Vector2(480, 270)
const VIEW_Z2: Vector2 = Vector2(240, 135)
const NEIGHBORHOOD_PX: Rect2 = Rect2(0, 0, 768, 448)
const HOUSE_PX: Rect2 = Rect2(0, 0, 224, 160)
## data/scenes.json frames the house for the PD-1 trial (art-pass-1 T19): zoom 2, margin [16, 32, 16, 16].
const HOUSE_FRAMED_PX: Rect2 = Rect2(-16, -32, 256, 208)
const HOUSE_ZOOM: int = 2

var _host: Node2D = null
var _ui: UIScript = null


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _frames(n: int) -> void:
	for i: int in n:
		await _tree().process_frame


func _wait_until(cond: Callable) -> bool:
	var deadline: int = Time.get_ticks_msec() + WAIT_MS
	while not cond.call() and Time.get_ticks_msec() < deadline:
		await _tree().process_frame
	return cond.call()


## A fresh router in the tree with its own world host, a fast injected player and a fresh UI.
func _router() -> SceneRouterScript:
	var router: SceneRouterScript = SceneRouterScript.new()
	router.fade_time = FADE
	_tree().root.add_child(router)
	router.load_registry()
	_host = Node2D.new()
	_host.name = "CameraFocusTestHost"
	_tree().root.add_child(_host)
	router.set_world_parent(_host)
	var player: PlayerController = PlayerScene.instantiate()
	player.get_mover().step_time = STEP
	router.set_player(player)
	_ui = UIScript.new()
	_ui.name = "CameraFocusTestUI"
	_tree().root.add_child(_ui)
	return router


## Runs router.go_to with a time budget and injects the fresh UI into the new world's Interactables.
func _go(router: SceneRouterScript, scene_id: String, spawn_id: String) -> bool:
	var state: Dictionary = {"done": false, "ok": false}
	var run := func() -> void:
		state["ok"] = await router.go_to(scene_id, spawn_id)
		state["done"] = true
	run.call()
	var finished: bool = await _wait_until(func() -> bool: return state["done"])
	assert_true(finished, "go_to(%s, %s) finished in time" % [scene_id, spawn_id])
	if router.get_world() != null:
		for node: Node in router.get_world().find_children("*", "", true, false):
			if node.get_script() == Interactable:
				node.set("ui", _ui)
	return state["ok"]


## A router in the real neighborhood plus a helper (under the tree root) wired to it.
func _setup() -> Dictionary:
	var router: SceneRouterScript = _router()
	assert_true(await _go(router, "neighborhood", "from_house"), "neighborhood loaded")
	var helper: CameraFocus = CameraFocus.new()
	helper.name = "CameraFocusUnderTest"
	helper.router = router
	_tree().root.add_child(helper)
	return {"router": router, "helper": helper, "camera": router.get_camera(),
			"player": router.get_player()}


func _cleanup(env: Dictionary) -> void:
	var helper: Variant = env.get("helper")
	if is_instance_valid(helper):
		(helper as Node).free()
	if is_instance_valid(_host):
		_host.queue_free()
	if is_instance_valid(_ui):
		_ui.queue_free()
	(env["router"] as Node).queue_free()
	await _frames(1)


## A marker Node2D in the current world at global `pos`.
func _marker(router: SceneRouterScript, marker_name: String, pos: Vector2) -> Node2D:
	var n := Node2D.new()
	n.name = marker_name
	router.get_world().add_child(n)
	n.global_position = pos
	return n


func _pts(list: Array) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for p: Vector2 in list:
		out.append(p)
	return out


func _limits(camera: FollowCamera) -> Rect2i:
	return Rect2i(Vector2i(camera.limit_left, camera.limit_top),
			Vector2i(camera.limit_right - camera.limit_left, camera.limit_bottom - camera.limit_top))


func _anchors_on(player: Node) -> int:
	var count: int = 0
	for child: Node in player.get_children():
		if String(child.name).begins_with(CameraFocus.ANCHOR_NAME):
			count += 1
	return count


## The camera is back on the player at zoom 1 with unzoomed limits for `map_px`.
## `scene_zoom` is the zoom the router gives the current scene (1, or the framed house's 2).
func _assert_restored(camera: FollowCamera, player: Node2D, map_px: Rect2, label: String, scene_zoom: int = 1) -> void:
	assert_eq(camera.get_parent(), player, "%s: camera rides on the player again" % label)
	assert_eq(camera.zoom, Vector2(scene_zoom, scene_zoom), "%s: the scene's own zoom" % label)
	assert_eq(camera.get_view_size(), VIEW / float(scene_zoom), "%s: the scene's own view" % label)
	assert_eq(_limits(camera), FollowCamera.compute_limits(map_px, VIEW / float(scene_zoom)), "%s: limits refreshed" % label)
	assert_true(camera.is_current(), "%s: still the current camera" % label)


# --- Focus ---

func test_focus_frames_targets_with_anchor_zoom_and_limits() -> void:
	var env: Dictionary = await _setup()
	var router: SceneRouterScript = env["router"]
	var helper: CameraFocus = env["helper"]
	var camera: FollowCamera = env["camera"]
	var player: Node2D = env["player"]
	assert_eq(camera.zoom, Vector2.ONE, "unzoomed before the focus")
	var a: Node2D = _marker(router, "A", Vector2(300, 200))
	var b: Node2D = _marker(router, "B", Vector2(381, 251))
	var expected_center: Vector2 = CameraFraming.center_of(_pts([a.global_position, b.global_position]))
	assert_eq(expected_center, Vector2(341, 226), "sanity: rounded center (340.5, 225.5)")

	assert_true(helper.focus([a, b], 2), "focus accepted")
	var anchor: Node2D = helper.get_anchor()
	assert_true(anchor != null, "anchor exists")
	assert_eq(anchor.name, StringName("CameraFocusAnchor"))
	assert_true(anchor.top_level, "anchor is top_level")
	assert_eq(anchor.get_parent(), player, "anchor sits under the persistent player")
	assert_eq(camera.get_parent(), anchor, "camera follows the anchor")
	assert_eq(anchor.global_position, expected_center)
	assert_eq(helper.get_center(), expected_center)
	assert_true(helper.is_focused())
	assert_eq(helper.get_zoom(), 2)
	assert_eq(camera.zoom, Vector2(2, 2))
	assert_eq(camera.get_view_size(), VIEW_Z2, "view halves at zoom 2")
	assert_eq(_limits(camera), FollowCamera.compute_limits(NEIGHBORHOOD_PX, VIEW_Z2),
			"limits refreshed for the zoomed view")
	await _frames(2)
	assert_eq(camera.get_screen_center_position(),
			FollowCamera.compute_position(expected_center, NEIGHBORHOOD_PX, VIEW_Z2), "engine centers the pair")
	assert_eq(camera.get_screen_center_position(), expected_center, "mid-map: no clamp")
	await _cleanup(env)


func test_focus_near_a_map_edge_is_clamped_by_the_map_limits() -> void:
	var env: Dictionary = await _setup()
	var helper: CameraFocus = env["helper"]
	var camera: FollowCamera = env["camera"]
	var center: Vector2 = CameraFraming.center_of(_pts([Vector2(16, 200), Vector2(48, 232)]))
	assert_true(helper.focus([Vector2(16, 200), Vector2(48, 232)], 2), "fixed points accepted")
	assert_eq(helper.get_center(), Vector2(32, 216))
	await _frames(2)
	var expected: Vector2 = FollowCamera.compute_position(center, NEIGHBORHOOD_PX, VIEW_Z2)
	assert_eq(expected, Vector2(120, 216), "sanity: x clamps to half the zoomed view")
	assert_eq(camera.get_screen_center_position(), expected, "engine clamps at the map edge")
	await _cleanup(env)


func test_node_targets_are_tracked_and_freed_ones_dropped() -> void:
	var env: Dictionary = await _setup()
	var router: SceneRouterScript = env["router"]
	var helper: CameraFocus = env["helper"]
	var a: Node2D = _marker(router, "A", Vector2(300, 200))
	var b: Node2D = _marker(router, "B", Vector2(380, 250))
	assert_true(helper.focus([a, b, Vector2(340, 300)], 1), "nodes + a fixed point")
	assert_eq(helper.get_center(), Vector2(340, 250))
	assert_eq(helper.get_zoom(), 1)

	b.global_position = Vector2(420, 210)
	await _frames(1)
	assert_eq(helper.get_anchor().global_position, Vector2(360, 250), "anchor follows a moved target")

	b.free()
	await _frames(1)
	assert_eq(helper.get_anchor().global_position, Vector2(320, 250), "freed target dropped, fixed point kept")
	assert_true(helper.is_focused(), "still focused")
	await _cleanup(env)


func test_all_node_targets_freed_keeps_the_last_center() -> void:
	var env: Dictionary = await _setup()
	var router: SceneRouterScript = env["router"]
	var helper: CameraFocus = env["helper"]
	var a: Node2D = _marker(router, "A", Vector2(300, 200))
	var b: Node2D = _marker(router, "B", Vector2(380, 260))
	assert_true(helper.focus([a, b], 2))
	a.global_position = Vector2(320, 200)
	await _frames(1)
	assert_eq(helper.get_center(), Vector2(350, 230))
	a.free()
	b.free()
	await _frames(2)
	assert_true(helper.is_focused(), "still focused with no targets left")
	assert_eq(helper.get_center(), Vector2(350, 230), "last center kept")
	assert_eq(helper.get_anchor().global_position, Vector2(350, 230))
	assert_eq((env["camera"] as FollowCamera).get_parent(), helper.get_anchor())
	await _cleanup(env)


func test_refocus_reframes_and_release_restores_the_original() -> void:
	var env: Dictionary = await _setup()
	var helper: CameraFocus = env["helper"]
	var camera: FollowCamera = env["camera"]
	var player: Node2D = env["player"]
	assert_true(helper.focus([Vector2(300, 200), Vector2(380, 260)], 2))
	var anchor: Node2D = helper.get_anchor()
	assert_true(helper.focus([Vector2(400, 300)], 3), "refocus while focused")
	assert_eq(helper.get_anchor(), anchor, "same anchor")
	assert_eq(_anchors_on(player), 1, "one anchor only")
	assert_eq(anchor.global_position, Vector2(400, 300), "reframed")
	assert_eq(helper.get_zoom(), 3)
	assert_eq(camera.zoom, Vector2(3, 3))
	assert_eq(_limits(camera), FollowCamera.compute_limits(NEIGHBORHOOD_PX, VIEW / 3.0), "limits for zoom 3")
	assert_eq(camera.get_parent(), anchor)
	helper.release()
	_assert_restored(camera, player, NEIGHBORHOOD_PX, "after refocus + release")
	await _cleanup(env)


# --- Release ---

func test_release_restores_camera_and_frees_the_anchor_idempotently() -> void:
	var env: Dictionary = await _setup()
	var helper: CameraFocus = env["helper"]
	var camera: FollowCamera = env["camera"]
	var player: Node2D = env["player"]
	assert_true(helper.focus([Vector2(300, 200), Vector2(380, 260)], 2))
	var anchor: Node2D = helper.get_anchor()
	helper.release()
	_assert_restored(camera, player, NEIGHBORHOOD_PX, "release")
	assert_false(helper.is_focused())
	assert_eq(helper.get_zoom(), 1, "zoom 1 when not focused")
	assert_eq(helper.get_center(), Vector2.ZERO)
	assert_eq(helper.get_anchor(), null)
	assert_eq(_anchors_on(player), 0, "anchor removed from the player")
	await _frames(1)
	assert_false(is_instance_valid(anchor), "anchor freed")
	await _frames(2)
	assert_eq(camera.get_screen_center_position(),
			FollowCamera.compute_position(player.global_position, NEIGHBORHOOD_PX, VIEW), "back on the player")

	helper.release()  # no-op
	_assert_restored(camera, player, NEIGHBORHOOD_PX, "second release")
	assert_false(helper.is_focused())
	await _cleanup(env)


func test_scene_change_while_focused_auto_releases() -> void:
	var env: Dictionary = await _setup()
	var router: SceneRouterScript = env["router"]
	var helper: CameraFocus = env["helper"]
	var camera: FollowCamera = env["camera"]
	var player: Node2D = env["player"]
	var a: Node2D = _marker(router, "A", Vector2(300, 200))
	assert_true(helper.focus([a, Vector2(380, 260)], 2))
	var anchor: Node2D = helper.get_anchor()
	assert_true(await _go(router, "house", "from_outside"), "went to the house")
	assert_false(helper.is_focused(), "auto-released on scene_changed")
	_assert_restored(camera, player, HOUSE_FRAMED_PX, "after the swap", HOUSE_ZOOM)
	assert_eq(camera.map_rect, HOUSE_FRAMED_PX)
	assert_eq(_anchors_on(player), 0)
	await _frames(1)
	assert_false(is_instance_valid(anchor), "anchor freed")
	assert_false(is_instance_valid(a), "the old world's marker went with it")
	await _cleanup(env)


func test_helper_leaving_the_tree_releases() -> void:
	var env: Dictionary = await _setup()
	var helper: CameraFocus = env["helper"]
	var camera: FollowCamera = env["camera"]
	var player: Node2D = env["player"]
	assert_true(helper.focus([Vector2(300, 200)], 3))
	var anchor: Node2D = helper.get_anchor()
	helper.free()
	_assert_restored(camera, player, NEIGHBORHOOD_PX, "helper freed")
	assert_eq(_anchors_on(player), 0)
	await _frames(1)
	assert_false(is_instance_valid(anchor), "anchor freed")
	await _cleanup(env)


func test_helper_queue_freed_with_its_encounter_node_releases() -> void:
	var env: Dictionary = await _setup()
	var router: SceneRouterScript = env["router"]
	var camera: FollowCamera = env["camera"]
	var player: Node2D = env["player"]
	# An encounter-style owner node in the world, holding the helper.
	var encounter := Node2D.new()
	encounter.name = "FakeEncounter"
	router.get_world().add_child(encounter)
	var helper: CameraFocus = CameraFocus.new()
	helper.router = router
	encounter.add_child(helper)
	assert_true(helper.focus([Vector2(300, 200), Vector2(330, 220)], 2))
	encounter.queue_free()
	await _frames(1)
	assert_false(is_instance_valid(helper), "helper gone with its encounter")
	_assert_restored(camera, player, NEIGHBORHOOD_PX, "encounter freed")
	assert_eq(_anchors_on(player), 0)
	await _cleanup(env)


func test_helper_inside_the_old_world_releases_during_a_swap() -> void:
	var env: Dictionary = await _setup()
	var router: SceneRouterScript = env["router"]
	var camera: FollowCamera = env["camera"]
	var player: Node2D = env["player"]
	var encounter := Node2D.new()
	encounter.name = "FakeEncounter"
	router.get_world().add_child(encounter)
	var helper: CameraFocus = CameraFocus.new()
	helper.router = router
	encounter.add_child(helper)
	assert_true(helper.focus([Vector2(300, 200), Vector2(330, 220)], 2))
	var anchor: Node2D = helper.get_anchor()
	# The swap takes the player out first, then detaches the old world (the helper's _exit_tree).
	assert_true(await _go(router, "house", "from_outside"), "went to the house")
	_assert_restored(camera, player, HOUSE_FRAMED_PX, "helper left with the old world", HOUSE_ZOOM)
	assert_eq(_anchors_on(player), 0)
	await _frames(1)
	assert_false(is_instance_valid(anchor), "anchor freed")
	assert_false(is_instance_valid(helper), "helper freed with the old world")
	await _cleanup(env)


# --- Bad input ---

func test_bad_input_is_refused_and_changes_nothing() -> void:
	var env: Dictionary = await _setup()
	var router: SceneRouterScript = env["router"]
	var helper: CameraFocus = env["helper"]
	var camera: FollowCamera = env["camera"]
	var player: Node2D = env["player"]
	var freed := Node2D.new()
	freed.free()
	var plain := Node.new()
	var ok_points: Array = [Vector2(300, 200)]
	# [targets, zoom, label]
	var cases: Array = [
		[ok_points, 0, "zoom 0"],
		[ok_points, 4, "zoom 4"],
		[ok_points, -1, "zoom -1"],
		[ok_points, 2.0, "float zoom 2.0"],
		[ok_points, 2.5, "float zoom 2.5"],
		[ok_points, "2", "string zoom"],
		[[], 2, "empty targets"],
		[[null, "x", Vector2i(3, 3), freed, plain], 2, "only invalid entries"],
	]
	for c: Array in cases:
		assert_false(helper.focus(c[0], c[1]), "%s refused" % c[2])
		assert_false(helper.is_focused(), "%s: not focused" % c[2])
		_assert_restored(camera, player, NEIGHBORHOOD_PX, c[2])
		assert_eq(_anchors_on(player), 0, "%s: no anchor" % c[2])

	# Bad input while focused leaves the running focus as it was.
	assert_true(helper.focus([Vector2(300, 200), Vector2(380, 260)], 2))
	var anchor: Node2D = helper.get_anchor()
	assert_false(helper.focus(ok_points, 4), "bad zoom while focused")
	assert_false(helper.focus([], 1), "no targets while focused")
	assert_eq(helper.get_anchor(), anchor)
	assert_eq(helper.get_center(), Vector2(340, 230))
	assert_eq(camera.zoom, Vector2(2, 2))
	assert_eq(camera.get_parent(), anchor)
	helper.release()
	_assert_restored(camera, player, NEIGHBORHOOD_PX, "after the bad refocus attempts")

	# Mixed valid and invalid entries: the invalid ones are skipped.
	var m: Node2D = _marker(router, "M", Vector2(200, 100))
	assert_true(helper.focus([null, m, "x", Vector2(240, 140)], 1), "mixed entries accepted")
	assert_eq(helper.get_center(), Vector2(220, 120))
	helper.release()
	plain.free()
	await _cleanup(env)


func test_router_without_a_world_is_refused_and_not_driven() -> void:
	var router: SceneRouterScript = SceneRouterScript.new()
	var helper: CameraFocus = CameraFocus.new()
	helper.router = router
	_tree().root.add_child(helper)
	assert_false(helper.focus([Vector2(10, 10)], 2), "no world loaded")
	assert_false(helper.is_focused())
	assert_eq(router.get("_camera"), null, "no camera created")
	assert_eq(router.get("_player"), null, "no player created")
	helper.free()
	router.free()


func test_default_router_is_the_autoload_and_stays_idle() -> void:
	var helper: CameraFocus = CameraFocus.new()
	_tree().root.add_child(helper)
	assert_eq(helper.router, null, "no router injected")
	assert_false(helper.focus([Vector2(10, 10)], 2), "the idle autoload has no world")
	assert_eq(SceneRouter.get_world(), null, "autoload untouched")
	assert_eq(SceneRouter.get_child_count(), 0, "no camera, world or overlay created")
	assert_eq(SceneRouter.get("_player"), null, "no player created")
	assert_eq(SceneRouter.get("_camera"), null, "no camera created")
	helper.free()


# --- Outside encounters ---

func test_camera_without_a_helper_applies_only_the_scenes_own_zoom() -> void:
	var router: SceneRouterScript = _router()
	assert_true(await _go(router, "neighborhood", "from_house"))
	var camera: FollowCamera = router.get_camera()
	assert_eq(camera.zoom, Vector2.ONE)
	assert_eq(camera.get_parent(), router.get_player())
	assert_eq(_limits(camera), FollowCamera.compute_limits(NEIGHBORHOOD_PX, VIEW))
	assert_true(await _go(router, "house", "from_outside"))
	assert_eq(camera.zoom, Vector2(HOUSE_ZOOM, HOUSE_ZOOM), "a swap applies only the scene's own zoom (the framed house's 2)")
	assert_eq(GameState.get_input_lock_reasons(), PackedStringArray(), "router popped its lock")
	await _cleanup({"router": router})

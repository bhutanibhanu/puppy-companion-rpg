## The 2x indoor framing trial (art-pass-1 T19, PD-1; final acceptance is the owner's in-game check). The router applies a
## scene's optional integer `zoom` and `frame` (a camera-rect margin and a backdrop), the zoom survives a CameraFocus
## release, a scene without keys stays at 1, bad values are rejected with a message and change nothing, doors, spawns,
## markers and collision are untouched, and the dialogue goes to the top of the screen only when the switch is on and the
## target is in the lower half of the view. Uses a FRESH router and UI each time, never the autoloads' state.
## Needs the import step (docs/lanes/art.md) for the backdrop image.
extends "res://tests/test_case.gd"

const SceneRouterScript := preload("res://scripts/core/scene_router.gd")
const FollowCamera := preload("res://scripts/core/follow_camera.gd")
const CameraFocus := preload("res://scripts/world/camera_focus.gd")
const UIScript := preload("res://scripts/core/ui.gd")
const Interactable := preload("res://scripts/core/interactable.gd")
const PlayerScene := preload("res://scenes/actors/player/player.tscn")
const PlayerController := preload("res://scripts/core/player_controller.gd")
const HouseScene := preload("res://scenes/world/house.tscn")
const ImportCheck := preload("res://tests/art/import_check.gd")

const REAL: String = "res://data/scenes.json"
const ZOOM1_HOUSE: String = "res://tests/fixtures/scenes/zoom1_house_scenes.json"
const ZOOM2_HOOD: String = "res://tests/fixtures/scenes/zoom2_neighborhood_scenes.json"
const INVALID: String = "res://tests/fixtures/scenes/invalid_framing_scenes.json"
const BACKDROP: String = "res://assets/frames/house_frame.png"

const FADE: float = 0.01
const STEP: float = 0.02
const WAIT_MS: int = 3000
const VIEW: Vector2 = Vector2(480, 270)
const HOUSE_PX: Rect2 = Rect2(0, 0, 224, 160)
const HOUSE_FRAMED: Rect2 = Rect2(-16, -32, 256, 208)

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


func _router(registry: String = REAL) -> SceneRouterScript:
	var router: SceneRouterScript = SceneRouterScript.new()
	router.fade_time = FADE
	_tree().root.add_child(router)
	router.load_registry(registry)
	_host = Node2D.new()
	_host.name = "FramingTestHost"
	_tree().root.add_child(_host)
	router.set_world_parent(_host)
	var player: PlayerController = PlayerScene.instantiate()
	player.get_mover().step_time = STEP
	router.set_player(player)
	_ui = UIScript.new()
	_ui.name = "FramingTestUI"
	_tree().root.add_child(_ui)
	return router


func _go(router: SceneRouterScript, scene_id: String, spawn_id: String) -> bool:
	var state: Dictionary = {"done": false, "ok": false}
	var run := func() -> void:
		state["ok"] = await router.go_to(scene_id, spawn_id)
		state["done"] = true
	run.call()
	assert_true(await _wait_until(func() -> bool: return state["done"]), "go_to(%s) finished in time" % scene_id)
	if router.get_world() != null:
		for node: Node in router.get_world().find_children("*", "", true, false):
			if node.get_script() == Interactable:
				node.set("ui", _ui)
	return state["ok"]


func _cleanup(router: Node) -> void:
	if is_instance_valid(_host):
		_host.queue_free()
	if is_instance_valid(_ui):
		_ui.queue_free()
	router.queue_free()
	await _frames(1)


func _limits(camera: FollowCamera) -> Rect2i:
	return Rect2i(Vector2i(camera.limit_left, camera.limit_top),
			Vector2i(camera.limit_right - camera.limit_left, camera.limit_bottom - camera.limit_top))


## Reports a missing import once, naming the file and the procedure.
func test_a_import_has_run() -> void:
	var missing: Array[String] = ImportCheck.missing_imports([BACKDROP])
	if not missing.is_empty():
		failures.append(ImportCheck.message(missing))


# --- The registry ---------------------------------------------------------------------------------

func test_the_real_registry_frames_the_house_and_leaves_the_neighborhood_alone() -> void:
	var router: SceneRouterScript = SceneRouterScript.new()
	assert_true(router.load_registry(REAL), "the real registry loads without errors: " + str(router.get_errors()))
	assert_eq(router.get_scene_zoom("house"), 2, "the trial is on for the house")
	assert_eq(router.get_scene_zoom("neighborhood"), 1, "no key means zoom 1")
	assert_eq(router.get_scene_zoom("no_such_scene"), 1)
	var frame: Dictionary = router.get_scene_frame("house")
	assert_eq(frame["margin"], [16, 32, 16, 16] as Array[int], "the recipe's 2-tile frame: 16 left and right, 32 top, 16 bottom")
	assert_eq(frame["backdrop"], BACKDROP)
	assert_eq(frame["room_origin"], Vector2i(144, 96), "the room's origin in the 512x352 backdrop")
	assert_eq(router.get_scene_frame("neighborhood"), {})
	router.free()


func test_bad_zoom_and_frame_values_are_rejected_with_a_message_and_change_nothing() -> void:
	var router: SceneRouterScript = SceneRouterScript.new()
	assert_false(router.load_registry(INVALID), "the registry reports its problems")
	var errors: PackedStringArray = router.get_errors()
	for scene_id in ["zoom_fraction", "zoom_zero", "zoom_four", "zoom_string"]:
		assert_eq(router.get_scene_zoom(scene_id), 1, scene_id + ": zoom stays 1")
		assert_true(_mentions(errors, [scene_id, "zoom"]), scene_id + ": a message names the scene and the key")
	for scene_id in ["frame_not_object", "frame_short_margin", "frame_negative_margin", "frame_huge_margin", "frame_fraction_margin", "frame_backdrop_not_string", "frame_backdrop_empty", "frame_backdrop_missing_file"]:
		assert_eq(router.get_scene_frame(scene_id), {}, scene_id + ": no frame")
		assert_eq(router.get_scene_zoom(scene_id), 1, scene_id + ": zoom unchanged")
		assert_true(_mentions(errors, [scene_id, "frame"]), scene_id + ": a message names the scene and the key")
	router.free()


func _mentions(errors: PackedStringArray, words: Array) -> bool:
	for e in errors:
		var all: bool = true
		for w: String in words:
			if not (w in e):
				all = false
		if all:
			return true
	return false


# --- Going there ----------------------------------------------------------------------------------

func test_entering_the_house_zooms_the_camera_to_2_and_frames_the_room() -> void:
	if not ImportCheck.is_imported(BACKDROP):
		return
	var router: SceneRouterScript = _router()
	assert_true(await _go(router, "house", "start"))
	var camera: FollowCamera = router.get_camera()
	assert_eq(camera.zoom, Vector2(2, 2), "zoom 2")
	assert_eq(camera.get_view_size(), VIEW / 2.0, "the view is 240x135 world px")
	assert_eq(camera.map_rect, HOUSE_FRAMED, "the camera rect is the room plus the 2-tile frame")
	assert_true(camera.map_rect.encloses(HOUSE_PX), "and includes the whole room")
	assert_eq(_limits(camera), FollowCamera.compute_limits(HOUSE_FRAMED, VIEW / 2.0), "limits recomputed for the zoomed view (refresh was called)")
	await _frames(2)
	var player: Node2D = router.get_player()
	var centre: Vector2 = camera.get_screen_center_position()
	assert_eq(centre, FollowCamera.compute_position(player.global_position, HOUSE_FRAMED, VIEW / 2.0), "the engine's view centre matches the math")
	# The view never leaves the framed rect, wherever the player stands.
	for cell in [Vector2i(1, 1), Vector2i(12, 1), Vector2i(1, 8), Vector2i(12, 8), Vector2i(6, 4)]:
		if router.get_player().get_mover().place(cell):
			await _frames(2)
			var view := Rect2(camera.get_screen_center_position() - VIEW / 4.0, VIEW / 2.0)
			assert_true(HOUSE_FRAMED.grow(0.5).encloses(view), "at %s the view %s stays inside the framed rect" % [cell, view])
	await _cleanup(router)


func test_the_backdrop_hangs_behind_the_world_with_the_room_origin_on_the_world_origin() -> void:
	if not ImportCheck.is_imported(BACKDROP):
		return
	var router: SceneRouterScript = _router()
	assert_true(await _go(router, "house", "start"))
	var sprite: Sprite2D = router.get_world().get_node_or_null(SceneRouterScript.BACKDROP_NAME) as Sprite2D
	assert_true(sprite != null, "a FrameBackdrop sprite is under the house world")
	assert_eq(sprite.texture.get_size(), Vector2(512, 352), "the backdrop is the recipe's 512x352")
	assert_eq(sprite.position, Vector2(-144, -96), "its room origin lands on the world's origin")
	assert_eq(sprite.z_index, -100, "behind everything")
	assert_false(sprite.centered)
	# The camera rect (and so the 2x view) sits inside the image.
	var image_rect := Rect2(sprite.position, sprite.texture.get_size())
	assert_true(image_rect.encloses(HOUSE_FRAMED), "the backdrop covers the camera rect")
	# Even the 1x view (480x270, centred on the room) is inside the image, so the backdrop is kept at either zoom.
	var one_x := Rect2(HOUSE_PX.get_center() - VIEW / 2.0, VIEW)
	assert_true(image_rect.encloses(one_x), "and covers the unzoomed 480x270 view too")
	# Going out and back does not stack a second backdrop on a fresh world, and the neighborhood has none.
	assert_true(await _go(router, "neighborhood", "from_house"))
	assert_true(router.get_world().get_node_or_null(SceneRouterScript.BACKDROP_NAME) == null, "no backdrop outdoors")
	assert_true(await _go(router, "house", "from_outside"))
	var count: int = 0
	for child in router.get_world().get_children():
		if child.name == SceneRouterScript.BACKDROP_NAME:
			count += 1
	assert_eq(count, 1, "exactly one backdrop in the new house world")
	await _cleanup(router)


func test_a_scene_without_the_keys_stays_at_zoom_1_and_a_door_restores_it() -> void:
	if not ImportCheck.is_imported(BACKDROP):
		return
	var router: SceneRouterScript = _router()
	assert_true(await _go(router, "neighborhood", "from_house"))
	var camera: FollowCamera = router.get_camera()
	assert_eq(camera.zoom, Vector2.ONE)
	assert_eq(camera.get_view_size(), VIEW)
	assert_true(await _go(router, "house", "from_outside"))
	assert_eq(camera.zoom, Vector2(2, 2), "the door into the house zooms")
	assert_true(await _go(router, "neighborhood", "from_house"))
	assert_eq(camera.zoom, Vector2.ONE, "the door out of the house restores 1")
	assert_eq(_limits(camera), FollowCamera.compute_limits(camera.map_rect, VIEW))
	await _cleanup(router)


func test_house_zoom_1_restores_1x_framing_with_the_backdrop_kept() -> void:
	if not ImportCheck.is_imported(BACKDROP):
		return
	var router: SceneRouterScript = _router(ZOOM1_HOUSE)
	assert_eq(router.get_scene_zoom("house"), 1)
	assert_true(await _go(router, "house", "start"))
	var camera: FollowCamera = router.get_camera()
	assert_eq(camera.zoom, Vector2.ONE, "1x")
	assert_eq(camera.get_view_size(), VIEW)
	assert_eq(camera.map_rect, HOUSE_FRAMED, "the frame margin is still applied")
	assert_true(router.get_world().get_node_or_null(SceneRouterScript.BACKDROP_NAME) != null, "and the backdrop is kept")
	await _cleanup(router)


# --- CameraFocus ----------------------------------------------------------------------------------

func test_focus_then_release_returns_to_the_scenes_own_zoom_not_to_1() -> void:
	if not ImportCheck.is_imported(BACKDROP):
		return
	var router: SceneRouterScript = _router(ZOOM2_HOOD)
	assert_true(await _go(router, "neighborhood", "from_house"))
	var camera: FollowCamera = router.get_camera()
	assert_eq(camera.zoom, Vector2(2, 2), "the fixture's neighborhood is at a per-scene zoom of 2")
	var helper: CameraFocus = CameraFocus.new()
	helper.router = router
	_tree().root.add_child(helper)
	assert_true(helper.focus([Vector2(300, 200)], 3), "focus at zoom 3")
	assert_eq(camera.zoom, Vector2(3, 3))
	helper.release()
	assert_eq(camera.zoom, Vector2(2, 2), "release returns the scene's zoom 2, not 1")
	assert_eq(_limits(camera), FollowCamera.compute_limits(camera.map_rect, VIEW / 2.0), "limits recomputed for it")
	helper.free()
	await _cleanup(router)


func test_a_focus_released_by_the_swap_into_the_house_leaves_the_houses_zoom() -> void:
	if not ImportCheck.is_imported(BACKDROP):
		return
	var router: SceneRouterScript = _router()
	assert_true(await _go(router, "neighborhood", "from_house"))
	var camera: FollowCamera = router.get_camera()
	var helper: CameraFocus = CameraFocus.new()
	helper.router = router
	_tree().root.add_child(helper)
	assert_true(helper.focus([Vector2(300, 200)], 2))
	assert_true(await _go(router, "house", "from_outside"))
	assert_false(helper.is_focused(), "the swap released it")
	assert_eq(camera.zoom, Vector2(2, 2), "and the house is at its own zoom, not the outdoor zoom the focus saved")
	assert_eq(camera.map_rect, HOUSE_FRAMED)
	helper.free()
	await _cleanup(router)


# --- Nothing else moves ----------------------------------------------------------------------------

func test_doors_spawns_markers_and_collision_are_untouched_by_the_framing() -> void:
	if not ImportCheck.is_imported(BACKDROP):
		return
	var router: SceneRouterScript = _router()
	var plain: Node = HouseScene.instantiate()
	assert_true(await _go(router, "house", "start"))
	var world: Node = router.get_world()
	assert_eq(world.call("get_markers"), plain.call("get_markers"), "the same markers on the same cells")
	var grid: Object = world.call("get_grid")
	var plain_grid: Object = plain.call("get_grid")
	for y in 10:
		for x in 14:
			var cell := Vector2i(x, y)
			assert_eq(grid.call("is_solid", cell), plain_grid.call("is_solid", cell), "collision at %s" % cell)
	assert_eq(router.get_spawn_ids("house"), PackedStringArray(["start", "from_outside"]), "spawns")
	assert_eq(router.get_doors("house").size(), 1, "one door")
	assert_eq(router.get_doors("house")[0]["to_scene"], "neighborhood")
	assert_eq(world.get_node("Actors").get_parent(), world, "the Actors node is where it was")
	plain.free()
	await _cleanup(router)


# --- Dialogue placement (the same switch) ----------------------------------------------------------

func test_the_dialogue_anchor_rule_is_top_only_when_on_and_the_target_is_in_the_lower_half() -> void:
	assert_false(UIScript.dialogue_anchors_top(false, 250.0, 270.0), "switch off: always the bottom")
	assert_false(UIScript.dialogue_anchors_top(true, 40.0, 270.0), "upper half: the bottom panel does not cover it")
	assert_false(UIScript.dialogue_anchors_top(true, 135.0, 270.0), "exactly the middle is not the lower half")
	assert_true(UIScript.dialogue_anchors_top(true, 136.0, 270.0), "just below the middle: the top")
	assert_true(UIScript.dialogue_anchors_top(true, 250.0, 270.0), "near the bottom edge: the top")
	assert_false(UIScript.dialogue_anchors_top(true, 250.0, 0.0), "no view height: the bottom")
	assert_true(UIScript.dialogue_anchors_top(true, 160.0, 300.0) == (160.0 > 150.0), "other view heights (16:10) use the same half rule")


func test_the_dialogue_box_goes_to_the_top_and_back_exactly() -> void:
	var ui: UIScript = UIScript.new()
	_tree().root.add_child(ui)
	ui.call("_ensure_built")
	var box: Control = ui.get_dialogue_box()
	var line: Control = box.get_node("LinePanel")
	var choice: Control = box.get_node("ChoicePanel")
	var before: Array = [line.anchor_top, line.anchor_bottom, line.offset_top, line.offset_bottom, line.offset_left, line.offset_right,
			choice.anchor_top, choice.anchor_bottom, choice.offset_top, choice.offset_bottom, choice.offset_left, choice.offset_right]
	assert_false(box.call("is_top_anchored"))
	box.call("set_top_anchored", true)
	assert_true(box.call("is_top_anchored"))
	assert_eq([line.anchor_top, line.anchor_bottom, line.offset_top, line.offset_bottom], [0.0, 0.0, 6.0, 78.0], "the 72 px panel sits 6 px from the top")
	assert_eq(line.offset_bottom - line.offset_top, 72.0, "same height as at the bottom")
	assert_eq([line.offset_left, line.offset_right], [8.0, -8.0], "same side margins")
	assert_true(choice.offset_top >= line.offset_bottom, "the choice panel sits below the line panel")
	assert_eq(choice.anchor_top, 0.0)
	box.call("set_top_anchored", false)
	assert_false(box.call("is_top_anchored"))
	var after: Array = [line.anchor_top, line.anchor_bottom, line.offset_top, line.offset_bottom, line.offset_left, line.offset_right,
			choice.anchor_top, choice.anchor_bottom, choice.offset_top, choice.offset_bottom, choice.offset_left, choice.offset_right]
	assert_eq(after, before, "back to the bottom: every anchor and offset as the scene had it")
	ui.free()


func test_play_dialogue_anchors_top_for_a_target_in_the_lower_half_only_while_the_switch_is_on() -> void:
	for case in [[false, 220.0, false], [true, 220.0, true], [true, 40.0, false]]:
		var ui: UIScript = UIScript.new()
		_tree().root.add_child(ui)
		ui.top_anchor_enabled = case[0]
		var target := Node2D.new()
		target.position = Vector2(100, case[1])
		_tree().root.add_child(target)
		ui.play_dialogue("", "Narrator", PackedStringArray(["A line."]), "t19", target)
		await _frames(2)
		var box: Control = ui.get_dialogue_box()
		assert_true(ui.is_dialogue_open(), "the dialogue is open")
		var top: bool = box != null and box.call("is_top_anchored")
		assert_eq(top, case[2], "switch %s, target y %s -> top %s" % [case[0], case[1], case[2]])
		ui.advance()
		await _frames(3)
		assert_false(ui.is_dialogue_open())
		if box != null:
			assert_false(box.call("is_top_anchored"), "the box is back at the bottom when the dialogue ends")
		target.free()
		ui.free()
		assert_false(GameState.is_input_locked(), "no lock left")


func test_the_switch_follows_the_current_scenes_zoom_through_scene_changed() -> void:
	var ui: UIScript = UIScript.new()
	_tree().root.add_child(ui)
	assert_false(ui.top_anchor_enabled, "off by default")
	Events.scene_changed.emit("house")
	assert_true(ui.top_anchor_enabled, "on in the house (zoom 2)")
	Events.scene_changed.emit("neighborhood")
	assert_false(ui.top_anchor_enabled, "off outdoors (zoom 1)")
	ui.free()


func test_a_frame_whose_backdrop_is_rejected_is_ignored_whole_the_margin_is_not_applied() -> void:
	# The registry rejects an empty or missing backdrop, so the house in this registry has neither margin nor backdrop.
	var router: SceneRouterScript = SceneRouterScript.new()
	assert_false(router.load_registry(INVALID), "the registry reports its problems")
	for scene_id in ["frame_backdrop_empty", "frame_backdrop_missing_file"]:
		assert_eq(router.get_scene_frame(scene_id), {}, scene_id + ": no frame at all (no margin without a backdrop)")
	router.free()


func test_a_scene_change_while_a_dialogue_is_open_at_the_top_puts_it_back_at_the_bottom() -> void:
	var ui: UIScript = UIScript.new()
	_tree().root.add_child(ui)
	ui.top_anchor_enabled = true
	var target := Node2D.new()
	target.position = Vector2(100, 220)
	_tree().root.add_child(target)
	ui.play_dialogue("", "Narrator", PackedStringArray(["A line."]), "t19qa", target)
	await _frames(2)
	var box: Control = ui.get_dialogue_box()
	assert_true(ui.is_dialogue_open())
	assert_true(box.call("is_top_anchored"), "open at the top while the switch is on")
	Events.scene_changed.emit("neighborhood")  # outdoors: zoom 1, the switch goes off
	assert_false(ui.top_anchor_enabled)
	assert_false(box.call("is_top_anchored"), "the open dialogue is back at the bottom at once")
	ui.advance()
	await _frames(3)
	assert_false(ui.is_dialogue_open())
	assert_false(box.call("is_top_anchored"))
	target.free()
	ui.free()
	assert_false(GameState.is_input_locked(), "no lock left")


func test_the_ui_reconnects_to_scene_changed_after_leaving_and_re_entering_the_tree() -> void:
	var ui: UIScript = UIScript.new()
	_tree().root.add_child(ui)
	_tree().root.remove_child(ui)
	_tree().root.add_child(ui)
	Events.scene_changed.emit("house")
	assert_true(ui.top_anchor_enabled, "still follows the scene after a tree round trip")
	Events.scene_changed.emit("neighborhood")
	ui.free()


## Runs one play_dialogue per entry of `target_ys` (a screen y each, the switch on), all overlapping in one dialogue, then
## dismisses the lines one by one and returns [was the box at the top while all were open, then the state after each
## dismissal]. 40 is the upper half of the 270 px view (the bottom), 220 the lower half (the top).
func _overlap(target_ys: Array) -> Array:
	var ui: UIScript = UIScript.new()
	_tree().root.add_child(ui)
	ui.top_anchor_enabled = true
	var targets: Array = []
	for i in target_ys.size():
		var t := Node2D.new()
		t.position = Vector2(100, float(target_ys[i]))
		_tree().root.add_child(t)
		targets.append(t)
		ui.play_dialogue("", "Narrator", PackedStringArray(["Line %d." % i]), "t19qa_overlap_%d" % i, t)
	await _frames(2)
	var box: Control = ui.get_dialogue_box()
	var states: Array = [box.call("is_top_anchored")]
	for i in target_ys.size():
		ui.advance()
		await _frames(3)
		states.append(box.call("is_top_anchored"))
	assert_false(ui.is_dialogue_open(), "every line dismissed")
	for t: Node in targets:
		t.free()
	ui.free()
	assert_false(GameState.is_input_locked(), "no lock left")
	return states


func test_overlapping_dialogues_never_leave_the_box_stuck_at_the_top_or_pull_it_down_early() -> void:
	# A lower-half target asks for the top, an upper-half one does not.
	assert_eq(await _overlap([40, 220]), [true, true, false], "bottom call then top call: top until the top call ends, then the bottom")
	assert_eq(await _overlap([220, 40]), [true, false, false], "top call then bottom call: the top call ends first and frees the box")
	assert_eq(await _overlap([220, 220]), [true, true, false], "two top calls: the first ending does not pull the box down under the second")
	assert_eq(await _overlap([40, 40]), [false, false, false], "two bottom calls never move it")
	assert_eq(await _overlap([220, 40, 220]), [true, true, true, false], "top, bottom, top")


func test_leaving_the_tree_while_a_dialogue_is_open_at_the_top_puts_the_box_back() -> void:
	var ui: UIScript = UIScript.new()
	_tree().root.add_child(ui)
	ui.top_anchor_enabled = true
	var target := Node2D.new()
	target.position = Vector2(100, 220)
	_tree().root.add_child(target)
	ui.play_dialogue("", "Narrator", PackedStringArray(["A line."]), "t19qa_exit", target)
	await _frames(2)
	var box: Control = ui.get_dialogue_box()
	assert_true(box.call("is_top_anchored"))
	_tree().root.remove_child(ui)
	assert_false(box.call("is_top_anchored"), "back at the bottom when the UI leaves the tree")
	assert_false(GameState.is_input_locked(), "and no lock held")
	_tree().root.add_child(ui)
	target.free()
	ui.free()


func test_a_hold_from_before_a_scene_change_cannot_pull_down_a_newer_top_dialogue() -> void:
	var ui: UIScript = UIScript.new()
	_tree().root.add_child(ui)
	ui.top_anchor_enabled = true
	var a := Node2D.new()
	a.position = Vector2(100, 220)
	var b := Node2D.new()
	b.position = Vector2(100, 230)
	_tree().root.add_child(a)
	_tree().root.add_child(b)
	ui.play_dialogue("", "Narrator", PackedStringArray(["First."]), "t19qa_stale_a", a)
	await _frames(2)
	var box: Control = ui.get_dialogue_box()
	assert_true(box.call("is_top_anchored"))
	Events.scene_changed.emit("neighborhood")  # the switch goes off: the box goes down and the first hold is stale
	assert_false(box.call("is_top_anchored"))
	Events.scene_changed.emit("house")  # the switch is on again
	assert_true(ui.top_anchor_enabled)
	ui.play_dialogue("", "Narrator", PackedStringArray(["Second."]), "t19qa_stale_b", b)
	await _frames(2)
	assert_true(box.call("is_top_anchored"), "the new dialogue holds the top")
	ui.advance()  # the first call ends: its hold is stale
	await _frames(3)
	assert_true(box.call("is_top_anchored"), "the stale release did not pull the box down under the second dialogue")
	ui.advance()
	await _frames(3)
	assert_false(box.call("is_top_anchored"), "the second call's own release does")
	Events.scene_changed.emit("neighborhood")
	a.free()
	b.free()
	ui.free()
	assert_false(GameState.is_input_locked(), "no lock left")

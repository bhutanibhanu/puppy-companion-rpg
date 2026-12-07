## encounter-emma-cooper T19: the EncounterController's camera (design §5.9). The four actors are
## framed at zoom 1 only when they don't fit the view; the CameraFocus helper is a child of the
## controller (outside the world); the camera is released on every teardown reason. REAL controllers
## through the shared fixture (tests/encounter/encounter_fixture.gd), a fresh router and UI; the
## SceneRouter and UI autoloads stay idle. `view_size_override` on the controller makes the actors
## "not fit" without moving anyone. Every await has a frame or time budget. GameState is restored
## by EncounterFixture.dispose.
extends "res://tests/test_case.gd"

const EncounterController := preload("res://scripts/encounter/encounter_controller.gd")
const EncounterFixture := preload("res://tests/encounter/encounter_fixture.gd")
const CameraFraming := preload("res://scripts/world/camera_framing.gd")
const CameraFocus := preload("res://scripts/world/camera_focus.gd")

const WATCH: String = "Let's just watch from a distance"
const GREET: String = "A gradual greeting sounds good"
const ENCOUNTER: String = "encounter"
const SMALL_VIEW: Vector2 = Vector2(96, 64)
const BIG_VIEW: Vector2 = Vector2(4000, 4000)
const BUDGET_S: float = 12.0
const CHECK_BUDGET_S: float = 2.0
const REASONS: Array[String] = ["completed", "cancelled", "scene_changed", "world_detached",
		"world_freed", "controller_freed"]

var _watch_c: EncounterController = null
var _ever_focused: bool = false
var _sampled_frames: int = 0


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _controller(f: Dictionary) -> EncounterController:
	var c: EncounterController = EncounterController.new()
	c.name = "TestEncounterController"
	_tree().root.add_child(c)
	assert_true(c.setup({"world": f["world"], "emma": f["emma"], "cooper": f["cooper"],
			"puppy": f["puppy"], "player": f["player"], "router": f["router"], "ui": f["ui"]}),
			"the controller set up")
	return c


func _end(f: Dictionary, c: Node) -> void:
	_sample_stop()
	if is_instance_valid(c):
		c.free()
	await EncounterFixture.dispose(f)


func _phase(c: EncounterController, name: String) -> Callable:
	return func() -> bool: return c.get_phase_name() == name


## E on Emma, the conversation, `choice`, then the staging, until the session reaches `phase`.
func _start(f: Dictionary, c: EncounterController, choice: String, phase: String) -> void:
	EncounterFixture.press_e(f)
	var left: Array[String] = await EncounterFixture.drive_ui(self, f["ui"], [choice] as Array[String],
			_phase(c, phase), BUDGET_S)
	assert_eq(left, [] as Array[String], "every pick used")
	assert_eq(c.get_phase_name(), phase, "the staging reached " + phase)


func _focus(c: EncounterController) -> CameraFocus:
	return c._camera_focus as CameraFocus


func _four_points(f: Dictionary) -> Array[Vector2]:
	var points: Array[Vector2] = []
	for key: String in ["player", "puppy", "emma", "cooper"]:
		points.append((f[key] as Node2D).global_position)
	return points


## True when the camera is back on the player at zoom 1 with no anchor left under the player.
func _camera_on_player(f: Dictionary) -> bool:
	var camera: Node = f["router"].get_camera()
	# The scene's own zoom (1 outdoors; the house carries the PD-1 trial's 2, art-pass-1 T19), never a focus zoom.
	var z: float = float(f["router"].get_scene_zoom(f["router"].get_current_scene_id()))
	return camera.get_target() == f["player"] and camera.zoom == Vector2(z, z) \
			and f["player"].get_node_or_null(CameraFocus.ANCHOR_NAME) == null


func _sample_start(c: EncounterController) -> void:
	_watch_c = c
	_ever_focused = false
	_sampled_frames = 0
	if not _tree().process_frame.is_connected(_on_frame):
		_tree().process_frame.connect(_on_frame)


func _sample_stop() -> void:
	if _tree().process_frame.is_connected(_on_frame):
		_tree().process_frame.disconnect(_on_frame)
	_watch_c = null


func _on_frame() -> void:
	if _watch_c == null or not is_instance_valid(_watch_c) or not is_instance_valid(_watch_c._camera_focus):
		return
	_sampled_frames += 1
	if (_watch_c._camera_focus as CameraFocus).is_focused():
		_ever_focused = true


## A fixture and a controller in OBSERVING with the view too small for the four actors, waiting
## until the helper has focused. Returns {f, c}.
func _focused_session() -> Dictionary:
	var f: Dictionary = await EncounterFixture.build(self)
	assert_true(f["ok"], "fixture built")
	var c: EncounterController = _controller(f)
	c.view_size_override = SMALL_VIEW
	await _start(f, c, WATCH, "OBSERVING")
	assert_true(await EncounterFixture.wait_until(self, func() -> bool: return _focus(c).is_focused(),
			CHECK_BUDGET_S), "the helper framed the actors")
	return {"f": f, "c": c}


# --- 1. The normal geometry fits: the camera is never touched ----------------------------------------

func test_normal_greeting_never_focuses() -> void:
	var f: Dictionary = await EncounterFixture.build(self, {"dogs_tick": true})
	assert_true(f["ok"], "fixture built")
	var c: EncounterController = _controller(f)
	_sample_start(c)
	await _start(f, c, GREET, "GREETING")
	await EncounterFixture.wait_frames(self, 40)  # well over one 0.25 s check in GREETING
	await EncounterFixture.wait_until(self, func() -> bool: return false, 0.6)
	var camera: Node = f["router"].get_camera()
	assert_true(_sampled_frames > 10, "the greeting was sampled")
	assert_false(_ever_focused, "the helper was never focused from E to the greeting")
	assert_false(_focus(c).is_focused())
	assert_eq(camera.get_target(), f["player"], "the camera still follows the player")
	assert_eq(camera.zoom, Vector2(1, 1), "zoom stays 1")
	assert_true(CameraFraming.fits(_four_points(f), camera.get_view_size(), 1, c._camera_margin()),
			"the four actors do fit at zoom 1 in the real view")
	assert_eq(c._camera_margin(), 32, "the margin is the tuning's camera.fit_margin_px")
	await _end(f, c)


# --- 2. Not fitting: focus at zoom 1, then release when they fit again ---------------------------------

func test_a_small_view_focuses_at_zoom_1_and_a_large_view_releases() -> void:
	var s: Dictionary = await _focused_session()
	var f: Dictionary = s["f"]
	var c: EncounterController = s["c"]
	var helper: CameraFocus = _focus(c)
	var camera: Node = f["router"].get_camera()
	assert_true(helper.is_focused())
	assert_eq(helper.get_zoom(), 1, "the focus zoom is 1")
	assert_eq(camera.zoom, Vector2(1, 1), "the camera zoom is still 1")
	await EncounterFixture.wait_frames(self, 3)
	var center: Vector2 = CameraFraming.center_of(_four_points(f))
	assert_eq(helper.get_center(), center, "framed on the bounding center of the four actors")
	assert_eq(camera.get_target(), helper.get_anchor(), "the camera follows the anchor")
	assert_eq(helper.get_anchor().global_position, center)
	# Bigger view: the four fit again, so the camera goes back to the player.
	c.view_size_override = BIG_VIEW
	assert_true(await EncounterFixture.wait_until(self, func() -> bool: return not helper.is_focused(),
			CHECK_BUDGET_S), "released when the actors fit again")
	assert_true(_camera_on_player(f), "back on the player at zoom 1")
	# Small again: it frames again (the helper is reusable).
	c.view_size_override = SMALL_VIEW
	assert_true(await EncounterFixture.wait_until(self, func() -> bool: return helper.is_focused(),
			CHECK_BUDGET_S), "framed again")
	assert_eq(camera.zoom, Vector2(1, 1))
	# The real view (override cleared) fits: released.
	c.view_size_override = Vector2.ZERO
	assert_true(await EncounterFixture.wait_until(self, func() -> bool: return not helper.is_focused(),
			CHECK_BUDGET_S), "released with the real view")
	assert_true(_camera_on_player(f))
	await _end(f, c)


func test_the_check_is_throttled() -> void:
	var s: Dictionary = await _focused_session()
	var f: Dictionary = s["f"]
	var c: EncounterController = s["c"]
	var helper: CameraFocus = _focus(c)
	c.view_size_override = BIG_VIEW
	c._camera_timer = 0.25  # a check just ran (no frame passes inside this synchronous block)
	c._camera_tick(0.01)
	assert_true(helper.is_focused(), "no check before 0.25 s have passed")
	c._camera_tick(0.2)
	assert_true(helper.is_focused(), "still none at 0.21 s")
	c._camera_tick(0.1)
	assert_false(helper.is_focused(), "the check runs once the 0.25 s are up")
	assert_true(_camera_on_player(f))
	await _end(f, c)


func test_resolution_releases_a_held_focus() -> void:
	var s: Dictionary = await _focused_session()
	var f: Dictionary = s["f"]
	var c: EncounterController = s["c"]
	var helper: CameraFocus = _focus(c)
	assert_true(helper.is_focused())
	c._session.handle({"type": "cancel"})  # the session leaves the three active states
	c._update_camera()
	assert_false(helper.is_focused(), "an inactive state releases the focus")
	assert_true(_camera_on_player(f))
	await _end(f, c)


# --- 3. Every teardown reason leaves the camera on the player ------------------------------------------

func test_every_teardown_reason_releases_the_camera() -> void:
	for reason: String in REASONS:
		var s: Dictionary = await _focused_session()
		var f: Dictionary = s["f"]
		var c: EncounterController = s["c"]
		var helper: CameraFocus = _focus(c)
		assert_true(helper.is_focused(), reason + ": focused before")
		var emma: Node = f["emma"]
		var parent: Node = emma.get_parent()
		match reason:
			"completed", "cancelled":
				c.teardown(reason)
			"scene_changed":
				assert_true(await EncounterFixture.go_to(self, f["router"], "house", "from_outside"), "walked back inside")
			"world_detached":
				parent.remove_child(emma)
			"world_freed":
				emma.queue_free()
				await EncounterFixture.wait_frames(self, 2)
			"controller_freed":
				c.free()
		if reason != "controller_freed":
			assert_true(c.is_torn_down(), reason + ": torn down")
			assert_eq(c.get_teardown_reason(), reason)
			assert_false(helper.is_focused(), reason + ": the helper is released")
		else:
			assert_false(is_instance_valid(helper), reason + ": the helper is freed with the controller")
		assert_true(_camera_on_player(f), reason + ": the camera is on the player at zoom 1")
		assert_false(GameState.get_input_lock_reasons().has(ENCOUNTER), reason + ": no encounter lock")
		if reason == "world_detached":
			parent.add_child(emma)
		if reason == "controller_freed":
			await EncounterFixture.dispose(f)
		else:
			await _end(f, c)


func test_teardown_without_a_focus_changes_nothing() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var c: EncounterController = _controller(f)
	c.teardown("cancelled")
	assert_false(_focus(c).is_focused())
	assert_true(_camera_on_player(f))
	c.teardown("cancelled")  # idempotent
	c._release_camera()  # idempotent too
	assert_true(_camera_on_player(f))
	await _end(f, c)


# --- 4. Where the helper lives ----------------------------------------------------------------------

func test_the_helper_is_a_child_of_the_controller_and_freed_with_it() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var c: EncounterController = _controller(f)
	var helper: CameraFocus = _focus(c)
	assert_true(helper != null, "the controller made a helper")
	assert_eq(helper.get_parent(), c, "a child of the controller")
	assert_false(f["world"].is_ancestor_of(helper), "not under the world")
	assert_eq(helper.router, f["router"], "it uses the controller's router")
	c.free()
	assert_false(is_instance_valid(helper), "freed with the controller")
	await EncounterFixture.dispose(f)


func test_the_controller_and_its_helper_are_outside_the_world() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var c: EncounterController = _controller(f)
	var parent: Node = c.get_parent()
	assert_false(f["world"].is_ancestor_of(c), "the controller is outside the world")
	assert_true(parent.is_ancestor_of(_focus(c)))
	await _end(f, c)


# --- 5. AVAILABLE and CONVERSATION make no camera call ------------------------------------------------

func test_no_camera_call_in_available_or_conversation() -> void:
	var f: Dictionary = await EncounterFixture.build(self)
	var c: EncounterController = _controller(f)
	c.view_size_override = SMALL_VIEW  # would not fit: any call would show
	assert_eq(c.get_phase_name(), "AVAILABLE")
	c._update_camera()
	c._watch_tick(1.0)
	await EncounterFixture.wait_frames(self, 3)
	assert_false(_focus(c).is_focused(), "AVAILABLE: no focus")
	assert_true(_camera_on_player(f), "AVAILABLE: camera on the player")
	EncounterFixture.press_e(f)
	assert_true(await EncounterFixture.wait_until(self, func() -> bool: return f["ui"].is_dialogue_open(),
			CHECK_BUDGET_S), "the conversation opened")
	assert_eq(c.get_phase_name(), "CONVERSATION")
	c._update_camera()
	c._watch_tick(1.0)
	await EncounterFixture.wait_until(self, func() -> bool: return false, 0.6)
	assert_eq(c.get_phase_name(), "CONVERSATION")
	assert_false(_focus(c).is_focused(), "CONVERSATION: no focus")
	assert_true(_camera_on_player(f), "CONVERSATION: camera on the player")
	await _end(f, c)

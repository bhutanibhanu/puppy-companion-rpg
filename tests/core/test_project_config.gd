## Guards the T1 project.godot contract: input map, autoloads, display/render settings.
## Lanes never edit project.godot (DECISIONS D-004), so any change here fails the suite.
extends "res://tests/test_case.gd"

## action -> physical keycodes (order-insensitive).
const INPUT_ACTIONS: Dictionary = {
	"move_up": [KEY_W, KEY_UP],
	"move_down": [KEY_S, KEY_DOWN],
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"interact": [KEY_E],
	"observe": [KEY_Q],
	"actions": [KEY_SPACE],
	"cancel": [KEY_ESCAPE],
	"confirm": [KEY_ENTER, KEY_KP_ENTER],
	"choice_1": [KEY_1],
	"choice_2": [KEY_2],
	"choice_3": [KEY_3],
	"choice_4": [KEY_4],
	"debug_overlay": [KEY_F3],
}

## The only autoloads, in registration order (D-004, spec v2 amendment A1).
const AUTOLOAD_NAMES: Array[String] = ["Events", "GameState", "SceneRouter", "UI"]
const AUTOLOAD_PATHS: Dictionary = {
	"Events": "res://scripts/core/events.gd",
	"GameState": "res://scripts/core/game_state.gd",
	"SceneRouter": "res://scripts/core/scene_router.gd",
	"UI": "res://scripts/core/ui.gd",
}


func test_input_actions_have_expected_keys() -> void:
	for action: String in INPUT_ACTIONS:
		assert_true(InputMap.has_action(action), "input action '%s' defined" % action)
		if not InputMap.has_action(action):
			continue
		var keys: Array = []
		for event: InputEvent in InputMap.action_get_events(action):
			assert_true(event is InputEventKey, "'%s' event is a key: %s" % [action, event])
			if event is InputEventKey:
				keys.append((event as InputEventKey).physical_keycode)
		keys.sort()
		var expected: Array = INPUT_ACTIONS[action].duplicate()
		expected.sort()
		assert_eq(keys, expected, "physical keys of '%s'" % action)


func test_autoloads_are_exactly_the_four_in_order() -> void:
	var names: Array[String] = []
	for prop: Dictionary in ProjectSettings.get_property_list():
		var key: String = prop["name"]
		if key.begins_with("autoload/"):
			names.append(key.trim_prefix("autoload/"))
	assert_eq(names, AUTOLOAD_NAMES, "autoload names and order (no extras allowed)")
	var orders: Array[int] = []
	for autoload_name in AUTOLOAD_NAMES:
		orders.append(ProjectSettings.get_order("autoload/" + autoload_name))
	var sorted_orders: Array[int] = orders.duplicate()
	sorted_orders.sort()
	assert_eq(orders, sorted_orders, "autoload registration order")


func test_autoload_paths_are_singletons() -> void:
	for autoload_name: String in AUTOLOAD_PATHS:
		var key: String = "autoload/" + autoload_name
		# A leading "*" means "enable as global singleton".
		assert_eq(ProjectSettings.get_setting(key, ""), "*" + AUTOLOAD_PATHS[autoload_name], key)


func test_autoloads_are_instantiated_in_order() -> void:
	var root: Window = (Engine.get_main_loop() as SceneTree).root
	var children: Array[Node] = root.get_children()
	var first_names: Array[String] = []
	for i in mini(AUTOLOAD_NAMES.size(), children.size()):
		first_names.append(String(children[i].name))
	assert_eq(first_names, AUTOLOAD_NAMES, "first root children are the autoloads, in order")
	for autoload_name: String in AUTOLOAD_PATHS:
		var node: Node = root.get_node_or_null(autoload_name)
		assert_true(node != null, "autoload node /root/%s exists" % autoload_name)
		if node != null:
			assert_true(node.is_node_ready(), "%s is ready" % autoload_name)
			assert_eq(node.get_script().resource_path, AUTOLOAD_PATHS[autoload_name], "%s script" % autoload_name)


func test_viewport_and_stretch() -> void:
	assert_eq(ProjectSettings.get_setting("display/window/size/viewport_width"), 480)
	assert_eq(ProjectSettings.get_setting("display/window/size/viewport_height"), 270)
	assert_eq(ProjectSettings.get_setting("display/window/size/window_width_override"), 1440)
	assert_eq(ProjectSettings.get_setting("display/window/size/window_height_override"), 810)
	assert_eq(ProjectSettings.get_setting("display/window/stretch/mode"), "viewport")
	assert_eq(ProjectSettings.get_setting("display/window/stretch/scale_mode"), "integer")
	assert_eq(ProjectSettings.get_setting("display/window/stretch/aspect"), "expand", "fill with world, not bars (D-037)")


func test_pixel_rendering() -> void:
	# 0 = Nearest.
	assert_eq(ProjectSettings.get_setting("rendering/textures/canvas_textures/default_texture_filter"), 0)
	assert_eq(ProjectSettings.get_setting("rendering/2d/snap/snap_2d_transforms_to_pixel"), true)
	assert_eq(ProjectSettings.get_setting("rendering/2d/snap/snap_2d_vertices_to_pixel"), true)


func test_main_scene_and_renderer() -> void:
	# D-008: T12 fills this scene in without editing project.godot. D-007: web needs GL Compatibility.
	assert_eq(ProjectSettings.get_setting("application/run/main_scene"), "res://scenes/main/main.tscn")
	assert_true(ResourceLoader.exists("res://scenes/main/main.tscn"), "main scene file exists")
	assert_eq(ProjectSettings.get_setting("rendering/renderer/rendering_method"), "gl_compatibility")

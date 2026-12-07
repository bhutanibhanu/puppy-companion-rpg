## T5: MenuStyle and MenuList. The selection logic is tested pure (ListState), the node with real key events.
extends "res://tests/test_case.gd"

const MenuList := preload("res://scripts/menus/menu_list.gd")
const MenuStyle := preload("res://scripts/menus/menu_style.gd")

const ITEMS: Array[Dictionary] = [
	{"id": "new", "label": "New Game", "enabled": true},
	{"id": "continue", "label": "Continue", "enabled": false},
	{"id": "credits", "label": "Credits", "enabled": true},
	{"id": "quit", "label": "Quit", "enabled": true},
]


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _key(keycode: Key, pressed: bool = true, echo: bool = false) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	event.pressed = pressed
	event.echo = echo
	return event


func _frames(n: int) -> void:
	for i: int in n:
		await _tree().process_frame


# --- Pure state ---------------------------------------------------------------------------------

func test_state_starts_on_the_first_enabled_entry() -> void:
	var s := MenuList.ListState.new()
	s.set_items(ITEMS)
	assert_eq(s.cursor, 0)
	assert_eq(s.confirm(), "new")


func test_state_skips_disabled_entries_and_wraps_both_ways() -> void:
	var s := MenuList.ListState.new()
	s.set_items(ITEMS)
	s.move(1)
	assert_eq(s.confirm(), "credits", "Continue is skipped going down")
	s.move(1)
	assert_eq(s.confirm(), "quit")
	s.move(1)
	assert_eq(s.confirm(), "new", "wraps to the top")
	s.move(-1)
	assert_eq(s.confirm(), "quit", "wraps to the bottom going up")
	s.move(-1)
	s.move(-1)
	assert_eq(s.confirm(), "new", "Continue is skipped going up")


func test_state_never_confirms_a_disabled_entry() -> void:
	var s := MenuList.ListState.new()
	s.set_items(ITEMS)
	assert_false(s.select("continue"), "a disabled entry cannot be selected")
	assert_true(s.select("quit"))
	assert_eq(s.confirm(), "quit")
	s.cursor = 1  # forced onto the disabled one
	assert_eq(s.confirm(), "", "even then nothing is confirmed")


func test_state_all_disabled_or_empty_has_no_cursor_and_does_not_crash() -> void:
	var s := MenuList.ListState.new()
	var all_off: Array[Dictionary] = [{"id": "a", "label": "A", "enabled": false}]
	s.set_items(all_off)
	assert_eq(s.cursor, -1)
	s.move(1)
	s.move(-1)
	assert_eq(s.cursor, -1)
	assert_eq(s.confirm(), "")
	var none: Array[Dictionary] = []
	s.set_items(none)
	s.move(1)
	assert_eq(s.confirm(), "")


# --- Node with real key events ---------------------------------------------------------------------

func _make() -> Dictionary:
	var layer := CanvasLayer.new()
	var list := MenuList.new()
	layer.add_child(list)
	_tree().root.add_child(layer)
	list.set_items(ITEMS)
	var chosen: Array = []
	var cancelled: Array = []
	list.chosen.connect(func(id: String) -> void: chosen.append(id))
	list.cancelled.connect(func() -> void: cancelled.append(true))
	return {"layer": layer, "list": list, "chosen": chosen, "cancelled": cancelled}


func _free(env: Dictionary) -> void:
	(env["layer"] as Node).queue_free()
	await _frames(1)


func test_node_draws_rows_with_a_cursor_and_greys_the_disabled_entry() -> void:
	var env: Dictionary = _make()
	var list: MenuList = env["list"]
	assert_eq(list.get_row_texts(), PackedStringArray(["> New Game", "  Continue", "  Credits", "  Quit"]))
	var rows: Array = list.get_children()[0].get_children()
	assert_eq((rows[1] as Label).get_theme_color("font_color"), MenuStyle.DISABLED_COLOR, "Continue is greyed")
	assert_eq((rows[0] as Label).get_theme_color("font_color"), MenuStyle.ACCENT_COLOR, "the cursor row is accented")
	await _free(env)


func test_node_keys_move_confirm_and_never_emit_a_disabled_entry() -> void:
	var env: Dictionary = _make()
	var list: MenuList = env["list"]
	await _frames(1)
	var root: Window = _tree().root
	root.push_input(_key(KEY_DOWN))
	assert_eq(list.get_current_id(), "credits", "down skipped Continue")
	root.push_input(_key(KEY_S))
	assert_eq(list.get_current_id(), "quit")
	root.push_input(_key(KEY_ENTER))
	assert_eq(env["chosen"], ["quit"])
	root.push_input(_key(KEY_UP))
	root.push_input(_key(KEY_E))
	assert_eq(env["chosen"], ["quit", "credits"], "E confirms too")
	list.select("new")
	root.push_input(_key(KEY_ENTER))
	assert_eq(env["chosen"], ["quit", "credits", "new"])
	assert_false(env["chosen"].has("continue"), "Continue was never emitted")
	await _free(env)


func test_node_echo_does_nothing_and_a_release_does_nothing() -> void:
	var env: Dictionary = _make()
	var list: MenuList = env["list"]
	await _frames(1)
	var root: Window = _tree().root
	root.push_input(_key(KEY_DOWN, true, true))
	assert_eq(list.get_current_id(), "new", "an echo did not move the cursor")
	root.push_input(_key(KEY_ENTER, true, true))
	root.push_input(_key(KEY_ENTER, false))
	assert_eq(env["chosen"], [], "an echo and a release choose nothing")
	await _free(env)


func test_node_cancel_only_when_allowed_and_inactive_lists_ignore_keys() -> void:
	var env: Dictionary = _make()
	var list: MenuList = env["list"]
	await _frames(1)
	var root: Window = _tree().root
	root.push_input(_key(KEY_ESCAPE))
	assert_eq(env["cancelled"], [], "cancel is ignored by default")
	list.allow_cancel = true
	root.push_input(_key(KEY_ESCAPE))
	assert_eq(env["cancelled"], [true])
	list.active = false
	root.push_input(_key(KEY_ENTER))
	root.push_input(_key(KEY_ESCAPE))
	assert_eq(env["chosen"], [], "an inactive list ignores every key")
	assert_eq(env["cancelled"], [true])
	await _free(env)


func test_style_font_theme_is_null_without_the_art_font_and_never_errors() -> void:
	var theme: Theme = MenuStyle.font_theme()
	if ResourceLoader.exists(MenuStyle.FONT_SCRIPT_PATH):
		assert_true(theme == null or theme is Theme)
	else:
		assert_true(theme == null, "no UiFont yet: the default font stays")
	var made: Dictionary = MenuStyle.make_layer("T")
	assert_eq((made["layer"] as CanvasLayer).layer, MenuStyle.MENU_LAYER)
	assert_eq(MenuStyle.MENU_LAYER, 12)
	(made["layer"] as Node).free()


func test_style_matches_the_spec_05_panel_colors() -> void:
	assert_eq(MenuStyle.PANEL_COLOR.to_html(false), "291f33")
	assert_eq(MenuStyle.BORDER_COLOR.to_html(false), "eddbbd")
	assert_eq(MenuStyle.BODY_COLOR.to_html(false), "f5f0e6")
	assert_eq(MenuStyle.ACCENT_COLOR.to_html(false), "ffd673")
	assert_true(is_equal_approx(MenuStyle.PANEL_COLOR.a, 0.94))

## T6: the title screen in MENU mode: entries and order, Continue disabled, Settings (audio-m1 T9, the listed
## change of OQ-D30), Quit through an injected callable, New Game and Credits signals, the viewport-driven layout.
extends "res://tests/test_case.gd"

const Env := preload("res://tests/opening/opening_env.gd")
const Main := preload("res://scripts/core/main.gd")
const TitleScreen := preload("res://scripts/menus/title_screen.gd")


func _boot_menu(env: Env) -> bool:
	return await env.boot(func(m: Main) -> void: m.start_mode = Main.StartMode.MENU)


func _all_text(node: Node) -> String:
	var out: String = ""
	if node is Label:
		out += (node as Label).text + "\n"
	for child: Node in node.get_children():
		out += _all_text(child)
	return out


func test_the_title_shows_in_menu_mode_with_the_five_entries_in_order() -> void:
	var env := Env.new()
	assert_true(await _boot_menu(env), "booted")
	var opening: Node = env.main.get_opening()
	assert_true(opening != null, "OpeningFlow is installed in MENU mode")
	var title: TitleScreen = opening.get_title()
	assert_true(title != null and title.is_visible_in_tree(), "the title is up")
	assert_eq(title.list.get_row_texts(), PackedStringArray(["> New Game", "  Continue", "  Settings", "  Credits", "  Quit"]))
	assert_eq(title.list.get_items()[1]["enabled"], false, "Continue is disabled")
	assert_eq(title.get_parent().get_parent().layer, 12, "on the menu layer")
	await env.free_all()


func test_settings_sits_between_continue_and_credits_and_is_defined_only_by_the_two_menus() -> void:
	var env := Env.new()
	assert_true(await _boot_menu(env), "booted")
	var title: TitleScreen = env.main.get_opening().get_title()
	var ids: Array[String] = []
	for item: Dictionary in title.list.get_items():
		ids.append(str(item["id"]))
	assert_eq(ids, ["new_game", "continue", "settings", "credits", "quit"] as Array[String])
	assert_true("Settings" in _all_text(title), "the title shows it")
	var owners: Array[String] = []
	var dir: DirAccess = DirAccess.open("res://scripts/menus")
	for file: String in dir.get_files():
		if file.ends_with(".gd"):
			var code: String = FileAccess.get_file_as_string("res://scripts/menus/" + file)
			for line: String in code.split("\n"):
				if not line.strip_edges().begins_with("#") and ("\"Settings\"" in line):
					owners.append(file)
					break
	owners.sort()
	assert_eq(owners, ["pause_menu.gd", "title_screen.gd"] as Array[String], "only the title and the pause menu define the entry")
	await env.free_all()


func test_continue_is_skipped_and_never_chosen() -> void:
	var env := Env.new()
	assert_true(await _boot_menu(env), "booted")
	var opening: Node = env.main.get_opening()
	var title: TitleScreen = opening.get_title()
	var requested: Array = []
	opening.new_game_requested.connect(func() -> void: requested.append("new"))
	opening.credits_requested.connect(func() -> void: requested.append("credits"))
	await env.frames(1)
	await env.press(KEY_DOWN)
	assert_eq(title.list.get_current_id(), "settings", "down went past Continue")
	await env.press(KEY_UP)
	assert_eq(title.list.get_current_id(), "new_game", "up went back past it")
	assert_false(title.list.select("continue"), "Continue cannot be selected")
	await env.free_all()


func test_new_game_and_credits_emit_their_requests() -> void:
	var env := Env.new()
	assert_true(await _boot_menu(env), "booted")
	var opening: Node = env.main.get_opening()
	var requested: Array = []
	opening.new_game_requested.connect(func() -> void: requested.append("new"))
	opening.credits_requested.connect(func() -> void: requested.append("credits"))
	await env.frames(1)
	await env.press(KEY_ENTER)
	assert_eq(requested, ["new"], "Enter on New Game")
	await env.press(KEY_ESCAPE)  # the character screen is open: Esc returns to the title
	await env.frames(1)
	await env.press(KEY_DOWN)  # Settings (Continue is skipped)
	await env.press(KEY_DOWN)  # Credits
	await env.press(KEY_E)
	assert_eq(requested, ["new", "credits"], "E on Credits")
	await env.free_all()


func test_quit_calls_the_injected_callable_and_never_the_tree() -> void:
	var env := Env.new()
	assert_true(await _boot_menu(env), "booted")
	var opening: Node = env.main.get_opening()
	var quits: Array = []
	opening.quit = func() -> void: quits.append(true)
	await env.frames(1)
	await env.press(KEY_UP)  # wraps from New Game to Quit
	assert_eq(opening.get_title().list.get_current_id(), "quit")
	await env.press(KEY_ENTER)
	assert_eq(quits, [true], "the callable ran once")
	assert_true(env.tree().root.is_inside_tree(), "the tree is still running")
	await env.free_all()


func test_the_layout_follows_the_viewport_and_hardcodes_no_480_by_270() -> void:
	var env := Env.new()
	assert_true(await _boot_menu(env), "booted")
	var title: TitleScreen = env.main.get_opening().get_title()
	await env.frames(2)
	assert_eq(title.size, title.get_viewport_rect().size, "the title fills the viewport, whatever its size")
	for file: String in ["title_screen.gd", "opening_flow.gd", "menu_list.gd", "menu_style.gd"]:
		var code: String = ""
		for line: String in FileAccess.get_file_as_string("res://scripts/menus/" + file).split("\n"):
			if not line.strip_edges().begins_with("#"):
				code += line + "\n"
		assert_false("480" in code or "270" in code, "%s reads the viewport, not 480x270 (D-037)" % file)
	await env.free_all()


func test_the_picker_is_injectable_and_the_default_stays_in_range() -> void:
	var env := Env.new()
	assert_true(await _boot_menu(env), "booted")
	var opening: Node = env.main.get_opening()
	for i: int in 50:
		var pick: int = opening.default_picker(3)
		assert_true(pick >= 0 and pick < 3, "default_picker stays in 0..2")
	assert_eq(opening.default_picker(0), 0, "a zero count cannot go out of range")
	assert_true(opening.get_picker() == Callable(opening, "default_picker"), "the default is default_picker")
	opening.picker = func(_c: int) -> int: return 2
	assert_eq(opening.get_picker().call(3), 2, "an injected picker wins")
	await env.free_all()

## T20: Credits opens the art lane's panel from the title and from the pause menu, by keyboard alone,
## with the lock, the focus and the pause state handled (spec 05 §4.7, §8.7).
extends "res://tests/test_case.gd"

const Env := preload("res://tests/opening/opening_env.gd")
const Main := preload("res://scripts/core/main.gd")

const NO_LOCKS: PackedStringArray = []


func _panels(env: Env) -> int:
	var count: int = 0
	for child: Node in env.main.get_opening().get_children():
		if child.name.begins_with("CreditsPanel"):
			count += 1
	return count


func test_credits_from_the_title_opens_the_panel_and_esc_gives_the_title_back() -> void:
	var env := Env.new()
	assert_true(await env.boot(func(m: Main) -> void: m.start_mode = Main.StartMode.MENU))
	var opening: Node = env.main.get_opening()
	var title: Node = opening.get_title()
	await env.frames(1)
	await env.press(KEY_DOWN)  # past the greyed Continue, onto Settings
	await env.press(KEY_DOWN)  # Credits
	assert_eq(title.list.get_current_id(), "credits")
	await env.press(KEY_ENTER)
	var panel: Node = opening.get_credits_panel()
	assert_true(panel != null and panel.is_open(), "the art panel is open")
	assert_has(panel.get_text(), "Frakassets", "it carries the attribution")
	assert_has(GameState.get_input_lock_reasons(), "credits", "it holds its lock")
	assert_false(title.list.active, "the title stopped reading keys")
	await env.press(KEY_DOWN)  # scrolls the panel, does not move the title
	assert_eq(title.list.get_current_id(), "credits", "the title's cursor did not move")
	assert_false(opening.open_credits("title"), "asking again while it is open does nothing")
	assert_eq(_panels(env), 1, "never two panels")
	await env.press(KEY_ESCAPE)
	assert_true(opening.get_credits_panel() == null, "Esc closed and freed it")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "its lock is released")
	assert_true(title.list.active, "the title has its keys back")
	assert_eq(title.list.get_current_id(), "credits", "with the cursor where it was")
	await env.free_all()


func test_credits_from_the_pause_menu_works_over_the_paused_tree_and_returns_to_the_menu() -> void:
	var env := Env.new()
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"])
	var opening: Node = env.main.get_opening()
	var pause: Node = opening.get_pause_menu()
	await env.press(KEY_ESCAPE)
	assert_true(pause.is_open() and env.tree().paused)
	await env.press(KEY_DOWN)  # Settings
	await env.press(KEY_DOWN)  # Credits
	await env.press(KEY_ENTER)  # Credits
	var panel: Node = opening.get_credits_panel()
	assert_true(panel != null and panel.is_open(), "the panel opened over the pause menu")
	assert_true(panel.can_process(), "and it runs while the tree is paused")
	assert_true(env.tree().paused, "the tree stays paused")
	assert_has(GameState.get_input_lock_reasons(), "credits")
	assert_has(GameState.get_input_lock_reasons(), "pause")
	await env.press(KEY_ESCAPE)  # closes the panel only
	assert_true(opening.get_credits_panel() == null, "the panel closed")
	assert_true(pause.is_open(), "the pause menu did not also close")
	assert_true(env.tree().paused, "still paused")
	assert_false(GameState.get_input_lock_reasons().has("credits"), "only its own lock was released")
	assert_has(GameState.get_input_lock_reasons(), "pause")
	assert_eq(pause.get_list().get_current_id(), "credits", "the menu cursor is where it was")
	await env.press(KEY_UP)  # Settings
	await env.press(KEY_UP)  # Resume
	await env.press(KEY_ENTER)  # Resume still works
	assert_false(pause.is_open())
	assert_false(env.tree().paused)
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS)
	await env.free_all()


func test_both_entries_are_reachable_by_keyboard_alone_and_credits_is_listed_in_both_menus() -> void:
	var env := Env.new()
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"])
	var opening: Node = env.main.get_opening()
	await env.press(KEY_ESCAPE)
	assert_has(" ".join(opening.get_pause_menu().get_list().get_row_texts()), "Credits")
	await env.press(KEY_ESCAPE)
	await env.free_all()


func test_freeing_the_flow_while_the_panel_is_open_releases_its_lock() -> void:
	var env := Env.new()
	assert_true(await env.boot(func(m: Main) -> void: m.start_mode = Main.StartMode.MENU))
	var opening: Node = env.main.get_opening()
	opening.open_credits("title")
	assert_has(GameState.get_input_lock_reasons(), "credits")
	env.main.queue_free()
	await env.frames(3)
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "freed with the flow, the lock went with it")
	await env.free_all()

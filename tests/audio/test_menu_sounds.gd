## audio-m1 T6: the menu sounds. `MenuList.moved` is a real-change signal, and the director turns
## moved / chosen / cancelled of every MenuList into menu_move / menu_confirm / menu_back, also under
## the pause menu. Real key events, down and up.
extends "res://tests/test_case.gd"

const Env := preload("res://tests/opening/opening_env.gd")
const Main := preload("res://scripts/core/main.gd")
const MenuList := preload("res://scripts/menus/menu_list.gd")
const AudioDirector := preload("res://scripts/audio/audio_director.gd")


func _ids(director: AudioDirector) -> Array[String]:
	var out: Array[String] = []
	for entry: Dictionary in director.get_play_log():
		out.append(str(entry["id"]))
	return out


func _list(items: Array[Dictionary]) -> MenuList:
	var list := MenuList.new()
	list.set_items(items)
	return list


func test_moved_is_emitted_on_a_real_cursor_change_only() -> void:
	var env := Env.new()
	var list: MenuList = _list([{"id": "a", "label": "A"}, {"id": "b", "label": "B"}, {"id": "c", "label": "C", "enabled": false}])
	var heard: Array[String] = []
	list.moved.connect(func(id: String) -> void: heard.append(id))
	Env.tree().root.add_child(list)
	await env.frames(2)
	assert_eq(heard, [] as Array[String], "nothing at construction")
	list.select("b")
	assert_eq(heard, [] as Array[String], "select() is silent")
	await env.press(KEY_DOWN)  # b -> wraps past disabled c to a
	assert_eq(heard, ["a"] as Array[String], "moving reports the entry now under the cursor")
	await env.press(KEY_UP)  # a -> wraps back to b
	assert_eq(heard, ["a", "b"] as Array[String])
	list.free()
	await env.frames(1)


func test_a_single_enabled_entry_and_an_empty_list_never_move() -> void:
	var env := Env.new()
	var one: MenuList = _list([{"id": "only", "label": "Only"}])
	var none: MenuList = _list([{"id": "x", "label": "X", "enabled": false}])
	var heard: Array[String] = []
	one.moved.connect(func(id: String) -> void: heard.append(id))
	none.moved.connect(func(id: String) -> void: heard.append(id))
	Env.tree().root.add_child(one)
	Env.tree().root.add_child(none)
	await env.frames(2)
	await env.press(KEY_DOWN)
	await env.press(KEY_UP)
	assert_eq(heard, [] as Array[String], "the cursor did not change, so nothing was heard")
	one.free()
	none.free()
	await env.frames(1)


func test_the_title_move_and_confirm_make_the_menu_sounds() -> void:
	var env := Env.new()
	assert_true(await env.boot(func(m: Main) -> void: m.start_mode = Main.StartMode.MENU))
	var director: AudioDirector = env.main.get_audio_director()
	await env.frames(2)
	director.clear_play_log()
	await env.press(KEY_DOWN)
	assert_eq(_ids(director), ["menu_move"] as Array[String], "one move, one sound")
	await env.press(KEY_ENTER)  # Credits
	assert_eq(_ids(director), ["menu_move", "menu_confirm"] as Array[String])
	for entry: Dictionary in director.get_play_log():
		assert_eq(entry["bus"], "SFX", "menu sounds are on the SFX bus")
	await env.free_all()


func test_the_pause_menu_keeps_its_menu_sounds_while_the_game_is_paused() -> void:
	var env := Env.new()
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"])
	var director: AudioDirector = env.main.get_audio_director()
	await env.press(KEY_ESCAPE)
	assert_true(env.tree().paused, "paused")
	assert_true(director.get_music_player().playing, "the music goes on under the pause menu")
	director.clear_play_log()
	await env.press(KEY_DOWN)
	assert_has(_ids(director), "menu_move", "the pause menu's cursor is heard while paused")
	await env.press(KEY_UP)
	await env.press(KEY_ENTER)  # Resume
	assert_false(env.tree().paused, "resumed")
	await env.free_all()

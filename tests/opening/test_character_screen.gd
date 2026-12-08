## T8: the character screen through the real MENU boot and real key events.
extends "res://tests/test_case.gd"

const Env := preload("res://tests/opening/opening_env.gd")
const Main := preload("res://scripts/core/main.gd")
const CharacterScreen := preload("res://scripts/menus/character_screen.gd")
const ContentDB := preload("res://scripts/core/content_db.gd")


func _open(env: Env) -> CharacterScreen:
	assert_true(await env.boot(func(m: Main) -> void: m.start_mode = Main.StartMode.MENU), "booted")
	await env.frames(1)
	await env.press(KEY_ENTER)  # New Game
	var screen: CharacterScreen = env.main.get_opening().get_character_screen()
	assert_true(screen != null, "the character screen opened")
	await env.frames(1)
	return screen


## A typed character, the way a keyboard delivers it (the name field must receive letters).
func _type(env: Env, letters: String) -> void:
	for ch: String in letters:
		var event := InputEventKey.new()
		event.pressed = true
		event.unicode = ch.unicode_at(0)
		event.keycode = ch.to_upper().unicode_at(0) as Key
		event.physical_keycode = event.keycode
		env.tree().root.push_input(event)
		await env.frames(1)


func test_new_game_opens_the_character_screen_and_the_title_steps_aside() -> void:
	var env := Env.new()
	var screen: CharacterScreen = await _open(env)
	var opening: Node = env.main.get_opening()
	assert_false(opening.get_title().is_visible_in_tree(), "the title is hidden")
	assert_false(opening.get_title().list.active, "and ignores keys")
	var db: ContentDB = ContentDB.load_default()
	var rows: PackedStringArray = screen.get_row_texts()
	assert_eq(rows.size(), 4, "Character, Top, Bottom, Name")
	assert_true(rows[0].begins_with("> Character"), "cursor on the first row: %s" % rows[0])
	assert_has(rows[0], db.list_presets()[0]["label"])
	assert_eq(screen.preview.get_shown()["kind"], "character", "the picture goes through Preview")
	assert_eq(screen.preview.get_shown()["source"], "sprite", "and it is the real sprite, not the swatch fallback")
	await env.free_all()


func test_the_screen_fills_the_viewport_and_centers_its_content() -> void:
	var env := Env.new()
	var screen: CharacterScreen = await _open(env)
	await env.frames(2)
	assert_eq(screen.size, screen.get_viewport_rect().size, "the screen fills the viewport (found by the movie-mode capture)")
	var panel_center: Vector2 = screen.preview.get_global_rect().get_center()
	assert_true(panel_center.x > 20.0 and panel_center.y > 20.0, "the content is not in the top-left corner: %s" % panel_center)
	await env.free_all()


func test_up_down_move_between_rows_and_left_right_cycle_and_update_the_preview() -> void:
	var env := Env.new()
	var screen: CharacterScreen = await _open(env)
	var before: Dictionary = screen.preview.get_shown()
	await env.press(KEY_RIGHT)
	var after: Dictionary = screen.preview.get_shown()
	assert_true(before["preset"] != after["preset"], "the picture changed with the preset")
	await env.press(KEY_DOWN)
	assert_eq(screen.get_row(), 1, "down: the Top row")
	var top_before: String = screen.preview.get_shown()["top"]
	await env.press(KEY_RIGHT)
	assert_true(screen.preview.get_shown()["top"] != top_before, "the top color changed")
	assert_eq(screen.preview.get_shown()["bottom"], after["bottom"], "the bottom did not")
	await env.press(KEY_DOWN)
	var bottom_before: String = screen.preview.get_shown()["bottom"]
	await env.press(KEY_LEFT)
	assert_true(screen.preview.get_shown()["bottom"] != bottom_before, "the bottom color changed (left cycles back)")
	await env.press(KEY_UP)
	assert_eq(screen.get_row(), 1)
	await env.press(KEY_UP)
	await env.press(KEY_UP)
	assert_eq(screen.get_row(), 3, "up from the first row wraps to the name row")
	assert_true(screen.is_name_active())
	await env.free_all()


func test_letters_including_wasd_and_e_reach_the_name_field() -> void:
	var env := Env.new()
	var screen: CharacterScreen = await _open(env)
	await env.press(KEY_UP)  # wraps to the name row
	assert_true(screen.is_name_active())
	assert_true(screen.get_name_edit().has_focus(), "the name field has the keyboard")
	await _type(env, "weasd")
	assert_eq(screen.get_name_edit().text, "weasd", "W, E, A, S, D are letters in a name, not actions")
	assert_eq(screen.get_row(), 3, "typing never moved the cursor")
	await env.free_all()


func test_a_valid_name_confirms_with_the_chosen_character() -> void:
	var env := Env.new()
	var screen: CharacterScreen = await _open(env)
	var got: Array = []
	screen.character_confirmed.connect(func(p: Variant) -> void: got.append(p))
	await env.press(KEY_RIGHT)  # the second preset
	await env.press(KEY_DOWN)
	await env.press(KEY_RIGHT)
	await env.press(KEY_DOWN)
	await env.press(KEY_DOWN)  # the name row
	assert_true(screen.is_name_active())
	await _type(env, "Ana")
	var expected_top: String = screen.state.get_top_color()  # the puppy screen replaces this one on confirm
	await env.press(KEY_ENTER)
	assert_eq(got.size(), 1, "confirmed once")
	assert_eq(got[0].name, "Ana")
	assert_eq(got[0].preset_id, ContentDB.load_default().list_presets()[1]["id"])
	assert_eq(got[0].top_color, expected_top)
	await env.free_all()


func test_an_empty_name_takes_the_default_suggestion() -> void:
	var env := Env.new()
	var screen: CharacterScreen = await _open(env)
	var got: Array = []
	screen.character_confirmed.connect(func(p: Variant) -> void: got.append(p))
	await env.press(KEY_UP)
	assert_eq(screen.get_name_edit().placeholder_text, "Sam", "the placeholder shows the default")
	await env.press(KEY_ENTER)
	assert_eq(got.size(), 1)
	assert_eq(got[0].name, "Sam")
	await env.free_all()


func test_a_refused_name_shows_its_reason_and_stays_put() -> void:
	var env := Env.new()
	var screen: CharacterScreen = await _open(env)
	var got: Array = []
	screen.character_confirmed.connect(func(p: Variant) -> void: got.append(p))
	await env.press(KEY_UP)
	screen.get_name_edit().text = "{puppy}"
	await env.press(KEY_ENTER)
	assert_eq(got, [], "nothing confirmed")
	assert_false(screen.get_error_text().is_empty(), "a reason is shown")
	assert_true(screen.is_name_active(), "still on the name row")
	screen.get_name_edit().text = "Ana"
	await env.press(KEY_ENTER)
	assert_eq(got.size(), 1, "a fixed name goes through")
	await env.free_all()


func test_esc_goes_back_one_step_and_from_the_first_rows_to_the_title() -> void:
	var env := Env.new()
	var screen: CharacterScreen = await _open(env)
	await env.press(KEY_UP)
	assert_true(screen.is_name_active())
	await env.press(KEY_ESCAPE)
	assert_eq(screen.get_row(), 2, "Esc on the name row goes back to the last choice row")
	await env.press(KEY_ESCAPE)
	var opening: Node = env.main.get_opening()
	assert_true(opening.get_character_screen() == null, "the screen is gone")
	await env.frames(1)
	assert_true(opening.get_title().is_visible_in_tree(), "back on the title")
	assert_true(opening.get_title().list.active, "the title has the keyboard again")
	await env.free_all()


func test_nothing_on_the_screen_names_a_temperament_or_a_stat() -> void:
	var env := Env.new()
	var screen: CharacterScreen = await _open(env)
	var text: String = screen.get_all_text().to_lower()
	for banned: String in ["curious", "cautious", "playful", "temperament", "stress", "bond", "confidence", "energy", "social"]:
		assert_false(banned in text, "the character screen shows no `%s`" % banned)
	await env.free_all()

## T9: the puppy screen: breed, fur, name, and nothing about temperament. The temperament is drawn once, at
## confirm, through the flow's picker; browsing and going back never draw.
extends "res://tests/test_case.gd"

const Env := preload("res://tests/opening/opening_env.gd")
const Main := preload("res://scripts/core/main.gd")
const PuppyScreen := preload("res://scripts/menus/puppy_screen.gd")
const ContentDB := preload("res://scripts/core/content_db.gd")

const BANNED: Array[String] = ["curious", "cautious", "playful", "temperament", "stress", "bond", "confidence", "energy", "social"]


## Boots MENU, injects a counting picker, goes through New Game and a default-named character to the puppy screen.
func _open(env: Env, calls: Array, pick: int = 1) -> PuppyScreen:
	assert_true(await env.boot(func(m: Main) -> void: m.start_mode = Main.StartMode.MENU), "booted")
	var opening: Node = env.main.get_opening()
	opening.picker = func(count: int) -> int:
		calls.append(count)
		return pick
	await env.frames(1)
	await env.press(KEY_ENTER)  # New Game
	await env.press(KEY_UP)  # to the name row
	await env.press(KEY_ENTER)  # the default name "Sam"
	await env.frames(1)
	var screen: PuppyScreen = opening.get_screen() as PuppyScreen
	assert_true(screen != null, "the puppy screen opened after the character was confirmed")
	return screen


func _type(env: Env, letters: String) -> void:
	for ch: String in letters:
		var event := InputEventKey.new()
		event.pressed = true
		event.unicode = ch.unicode_at(0)
		event.keycode = ch.to_upper().unicode_at(0) as Key
		event.physical_keycode = event.keycode
		env.tree().root.push_input(event)
		await env.frames(1)


func test_the_puppy_screen_follows_the_character_screen_with_breed_and_fur_rows() -> void:
	var env := Env.new()
	var calls: Array = []
	var screen: PuppyScreen = await _open(env, calls)
	var rows: PackedStringArray = screen.get_row_texts()
	assert_eq(rows.size(), 3, "Breed, Fur, Name")
	assert_true(rows[0].begins_with("> Breed"), rows[0])
	assert_true(rows[1].contains("Fur"))
	assert_eq(screen.preview.get_shown()["kind"], "puppy", "the picture goes through Preview")
	assert_eq(calls, [], "nothing was drawn yet")
	await env.free_all()


func test_the_screen_fills_the_viewport() -> void:
	var env := Env.new()
	var calls: Array = []
	var screen: PuppyScreen = await _open(env, calls)
	await env.frames(2)
	assert_eq(screen.size, screen.get_viewport_rect().size, "the screen fills the viewport")
	await env.free_all()


func test_left_right_cycle_breed_and_fur_and_the_preview_follows_the_fur() -> void:
	var env := Env.new()
	var calls: Array = []
	var screen: PuppyScreen = await _open(env, calls)
	var db: ContentDB = ContentDB.load_default()
	var first_fur: String = db.list_breeds()[0]["furs"][0]["id"]
	assert_eq(screen.preview.get_shown()["fur_id"], first_fur)
	assert_eq(screen.preview.get_shown()["source"], "sprite", "the real sprite")
	await env.press(KEY_RIGHT)  # the second breed
	assert_eq(screen.state.get_breed()["id"], db.list_breeds()[1]["id"])
	assert_eq(screen.preview.get_shown()["fur_id"], db.list_breeds()[1]["furs"][0]["id"], "the fur reset with the breed")
	await env.press(KEY_DOWN)
	await env.press(KEY_RIGHT)
	assert_eq(screen.preview.get_shown()["fur_id"], db.list_breeds()[1]["furs"][1]["id"], "the second fur of that breed")
	assert_eq(calls, [], "browsing never draws")
	await env.free_all()


func test_confirming_the_name_draws_once_and_hands_over_the_puppy() -> void:
	var env := Env.new()
	var calls: Array = []
	var screen: PuppyScreen = await _open(env, calls, 2)
	var opening: Node = env.main.get_opening()
	var finished: Array = []
	opening.creation_finished.connect(func(p: Variant, q: Variant) -> void: finished.append([p, q]))
	await env.press(KEY_RIGHT)  # second breed
	await env.press(KEY_UP)  # wraps to the name row
	await _type(env, "Pip")
	await env.press(KEY_ENTER)
	assert_eq(calls, [3], "the draw happened once, with the number of temperaments")
	assert_eq(finished.size(), 1)
	var puppy: Variant = finished[0][1]
	var db: ContentDB = ContentDB.load_default()
	assert_eq(puppy.name, "Pip")
	assert_eq(puppy.breed_id, db.list_breeds()[1]["id"])
	assert_eq(puppy.temperament_id, db.list_temperaments()[2]["id"], "pick 2 -> the third temperament")
	assert_eq(finished[0][0].name, "Sam", "the profile from the character screen came along")
	await env.free_all()


func test_a_refused_name_and_going_back_never_draw() -> void:
	var env := Env.new()
	var calls: Array = []
	var screen: PuppyScreen = await _open(env, calls)
	await env.press(KEY_UP)
	screen.get_name_edit().text = "<b>"
	await env.press(KEY_ENTER)
	assert_eq(calls, [], "a refused name draws nothing")
	assert_false(screen.get_error_text().is_empty())
	await env.press(KEY_ESCAPE)  # name row -> last choice row
	await env.press(KEY_ESCAPE)  # back to the character screen
	var opening: Node = env.main.get_opening()
	assert_true(opening.get_character_screen() != null, "back on the character screen")
	assert_eq(calls, [], "going back never draws")
	await env.free_all()


func test_going_back_keeps_the_character_choices_and_the_typed_name() -> void:
	var env := Env.new()
	var calls: Array = []
	assert_true(await env.boot(func(m: Main) -> void: m.start_mode = Main.StartMode.MENU), "booted")
	var opening: Node = env.main.get_opening()
	opening.picker = func(count: int) -> int:
		calls.append(count)
		return 0
	await env.frames(1)
	await env.press(KEY_ENTER)
	await env.press(KEY_RIGHT)  # second preset
	await env.press(KEY_UP)
	await _type(env, "Ana")
	await env.press(KEY_ENTER)
	var puppy_screen: PuppyScreen = opening.get_screen() as PuppyScreen
	assert_true(puppy_screen != null)
	await env.press(KEY_ESCAPE)  # back to the character screen
	var character: Node = opening.get_character_screen()
	assert_true(character != null, "the character screen is back")
	assert_eq(character.state.get_preset()["id"], ContentDB.load_default().list_presets()[1]["id"], "the preset is kept")
	assert_eq(character.get_name_edit().text, "Ana", "the typed name is restored")
	await env.free_all()


func test_no_screen_on_the_way_names_a_temperament_or_a_stat() -> void:
	var env := Env.new()
	var calls: Array = []
	var screen: PuppyScreen = await _open(env, calls)
	var text: String = screen.get_all_text().to_lower()
	for word: String in BANNED:
		assert_false(word in text, "the puppy screen shows no `%s`" % word)
	var title_text: String = ""
	for label: Label in env.main.get_opening().get_title().find_children("*", "Label", true, false):
		title_text += label.text.to_lower()
	for word: String in BANNED:
		assert_false(word in title_text, "the title shows no `%s`" % word)
	await env.free_all()


func test_going_back_and_forward_again_never_draws_until_the_final_confirm() -> void:
	var env := Env.new()
	var calls: Array = []
	var screen: PuppyScreen = await _open(env, calls)
	var opening: Node = env.main.get_opening()
	await env.press(KEY_ESCAPE)  # back to the character screen
	assert_true(opening.get_character_screen() != null)
	await env.press(KEY_UP)
	await env.press(KEY_ENTER)  # forward again with the default name
	var again: PuppyScreen = opening.get_screen() as PuppyScreen
	assert_true(again != null, "the puppy screen again")
	assert_eq(calls, [], "back and forward drew nothing")
	await env.press(KEY_UP)
	await env.press(KEY_ENTER)
	assert_eq(calls, [3], "only the final confirm drew, once")
	await env.free_all()


## Found by the real-keyboard playthrough: arrow keys to the name row (each a key-down then a key-up through
## Input.parse_input_event, the path a real keyboard takes) left the LineEdit focused but not editing, so typed
## letters vanished. A test that only pushed key-downs to the viewport could not see it.
func test_typing_works_after_arrow_key_navigation_to_the_name_row() -> void:
	var env := Env.new()
	var calls: Array = []
	var screen: PuppyScreen = await _open(env, calls)
	await env.press_real(KEY_DOWN)  # Fur
	await env.press_real(KEY_DOWN)  # Name
	assert_true(screen.is_name_active())
	assert_true(screen.get_name_edit().is_editing(), "focus is also editing after arrow navigation")
	await env.type_real("Waffles")
	assert_eq(screen.get_name_edit().text, "Waffles", "the typed name arrived")
	await env.press_real(KEY_DOWN)  # past the name row wraps to the first row
	assert_eq(screen.get_row(), 0)
	await env.press_real(KEY_UP)  # and Up from the first row wraps back to the name row
	assert_true(screen.is_name_active())
	assert_true(screen.get_name_edit().is_editing(), "still editing after wrapping back")
	await env.type_real("x")
	assert_eq(screen.get_name_edit().text, "Wafflesx", "typing still works after the wrap")
	await env.free_all()


func test_typing_works_after_w_and_s_navigation_to_the_name_row_too() -> void:
	var env := Env.new()
	var calls: Array = []
	var screen: PuppyScreen = await _open(env, calls)
	await env.press_real(KEY_S)  # Fur
	await env.press_real(KEY_S)  # Name
	assert_true(screen.is_name_active())
	assert_true(screen.get_name_edit().is_editing())
	await env.type_real("Sasha")  # S, A and the other letters that are also actions stay letters in a name
	assert_eq(screen.get_name_edit().text, "Sasha")
	await env.free_all()

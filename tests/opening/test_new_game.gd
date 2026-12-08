## T4: NewGame builds the profile and the puppy and draws the temperament exactly once (spec 08).
extends "res://tests/test_case.gd"

const NewGame := preload("res://scripts/menus/new_game.gd")
const ContentDB := preload("res://scripts/core/content_db.gd")
const PuppyState := preload("res://scripts/core/puppy_state.gd")


func _fixed(index: int, calls: Array = []) -> Callable:
	return func(count: int) -> int:
		calls.append(count)
		return index


func _db() -> ContentDB:
	return ContentDB.load_default()


func test_a_fixed_pick_lands_on_each_temperament() -> void:
	var db: ContentDB = _db()
	var ng := NewGame.new(db)
	var temperaments: Array[Dictionary] = db.list_temperaments()
	assert_eq(temperaments.size(), 3)
	for i: int in temperaments.size():
		var puppy: PuppyState = ng.create_puppy("corgi", "corgi_red", "Pip", _fixed(i))
		assert_true(puppy != null, "puppy built for pick %d" % i)
		assert_eq(puppy.temperament_id, temperaments[i]["id"], "pick %d" % i)
	assert_eq(ng.get_errors(), PackedStringArray())


func test_the_puppy_has_its_identity_and_the_balanced_starting_stats() -> void:
	var ng := NewGame.new(_db())
	var puppy: PuppyState = ng.create_puppy("beagle", "beagle_lemon", "  Rex  ", _fixed(0))
	assert_eq(puppy.name, "Rex", "trimmed")
	assert_eq(puppy.breed_id, "beagle")
	assert_eq(puppy.fur_id, "beagle_lemon")
	var balanced: PuppyState = PuppyState.from_balance()
	for stat: String in PuppyState.STATS:
		assert_eq(puppy.get_stat(stat), balanced.get_stat(stat), "%s starts at the balance file's value" % stat)
	assert_eq(puppy.health, PuppyState.Health.HEALTHY)


func test_the_picker_only_receives_the_count_never_breed_fur_or_name() -> void:
	var calls: Array = []
	var ng := NewGame.new(_db())
	var picker := func(count: int) -> int:
		calls.append(count)
		return 1
	ng.create_puppy("retriever", "retriever_cream", "Maple", picker)
	assert_eq(calls, [3], "one call, with the number of temperaments")
	# Same pick, different breed, fur and name: the same temperament (independence, spec 08 §2).
	var a: PuppyState = ng.create_puppy("retriever", "retriever_golden", "A", _fixed(2))
	var b: PuppyState = ng.create_puppy("corgi", "corgi_tricolor", "B", _fixed(2))
	var c: PuppyState = ng.create_puppy("beagle", "beagle_lemon", "C", _fixed(2))
	assert_eq(a.temperament_id, b.temperament_id)
	assert_eq(b.temperament_id, c.temperament_id)


func test_a_second_call_keeps_the_first_draw_and_never_calls_the_picker() -> void:
	var db: ContentDB = _db()
	var ng := NewGame.new(db)
	var puppy: PuppyState = ng.create_puppy("corgi", "corgi_red", "Pip", _fixed(1))
	var first: String = puppy.temperament_id
	var calls: Array = []
	assert_false(ng.ensure_temperament(puppy, _fixed(2, calls)), "nothing drawn")
	assert_eq(calls, [], "the picker was not called")
	assert_eq(puppy.temperament_id, first, "the first draw is kept")


func test_a_reload_keeps_the_first_draw() -> void:
	var saved: Dictionary = GameState.to_dict()
	var ng := NewGame.new(_db())
	var puppy: PuppyState = ng.create_puppy("corgi", "corgi_red", "Pip", _fixed(2))
	var first: String = puppy.temperament_id
	GameState.new_game(null, puppy)
	var data: Dictionary = GameState.to_dict()
	GameState.new_game()
	GameState.from_dict(data)
	var calls: Array = []
	assert_eq(GameState.puppy.temperament_id, first, "the round trip kept it")
	assert_false(ng.ensure_temperament(GameState.puppy, _fixed(0, calls)), "a loaded puppy is not drawn again")
	assert_eq(calls, [])
	assert_eq(GameState.puppy.temperament_id, first)
	GameState.new_game()
	GameState.from_dict(saved)


func test_a_new_game_is_a_new_puppy_and_draws_again() -> void:
	var ng := NewGame.new(_db())
	var one: PuppyState = ng.create_puppy("corgi", "corgi_red", "Pip", _fixed(0))
	var two: PuppyState = ng.create_puppy("corgi", "corgi_red", "Pip", _fixed(2))
	assert_true(one.temperament_id != two.temperament_id, "each created puppy has its own draw")


func test_a_bad_pick_falls_back_to_the_first_and_reports_without_crashing() -> void:
	var db: ContentDB = _db()
	for bad: Variant in [-1, 3, 99, "x", null, 1.5]:
		var ng := NewGame.new(db)
		var picker := func(_count: int) -> Variant: return bad
		var puppy: PuppyState = ng.create_puppy("corgi", "corgi_red", "Pip", picker)
		assert_true(puppy != null, "still built for %s" % var_to_str(bad))
		assert_eq(puppy.temperament_id, db.list_temperaments()[0]["id"], "index 0 for %s" % var_to_str(bad))
		assert_eq(ng.get_errors().size(), 1, "reported once for %s" % var_to_str(bad))
	var ng2 := NewGame.new(db)
	var no_picker: PuppyState = ng2.create_puppy("corgi", "corgi_red", "Pip", Callable())
	assert_eq(no_picker.temperament_id, db.list_temperaments()[0]["id"], "an invalid Callable falls back too")
	assert_eq(ng2.get_errors().size(), 1)


func test_unknown_breed_fur_or_a_fur_of_another_breed_builds_nothing() -> void:
	var ng := NewGame.new(_db())
	var calls: Array = []
	assert_true(ng.create_puppy("poodle", "corgi_red", "Pip", _fixed(0, calls)) == null, "unknown breed")
	assert_true(ng.create_puppy("corgi", "nope", "Pip", _fixed(0, calls)) == null, "unknown fur")
	assert_true(ng.create_puppy("corgi", "beagle_lemon", "Pip", _fixed(0, calls)) == null, "another breed's fur")
	assert_eq(calls, [], "the picker was never called for a request that builds nothing")
	assert_eq(ng.get_errors().size(), 3)


func test_name_rules() -> void:
	assert_true(NewGame.check_name("Biscuit")["ok"])
	assert_eq(NewGame.check_name("  Biscuit  ")["name"], "Biscuit", "trimmed")
	assert_eq(NewGame.check_name("", "Sam")["name"], "Sam", "empty means the default suggestion")
	assert_eq(NewGame.check_name("   ", "Sam")["name"], "Sam")
	assert_false(NewGame.check_name("")["ok"], "empty with no default is refused")
	assert_true(NewGame.check_name("123456789012")["ok"], "12 characters is allowed")
	assert_false(NewGame.check_name("1234567890123")["ok"], "13 is too long")
	assert_false(NewGame.check_name("Mary-Jane O'Neil")["ok"], "16 characters is too long")
	assert_true(NewGame.check_name("Jo-Ann O'Day")["ok"], "hyphen, apostrophe and space")
	assert_true(NewGame.check_name("Zoë 2")["ok"], "letters of any script and digits")
	for only_marks: String in ["'", "-", "- -", "'-'"]:
		assert_false(NewGame.check_name(only_marks)["ok"], "a name needs a letter or a number: %s" % only_marks)
	assert_true(NewGame.check_name("A-")["ok"])
	for bad: String in ["{puppy}", "a\nb", "<b>", "Rex!", "x\ty", "[b]hi", "a/b"]:
		assert_false(NewGame.check_name(bad)["ok"], "refused: %s" % bad.c_escape())
		assert_false(String(NewGame.check_name(bad)["reason"]).is_empty(), "a reason is given")


func test_profile_validates_preset_colors_and_name() -> void:
	var db: ContentDB = _db()
	var ng := NewGame.new(db)
	var preset: Dictionary = db.list_presets()[1]
	var palette: Array[Dictionary] = db.get_clothing_palette()
	var top: String = palette[4]["color"]
	var bottom: String = palette[6]["color"]
	var profile := ng.create_profile(preset["id"], top, bottom, " Ana ")
	assert_true(profile != null)
	assert_eq(profile.name, "Ana")
	assert_eq(profile.preset_id, preset["id"])
	assert_eq(profile.top_color, top)
	assert_eq(profile.bottom_color, bottom)
	assert_eq(ng.create_profile(preset["id"], top, bottom, "").name, "Sam", "empty name -> the default")
	assert_true(ng.create_profile("nobody", top, bottom, "Ana") == null, "unknown preset")
	assert_true(ng.create_profile(preset["id"], "#123456", bottom, "Ana") == null, "color outside the palette")
	assert_true(ng.create_profile(preset["id"], top, bottom, "{x}") == null, "bad name")
	assert_eq(ng.get_errors().size(), 3)


func test_the_module_contains_no_random_call() -> void:
	var code: String = ""
	for line: String in FileAccess.get_file_as_string("res://scripts/menus/new_game.gd").split("\n"):
		if not line.strip_edges().begins_with("#"):
			code += line + "\n"
	for banned: String in ["randi", "randf", "RandomNumberGenerator", "randomize", "shuffle", "pick_random"]:
		assert_false(banned in code, "new_game.gd must not use %s (D-014: the picker is injected)" % banned)

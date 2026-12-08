## T7: CreationState, the pure selection logic behind the character and puppy screens.
extends "res://tests/test_case.gd"

const CreationState := preload("res://scripts/menus/creation_state.gd")
const ContentDB := preload("res://scripts/core/content_db.gd")


func _state() -> CreationState:
	return CreationState.new(ContentDB.load_default())


func test_it_starts_on_the_first_preset_with_its_default_clothing_and_the_first_breed_and_fur() -> void:
	var db: ContentDB = ContentDB.load_default()
	var s := CreationState.new(db)
	var preset: Dictionary = db.list_presets()[0]
	assert_eq(s.get_preset()["id"], preset["id"])
	assert_eq(s.get_top_color(), preset["top_color"])
	assert_eq(s.get_bottom_color(), preset["bottom_color"])
	assert_eq(s.get_breed()["id"], db.list_breeds()[0]["id"])
	assert_eq(s.get_fur()["id"], db.list_breeds()[0]["furs"][0]["id"])
	assert_eq(s.get_preset_count(), 4)
	assert_eq(s.get_breed_count(), 3)
	assert_eq(s.get_palette_size(), 8)


func test_every_preset_default_color_is_a_palette_entry() -> void:
	var db: ContentDB = ContentDB.load_default()
	var s := CreationState.new(db)
	for i: int in s.get_preset_count():
		assert_eq(s.get_top_color(), s.get_preset()["top_color"], "preset %d top" % i)
		assert_eq(s.get_bottom_color(), s.get_preset()["bottom_color"], "preset %d bottom" % i)
		s.cycle_preset(1)


func test_changing_the_preset_resets_the_clothing_to_its_defaults() -> void:
	var s := _state()
	s.cycle_top(1)
	s.cycle_top(1)
	s.cycle_bottom(-1)
	s.cycle_preset(1)
	assert_eq(s.get_top_color(), s.get_preset()["top_color"], "reset to the new preset's top")
	assert_eq(s.get_bottom_color(), s.get_preset()["bottom_color"], "reset to the new preset's bottom")


func test_cycling_wraps_in_both_directions() -> void:
	var s := _state()
	var first_preset: String = s.get_preset()["id"]
	s.cycle_preset(-1)
	assert_true(s.get_preset()["id"] != first_preset, "backwards from the first wraps to the last")
	s.cycle_preset(1)
	assert_eq(s.get_preset()["id"], first_preset)
	for i: int in s.get_preset_count():
		s.cycle_preset(1)
	assert_eq(s.get_preset()["id"], first_preset, "a full turn comes back")
	var top: String = s.get_top_color()
	for i: int in s.get_palette_size():
		s.cycle_top(1)
	assert_eq(s.get_top_color(), top, "a full palette turn comes back")
	s.cycle_top(-1)
	s.cycle_top(1)
	assert_eq(s.get_top_color(), top)


func test_changing_the_breed_resets_the_fur_and_the_fur_list_is_that_breeds() -> void:
	var db: ContentDB = ContentDB.load_default()
	var s := CreationState.new(db)
	s.cycle_fur(1)
	assert_eq(s.get_fur()["id"], db.list_breeds()[0]["furs"][1]["id"])
	s.cycle_breed(1)
	assert_eq(s.get_breed()["id"], db.list_breeds()[1]["id"])
	assert_eq(s.get_fur()["id"], db.list_breeds()[1]["furs"][0]["id"], "the fur reset to the new breed's first")
	assert_eq(s.get_furs().size(), 2, "exactly the breed's two furs")
	for fur: Dictionary in s.get_furs():
		assert_true(String(fur["id"]).begins_with(String(s.get_breed()["id"])), "fur %s belongs to the breed" % fur["id"])
	s.cycle_fur(-1)
	assert_eq(s.get_fur()["id"], db.list_breeds()[1]["furs"][1]["id"], "fur wraps backwards")
	s.cycle_breed(-1)
	s.cycle_breed(-1)
	assert_eq(s.get_breed()["id"], db.list_breeds()[2]["id"], "breed wraps backwards")


func test_build_profile_uses_the_current_choices_and_the_typed_name() -> void:
	var s := _state()
	s.cycle_preset(1)
	s.cycle_top(2)
	s.player_name = " Ana "
	var profile := s.build_profile()
	assert_true(profile != null)
	assert_eq(profile.name, "Ana")
	assert_eq(profile.preset_id, s.get_preset()["id"])
	assert_eq(profile.top_color, s.get_top_color())
	assert_eq(profile.bottom_color, s.get_bottom_color())
	s.player_name = ""
	assert_eq(s.build_profile().name, "Sam", "empty name -> the default suggestion")
	s.player_name = "{bad}"
	assert_true(s.build_profile() == null, "a bad name builds nothing")
	assert_eq(s.get_errors().size(), 1)


func test_build_puppy_draws_through_the_picker_exactly_once_per_successful_build() -> void:
	var s := _state()
	var calls: Array = []
	var picker := func(count: int) -> int:
		calls.append(count)
		return 1
	s.cycle_breed(1)
	s.cycle_fur(1)
	s.puppy_name = "Pip"
	var puppy := s.build_puppy(picker)
	assert_true(puppy != null)
	assert_eq(calls, [3], "one draw")
	assert_eq(puppy.breed_id, s.get_breed()["id"])
	assert_eq(puppy.fur_id, s.get_fur()["id"])
	assert_eq(puppy.name, "Pip")
	s.puppy_name = "<x>"
	assert_true(s.build_puppy(picker) == null, "a bad name builds nothing")
	assert_eq(calls, [3], "and draws nothing")
	# Browsing the choices never draws.
	s.cycle_breed(1)
	s.cycle_fur(1)
	assert_eq(calls, [3])


func test_the_state_exposes_no_temperament_and_no_stat() -> void:
	var s := _state()
	var names: Array[String] = []
	for prop: Dictionary in s.get_property_list():
		names.append(String(prop["name"]).to_lower())
	for method: Dictionary in s.get_method_list():
		names.append(String(method["name"]).to_lower())
	for member: String in names:
		if member.begins_with("_") or member in ["script", "refcounted"]:
			continue
		for banned: String in ["temperament", "stress", "bond", "confidence", "energy", "social"]:
			assert_false(banned in member, "CreationState has no `%s` member (found %s)" % [banned, member])

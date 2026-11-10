## T5: shipped Task E content (breeds, temperaments, presets) and ContentDB validation.
## Fixtures with one violation per record live in tests/fixtures/content/.
extends "res://tests/test_case.gd"

const ContentDB := preload("res://scripts/core/content_db.gd")

const FIXTURES: String = "res://tests/fixtures/content/"
const BAD_BREEDS: String = FIXTURES + "invalid_breeds.json"
const BAD_TEMPERAMENTS: String = FIXTURES + "invalid_temperaments.json"
const BAD_PRESETS: String = FIXTURES + "invalid_presets.json"
## Words that would turn temperament flavor into an outcome modifier (spec 01 §2C, 02 §11).
const OUTCOME_WORDS: Array[String] = ["success", "fail", "chance", "modifier", "bonus", "outcome",
	"bond", "confidence", "social_comfort", "stress", "energy", "stat"]


func _ids(records: Array[Dictionary]) -> Array[String]:
	var out: Array[String] = []
	for r in records:
		out.append(r["id"])
	return out


func _assert_unique(ids: Array[String], what: String) -> void:
	var seen: Dictionary = {}
	for id in ids:
		assert_false(seen.has(id), "%s id \"%s\" is unique" % [what, id])
		seen[id] = true


## True if some error message contains every one of `parts`.
func _has_error(errors: PackedStringArray, parts: Array[String]) -> bool:
	for e in errors:
		var all: bool = true
		for p in parts:
			if not e.contains(p):
				all = false
				break
		if all:
			return true
	return false


func _assert_error(errors: PackedStringArray, parts: Array[String]) -> void:
	assert_true(_has_error(errors, parts), "an error mentions %s; errors: %s" % [parts, errors])


func test_default_content_loads_without_errors() -> void:
	var db: ContentDB = ContentDB.load_default()
	assert_eq(db.get_errors(), PackedStringArray(), "shipped content is valid")


func test_breeds_are_retriever_corgi_beagle_with_two_furs_each() -> void:
	var db: ContentDB = ContentDB.load_default()
	var breeds: Array[Dictionary] = db.list_breeds()
	assert_eq(breeds.size(), 3, "three breeds")
	assert_eq(_ids(breeds), ["retriever", "corgi", "beagle"] as Array[String], "file order")
	assert_eq(breeds.map(func(b: Dictionary) -> String: return b["label"]),
		["Retriever", "Corgi", "Beagle"], "labels")
	for breed in breeds:
		# Data-level expectation of the current spec (01 §2B), not a loader limit (D-019).
		assert_eq(breed["furs"].size(), 2, "%s has exactly 2 furs" % breed["id"])


func test_breed_ids_and_fur_ids_are_unique() -> void:
	var db: ContentDB = ContentDB.load_default()
	_assert_unique(_ids(db.list_breeds()), "breed")
	var fur_ids: Array[String] = []
	for breed in db.list_breeds():
		for fur: Dictionary in breed["furs"]:
			fur_ids.append(fur["id"])
	assert_eq(fur_ids.size(), 6, "six furs")
	_assert_unique(fur_ids, "fur")


func test_breeds_and_furs_have_no_behavior_or_stat_keys() -> void:
	var db: ContentDB = ContentDB.load_default()
	for breed in db.list_breeds():
		for key: String in breed:
			assert_has(ContentDB.BREED_KEYS, key, "breed %s key is cosmetic" % breed["id"])
		for fur: Dictionary in breed["furs"]:
			for key: String in fur:
				assert_has(ContentDB.FUR_KEYS, key, "fur %s key is cosmetic" % fur["id"])


func test_get_breed_and_get_fur() -> void:
	var db: ContentDB = ContentDB.load_default()
	var first: Dictionary = db.list_breeds()[0]
	assert_eq(db.get_breed(first["id"]), first, "get_breed matches list_breeds")
	var fur: Dictionary = first["furs"][0]
	var got: Dictionary = db.get_fur(first["id"], fur["id"])
	assert_eq(got, fur, "get_fur returns {id, label, color}")
	assert_true(Color.html_is_valid(got.get("color", "")), "fur color is a hex color")
	assert_eq(db.get_breed("dragon"), {}, "unknown breed")
	assert_eq(db.get_fur("corgi", fur["id"]), {}, "fur of another breed")
	assert_eq(db.get_fur(first["id"], "plaid"), {}, "unknown fur")


func test_temperaments_are_curious_cautious_playful() -> void:
	var db: ContentDB = ContentDB.load_default()
	var temperaments: Array[Dictionary] = db.list_temperaments()
	assert_eq(_ids(temperaments), ["curious", "cautious", "playful"] as Array[String], "three, file order")
	_assert_unique(_ids(temperaments), "temperament")
	for t in temperaments:
		assert_false(str(t.get("label", "")).is_empty(), "%s has a label" % t["id"])
		assert_false(str(t.get("description", "")).is_empty(), "%s has a description" % t["id"])
		assert_true(t.get("flavor") is Dictionary and not t["flavor"].is_empty(), "%s has flavor" % t["id"])
	assert_eq(db.get_temperament("curious"), temperaments[0], "get_temperament")
	assert_eq(db.get_temperament("grumpy"), {}, "unknown temperament")


func test_temperament_flavor_is_provisional_and_has_no_outcome_modifiers() -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(ContentDB.TEMPERAMENTS_PATH))
	assert_eq(data.get("_provisional") if data is Dictionary else null, true, "file marked provisional")
	var db: ContentDB = ContentDB.load_default()
	for t in db.list_temperaments():
		for key: String in t["flavor"]:
			for word in OUTCOME_WORDS:
				assert_false(key.contains(word), "%s flavor key \"%s\" is presentational" % [t["id"], key])


func test_four_presets_and_a_clothing_palette() -> void:
	var db: ContentDB = ContentDB.load_default()
	var presets: Array[Dictionary] = db.list_presets()
	assert_eq(_ids(presets), ["male_light", "male_dark", "female_light", "female_dark"] as Array[String],
		"four presets, file order")
	_assert_unique(_ids(presets), "preset")
	var palette: Array[Dictionary] = db.get_clothing_palette()
	assert_true(palette.size() >= 2, "palette has colors")
	_assert_unique(_ids(palette), "palette")
	var palette_colors: Array = palette.map(func(c: Dictionary) -> String: return c["color"])
	for p in presets:
		assert_has(palette_colors, p["top_color"], "%s top color is in the palette" % p["id"])
		assert_has(palette_colors, p["bottom_color"], "%s bottom color is in the palette" % p["id"])
	assert_eq(db.get_preset("male_light"), presets[0], "get_preset")
	assert_eq(db.get_preset("nobody"), {}, "unknown preset")


func test_getters_return_copies() -> void:
	var db: ContentDB = ContentDB.load_default()
	db.list_breeds()[0]["furs"][0]["color"] = "#000000"
	db.get_breed("retriever")["label"] = "Changed"
	db.get_temperament("curious")["flavor"]["excitement_display"] = 99
	db.list_presets()[0]["label"] = "Changed"
	db.get_clothing_palette()[0]["color"] = "#000000"
	var fresh: ContentDB = ContentDB.load_default()
	assert_eq(db.list_breeds(), fresh.list_breeds(), "breeds unchanged")
	assert_eq(db.list_temperaments(), fresh.list_temperaments(), "temperaments unchanged")
	assert_eq(db.list_presets(), fresh.list_presets(), "presets unchanged")
	assert_eq(db.get_clothing_palette(), fresh.get_clothing_palette(), "palette unchanged")


func test_invalid_breeds_are_reported_and_skipped() -> void:
	var db: ContentDB = ContentDB.load_files(BAD_BREEDS, BAD_TEMPERAMENTS, BAD_PRESETS)
	var errors: PackedStringArray = db.get_errors()
	_assert_error(errors, [BAD_BREEDS, "\"no_label\"", "missing required field \"label\""])
	_assert_error(errors, [BAD_BREEDS, "breeds[2] (id \"good\")", "duplicate id"])
	_assert_error(errors, [BAD_BREEDS, "\"bad_fur_color\"", "not a #rrggbb color"])
	_assert_error(errors, [BAD_BREEDS, "breeds[4]:", "missing required field \"id\""])
	_assert_error(errors, [BAD_BREEDS, "\"dup_fur\"", "duplicate fur id"])
	# Valid records survive. An unknown key only warns (the shipped-data test forbids it).
	assert_eq(_ids(db.list_breeds()), ["good", "extra_key"] as Array[String], "only valid breeds kept")
	assert_eq(db.get_breed("good")["label"], "Good", "first of a duplicate id wins")
	assert_eq(db.get_fur("good", "good_a")["color"], "#112233", "valid fur reachable")


func test_invalid_temperaments_and_presets_are_reported_and_skipped() -> void:
	var db: ContentDB = ContentDB.load_files(BAD_BREEDS, BAD_TEMPERAMENTS, BAD_PRESETS)
	var errors: PackedStringArray = db.get_errors()
	_assert_error(errors, [BAD_TEMPERAMENTS, "\"no_flavor\"", "missing required field \"flavor\""])
	_assert_error(errors, [BAD_TEMPERAMENTS, "\"bad_flavor\"", "\"flavor\" has the wrong type"])
	_assert_error(errors, [BAD_PRESETS, "\"bad_skin\"", "\"skin_color\" = \"#12345\""])
	_assert_error(errors, [BAD_PRESETS, "\"no_bottom\"", "missing required field \"bottom_color\""])
	_assert_error(errors, [BAD_PRESETS, "presets[3] (id \"ok\")", "duplicate id"])
	_assert_error(errors, [BAD_PRESETS, "clothing_palette[1] (id \"blue\")", "not a #rrggbb color"])
	assert_eq(_ids(db.list_temperaments()), ["calm"] as Array[String], "only valid temperaments kept")
	assert_eq(_ids(db.list_presets()), ["ok"] as Array[String], "only valid presets kept")
	assert_eq(_ids(db.get_clothing_palette()), ["navy"] as Array[String], "only valid palette colors kept")


func test_missing_file_is_reported_by_path() -> void:
	var missing: String = FIXTURES + "does_not_exist.json"
	var db: ContentDB = ContentDB.load_files(missing, BAD_TEMPERAMENTS, BAD_PRESETS)
	_assert_error(db.get_errors(), [missing, "file not found"])
	assert_eq(db.list_breeds().size(), 0, "no breeds from a missing file")
	assert_eq(_ids(db.list_temperaments()), ["calm"] as Array[String], "other files still load")

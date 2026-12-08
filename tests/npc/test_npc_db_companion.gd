## npc-m3 T1: the NPC data keys `companion` and `repeat_notice_bubble` (design §3, §5.2), Emma's real
## data, and the D6 guard that her companion equals the encounter data's `dog`.
extends "res://tests/test_case.gd"

const NpcDB := preload("res://scripts/npc/npc_db.gd")
const EncounterDB := preload("res://scripts/encounter/encounter_db.gd")
const ContentDB := preload("res://scripts/core/content_db.gd")

const SRC: String = "bad.json"


func _base() -> Dictionary:
	return {
		"id": "bad", "name": "Bad", "scene": "npc_fixture",
		"route": [{"cell": [1, 1]}, {"cell": [4, 1]}],
	}


func _good_companion() -> Dictionary:
	return {"name": "Rex", "temperament": "playful", "color": "#C8A064"}


func _rejects(d: Dictionary, parts: Array) -> void:
	var db: NpcDB = NpcDB.from_data(d, SRC)
	assert_false(db.has("bad"), "skipped whole (%s)" % [parts])
	assert_eq(db.list_ids(), PackedStringArray(), "nothing half-loaded (%s)" % [parts])
	var found: bool = false
	for e: String in db.get_errors():
		var all: bool = e.contains(SRC) and e.contains("npc 'bad'")
		for p: String in parts:
			all = all and e.contains(p)
		found = found or all
	assert_true(found, "an error names the file, the npc and %s; errors: %s" % [parts, db.get_errors()])


func test_a_valid_companion_is_normalized() -> void:
	var d: Dictionary = _base()
	d["companion"] = _good_companion()
	var db: NpcDB = NpcDB.from_data(d, SRC)
	assert_eq(db.get_errors(), PackedStringArray())
	assert_eq(db.get_def("bad")["companion"], {"name": "Rex", "temperament": "playful", "color": "#c8a064"},
			"the colour is lower-cased")


func test_a_def_without_a_companion_has_no_key_and_empty_bubble() -> void:
	var db: NpcDB = NpcDB.from_data(_base(), SRC)
	var def: Dictionary = db.get_def("bad")
	assert_false(def.has("companion"))
	assert_eq(def["repeat_notice_bubble"], "")


func test_companion_must_be_an_object() -> void:
	var d: Dictionary = _base()
	d["companion"] = "Cooper"
	_rejects(d, ["companion must be an object"])


func test_each_bad_companion_field_skips_the_npc() -> void:
	var cases: Array = [
		["name", "", "companion: name must be a non-empty string"],
		["name", 5, "companion: name must be a non-empty string"],
		["temperament", "Playful", "companion: temperament must be a snake_case string"],
		["temperament", "", "companion: temperament must be a snake_case string"],
		["temperament", 3, "companion: temperament must be a snake_case string"],
		["color", "red", "companion: color must be"],
		["color", "#12345", "companion: color must be"],
		["color", 7, "companion: color must be"],
	]
	for c: Array in cases:
		var d: Dictionary = _base()
		var companion: Dictionary = _good_companion()
		companion[c[0]] = c[1]
		d["companion"] = companion
		_rejects(d, [c[2]])


func test_missing_companion_fields_and_unknown_keys() -> void:
	for key: String in ["name", "temperament", "color"]:
		var d: Dictionary = _base()
		var companion: Dictionary = _good_companion()
		companion.erase(key)
		d["companion"] = companion
		_rejects(d, ["companion: %s" % key])
	var extra: Dictionary = _base()
	var with_extra: Dictionary = _good_companion()
	with_extra["breed"] = "retriever"
	extra["companion"] = with_extra
	_rejects(extra, ["companion: unknown key \"breed\""])


func test_comment_keys_inside_a_companion_are_ignored() -> void:
	var d: Dictionary = _base()
	var companion: Dictionary = _good_companion()
	companion["_note"] = "a comment"
	d["companion"] = companion
	assert_eq(NpcDB.from_data(d, SRC).get_errors(), PackedStringArray())


func test_repeat_notice_bubble_is_a_string() -> void:
	var d: Dictionary = _base()
	d["repeat_notice_bubble"] = "Hi!"
	assert_eq(NpcDB.from_data(d, SRC).get_def("bad")["repeat_notice_bubble"], "Hi!")
	var bad: Dictionary = _base()
	bad["repeat_notice_bubble"] = 5
	_rejects(bad, ["repeat_notice_bubble must be a string"])


func test_emma_has_cooper_and_the_repeat_bubble() -> void:
	var db: NpcDB = NpcDB.load_default()
	assert_eq(db.get_errors(), PackedStringArray())
	var emma: Dictionary = db.get_def("emma")
	assert_eq(emma["companion"], {"name": "Cooper", "temperament": "playful", "color": "#c8a064"})
	assert_eq(emma["repeat_notice_bubble"], "Hi again!")


func test_emmas_companion_equals_the_encounter_data_dog() -> void:
	var emma: Dictionary = NpcDB.load_default().get_def("emma")
	var encounter: EncounterDB = EncounterDB.load_default()
	assert_eq(encounter.get_errors(), PackedStringArray())
	assert_eq(emma["companion"], encounter.get_dog(), "the two copies of Cooper's body cannot drift (D6)")
	assert_eq(emma["id"], encounter.get_npc_id())


func test_emmas_companion_temperament_is_a_real_temperament() -> void:
	var emma: Dictionary = NpcDB.load_default().get_def("emma")
	var content: ContentDB = ContentDB.load_default()
	assert_false(content.get_temperament(emma["companion"]["temperament"]).is_empty(),
			"temperaments.json has %s" % emma["companion"]["temperament"])


func test_the_dialogue_subfolder_is_not_read_as_npc_data() -> void:
	# data/npcs/dialogue/ holds the NPC lines (and npc-m4 adds data/npcs/petting/); NpcDB.load_default lists only the top level.
	var db: NpcDB = NpcDB.load_default()
	assert_eq(db.list_ids(), PackedStringArray(["emma", "mrs_wilson"]), "Emma and (npc-m4) Mrs. Wilson")
	assert_eq(db.get_errors(), PackedStringArray())

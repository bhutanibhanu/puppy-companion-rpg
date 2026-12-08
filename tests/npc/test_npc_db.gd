## npc-m1 T2: NpcDB loading and validation (D-027) and route resolution (A-015, owner
## clarification 2 on plan approval). File-level cases use fixtures in tests/fixtures/npc/.
## Per-NPC error cases use from_data with source "bad.json": each breaks one thing in an
## otherwise valid NPC "bad" and checks that the message names the file and the NPC and that
## "bad" is skipped. Route cases resolve against the fixture world (a real world_map.gd scene)
## on a marker-contract map or a graybox map, plus a stub world for marker cells that an ASCII
## map can't express (a waypoint marker sharing a door / spawn cell).
extends "res://tests/test_case.gd"

const NpcDB := preload("res://scripts/npc/npc_db.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const AsciiMap := preload("res://scripts/world/ascii_map.gd")
const FixtureWorld := preload("res://tests/fixtures/npc/fixture_world.tscn")
const NeighborhoodScene := preload("res://scenes/world/neighborhood.tscn")

const FIXTURES: String = "res://tests/fixtures/npc/"
const CONTRACT_MAP: String = FIXTURES + "maps/contract_map.json"
const GRAYBOX_MAP: String = FIXTURES + "maps/graybox_map.json"
const NEIGHBORHOOD_MAP: String = "res://data/maps/neighborhood.json"
const SRC: String = "bad.json"


## A world root without a map: markers and a grid given directly.
class StubWorld extends Node:
	var markers: Dictionary = {}
	var grid: RefCounted = null

	func get_markers() -> Dictionary:
		return markers.duplicate(true)

	func get_grid() -> RefCounted:
		return grid


# --- Helpers ---

func _has_error(errors: PackedStringArray, parts: Array) -> bool:
	for e in errors:
		var all: bool = true
		for p: String in parts:
			if not e.contains(p):
				all = false
				break
		if all:
			return true
	return false


func _assert_error(errors: PackedStringArray, parts: Array, msg: String = "") -> void:
	assert_true(_has_error(errors, parts), "%san error mentions %s; errors: %s" % [
		"" if msg.is_empty() else msg + ": ", parts, errors])


## A valid NPC "bad" that each error case breaks in exactly one place.
func _base() -> Dictionary:
	return {
		"id": "bad",
		"name": "Bad",
		"scene": "npc_fixture",
		"route": [
			{"marker": "waypoint:a", "cell": [1, 1]},
			{"cell": [4, 1], "wait_s": 1.0, "activity": "sit", "face": "down"},
		],
		"routine": {"notice_radius": 2},
	}


## Loads `d` as "bad.json" and checks it was rejected with an error naming the file, the NPC
## location `loc` and every one of `parts`.
func _rejects(d: Dictionary, parts: Array, loc: String = "npc 'bad'") -> void:
	var db: NpcDB = NpcDB.from_data(d, SRC)
	assert_false(db.has("bad"), "the broken NPC is skipped (%s)" % [parts])
	assert_eq(db.list_ids(), PackedStringArray(), "nothing half-loaded (%s)" % [parts])
	_assert_error(db.get_errors(), [SRC, loc] + parts)


func _world(map_path: String = CONTRACT_MAP) -> Node:
	var world: Node = FixtureWorld.instantiate()
	world.set("map_path", map_path)
	return world


## A def with the given raw waypoints, normalized through the loader (so it has loader shape).
func _def(route: Array) -> Dictionary:
	var db: NpcDB = NpcDB.from_data({"id": "walker", "name": "W", "scene": "npc_fixture",
			"route": route}, "<route>")
	assert_eq(db.get_errors(), PackedStringArray(), "the route fixture loads")
	return db.get_def("walker")


func _cells(waypoints: Array) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for wp: Dictionary in waypoints:
		out.append(wp["cell"])
	return out


func _sources(waypoints: Array) -> Array[String]:
	var out: Array[String] = []
	for wp: Dictionary in waypoints:
		out.append(wp["source"])
	return out


# --- Loading: real data ---

func test_emma_loads_with_zero_errors() -> void:
	var db: NpcDB = NpcDB.load_default()
	assert_eq(db.get_errors(), PackedStringArray())
	assert_eq(db.list_ids(), PackedStringArray(["emma", "mrs_wilson"]), "Emma and (npc-m4) Mrs. Wilson")
	var emma: Dictionary = db.get_def("emma")
	assert_eq(emma["name"], "Emma")
	assert_eq(emma["scene"], "neighborhood")
	assert_eq(emma["color"], "#c0607a")
	assert_eq(emma["dialogue_id"], "npc.emma")
	assert_eq(emma["lines"], ["Oh, hello there! Cooper and I are just out for a walk."] as Array[String])
	assert_eq(emma["notice_bubble"], "Aww, is that your puppy? He's adorable!")
	assert_eq(emma["route"].size(), 8)
	# Markers only: the graybox cell fallbacks were dropped once world-m1's markers merged (A-015).
	assert_eq(emma["route"][0], {"marker": "waypoint:park_bench", "cell": WorldGrid.NO_CELL,
			"wait_s": 4.0, "activity": "sit", "face": "down"})
	assert_eq(emma["route"][1], {"marker": "waypoint:path_loop_2", "cell": WorldGrid.NO_CELL,
			"wait_s": 0.0, "activity": "idle", "face": ""})
	assert_eq(emma["route"][5]["marker"], "waypoint:park_entrance")
	assert_eq(emma["route"][5]["activity"], "look_around")
	assert_eq(emma["route"][7]["marker"], "waypoint:sidewalk_east", "npc-m5: her last stop is on the east sidewalk")
	for wp: Dictionary in emma["route"]:
		assert_eq(wp["cell"], WorldGrid.NO_CELL, "no fallback cell on %s" % wp["marker"])
	assert_eq(emma["routine"], {"notice_radius": 2, "notice_max_s": 6.0, "cooldown_s": 8.0,
			"resume_delay_s": 0.5, "blocked_retry_s": 0.5, "blocked_retries": 2, "blocked_replans": 2})
	assert_eq(db.get_source("emma"), "res://data/npcs/emma.json")
	assert_eq(db.list_for_scene("neighborhood").size(), 2, "Emma and Mrs. Wilson")
	assert_eq(db.list_for_scene("house").size(), 0)


## world-m1's neighborhood is a marker-contract map (D-035): every marker Emma names exists with
## exactly one walkable cell that is not a door or spawn cell (the cells in the world lane notes).
func test_emma_markers_are_single_walkable_cells_on_the_real_neighborhood_map() -> void:
	var map: AsciiMap = AsciiMap.load_file(NEIGHBORHOOD_MAP)
	assert_eq(map.get_errors(), PackedStringArray())
	var reserved: Dictionary = {}
	for name: String in map.get_markers():
		if name.begins_with("door:") or name.begins_with("spawn:"):
			for cell: Vector2i in map.get_marker_cells(name):
				reserved[cell] = true
	var emma: Dictionary = NpcDB.load_default().get_def("emma")
	for wp: Dictionary in emma["route"]:
		var cells: Array[Vector2i] = map.get_marker_cells(wp["marker"])
		assert_eq(cells.size(), 1, "%s has one cell" % wp["marker"])
		if cells.size() != 1:
			continue
		assert_true(map.is_walkable(cells[0]), "%s %s is walkable" % [wp["marker"], cells[0]])
		assert_false(reserved.has(cells[0]), "%s is not a door or spawn cell" % wp["marker"])


func test_emma_resolves_on_the_real_neighborhood_by_markers() -> void:
	var world: Node = NeighborhoodScene.instantiate()
	var emma: Dictionary = NpcDB.load_default().get_def("emma")
	var result: Dictionary = NpcDB.resolve_route(emma, world)
	assert_eq(result["errors"], PackedStringArray())
	assert_eq(result["ok"], true)
	assert_eq(result["waypoints"].size(), 8)
	assert_eq(_sources(result["waypoints"]), ["marker", "marker", "marker", "marker", "marker", "marker", "marker",
			"marker"] as Array[String])
	# npc-m5 (D-190), the south side: bench, loop NE, SE, SW, NW (clockwise), park entrance, sidewalk, east sidewalk
	assert_eq(_cells(result["waypoints"]), [Vector2i(14, 16), Vector2i(19, 16), Vector2i(19, 23), Vector2i(4, 23),
			Vector2i(4, 16), Vector2i(10, 14), Vector2i(12, 12), Vector2i(25, 12)] as Array[Vector2i])
	world.free()


# --- Loading: files and directories ---

func test_load_dir_loads_valid_files_sorted_and_ignores_other_names() -> void:
	var db: NpcDB = NpcDB.load_dir(FIXTURES + "good")
	assert_eq(db.get_errors(), PackedStringArray())
	assert_eq(db.list_ids(), PackedStringArray(["alice", "bob"]))
	assert_eq(db.get_source("alice"), FIXTURES + "good/alice.json")
	var alice: Dictionary = db.get_def("alice")
	assert_eq(alice["color"], "#112233")
	assert_eq(alice["lines"], ["Hello.", "Nice day."] as Array[String])
	assert_eq(alice["route"][0], {"marker": "waypoint:a", "cell": Vector2i(1, 1), "wait_s": 2.5,
			"activity": "sit", "face": "down"}, "comment keys dropped")
	assert_eq(alice["route"][2], {"marker": "", "cell": Vector2i(8, 5), "wait_s": 0.0,
			"activity": "stand", "face": "left"})
	assert_eq(alice["routine"], {"notice_radius": 3, "notice_max_s": 5.0, "cooldown_s": 7.5,
			"resume_delay_s": 0.25, "blocked_retry_s": 1.0, "blocked_retries": 2,
			"blocked_replans": 2}, "blocked_replans is not in the file: default")
	assert_false(alice.has("_note"))


func test_defaults_are_filled_in() -> void:
	var db: NpcDB = NpcDB.load_dir(FIXTURES + "good")
	var bob: Dictionary = db.get_def("bob")
	assert_eq(bob["color"], NpcDB.DEFAULT_COLOR)
	assert_eq(bob["dialogue_id"], "")
	assert_eq(bob["lines"], [] as Array[String])
	assert_eq(bob["notice_bubble"], "")
	assert_eq(bob["routine"], NpcDB.ROUTINE_DEFAULTS)
	assert_eq(bob["route"][0], {"marker": "", "cell": Vector2i(1, 1), "wait_s": 0.0,
			"activity": "idle", "face": ""})
	assert_eq(bob["route"][1], {"marker": "waypoint:b", "cell": WorldGrid.NO_CELL, "wait_s": 0.0,
			"activity": "idle", "face": ""})


func test_partial_routine_keeps_defaults_for_missing_keys() -> void:
	var d: Dictionary = _base()
	d["routine"] = {"cooldown_s": 3}
	var db: NpcDB = NpcDB.from_data(d, SRC)
	assert_eq(db.get_errors(), PackedStringArray())
	var expected: Dictionary = NpcDB.ROUTINE_DEFAULTS.duplicate(true)
	expected["cooldown_s"] = 3.0
	assert_eq(db.get_def("bad")["routine"], expected)


func test_routine_defaults_are_the_a016_tuning() -> void:
	assert_eq(NpcDB.ROUTINE_DEFAULTS, {"notice_radius": 2, "notice_max_s": 6.0, "cooldown_s": 8.0,
			"resume_delay_s": 0.5, "blocked_retry_s": 0.5, "blocked_retries": 2, "blocked_replans": 2})
	assert_true(NpcDB.ROUTINE_DEFAULTS["blocked_retries"] is int)
	assert_true(NpcDB.ROUTINE_DEFAULTS["blocked_replans"] is int)


func test_blocked_replans_loads_as_an_int() -> void:
	for value: Variant in [1, 3, 5.0]:
		var d: Dictionary = _base()
		d["routine"] = {"blocked_replans": value}
		var db: NpcDB = NpcDB.from_data(d, SRC)
		assert_eq(db.get_errors(), PackedStringArray(), str(value))
		var routine: Dictionary = db.get_def("bad")["routine"]
		assert_eq(routine["blocked_replans"], int(value), str(value))
		assert_true(routine["blocked_replans"] is int, "%s normalizes to an int" % [value])
		assert_eq(routine["blocked_retries"], 2, "the other keys keep their defaults")


# --- step_time_s (npc-m2 T8, design §7) ---

func test_step_time_defaults_to_the_grid_movers_pace() -> void:
	assert_eq(NpcDB.DEFAULT_STEP_TIME_S, 0.15)
	assert_eq(NpcDB.MAX_STEP_TIME_S, 2.0)
	var db: NpcDB = NpcDB.from_data(_base(), SRC)
	assert_eq(db.get_errors(), PackedStringArray())
	var def: Dictionary = db.get_def("bad")
	assert_true(def.has("step_time_s"), "always present")
	assert_eq(def["step_time_s"], 0.15)
	assert_true(def["step_time_s"] is float)
	assert_eq(def["routine"], {"notice_radius": 2, "notice_max_s": 6.0, "cooldown_s": 8.0,
			"resume_delay_s": 0.5, "blocked_retry_s": 0.5, "blocked_retries": 2, "blocked_replans": 2},
			"a def without the key is unchanged elsewhere")
	assert_eq(def["color"], NpcDB.DEFAULT_COLOR)
	assert_eq(def["route"].size(), 2)
	assert_eq(NpcDB.load_dir(FIXTURES + "good").get_def("bob")["step_time_s"], 0.15)


func test_step_time_accepts_numbers_in_range() -> void:
	var cases: Array = [[0.30, 0.30], [0.25, 0.25], [1, 1.0], [1.0, 1.0], [2, 2.0], [2.0, 2.0],
			[0.001, 0.001]]
	for c: Array in cases:
		var d: Dictionary = _base()
		d["step_time_s"] = c[0]
		var db: NpcDB = NpcDB.from_data(d, SRC)
		assert_eq(db.get_errors(), PackedStringArray(), "%s loads" % [c[0]])
		var got: Variant = db.get_def("bad")["step_time_s"]
		assert_eq(got, c[1], "%s" % [c[0]])
		assert_true(got is float, "%s normalizes to a float" % [c[0]])


func test_step_time_bad_values_skip_the_whole_npc_and_name_the_key() -> void:
	var cases: Array = [0, 0.0, -0.3, -1, 2.001, 5, "0.3", true, false, null, [0.3]]
	for value: Variant in cases:
		var d: Dictionary = _base()
		d["step_time_s"] = value
		_rejects(d, ["step_time_s must be a number > 0 and <= 2.0"])


func test_step_time_bad_value_in_one_file_does_not_stop_another_file_loading() -> void:
	var bad_path: String = "user://npc_m2_t8_bad.json"
	var f := FileAccess.open(bad_path, FileAccess.WRITE)
	assert_true(f != null, "the scratch file opens")
	if f == null:
		return
	f.store_string(JSON.stringify({"id": "npc_m2_t8_bad", "name": "Bad", "scene": "s",
			"route": [{"cell": [1, 1]}, {"cell": [2, 1]}], "step_time_s": "0.3"}))
	f.close()
	var db: NpcDB = NpcDB.load_files(PackedStringArray([bad_path, FIXTURES + "good/alice.json"]))
	DirAccess.remove_absolute(bad_path)
	assert_eq(db.list_ids(), PackedStringArray(["alice"]), "only the broken NPC is skipped")
	assert_false(db.has("npc_m2_t8_bad"))
	_assert_error(db.get_errors(), [bad_path, "npc 'npc_m2_t8_bad'", "step_time_s"])
	assert_eq(db.get_errors().size(), 1)
	assert_eq(db.get_def("alice")["step_time_s"], 0.15)


func test_step_time_shipped_emma_loads_clean_with_a_positive_float() -> void:
	var db: NpcDB = NpcDB.load_default()
	assert_eq(db.get_errors(), PackedStringArray())
	var step: Variant = db.get_def("emma")["step_time_s"]
	assert_true(step is float)
	assert_true(step > 0.0 and step <= NpcDB.MAX_STEP_TIME_S)


func test_list_for_scene_and_queries() -> void:
	var db: NpcDB = NpcDB.load_dir(FIXTURES + "good")
	var here: Array[Dictionary] = db.list_for_scene("npc_fixture")
	assert_eq(here.size(), 1)
	assert_eq(here[0]["id"], "alice")
	assert_eq(db.list_for_scene("elsewhere")[0]["id"], "bob")
	assert_eq(db.list_for_scene("nowhere"), [] as Array[Dictionary])
	assert_true(db.has("bob"))
	assert_false(db.has("carol"))
	assert_eq(db.get_def("carol"), {})
	assert_eq(db.get_source("carol"), "")


func test_get_def_returns_a_copy() -> void:
	var db: NpcDB = NpcDB.load_dir(FIXTURES + "good")
	var alice: Dictionary = db.get_def("alice")
	alice["name"] = "Changed"
	alice["route"][0]["wait_s"] = 99.0
	alice["routine"]["notice_radius"] = 99
	var again: Dictionary = db.get_def("alice")
	assert_eq(again["name"], "Alice")
	assert_eq(again["route"][0]["wait_s"], 2.5)
	assert_eq(again["routine"]["notice_radius"], 3)


func test_bad_files_are_reported_and_the_valid_one_still_loads() -> void:
	var db: NpcDB = NpcDB.load_dir(FIXTURES + "bad")
	var errors: PackedStringArray = db.get_errors()
	assert_eq(db.list_ids(), PackedStringArray(["40_ok"]))
	_assert_error(errors, ["10_bad_json.json", "invalid JSON"])
	_assert_error(errors, ["20_root_array.json", "not a JSON object"])
	_assert_error(errors, ["30_mismatch.json", "npc 'someone_else'", "must match the file name \"30_mismatch\""])
	assert_eq(errors.size(), 3, "one error per broken file: %s" % errors)


func test_missing_dir_and_missing_file_are_errors() -> void:
	var missing_dir: NpcDB = NpcDB.load_dir(FIXTURES + "no_such_dir")
	_assert_error(missing_dir.get_errors(), ["no_such_dir", "directory not found"])
	assert_eq(missing_dir.list_ids(), PackedStringArray())
	var missing_file: NpcDB = NpcDB.load_files(PackedStringArray([FIXTURES + "nope.json",
			FIXTURES + "good/bob.json"]))
	_assert_error(missing_file.get_errors(), ["nope.json", "file not found"])
	assert_eq(missing_file.list_ids(), PackedStringArray(["bob"]))


func test_duplicate_id_keeps_the_first_file() -> void:
	var a: String = FIXTURES + "dup/a/twin.json"
	var b: String = FIXTURES + "dup/b/twin.json"
	var db: NpcDB = NpcDB.load_files(PackedStringArray([a, b]))
	assert_eq(db.list_ids(), PackedStringArray(["twin"]))
	assert_eq(db.get_def("twin")["name"], "Twin A")
	assert_eq(db.get_source("twin"), a)
	_assert_error(db.get_errors(), [b, "npc 'twin'", "duplicate id", a])
	assert_eq(db.get_errors().size(), 1)


func test_from_data_without_a_file_name_skips_the_name_check() -> void:
	var d: Dictionary = _base()
	d["id"] = "anything"
	var db: NpcDB = NpcDB.from_data(d)
	assert_eq(db.get_errors(), PackedStringArray())
	assert_true(db.has("anything"))


func test_comment_keys_are_ignored_everywhere() -> void:
	var d: Dictionary = _base()
	d["_note"] = "top"
	d["route"][0]["_c"] = "waypoint"
	d["routine"]["_c"] = "routine"
	var db: NpcDB = NpcDB.from_data(d, SRC)
	assert_eq(db.get_errors(), PackedStringArray())
	assert_true(db.has("bad"))


func test_wait_s_zero_is_allowed() -> void:
	var d: Dictionary = _base()
	d["route"][0]["wait_s"] = 0
	var db: NpcDB = NpcDB.from_data(d, SRC)
	assert_eq(db.get_errors(), PackedStringArray())
	assert_eq(db.get_def("bad")["route"][0]["wait_s"], 0.0)


func test_root_not_an_object_is_an_error() -> void:
	var db: NpcDB = NpcDB.from_data([1, 2], SRC)
	_assert_error(db.get_errors(), [SRC, "not a JSON object"])
	assert_eq(db.list_ids(), PackedStringArray())


# --- Per-NPC validation errors ---

func test_missing_or_bad_id() -> void:
	var d: Dictionary = _base()
	d.erase("id")
	_rejects(d, ["missing \"id\""], "npc bad.json")
	d = _base()
	d["id"] = 5
	_rejects(d, ["id must be a non-empty string"], "npc bad.json")
	d = _base()
	d["id"] = "  "
	_rejects(d, ["id must be a non-empty string"], "npc bad.json")


func test_id_must_match_the_file_name() -> void:
	var d: Dictionary = _base()
	d["id"] = "other"
	var db: NpcDB = NpcDB.from_data(d, "res://somewhere/bad.json")
	assert_false(db.has("other"))
	_assert_error(db.get_errors(), ["bad.json", "npc 'other'", "must match the file name \"bad\""])


func test_missing_required_keys() -> void:
	for key: String in ["name", "scene", "route"]:
		var d: Dictionary = _base()
		d.erase(key)
		_rejects(d, ["missing \"%s\"" % key])


func test_wrong_types_for_top_level_keys() -> void:
	var cases: Array = [
		["name", 5, "name must be a non-empty string"],
		["scene", "", "scene must be a non-empty string"],
		["dialogue_id", 5, "dialogue_id must be a string"],
		["notice_bubble", ["x"], "notice_bubble must be a string"],
		["lines", "hi", "lines must be a list of strings"],
		["lines", ["ok", ""], "lines[1] must be a non-empty string"],
		["lines", [3], "lines[0] must be a non-empty string"],
		["route", {"a": 1}, "route must be a list of waypoints"],
		["routine", [1], "routine must be an object"],
	]
	for c: Array in cases:
		var d: Dictionary = _base()
		d[c[0]] = c[1]
		_rejects(d, [c[2]])


func test_color_must_be_hex() -> void:
	for bad: Variant in ["red", "#12345", "#1234567", "#gg0000", 5, "c0607a"]:
		var d: Dictionary = _base()
		d["color"] = bad
		_rejects(d, ["color must be \"#rrggbb\""])
	var ok: Dictionary = _base()
	ok["color"] = "#ABCdef"
	assert_eq(NpcDB.from_data(ok, SRC).get_def("bad")["color"], "#abcdef", "normalized to lower case")


func test_unknown_keys_at_each_level() -> void:
	var d: Dictionary = _base()
	d["colour"] = "#ffffff"
	_rejects(d, ["unknown key \"colour\""])
	d = _base()
	d["routine"]["notice_radiuss"] = 2
	_rejects(d, ["routine: unknown key \"notice_radiuss\""])
	d = _base()
	d["route"][1]["wait"] = 1.0
	_rejects(d, ["route[1]: unknown key \"wait\""])


func test_unknown_activity_and_face() -> void:
	var d: Dictionary = _base()
	d["route"][1]["activity"] = "dance"
	_rejects(d, ["route[1]: unknown activity \"dance\""])
	d = _base()
	d["route"][1]["face"] = "north"
	_rejects(d, ["route[1]: unknown face \"north\""])
	d = _base()
	d["route"][1]["face"] = ""
	_rejects(d, ["route[1]: unknown face \"\""])
	for activity: String in NpcDB.ACTIVITIES:
		var ok: Dictionary = _base()
		ok["route"][1]["activity"] = activity
		assert_eq(NpcDB.from_data(ok, SRC).get_errors(), PackedStringArray(), activity)


func test_non_positive_routine_values() -> void:
	var cases: Array = [
		["notice_radius", 0, "routine.notice_radius must be an integer >= 1"],
		["notice_radius", 1.5, "routine.notice_radius must be an integer >= 1"],
		["blocked_retries", 0, "routine.blocked_retries must be an integer >= 1"],
		["blocked_retries", -2, "routine.blocked_retries must be an integer >= 1"],
		["blocked_replans", 0, "routine.blocked_replans must be an integer >= 1"],
		["blocked_replans", -1, "routine.blocked_replans must be an integer >= 1"],
		["blocked_replans", 1.5, "routine.blocked_replans must be an integer >= 1"],
		["blocked_replans", "2", "routine.blocked_replans must be an integer >= 1"],
		["blocked_replans", true, "routine.blocked_replans must be an integer >= 1"],
		["blocked_replans", null, "routine.blocked_replans must be an integer >= 1"],
		["notice_max_s", 0, "routine.notice_max_s must be a number > 0"],
		["cooldown_s", 0.0, "routine.cooldown_s must be a number > 0"],
		["resume_delay_s", -1, "routine.resume_delay_s must be a number > 0"],
		["blocked_retry_s", "x", "routine.blocked_retry_s must be a number > 0"],
		["blocked_retry_s", true, "routine.blocked_retry_s must be a number > 0"],
	]
	for c: Array in cases:
		var d: Dictionary = _base()
		d["routine"][c[0]] = c[1]
		_rejects(d, [c[2]])


func test_negative_or_non_number_wait() -> void:
	for bad: Variant in [-0.5, "1", null]:
		var d: Dictionary = _base()
		d["route"][1]["wait_s"] = bad
		_rejects(d, ["route[1]: wait_s must be a number >= 0"])


func test_route_too_short() -> void:
	var d: Dictionary = _base()
	d["route"] = [{"cell": [1, 1]}]
	_rejects(d, ["route has 1 waypoint(s), needs at least 2"])
	d = _base()
	d["route"] = []
	_rejects(d, ["route has 0 waypoint(s), needs at least 2"])


func test_waypoint_shape_errors() -> void:
	var d: Dictionary = _base()
	d["route"][1] = {"wait_s": 1.0}
	_rejects(d, ["route[1]: needs a \"marker\" or a \"cell\""])
	d = _base()
	d["route"][1] = "waypoint:a"
	_rejects(d, ["route[1]: is not an object"])
	d = _base()
	d["route"][0]["marker"] = ""
	_rejects(d, ["route[0]: marker must be a non-empty string"])
	for bad: Variant in [[1], [1, "2"], [1.5, 2], "1,2", [1, 2, 3], {"x": 1, "y": 2}]:
		d = _base()
		d["route"][1]["cell"] = bad
		_rejects(d, ["route[1]: cell must be [x, y] with two integers"])


func test_every_problem_in_one_npc_is_reported() -> void:
	var d: Dictionary = _base()
	d["color"] = "nope"
	d["route"][1]["activity"] = "dance"
	d["routine"]["cooldown_s"] = 0
	var db: NpcDB = NpcDB.from_data(d, SRC)
	assert_eq(db.get_errors().size(), 3, "%s" % db.get_errors())


# --- Route resolution: marker-contract map ---

func test_contract_map_uses_markers_first() -> void:
	var world: Node = _world(CONTRACT_MAP)
	var def: Dictionary = _def([
		{"marker": "waypoint:a", "cell": [5, 5], "wait_s": 1.0, "activity": "sit"},
		{"marker": "waypoint:b"},
		{"marker": "waypoint:se", "cell": [1, 5]},
	])
	var result: Dictionary = NpcDB.resolve_route(def, world)
	assert_eq(result["errors"], PackedStringArray())
	assert_eq(result["ok"], true)
	assert_eq(_cells(result["waypoints"]), [Vector2i(1, 1), Vector2i(4, 1), Vector2i(8, 5)] as Array[Vector2i],
			"the marker's cell, never the waypoint's own cell")
	assert_eq(_sources(result["waypoints"]), ["marker", "marker", "marker"] as Array[String])
	assert_eq(result["waypoints"][0], {"marker": "waypoint:a", "cell": Vector2i(1, 1), "wait_s": 1.0,
			"activity": "sit", "face": "", "source": "marker"}, "a copy of the def waypoint")
	world.free()


func test_contract_map_cell_only_waypoint_is_an_error_and_dropped() -> void:
	# (8, 5) is waypoint:se's own cell: a matching cell still needs the marker named.
	var world: Node = _world(CONTRACT_MAP)
	var def: Dictionary = _def([
		{"marker": "waypoint:a"},
		{"marker": "waypoint:b"},
		{"cell": [8, 5], "wait_s": 1.0},
		{"marker": "waypoint:c"},
	])
	var result: Dictionary = NpcDB.resolve_route(def, world)
	assert_eq(result["ok"], true)
	assert_eq(_cells(result["waypoints"]), [Vector2i(1, 1), Vector2i(4, 1), Vector2i(8, 1)] as Array[Vector2i])
	assert_eq(_sources(result["waypoints"]), ["marker", "marker", "marker"] as Array[String])
	assert_eq(result["errors"].size(), 1)
	_assert_error(result["errors"], ["npc 'walker'", "waypoint 2", "cell (8, 5)", "has no marker",
			"waypoint marker contract", "explicit cells are not accepted", "waypoint dropped"])
	world.free()


func test_contract_map_missing_marker_is_an_error_with_no_fallback() -> void:
	var world: Node = _world(CONTRACT_MAP)
	var def: Dictionary = _def([
		{"marker": "waypoint:a"},
		{"marker": "waypoint:nope", "cell": [5, 5]},
		{"marker": "waypoint:c"},
	])
	var result: Dictionary = NpcDB.resolve_route(def, world)
	assert_eq(result["ok"], true)
	assert_eq(_cells(result["waypoints"]), [Vector2i(1, 1), Vector2i(8, 1)] as Array[Vector2i])
	assert_eq(result["errors"].size(), 1)
	_assert_error(result["errors"], ["npc 'walker'", "waypoint 1", "waypoint:nope", "not on this map", "dropped"])
	world.free()


func test_contract_map_multi_cell_marker_is_an_error() -> void:
	var world: Node = _world(CONTRACT_MAP)
	var def: Dictionary = _def([{"marker": "waypoint:multi", "cell": [5, 5]}, {"marker": "waypoint:a"},
			{"marker": "waypoint:b"}])
	var result: Dictionary = NpcDB.resolve_route(def, world)
	assert_eq(_cells(result["waypoints"]), [Vector2i(1, 1), Vector2i(4, 1)] as Array[Vector2i])
	_assert_error(result["errors"], ["npc 'walker'", "waypoint 0", "waypoint:multi", "2 cells, expected exactly 1"])
	assert_eq(result["errors"].size(), 1)
	world.free()


func test_contract_map_marker_on_a_solid_cell_is_an_error() -> void:
	var world: Node = _world(CONTRACT_MAP)
	var def: Dictionary = _def([{"marker": "waypoint:a"}, {"marker": "waypoint:on_wall", "cell": [5, 5]},
			{"marker": "waypoint:b"}])
	var result: Dictionary = NpcDB.resolve_route(def, world)
	assert_eq(_cells(result["waypoints"]), [Vector2i(1, 1), Vector2i(4, 1)] as Array[Vector2i])
	_assert_error(result["errors"], ["waypoint 1", "waypoint:on_wall", "marker cell (2, 2) is solid"])
	world.free()


func test_contract_map_rejects_every_cell_only_waypoint() -> void:
	# A plain floor cell, the door, the spawn, a wall and an out-of-bounds cell: each is rejected
	# for having no marker, before any cell check (the graybox tests cover those checks).
	var world: Node = _world(CONTRACT_MAP)
	var def: Dictionary = _def([
		{"marker": "waypoint:a"},
		{"cell": [5, 5]},
		{"cell": [6, 3]},
		{"cell": [7, 4]},
		{"cell": [0, 0]},
		{"cell": [40, 2]},
		{"marker": "waypoint:b"},
	])
	var result: Dictionary = NpcDB.resolve_route(def, world)
	assert_eq(result["ok"], true)
	assert_eq(_cells(result["waypoints"]), [Vector2i(1, 1), Vector2i(4, 1)] as Array[Vector2i])
	var errors: PackedStringArray = result["errors"]
	var dropped: Array = [[1, "(5, 5)"], [2, "(6, 3)"], [3, "(7, 4)"], [4, "(0, 0)"], [5, "(40, 2)"]]
	for c: Array in dropped:
		_assert_error(errors, ["npc 'walker'", "waypoint %d" % c[0], "cell %s has no marker" % c[1],
				"waypoint marker contract", "waypoint dropped"])
	assert_eq(errors.size(), 5)
	for e: String in errors:
		assert_false(e.contains("fallback"), "no fallback on a marker-contract map: %s" % e)
	world.free()


func test_contract_map_waypoint_with_neither_marker_nor_cell_is_an_error() -> void:
	# The loader never produces this shape, so a raw def stands in for one built by hand.
	var world: Node = _world(CONTRACT_MAP)
	var def: Dictionary = _def([{"marker": "waypoint:a"}, {"marker": "waypoint:b"}])
	def["route"].insert(1, {"marker": "", "cell": WorldGrid.NO_CELL, "wait_s": 0.0,
			"activity": "idle", "face": ""})
	var result: Dictionary = NpcDB.resolve_route(def, world)
	assert_eq(_cells(result["waypoints"]), [Vector2i(1, 1), Vector2i(4, 1)] as Array[Vector2i])
	assert_eq(result["errors"].size(), 1)
	_assert_error(result["errors"], ["npc 'walker'", "waypoint 1", "has neither a marker nor a cell", "dropped"])
	world.free()


func test_marker_on_a_door_or_spawn_cell_is_an_error() -> void:
	# An ASCII map gives each cell one marker, so a stub world stands in for a map whose
	# waypoint marker shares a door or spawn cell.
	var world := StubWorld.new()
	world.grid = WorldGrid.from_cells(Rect2i(0, 0, 6, 3))
	world.markers = {
		"waypoint:on_door": [Vector2i(1, 1)] as Array[Vector2i],
		"door:x": [Vector2i(1, 1)] as Array[Vector2i],
		"waypoint:on_spawn": [Vector2i(2, 1)] as Array[Vector2i],
		"spawn:y": [Vector2i(2, 1)] as Array[Vector2i],
		"waypoint:ok": [Vector2i(4, 1)] as Array[Vector2i],
	}
	var def: Dictionary = _def([{"marker": "waypoint:on_door"}, {"marker": "waypoint:on_spawn"},
			{"marker": "waypoint:ok"}])
	var result: Dictionary = NpcDB.resolve_route(def, world)
	assert_eq(_cells(result["waypoints"]), [Vector2i(4, 1)] as Array[Vector2i])
	assert_eq(result["ok"], false)
	_assert_error(result["errors"], ["waypoint 0", "waypoint:on_door", "marker cell (1, 1) is on door:x"])
	_assert_error(result["errors"], ["waypoint 1", "waypoint:on_spawn", "marker cell (2, 1) is on spawn:y"])
	_assert_error(result["errors"], ["npc 'walker'", "only 1 valid waypoint(s), need at least 2"])
	world.free()


# --- Route resolution: graybox map (no waypoint:* markers) ---

func test_graybox_map_uses_cell_fallbacks() -> void:
	var world: Node = _world(GRAYBOX_MAP)
	var def: Dictionary = _def([
		{"marker": "waypoint:a", "cell": [1, 1]},
		{"marker": "object:thing", "cell": [4, 1]},
		{"cell": [8, 5]},
	])
	var result: Dictionary = NpcDB.resolve_route(def, world)
	assert_eq(result["errors"], PackedStringArray())
	assert_eq(result["ok"], true)
	assert_eq(_cells(result["waypoints"]), [Vector2i(1, 1), Vector2i(4, 1), Vector2i(8, 5)] as Array[Vector2i],
			"a non-waypoint marker doesn't make it a contract map, and isn't used")
	assert_eq(_sources(result["waypoints"]), ["fallback", "fallback", "fallback"] as Array[String])
	world.free()


func test_a_cell_only_route_resolves_on_the_graybox_map_but_not_on_a_contract_map() -> void:
	var def: Dictionary = _def([
		{"cell": [1, 1], "wait_s": 1.0, "activity": "sit", "face": "down"},
		{"cell": [8, 5]},
	])
	var graybox: Node = _world(GRAYBOX_MAP)
	var result: Dictionary = NpcDB.resolve_route(def, graybox)
	assert_eq(result["errors"], PackedStringArray())
	assert_eq(result["ok"], true)
	assert_eq(result["waypoints"], [
		{"marker": "", "cell": Vector2i(1, 1), "wait_s": 1.0, "activity": "sit", "face": "down",
			"source": "fallback"},
		{"marker": "", "cell": Vector2i(8, 5), "wait_s": 0.0, "activity": "idle", "face": "",
			"source": "fallback"},
	] as Array[Dictionary], "copies of the def waypoints, on their own cells")
	graybox.free()
	var contract: Node = _world(CONTRACT_MAP)
	var rejected: Dictionary = NpcDB.resolve_route(def, contract)
	assert_eq(rejected["ok"], false)
	assert_eq(rejected["waypoints"], [] as Array[Dictionary])
	assert_eq(rejected["errors"].size(), 3, "two drops and the unusable route")
	_assert_error(rejected["errors"], ["waypoint 0", "cell (1, 1) has no marker", "waypoint marker contract"])
	_assert_error(rejected["errors"], ["waypoint 1", "cell (8, 5) has no marker", "waypoint marker contract"])
	_assert_error(rejected["errors"], ["npc 'walker'", "only 0 valid waypoint(s), need at least 2"])
	contract.free()


func test_graybox_map_marker_only_waypoint_is_an_error() -> void:
	var world: Node = _world(GRAYBOX_MAP)
	var def: Dictionary = _def([{"cell": [1, 1]}, {"marker": "waypoint:a"}, {"cell": [4, 1]}])
	var result: Dictionary = NpcDB.resolve_route(def, world)
	assert_eq(_cells(result["waypoints"]), [Vector2i(1, 1), Vector2i(4, 1)] as Array[Vector2i])
	assert_eq(result["errors"].size(), 1)
	_assert_error(result["errors"], ["npc 'walker'", "waypoint 1", "waypoint:a", "no waypoint:* markers", "no cell fallback"])
	world.free()


func test_graybox_map_fallback_on_solid_door_or_spawn_is_an_error() -> void:
	var world: Node = _world(GRAYBOX_MAP)
	var def: Dictionary = _def([
		{"cell": [1, 1]},
		{"marker": "waypoint:x", "cell": [2, 2]},
		{"cell": [6, 3]},
		{"cell": [7, 4]},
		{"cell": [-1, 3]},
		{"cell": [4, 1]},
	])
	var result: Dictionary = NpcDB.resolve_route(def, world)
	assert_eq(_cells(result["waypoints"]), [Vector2i(1, 1), Vector2i(4, 1)] as Array[Vector2i])
	var errors: PackedStringArray = result["errors"]
	_assert_error(errors, ["waypoint 1", "waypoint:x", "fallback cell (2, 2) is solid"])
	_assert_error(errors, ["waypoint 2", "is on door:test"])
	_assert_error(errors, ["waypoint 3", "is on spawn:test"])
	_assert_error(errors, ["waypoint 4", "out of bounds"])
	assert_eq(errors.size(), 4)
	world.free()


# --- Route resolution: too few, immutability, bad worlds ---

func test_fewer_than_two_valid_waypoints_is_not_ok() -> void:
	var world: Node = _world(CONTRACT_MAP)
	var def: Dictionary = _def([{"marker": "waypoint:a"}, {"marker": "waypoint:nope"},
			{"marker": "waypoint:multi"}])
	var result: Dictionary = NpcDB.resolve_route(def, world)
	assert_eq(result["ok"], false)
	assert_eq(result["waypoints"].size(), 1)
	_assert_error(result["errors"], ["npc 'walker'", "only 1 valid waypoint(s)"])
	assert_eq(result["errors"].size(), 3)
	world.free()


func test_resolve_route_does_not_change_the_def() -> void:
	var world: Node = _world(CONTRACT_MAP)
	var def: Dictionary = _def([{"marker": "waypoint:a", "cell": [5, 5]}, {"marker": "waypoint:nope"},
			{"cell": [8, 5]}])
	var before: Dictionary = def.duplicate(true)
	var result: Dictionary = NpcDB.resolve_route(def, world)
	assert_eq(def, before)
	result["waypoints"][0]["wait_s"] = 42.0
	assert_eq(def["route"][0]["cell"], Vector2i(5, 5))
	assert_eq(def["route"][0]["wait_s"], 0.0)
	assert_false(def["route"][0].has("source"))
	world.free()


func test_resolve_route_without_a_world_is_not_ok() -> void:
	var def: Dictionary = _def([{"cell": [1, 1]}, {"cell": [4, 1]}])
	var none: Dictionary = NpcDB.resolve_route(def, null)
	assert_eq(none["ok"], false)
	_assert_error(none["errors"], ["npc 'walker'", "world has no get_markers()"])
	var plain := Node.new()
	var not_world: Dictionary = NpcDB.resolve_route(def, plain)
	assert_eq(not_world["ok"], false)
	assert_eq(not_world["waypoints"], [] as Array[Dictionary])
	plain.free()

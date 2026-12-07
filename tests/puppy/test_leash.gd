## puppy-m2 T14: the Leash helper (PD-4 Option A, design.md §3 and §4.9). Every call and guard,
## idempotence, junk flag values, day1.has_leash left untouched, nothing written on a refusal,
## the single-writer source scan over res://scripts/, the save and JSON round trip, and
## new_game() clearing it. A recording fake stands in for GameState except where the real one is
## the point (those tests restore it).
extends "res://tests/test_case.gd"

const Leash := preload("res://scripts/puppy/leash.gd")

const LEASH_PATH: String = "res://scripts/puppy/leash.gd"


## A GameState-shaped fake that records every write.
class FakeState extends RefCounted:
	var flags: Dictionary = {}
	var writes: Array = []

	func get_flag(id: String, default: Variant = null) -> Variant:
		return flags.get(id, default)

	func set_flag(id: String, value: Variant = true) -> void:
		writes.append([id, value])
		flags[id] = value


func _fake(collected: Variant = true) -> FakeState:
	var s := FakeState.new()
	if collected != null:
		s.flags[Leash.COLLECTED_FLAG] = collected
	return s


func test_constants() -> void:
	assert_eq(Leash.FLAG, "leash.attached")
	assert_eq(Leash.COLLECTED_FLAG, "day1.has_leash")


func test_attach_after_collected_writes_true() -> void:
	var s := _fake(true)
	assert_false(Leash.is_attached(s), "not attached yet")
	assert_true(Leash.attach(s), "attach succeeds")
	assert_eq(s.writes, [["leash.attached", true]], "exactly one write, a Bool true")
	assert_true(Leash.is_attached(s))


func test_attach_never_collected_refuses_and_writes_nothing() -> void:
	var s := _fake(null)
	assert_false(Leash.attach(s), "missing collected flag")
	assert_eq(s.writes, [], "nothing written")
	assert_false(Leash.is_attached(s))
	var s2 := _fake(false)
	assert_false(Leash.attach(s2), "collected false")
	assert_eq(s2.writes, [], "nothing written")


func test_attach_junk_collected_values_refuse() -> void:
	for junk in ["true", 1, 1.0, "", [], {}, "yes"]:
		var s := _fake(junk)
		assert_false(Leash.attach(s), "collected=%s is not Bool true" % str(junk))
		assert_eq(s.writes, [], "nothing written for %s" % str(junk))
		assert_false(Leash.is_attached(s))


func test_attach_is_idempotent_and_silent() -> void:
	var s := _fake(true)
	assert_true(Leash.attach(s))
	assert_false(Leash.attach(s), "second attach is a no-op")
	assert_false(Leash.attach(s), "third attach is a no-op")
	assert_eq(s.writes.size(), 1, "one write in total")
	assert_true(Leash.is_attached(s))


func test_attach_with_junk_attached_flag_overwrites_with_bool_true() -> void:
	# A non-Bool value in the attached slot is "not attached", so attach() may repair it.
	var s := _fake(true)
	s.flags[Leash.FLAG] = "true"
	assert_false(Leash.is_attached(s))
	assert_true(Leash.attach(s))
	assert_eq(s.flags[Leash.FLAG], true, "now a Bool true")
	assert_eq(typeof(s.flags[Leash.FLAG]), TYPE_BOOL)


func test_detach_writes_false_and_reports_change() -> void:
	var s := _fake(true)
	Leash.attach(s)
	s.writes.clear()
	assert_true(Leash.detach(s), "detach changed it")
	assert_eq(s.writes, [["leash.attached", false]], "one write, a Bool false")
	assert_false(Leash.is_attached(s))
	assert_false(Leash.detach(s), "second detach is a no-op")
	assert_eq(s.writes.size(), 1, "still the one write")


func test_detach_on_unset_flag_writes_nothing() -> void:
	var s := _fake(true)
	assert_false(Leash.detach(s))
	assert_eq(s.writes, [], "an unset flag stays unset")
	assert_false(s.flags.has(Leash.FLAG), "key not created")


func test_detach_on_junk_or_false_flag_writes_nothing() -> void:
	for junk in [false, "true", 1, null, "yes", 0]:
		var s := _fake(true)
		s.flags[Leash.FLAG] = junk
		assert_false(Leash.detach(s), "junk %s is not attached" % str(junk))
		assert_eq(s.writes, [], "nothing written for %s" % str(junk))
		assert_eq(s.flags[Leash.FLAG], junk, "value unchanged")


func test_is_attached_only_for_bool_true() -> void:
	var s := _fake(true)
	assert_false(Leash.is_attached(s), "missing")
	for junk in ["true", "True", 1, 1.0, null, [], {}, "yes", false, 0, ""]:
		s.flags[Leash.FLAG] = junk
		assert_false(Leash.is_attached(s), "%s is not attached" % str(junk))
	s.flags[Leash.FLAG] = true
	assert_true(Leash.is_attached(s))


func test_collected_flag_untouched_across_many_cycles() -> void:
	var s := _fake(true)
	for i in 25:
		Leash.attach(s)
		assert_eq(s.flags[Leash.COLLECTED_FLAG], true, "collected after attach %d" % i)
		Leash.detach(s)
		assert_eq(s.flags[Leash.COLLECTED_FLAG], true, "collected after detach %d" % i)
	for w in s.writes:
		assert_eq(w[0], Leash.FLAG, "every write is to the attached flag only")
	assert_eq(s.writes.size(), 50, "25 attaches and 25 detaches each wrote once")
	# Re-attaching after a detach works (collected is still true).
	assert_true(Leash.attach(s))


func test_collected_flag_untouched_when_never_collected() -> void:
	var s := _fake(null)
	Leash.attach(s)
	Leash.detach(s)
	assert_false(s.flags.has(Leash.COLLECTED_FLAG), "attach/detach never create the collected flag")


func test_default_state_is_the_game_state_autoload() -> void:
	var saved := GameState.to_dict()
	GameState.new_game()
	assert_false(Leash.is_attached(), "fresh game: not attached")
	assert_false(Leash.attach(), "not collected: refused")
	assert_eq(GameState.get_flag(Leash.FLAG), null, "nothing written")
	GameState.set_flag(Leash.COLLECTED_FLAG, true)
	assert_true(Leash.attach(), "collected: attached")
	assert_true(Leash.is_attached())
	assert_eq(GameState.get_flag(Leash.FLAG), true)
	assert_false(Leash.attach(), "repeat")
	assert_true(Leash.detach())
	assert_eq(GameState.get_flag(Leash.FLAG), false)
	assert_eq(GameState.get_flag(Leash.COLLECTED_FLAG), true, "collected untouched")
	GameState.new_game()
	GameState.from_dict(saved)


func test_round_trip_through_save_and_json_keeps_bool() -> void:
	var saved := GameState.to_dict()
	GameState.new_game()
	GameState.set_flag(Leash.COLLECTED_FLAG, true)
	assert_true(Leash.attach())
	var data: Dictionary = GameState.to_dict()
	assert_eq(data["flags"][Leash.FLAG], true, "to_dict carries a Bool true")

	GameState.new_game()
	GameState.from_dict(data)
	assert_true(Leash.is_attached(), "from_dict restores it")
	assert_eq(typeof(GameState.get_flag(Leash.FLAG)), TYPE_BOOL)

	var parsed: Variant = JSON.parse_string(JSON.stringify(data))
	assert_true(parsed is Dictionary, "JSON parses back to a Dictionary")
	assert_eq(parsed["flags"][Leash.FLAG], true, "JSON keeps a Bool true")
	assert_eq(typeof(parsed["flags"][Leash.FLAG]), TYPE_BOOL)
	GameState.new_game()
	GameState.from_dict(parsed)
	assert_true(Leash.is_attached(), "a JSON round trip stays attached")
	assert_eq(GameState.get_flag(Leash.COLLECTED_FLAG), true, "collected survives too")

	# A detached leash round-trips as Bool false and is not attached.
	assert_true(Leash.detach())
	var again: Variant = JSON.parse_string(JSON.stringify(GameState.to_dict()))
	assert_eq(again["flags"][Leash.FLAG], false)
	GameState.new_game()
	GameState.from_dict(again)
	assert_false(Leash.is_attached())

	GameState.new_game()
	GameState.from_dict(saved)


func test_new_game_clears_it() -> void:
	var saved := GameState.to_dict()
	GameState.new_game()
	GameState.set_flag(Leash.COLLECTED_FLAG, true)
	assert_true(Leash.attach())
	GameState.new_game()
	assert_false(Leash.is_attached(), "new_game clears the attached flag")
	assert_eq(GameState.get_flag(Leash.FLAG), null, "and removes the key")
	assert_eq(GameState.get_flag(Leash.COLLECTED_FLAG), null, "and the collected flag")
	GameState.new_game()
	GameState.from_dict(saved)


# --- Single writer ---

## Every .gd path under `dir`, recursively.
func _gd_files(dir: String) -> Array[String]:
	var out: Array[String] = []
	var da := DirAccess.open(dir)
	if da == null:
		return out
	da.list_dir_begin()
	var name := da.get_next()
	while name != "":
		if name.begins_with("."):
			name = da.get_next()
			continue
		var path := dir.path_join(name)
		if da.current_is_dir():
			out.append_array(_gd_files(path))
		elif name.ends_with(".gd"):
			out.append(path)
		name = da.get_next()
	da.list_dir_end()
	return out


## Non-comment lines of a script (lines whose first non-space char is `#` are comments).
func _code_lines(path: String) -> PackedStringArray:
	var out := PackedStringArray()
	var text := FileAccess.get_file_as_string(path)
	for line in text.split("\n"):
		if not line.strip_edges().begins_with("#"):
			out.append(line)
	return out


func test_only_leash_gd_writes_the_flag() -> void:
	var files := _gd_files("res://scripts")
	assert_true(files.size() > 10, "the scan found the scripts (%d)" % files.size())
	assert_has(files, LEASH_PATH, "the scan includes leash.gd")
	for path in files:
		if path == LEASH_PATH:
			continue
		for line in _code_lines(path):
			assert_false(line.contains("leash.attached"), "%s names leash.attached outside a comment: %s" % [path, line.strip_edges()])
			assert_false(line.contains("set_flag(") and line.contains("Leash.FLAG"), "%s writes Leash.FLAG: %s" % [path, line.strip_edges()])


func test_leash_gd_writes_only_its_own_flag() -> void:
	var writes := 0
	for line in _code_lines(LEASH_PATH):
		if line.contains("set_flag("):
			writes += 1
			assert_true(line.contains("(FLAG,"), "every set_flag( in leash.gd writes FLAG: %s" % line.strip_edges())
			assert_false(line.contains("COLLECTED_FLAG"), "leash.gd never writes the collected flag")
	assert_eq(writes, 2, "exactly two writes in leash.gd: attach (true) and detach (false)")

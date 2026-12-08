## PlaytimeClock (day-flow T7): accumulation, bad deltas, the formatter, the line, and the append.
## It asserts only that the clock COUNTS, never a duration of any run (design §8, AC-14).
extends "res://tests/test_case.gd"

const PlaytimeClock := preload("res://scripts/day/playtime_clock.gd")

const TMP_LOG: String = "user://test_playtime_clock.log"


class FakeWall:
	extends RefCounted
	var now: float = 1000.0

	func read() -> float:
		return now


func _cleanup() -> void:
	if FileAccess.file_exists(TMP_LOG):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP_LOG))


func _read(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	var text := f.get_as_text()
	f.close()
	return text


# --- counting ---

func test_starts_at_zero() -> void:
	assert_eq(PlaytimeClock.new().seconds(), 0.0)


func test_tick_accumulates_positive_deltas() -> void:
	var c := PlaytimeClock.new()
	c.tick(0.5)
	c.tick(1.25)
	c.tick(0.25)
	assert_eq(c.seconds(), 2.0)


func test_bad_deltas_are_ignored() -> void:
	var c := PlaytimeClock.new()
	c.tick(1.0)
	c.tick(-1.0)
	c.tick(0.0)
	c.tick(NAN)
	c.tick(INF)
	c.tick(-INF)
	assert_eq(c.seconds(), 1.0)


func test_seconds_does_not_advance_without_a_tick() -> void:
	var c := PlaytimeClock.new()
	c.tick(2.0)
	var before := c.seconds()
	var line_before := c.log_line("x")
	c.start_wall()
	c.stop_wall()
	assert_eq(c.seconds(), before)
	assert_eq(c.log_line("x"), line_before)


# --- wall span ---

func test_wall_span_uses_the_injected_source() -> void:
	var wall := FakeWall.new()
	var c := PlaytimeClock.new()
	c.wall_source = wall.read
	assert_eq(c.wall_seconds(), 0.0)
	c.stop_wall()
	assert_eq(c.wall_seconds(), 0.0, "stop before start is ignored")
	wall.now = 1000.0
	c.start_wall()
	assert_eq(c.wall_seconds(), 0.0, "not stopped yet")
	wall.now = 1090.0
	c.stop_wall()
	assert_eq(c.wall_seconds(), 90.0)
	assert_eq(c.seconds(), 0.0, "the wall span never feeds the unpaused count")


func test_wall_span_is_never_negative() -> void:
	var wall := FakeWall.new()
	var c := PlaytimeClock.new()
	c.wall_source = wall.read
	wall.now = 500.0
	c.start_wall()
	wall.now = 400.0
	c.stop_wall()
	assert_eq(c.wall_seconds(), 0.0)


# --- format ---

func test_format_values() -> void:
	assert_eq(PlaytimeClock.format(0.0), "0m00s")
	assert_eq(PlaytimeClock.format(5.0), "0m05s")
	assert_eq(PlaytimeClock.format(59.9), "0m59s", "floored, never rounded up to 60")
	assert_eq(PlaytimeClock.format(60.0), "1m00s")
	assert_eq(PlaytimeClock.format(492.0), "8m12s")
	assert_eq(PlaytimeClock.format(3599.9), "59m59s")
	assert_eq(PlaytimeClock.format(3600.0), "60m00s")
	assert_eq(PlaytimeClock.format(3725.0), "62m05s")
	assert_eq(PlaytimeClock.format(36000.5), "600m00s")


func test_format_bad_values_are_zero() -> void:
	assert_eq(PlaytimeClock.format(-1.0), "0m00s")
	assert_eq(PlaytimeClock.format(-0.5), "0m00s")
	assert_eq(PlaytimeClock.format(NAN), "0m00s")
	assert_eq(PlaytimeClock.format(INF), "0m00s")
	assert_eq(PlaytimeClock.format(-INF), "0m00s")


func test_format_huge_value_does_not_crash() -> void:
	var s := PlaytimeClock.format(1.0e300)
	assert_true(s.ends_with("s") and s.contains("m"))


# --- line ---

func test_log_line_has_time_wall_and_outcome() -> void:
	var wall := FakeWall.new()
	var c := PlaytimeClock.new()
	c.wall_source = wall.read
	c.tick(492.0)
	wall.now = 0.0
	c.start_wall()
	wall.now = 600.0
	c.stop_wall()
	var line := c.log_line("positive_greeting")
	assert_has(line, "8m12s")
	assert_has(line, "10m00s")
	assert_has(line, "positive_greeting")
	assert_eq(line, "play=8m12s wall=10m00s outcome=positive_greeting")


func test_log_line_is_one_line_and_takes_no_name() -> void:
	var c := PlaytimeClock.new()
	c.tick(10.0)
	# There is no name parameter: a name set anywhere else cannot reach the line.
	var name_like := "Biscuit"
	var line := c.log_line("declined")
	assert_false(line.contains(name_like))
	var multi := c.log_line("a\nb\r\nc")
	assert_false(multi.contains("\n"))
	assert_false(multi.contains("\r"))


# --- append ---

func test_append_creates_then_appends_keeping_content() -> void:
	_cleanup()
	var c := PlaytimeClock.new()
	c.tick(61.0)
	assert_true(c.append_to(TMP_LOG, "one"))
	assert_eq(_read(TMP_LOG), "play=1m01s wall=0m00s outcome=one\n")
	c.tick(60.0)
	assert_true(c.append_to(TMP_LOG, "two"))
	var lines := _read(TMP_LOG).split("\n", false)
	assert_eq(lines.size(), 2)
	assert_eq(lines[0], "play=1m01s wall=0m00s outcome=one")
	assert_eq(lines[1], "play=2m01s wall=0m00s outcome=two")
	_cleanup()


func test_append_keeps_existing_foreign_content() -> void:
	_cleanup()
	var f := FileAccess.open(TMP_LOG, FileAccess.WRITE)
	f.store_string("old line without newline")
	f.close()
	var c := PlaytimeClock.new()
	assert_true(c.append_to(TMP_LOG, "x"))
	var lines := _read(TMP_LOG).split("\n", false)
	assert_eq(lines.size(), 2)
	assert_eq(lines[0], "old line without newline")
	assert_eq(lines[1], "play=0m00s wall=0m00s outcome=x")
	_cleanup()


func test_append_to_a_missing_directory_fails_without_crashing() -> void:
	var c := PlaytimeClock.new()
	var path := "user://no_such_dir_playtime_clock_test/playtime.log"
	assert_false(c.append_to(path, "x"))
	assert_false(FileAccess.file_exists(path))

## PlaytimeClock (day-flow T7): the playtime instrument (AC-14, 06 §2.9, design §8).
## RefCounted, no node, no RNG. It counts UNPAUSED seconds only: the seconds grow solely through
## `tick(delta)`, which the owner calls from its own `_process(delta)`. A paused tree never calls it, so a
## pause adds nothing, and nothing in the tick path reads a clock.
##
## `tick(delta)` adds `delta` only when it is a positive finite float; negative, zero, NaN and +/-INF are
## ignored. `seconds()` returns the total and never changes without a `tick`.
##
## The wall-clock span is kept separately and is only a label next to the unpaused time: `start_wall()` and
## `stop_wall()` capture `wall_source.call()` (default `Time.get_unix_time_from_system`; tests inject a
## fake). `wall_seconds()` is the span (0.0 until both were called, never negative). It is not part of the
## tick path.
##
## `format(seconds)` gives "8m12s": whole minutes, then the seconds as two digits (so "0m05s", "1m00s").
## The value is floored to whole seconds first (59.9 -> "0m59s", 3599.9 -> "59m59s"), so the seconds part
## is always 0 to 59. Hours are not split out ("60m00s" for 3600). A negative or non-finite value is 0.
##
## `log_line(outcome_id)` is one line: "play=<unpaused> wall=<span> outcome=<id>". It carries durations and
## the encounter outcome id only: there is no name parameter, so no puppy or NPC name can appear. Line
## breaks inside `outcome_id` are replaced by a space so the result is always a single line.
## `append_to(path, outcome_id)` appends exactly that one line (plus a newline), creating the file when it
## is absent and never truncating or rewriting what is there. On a failure to open or write it
## `push_error`s naming the path and returns false; it never crashes.
##
## A scripted run's duration is NEVER natural playtime: a test or a probe that drives the outing at machine
## speed measures nothing a player would. Natural playtime needs timed human players (OQ-D60). This class
## only counts; callers and tests must not present any scripted duration as a playtime result.
##
## Reference it as `const PlaytimeClock := preload("res://scripts/day/playtime_clock.gd")` (D-017).
extends RefCounted

## Cap for format(): keeps the float-to-int step safe for absurd values.
const MAX_FORMAT_SECONDS: float = 1.0e12

## Returns the current wall time in seconds. Replace in tests for determinism.
var wall_source: Callable = Time.get_unix_time_from_system

var _seconds: float = 0.0
var _wall_start: float = 0.0
var _wall_stop: float = 0.0
var _wall_started: bool = false
var _wall_stopped: bool = false


## Adds `delta` seconds when it is positive and finite; anything else is ignored.
func tick(delta: float) -> void:
	if is_nan(delta) or is_inf(delta) or delta <= 0.0:
		return
	_seconds += delta


## The unpaused seconds counted so far.
func seconds() -> float:
	return _seconds


## Captures the wall-clock start (and forgets an earlier stop).
func start_wall() -> void:
	_wall_start = float(wall_source.call())
	_wall_started = true
	_wall_stopped = false


## Captures the wall-clock end. Ignored when `start_wall()` was not called.
func stop_wall() -> void:
	if not _wall_started:
		return
	_wall_stop = float(wall_source.call())
	_wall_stopped = true


## The wall-clock span in seconds: 0.0 until started and stopped, never negative.
func wall_seconds() -> float:
	if not (_wall_started and _wall_stopped):
		return 0.0
	return maxf(_wall_stop - _wall_start, 0.0)


## "8m12s" style: floored whole seconds, minutes and two-digit seconds. Negative or non-finite is 0.
static func format(value: float) -> String:
	var v: float = value
	if is_nan(v) or is_inf(v) or v < 0.0:
		v = 0.0
	var total: int = int(floorf(minf(v, MAX_FORMAT_SECONDS)))
	return "%dm%02ds" % [total / 60, total % 60]


## One line: unpaused time, wall span and the outcome id. No name can appear.
func log_line(outcome_id: String) -> String:
	var clean: String = outcome_id.replace("\r", " ").replace("\n", " ")
	return "play=%s wall=%s outcome=%s" % [format(_seconds), format(wall_seconds()), clean]


## Appends `log_line(outcome_id)` and a newline to `path`. False (after push_error) on a write failure.
func append_to(path: String, outcome_id: String) -> bool:
	var f: FileAccess = null
	if FileAccess.file_exists(path):
		f = FileAccess.open(path, FileAccess.READ_WRITE)
	else:
		f = FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_error("PlaytimeClock: cannot open '%s' (error %d)" % [path, FileAccess.get_open_error()])
		return false
	var length: int = f.get_length()
	var needs_break: bool = false
	if length > 0:
		f.seek(length - 1)
		needs_break = f.get_8() != 10
	f.seek_end()
	if needs_break:
		f.store_8(10)
	f.store_line(log_line(outcome_id))
	var err: int = f.get_error()
	f.close()
	if err != OK:
		push_error("PlaytimeClock: write to '%s' failed (error %d)" % [path, err])
		return false
	return true

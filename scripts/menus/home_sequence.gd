## HomeSequence (home-actions T1, design 4.1): a deterministic, UI-free step runner for one home action. RefCounted, no nodes, no RNG, no clock:
## time only enters through `tick(dt)`, so identical inputs give identical runs (D-014). Reference it as
## `const HomeSequence := preload("res://scripts/menus/home_sequence.gd")` (D-017).
##
## `HomeSequence.new(steps, driver, cap_s)`:
##   steps   Array of Dictionaries, each with an `op` (see HomeSequences.OPS). The runner itself handles `wait` (seconds `s`) and `mark` (records `id`).
##   driver  an Object with `start_step(step: Dictionary) -> int` and `step_running(step: Dictionary, dt: float) -> int`, answering
##           RUNNING, DONE or BLOCKED (the constants below). A step that finishes at once answers DONE from `start_step`.
##   cap_s   the safety cap: total ticked seconds after which a run that has not finished is BLOCKED (a stuck step can never hold the player).
## `tick(dt)` returns RUNNING, DONE or BLOCKED. Rules:
##   - Each tick advances the current TIMED step (a wait or a running driver step) once. When it finishes, the following INSTANT steps (a driver step
##     that finished in `start_step`, a mark) run in the same tick, and the next timed step only STARTS: so a large `dt` can never skip two timed steps.
##   - A `wait` of N seconds finishes on the tick where the ticked time reaches N (the surplus is not carried over).
##   - BLOCKED (a driver answer, a refused start, or the cap) is final: the sequence is inert afterwards (further ticks change nothing, return BLOCKED).
##   - `cancel()` ends a RUNNING sequence with no DONE: state CANCELLED, inert, `tick` returns CANCELLED. Neither DONE nor BLOCKED is ever reached after it.
##   - DONE is final too. `get_marks()` lists the `mark` ids passed so far, in order (tests and evidence).
extends RefCounted

const Self := preload("res://scripts/menus/home_sequence.gd")

const RUNNING: int = 0
const DONE: int = 1
const BLOCKED: int = 2
const CANCELLED: int = 3

var _steps: Array = []
var _driver: Object = null
var _cap_s: float = 8.0
var _state: int = RUNNING
var _index: int = 0
var _started: bool = false
var _wait_left: float = 0.0
var _elapsed: float = 0.0
var _marks: PackedStringArray = PackedStringArray()


func _init(steps: Array, driver: Object, cap_s: float = 8.0) -> void:
	_steps = steps
	_driver = driver
	_cap_s = cap_s
	if _steps.is_empty():
		_state = DONE


func get_state() -> int:
	return _state


func is_finished() -> bool:
	return _state != RUNNING


func get_elapsed() -> float:
	return _elapsed


func get_marks() -> PackedStringArray:
	return _marks.duplicate()


## The index of the step in progress (the number of steps when finished).
func get_index() -> int:
	return _index


func cancel() -> void:
	if _state == RUNNING:
		_state = CANCELLED


func tick(dt: float) -> int:
	if _state != RUNNING:
		return _state
	if _driver == null or not is_instance_valid(_driver):
		_state = BLOCKED
		return _state
	_elapsed += maxf(dt, 0.0)
	if _elapsed > _cap_s:
		_state = BLOCKED
		return _state
	while _state == RUNNING and _index < _steps.size():
		var step: Dictionary = _steps[_index]
		var op: String = str(step.get("op", ""))
		if not _started:
			_started = true
			var begun: int = _begin(step, op)
			if begun == BLOCKED:
				_state = BLOCKED
				return _state
			if begun == DONE:
				_advance()
				continue
			return _state  # a timed step only starts on this tick; its progress waits for the next one
		# the current step is timed and already started: it advances once per tick
		var progressed: int = _progress(step, op, dt)
		if progressed == BLOCKED:
			_state = BLOCKED
			return _state
		if progressed == RUNNING:
			return _state
		_advance()
	if _state == RUNNING and _index >= _steps.size():
		_state = DONE
	return _state


# --- internals ---

func _advance() -> void:
	_index += 1
	_started = false


## Starts `step`. Returns DONE when it finished at once, RUNNING when it is timed, BLOCKED when refused.
func _begin(step: Dictionary, op: String) -> int:
	if op == "wait":
		_wait_left = float(step.get("s", 0.0))
		return DONE if _wait_left <= 0.0 else RUNNING
	if op == "mark":
		_marks.append(str(step.get("id", "")))
		return DONE
	if not _driver.has_method("start_step"):
		return BLOCKED
	var answer: int = int(_driver.call("start_step", step))
	if answer == DONE or answer == RUNNING:
		return answer
	return BLOCKED


## Advances a started timed step by `dt`. Returns RUNNING, DONE or BLOCKED.
func _progress(step: Dictionary, op: String, dt: float) -> int:
	if op == "wait":
		_wait_left -= maxf(dt, 0.0)
		return DONE if _wait_left <= 0.000001 else RUNNING
	var answer: int = int(_driver.call("step_running", step, dt))
	if answer == DONE or answer == RUNNING:
		return answer
	return BLOCKED

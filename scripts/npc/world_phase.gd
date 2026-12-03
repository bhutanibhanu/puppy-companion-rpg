## World-phase setter (npc-m2 T7; design.md §7; spec 03 §12; DECISIONS D-012, D-014, D-017, D-027).
## The npc lane's writer for `GameState.world_phase` (A-001: the foundation holds the slot and
## the signal but never writes or emits). A RefCounted, not an autoload (D-004). Reference it as
## `const WorldPhase := preload("res://scripts/npc/world_phase.gd")` (D-017). Deterministic: no
## RNG, no nodes (D-014).
##
## Construction: `WorldPhase.new(state = GameState, events = Events)`. `state` is anything with a
## `world_phase: String` and a `WORLD_PHASES` constant (the GameState script), `events` anything
## with the `Events` signal `world_phase_changed(phase)`. A null argument means the autoload of
## that name. Tests inject fresh instances and never touch the autoloads' state. The valid list
## is read from the injected state's own `WORLD_PHASES`; this script re-exports nothing.
##
## set_phase(phase: Variant) -> bool
##   A valid phase is a String that is one of `state.WORLD_PHASES` (exact, case-sensitive:
##   "FIRST_EXIT", "EXPLORING", "LATER_WALK", "RETURN_HOME").
##   - Valid and different from `state.world_phase`: stores it, THEN emits
##     `events.world_phase_changed(phase)` exactly once (a handler reading the state sees the new
##     phase), and returns true.
##   - Valid and equal to the current phase: a silent no-op. Returns false, changes nothing,
##     emits nothing, records no error (no duplicate signal).
##   - Not valid (an unknown or empty string, a different case, a non-String of any kind
##     including a StringName, null, a number, an Array): returns false, leaves `world_phase`
##     unchanged, emits nothing, appends "world phase: <problem>" to get_errors() and
##     push_errors it (D-027: validate first, then change). A StringName is deliberately
##     rejected, not converted: callers pass the String constants.
##   Any valid phase may follow any other (phases are organizational, 03 §12): there is no
##   ordering rule, so moving backwards is allowed.
##
## get_errors() -> PackedStringArray   messages for rejected calls, in order (a copy).
##
## Scope: this setter changes `world_phase` and emits the signal, nothing else. The day-flow lane
## decides WHEN to move phases (it is the caller); no routine reads the phase in npc-m2, and
## npc-m3 owns any routine change driven by the phase.
extends RefCounted

const Self := preload("res://scripts/npc/world_phase.gd")

var _state: Object = null
var _events: Object = null
var _errors: PackedStringArray = []


func _init(state: Object = null, events: Object = null) -> void:
	_state = state if state != null else GameState
	_events = events if events != null else Events


func set_phase(phase: Variant) -> bool:
	if not (phase is String):
		return _reject("expected a String phase, got %s" % var_to_str(phase))
	var valid: Array = _state.WORLD_PHASES
	if not (phase in valid):
		return _reject("unknown phase %s, expected one of %s" % [var_to_str(phase), valid])
	if phase == _state.world_phase:
		return false
	_state.world_phase = phase
	_events.world_phase_changed.emit(phase)
	return true


func get_errors() -> PackedStringArray:
	return _errors.duplicate()


## Records "world phase: <problem>", push_errors it, and returns false.
func _reject(problem: String) -> bool:
	var message := "world phase: " + problem
	_errors.append(message)
	push_error("WorldPhase: " + message)
	return false

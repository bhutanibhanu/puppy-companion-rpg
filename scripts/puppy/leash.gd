## The leash helper (puppy-m2 T14, design.md §3 and §4.9). Owner decision PD-4 Option A
## (2026-12-03): the leash is "attached" through ONE puppy-owned helper and ONE stored flag.
##
## Flags (both Bools in GameState.flags, so they save and clear with the rest of the flags):
##  - `day1.has_leash` (COLLECTED_FLAG): "the player picked the leash up". It keeps meaning
##    "collected" and is never cleared on Day 1 (spec 06 §2.4, A-008). This helper only READS it.
##  - `leash.attached` (FLAG): "the leash is on the puppy". Written ONLY by this file.
##    `attached` implies `collected`: attach() refuses if the leash was never collected.
##
## Who calls what (the owner's decision):
##  - opening-flow calls `attach()` once the leash is collected (its last task, mvp-plan §7).
##  - day-flow calls `detach()` when the walk is confirmed finished.
##  - Nobody else writes the flag. A test scans every script under res://scripts/ and fails if
##    another file writes it. This lane's own code (the LeashLine, T15) only reads it through
##    `is_attached()`.
##  - Following is unchanged: the leash adds an outdoor line, not a rule (A-014).
##
## API (all static; no node, no RNG, no signals). `state` is any object with
## `get_flag(id, default)` and `set_flag(id, value)`: the GameState autoload when null (the
## default), a tiny fake in tests.
##  - `attach(state) -> bool`: true, and writes `leash.attached = true`, ONLY if `day1.has_leash`
##    is exactly Bool true AND the leash is not already attached. Otherwise false and NOTHING is
##    written. "Never collected" (the flag is not Bool true) also does a `push_warning`; the
##    idempotent repeat is silent.
##  - `detach(state) -> bool`: if `leash.attached` is currently exactly Bool true, writes
##    `false` and returns true. Otherwise false with nothing written, so an unset flag stays
##    unset. It NEVER touches `day1.has_leash`.
##  - `is_attached(state) -> bool`: true only for a Bool true. A String "true", an int 1, null
##    or a missing flag is false.
extends RefCounted

const Self := preload("res://scripts/puppy/leash.gd")

## The stored flag. Single writer: this file.
const FLAG: String = "leash.attached"
## The "collected" flag. Read only here.
const COLLECTED_FLAG: String = "day1.has_leash"


## Attaches the leash if it was collected and is not already attached. See the header.
static func attach(state: Object = null) -> bool:
	var s: Object = Self._resolve(state)
	if Self._is_true(s.get_flag(COLLECTED_FLAG, false)) == false:
		push_warning("Leash.attach: the leash was never collected (%s is not true), not attaching" % COLLECTED_FLAG)
		return false
	if Self._is_true(s.get_flag(FLAG, false)):
		return false
	s.set_flag(FLAG, true)
	return true


## Detaches the leash if it is attached. Never touches the collected flag. See the header.
static func detach(state: Object = null) -> bool:
	var s: Object = Self._resolve(state)
	if Self._is_true(s.get_flag(FLAG, false)) == false:
		return false
	s.set_flag(FLAG, false)
	return true


## True only when the stored flag is a Bool true.
static func is_attached(state: Object = null) -> bool:
	return Self._is_true(Self._resolve(state).get_flag(FLAG, false))


static func _resolve(state: Object) -> Object:
	return state if state != null else GameState


static func _is_true(value: Variant) -> bool:
	return typeof(value) == TYPE_BOOL and value == true

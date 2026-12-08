## Outing (day-flow T2): the pure rules of the outing, so every later task reads ONE source for the flag
## names, the stats snapshot, the milestone phase and the monotonic phase rule (design §3, §6, §7).
## RefCounted with static functions and constants only: no node, no RNG, deterministic. The one
## outside reach is the `state` argument.
##
## `state` is any object with `get_flag(id, default)`, `is_encounter_completed(id)` and a `flags`
## Dictionary (flag id -> value); the GameState autoload when null, like scripts/menus/home_progress.gd.
## `puppy` (take_snapshot, deltas) is any object with `get_stat(stat) -> float` (PuppyState); the
## GameState.puppy when null.
##
## A flag counts as true ONLY when it is exactly Bool true: a String "true", the int 1 or null is not.
##
## The milestone phase (`milestone_phase`), first rule that holds wins:
##   1. RETURN_HOME  `day1.walk_finished` is true. This follows the flag alone, even when
##                   `day1.walk_started` is not set.
##   2. FIRST_EXIT   `day1.walk_started` is not true. Milestones only count after the first exit, so
##                   a discovery, the park or a completed encounter flag set earlier changes nothing.
##   3. LATER_WALK   (walk started) `emma_cooper` is completed, straight from FIRST_EXIT if need be.
##                   Park arrival alone never gives it (Emma waits at the park, A-063).
##   4. EXPLORING    (walk started) `walk.arrived_park` is true, or any flag in `state.flags` whose key
##                   starts with DISCOVERED_PREFIX has the value Bool true.
##   5. FIRST_EXIT   otherwise.
## `advances(current, target)` is the monotonic rule: true only when both are known phases and
## `target` is strictly later in GameState.WORLD_PHASES than `current`.
##
## Reference it as `const Outing := preload("res://scripts/day/outing.gd")` (D-017).
extends RefCounted

const GameStateScript := preload("res://scripts/core/game_state.gd")
const PuppyState := preload("res://scripts/core/puppy_state.gd")

const WALK_STARTED_FLAG: String = "day1.walk_started"
const WALK_FINISHED_FLAG: String = "day1.walk_finished"
## A Dictionary of the five stats (floats), saved once at the first exit.
const SNAPSHOT_FLAG: String = "day1.outing_snapshot"
const PLAY_SECONDS_FLAG: String = "day1.play_seconds"
const ENCOUNTER_ID: String = "emma_cooper"
const ARRIVED_PARK_FLAG: String = "walk.arrived_park"
const DISCOVERED_PREFIX: String = "walk.discovered."
const HOUSE_SCENE_ID: String = "house"
## The five puppy stat names, from the one definition.
const STATS: Array[String] = PuppyState.STATS

const _PHASE_FIRST_EXIT: String = "FIRST_EXIT"
const _PHASE_EXPLORING: String = "EXPLORING"
const _PHASE_LATER_WALK: String = "LATER_WALK"
const _PHASE_RETURN_HOME: String = "RETURN_HOME"


## True only for the house, after the first exit, before the walk was confirmed finished.
static func should_prompt(scene_id: String, state: Object = null) -> bool:
	if scene_id != HOUSE_SCENE_ID:
		return false
	return _flag(state, WALK_STARTED_FLAG) and not _flag(state, WALK_FINISHED_FLAG)


## The five stats as floats, {stat: float}.
static func take_snapshot(puppy: Object = null) -> Dictionary:
	var source: Object = puppy if puppy != null else GameState.puppy
	var out: Dictionary = {}
	for stat: String in STATS:
		out[stat] = float(source.call("get_stat", stat))
	return out


## Current minus snapshot per stat, {stat: float}. {} for a snapshot that is not a Dictionary, lacks a
## stat or holds a non-number for one (a debug jump, a hand-edited save), never an error.
static func deltas(snapshot: Variant, puppy: Object = null) -> Dictionary:
	if not snapshot is Dictionary:
		return {}
	var source: Object = puppy if puppy != null else GameState.puppy
	var out: Dictionary = {}
	for stat: String in STATS:
		var before: Variant = snapshot.get(stat)
		if typeof(before) != TYPE_FLOAT and typeof(before) != TYPE_INT:
			return {}
		out[stat] = float(source.call("get_stat", stat)) - float(before)
	return out


## The phase the recorded milestones put the outing in (rules in the header).
static func milestone_phase(state: Object = null) -> String:
	if _flag(state, WALK_FINISHED_FLAG):
		return _PHASE_RETURN_HOME
	if not _flag(state, WALK_STARTED_FLAG):
		return _PHASE_FIRST_EXIT
	var s: Object = _state(state)
	if s.call("is_encounter_completed", ENCOUNTER_ID) == true:
		return _PHASE_LATER_WALK
	if _flag(state, ARRIVED_PARK_FLAG) or _any_discovered(s):
		return _PHASE_EXPLORING
	return _PHASE_FIRST_EXIT


## True only when `target` is strictly later than `current` in GameState.WORLD_PHASES; false for the
## same phase, an earlier one, or either one unknown.
static func advances(current: String, target: String) -> bool:
	var order: Array[String] = GameStateScript.WORLD_PHASES
	var from: int = order.find(current)
	var to: int = order.find(target)
	return from >= 0 and to >= 0 and to > from


static func _any_discovered(state: Object) -> bool:
	var flags: Variant = state.get("flags")
	if not flags is Dictionary:
		return false
	for key: Variant in flags:
		if key is String and key.begins_with(DISCOVERED_PREFIX) and typeof(flags[key]) == TYPE_BOOL and flags[key] == true:
			return true
	return false


static func _flag(state: Object, id: String) -> bool:
	var value: Variant = _state(state).call("get_flag", id, false)
	return typeof(value) == TYPE_BOOL and value == true


static func _state(state: Object) -> Object:
	return state if state != null else GameState

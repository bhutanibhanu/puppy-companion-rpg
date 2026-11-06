## GameState autoload: the single owner of session state. Player profile, puppy, story flags,
## encounter records, the spec 03 npc/world-phase slots, and the runtime input lock.
## Forwards the current puppy's `stat_changed` to `Events.puppy_stat_changed`.
## `to_dict()/from_dict()` is the save hook (DECISIONS A-004). There are no save files yet.
## Scripts reference the autoload as `GameState`. Tests may preload this script and `.new()` a
## fresh instance, which works without being in the tree.
extends Node

const PlayerProfile := preload("res://scripts/core/player_profile.gd")
const PuppyState := preload("res://scripts/core/puppy_state.gd")

## Spec 03 §12 world phases, in story order.
const WORLD_PHASES: Array[String] = ["FIRST_EXIT", "EXPLORING", "LATER_WALK", "RETURN_HOME"]
const DEFAULT_WORLD_PHASE: String = "FIRST_EXIT"

var player: PlayerProfile = PlayerProfile.new()
## Assigning a puppy rewires stat forwarding: the old puppy is disconnected, so it can no longer
## reach Events. Assigning null installs a fresh `PuppyState.from_balance()`.
var puppy: PuppyState:
	set(value):
		if value == null:
			value = PuppyState.from_balance()
		if puppy != null and puppy.stat_changed.is_connected(_forward_stat_changed):
			puppy.stat_changed.disconnect(_forward_stat_changed)
		puppy = value
		if not puppy.stat_changed.is_connected(_forward_stat_changed):
			puppy.stat_changed.connect(_forward_stat_changed)
## flag id -> value. Use set_flag/get_flag.
var flags: Dictionary = {}
## encounter id -> {"outcome": String, "completed": true}. Use record_encounter.
var encounters: Dictionary = {}
## Spec 03 slot (D-012): npc_id -> memory record. The npc lane owns the record shape and the
## logic that writes it. The foundation only stores, serializes, and resets it.
var npcs: Dictionary = {}
## Spec 03 slot (D-012): one of WORLD_PHASES. The npc lane adds the setter that emits
## Events.world_phase_changed. The foundation never emits it (A-001).
var world_phase: String = DEFAULT_WORLD_PHASE

## Ordered set of held input-lock reasons (reason -> true). Runtime only, never serialized.
var _lock_reasons: Dictionary = {}


func _init() -> void:
	puppy = PuppyState.from_balance()


## Starts a fresh session: replaces player and puppy (null -> a default PlayerProfile /
## `PuppyState.from_balance()`), clears flags, encounters, and npcs, resets world_phase to
## FIRST_EXIT, and releases every input lock (emitting input_lock_changed(false) only if it was
## locked). The new puppy's stats are not announced through Events. Listeners re-read them.
func new_game(profile: PlayerProfile = null, new_puppy: PuppyState = null) -> void:
	player = profile if profile != null else PlayerProfile.new()
	puppy = new_puppy
	flags = {}
	encounters = {}
	npcs = {}
	world_phase = DEFAULT_WORLD_PHASE
	var was_locked: bool = is_input_locked()
	_lock_reasons.clear()
	if was_locked:
		Events.input_lock_changed.emit(false)


# --- Flags ---

func set_flag(id: String, value: Variant = true) -> void:
	flags[id] = value


func get_flag(id: String, default: Variant = null) -> Variant:
	return flags.get(id, default)


# --- Encounters ---

## Records the outcome of encounter `id` and marks it completed. Returns true on the first
## record. If `id` is already completed, returns false and changes nothing, so a finished
## encounter can't be replayed for more stat gains (spec 02, spec 03 §4/§14).
func record_encounter(id: String, outcome: String) -> bool:
	if is_encounter_completed(id):
		return false
	encounters[id] = {"outcome": outcome, "completed": true}
	return true


func is_encounter_completed(id: String) -> bool:
	var record: Variant = encounters.get(id)
	return record is Dictionary and record.get("completed") == true


## A copy of the record for `id` ({"outcome", "completed"}), or {} if none.
func get_encounter(id: String) -> Dictionary:
	var record: Variant = encounters.get(id)
	return record.duplicate(true) if record is Dictionary else {}


# --- Input lock ---
# Reasons form a SET, not a counter (DECISIONS D-018). Each caller uses its own reason string
# ("dialogue", "scene_transition", "encounter", ...). Pushing a reason that is already held does
# nothing, and one pop releases it, so a caller that pushes twice can't leave input stuck locked.
# Input is locked while any reason is held. Events.input_lock_changed fires only when the lock
# turns on (first reason pushed) or off (last reason popped).

func push_input_lock(reason: String) -> void:
	if reason.is_empty():
		push_warning("GameState.push_input_lock: empty reason ignored")
		return
	if _lock_reasons.has(reason):
		return
	_lock_reasons[reason] = true
	if _lock_reasons.size() == 1:
		Events.input_lock_changed.emit(true)


## Releases `reason`. Popping a reason that isn't held logs a warning and changes nothing.
func pop_input_lock(reason: String) -> void:
	if not _lock_reasons.has(reason):
		push_warning("GameState.pop_input_lock: reason \"%s\" is not held" % reason)
		return
	_lock_reasons.erase(reason)
	if _lock_reasons.is_empty():
		Events.input_lock_changed.emit(false)


func is_input_locked() -> bool:
	return not _lock_reasons.is_empty()


## Held reasons in push order (for the F3 debug overlay).
func get_input_lock_reasons() -> PackedStringArray:
	return PackedStringArray(_lock_reasons.keys())


# --- Serialization ---

## Save shape: {player, puppy, flags, encounters, npcs, world_phase}. Every value is a deep copy,
## so mutating the result never changes GameState. Input locks are runtime-only and not included.
func to_dict() -> Dictionary:
	return {
		"player": player.to_dict(),
		"puppy": puppy.to_dict(),
		"flags": flags.duplicate(true),
		"encounters": encounters.duplicate(true),
		"npcs": npcs.duplicate(true),
		"world_phase": world_phase,
	}


## Restores state from a to_dict() dictionary, deep-copying the input. Player and puppy are
## restored in place (same instances, so stat forwarding stays wired; PuppyState.from_dict
## emits nothing). Missing keys get their new_game defaults. Wrong-typed values and an unknown
## world_phase log a warning and use the default. Input locks are left untouched.
func from_dict(data: Dictionary) -> void:
	player.from_dict(_read_dict(data, "player"))
	puppy.from_dict(_read_dict(data, "puppy"))
	flags = _read_dict(data, "flags")
	encounters = _read_dict(data, "encounters")
	npcs = _read_dict(data, "npcs")
	world_phase = DEFAULT_WORLD_PHASE
	if data.has("world_phase"):
		var phase: Variant = data["world_phase"]
		if phase is String and phase in WORLD_PHASES:
			world_phase = phase
		else:
			push_warning("GameState.from_dict: unknown world_phase %s, using %s" % [var_to_str(phase), DEFAULT_WORLD_PHASE])


func _read_dict(data: Dictionary, key: String) -> Dictionary:
	var value: Variant = data.get(key, {})
	if value is Dictionary:
		return value.duplicate(true)
	push_warning("GameState.from_dict: \"%s\" is not a dictionary, using {}" % key)
	return {}


func _forward_stat_changed(stat: String, old_value: float, new_value: float) -> void:
	Events.puppy_stat_changed.emit(stat, old_value, new_value)

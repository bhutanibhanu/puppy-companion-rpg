## T4: Events signal declarations, GameState input locks, flags, encounter records, stat
## forwarding, serialization (including the spec 03 npcs/world_phase slots), and new_game.
## Each test uses a fresh GameState instance (freed at the end) so nothing leaks through the
## global autoload. Signal listeners on the real Events autoload are disconnected afterwards.
extends "res://tests/test_case.gd"

const GameStateScript := preload("res://scripts/core/game_state.gd")
const PlayerProfile := preload("res://scripts/core/player_profile.gd")
const PuppyState := preload("res://scripts/core/puppy_state.gd")

## Records emissions of an Events signal as arrays of args. Call stop() when done.
class SignalRecorder:
	var calls: Array = []
	var _signal: Signal
	var _callable: Callable

	func _init(sig: Signal) -> void:
		_signal = sig
		_callable = func(...args: Array) -> void: calls.append(args)
		_signal.connect(_callable)

	## Disconnects and drops the lambda, which captures self (a reference cycle otherwise).
	func stop() -> void:
		if _signal.is_connected(_callable):
			_signal.disconnect(_callable)
		_callable = Callable()


## Changes `stat` on `p` to a different in-bounds value and returns [old, new].
func _change_stat(p: PuppyState, stat: String) -> Array:
	var old_value: float = p.get_stat(stat)
	var target: float = p.get_max(stat) if old_value != p.get_max(stat) else p.get_min(stat)
	p.set_stat(stat, target)
	return [old_value, target]


func _sample_npc_record() -> Dictionary:
	return {
		"met": true,
		"learned_names": {"player": "Sam", "puppy": "Biscuit"},
		"interaction_count": 2,
		"last_outcome": "greeting_declined_politely",
		"tags": ["met_player", "requested_more_space"],
	}


# --- Events ---

func test_events_declares_every_contract_signal() -> void:
	var expected: Dictionary = {
		"interaction_requested": 1, "dialogue_started": 1, "dialogue_ended": 1,
		"puppy_stat_changed": 3, "player_moved": 1, "observe_requested": 0,
		"scene_changed": 1, "input_lock_changed": 1, "world_phase_changed": 1,
		"npc_event_recorded": 2,
	}
	var arg_counts: Dictionary = {}
	for s in Events.get_signal_list():
		arg_counts[s["name"]] = s["args"].size()
	for sig_name: String in expected:
		assert_has(arg_counts, sig_name, "Events declares %s" % sig_name)
		assert_eq(arg_counts.get(sig_name), expected[sig_name], "%s arg count" % sig_name)


# --- Defaults / autoload ---

func test_autoload_has_api_and_defaults() -> void:
	assert_eq(GameState.get_script(), GameStateScript, "autoload runs game_state.gd")
	assert_true(GameState.player != null, "default player")
	assert_true(GameState.puppy != null, "default puppy")
	assert_eq(GameState.world_phase, "FIRST_EXIT")
	assert_eq(GameState.npcs, {})
	assert_false(GameState.is_input_locked())
	for method in ["new_game", "set_flag", "get_flag", "record_encounter", "get_encounter",
			"is_encounter_completed", "push_input_lock", "pop_input_lock", "is_input_locked",
			"get_input_lock_reasons", "to_dict", "from_dict"]:
		assert_true(GameState.has_method(method), "GameState.%s exists" % method)


func test_fresh_instance_defaults() -> void:
	var gs: Node = GameStateScript.new()
	assert_eq(gs.flags, {})
	assert_eq(gs.encounters, {})
	assert_eq(gs.npcs, {})
	assert_eq(gs.world_phase, "FIRST_EXIT")
	assert_eq(GameStateScript.WORLD_PHASES, ["FIRST_EXIT", "EXPLORING", "LATER_WALK", "RETURN_HOME"])
	assert_eq(gs.get_input_lock_reasons(), PackedStringArray())
	gs.free()


# --- Input lock ---

func test_lock_held_until_every_reason_popped() -> void:
	var gs: Node = GameStateScript.new()
	var rec := SignalRecorder.new(Events.input_lock_changed)
	gs.push_input_lock("dialogue")
	gs.push_input_lock("scene_transition")
	assert_true(gs.is_input_locked())
	assert_eq(gs.get_input_lock_reasons(), PackedStringArray(["dialogue", "scene_transition"]))
	gs.pop_input_lock("dialogue")
	assert_true(gs.is_input_locked(), "still locked by scene_transition")
	assert_eq(gs.get_input_lock_reasons(), PackedStringArray(["scene_transition"]))
	gs.pop_input_lock("scene_transition")
	assert_false(gs.is_input_locked(), "unlocked after last pop")
	assert_eq(rec.calls, [[true], [false]], "input_lock_changed only on transitions")
	rec.stop()
	gs.free()


func test_same_reason_pushed_twice_is_one_lock() -> void:
	var gs: Node = GameStateScript.new()
	var rec := SignalRecorder.new(Events.input_lock_changed)
	gs.push_input_lock("dialogue")
	gs.push_input_lock("dialogue")
	assert_eq(gs.get_input_lock_reasons(), PackedStringArray(["dialogue"]))
	gs.pop_input_lock("dialogue")
	assert_false(gs.is_input_locked(), "one pop releases a reason (set semantics)")
	assert_eq(rec.calls, [[true], [false]])
	rec.stop()
	gs.free()


func test_pop_unheld_reason_changes_nothing() -> void:
	var gs: Node = GameStateScript.new()
	gs.push_input_lock("encounter")
	var rec := SignalRecorder.new(Events.input_lock_changed)
	gs.pop_input_lock("dialogue")  # not held: warning only
	assert_true(gs.is_input_locked())
	assert_eq(gs.get_input_lock_reasons(), PackedStringArray(["encounter"]))
	assert_eq(rec.calls, [], "no signal")
	rec.stop()
	gs.free()


# --- Flags ---

func test_flags_set_get_and_default() -> void:
	var gs: Node = GameStateScript.new()
	assert_eq(gs.get_flag("missing"), null, "default default is null")
	assert_eq(gs.get_flag("missing", false), false)
	assert_eq(gs.get_flag("missing", "x"), "x")
	gs.set_flag("fed_puppy", true)
	gs.set_flag("walks", 2)
	assert_eq(gs.get_flag("fed_puppy", false), true)
	assert_eq(gs.get_flag("walks", 0), 2)
	gs.free()


# --- Encounters ---

func test_record_encounter_once_then_refused() -> void:
	var gs: Node = GameStateScript.new()
	assert_false(gs.is_encounter_completed("emma_cooper"))
	assert_eq(gs.get_encounter("emma_cooper"), {})
	assert_true(gs.record_encounter("emma_cooper", "success"), "first record accepted")
	assert_true(gs.is_encounter_completed("emma_cooper"))
	assert_eq(gs.get_encounter("emma_cooper"), {"outcome": "success", "completed": true})
	assert_false(gs.record_encounter("emma_cooper", "declined"), "double record refused")
	assert_eq(gs.get_encounter("emma_cooper"), {"outcome": "success", "completed": true}, "unchanged")
	assert_eq(gs.encounters.size(), 1)
	gs.free()


# --- Stat forwarding ---

func test_puppy_stat_change_forwarded_to_events() -> void:
	var gs: Node = GameStateScript.new()
	var rec := SignalRecorder.new(Events.puppy_stat_changed)
	var change: Array = _change_stat(gs.puppy, "stress")
	assert_eq(rec.calls, [["stress", change[0], change[1]]])
	rec.stop()
	gs.free()


func test_replaced_puppy_no_longer_forwards() -> void:
	var gs: Node = GameStateScript.new()
	var first: PuppyState = gs.puppy
	gs.new_game(null, null)
	var second: PuppyState = gs.puppy
	assert_true(second != first, "new_game(null, null) makes a new puppy")
	var rec := SignalRecorder.new(Events.puppy_stat_changed)
	_change_stat(first, "bond")
	assert_eq(rec.calls, [], "old puppy (new_game) can't reach Events")
	var replacement: PuppyState = PuppyState.from_balance()
	gs.puppy = replacement
	_change_stat(second, "bond")
	assert_eq(rec.calls, [], "old puppy (direct assignment) can't reach Events")
	var change: Array = _change_stat(replacement, "energy")
	assert_eq(rec.calls, [["energy", change[0], change[1]]], "current puppy forwards")
	rec.stop()
	gs.free()


# --- Serialization ---

func _populated() -> Node:
	var gs: Node = GameStateScript.new()
	var profile: PlayerProfile = PlayerProfile.new()
	profile.name = "Sam"
	profile.preset_id = "fem_dark"
	profile.top_color = "#aa3355"
	profile.bottom_color = "#223344"
	var p: PuppyState = PuppyState.from_balance()
	p.name = "Biscuit"
	p.breed_id = "corgi"
	p.health = PuppyState.Health.INJURED
	_change_stat(p, "confidence")
	gs.new_game(profile, p)
	gs.set_flag("fed_puppy", true)
	gs.record_encounter("emma_cooper", "declined")
	gs.npcs["emma"] = _sample_npc_record()
	gs.world_phase = "LATER_WALK"
	return gs


func test_round_trip_all_fields() -> void:
	var gs: Node = _populated()
	var saved: Dictionary = gs.to_dict()
	assert_eq(saved.keys(), ["player", "puppy", "flags", "encounters", "npcs", "world_phase"])
	var other: Node = GameStateScript.new()
	other.from_dict(saved)
	assert_eq(other.to_dict(), saved, "to_dict -> from_dict -> to_dict is identity")
	assert_eq(other.player.name, "Sam")
	assert_eq(other.player.top_color, "#aa3355")
	assert_eq(other.puppy.name, "Biscuit")
	assert_eq(other.puppy.health, PuppyState.Health.INJURED)
	assert_eq(other.puppy.confidence, gs.puppy.confidence)
	assert_eq(other.get_flag("fed_puppy"), true)
	assert_false(other.record_encounter("emma_cooper", "success"), "restored encounter stays completed")
	assert_eq(other.npcs, {"emma": _sample_npc_record()}, "nested npc record round-trips")
	assert_eq(other.world_phase, "LATER_WALK")
	gs.free()
	other.free()


func test_from_dict_keeps_puppy_instance_wired() -> void:
	var gs: Node = _populated()
	var saved: Dictionary = gs.to_dict()
	var other: Node = GameStateScript.new()
	var original: PuppyState = other.puppy
	var rec := SignalRecorder.new(Events.puppy_stat_changed)
	other.from_dict(saved)
	assert_eq(rec.calls, [], "loading emits no stat changes")
	assert_true(other.puppy == original, "restored in place")
	_change_stat(other.puppy, "stress")
	assert_eq(rec.calls.size(), 1, "still forwards after load")
	rec.stop()
	gs.free()
	other.free()


func test_to_dict_and_from_dict_copy_deeply() -> void:
	var gs: Node = _populated()
	var saved: Dictionary = gs.to_dict()
	saved["npcs"]["emma"]["tags"].append("mutated")
	saved["npcs"]["emma"]["learned_names"]["puppy"] = "Rex"
	saved["encounters"]["emma_cooper"]["outcome"] = "mutated"
	assert_eq(gs.npcs["emma"], _sample_npc_record(), "mutating to_dict output leaves npcs alone")
	assert_eq(gs.get_encounter("emma_cooper")["outcome"], "declined")

	var source: Dictionary = {"npcs": {"emma": _sample_npc_record()}}
	var other: Node = GameStateScript.new()
	other.from_dict(source)
	source["npcs"]["emma"]["tags"].append("mutated")
	assert_eq(other.npcs["emma"], _sample_npc_record(), "mutating from_dict input leaves npcs alone")
	gs.free()
	other.free()


func test_from_dict_missing_and_bad_values_use_defaults() -> void:
	var gs: Node = _populated()
	gs.from_dict({})
	assert_eq(gs.flags, {})
	assert_eq(gs.encounters, {})
	assert_eq(gs.npcs, {})
	assert_eq(gs.world_phase, "FIRST_EXIT")
	assert_eq(gs.player.name, "")
	assert_eq(gs.puppy.name, "")
	gs.from_dict({"world_phase": "NIGHT", "flags": [1], "npcs": "x", "player": 3})
	assert_eq(gs.world_phase, "FIRST_EXIT", "unknown phase -> FIRST_EXIT")
	assert_eq(gs.flags, {})
	assert_eq(gs.npcs, {})
	gs.from_dict({"world_phase": "EXPLORING"})
	assert_eq(gs.world_phase, "EXPLORING")
	gs.free()


func test_to_dict_excludes_input_locks() -> void:
	var gs: Node = GameStateScript.new()
	gs.push_input_lock("dialogue")
	var saved: Dictionary = gs.to_dict()
	assert_eq(saved.keys(), ["player", "puppy", "flags", "encounters", "npcs", "world_phase"],
			"no lock data in the save")
	gs.from_dict(saved)
	assert_true(gs.is_input_locked(), "from_dict leaves runtime locks alone")
	gs.free()


# --- new_game ---

func test_new_game_resets_everything() -> void:
	var gs: Node = _populated()
	gs.push_input_lock("dialogue")
	var rec := SignalRecorder.new(Events.input_lock_changed)
	var profile: PlayerProfile = PlayerProfile.new()
	profile.name = "Robin"
	var p: PuppyState = PuppyState.from_balance()
	gs.new_game(profile, p)
	assert_true(gs.player == profile)
	assert_true(gs.puppy == p)
	assert_eq(gs.flags, {})
	assert_eq(gs.encounters, {})
	assert_eq(gs.npcs, {})
	assert_eq(gs.world_phase, "FIRST_EXIT")
	assert_false(gs.is_input_locked())
	assert_eq(rec.calls, [[false]], "unlock announced once")
	gs.new_game()
	assert_eq(rec.calls, [[false]], "no signal when already unlocked")
	assert_eq(gs.player.name, "", "null profile -> default")
	assert_true(gs.puppy != p, "null puppy -> fresh puppy")
	rec.stop()
	gs.free()

## T3: PuppyState stats, clamping, signal, serialization, and the provisional balance file.
## Tests read bounds from the loaded state instead of hardcoding placeholder numbers (A-002).
extends "res://tests/test_case.gd"

const PuppyState := preload("res://scripts/core/puppy_state.gd")


## Puts every stat at its midpoint so deltas in either direction have room.
func _mid_puppy() -> PuppyState:
	var p: PuppyState = PuppyState.from_balance()
	for stat in PuppyState.STATS:
		p.set_stat(stat, (p.get_min(stat) + p.get_max(stat)) / 2.0)
	return p


## Records stat_changed emissions as [stat, old, new].
func _record(p: PuppyState) -> Array:
	var emitted: Array = []
	p.stat_changed.connect(func(stat: String, old_value: float, new_value: float) -> void:
		emitted.append([stat, old_value, new_value]))
	return emitted


func _stat_values(p: PuppyState) -> Dictionary:
	var out: Dictionary = {}
	for stat in PuppyState.STATS:
		out[stat] = p.get_stat(stat)
	return out


func test_balance_file_is_provisional_and_defines_every_stat() -> void:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(PuppyState.BALANCE_PATH))
	assert_true(data is Dictionary, "puppy.json parses to an object")
	if not data is Dictionary:
		return
	assert_eq(data.get("_provisional"), true, "file marked provisional")
	assert_has(str(data.get("_note", "")), "OQ-G1", "note points to the open question")
	for stat in PuppyState.STATS:
		assert_has(data["stats"], stat, "balance defines %s" % stat)


func test_start_values_and_bounds_come_from_balance_file() -> void:
	var stats: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PuppyState.BALANCE_PATH))["stats"]
	var p: PuppyState = PuppyState.from_balance()
	for stat in PuppyState.STATS:
		assert_eq(p.get_stat(stat), float(stats[stat]["start"]), "%s start" % stat)
		assert_eq(p.get_min(stat), float(stats[stat]["min"]), "%s min" % stat)
		assert_eq(p.get_max(stat), float(stats[stat]["max"]), "%s max" % stat)


func test_fields_and_types() -> void:
	var p: PuppyState = PuppyState.from_balance()
	assert_eq(p.name, "")
	assert_eq(p.breed_id, "")
	assert_eq(p.fur_id, "")
	assert_eq(p.temperament_id, "")
	assert_eq(p.health, PuppyState.Health.HEALTHY)
	for value: Variant in [p.bond, p.confidence, p.social_comfort, p.energy, p.stress]:
		assert_eq(typeof(value), TYPE_FLOAT, "stats are floats")
	assert_eq(p.bond, p.get_stat("bond"), "property mirrors get_stat")


func test_apply_changes_stats_by_deltas_and_returns_changes() -> void:
	var p: PuppyState = _mid_puppy()
	var before: Dictionary = _stat_values(p)
	var changes: Dictionary = p.apply({"stress": 10, "bond": -5})
	assert_eq(changes, {"stress": 10.0, "bond": -5.0})
	assert_eq(p.stress, before["stress"] + 10.0)
	assert_eq(p.bond, before["bond"] - 5.0)
	assert_eq(p.confidence, before["confidence"], "untouched stat unchanged")


func test_apply_clamps_at_max() -> void:
	var p: PuppyState = _mid_puppy()
	var old_value: float = p.energy
	var changes: Dictionary = p.apply({"energy": 100000})
	assert_eq(p.energy, p.get_max("energy"))
	assert_eq(changes, {"energy": p.get_max("energy") - old_value}, "returns the actual, clamped change")
	assert_eq(p.apply({"energy": 5}), {}, "change fully absorbed at max is absent")
	assert_eq(p.energy, p.get_max("energy"))


func test_apply_clamps_at_min() -> void:
	var p: PuppyState = _mid_puppy()
	var old_value: float = p.confidence
	var changes: Dictionary = p.apply({"confidence": -100000.5})
	assert_eq(p.confidence, p.get_min("confidence"))
	assert_eq(changes, {"confidence": p.get_min("confidence") - old_value})
	assert_eq(p.apply({"confidence": -1}), {}, "change fully absorbed at min is absent")


func test_unknown_keys_and_non_numeric_deltas_are_ignored() -> void:
	var p: PuppyState = _mid_puppy()
	var before: Dictionary = _stat_values(p)
	var emitted: Array = _record(p)
	var changes: Dictionary = p.apply({"stres": 5, "happiness": 1, "bond": "5", "energy": true, "stress": 2})
	assert_eq(changes, {"stress": 2.0}, "only the valid delta applied")
	before["stress"] += 2.0
	assert_eq(_stat_values(p), before)
	assert_eq(emitted.size(), 1)


func test_stat_changed_emitted_with_old_and_new() -> void:
	var p: PuppyState = _mid_puppy()
	var bond_old: float = p.bond
	var stress_old: float = p.stress
	var emitted: Array = _record(p)
	p.apply({"stress": 10, "bond": -5})
	assert_eq(emitted, [["stress", stress_old, stress_old + 10.0], ["bond", bond_old, bond_old - 5.0]])


func test_no_signal_when_value_does_not_change() -> void:
	var p: PuppyState = _mid_puppy()
	p.apply({"stress": 100000})
	var emitted: Array = _record(p)
	p.apply({"stress": 1, "bond": 0})
	p.stress = p.get_max("stress")
	assert_eq(emitted, [], "clamped, zero and same-value changes emit nothing")


func test_property_assignment_clamps_and_emits() -> void:
	var p: PuppyState = _mid_puppy()
	var old_value: float = p.social_comfort
	var emitted: Array = _record(p)
	p.social_comfort = p.get_max("social_comfort") + 50.0
	assert_eq(p.social_comfort, p.get_max("social_comfort"))
	assert_eq(emitted, [["social_comfort", old_value, p.get_max("social_comfort")]])


func test_round_trip_all_fields() -> void:
	var p: PuppyState = _mid_puppy()
	p.name = "Biscuit"
	p.breed_id = "corgi"
	p.fur_id = "corgi_red"
	p.temperament_id = "playful"
	p.health = PuppyState.Health.INJURED
	p.apply({"bond": 3.5, "confidence": -2.25, "social_comfort": 1, "energy": -7, "stress": 4})
	var saved: Dictionary = p.to_dict()
	assert_eq(saved["health"], "INJURED", "health saved as a readable string")

	# Through JSON, as a save file would go.
	var q: PuppyState = PuppyState.from_balance()
	q.from_dict(JSON.parse_string(JSON.stringify(saved)))
	assert_eq(q.to_dict(), saved)
	assert_eq(q.name, "Biscuit")
	assert_eq(q.breed_id, "corgi")
	assert_eq(q.fur_id, "corgi_red")
	assert_eq(q.temperament_id, "playful")
	assert_eq(q.health, PuppyState.Health.INJURED)
	assert_eq(_stat_values(q), _stat_values(p))


func test_from_dict_missing_keys_keep_balance_defaults() -> void:
	var fresh: PuppyState = PuppyState.from_balance()
	var p: PuppyState = _mid_puppy()
	p.temperament_id = "cautious"
	p.health = PuppyState.Health.INJURED
	var emitted: Array = _record(p)
	p.from_dict({"name": "Pepper"})
	assert_eq(p.name, "Pepper")
	assert_eq(p.temperament_id, "")
	assert_eq(p.health, PuppyState.Health.HEALTHY)
	assert_eq(_stat_values(p), _stat_values(fresh), "stats back at balance start values")
	assert_eq(emitted, [], "from_dict does not emit stat_changed")


func test_from_dict_clamps_and_rejects_bad_values() -> void:
	var p: PuppyState = PuppyState.from_balance()
	p.from_dict({"health": "ZOMBIE", "breed_id": 7, "stats": {"bond": 1.0e9, "stress": -1.0e9, "energy": "high", "fluff": 3}})
	assert_eq(p.health, PuppyState.Health.HEALTHY, "unknown health keeps the default")
	assert_eq(p.breed_id, "", "non-string id keeps the default")
	assert_eq(p.bond, p.get_max("bond"))
	assert_eq(p.stress, p.get_min("stress"))
	assert_eq(p.energy, PuppyState.from_balance().energy, "non-numeric stat keeps its start value")
	assert_false(p.to_dict()["stats"].has("fluff"), "unknown stat not stored")


func test_missing_balance_file_falls_back_safely() -> void:
	# Logs a push_error naming the path; that is expected here.
	var p: PuppyState = PuppyState.from_balance("res://data/balance/does_not_exist.json")
	assert_true(p != null, "still returns a usable state")
	for stat in PuppyState.STATS:
		assert_true(p.get_min(stat) <= p.get_stat(stat) and p.get_stat(stat) <= p.get_max(stat), "%s within bounds" % stat)
	assert_eq(p.apply({"bond": 1}).size(), 1, "apply works on fallback state")

## dialogue-m1 T1: DialogueRules built-in conditions and effects, validation, and the
## register_condition / register_effect extension point. Every test uses a fresh
## game_state.gd instance (never the GameState autoload) and frees it.
extends "res://tests/test_case.gd"

const DialogueRules := preload("res://scripts/dialogue/dialogue_rules.gd")
const GameStateScript := preload("res://scripts/core/game_state.gd")
const PuppyState := preload("res://scripts/core/puppy_state.gd")


## A duck-typed state with flags but no puppy (a stand-in for "the state lacks a puppy").
class NoPuppyState extends RefCounted:
	var puppy: Variant = null
	var flags: Dictionary = {}

	func get_flag(id: String, default: Variant = null) -> Variant:
		return flags.get(id, default)

	func set_flag(id: String, value: Variant = true) -> void:
		flags[id] = value


## A fresh state whose puppy has known stats: bond 40, energy 100 (max), stress 0 (min).
func _state(temperament: String = "curious") -> Node:
	var gs: Node = GameStateScript.new()
	gs.puppy.temperament_id = temperament
	gs.puppy.set_stat("bond", 40.0)
	gs.puppy.set_stat("energy", gs.puppy.get_max("energy"))
	gs.puppy.set_stat("stress", gs.puppy.get_min("stress"))
	return gs


func _stats(gs: Node) -> Dictionary:
	var out: Dictionary = {}
	for stat in PuppyState.STATS:
		out[stat] = gs.puppy.get_stat(stat)
	return out


# --- flag ---

func test_flag_true_only_when_flag_is_true() -> void:
	var rules := DialogueRules.new()
	var gs := _state()
	assert_false(rules.evaluate({"flag": "day1.fed_puppy"}, gs), "never-set flag is false")
	gs.set_flag("day1.fed_puppy")
	assert_true(rules.evaluate({"flag": "day1.fed_puppy"}, gs), "set flag is true")
	gs.set_flag("day1.fed_puppy", false)
	assert_false(rules.evaluate({"flag": "day1.fed_puppy"}, gs), "flag set to false")
	gs.set_flag("day1.fed_puppy", 1)
	assert_false(rules.evaluate({"flag": "day1.fed_puppy"}, gs), "1 is not true (strict)")
	gs.set_flag("day1.fed_puppy", "yes")
	assert_false(rules.evaluate({"flag": "day1.fed_puppy"}, gs), "a string is not true, no error")
	gs.free()


func test_flag_is_compares_value_and_missing_flag_is_null() -> void:
	var rules := DialogueRules.new()
	var gs := _state()
	assert_true(rules.evaluate({"flag": "x", "is": null}, gs), "missing flag equals null")
	assert_false(rules.evaluate({"flag": "x", "is": false}, gs), "missing flag is not false")
	gs.set_flag("x", "kibble")
	assert_true(rules.evaluate({"flag": "x", "is": "kibble"}, gs))
	assert_false(rules.evaluate({"flag": "x", "is": "treat"}, gs))
	assert_false(rules.evaluate({"flag": "x", "is": 3.0}, gs), "string vs number is false, no error")
	gs.set_flag("x", 2)
	assert_true(rules.evaluate({"flag": "x", "is": 2.0}, gs), "int and float compare by value (JSON numbers)")
	gs.set_flag("x", false)
	assert_true(rules.evaluate({"flag": "x", "is": false}, gs))
	gs.free()


# --- stat ---

func test_stat_comparators_true_and_false() -> void:
	var rules := DialogueRules.new()
	var gs := _state()  # bond 40
	assert_true(rules.evaluate({"stat": "bond", "gte": 40}, gs), "gte at equal")
	assert_false(rules.evaluate({"stat": "bond", "gte": 40.5}, gs), "gte above")
	assert_true(rules.evaluate({"stat": "bond", "gt": 39}, gs), "gt below")
	assert_false(rules.evaluate({"stat": "bond", "gt": 40}, gs), "gt at equal")
	assert_true(rules.evaluate({"stat": "bond", "lte": 40.0}, gs), "lte at equal")
	assert_false(rules.evaluate({"stat": "bond", "lte": 39}, gs), "lte below")
	assert_true(rules.evaluate({"stat": "bond", "lt": 41}, gs), "lt above")
	assert_false(rules.evaluate({"stat": "bond", "lt": 40}, gs), "lt at equal")
	gs.puppy.apply({"bond": 5})
	assert_true(rules.evaluate({"stat": "bond", "gte": 45}, gs), "reads the live stat")
	gs.free()


# --- temperament ---

func test_temperament_single_and_list() -> void:
	var rules := DialogueRules.new()
	var gs := _state("playful")
	assert_true(rules.evaluate({"temperament": "playful"}, gs))
	assert_false(rules.evaluate({"temperament": "cautious"}, gs))
	assert_true(rules.evaluate({"temperament": ["cautious", "playful"]}, gs))
	assert_false(rules.evaluate({"temperament": ["cautious", "curious"]}, gs))
	gs.free()


# --- combinators ---

func test_all_any_not() -> void:
	var rules := DialogueRules.new()
	var gs := _state("cautious")
	gs.set_flag("a")
	var yes := {"flag": "a"}
	var no := {"flag": "b"}
	assert_true(rules.evaluate({"all": []}, gs), "empty all is true")
	assert_false(rules.evaluate({"any": []}, gs), "empty any is false")
	assert_true(rules.evaluate({"all": [yes, {"temperament": "cautious"}]}, gs))
	assert_false(rules.evaluate({"all": [yes, no]}, gs))
	assert_true(rules.evaluate({"any": [no, yes]}, gs))
	assert_false(rules.evaluate({"any": [no, {"temperament": "playful"}]}, gs))
	assert_true(rules.evaluate({"not": no}, gs))
	assert_false(rules.evaluate({"not": yes}, gs))
	assert_true(rules.evaluate({"all": [{"not": no}, {"any": [no, {"stat": "bond", "lt": 50}]}]}, gs), "nested")
	gs.free()


# --- missing data ---

func test_missing_data_evaluates_false_without_error() -> void:
	var rules := DialogueRules.new()
	var gs := _state("")
	assert_false(rules.evaluate({"temperament": "curious"}, gs), "puppy without a temperament")
	assert_false(rules.evaluate({"stat": "fluffiness", "gte": 0}, gs), "stat not in STATS")
	assert_false(rules.evaluate({"flag": "never.set"}, gs), "never-set flag")
	gs.free()
	var bare := NoPuppyState.new()
	assert_false(rules.evaluate({"stat": "bond", "gte": 0}, bare), "no puppy: stat is false")
	assert_false(rules.evaluate({"temperament": "curious"}, bare), "no puppy: temperament is false")
	assert_true(rules.evaluate({"not": {"temperament": "curious"}}, bare), "not of missing data is true")
	assert_false(rules.evaluate({"flag": "x"}, null), "null state")
	assert_false(rules.evaluate({"stat": "bond", "gte": 0}, null), "null state, stat")
	assert_false(rules.evaluate({"flg": "x"}, bare), "invalid condition is false")
	assert_false(rules.evaluate("flag", bare), "non-dict condition is false")


# --- effects ---

func test_set_flag_effect_default_and_value() -> void:
	var rules := DialogueRules.new()
	var gs := _state()
	assert_eq(rules.apply({"set_flag": "day1.fed_puppy"}, gs), {"day1.fed_puppy": true})
	assert_eq(gs.get_flag("day1.fed_puppy"), true)
	assert_eq(rules.apply({"set_flag": "mood", "value": "sleepy"}, gs), {"mood": "sleepy"})
	assert_eq(gs.get_flag("mood"), "sleepy")
	assert_eq(rules.apply({"set_flag": "day1.fed_puppy", "value": false}, gs), {"day1.fed_puppy": false})
	assert_eq(gs.get_flag("day1.fed_puppy"), false)
	var list := ["a"]
	rules.apply({"set_flag": "items", "value": list}, gs)
	list.append("b")
	assert_eq(gs.get_flag("items"), ["a"], "the flag value is a copy of the data")
	gs.free()


func test_stats_effect_applies_and_returns_clamped_changes() -> void:
	var rules := DialogueRules.new()
	var gs := _state()  # bond 40, energy at max, stress at min
	var before := _stats(gs)
	var changes: Dictionary = rules.apply({"stats": {"bond": 2, "energy": 10, "stress": -5}}, gs)
	assert_eq(changes, {"bond": 2.0}, "energy and stress are clamped away, only bond moved")
	assert_eq(gs.puppy.get_stat("bond"), before["bond"] + 2.0)
	assert_eq(gs.puppy.get_stat("energy"), before["energy"], "energy stays at max")
	assert_eq(gs.puppy.get_stat("stress"), before["stress"], "stress stays at min")
	var max_energy: float = gs.puppy.get_max("energy")
	var min_energy: float = gs.puppy.get_min("energy")
	changes = rules.apply({"stats": {"energy": -(max_energy - min_energy) - 50.0}}, gs)
	assert_eq(changes, {"energy": min_energy - max_energy}, "partial clamp reports the actual change")
	assert_eq(gs.puppy.get_stat("energy"), min_energy)
	gs.free()


func test_apply_invalid_or_missing_target_changes_nothing() -> void:
	var rules := DialogueRules.new()
	var gs := _state()
	var before := _stats(gs)
	assert_eq(rules.apply({"stats": {"bond": 5, "fluffiness": 3}}, gs), {}, "invalid stats effect")
	assert_eq(_stats(gs), before, "no stat moved, not even the valid one")
	assert_eq(rules.apply({"set_flag": ""}, gs), {})
	assert_eq(rules.apply({"give_treat": 1}, gs), {})
	assert_eq(gs.flags, {}, "no flag set")
	gs.free()
	var bare := NoPuppyState.new()
	assert_eq(rules.apply({"stats": {"bond": 1}}, bare), {}, "no puppy: nothing to apply")
	assert_eq(rules.apply({"set_flag": "x"}, null), {}, "null state")


# --- validation ---

func _assert_invalid_condition(rules: DialogueRules, cond: Variant, needle: String) -> void:
	var errors: PackedStringArray = rules.validate_condition(cond)
	assert_false(errors.is_empty(), "invalid: %s" % var_to_str(cond))
	assert_has(" | ".join(errors), needle, "message for %s" % var_to_str(cond))


func _assert_invalid_effect(rules: DialogueRules, effect: Variant, needle: String) -> void:
	var errors: PackedStringArray = rules.validate_effect(effect)
	assert_false(errors.is_empty(), "invalid: %s" % var_to_str(effect))
	assert_has(" | ".join(errors), needle, "message for %s" % var_to_str(effect))


func test_valid_conditions_have_no_errors() -> void:
	var rules := DialogueRules.new()
	for cond: Dictionary in [
		{"flag": "day1.fed_puppy"},
		{"flag": "x", "is": false},
		{"flag": "x", "is": null},
		{"stat": "bond", "gte": 10},
		{"stat": "stress", "lt": 2.5},
		{"temperament": "curious"},
		{"temperament": ["curious", "playful"]},
		{"all": []},
		{"any": [{"flag": "a"}, {"not": {"temperament": "cautious"}}]},
		{"not": {"all": [{"stat": "energy", "gt": 0}]}},
	]:
		assert_eq(rules.validate_condition(cond), PackedStringArray(), var_to_str(cond))


func test_condition_validation_errors() -> void:
	var rules := DialogueRules.new()
	_assert_invalid_condition(rules, {"flg": "x"}, "unknown condition key \"flg\"")
	_assert_invalid_condition(rules, {"npc": "emma"}, "unknown condition key \"npc\"")
	_assert_invalid_condition(rules, {}, "condition is empty")
	_assert_invalid_condition(rules, "flag", "condition must be an object")
	_assert_invalid_condition(rules, null, "condition must be an object")
	_assert_invalid_condition(rules, {"flag": ""}, "flag id is empty")
	_assert_invalid_condition(rules, {"flag": "  "}, "flag id is empty")
	_assert_invalid_condition(rules, {"flag": 3}, "flag id must be a string")
	_assert_invalid_condition(rules, {"flag": "x", "equals": true}, "unknown key \"equals\" for condition \"flag\"")
	_assert_invalid_condition(rules, {"flag": "x", "temperament": "curious"}, "more than one form key")
	_assert_invalid_condition(rules, {"stat": "fluffiness", "gte": 1}, "stat \"fluffiness\" is not one of")
	_assert_invalid_condition(rules, {"stat": "bond", "gte": 1, "lt": 5}, "more than one comparator: gte, lt")
	_assert_invalid_condition(rules, {"stat": "bond"}, "stat needs one comparator")
	_assert_invalid_condition(rules, {"stat": "bond", "gte": "10"}, "threshold must be a number")
	_assert_invalid_condition(rules, {"stat": "bond", "gte": true}, "threshold must be a number")
	_assert_invalid_condition(rules, {"stat": "bond", "eq": 1}, "unknown key \"eq\"")
	_assert_invalid_condition(rules, {"temperament": ""}, "temperament id is empty")
	_assert_invalid_condition(rules, {"temperament": []}, "temperament list is empty")
	_assert_invalid_condition(rules, {"temperament": ["curious", ""]}, "temperament[1] id is empty")
	_assert_invalid_condition(rules, {"all": {"flag": "x"}}, "all must be a list")
	_assert_invalid_condition(rules, {"any": [{"flag": "x"}, {"flg": "y"}]}, "any[1]: unknown condition key")
	_assert_invalid_condition(rules, {"not": {"all": [{"stat": "bond", "gte": 1, "gt": 2}]}},
			"not.all[0]: stat has more than one comparator")
	_assert_invalid_condition(rules, {"not": null}, "not: condition must be an object")


func test_condition_nesting_is_bounded() -> void:
	var rules := DialogueRules.new()
	var cond: Dictionary = {"flag": "x"}
	for i in DialogueRules.MAX_DEPTH + 2:
		cond = {"not": cond}
	_assert_invalid_condition(rules, cond, "nest deeper than")
	assert_false(rules.evaluate(cond, null))


func test_valid_effects_have_no_errors() -> void:
	var rules := DialogueRules.new()
	for effect: Dictionary in [
		{"set_flag": "day1.fed_puppy"},
		{"set_flag": "x", "value": 3},
		{"set_flag": "x", "value": null},
		{"stats": {"energy": 10, "bond": 2.5}},
		{"stats": {"stress": -1}},
	]:
		assert_eq(rules.validate_effect(effect), PackedStringArray(), var_to_str(effect))


func test_effect_validation_errors() -> void:
	var rules := DialogueRules.new()
	_assert_invalid_effect(rules, {"give_treat": 1}, "unknown effect key \"give_treat\"")
	_assert_invalid_effect(rules, {}, "effect is empty")
	_assert_invalid_effect(rules, [], "effect must be an object")
	_assert_invalid_effect(rules, {"set_flag": ""}, "set_flag id is empty")
	_assert_invalid_effect(rules, {"set_flag": null}, "set_flag id must be a string")
	_assert_invalid_effect(rules, {"set_flag": "x", "val": 1}, "unknown key \"val\" for effect \"set_flag\"")
	_assert_invalid_effect(rules, {"set_flag": "x", "stats": {"bond": 1}}, "more than one form key")
	_assert_invalid_effect(rules, {"stats": {"fluffiness": 1}}, "stats \"fluffiness\" is not one of")
	_assert_invalid_effect(rules, {"stats": {"bond": "2"}}, "stats delta for \"bond\" must be a number")
	_assert_invalid_effect(rules, {"stats": {}}, "stats is empty")
	_assert_invalid_effect(rules, {"stats": [1]}, "stats must be an object")


# --- extension point ---

func test_custom_condition_validates_and_evaluates_through_callable() -> void:
	var rules := DialogueRules.new()
	var gs := _state()
	assert_false(rules.has_condition("npc"))
	assert_false(rules.validate_condition({"npc": "emma", "met": true}).is_empty(), "unknown before registering")
	var evaluator := func(cond: Dictionary, state: Object) -> bool:
		return state.get_flag("npc.%s.met" % cond["npc"], false) == cond.get("met", true)
	var validator := func(cond: Dictionary) -> PackedStringArray:
		var errors := PackedStringArray()
		if not cond["npc"] is String or cond["npc"].is_empty():
			errors.append("npc id is empty")
		for key: String in cond:
			if key != "npc" and key != "met":
				errors.append("unknown key \"%s\"" % key)
		return errors
	assert_true(rules.register_condition("npc", evaluator, validator))
	assert_true(rules.has_condition("npc"))
	assert_eq(rules.validate_condition({"npc": "emma", "met": true}), PackedStringArray())
	_assert_invalid_condition(rules, {"npc": ""}, "npc: npc id is empty")
	_assert_invalid_condition(rules, {"npc": "emma", "mood": 1}, "npc: unknown key \"mood\"")
	_assert_invalid_condition(rules, {"npc": "emma", "flag": "x"}, "more than one form key")
	assert_false(rules.evaluate({"npc": "emma"}, gs))
	gs.set_flag("npc.emma.met")
	assert_true(rules.evaluate({"npc": "emma"}, gs))
	assert_true(rules.evaluate({"all": [{"npc": "emma"}, {"flag": "npc.emma.met"}]}, gs), "nested in all")
	assert_false(rules.evaluate({"npc": ""}, gs), "invalid custom condition is false, evaluator not called")
	assert_false(DialogueRules.new().has_condition("npc"), "registration is per instance")
	gs.free()


func test_custom_condition_without_validator_and_bad_validator() -> void:
	var rules := DialogueRules.new()
	var gs := _state()
	assert_true(rules.register_condition("always", func(_c: Dictionary, _s: Object) -> bool: return true))
	assert_eq(rules.validate_condition({"always": 1, "anything": 2}), PackedStringArray(), "no validator: extras accepted")
	assert_true(rules.evaluate({"always": 1}, gs))
	assert_true(rules.register_condition("odd", func(_c: Dictionary, _s: Object) -> Variant: return "yes",
			func(_c: Dictionary) -> Variant: return 7))
	_assert_invalid_condition(rules, {"odd": 1}, "odd: validator returned 7")
	assert_true(rules.register_condition("odd", func(_c: Dictionary, _s: Object) -> Variant: return "yes"))
	assert_false(rules.evaluate({"odd": 1}, gs), "a non-bool evaluator result is false, no error")
	gs.free()


func test_custom_effect_validates_and_applies_through_callable() -> void:
	var rules := DialogueRules.new()
	var gs := _state()
	assert_false(rules.has_effect("npc_event"))
	var applier := func(effect: Dictionary, state: Object) -> Dictionary:
		var id: String = "npc.%s.%s" % [effect["npc_event"], effect["tag"]]
		state.set_flag(id, true)
		return {id: true}
	var validator := func(effect: Dictionary) -> PackedStringArray:
		return PackedStringArray() if effect.get("tag") is String else PackedStringArray(["tag is required"])
	assert_true(rules.register_effect("npc_event", applier, validator))
	assert_true(rules.has_effect("npc_event"))
	assert_eq(rules.validate_effect({"npc_event": "emma", "tag": "waved"}), PackedStringArray())
	_assert_invalid_effect(rules, {"npc_event": "emma"}, "npc_event: tag is required")
	assert_eq(rules.apply({"npc_event": "emma", "tag": "waved"}, gs), {"npc.emma.waved": true})
	assert_eq(gs.get_flag("npc.emma.waved"), true)
	assert_eq(rules.apply({"npc_event": "emma"}, gs), {}, "invalid custom effect is not applied")
	gs.free()


func test_builtin_keys_cannot_be_replaced_and_custom_keys_can() -> void:
	var rules := DialogueRules.new()
	var gs := _state()
	var always := func(_c: Dictionary, _s: Object) -> bool: return true
	var never := func(_c: Dictionary, _s: Object) -> bool: return false
	var noop := func(_e: Dictionary, _s: Object) -> Dictionary: return {}
	for key: String in ["flag", "stat", "temperament", "all", "any", "not"]:
		assert_false(rules.register_condition(key, always), "built-in condition %s refused" % key)
	for key: String in ["is", "gte", "gt", "lte", "lt"]:
		assert_false(rules.register_condition(key, always), "built-in parameter %s refused" % key)
	assert_false(rules.register_condition("", always), "empty key refused")
	assert_false(rules.register_condition("npc", Callable()), "invalid callable refused")
	assert_false(rules.has_condition("npc"))
	for key: String in ["set_flag", "stats", "value"]:
		assert_false(rules.register_effect(key, noop), "built-in effect key %s refused" % key)
	assert_false(rules.evaluate({"flag": "x"}, gs), "flag still uses the built-in")
	assert_eq(rules.apply({"set_flag": "x"}, gs), {"x": true}, "set_flag still uses the built-in")
	assert_true(rules.register_condition("npc", always))
	assert_true(rules.evaluate({"npc": "emma"}, gs))
	assert_true(rules.register_condition("npc", never), "re-registering a custom key replaces it")
	assert_false(rules.evaluate({"npc": "emma"}, gs))
	gs.free()


func test_evaluate_does_not_change_state_or_condition() -> void:
	var rules := DialogueRules.new()
	var gs := _state("playful")
	gs.set_flag("a")
	var before: Dictionary = gs.to_dict()
	var cond: Dictionary = {"all": [{"flag": "a"}, {"stat": "bond", "gte": 1}, {"temperament": ["playful"]}]}
	var cond_copy: Dictionary = cond.duplicate(true)
	for i in 3:
		assert_true(rules.evaluate(cond, gs), "same answer every time")
	assert_eq(gs.to_dict(), before, "state untouched")
	assert_eq(cond, cond_copy, "condition untouched")
	gs.free()

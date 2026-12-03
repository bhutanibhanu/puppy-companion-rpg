## npc-m2 T12: the memory-aware dialogue forms (`npc` condition, `npc_event` effect) registered on
## a DialogueRules (design §6). Every test builds a fresh DialogueRules and a fresh NpcMemory over
## fresh GameState / Events instances, so the autoloads are never touched. Memory is driven through
## its real API to reach each variant.
extends "res://tests/test_case.gd"

const NpcDialogueRules := preload("res://scripts/npc/npc_dialogue_rules.gd")
const NpcMemory := preload("res://scripts/npc/npc_memory.gd")
const DialogueRules := preload("res://scripts/dialogue/dialogue_rules.gd")
const DialogueDB := preload("res://scripts/dialogue/dialogue_db.gd")
const GameStateScript := preload("res://scripts/core/game_state.gd")
const EventsScript := preload("res://scripts/core/events.gd")

const SRC := "test://npc_forms.json"

## The fresh Nodes this test made. They are never in the tree, so they are freed with the test.
var _nodes: Array[Node] = []


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for node: Node in _nodes:
			if is_instance_valid(node):
				node.free()


## A fresh Node the test owns: freed with the test (see _notification).
func _node(script: GDScript) -> Node:
	var node: Node = script.new()
	_nodes.append(node)
	return node


## Returns [rules, memory, state(dialogue GameState), memory_state, events].
func _make() -> Array:
	var mem_state: Node = _node(GameStateScript)
	var events: Node = _node(EventsScript)
	var dialogue_state: Node = _node(GameStateScript)
	var memory := NpcMemory.new(mem_state, events)
	var rules := DialogueRules.new()
	assert_true(NpcDialogueRules.register(rules, memory), "register on a fresh rules")
	return [rules, memory, dialogue_state, mem_state, events]


func _interaction(event_id: String, outcome: String, tone: String, extra: Dictionary = {}) -> Dictionary:
	var data: Dictionary = {"event_id": event_id, "outcome": outcome, "tone": tone}
	data.merge(extra)
	return data


func _has_error(errors: PackedStringArray, parts: Array) -> bool:
	for message: String in errors:
		var all := true
		for part: String in parts:
			if not part in message:
				all = false
		if all:
			return true
	return false


func _assert_error(errors: PackedStringArray, parts: Array, msg: String = "") -> void:
	assert_true(_has_error(errors, parts), "%s%s; errors: %s" % [
		"" if msg.is_empty() else msg + ": ", parts, errors])


## Drives `memory` to the named variant for "emma".
func _drive(memory: NpcMemory, variant: String) -> void:
	match variant:
		"first_meeting":
			pass
		"met":
			memory.record_met("emma")
		"outcome":
			memory.record_interaction("emma", _interaction("e1", "petting", "positive"))
		"concern_open":
			memory.record_interaction("emma", _interaction("e1", "overwhelmed", "stressful",
					{"concern": "puppy_overwhelmed"}))
		"concern_resolved":
			memory.record_interaction("emma", _interaction("e1", "overwhelmed", "stressful",
					{"concern": "puppy_overwhelmed"}))
			memory.record_interaction("emma", _interaction("e2", "calm_walk", "calm"))


# --- Registration ---

func test_register_adds_both_forms() -> void:
	var rules := DialogueRules.new()
	var mem_state: Node = _node(GameStateScript)
	var events: Node = _node(EventsScript)
	assert_false(rules.has_condition("npc"))
	assert_false(rules.has_effect("npc_event"))
	assert_true(NpcDialogueRules.register(rules, NpcMemory.new(mem_state, events)))
	assert_true(rules.has_condition("npc"))
	assert_true(rules.has_effect("npc_event"))


func test_register_twice_fails_and_changes_nothing() -> void:
	var made := _make()
	var rules: DialogueRules = made[0]
	var memory: NpcMemory = made[1]
	var other_memory := NpcMemory.new(made[3], _node(EventsScript))
	assert_false(NpcDialogueRules.register(rules, other_memory), "second register is refused")
	# The first memory is still the bound one: the second memory is never read or written.
	memory.record_met("emma")
	assert_true(rules.evaluate({"npc": "emma", "variant": "met"}, null), "still bound to the first memory")
	assert_true(rules.apply({"npc_event": {"npc": "cooper", "met": true}}, null).get("applied"))
	assert_true(memory.has_met("cooper"))
	assert_eq(other_memory.get_errors().size(), 0)


func test_register_refuses_when_only_one_key_is_taken() -> void:
	var mem_state: Node = _node(GameStateScript)
	var events: Node = _node(EventsScript)
	var memory := NpcMemory.new(mem_state, events)

	var cond_taken := DialogueRules.new()
	assert_true(cond_taken.register_condition("npc", func(_c: Dictionary, _s: Object) -> bool: return true))
	assert_false(NpcDialogueRules.register(cond_taken, memory))
	assert_false(cond_taken.has_effect("npc_event"), "the effect was not added")
	assert_true(cond_taken.evaluate({"npc": "anything"}, null), "the earlier condition is untouched")

	var effect_taken := DialogueRules.new()
	assert_true(effect_taken.register_effect("npc_event", func(_e: Dictionary, _s: Object) -> Dictionary: return {}))
	assert_false(NpcDialogueRules.register(effect_taken, memory))
	assert_false(effect_taken.has_condition("npc"), "the condition was not added")


func test_register_refuses_null_arguments() -> void:
	var rules := DialogueRules.new()
	assert_false(NpcDialogueRules.register(rules, null))
	assert_false(rules.has_condition("npc"))
	assert_false(rules.has_effect("npc_event"))
	assert_false(NpcDialogueRules.register(null, NpcMemory.new(_node(GameStateScript), _node(EventsScript))))


func test_registered_forms_are_not_built_in_but_cannot_be_replaced_by_builtin_names() -> void:
	# Built-in keys keep working and are untouched by the registration.
	var made := _make()
	var rules: DialogueRules = made[0]
	var state: Node = made[2]
	assert_eq(rules.apply({"set_flag": "met_emma"}, state), {"met_emma": true})
	assert_true(rules.evaluate({"flag": "met_emma"}, state))
	assert_false(rules.evaluate({"flag": "other"}, state))
	assert_true(rules.evaluate({"not": {"flag": "other"}}, state))
	assert_true(rules.evaluate({"all": [{"flag": "met_emma"}, {"npc": "emma", "variant": "first_meeting"}]}, state))
	assert_eq(rules.validate_condition({"flag": "a"}), PackedStringArray())


# --- Condition: variants ---

func test_variant_condition_true_exactly_for_the_selected_variant() -> void:
	for variant: String in NpcMemory.VARIANTS:
		var made := _make()
		var rules: DialogueRules = made[0]
		var memory: NpcMemory = made[1]
		_drive(memory, variant)
		assert_eq(memory.select_variant("emma")["variant"], variant, "driven to %s" % variant)
		for asked: String in NpcMemory.VARIANTS:
			assert_eq(rules.evaluate({"npc": "emma", "variant": asked}, null), asked == variant,
					"state %s, asked %s" % [variant, asked])


func test_variant_condition_ignores_the_state_argument() -> void:
	var made := _make()
	var rules: DialogueRules = made[0]
	_drive(made[1], "met")
	assert_true(rules.evaluate({"npc": "emma", "variant": "met"}, null))
	assert_true(rules.evaluate({"npc": "emma", "variant": "met"}, made[2]))
	assert_true(rules.evaluate({"npc": "emma", "variant": "met"}, RefCounted.new()))


func test_each_npc_is_tested_on_its_own_record() -> void:
	var made := _make()
	var rules: DialogueRules = made[0]
	_drive(made[1], "met")
	assert_true(rules.evaluate({"npc": "emma", "variant": "met"}, null))
	assert_true(rules.evaluate({"npc": "cooper", "variant": "first_meeting"}, null))
	assert_false(rules.evaluate({"npc": "cooper", "variant": "met"}, null))


func test_exactly_one_variant_matches_regardless_of_order() -> void:
	for variant: String in NpcMemory.VARIANTS:
		var made := _make()
		_drive(made[1], variant)
		var matches: int = 0
		for asked: String in NpcMemory.VARIANTS:
			if made[0].evaluate({"npc": "emma", "variant": asked}, null):
				matches += 1
		assert_eq(matches, 1, "exactly one variant matches in %s" % variant)


func test_outcome_variant_matches_outcome_and_tone() -> void:
	var made := _make()
	var rules: DialogueRules = made[0]
	_drive(made[1], "outcome")  # outcome "petting", tone "positive"
	assert_true(rules.evaluate({"npc": "emma", "variant": "outcome"}, null))
	assert_true(rules.evaluate({"npc": "emma", "variant": "outcome", "outcome": "petting"}, null))
	assert_false(rules.evaluate({"npc": "emma", "variant": "outcome", "outcome": "overwhelmed"}, null))
	assert_true(rules.evaluate({"npc": "emma", "variant": "outcome", "tone": "positive"}, null))
	assert_false(rules.evaluate({"npc": "emma", "variant": "outcome", "tone": "calm"}, null))
	assert_false(rules.evaluate({"npc": "emma", "variant": "outcome", "tone": "stressful"}, null))
	assert_true(rules.evaluate({"npc": "emma", "variant": "outcome", "outcome": "petting", "tone": "positive"}, null))
	assert_false(rules.evaluate({"npc": "emma", "variant": "outcome", "outcome": "petting", "tone": "calm"}, null))
	assert_false(rules.evaluate({"npc": "emma", "variant": "outcome", "outcome": "other", "tone": "positive"}, null))


func test_outcome_condition_is_false_when_another_variant_is_selected() -> void:
	var made := _make()
	_drive(made[1], "concern_open")  # last_outcome is set, but concern_open wins
	assert_false(made[0].evaluate({"npc": "emma", "variant": "outcome"}, null))
	assert_false(made[0].evaluate({"npc": "emma", "variant": "outcome", "outcome": "overwhelmed"}, null))
	assert_true(made[0].evaluate({"npc": "emma", "variant": "concern_open"}, null))


func test_outcome_follows_the_latest_interaction() -> void:
	var made := _make()
	var memory: NpcMemory = made[1]
	memory.record_interaction("emma", _interaction("e1", "petting", "positive"))
	memory.record_interaction("emma", _interaction("e2", "walk_by", "calm"))
	assert_false(made[0].evaluate({"npc": "emma", "variant": "outcome", "outcome": "petting"}, null))
	assert_true(made[0].evaluate({"npc": "emma", "variant": "outcome", "outcome": "walk_by", "tone": "calm"}, null))


func test_variant_changes_after_acknowledge() -> void:
	var made := _make()
	_drive(made[1], "concern_open")
	assert_true(made[0].evaluate({"npc": "emma", "variant": "concern_open"}, null))
	made[0].apply({"npc_event": {"npc": "emma", "acknowledge": "puppy_overwhelmed"}}, null)
	assert_false(made[0].evaluate({"npc": "emma", "variant": "concern_open"}, null))
	assert_true(made[0].evaluate({"npc": "emma", "variant": "outcome", "outcome": "overwhelmed", "tone": "stressful"}, null))


# --- Condition: tag and relationship ---

func test_tag_condition() -> void:
	var made := _make()
	var rules: DialogueRules = made[0]
	assert_false(rules.evaluate({"npc": "emma", "tag": "met_player"}, null))
	made[1].record_interaction("emma", _interaction("e1", "petting", "positive",
			{"tags": ["puppy_enjoyed_petting", "learned_puppy_name"]}))
	assert_true(rules.evaluate({"npc": "emma", "tag": "met_player"}, null))
	assert_true(rules.evaluate({"npc": "emma", "tag": "puppy_enjoyed_petting"}, null))
	assert_true(rules.evaluate({"npc": "emma", "tag": "learned_puppy_name"}, null))
	assert_false(rules.evaluate({"npc": "emma", "tag": "learned_player_name"}, null))
	assert_false(rules.evaluate({"npc": "cooper", "tag": "met_player"}, null))


func test_relationship_condition() -> void:
	var made := _make()
	var rules: DialogueRules = made[0]
	for rel: String in NpcMemory.RELATIONSHIPS:
		assert_eq(rules.evaluate({"npc": "emma", "relationship": rel}, null), rel == "stranger", "unknown NPC, %s" % rel)
	made[1].record_met("emma")
	for rel: String in NpcMemory.RELATIONSHIPS:
		assert_eq(rules.evaluate({"npc": "emma", "relationship": rel}, null), rel == "acquaintance", "met NPC, %s" % rel)
	made[3].npcs["cooper"] = {"relationship": "friendly"}  # a reserved name, readable when stored
	assert_true(rules.evaluate({"npc": "cooper", "relationship": "friendly"}, null))
	assert_false(rules.evaluate({"npc": "cooper", "relationship": "familiar"}, null))


func test_invalid_condition_evaluates_false_and_reads_nothing() -> void:
	var made := _make()
	assert_false(made[0].evaluate({"npc": "emma"}, null))
	assert_false(made[0].evaluate({"npc": "Emma", "variant": "first_meeting"}, null))
	assert_eq(made[3].npcs, {})
	assert_eq(made[1].get_errors().size(), 0, "the memory was never asked")


func test_conditions_compose_with_builtin_combinators() -> void:
	var made := _make()
	_drive(made[1], "met")
	var any_cond: Dictionary = {"any": [{"npc": "emma", "variant": "concern_open"}, {"npc": "emma", "variant": "met"}]}
	assert_true(made[0].evaluate(any_cond, null))
	assert_true(made[0].evaluate({"not": {"npc": "emma", "variant": "first_meeting"}}, null))
	assert_eq(made[0].validate_condition(any_cond), PackedStringArray())


# --- Condition validation ---

func test_valid_condition_forms() -> void:
	var rules: DialogueRules = _make()[0]
	var valid: Array[Dictionary] = [
		{"npc": "emma", "variant": "first_meeting"},
		{"npc": "emma", "variant": "met"},
		{"npc": "emma", "variant": "concern_open"},
		{"npc": "emma", "variant": "concern_resolved"},
		{"npc": "emma", "variant": "outcome"},
		{"npc": "emma", "variant": "outcome", "outcome": "petting"},
		{"npc": "emma", "variant": "outcome", "tone": "stressful"},
		{"npc": "emma", "variant": "outcome", "outcome": "petting", "tone": "calm"},
		{"npc": "cooper_2", "tag": "learned_puppy_name"},
		{"npc": "emma", "relationship": "stranger"},
		{"npc": "emma", "relationship": "acquaintance"},
		{"npc": "emma", "relationship": "familiar"},
		{"npc": "emma", "relationship": "friendly"},
	]
	for cond: Dictionary in valid:
		assert_eq(rules.validate_condition(cond), PackedStringArray(), str(cond))


func test_invalid_condition_forms_name_the_form_and_field() -> void:
	var rules: DialogueRules = _make()[0]
	# [condition, expected message parts]. Every message starts with the form name "npc".
	var cases: Array = [
		[{"npc": "emma"}, ["npc", "variant", "tag", "relationship", "has none"]],
		[{"npc": "emma", "variant": "met", "tag": "met_player"}, ["npc", "exactly one", "variant, tag"]],
		[{"npc": "emma", "tag": "met_player", "relationship": "stranger"}, ["npc", "exactly one", "tag, relationship"]],
		[{"npc": "emma", "variant": "met", "tag": "a", "relationship": "stranger"},
				["npc", "exactly one", "variant, tag, relationship"]],
		[{"npc": "Emma", "variant": "met"}, ["npc", "field \"npc\"", "snake_case"]],
		[{"npc": "", "variant": "met"}, ["npc", "field \"npc\""]],
		[{"npc": "9emma", "variant": "met"}, ["npc", "field \"npc\""]],
		[{"npc": 5, "variant": "met"}, ["npc", "field \"npc\""]],
		[{"npc": "emma", "variant": "sleeping"}, ["npc", "field \"variant\"", "sleeping", "first_meeting"]],
		[{"npc": "emma", "variant": 3}, ["npc", "field \"variant\""]],
		[{"npc": "emma", "tag": "Not A Tag"}, ["npc", "field \"tag\"", "snake_case"]],
		[{"npc": "emma", "tag": ""}, ["npc", "field \"tag\""]],
		[{"npc": "emma", "tag": 7}, ["npc", "field \"tag\""]],
		[{"npc": "emma", "relationship": "bestie"}, ["npc", "field \"relationship\"", "bestie", "acquaintance"]],
		[{"npc": "emma", "relationship": true}, ["npc", "field \"relationship\""]],
		[{"npc": "emma", "variant": "met", "outcome": "petting"}, ["npc", "field \"outcome\"", "variant", "outcome"]],
		[{"npc": "emma", "variant": "met", "tone": "calm"}, ["npc", "field \"tone\"", "only allowed"]],
		[{"npc": "emma", "tag": "met_player", "tone": "calm"}, ["npc", "field \"tone\"", "only allowed"]],
		[{"npc": "emma", "relationship": "stranger", "outcome": "x"}, ["npc", "field \"outcome\"", "only allowed"]],
		[{"npc": "emma", "variant": "outcome", "outcome": ""}, ["npc", "field \"outcome\"", "non-empty"]],
		[{"npc": "emma", "variant": "outcome", "outcome": 4}, ["npc", "field \"outcome\"", "non-empty"]],
		[{"npc": "emma", "variant": "outcome", "tone": "angry"}, ["npc", "field \"tone\"", "angry", "positive"]],
		[{"npc": "emma", "variant": "outcome", "tone": 1}, ["npc", "field \"tone\""]],
		[{"npc": "emma", "variant": "met", "colour": "red"}, ["npc", "unknown key", "colour"]],
	]
	for entry: Array in cases:
		_assert_error(rules.validate_condition(entry[0]), entry[1], str(entry[0]))
	# A condition with no `npc` key is not an npc form at all: the rules call it unknown.
	var missing: PackedStringArray = rules.validate_condition({"variant": "met"})
	assert_false(missing.is_empty(), "no npc key is invalid")
	_assert_error(missing, ["unknown condition key", "variant"])
	# Called directly (as the rules do), the validator also names the missing field.
	_assert_error(NpcDialogueRules.validate_condition({"variant": "met"}), ["missing field", "npc"])


# --- Effects ---

func test_acknowledge_effect_acknowledges_an_open_concern() -> void:
	var made := _make()
	var memory: NpcMemory = made[1]
	_drive(memory, "concern_open")
	var effect: Dictionary = {"npc_event": {"npc": "emma", "acknowledge": "puppy_overwhelmed"}}
	assert_eq(made[0].validate_effect(effect), PackedStringArray())
	var result: Dictionary = made[0].apply(effect, null)
	assert_eq(result, {"npc_event": "acknowledge", "npc": "emma", "applied": true})
	assert_eq(memory.get_concerns("emma")["puppy_overwhelmed"], {"status": "open", "acknowledged": true})
	# A second acknowledge is a memory no-op: applied false, and the reason is recorded.
	var again: Dictionary = made[0].apply(effect, null)
	assert_eq(again, {"npc_event": "acknowledge", "npc": "emma", "applied": false})
	assert_true(memory.get_errors().size() > 0)


func test_acknowledge_of_an_unknown_concern_applies_false_and_creates_nothing() -> void:
	var made := _make()
	var result: Dictionary = made[0].apply({"npc_event": {"npc": "emma", "acknowledge": "nothing_here"}}, null)
	assert_eq(result, {"npc_event": "acknowledge", "npc": "emma", "applied": false})
	assert_eq(made[3].npcs, {})


func test_met_effect_records_the_first_meeting_once() -> void:
	var made := _make()
	var memory: NpcMemory = made[1]
	var effect: Dictionary = {"npc_event": {"npc": "emma", "met": true}}
	assert_eq(made[0].validate_effect(effect), PackedStringArray())
	assert_eq(made[0].apply(effect, null), {"npc_event": "met", "npc": "emma", "applied": true})
	assert_true(memory.has_met("emma"))
	assert_true(memory.has_tag("emma", "met_player"))
	assert_eq(memory.get_relationship("emma"), "acquaintance")
	assert_eq(memory.get_record("emma")["interactions"], 0)
	assert_eq(made[0].apply(effect, null), {"npc_event": "met", "npc": "emma", "applied": false}, "repeat is a no-op")
	assert_eq(memory.get_record("emma")["interactions"], 0)


func test_interaction_effect_records_tags_and_a_concern() -> void:
	var made := _make()
	var memory: NpcMemory = made[1]
	var interaction: Dictionary = {
		"event_id": "emma_greeting", "outcome": "overwhelmed", "tone": "stressful",
		"tags": ["puppy_became_overwhelmed", "requested_more_space"],
		"concern": "puppy_overwhelmed", "familiarity": {"emma": "met"},
	}
	var effect: Dictionary = {"npc_event": {"npc": "emma", "interaction": interaction}}
	assert_eq(made[0].validate_effect(effect), PackedStringArray())
	var result: Dictionary = made[0].apply(effect, null)
	assert_eq(result, {"npc_event": "interaction", "npc": "emma", "applied": true})
	var record: Dictionary = memory.get_record("emma")
	assert_true(record["met"])
	assert_eq(record["interactions"], 1)
	assert_eq(record["last_outcome"], {"id": "overwhelmed", "tone": "stressful"})
	assert_eq(record["tags"], ["met_player", "puppy_became_overwhelmed", "requested_more_space"])
	assert_eq(record["concerns"], {"puppy_overwhelmed": {"status": "open", "acknowledged": false}})
	assert_eq(record["familiarity"], {"emma": "met"})
	assert_true(made[0].evaluate({"npc": "emma", "variant": "concern_open"}, null))
	# The authored dictionary in the effect is never changed or aliased by the apply.
	assert_eq(effect["npc_event"]["interaction"], interaction.duplicate(true))
	assert_eq(interaction["tags"], ["puppy_became_overwhelmed", "requested_more_space"])
	# A replay of the same event id is a memory no-op.
	assert_eq(made[0].apply(effect, null), {"npc_event": "interaction", "npc": "emma", "applied": false})
	assert_eq(memory.get_record("emma")["interactions"], 1)


func test_interaction_effect_with_only_required_fields() -> void:
	var made := _make()
	var effect: Dictionary = {"npc_event": {"npc": "emma", "interaction": {
			"event_id": "chat", "outcome": "petting", "tone": "positive"}}}
	assert_eq(made[0].apply(effect, null), {"npc_event": "interaction", "npc": "emma", "applied": true})
	assert_true(made[0].evaluate({"npc": "emma", "variant": "outcome", "outcome": "petting", "tone": "positive"}, null))


func test_rejected_interaction_records_a_memory_error_and_applies_false() -> void:
	var made := _make()
	var memory: NpcMemory = made[1]
	var effect: Dictionary = {"npc_event": {"npc": "emma", "interaction": {
			"event_id": "chat", "outcome": "petting", "tone": "positive", "tones": "typo"}}}
	assert_eq(made[0].validate_effect(effect), PackedStringArray(), "the validator only checks the shape")
	var result: Dictionary = made[0].apply(effect, null)
	assert_eq(result, {"npc_event": "interaction", "npc": "emma", "applied": false})
	assert_eq(made[3].npcs, {}, "nothing was stored")
	assert_eq(memory.get_errors().size(), 1)
	_assert_error(memory.get_errors(), ["emma", "tones"])


func test_effects_emit_the_memory_signals_through_the_memory() -> void:
	var made := _make()
	var seen: Array = []
	made[4].npc_event_recorded.connect(func(npc: String, tag: String) -> void: seen.append([npc, tag]))
	made[0].apply({"npc_event": {"npc": "emma", "interaction": {
			"event_id": "c", "outcome": "petting", "tone": "positive", "tags": ["puppy_enjoyed_petting"]}}}, null)
	assert_eq(seen, [["emma", "met_player"], ["emma", "puppy_enjoyed_petting"]])


# --- Effect validation ---

func test_invalid_effects_fail_validation_naming_the_form_and_field() -> void:
	var rules: DialogueRules = _make()[0]
	var inter: Dictionary = {"event_id": "e", "outcome": "o", "tone": "calm"}
	var cases: Array = [
		[{"npc_event": "emma"}, ["npc_event", "body must be an object"]],
		[{"npc_event": null}, ["npc_event", "body must be an object"]],
		[{"npc_event": []}, ["npc_event", "body must be an object"]],
		[{"npc_event": {}}, ["npc_event", "field \"npc\""]],
		[{"npc_event": {"acknowledge": "x"}}, ["npc_event", "missing field \"npc\""]],
		[{"npc_event": {"npc": "Emma", "met": true}}, ["npc_event", "field \"npc\"", "snake_case"]],
		[{"npc_event": {"npc": 3, "met": true}}, ["npc_event", "field \"npc\""]],
		[{"npc_event": {"npc": "emma"}}, ["npc_event", "acknowledge", "met", "interaction", "has none"]],
		[{"npc_event": {"npc": "emma", "met": true, "acknowledge": "x"}}, ["npc_event", "exactly one", "acknowledge, met"]],
		[{"npc_event": {"npc": "emma", "met": true, "interaction": inter}}, ["npc_event", "exactly one", "met, interaction"]],
		[{"npc_event": {"npc": "emma", "acknowledge": "x", "interaction": inter}}, ["npc_event", "exactly one", "acknowledge, interaction"]],
		[{"npc_event": {"npc": "emma", "acknowledge": ""}}, ["npc_event", "field \"acknowledge\""]],
		[{"npc_event": {"npc": "emma", "acknowledge": "Not Valid"}}, ["npc_event", "field \"acknowledge\""]],
		[{"npc_event": {"npc": "emma", "acknowledge": 4}}, ["npc_event", "field \"acknowledge\""]],
		[{"npc_event": {"npc": "emma", "met": false}}, ["npc_event", "field \"met\"", "true"]],
		[{"npc_event": {"npc": "emma", "met": "yes"}}, ["npc_event", "field \"met\"", "true"]],
		[{"npc_event": {"npc": "emma", "met": 1}}, ["npc_event", "field \"met\"", "true"]],
		[{"npc_event": {"npc": "emma", "interaction": "chat"}}, ["npc_event", "field \"interaction\"", "object"]],
		[{"npc_event": {"npc": "emma", "interaction": [inter]}}, ["npc_event", "field \"interaction\"", "object"]],
		[{"npc_event": {"npc": "emma", "met": true, "mood": "happy"}}, ["npc_event", "unknown key", "mood"]],
		[{"npc_event": {"npc": "emma", "met": true}, "extra": 1}, ["npc_event", "unknown key", "extra"]],
	]
	for entry: Array in cases:
		_assert_error(rules.validate_effect(entry[0]), entry[1], str(entry[0]))


func test_valid_effect_bodies() -> void:
	var rules: DialogueRules = _make()[0]
	var valid: Array[Dictionary] = [
		{"npc_event": {"npc": "emma", "acknowledge": "puppy_overwhelmed"}},
		{"npc_event": {"npc": "emma", "met": true}},
		{"npc_event": {"npc": "emma", "interaction": {"event_id": "e", "outcome": "o", "tone": "calm"}}},
	]
	for effect: Dictionary in valid:
		assert_eq(rules.validate_effect(effect), PackedStringArray(), str(effect))


func test_invalid_effect_is_not_applied() -> void:
	var made := _make()
	var result: Dictionary = made[0].apply({"npc_event": {"npc": "emma", "met": false}}, null)
	assert_eq(result, {})
	assert_false(made[1].has_met("emma"))
	assert_eq(made[3].npcs, {})


func test_effect_with_a_second_form_key_fails() -> void:
	var rules: DialogueRules = _make()[0]
	var errors: PackedStringArray = rules.validate_effect({"npc_event": {"npc": "emma", "met": true}, "set_flag": "x"})
	_assert_error(errors, ["more than one form key", "npc_event", "set_flag"])


# --- DialogueDB integration ---

func _talk(id: String, condition: Dictionary, effects: Array = []) -> Dictionary:
	return {"id": id, "start": "plain", "variants": [{"if": condition, "start": "remembered"}],
			"nodes": {
				"plain": {"text": "Hello."},
				"remembered": {"text": "Welcome back.", "effects": effects},
			}}


func test_db_accepts_valid_npc_forms() -> void:
	var made := _make()
	var rules: DialogueRules = made[0]
	var good: Dictionary = _talk("emma.talk", {"npc": "emma", "variant": "concern_open"},
			[{"npc_event": {"npc": "emma", "acknowledge": "puppy_overwhelmed"}}])
	var tagged: Dictionary = _talk("emma.tagged", {"all": [{"npc": "emma", "tag": "met_player"},
			{"npc": "emma", "relationship": "acquaintance"}]},
			[{"npc_event": {"npc": "emma", "met": true}},
			{"npc_event": {"npc": "emma", "interaction": {"event_id": "e", "outcome": "o", "tone": "calm"}}}])
	var db: DialogueDB = DialogueDB.from_data({"dialogues": [good, tagged]}, SRC, rules)
	assert_eq(db.get_errors(), PackedStringArray())
	assert_eq(db.list_ids(), PackedStringArray(["emma.tagged", "emma.talk"]))
	assert_true(db.get_rules() == rules)


func test_db_skips_a_dialogue_with_an_invalid_npc_form_and_reports_it() -> void:
	var made := _make()
	var rules: DialogueRules = made[0]
	var good: Dictionary = _talk("good.talk", {"npc": "emma", "variant": "met"})
	var bad_cond: Dictionary = _talk("bad.cond", {"npc": "emma", "variant": "met", "tag": "met_player"})
	var bad_effect: Dictionary = _talk("bad.effect", {"npc": "emma", "variant": "met"},
			[{"npc_event": {"npc": "emma", "met": false}}])
	var db: DialogueDB = DialogueDB.from_data({"dialogues": [bad_cond, good, bad_effect]}, SRC, rules)
	assert_eq(db.list_ids(), PackedStringArray(["good.talk"]), "the invalid ones are skipped whole")
	assert_eq(db.get_errors().size(), 2)
	_assert_error(db.get_errors(), [SRC, "dialogue 'bad.cond'", "variant 0", "npc", "exactly one"])
	_assert_error(db.get_errors(), [SRC, "dialogue 'bad.effect'", "effects[0]", "npc_event", "field \"met\""])


func test_db_without_the_forms_rejects_npc_data() -> void:
	var db: DialogueDB = DialogueDB.from_data({"dialogues": [
			_talk("emma.talk", {"npc": "emma", "variant": "met"})]}, SRC, DialogueRules.new())
	assert_eq(db.list_ids(), PackedStringArray())
	_assert_error(db.get_errors(), ["emma.talk", "unknown condition key", "npc"])


func test_db_rules_evaluate_against_the_bound_memory() -> void:
	var made := _make()
	var rules: DialogueRules = made[0]
	var db: DialogueDB = DialogueDB.from_data({"dialogues": [
			_talk("emma.talk", {"npc": "emma", "variant": "met"})]}, SRC, rules)
	var variant_cond: Dictionary = db.get_dialogue("emma.talk")["variants"][0]["if"]
	assert_false(db.get_rules().evaluate(variant_cond, made[2]))
	made[1].record_met("emma")
	assert_true(db.get_rules().evaluate(variant_cond, made[2]))

## Memory-aware dialogue forms (npc-m2 T12; design.md §6; spec 03 §8; lanes/dialogue.md "Extension
## point for npc-m2"; DECISIONS D-014, D-017, D-027). Registers ONE condition, `npc`, and ONE
## effect, `npc_event`, on a `DialogueRules` instance, bound to an `NpcMemory`, so dialogue data can
## branch on what an NPC remembers and record what happened. Nothing here edits the dialogue lane:
## it only uses its public `register_condition` / `register_effect` extension point.
## Reference it as `const NpcDialogueRules := preload("res://scripts/npc/npc_dialogue_rules.gd")`
## (D-017). Static API, no state, no RNG, no node or autoload access (D-014).
##
## Ownership: npc-m2 provides the forms and proves them with fixture dialogue only. npc-m3 owns the
## production wiring (building `Main`'s dialogue director's DB with these rules, registered onto the
## real director's DB) and Emma's first real memory-aware lines. Nothing here touches an autoload,
## `Main`, the director or `data/dialogue/`.
##
## Registration:
##   NpcDialogueRules.register(rules: DialogueRules, memory: NpcMemory) -> bool
## It is ATOMIC. When `rules` already has a condition `npc` or an effect `npc_event` (a second
## register call on the same rules, or a built-in), or either registration fails, it returns false
## and leaves `rules` exactly as it was. Otherwise it registers both and returns true. A null or
## non-NpcMemory `memory` is refused (false, push_error, nothing registered). The evaluator and
## applier ignore the `state` argument the dialogue runner passes (the GameState): they read and
## write through `memory`, which is bound at registration. Registering again on another rules
## object with another memory is independent.
##
## Condition `npc`: `{"npc": id, <exactly one selector>, [outcome], [tone]}`
##   {"npc": id, "variant": v}         true exactly when memory.select_variant(id).variant == v.
##                                     v is one of NpcMemory.VARIANTS (concern_open,
##                                     concern_resolved, outcome, met, first_meeting).
##   {"npc": id, "variant": "outcome", "outcome": o}   also needs the selected variant's `outcome`
##   {"npc": id, "variant": "outcome", "tone": t}      and/or `tone` to equal o / t. `outcome` is
##                                     a non-empty String, `tone` one of NpcMemory.TONES. Both
##                                     keys are only allowed together with `variant: "outcome"`.
##   {"npc": id, "tag": t}             memory.has_tag(id, t). t is a snake_case String.
##   {"npc": id, "relationship": r}    memory.get_relationship(id) == r. r is one of
##                                     NpcMemory.RELATIONSHIPS.
## `id` is a snake_case String (NpcMemory.is_valid_id). Each NPC matches EXACTLY ONE variant at a
## time (select_variant returns the first that applies), so the ORDER of variants in dialogue data
## does not decide priority: two `variant` conditions for the same NPC are never both true.
## A condition has `npc` plus EXACTLY ONE of variant / tag / relationship. Validation fails, with a
## message that names the field, for: a missing or malformed `npc`; no selector or more than one;
## an unknown variant, a malformed tag, an unknown relationship; `outcome` / `tone` without
## `variant: "outcome"`; an empty or non-String `outcome`; a bad `tone`; any other key. (The rules
## object prefixes each message with the form, e.g. "npc: variant \"x\" is not one of ...".)
##
## Effect `npc_event`: `{"npc_event": {"npc": id, <exactly one body>}}`
##   {"acknowledge": concern_id}   memory.acknowledge(id, concern_id). A concern id is a snake_case
##                                 String.
##   {"met": true}                 memory.record_met(id). `met` must be the bool true.
##   {"interaction": {...}}        memory.record_interaction(id, deep copy of the dictionary), so a
##                                 dialogue can record a tag-bearing event (for example
##                                 `puppy_enjoyed_petting`). The validator only checks that it is
##                                 a Dictionary: NpcMemory's own validation is the authority at
##                                 apply time. A rejected interaction writes nothing, records the
##                                 reason in memory.get_errors(), and the applier reports
##                                 applied = false.
##                                 The dictionary may carry NpcMemory's optional `resolves` (npc-m3, D-111).
## The body must be a Dictionary with `npc` (a valid id) plus EXACTLY ONE of acknowledge / met /
## interaction. A missing selector, two selectors, a malformed `npc`, a wrong-typed value or an
## unknown key fails validation with a message naming the field.
## Applier result: it ALWAYS returns a small description, never {} for a valid effect:
##   {"npc_event": "acknowledge" | "met" | "interaction", "npc": id, "applied": bool}
## `applied` is the memory call's return value: false for a no-op (an already-met NPC, an unknown
## or already-acknowledged concern, a replayed event id) or a rejection. The dialogue runner does
## not use the result, and an effect is never an error at play time (D-027): problems are in
## memory.get_errors().
##
## Authoring hazard (dialogue lane, effects apply on ENTERING a node): put `acknowledge` on the node
## that speaks the check-in or recovery line.
extends RefCounted

const Self := preload("res://scripts/npc/npc_dialogue_rules.gd")
const NpcMemory := preload("res://scripts/npc/npc_memory.gd")
const DialogueRules := preload("res://scripts/dialogue/dialogue_rules.gd")

const CONDITION_KEY: String = "npc"
const EFFECT_KEY: String = "npc_event"
const CONDITION_SELECTORS: Array[String] = ["variant", "tag", "relationship"]
const CONDITION_KEYS: Array[String] = ["npc", "variant", "tag", "relationship", "outcome", "tone"]
const EFFECT_BODIES: Array[String] = ["acknowledge", "met", "interaction"]
const EFFECT_KEYS: Array[String] = ["npc", "acknowledge", "met", "interaction"]


## Registers the `npc` condition and the `npc_event` effect on `rules`, bound to `memory`.
## Returns false, changing nothing, when either key is already registered or `memory` is unusable.
static func register(rules: DialogueRules, memory: NpcMemory) -> bool:
	if rules == null or memory == null:
		push_error("NpcDialogueRules.register: rules and memory are required")
		return false
	if rules.has_condition(CONDITION_KEY) or rules.has_effect(EFFECT_KEY):
		push_warning("NpcDialogueRules.register: \"%s\" or \"%s\" is already registered, nothing changed"
				% [CONDITION_KEY, EFFECT_KEY])
		return false
	var evaluator := Callable(Self, "_evaluate").bind(memory)
	var applier := Callable(Self, "_apply").bind(memory)
	if not rules.register_condition(CONDITION_KEY, evaluator, Callable(Self, "validate_condition")):
		return false
	if not rules.register_effect(EFFECT_KEY, applier, Callable(Self, "validate_effect")):
		# Unreachable after the checks above (the key is free and the callable is valid), but
		# registration must stay atomic, so this refuses loudly instead of leaving half a form.
		push_error("NpcDialogueRules.register: the effect failed after the condition registered")
		return false
	return true


# --- Validators (the rules object adds the form name to each message) ---

## Messages for an `npc` condition dictionary, empty when valid.
static func validate_condition(cond: Dictionary) -> PackedStringArray:
	var errors := PackedStringArray()
	for key: Variant in cond:
		if not (key is String and key in CONDITION_KEYS):
			errors.append("unknown key %s" % _show(key))
	if not cond.has("npc"):
		errors.append("missing field \"npc\"")
	elif not NpcMemory.is_valid_id(cond["npc"]):
		errors.append("field \"npc\" must be a snake_case id, got %s" % _show(cond["npc"]))
	var selectors: Array[String] = []
	for selector: String in CONDITION_SELECTORS:
		if cond.has(selector):
			selectors.append(selector)
	if selectors.is_empty():
		errors.append("needs exactly one of \"variant\", \"tag\", \"relationship\", has none")
	elif selectors.size() > 1:
		errors.append("needs exactly one of \"variant\", \"tag\", \"relationship\", has %s"
				% ", ".join(PackedStringArray(selectors)))
	if cond.has("variant"):
		var variant: Variant = cond["variant"]
		if not (variant is String and variant in NpcMemory.VARIANTS):
			errors.append("field \"variant\" %s is not one of %s"
					% [_show(variant), ", ".join(PackedStringArray(NpcMemory.VARIANTS))])
	if cond.has("tag") and not NpcMemory.is_valid_id(cond["tag"]):
		errors.append("field \"tag\" must be a snake_case string, got %s" % _show(cond["tag"]))
	if cond.has("relationship"):
		var relationship: Variant = cond["relationship"]
		if not (relationship is String and relationship in NpcMemory.RELATIONSHIPS):
			errors.append("field \"relationship\" %s is not one of %s"
					% [_show(relationship), ", ".join(PackedStringArray(NpcMemory.RELATIONSHIPS))])
	var is_outcome: bool = cond.get("variant") is String and cond["variant"] == NpcMemory.VARIANT_OUTCOME
	for extra: String in ["outcome", "tone"]:
		if cond.has(extra) and not is_outcome:
			errors.append("field \"%s\" is only allowed with \"variant\": \"outcome\"" % extra)
	if cond.has("outcome"):
		var outcome: Variant = cond["outcome"]
		if not (outcome is String and not outcome.is_empty()):
			errors.append("field \"outcome\" must be a non-empty string, got %s" % _show(outcome))
	if cond.has("tone"):
		var tone: Variant = cond["tone"]
		if not (tone is String and tone in NpcMemory.TONES):
			errors.append("field \"tone\" %s is not one of %s"
					% [_show(tone), ", ".join(PackedStringArray(NpcMemory.TONES))])
	return errors


## Messages for an `npc_event` effect dictionary (`{"npc_event": body}`), empty when valid.
static func validate_effect(effect: Dictionary) -> PackedStringArray:
	var errors := PackedStringArray()
	var body: Variant = effect.get(EFFECT_KEY)
	if not body is Dictionary:
		errors.append("body must be an object, got %s" % _show(body))
		return errors
	for key: Variant in effect:
		if key != EFFECT_KEY:
			errors.append("unknown key %s" % _show(key))
	for key: Variant in body:
		if not (key is String and key in EFFECT_KEYS):
			errors.append("body: unknown key %s" % _show(key))
	if not body.has("npc"):
		errors.append("body: missing field \"npc\"")
	elif not NpcMemory.is_valid_id(body["npc"]):
		errors.append("body: field \"npc\" must be a snake_case id, got %s" % _show(body["npc"]))
	var bodies: Array[String] = []
	for name: String in EFFECT_BODIES:
		if body.has(name):
			bodies.append(name)
	if bodies.is_empty():
		errors.append("body: needs exactly one of \"acknowledge\", \"met\", \"interaction\", has none")
	elif bodies.size() > 1:
		errors.append("body: needs exactly one of \"acknowledge\", \"met\", \"interaction\", has %s"
				% ", ".join(PackedStringArray(bodies)))
	if body.has("acknowledge") and not NpcMemory.is_valid_id(body["acknowledge"]):
		errors.append("body: field \"acknowledge\" must be a snake_case concern id, got %s"
				% _show(body["acknowledge"]))
	if body.has("met") and not (body["met"] is bool and body["met"] == true):
		errors.append("body: field \"met\" must be true, got %s" % _show(body["met"]))
	if body.has("interaction") and not body["interaction"] is Dictionary:
		errors.append("body: field \"interaction\" must be an object, got %s" % _show(body["interaction"]))
	return errors


# --- Evaluator and applier (bound to the memory; the dialogue state is ignored) ---

## Runs on an already validated condition (the rules object validates first).
static func _evaluate(cond: Dictionary, _state: Object, memory: NpcMemory) -> bool:
	var id: String = cond["npc"]
	if cond.has("variant"):
		var picked: Dictionary = memory.select_variant(id)
		if picked.get("variant") != cond["variant"]:
			return false
		if cond.has("outcome") and picked.get("outcome") != cond["outcome"]:
			return false
		if cond.has("tone") and picked.get("tone") != cond["tone"]:
			return false
		return true
	if cond.has("tag"):
		return memory.has_tag(id, cond["tag"])
	return memory.get_relationship(id) == cond["relationship"]


## Runs on an already validated effect. Returns {"npc_event": form, "npc": id, "applied": bool}.
static func _apply(effect: Dictionary, _state: Object, memory: NpcMemory) -> Dictionary:
	var body: Dictionary = effect[EFFECT_KEY]
	var id: String = body["npc"]
	var form: String = ""
	var applied: bool = false
	if body.has("acknowledge"):
		form = "acknowledge"
		applied = memory.acknowledge(id, body["acknowledge"])
	elif body.has("met"):
		form = "met"
		applied = memory.record_met(id)
	else:
		form = "interaction"
		var interaction: Dictionary = body["interaction"].duplicate(true)
		applied = memory.record_interaction(id, interaction)
	return {"npc_event": form, "npc": id, "applied": applied}


static func _show(value: Variant) -> String:
	if value is String:
		return "\"%s\"" % value
	return var_to_str(value) if not value is Object else str(value)

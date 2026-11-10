## Dialogue conditions and effects (design dialogue-m1 §4, DECISIONS D-030): one registry that
## validates and evaluates conditions and applies effects, holding the built-in forms below.
## The dialogue loader validates data through an instance, and the runner evaluates and applies
## through the same instance. RefCounted, pure and deterministic: no RNG, no node, UI or autoload
## access (D-014). Reference it as
## `const DialogueRules := preload("res://scripts/dialogue/dialogue_rules.gd")` (D-017).
##
## A condition or an effect is a Dictionary with String keys. It is identified by the ONE
## registered key it contains (its form key). Any other key must be a parameter of that form.
## Zero form keys, two form keys, or a key that isn't a parameter is a validation error.
##
## Built-in conditions, `evaluate(cond, state) -> bool`:
##   {"flag": id}                  state.get_flag(id) is true (a missing flag is null)
##   {"flag": id, "is": v}         state.get_flag(id) equals v
##   {"stat": name, <op>: n}       state.puppy.get_stat(name) <op> n. Exactly one op of gte / gt /
##                                 lte / lt, name one of PuppyState.STATS, n a number.
##   {"temperament": id | [ids]}   state.puppy.temperament_id is id (or one of ids)
##   {"all": [conds]}              every cond holds (an empty list is true)
##   {"any": [conds]}              some cond holds (an empty list is false)
##   {"not": cond}                 cond does not hold
## Ids are non-empty Strings. Equality ("flag", "is") is strict on type, except that int and
## float compare by value (JSON numbers are floats). Breed and fur are deliberately not
## conditions: they are cosmetic only (01 §2B).
##
## Built-in effects, `apply(effect, state) -> Dictionary` (the actual changes):
##   {"set_flag": id}              state.set_flag(id, true), returns {id: true}
##   {"set_flag": id, "value": v}  state.set_flag(id, v), returns {id: v}
##   {"stats": {name: delta, ...}} state.puppy.apply(deltas), clamped by PuppyState. Returns its
##                                 {stat: actual change}. A stat that didn't move is absent.
##                                 Names from PuppyState.STATS, deltas numbers, at least one.
##
## `state` is duck-typed: `get_flag(id, default)`, `set_flag(id, value)`, and a `puppy` property
## (a PuppyState: `get_stat`, `temperament_id`, `apply`). The game passes the GameState autoload.
## Tests pass a fresh `preload("res://scripts/core/game_state.gd").new()`.
##
## evaluate() never errors: an invalid condition, a null state or puppy, or a state without the
## needed member gives false. So a never-set flag, or a stat or temperament the puppy lacks, is
## false (and `not` of it is true). Errors are reported only by the validators.
## apply() on an invalid effect, or a state without the needed member, warns, changes nothing and
## returns {}.
## validate_condition() / validate_effect() return one message per problem (nested problems are
## prefixed with their path, e.g. "all[1].not: ..."), or an empty list when valid. Callers add the
## file, dialogue and node to the messages.
##
## Extension point (npc-m2, 03 §8): register_condition(key, evaluator, validator) and
## register_effect(key, applier, validator) add a form on this instance.
##   evaluator: func(cond: Dictionary, state: Object) -> bool
##   applier:   func(effect: Dictionary, state: Object) -> Dictionary (the actual changes)
##   validator: func(cond_or_effect: Dictionary) -> PackedStringArray (optional; it also decides
##              which extra keys the form accepts. Without one, any extra keys are accepted.)
## A custom form is validated by its validator (only if the dict has exactly one form key) and
## run only once valid. Registering a built-in form key, or a built-in parameter name ("is",
## "gte", "value", ...), is refused with a warning (returns false). Registering a custom key again
## replaces it (returns true).
extends RefCounted

const PuppyState := preload("res://scripts/core/puppy_state.gd")

const COMPARATORS: Array[String] = ["gte", "gt", "lte", "lt"]
## Built-in condition form key -> its parameter keys.
const CONDITION_PARAMS: Dictionary = {
	"flag": ["is"],
	"stat": ["gte", "gt", "lte", "lt"],
	"temperament": [],
	"all": [],
	"any": [],
	"not": [],
}
## Built-in effect form key -> its parameter keys.
const EFFECT_PARAMS: Dictionary = {
	"set_flag": ["value"],
	"stats": [],
}
## Nesting deeper than this is a validation error (guards against runaway recursion).
const MAX_DEPTH: int = 32

## key -> {"run": Callable, "validate": Callable}
var _custom_conditions: Dictionary = {}
var _custom_effects: Dictionary = {}


# --- Registry ---

func register_condition(key: String, evaluator: Callable, validator: Callable = Callable()) -> bool:
	return _register(_custom_conditions, CONDITION_PARAMS, "condition", key, evaluator, validator)


func register_effect(key: String, applier: Callable, validator: Callable = Callable()) -> bool:
	return _register(_custom_effects, EFFECT_PARAMS, "effect", key, applier, validator)


func has_condition(key: String) -> bool:
	return CONDITION_PARAMS.has(key) or _custom_conditions.has(key)


func has_effect(key: String) -> bool:
	return EFFECT_PARAMS.has(key) or _custom_effects.has(key)


# --- Conditions ---

func validate_condition(cond: Variant) -> PackedStringArray:
	var errors := PackedStringArray()
	_validate_condition(cond, "", 0, errors)
	return errors


func evaluate(cond: Variant, state: Object) -> bool:
	if not validate_condition(cond).is_empty():
		return false
	return _eval(cond, state)


# --- Effects ---

func validate_effect(effect: Variant) -> PackedStringArray:
	var errors := PackedStringArray()
	var form: String = _form_key(effect, EFFECT_PARAMS, _custom_effects, "effect", "", errors)
	if form.is_empty():
		return errors
	var params: Dictionary = effect
	match form:
		"set_flag":
			_check_id(params["set_flag"], "set_flag", "", errors)
		"stats":
			var deltas: Variant = params["stats"]
			if not deltas is Dictionary:
				errors.append("stats must be an object of {stat: number}, got %s" % _fmt(deltas))
			elif deltas.is_empty():
				errors.append("stats is empty")
			else:
				for stat: Variant in deltas:
					_check_stat_name(stat, "stats", "", errors)
					if not _is_number(deltas[stat]):
						errors.append("stats delta for %s must be a number, got %s" % [_fmt(stat), _fmt(deltas[stat])])
		_:
			_run_custom_validator(_custom_effects[form], form, params, "", errors)
	return errors


func apply(effect: Variant, state: Object) -> Dictionary:
	var errors: PackedStringArray = validate_effect(effect)
	if not errors.is_empty():
		push_warning("DialogueRules.apply: invalid effect %s ignored: %s" % [_fmt(effect), "; ".join(errors)])
		return {}
	var params: Dictionary = effect
	var form: String = _found_form(params, EFFECT_PARAMS, _custom_effects)
	match form:
		"set_flag":
			if state == null or not state.has_method("set_flag"):
				push_warning("DialogueRules.apply: state has no set_flag, %s ignored" % _fmt(effect))
				return {}
			var value: Variant = params.get("value", true)
			if value is Array or value is Dictionary:
				value = value.duplicate(true)
			state.set_flag(params["set_flag"], value)
			return {params["set_flag"]: value}
		"stats":
			var puppy: Variant = _puppy_of(state)
			if puppy == null or not puppy.has_method("apply"):
				push_warning("DialogueRules.apply: state has no puppy, %s ignored" % _fmt(effect))
				return {}
			var changes: Variant = puppy.apply(params["stats"].duplicate(true))
			return changes if changes is Dictionary else {}
		_:
			var result: Variant = _custom_effects[form]["run"].call(params, state)
			return result if result is Dictionary else {}


# --- Internals: registration ---

func _register(registry: Dictionary, builtins: Dictionary, kind: String, key: String,
		run: Callable, validator: Callable) -> bool:
	if key.is_empty():
		push_warning("DialogueRules.register_%s: empty key refused" % kind)
		return false
	if builtins.has(key):
		push_warning("DialogueRules.register_%s: \"%s\" is a built-in %s and can't be replaced" % [kind, key, kind])
		return false
	for form: String in builtins:
		if key in builtins[form]:
			push_warning("DialogueRules.register_%s: \"%s\" is a parameter of built-in \"%s\" and can't be a form key" % [kind, key, form])
			return false
	if not run.is_valid():
		push_warning("DialogueRules.register_%s: \"%s\" needs a valid callable" % [kind, key])
		return false
	registry[key] = {"run": run, "validate": validator}
	return true


# --- Internals: conditions ---

func _validate_condition(cond: Variant, path: String, depth: int, errors: PackedStringArray) -> void:
	if depth > MAX_DEPTH:
		errors.append(_at(path, "conditions nest deeper than %d levels" % MAX_DEPTH))
		return
	var form: String = _form_key(cond, CONDITION_PARAMS, _custom_conditions, "condition", path, errors)
	if form.is_empty():
		return
	var params: Dictionary = cond
	match form:
		"flag":
			_check_id(params["flag"], "flag", path, errors)
		"stat":
			_check_stat_name(params["stat"], "stat", path, errors)
			var ops: Array[String] = []
			for op: String in COMPARATORS:
				if params.has(op):
					ops.append(op)
			if ops.is_empty():
				errors.append(_at(path, "stat needs one comparator (%s)" % ", ".join(PackedStringArray(COMPARATORS))))
			elif ops.size() > 1:
				errors.append(_at(path, "stat has more than one comparator: %s" % ", ".join(PackedStringArray(ops))))
			else:
				var threshold: Variant = params[ops[0]]
				if not _is_number(threshold):
					errors.append(_at(path, "stat %s threshold must be a number, got %s" % [ops[0], _fmt(threshold)]))
		"temperament":
			var value: Variant = params["temperament"]
			if value is Array:
				if value.is_empty():
					errors.append(_at(path, "temperament list is empty"))
				for i in value.size():
					_check_id(value[i], "temperament[%d]" % i, path, errors)
			else:
				_check_id(value, "temperament", path, errors)
		"all", "any":
			var list: Variant = params[form]
			if not list is Array:
				errors.append(_at(path, "%s must be a list of conditions, got %s" % [form, _fmt(list)]))
				return
			for i in list.size():
				_validate_condition(list[i], _join(path, "%s[%d]" % [form, i]), depth + 1, errors)
		"not":
			_validate_condition(params["not"], _join(path, "not"), depth + 1, errors)
		_:
			_run_custom_validator(_custom_conditions[form], form, params, path, errors)


## Evaluates a condition already known to be valid.
func _eval(cond: Dictionary, state: Object) -> bool:
	var form: String = _found_form(cond, CONDITION_PARAMS, _custom_conditions)
	match form:
		"flag":
			if state == null or not state.has_method("get_flag"):
				return false
			return _same(state.get_flag(cond["flag"], null), cond.get("is", true))
		"stat":
			var puppy: Variant = _puppy_of(state)
			if puppy == null or not puppy.has_method("get_stat"):
				return false
			var value: float = float(puppy.get_stat(cond["stat"]))
			for op: String in COMPARATORS:
				if cond.has(op):
					var n: float = float(cond[op])
					match op:
						"gte": return value >= n
						"gt": return value > n
						"lte": return value <= n
						"lt": return value < n
			return false
		"temperament":
			var puppy: Variant = _puppy_of(state)
			if puppy == null:
				return false
			var current: Variant = puppy.get("temperament_id")
			if not current is String or current.is_empty():
				return false
			var wanted: Variant = cond["temperament"]
			return current in wanted if wanted is Array else current == wanted
		"all":
			for child: Dictionary in cond["all"]:
				if not _eval(child, state):
					return false
			return true
		"any":
			for child: Dictionary in cond["any"]:
				if _eval(child, state):
					return true
			return false
		"not":
			return not _eval(cond["not"], state)
		_:
			return _same(_custom_conditions[form]["run"].call(cond, state), true)


# --- Internals: shared ---

## Returns the dict's one form key, or "" after appending errors (not a dict, non-String keys,
## no form key, two form keys, or a built-in form's unexpected extra key).
func _form_key(value: Variant, builtins: Dictionary, customs: Dictionary, kind: String,
		path: String, errors: PackedStringArray) -> String:
	if not value is Dictionary:
		errors.append(_at(path, "%s must be an object, got %s" % [kind, _fmt(value)]))
		return ""
	var dict: Dictionary = value
	var forms: Array[String] = []
	var others: Array[String] = []
	for key: Variant in dict:
		if not key is String:
			errors.append(_at(path, "%s key %s is not a string" % [kind, _fmt(key)]))
			return ""
		if builtins.has(key) or customs.has(key):
			forms.append(key)
		else:
			others.append(key)
	if forms.is_empty():
		if others.is_empty():
			errors.append(_at(path, "%s is empty" % kind))
		else:
			errors.append(_at(path, "unknown %s key %s" % [kind, ", ".join(PackedStringArray(others.map(_fmt)))]))
		return ""
	if forms.size() > 1:
		errors.append(_at(path, "%s has more than one form key: %s" % [kind, ", ".join(PackedStringArray(forms))]))
		return ""
	var form: String = forms[0]
	if builtins.has(form):
		var unexpected: Array[String] = []
		for key: String in others:
			if not key in builtins[form]:
				unexpected.append(key)
		if not unexpected.is_empty():
			errors.append(_at(path, "unknown key %s for %s \"%s\"" % [", ".join(PackedStringArray(unexpected.map(_fmt))), kind, form]))
			return ""
	return form


## The form key of a dict already known to be valid.
func _found_form(dict: Dictionary, builtins: Dictionary, customs: Dictionary) -> String:
	for key: Variant in dict:
		if builtins.has(key) or customs.has(key):
			return key
	return ""


func _run_custom_validator(entry: Dictionary, form: String, params: Dictionary, path: String,
		errors: PackedStringArray) -> void:
	var validator: Callable = entry["validate"]
	if not validator.is_valid():
		return
	var result: Variant = validator.call(params)
	if result is PackedStringArray or result is Array:
		for message: Variant in result:
			errors.append(_at(path, "%s: %s" % [form, str(message)]))
	else:
		errors.append(_at(path, "%s: validator returned %s, not a list of messages" % [form, _fmt(result)]))


func _check_id(value: Variant, what: String, path: String, errors: PackedStringArray) -> void:
	if not value is String:
		errors.append(_at(path, "%s id must be a string, got %s" % [what, _fmt(value)]))
	elif value.strip_edges().is_empty():
		errors.append(_at(path, "%s id is empty" % what))


func _check_stat_name(value: Variant, what: String, path: String, errors: PackedStringArray) -> void:
	if not (value is String and value in PuppyState.STATS):
		errors.append(_at(path, "%s %s is not one of %s" % [what, _fmt(value), ", ".join(PackedStringArray(PuppyState.STATS))]))


func _puppy_of(state: Object) -> Variant:
	if state == null:
		return null
	var puppy: Variant = state.get("puppy")
	return puppy if puppy is Object else null


## Strict equality without runtime errors: same type, except int and float compare by value.
static func _same(a: Variant, b: Variant) -> bool:
	if _is_number(a) and _is_number(b):
		return float(a) == float(b)
	return typeof(a) == typeof(b) and a == b


static func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT


static func _fmt(value: Variant) -> String:
	if value is String:
		return "\"%s\"" % value
	return var_to_str(value) if not value is Object else str(value)


static func _join(path: String, part: String) -> String:
	return part if path.is_empty() else "%s.%s" % [path, part]


static func _at(path: String, message: String) -> String:
	return message if path.is_empty() else "%s: %s" % [path, message]

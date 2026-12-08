## DayData (day-flow T3): the D-027 loader for data/day/day.json, the one data file of the day lane
## (design §4, §5): the end-of-walk prompt, the homecoming narration, the end-card text, the
## stat-delta thresholds, the discovery names and hints, the NPC ids the reflection reads and the
## four ordered reflection rule lists. A RefCounted with no autoload and no RNG. Reference it as
## `const DayData := preload("res://scripts/day/day_data.gd")` (D-017). Modeled on NeedsData and
## BehaviorData. The engine that reads the rules is ReflectionRules (a later task).
##
## File shape (every key starting with "_" is a comment and is ignored anywhere):
##   "prompt":      {question, yes, not_yet}                       non-empty strings, no slots
##   "homecoming":  {bed, beside, sit, none}                       one narration line per verified home;
##                                                                 slot {puppy} allowed
##   "card":        {title, continue, thanks, back, quit}          non-empty strings; {puppy} in title only
##   "thresholds":  {bond, confidence, social_comfort, energy, stress}   numbers > 0 (|delta| >= value
##                                                                 means up or down, else same)
##   "discoveries": [{id, name, hint}, ...]   id snake_case and unique, name and hint non-empty; the
##                                            order is the fixed order for {found} and {missing_hint}
##   "npcs":        [snake_case id, ...]      the npc ids the reflection reads (unique)
##   "reflection":  {did: [Rule...], responded: [...], changed: [...], next: [...]}
## Rule = {"when": {...}, "text": String}. The first rule of a list whose `when` matches wins (the
## engine decides that). Comment keys inside `when` are dropped on load. `when` keys, all ANDed, an empty {} matches anything:
##   outcome        non-empty String, or a non-empty Array of them
##   tags_all, tags_any, tags_none   non-empty Array of snake_case Strings
##   encounter      "completed" | "not_completed"
##   park           bool
##   discoveries    "none" | "some" | "all"
##   home           one of HOMES, or a non-empty Array of them
##   delta          {stat: "up" | "down" | "same"}, stat one of the five PuppyState stats
##   familiarity    {subject snake_case: "met" | "comfortable"} (the stored level is AT LEAST that)
##   npc            {npc_id snake_case: {exists: bool, met: bool, tone: "positive" | "calm" |
##                  "stressful", tags_any: non-empty Array of snake_case Strings}}, every sub-key optional
## Text slots: {puppy}, {found}, {missing_hint} in rule texts; any other {word} is an error. A text
## is a non-empty String.
##
## Loading never crashes or half-applies (D-027). The whole file is validated into a staging copy
## and only then adopted. A missing, unreadable or non-JSON file, or a root that is not an object,
## is push_error'ed naming the file, recorded in get_errors(), and EVERY built-in fallback is used.
## Otherwise a missing, wrong-typed or invalid section is reported (file and section name) and that
## section falls back; in `discoveries` and `npcs` a bad or duplicate entry is reported by index and
## skipped, the good entries stay. A bad rule (wrong type, unknown `when` key, bad `when` value,
## unknown slot, empty text) is reported with the file, the list and the rule index and only that
## rule is skipped. A rule list that is missing, not an array, or does not END with an empty-`when`
## rule (after skipping bad rules) is reported and the built-in fallback rule for that line is
## appended, so every list always ends with an empty-`when` rule and every line yields something.
## Unknown top-level and section keys are reported and ignored (an unknown `when` key skips its rule). `DayData.new()` with no data behaves as if everything were missing: the
## built-in fallbacks (neutral, they claim nothing).
##
## API (every accessor returns copies):
##   DayData.load_default() / load_file(path) / from_data(dict, source := "<data>")
##   get_errors() -> PackedStringArray
##   get_prompt() -> Dictionary                 {question, yes, not_yet}
##   get_homecoming_line(home) -> String        home in HOMES; an unknown value warns and gives the "none" line
##   get_card() -> Dictionary                   {title, continue, thanks, back, quit}
##   get_thresholds() -> Dictionary             {stat: float}
##   get_discoveries() -> Array[Dictionary]     [{id, name, hint}] in file order
##   get_npc_ids() -> Array[String]
##   get_rules(line) -> Array[Dictionary]       line in LINES; [{when: Dictionary, text: String}]; an
##                                              unknown line warns and gives []
extends RefCounted

const Self := preload("res://scripts/day/day_data.gd")
const PuppyState := preload("res://scripts/core/puppy_state.gd")

const DEFAULT_PATH: String = "res://data/day/day.json"

const LINES: Array[String] = ["did", "responded", "changed", "next"]
const HOMES: Array[String] = ["bed", "beside", "sit", "none"]
const WHEN_KEYS: Array[String] = [
	"outcome", "tags_all", "tags_any", "tags_none", "encounter", "park", "discoveries", "home",
	"delta", "familiarity", "npc",
]
const SLOTS: Array[String] = ["puppy", "found", "missing_hint"]

const SECTIONS: Array[String] = [
	"prompt", "homecoming", "card", "thresholds", "discoveries", "npcs", "reflection",
]
const PROMPT_KEYS: Array[String] = ["question", "yes", "not_yet"]
const CARD_KEYS: Array[String] = ["title", "continue", "thanks", "back", "quit"]
const NPC_SUB_KEYS: Array[String] = ["exists", "met", "tone", "tags_any"]
const DISCOVERY_KEYS: Array[String] = ["id", "name", "hint"]

const ENCOUNTER_VALUES: Array[String] = ["completed", "not_completed"]
const DISCOVERIES_VALUES: Array[String] = ["none", "some", "all"]
const DELTA_VALUES: Array[String] = ["up", "down", "same"]
const FAMILIARITY_VALUES: Array[String] = ["met", "comfortable"]
const TONE_VALUES: Array[String] = ["positive", "calm", "stressful"]

## Built-in values, neutral wording that claims nothing. Used for any section the file does not
## provide validly. The shipped file repeats the prompt, homecoming, card and threshold values.
const FALLBACK_PROMPT: Dictionary = {
	"question": "Done with the walk for today?",
	"yes": "Yes",
	"not_yet": "Not yet",
}
const FALLBACK_HOMECOMING: Dictionary = {
	"bed": "{puppy} wanders over to its bed and settles in to rest.",
	"beside": "{puppy} curls up near you.",
	"sit": "{puppy} sits down beside you, happy to be home.",
	"none": "{puppy} is home with you.",
}
const FALLBACK_CARD: Dictionary = {
	"title": "{puppy}'s first walk",
	"continue": "Continue",
	"thanks": "Thanks for playing",
	"back": "Back to the menu",
	"quit": "Quit",
}
const FALLBACK_THRESHOLD: float = 3.0
const FALLBACK_TEXTS: Dictionary = {
	"did": "You took {puppy} out for a walk around the neighborhood.",
	"responded": "{puppy} came home with you.",
	"changed": "A calm first walk is a fine start.",
	"next": "Next time, try a different route and see what changes.",
}

var _prompt: Dictionary = FALLBACK_PROMPT.duplicate()
var _homecoming: Dictionary = FALLBACK_HOMECOMING.duplicate()
var _card: Dictionary = FALLBACK_CARD.duplicate()
var _thresholds: Dictionary = {}
var _discoveries: Array[Dictionary] = []
var _npcs: Array[String] = []
var _rules: Dictionary = {}
var _errors: PackedStringArray = PackedStringArray()


func _init() -> void:
	for stat: String in PuppyState.STATS:
		_thresholds[stat] = FALLBACK_THRESHOLD
	for line: String in LINES:
		_rules[line] = [_fallback_rule(line)]


## Loads data/day/day.json.
static func load_default() -> Self:
	return load_file(DEFAULT_PATH)


## Loads the file at `path` (tests point this at fixtures). Never fails: problems are reported
## through push_error and get_errors(), and the affected parts keep their built-in values.
static func load_file(path: String) -> Self:
	var data: Self = new()
	var root: Variant = data._read_root(path)
	if root is Dictionary:
		data._apply(root, path)
	return data


## Validates an already parsed root object. `source` names it in error messages. Same rules and
## fallbacks as load_file.
static func from_data(data: Dictionary, source: String = "<data>") -> Self:
	var result: Self = new()
	result._apply(data, source)
	return result


## Every validation message from loading, in order. Empty when the file is fully valid.
func get_errors() -> PackedStringArray:
	return _errors.duplicate()


func get_prompt() -> Dictionary:
	return _prompt.duplicate()


## The narration line for the verified `home` value (one of HOMES). An unknown value warns and
## gives the "none" line, which claims no behavior.
func get_homecoming_line(home: String) -> String:
	if not home in HOMES:
		push_warning("DayData: unknown home \"%s\"; using the \"none\" line" % home)
		return _homecoming["none"]
	return _homecoming[home]


func get_card() -> Dictionary:
	return _card.duplicate()


## {stat: float} for the five PuppyState stats.
func get_thresholds() -> Dictionary:
	return _thresholds.duplicate()


## [{id, name, hint}] in the fixed order.
func get_discoveries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry: Dictionary in _discoveries:
		out.append(entry.duplicate())
	return out


func get_npc_ids() -> Array[String]:
	return _npcs.duplicate()


## The rules of `line` (one of LINES), in order, each {"when": Dictionary, "text": String}. The
## last one always has an empty `when`. An unknown line warns and gives [].
func get_rules(line: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not line in LINES:
		push_warning("DayData: unknown reflection line \"%s\"" % line)
		return out
	for rule: Dictionary in _rules[line]:
		out.append(rule.duplicate(true))
	return out


## True for a snake_case id: a-z start, then a-z, 0-9, and single underscores between parts.
static func is_snake_case(value: Variant) -> bool:
	if not value is String or value.is_empty():
		return false
	var re: RegEx = RegEx.new()
	re.compile("^[a-z][a-z0-9]*(_[a-z0-9]+)*$")
	return re.search(value) != null


static func _fallback_rule(line: String) -> Dictionary:
	return {"when": {}, "text": FALLBACK_TEXTS[line]}


# --- loading -------------------------------------------------------------------------------------


## The parsed root object, or null after reporting why there is none.
func _read_root(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		_error(path, "(file)", "file not found; using the built-in fallbacks")
		return null
	var json: JSON = JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		_error(path, "(file)", "invalid JSON at line %d: %s; using the built-in fallbacks" % [json.get_error_line(), json.get_error_message()])
		return null
	if not json.data is Dictionary:
		_error(path, "(file)", "root is not a JSON object; using the built-in fallbacks")
		return null
	return json.data


## Validates every section into a fresh DayData-shaped staging copy and adopts it only at the end.
func _apply(root: Dictionary, source: String) -> void:
	var staged: Self = new()
	_check_unknown_keys(root, SECTIONS, source, "")
	staged._prompt = _load_strings(root, "prompt", PROMPT_KEYS, [], source, FALLBACK_PROMPT)
	staged._homecoming = _load_strings(root, "homecoming", HOMES, ["puppy"], source, FALLBACK_HOMECOMING)
	staged._card = _load_card(root, source)
	staged._thresholds = _load_thresholds(root, source)
	staged._discoveries = _load_discoveries(root, source)
	staged._npcs = _load_npcs(root, source)
	staged._rules = _load_reflection(root, source)
	_prompt = staged._prompt
	_homecoming = staged._homecoming
	_card = staged._card
	_thresholds = staged._thresholds
	_discoveries = staged._discoveries
	_npcs = staged._npcs
	_rules = staged._rules


## A section object of non-empty strings. Any problem in the section reports it and the whole
## section falls back. `slots` are the {slot} names its texts may use.
func _load_strings(root: Dictionary, section: String, keys: Array[String], slots: Array[String], source: String, fallback: Dictionary) -> Dictionary:
	var table: Variant = _section(root, section, source)
	if not table is Dictionary:
		return fallback.duplicate()
	var out: Dictionary = {}
	var ok: bool = true
	_check_unknown_keys(table, keys, source, section + ".")
	for key: String in keys:
		var where: String = "%s.%s" % [section, key]
		if not table.has(key):
			_error(source, where, "missing key; section %s falls back" % section)
			ok = false
			continue
		var problem: String = _text_problem(table[key], slots)
		if not problem.is_empty():
			_error(source, where, "%s; section %s falls back" % [problem, section])
			ok = false
			continue
		out[key] = table[key]
	return out if ok else fallback.duplicate()


## The card is a strings section where only `title` may use {puppy}.
func _load_card(root: Dictionary, source: String) -> Dictionary:
	var table: Variant = _section(root, "card", source)
	if not table is Dictionary:
		return FALLBACK_CARD.duplicate()
	var out: Dictionary = {}
	var ok: bool = true
	_check_unknown_keys(table, CARD_KEYS, source, "card.")
	for key: String in CARD_KEYS:
		var where: String = "card." + key
		if not table.has(key):
			_error(source, where, "missing key; section card falls back")
			ok = false
			continue
		var slots: Array[String] = []
		if key == "title":
			slots.append("puppy")
		var problem: String = _text_problem(table[key], slots)
		if not problem.is_empty():
			_error(source, where, "%s; section card falls back" % problem)
			ok = false
			continue
		out[key] = table[key]
	return out if ok else FALLBACK_CARD.duplicate()


func _load_thresholds(root: Dictionary, source: String) -> Dictionary:
	var fallback: Dictionary = {}
	for stat: String in PuppyState.STATS:
		fallback[stat] = FALLBACK_THRESHOLD
	var table: Variant = _section(root, "thresholds", source)
	if not table is Dictionary:
		return fallback
	var out: Dictionary = {}
	var ok: bool = true
	_check_unknown_keys(table, PuppyState.STATS, source, "thresholds.")
	for stat: String in PuppyState.STATS:
		var where: String = "thresholds." + stat
		if not table.has(stat):
			_error(source, where, "missing key; section thresholds falls back")
			ok = false
			continue
		var value: Variant = table[stat]
		if not (value is float or value is int):
			_error(source, where, "has the wrong type (expected a number); section thresholds falls back")
			ok = false
		elif float(value) <= 0.0:
			_error(source, where, "must be > 0 (got %s); section thresholds falls back" % value)
			ok = false
		else:
			out[stat] = float(value)
	return out if ok else fallback


## Bad or duplicate entries are reported by index and skipped; the good ones stay in file order.
func _load_discoveries(root: Dictionary, source: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var list: Variant = _section(root, "discoveries", source, true)
	if not list is Array:
		return out
	var seen: Array[String] = []
	for i: int in range(list.size()):
		var where: String = "discoveries[%d]" % i
		var entry: Variant = list[i]
		if not entry is Dictionary:
			_error(source, where, "entry is not an object (entry skipped)")
			continue
		var problem: String = _discovery_problem(entry, source, where)
		if problem.is_empty() and entry["id"] in seen:
			problem = "duplicate id \"%s\"" % entry["id"]
		if not problem.is_empty():
			_error(source, where, "%s (entry skipped)" % problem)
			continue
		seen.append(entry["id"])
		out.append({"id": entry["id"], "name": entry["name"], "hint": entry["hint"]})
	return out


func _discovery_problem(entry: Dictionary, source: String, where: String) -> String:
	for key: Variant in entry:
		var key_name: String = str(key)
		if not (key_name in DISCOVERY_KEYS or key_name.begins_with("_")):
			_error(source, "%s.%s" % [where, key_name], "unknown key (ignored)")
	if not entry.has("id") or not is_snake_case(entry["id"]):
		return "id must be a snake_case string"
	for key: String in ["name", "hint"]:
		if not entry.has(key):
			return "missing key \"%s\"" % key
		var text_problem: String = _text_problem(entry[key], [])
		if not text_problem.is_empty():
			return "%s %s" % [key, text_problem]
	return ""


func _load_npcs(root: Dictionary, source: String) -> Array[String]:
	var out: Array[String] = []
	var list: Variant = _section(root, "npcs", source, true)
	if not list is Array:
		return out
	for i: int in range(list.size()):
		var where: String = "npcs[%d]" % i
		var id: Variant = list[i]
		if not is_snake_case(id):
			_error(source, where, "npc id must be a snake_case string (entry skipped)")
		elif id in out:
			_error(source, where, "duplicate npc id \"%s\" (entry skipped)" % id)
		else:
			out.append(id)
	return out


func _load_reflection(root: Dictionary, source: String) -> Dictionary:
	var out: Dictionary = {}
	var table: Variant = _section(root, "reflection", source)
	if not table is Dictionary:
		for line: String in LINES:
			out[line] = [_fallback_rule(line)]
		return out
	_check_unknown_keys(table, LINES, source, "reflection.")
	for line: String in LINES:
		out[line] = _load_rule_list(table.get(line, null), line, source, table.has(line))
	return out


## One rule list. Bad rules are skipped; a list that does not end in an empty-`when` rule gets the
## built-in fallback rule appended. `present` is false when the key is missing.
func _load_rule_list(list: Variant, line: String, source: String, present: bool) -> Array:
	var where: String = "reflection." + line
	var rules: Array = []
	if not present:
		_error(source, where, "missing list; using the built-in fallback rule")
	elif not list is Array:
		_error(source, where, "has the wrong type (expected an array of rules); using the built-in fallback rule")
	else:
		for i: int in range(list.size()):
			var rule: Variant = list[i]
			var problem: String = _rule_problem(rule)
			if not problem.is_empty():
				_error(source, "%s[%d]" % [where, i], "%s (rule skipped)" % problem)
				continue
			rules.append({"when": _strip_comments(rule["when"]), "text": rule["text"]})
		if not rules.is_empty() and rules[-1]["when"].is_empty():
			return rules
		_error(source, where, "does not end with a rule whose when is empty; appended the built-in fallback rule")
	rules.append(_fallback_rule(line))
	return rules


## A deep copy of a `when` without its comment keys, so "empty" means no conditions at all.
static func _strip_comments(when: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key: Variant in when:
		if not str(key).begins_with("_"):
			out[key] = when[key].duplicate(true) if when[key] is Array or when[key] is Dictionary else when[key]
	return out


# --- validation ----------------------------------------------------------------------------------


## "" when `rule` is a valid {"when": {...}, "text": "..."}, else the first problem found.
func _rule_problem(rule: Variant) -> String:
	if not rule is Dictionary:
		return "rule is not an object"
	for key: Variant in rule:
		var key_name: String = str(key)
		if not (key_name in ["when", "text"] or key_name.begins_with("_")):
			return "unknown rule key \"%s\"" % key_name
	if not rule.has("when"):
		return "missing \"when\""
	if not rule["when"] is Dictionary:
		return "\"when\" is not an object"
	if not rule.has("text"):
		return "missing \"text\""
	var text_problem: String = _text_problem(rule["text"], SLOTS)
	if not text_problem.is_empty():
		return "text " + text_problem
	return _when_problem(rule["when"])


func _when_problem(when: Dictionary) -> String:
	for key: Variant in when:
		var key_name: String = str(key)
		if key_name.begins_with("_"):
			continue
		if not key_name in WHEN_KEYS:
			return "unknown when key \"%s\"" % key_name
		var problem: String = _when_value_problem(key_name, when[key])
		if not problem.is_empty():
			return "bad when value for \"%s\": %s" % [key_name, problem]
	return ""


func _when_value_problem(key: String, value: Variant) -> String:
	match key:
		"outcome":
			return _string_or_list_problem(value, [], false)
		"tags_all", "tags_any", "tags_none":
			return _snake_list_problem(value)
		"encounter":
			return _enum_problem(value, ENCOUNTER_VALUES)
		"park":
			return "" if value is bool else "expected true or false"
		"discoveries":
			return _enum_problem(value, DISCOVERIES_VALUES)
		"home":
			return _string_or_list_problem(value, HOMES, true)
		"delta":
			return _map_problem(value, PuppyState.STATS, DELTA_VALUES)
		"familiarity":
			return _map_problem(value, [], FAMILIARITY_VALUES)
		"npc":
			return _npc_problem(value)
	return "unhandled key"


## A String or a non-empty Array of Strings; `allowed` (when `restrict`) limits the values.
func _string_or_list_problem(value: Variant, allowed: Array[String], restrict: bool) -> String:
	var items: Array = []
	if value is String:
		items = [value]
	elif value is Array and not value.is_empty():
		items = value
	else:
		return "expected a string or a non-empty array of strings"
	for item: Variant in items:
		if not item is String or item.strip_edges().is_empty():
			return "expected only non-empty strings"
		if restrict and not item in allowed:
			return "\"%s\" is not one of %s" % [item, allowed]
	return ""


func _snake_list_problem(value: Variant) -> String:
	if not value is Array or value.is_empty():
		return "expected a non-empty array of snake_case strings"
	for item: Variant in value:
		if not is_snake_case(item):
			return "%s is not a snake_case string" % var_to_str(item)
	return ""


func _enum_problem(value: Variant, allowed: Array[String]) -> String:
	if not value is String or not value in allowed:
		return "expected one of %s (got %s)" % [allowed, var_to_str(value)]
	return ""


## {key: enum value} where keys are `allowed_keys` when given, else any snake_case id.
func _map_problem(value: Variant, allowed_keys: Array[String], allowed_values: Array[String]) -> String:
	if not value is Dictionary:
		return "expected an object"
	for key: Variant in value:
		if allowed_keys.is_empty():
			if not is_snake_case(key):
				return "key %s is not snake_case" % var_to_str(key)
		elif not key in allowed_keys:
			return "unknown key \"%s\" (expected one of %s)" % [key, allowed_keys]
		var problem: String = _enum_problem(value[key], allowed_values)
		if not problem.is_empty():
			return "\"%s\": %s" % [key, problem]
	return ""


func _npc_problem(value: Variant) -> String:
	if not value is Dictionary:
		return "expected an object of npc id to conditions"
	for id: Variant in value:
		if not is_snake_case(id):
			return "npc id %s is not snake_case" % var_to_str(id)
		var cond: Variant = value[id]
		if not cond is Dictionary:
			return "\"%s\": expected an object" % id
		for sub: Variant in cond:
			if not sub in NPC_SUB_KEYS:
				return "\"%s\": unknown key \"%s\"" % [id, sub]
			var problem: String = ""
			match sub:
				"exists", "met":
					problem = "" if cond[sub] is bool else "expected true or false"
				"tone":
					problem = _enum_problem(cond[sub], TONE_VALUES)
				"tags_any":
					problem = _snake_list_problem(cond[sub])
			if not problem.is_empty():
				return "\"%s\".%s: %s" % [id, sub, problem]
	return ""


## "" when `value` is a non-empty String whose {slots} are all in `slots`, else the problem.
static func _text_problem(value: Variant, slots: Array[String]) -> String:
	if not value is String:
		return "has the wrong type (expected a string)"
	if value.strip_edges().is_empty():
		return "is empty"
	var re: RegEx = RegEx.new()
	re.compile("\\{[^{}]*\\}")
	for hit: RegExMatch in re.search_all(value):
		var slot: String = hit.get_string().trim_prefix("{").trim_suffix("}")
		if not slot in slots:
			return "uses unknown slot {%s}" % slot
	return ""


## The section value, or null after reporting it missing or of the wrong type. `is_list` says the
## section is an array rather than an object.
func _section(root: Dictionary, section: String, source: String, is_list: bool = false) -> Variant:
	var shape: String = "an array" if is_list else "an object"
	if not root.has(section):
		_error(source, section, "missing section (expected %s); the section falls back" % shape)
		return null
	var value: Variant = root[section]
	if (is_list and not value is Array) or (not is_list and not value is Dictionary):
		_error(source, section, "section has the wrong type (expected %s); the section falls back" % shape)
		return null
	return value


## Reports keys that are neither in `allowed` nor comments. True when there were none.
func _check_unknown_keys(table: Dictionary, allowed: Array, source: String, prefix: String) -> bool:
	var clean: bool = true
	for key: Variant in table:
		var key_name: String = str(key)
		if not (key_name in allowed or key_name.begins_with("_")):
			_error(source, prefix + key_name, "unknown key (ignored)")
			clean = false
	return clean


func _error(source: String, where: String, problem: String) -> void:
	var message: String = "DayData: %s: %s: %s" % [source, where, problem]
	_errors.append(message)
	push_error(message)

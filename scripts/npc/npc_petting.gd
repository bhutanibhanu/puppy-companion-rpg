## A neighbor's petting scene (npc-m4 T2-T3; design §4; spec 03 §9; DECISIONS D-160, A-100..A-103). Loads the
## deterministic rule table of each scene from data/npcs/petting/<npc_id>.json, resolves a choice against the puppy's
## CURRENT state (pure), records the result once through NpcMemory and gives the small reward only when that record is
## new, and registers the dialogue effect `npc_petting` that does all of that from dialogue data.
## A RefCounted, not an autoload (D-004). Reference it as
## `const NpcPetting := preload("res://scripts/npc/npc_petting.gd")` (D-017). No RNG, no breed, no node access (D-014).
##
## Constructors (static, never fail): load_default() (every *.json in DEFAULT_DIR), load_dir(path), from_data(data, source).
## File format (keys starting with "_" are comments at every level; any other unknown key is an error):
##   npc               the NPC id (snake_case), equal to the file's base name for a real file
##   event_id          non-empty String: the ONE persisted event id of this scene (NpcMemory `completed`)
##   stress_uneasy_at  number 0..100: Stress at or above it means not comfortable, whatever the choice
##   reward            {stat: delta}: only "bond" / "confidence", each a number in (0, REWARD_MAX]; given only for a
##                     comfortable outcome (the approved ceiling, coordination R3). May be {}.
##   choices           {choice_id: choice}, at least one. A choice is EITHER
##                       {"min_confidence": 0..100, "comfortable": record, "uneasy": record}   (contact: the puppy decides)
##                     OR {"always": record}                                                    (no contact, no reward)
##   emotes            {"comfortable": {temperament_id | "default": kind}, "uneasy": {...}}, each with a "default";
##                     kinds are BehaviorData.DOG_EMOTE_KINDS. Style only: never an input to the outcome (spec 08 §2).
## A record is {"outcome": snake_case, "tone": "positive" | "calm", "tags": [snake_case], "familiarity": "" | "met" |
##   "comfortable"}. "stressful" is refused: a boundary or an avoided touch is never a concern (spec 03 §5).
## Validation (D-027): every problem is push_error'ed as "<source>: petting: <problem>" and kept in get_errors(); a file
## with any error is skipped whole; other files still load.
##
## Rules:
##   resolve(npc_id, choice, puppy) -> Dictionary. {} for an unknown npc or choice. `puppy` is duck-typed (get_stat(name),
##     temperament_id; null = Stress 0, Confidence 0, no temperament). For a contact choice:
##     comfortable = stress < stress_uneasy_at AND confidence >= min_confidence; the record is "comfortable" or "uneasy";
##     the emote is emotes[comfortable|uneasy][temperament] else its "default". An "always" choice: comfortable false,
##     emote "". Returns {npc, choice, event_id, contact, comfortable, outcome, tone, tags, emote, reward (the file's reward
##     when comfortable, else {}), interaction (the NpcMemory.record_interaction body)}.
##   perform(memory, state, npc_id, choice, presenter = Callable()) -> Dictionary. resolve() on state.puppy, then
##     memory.record_interaction (all-or-nothing, idempotent by event_id), then ONLY IF that returned true: the reward
##     through state.puppy.apply() and presenter.call(result). Returns the resolve() result plus {ok, applied, stats}
##     (stats = the actual changes). A replay, a retry after the scene finished, or a rejected record changes no stat
##     and presents nothing. Unknown npc or choice: {ok: false, applied: false, stats: {}} and an error.
##   static register(rules, memory, petting, presenter = Callable()) -> bool: adds the effect
##     {"npc_petting": {"npc": id, "choice": choice_id}} to a DialogueRules. Atomic: false (nothing registered) when the
##     rules already have it or an argument is missing. Its validator checks the body against `petting` (a known npc and
##     choice, no other key). Its applier calls perform(memory, state, ...) with the runner's state and returns
##     {npc_petting: choice, npc, applied, outcome}.
## Queries: has(npc_id), list_ids(), get_event_id(npc_id), get_choices(npc_id), get_npc_rules(npc_id) (a copy), get_errors().
extends RefCounted

const Self := preload("res://scripts/npc/npc_petting.gd")
const NpcMemory := preload("res://scripts/npc/npc_memory.gd")
const BehaviorData := preload("res://scripts/puppy/behavior_data.gd")
const DialogueRules := preload("res://scripts/dialogue/dialogue_rules.gd")

const DEFAULT_DIR: String = "res://data/npcs/petting/"
const EFFECT_KEY: String = "npc_petting"
const FILE_KEYS: Array[String] = ["npc", "event_id", "stress_uneasy_at", "reward", "choices", "emotes"]
const CONTACT_KEYS: Array[String] = ["min_confidence", "comfortable", "uneasy"]
const RECORD_KEYS: Array[String] = ["outcome", "tone", "tags", "familiarity"]
const RECORD_TONES: Array[String] = ["positive", "calm"]
const FAMILIARITY_LEVELS: Array[String] = ["", "met", "comfortable"]
const REWARD_STATS: Array[String] = ["bond", "confidence"]
const REWARD_MAX: float = 1.0
const EMOTE_SETS: Array[String] = ["comfortable", "uneasy"]
const DEFAULT_EMOTE_KEY: String = "default"

var _scenes: Dictionary = {}  # npc_id -> validated file (comment keys stripped)
var _errors: PackedStringArray = []


static func load_default() -> Self:
	return load_dir(DEFAULT_DIR)


static func load_dir(path: String) -> Self:
	var out: Self = new()
	if not DirAccess.dir_exists_absolute(path):
		out._error("%s: petting directory not found" % path)
		return out
	var names: Array[String] = []
	for file_name: String in DirAccess.get_files_at(path):
		if file_name.ends_with(".json"):
			names.append(file_name)
	names.sort()
	for file_name: String in names:
		var file_path: String = path.path_join(file_name)
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(file_path))
		if not parsed is Dictionary:
			out._error("%s: petting: not a JSON object" % file_path)
			continue
		out._load(parsed, file_path)
	return out


static func from_data(data: Dictionary, source: String = "<data>") -> Self:
	var out: Self = new()
	out._load(data, source)
	return out


# --- Queries -------------------------------------------------------------------------------------------------------

func has(npc_id: String) -> bool:
	return _scenes.has(npc_id)


func list_ids() -> PackedStringArray:
	var ids: Array = _scenes.keys()
	ids.sort()
	return PackedStringArray(ids)


func get_event_id(npc_id: String) -> String:
	return str(_scenes[npc_id]["event_id"]) if _scenes.has(npc_id) else ""


func get_choices(npc_id: String) -> PackedStringArray:
	if not _scenes.has(npc_id):
		return PackedStringArray()
	var ids: Array = (_scenes[npc_id]["choices"] as Dictionary).keys()
	ids.sort()
	return PackedStringArray(ids)


func get_npc_rules(npc_id: String) -> Dictionary:
	return (_scenes[npc_id] as Dictionary).duplicate(true) if _scenes.has(npc_id) else {}


func get_errors() -> PackedStringArray:
	return _errors.duplicate()


# --- Rules ---------------------------------------------------------------------------------------------------------

func resolve(npc_id: String, choice: String, puppy: Object) -> Dictionary:
	if not _scenes.has(npc_id) or not (_scenes[npc_id]["choices"] as Dictionary).has(choice):
		return {}
	var scene: Dictionary = _scenes[npc_id]
	var def: Dictionary = scene["choices"][choice]
	var contact: bool = not def.has("always")
	var comfortable: bool = false
	var record: Dictionary
	var emote: String = ""
	if contact:
		var stress: float = _stat(puppy, "stress")
		var confidence: float = _stat(puppy, "confidence")
		comfortable = stress < float(scene["stress_uneasy_at"]) and confidence >= float(def["min_confidence"])
		var key: String = "comfortable" if comfortable else "uneasy"
		record = def[key]
		var emotes: Dictionary = scene["emotes"][key]
		var temperament: String = str(puppy.get("temperament_id")) if puppy != null else ""
		emote = str(emotes.get(temperament, emotes[DEFAULT_EMOTE_KEY])) if not temperament.is_empty() \
				else str(emotes[DEFAULT_EMOTE_KEY])
	else:
		record = def["always"]
	var familiarity: Dictionary = {}
	if not str(record["familiarity"]).is_empty():
		familiarity[npc_id] = str(record["familiarity"])
	var tags: Array[String] = []
	for tag: Variant in record["tags"]:
		tags.append(str(tag))
	return {
		"npc": npc_id, "choice": choice, "event_id": str(scene["event_id"]), "contact": contact,
		"comfortable": comfortable, "outcome": str(record["outcome"]), "tone": str(record["tone"]),
		"tags": tags.duplicate(), "emote": emote,
		"reward": (scene["reward"] as Dictionary).duplicate() if comfortable else {},
		"interaction": {"event_id": str(scene["event_id"]), "outcome": str(record["outcome"]),
				"tone": str(record["tone"]), "tags": tags.duplicate(), "familiarity": familiarity},
	}


func perform(memory: NpcMemory, state: Object, npc_id: String, choice: String,
		presenter: Callable = Callable()) -> Dictionary:
	var puppy: Object = state.get("puppy") if state != null else null
	var result: Dictionary = resolve(npc_id, choice, puppy)
	if result.is_empty() or memory == null:
		_error("petting: perform: unknown npc '%s' or choice '%s' (or no memory); nothing recorded" % [npc_id, choice])
		return {"ok": false, "applied": false, "stats": {}}
	result["ok"] = true
	result["applied"] = memory.record_interaction(npc_id, result["interaction"])
	result["stats"] = {}
	if not result["applied"]:
		return result  # a replay, a retry after the scene finished, or a rejected record: nothing else happens
	if not (result["reward"] as Dictionary).is_empty() and puppy != null and puppy.has_method("apply"):
		result["stats"] = puppy.call("apply", result["reward"])
	if presenter.is_valid():
		presenter.call(result.duplicate(true))
	return result


static func register(rules: DialogueRules, memory: NpcMemory, petting: Self, presenter: Callable = Callable()) -> bool:
	if rules == null or memory == null or petting == null or rules.has_effect(EFFECT_KEY):
		return false
	var applier := func(effect: Dictionary, state: Object) -> Dictionary:
		var body: Dictionary = effect[EFFECT_KEY]
		var npc_id: String = str(body["npc"])
		var result: Dictionary = petting.perform(memory, state, npc_id, str(body["choice"]), presenter)
		return {EFFECT_KEY: str(body["choice"]), "npc": npc_id, "applied": bool(result.get("applied", false)),
				"outcome": str(result.get("outcome", ""))}
	var validator := func(effect: Dictionary) -> PackedStringArray:
		return petting.validate_effect_body(effect.get(EFFECT_KEY))
	return rules.register_effect(EFFECT_KEY, applier, validator)


## Problems with an `npc_petting` effect body (empty = valid).
func validate_effect_body(body: Variant) -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()
	if not body is Dictionary:
		problems.append("npc_petting must be an object {npc, choice}")
		return problems
	for key: Variant in body:
		if not str(key) in ["npc", "choice"]:
			problems.append("npc_petting: unknown key \"%s\"" % key)
	var npc_id: Variant = body.get("npc")
	if not npc_id is String or not has(npc_id):
		problems.append("npc_petting: npc %s has no petting rules" % var_to_str(npc_id))
	elif not body.get("choice") is String or not str(body["choice"]) in get_choices(npc_id):
		problems.append("npc_petting: choice %s is not one of %s" % [var_to_str(body.get("choice")), get_choices(npc_id)])
	return problems


# --- Loading -------------------------------------------------------------------------------------------------------

static func _stat(puppy: Object, name: String) -> float:
	if puppy == null or not puppy.has_method("get_stat"):
		return 0.0
	return float(puppy.call("get_stat", name))


static func _strip(value: Variant) -> Variant:
	if value is Dictionary:
		var out: Dictionary = {}
		for key: Variant in value:
			if not str(key).begins_with("_"):
				out[key] = _strip(value[key])
		return out
	if value is Array:
		return (value as Array).map(func(v: Variant) -> Variant: return _strip(v))
	return value


static func _is_number(v: Variant) -> bool:
	return v is int or v is float


func _load(raw: Dictionary, source: String) -> void:
	var data: Dictionary = _strip(raw)
	var problems: PackedStringArray = PackedStringArray()
	for key: Variant in data:
		if not str(key) in FILE_KEYS:
			problems.append("unknown key \"%s\"" % key)
	for key: String in FILE_KEYS:
		if not data.has(key):
			problems.append("missing \"%s\"" % key)
	if problems.is_empty():
		_check_file(data, source, problems)
	if problems.is_empty() and _scenes.has(data["npc"]):
		problems.append("npc '%s' already loaded" % data["npc"])
	if not problems.is_empty():
		for p: String in problems:
			_error("%s: petting: %s" % [source, p])
		return
	_scenes[data["npc"]] = data


func _check_file(data: Dictionary, source: String, problems: PackedStringArray) -> void:
	var npc_id: Variant = data["npc"]
	if not NpcMemory.is_valid_id(npc_id):
		problems.append("npc must be a snake_case id")
	elif source.ends_with(".json") and source.get_file().get_basename() != npc_id:
		problems.append("npc '%s' does not match the file name" % npc_id)
	if not data["event_id"] is String or str(data["event_id"]).is_empty():
		problems.append("event_id must be a non-empty String")
	var line: Variant = data["stress_uneasy_at"]
	if not _is_number(line) or float(line) < 0.0 or float(line) > 100.0:
		problems.append("stress_uneasy_at must be a number in 0..100")
	if not data["reward"] is Dictionary:
		problems.append("reward must be an object")
	else:
		for stat: Variant in data["reward"]:
			var delta: Variant = data["reward"][stat]
			if not str(stat) in REWARD_STATS:
				problems.append("reward: \"%s\" is not one of %s" % [stat, REWARD_STATS])
			elif not _is_number(delta) or float(delta) <= 0.0 or float(delta) > REWARD_MAX:
				problems.append("reward.%s must be a number in (0, %s]" % [stat, REWARD_MAX])
	if not data["choices"] is Dictionary or (data["choices"] as Dictionary).is_empty():
		problems.append("choices must be a non-empty object")
	else:
		for choice: Variant in data["choices"]:
			_check_choice(str(choice), data["choices"][choice], problems)
	if not data["emotes"] is Dictionary:
		problems.append("emotes must be an object")
	else:
		for key: Variant in data["emotes"]:
			if not str(key) in EMOTE_SETS:
				problems.append("emotes: unknown key \"%s\"" % key)
		for set_name: String in EMOTE_SETS:
			var emotes: Variant = data["emotes"].get(set_name)
			if not emotes is Dictionary or not (emotes as Dictionary).has(DEFAULT_EMOTE_KEY):
				problems.append("emotes.%s must be an object with a \"default\"" % set_name)
				continue
			for t: Variant in emotes:
				if not BehaviorData.is_dog_emote_kind(emotes[t]):
					problems.append("emotes.%s.%s: %s is not one of %s" % [set_name, t, var_to_str(emotes[t]),
							BehaviorData.DOG_EMOTE_KINDS])


func _check_choice(choice: String, def: Variant, problems: PackedStringArray) -> void:
	var where: String = "choices.%s" % choice
	if not NpcMemory.is_valid_id(choice):
		problems.append("%s: the choice id must be snake_case" % where)
	if not def is Dictionary:
		problems.append("%s must be an object" % where)
		return
	if (def as Dictionary).has("always"):
		if (def as Dictionary).size() != 1:
			problems.append("%s: an \"always\" choice has no other key" % where)
		_check_record("%s.always" % where, def["always"], problems)
		return
	for key: Variant in def:
		if not str(key) in CONTACT_KEYS:
			problems.append("%s: unknown key \"%s\"" % [where, key])
	var line: Variant = def.get("min_confidence")
	if not _is_number(line) or float(line) < 0.0 or float(line) > 100.0:
		problems.append("%s.min_confidence must be a number in 0..100" % where)
	for key: String in ["comfortable", "uneasy"]:
		_check_record("%s.%s" % [where, key], def.get(key), problems)


func _check_record(where: String, record: Variant, problems: PackedStringArray) -> void:
	if not record is Dictionary:
		problems.append("%s must be an object" % where)
		return
	for key: Variant in record:
		if not str(key) in RECORD_KEYS:
			problems.append("%s: unknown key \"%s\"" % [where, key])
	if not NpcMemory.is_valid_id(record.get("outcome")):
		problems.append("%s.outcome must be a snake_case id" % where)
	if not str(record.get("tone", "")) in RECORD_TONES or not record.get("tone") is String:
		problems.append("%s.tone must be one of %s (never stressful: no concern)" % [where, RECORD_TONES])
	var tags: Variant = record.get("tags")
	if not tags is Array:
		problems.append("%s.tags must be an array" % where)
	else:
		for tag: Variant in tags:
			if not NpcMemory.is_valid_id(tag):
				problems.append("%s.tags: %s is not snake_case" % [where, var_to_str(tag)])
	if not record.get("familiarity") is String or not str(record["familiarity"]) in FAMILIARITY_LEVELS:
		problems.append("%s.familiarity must be one of %s" % [where, FAMILIARITY_LEVELS])


func _error(message: String) -> void:
	push_error("NpcPetting: " + message)
	_errors.append(message)

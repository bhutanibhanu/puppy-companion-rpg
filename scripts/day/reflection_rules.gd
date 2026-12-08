## ReflectionRules (day-flow T5): the engine of the end card (design §5). It picks EXACTLY four lines
## (did, responded, changed, next) from the sources dictionary of ReflectionSources and the rules of a
## DayData. RefCounted with static functions only: no node, no autoload, no RNG, deterministic. It never
## raises on a malformed `sources`: a missing or wrong-typed key reads as the empty or false default.
## Reference it as `const ReflectionRules := preload("res://scripts/day/reflection_rules.gd")` (D-017).
##
## API:
##   build(sources, data := null) -> Array[String]   four Strings in DayData.LINES order. A null `data`
##                                                   is DayData.new() (the built-ins).
##   matches(when, sources, data) -> bool            every key of `when` ANDed; an empty `when` matches.
##   expand(text, sources, data) -> String           fills {puppy}, {found}, {missing_hint}.
##   slots_ok(text, sources, data) -> bool           the safety guard (below).
##
## `when` keys (all ANDed; a key with a wrong-typed value never matches; an unknown key never matches):
##   outcome        encounter.outcome equals the String / is one of the Array. An empty outcome never matches.
##   tags_all       every tag is in encounter.tags.     tags_any: at least one is.     tags_none: none is.
##   encounter      "completed" = encounter.completed is true; "not_completed" = it is not.
##   park           walk.arrived_park equals the bool.
##   discoveries    over the ids of data.get_discoveries() that walk.discovered lists (an id the data does
##                  not know is ignored). "none" = zero found; "some" = at least ONE found (all of them
##                  included); "all" = every id found and the list is non-empty. Authors put the more
##                  specific rule first.
##   home           puppy.home equals the String / is one of the Array.
##   delta          {stat: up|down|same}, the word is computed from puppy.deltas[stat] and
##                  data.get_thresholds()[stat]: up when delta >= threshold, down when delta <= -threshold,
##                  else same. Without puppy.has_snapshot (or without that stat in deltas) the rule does
##                  NOT match, whatever word it asks for.
##   familiarity    {subject: met|comfortable}: the stored level is AT LEAST the asked one, where the stored
##                  level is the highest found for that subject over ALL npcs' familiarity dictionaries
##                  (unfamiliar < met < comfortable; an unknown level string counts as unfamiliar).
##   npc            {npc_id: {exists, met, tone, tags_any}}, each sub-key optional. An id absent from
##                  sources.npcs reads as exists false, met false, tone "" and tags [].
##
## Slots: {puppy} = puppy.name, or "your puppy" when empty. {found} = the NAMES of the found discoveries in
## the data's order, joined naturally ("a hedgehog", "a hedgehog and a cat", "a hedgehog, a cat and a
## duckling"). {missing_hint} = the hint of the FIRST discovery (data order) that is not found. An unknown
## {word} is dropped from the text, never a crash.
## SAFETY GUARD: build skips a rule whose text uses {found} while nothing is found, or {missing_hint} while
## everything is found (or there is no discovery at all), so an empty slot can never reach a card.
##
## build: per line, the first rule of data.get_rules(line) whose `when` matches and whose slots pass is
## expanded. If none does (DayData's guaranteed fallback rule makes that impossible), the built-in fallback
## text of DayData.new() for that line is used.
extends RefCounted

const DayData := preload("res://scripts/day/day_data.gd")

const PUPPY_FALLBACK_NAME: String = "your puppy"
## Lowest to highest. A level that is not in the list counts as the first one.
const FAMILIARITY_ORDER: Array[String] = ["unfamiliar", "met", "comfortable"]
const SLOT_PATTERN: String = "\\{([^{}]*)\\}"


static func build(sources: Dictionary, data: DayData = null) -> Array[String]:
	var d: DayData = data if data != null else DayData.new()
	var out: Array[String] = []
	for line: String in DayData.LINES:
		out.append(_build_line(line, sources, d))
	return out


static func matches(when: Dictionary, sources: Dictionary, data: DayData) -> bool:
	var d: DayData = data if data != null else DayData.new()
	for key: Variant in when:
		var key_name: String = str(key)
		if key_name.begins_with("_"):
			continue
		if not _key_matches(key_name, when[key], sources, d):
			return false
	return true


static func expand(text: String, sources: Dictionary, data: DayData) -> String:
	var d: DayData = data if data != null else DayData.new()
	var re: RegEx = RegEx.new()
	re.compile(SLOT_PATTERN)
	var out: String = ""
	var at: int = 0
	for hit: RegExMatch in re.search_all(text):
		out += text.substr(at, hit.get_start() - at)
		out += _slot_value(hit.get_string(1), sources, d)
		at = hit.get_end()
	return out + text.substr(at)


## False when `text` uses {found} while nothing is found, or {missing_hint} while nothing is missing.
static func slots_ok(text: String, sources: Dictionary, data: DayData) -> bool:
	var d: DayData = data if data != null else DayData.new()
	if text.contains("{found}") and _found(sources, d).is_empty():
		return false
	if text.contains("{missing_hint}") and _first_missing(sources, d).is_empty():
		return false
	return true


# --- build ---------------------------------------------------------------------------------------


static func _build_line(line: String, sources: Dictionary, data: DayData) -> String:
	for rule: Dictionary in data.get_rules(line):
		var when: Variant = rule.get("when")
		var text: Variant = rule.get("text")
		if not (when is Dictionary and text is String):
			continue
		if matches(when, sources, data) and slots_ok(text, sources, data):
			return expand(text, sources, data)
	var fallback: Array[Dictionary] = DayData.new().get_rules(line)
	return expand(str(fallback[-1]["text"]), sources, data)


# --- slots ---------------------------------------------------------------------------------------


static func _slot_value(slot: String, sources: Dictionary, data: DayData) -> String:
	match slot:
		"puppy":
			var puppy_name: Variant = _dict(sources.get("puppy")).get("name")
			if puppy_name is String and not puppy_name.strip_edges().is_empty():
				return puppy_name
			return PUPPY_FALLBACK_NAME
		"found":
			var names: Array[String] = []
			for entry: Dictionary in _found(sources, data):
				names.append(str(entry["name"]))
			return _join_naturally(names)
		"missing_hint":
			var missing: Dictionary = _first_missing(sources, data)
			return str(missing["hint"]) if not missing.is_empty() else ""
	return ""


## "a", "a and b", "a, b and c".
static func _join_naturally(items: Array[String]) -> String:
	if items.is_empty():
		return ""
	if items.size() == 1:
		return items[0]
	return "%s and %s" % [", ".join(items.slice(0, items.size() - 1)), items[-1]]


## The data's discovery entries that the sources list as found, in the data's order.
static func _found(sources: Dictionary, data: DayData) -> Array[Dictionary]:
	var ids: Array[String] = _strings(_dict(sources.get("walk")).get("discovered"))
	var out: Array[Dictionary] = []
	for entry: Dictionary in data.get_discoveries():
		if entry["id"] in ids:
			out.append(entry)
	return out


## The first discovery entry (data order) that is not found, or {} when none is missing.
static func _first_missing(sources: Dictionary, data: DayData) -> Dictionary:
	var ids: Array[String] = _strings(_dict(sources.get("walk")).get("discovered"))
	for entry: Dictionary in data.get_discoveries():
		if not entry["id"] in ids:
			return entry
	return {}


# --- conditions ----------------------------------------------------------------------------------


static func _key_matches(key: String, value: Variant, sources: Dictionary, data: DayData) -> bool:
	var encounter: Dictionary = _dict(sources.get("encounter"))
	match key:
		"outcome":
			return _one_of(value, encounter.get("outcome"))
		"tags_all":
			return _tags_all(value, encounter)
		"tags_any":
			return _tags_any(value, _strings(encounter.get("tags")))
		"tags_none":
			if not value is Array:
				return false
			return not _tags_any(value, _strings(encounter.get("tags")))
		"encounter":
			if value is String and value == "completed":
				return _is_true(encounter.get("completed"))
			if value is String and value == "not_completed":
				return not _is_true(encounter.get("completed"))
			return false
		"park":
			return value is bool and _is_true(_dict(sources.get("walk")).get("arrived_park")) == value
		"discoveries":
			return _discoveries_match(value, sources, data)
		"home":
			return _one_of(value, _dict(sources.get("puppy")).get("home"))
		"delta":
			return _delta_matches(value, _dict(sources.get("puppy")), data)
		"familiarity":
			return _familiarity_matches(value, sources)
		"npc":
			return _npc_matches(value, sources)
	return false


## `actual` is a non-empty String equal to `wanted` (a String) or in `wanted` (an Array of Strings).
static func _one_of(wanted: Variant, actual: Variant) -> bool:
	if not actual is String or actual.is_empty():
		return false
	if wanted is String:
		return wanted == actual
	return wanted is Array and actual in wanted


static func _tags_all(wanted: Variant, encounter: Dictionary) -> bool:
	if not wanted is Array:
		return false
	var tags: Array[String] = _strings(encounter.get("tags"))
	for tag: Variant in wanted:
		if not tag in tags:
			return false
	return true


static func _tags_any(wanted: Variant, have: Array[String]) -> bool:
	if not wanted is Array:
		return false
	for tag: Variant in wanted:
		if tag in have:
			return true
	return false


static func _discoveries_match(wanted: Variant, sources: Dictionary, data: DayData) -> bool:
	var total: int = data.get_discoveries().size()
	var found: int = _found(sources, data).size()
	match wanted:
		"none":
			return found == 0
		"some":
			return found > 0
		"all":
			return total > 0 and found == total
	return false


static func _delta_matches(wanted: Variant, puppy: Dictionary, data: DayData) -> bool:
	if not wanted is Dictionary:
		return false
	if not _is_true(puppy.get("has_snapshot")):
		return false
	var deltas: Dictionary = _dict(puppy.get("deltas"))
	var thresholds: Dictionary = data.get_thresholds()
	for stat: Variant in wanted:
		if not (deltas.has(stat) and (deltas[stat] is float or deltas[stat] is int)):
			return false
		var threshold: float = DayData.FALLBACK_THRESHOLD
		if thresholds.get(stat) is float or thresholds.get(stat) is int:
			threshold = float(thresholds[stat])
		var delta: float = float(deltas[stat])
		var word: String = "same"
		if delta >= threshold:
			word = "up"
		elif delta <= -threshold:
			word = "down"
		if not (wanted[stat] is String and wanted[stat] == word):
			return false
	return true


static func _familiarity_matches(wanted: Variant, sources: Dictionary) -> bool:
	if not wanted is Dictionary:
		return false
	for subject: Variant in wanted:
		var asked: int = FAMILIARITY_ORDER.find(wanted[subject]) if wanted[subject] is String else -1
		if asked < 0 or _best_familiarity(str(subject), sources) < asked:
			return false
	return true


## The highest rank of `subject` over every npc's familiarity dictionary (0 when none knows it).
static func _best_familiarity(subject: String, sources: Dictionary) -> int:
	var best: int = 0
	var npcs: Dictionary = _dict(sources.get("npcs"))
	for id: Variant in npcs:
		var level: Variant = _dict(_dict(npcs[id]).get("familiarity")).get(subject)
		if level is String:
			best = maxi(best, maxi(FAMILIARITY_ORDER.find(level), 0))
	return best


static func _npc_matches(wanted: Variant, sources: Dictionary) -> bool:
	if not wanted is Dictionary:
		return false
	var npcs: Dictionary = _dict(sources.get("npcs"))
	for id: Variant in wanted:
		var conditions: Variant = wanted[id]
		if not conditions is Dictionary:
			return false
		var entry: Dictionary = _dict(npcs.get(id))
		for sub: Variant in conditions:
			if not _npc_sub_matches(str(sub), conditions[sub], entry):
				return false
	return true


static func _npc_sub_matches(sub: String, value: Variant, entry: Dictionary) -> bool:
	match sub:
		"exists", "met":
			return value is bool and _is_true(entry.get(sub)) == value
		"tone":
			var tone: Variant = _dict(entry.get("last_outcome")).get("tone")
			return value is String and (tone if tone is String else "") == value
		"tags_any":
			return _tags_any(value, _strings(entry.get("tags")))
	return false


# --- safe readers --------------------------------------------------------------------------------


## True only for the Bool true (a String "true" or the int 1 is not).
static func _is_true(value: Variant) -> bool:
	return typeof(value) == TYPE_BOOL and value == true


static func _dict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


## The String entries of `value` when it is an Array, else [].
static func _strings(value: Variant) -> Array[String]:
	var out: Array[String] = []
	if value is Array:
		for item: Variant in value:
			if item is String:
				out.append(item)
	return out

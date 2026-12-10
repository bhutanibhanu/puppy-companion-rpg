## ReflectionRules (day-flow T5, reflection-m2 T2): the engine of the end card (design §3, §5). It picks
## the line of every id of DayData.LINES from the sources dictionary of ReflectionSources and the rules of a
## DayData, and groups them into pages. RefCounted with static functions only: no node, no autoload, no RNG,
## deterministic. It never raises on a malformed `sources`: a missing or wrong-typed key reads as the empty or
## false default. Reference it as `const ReflectionRules := preload("res://scripts/day/reflection_rules.gd")`
## (D-017).
##
## API:
##   build_pages(sources, data := null, explain := false) -> Array[Dictionary]
##                                  [{id, title, lines: Array[String]}] in DayData.PAGES order. A page with no
##                                  line is left out (the "Looking back" page always has one). With `explain`, each
##                                  page also has `explain`: [{line, rule}] parallel to `lines` (the id of the line
##                                  and the index of the rule that produced it, for the claim linter).
##   build(sources, data := null) -> Array[String]   the bounded legacy summary: four non-empty Strings in
##                                  DayData.LEGACY_LINES order (did, responded, changed, next), each cut to
##                                  DayData.SUMMARY_MAX_CHARS. A null `data` is DayData.new() (the built-ins).
##   matches(when, sources, data) -> bool            every key of `when` ANDed; an empty `when` matches.
##   expand(text, sources, data) -> String           fills the slots below.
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
##   home_fact      {met|fed|played|rested|leash|any: bool}: sources.home_facts[id] is exactly Bool true / is not;
##                  "any" is true when at least one of the five is recorded.
##   npc            {npc_id: {...}}, each sub-key optional. An id absent from sources.npcs reads as exists false,
##                  met false, tone "", outcome id "", tags [] and no familiarity. Sub-keys: exists, met (bool);
##                  tone (String of last_outcome.tone); outcome_id (String or Array, last_outcome.id, never
##                  matches an empty id); tags_any, tags_all, tags_none (that NPC's own record tags);
##                  familiarity ({subject: met|comfortable}, read from THAT npc's own record only).
##
## Slots: {puppy} = puppy.name, or "your puppy" when empty ("Your puppy" at the start of a sentence).
##   {cooper} = "Cooper", or "Emma's dog" when the puppy itself is named Cooper. {emma_and_cooper} = "Emma and
##   Cooper", or "Emma and her dog" then. A text never attaches a feeling to Cooper (the linter's rule).
##   {found} = the NAMES of the found discoveries in the data's order, joined naturally ("a hedgehog", "a hedgehog
##   and a cat", "a hedgehog, a cat and a duckling"). {missing_hint} = the hint of the FIRST discovery (data
##   order) that is not found. {prep} = the phrases of data.get_home_items() whose home fact is true, in file
##   order, joined naturally. {checked} = the "asked" phrase when the tag asked_questions is recorded and the
##   "observed" phrase when observed_first is, joined with " and ". {unvisited} = the "unvisited_emma" phrase
##   when the encounter is not completed and the "unvisited_wilson" phrase when Mrs. Wilson is not met, joined
##   naturally. An unknown {word} is dropped from the text, never a crash.
## SAFETY GUARD: a rule is skipped when its text uses {found} while nothing is found, {missing_hint} while
## everything is found (or there is no discovery at all), or {prep}, {checked} or {unvisited} while that slot would
## be empty, so an empty slot can never reach a card.
##
## Per line: the first rule of data.get_rules(line) whose `when` matches and whose slots pass is expanded. An
## optional rule with an empty text says nothing (the line is left out). If none matches (DayData's guaranteed
## last rule makes that impossible), the built-in fallback of DayData.new() for that line is used.
## The "try next" lines (DayData.NEXT_LINES, in priority order) are capped at data.get_next_max(): the first ones
## that have text are kept and the rest left out, wherever they sit.
extends RefCounted

const DayData := preload("res://scripts/day/day_data.gd")
const HomeFacts := preload("res://scripts/day/home_facts.gd")

const PUPPY_FALLBACK_NAME: String = "your puppy"
const COOPER: String = "Cooper"
const COOPER_FOR_COOPER: String = "Emma's dog"
const EMMA_AND_COOPER: String = "Emma and Cooper"
const EMMA_AND_COOPER_FOR_COOPER: String = "Emma and her dog"
const ASKED_TAG: String = "asked_questions"
const OBSERVED_TAG: String = "observed_first"
const WILSON_ID: String = "mrs_wilson"
## The `home_fact` key that means "at least one of the five facts is recorded".
const HOME_ANY: String = "any"
## Lowest to highest. A level that is not in the list counts as the first one.
const FAMILIARITY_ORDER: Array[String] = ["unfamiliar", "met", "comfortable"]
const SLOT_PATTERN: String = "\\{([^{}]*)\\}"


## The pages of the card. See the header.
static func build_pages(sources: Dictionary, data: DayData = null, explain: bool = false) -> Array[Dictionary]:
	var d: DayData = data if data != null else DayData.new()
	var picked: Dictionary = _pick_all(sources, d)
	var out: Array[Dictionary] = []
	for page: Dictionary in DayData.PAGES:
		var lines: Array[String] = []
		var why: Array[Dictionary] = []
		for line: String in page["lines"]:
			var hit: Dictionary = picked[line]
			if str(hit["text"]).is_empty():
				continue
			lines.append(hit["text"])
			why.append({"line": line, "rule": hit["rule"]})
		if lines.is_empty():
			continue
		var entry: Dictionary = {"id": page["id"], "title": expand(d.get_page_title(page["id"]), sources, d), "lines": lines}
		if explain:
			entry["explain"] = why
		out.append(entry)
	return out


## The bounded legacy summary: four Strings in DayData.LEGACY_LINES order, never empty.
static func build(sources: Dictionary, data: DayData = null) -> Array[String]:
	var d: DayData = data if data != null else DayData.new()
	var picked: Dictionary = _pick_all(sources, d)
	var out: Array[String] = []
	for slot: String in DayData.LEGACY_LINES:
		var text: String = ""
		for source_line: String in DayData.SUMMARY_SOURCES[slot]:
			var candidate: String = str(picked[source_line]["text"])
			if not candidate.is_empty():
				text = candidate
				break
		if text.is_empty():
			text = expand(str(DayData.FALLBACK_SUMMARY[slot]), sources, d)
		out.append(_bounded(text))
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
		var value: String = _slot_value(hit.get_string(1), sources, d)
		if value == PUPPY_FALLBACK_NAME and _at_sentence_start(out):
			value = value.substr(0, 1).to_upper() + value.substr(1)
		out += value
		at = hit.get_end()
	return out + text.substr(at)


## False when `text` uses a slot that would be empty now: {found} while nothing is found, {missing_hint}
## while nothing is missing, {prep}, {checked} or {unvisited} while there is nothing to say.
static func slots_ok(text: String, sources: Dictionary, data: DayData) -> bool:
	var d: DayData = data if data != null else DayData.new()
	if text.contains("{found}") and _found(sources, d).is_empty():
		return false
	if text.contains("{missing_hint}") and _first_missing(sources, d).is_empty():
		return false
	if text.contains("{prep}") and _prep(sources, d).is_empty():
		return false
	if text.contains("{checked}") and _checked(sources, d).is_empty():
		return false
	if text.contains("{unvisited}") and _unvisited(sources, d).is_empty():
		return false
	return true


# --- build ---------------------------------------------------------------------------------------


## {line id: {"text": String, "rule": int}} for every id of DayData.LINES, the "try next" cap applied.
static func _pick_all(sources: Dictionary, data: DayData) -> Dictionary:
	var picked: Dictionary = {}
	for line: String in DayData.LINES:
		picked[line] = _pick_line(line, sources, data)
	var shown: int = 0
	for line: String in DayData.NEXT_LINES:
		if str(picked[line]["text"]).is_empty():
			continue
		shown += 1
		if shown > data.get_next_max():
			picked[line] = {"text": "", "rule": picked[line]["rule"]}
	return picked


static func _pick_line(line: String, sources: Dictionary, data: DayData) -> Dictionary:
	var rules: Array[Dictionary] = data.get_rules(line)
	for i: int in range(rules.size()):
		var when: Variant = rules[i].get("when")
		var text: Variant = rules[i].get("text")
		if not (when is Dictionary and text is String):
			continue
		if matches(when, sources, data) and slots_ok(text, sources, data):
			return {"text": expand(text, sources, data).strip_edges(), "rule": i}
	var fallback: Array[Dictionary] = DayData.new().get_rules(line)
	return {"text": expand(str(fallback[-1]["text"]), sources, data).strip_edges(), "rule": -1}


## True when `written` ends a sentence (or is empty), so the next word starts one.
static func _at_sentence_start(written: String) -> bool:
	var trimmed: String = written.strip_edges(false, true)
	return trimmed.is_empty() or trimmed.ends_with(".") or trimmed.ends_with("!") or trimmed.ends_with("?")


## `text` cut to whole sentences within DayData.SUMMARY_MAX_CHARS; a first sentence that is longer
## than that is cut at a word boundary and closed with a full stop.
static func _bounded(text: String) -> String:
	var limit: int = DayData.SUMMARY_MAX_CHARS
	if text.length() <= limit:
		return text
	var re: RegEx = RegEx.new()
	re.compile("[.!?](\\s+|$)")
	var out: String = ""
	var at: int = 0
	for hit: RegExMatch in re.search_all(text):
		var sentence: String = text.substr(at, hit.get_end() - at).strip_edges()
		if (out + " " + sentence).strip_edges().length() > limit:
			break
		out = (out + " " + sentence).strip_edges()
		at = hit.get_end()
	if not out.is_empty():
		return out
	var cut: String = text.substr(0, limit - 1)
	var space: int = cut.rfind(" ")
	if space > 0:
		cut = cut.substr(0, space)
	return cut.rstrip(" ,;:") + "."


# --- slots ---------------------------------------------------------------------------------------


static func _slot_value(slot: String, sources: Dictionary, data: DayData) -> String:
	match slot:
		"puppy":
			return _puppy_name(sources)
		"cooper":
			return COOPER_FOR_COOPER if _puppy_is_cooper(sources) else COOPER
		"emma_and_cooper":
			return EMMA_AND_COOPER_FOR_COOPER if _puppy_is_cooper(sources) else EMMA_AND_COOPER
		"found":
			var names: Array[String] = []
			for entry: Dictionary in _found(sources, data):
				names.append(str(entry["name"]))
			return _join_naturally(names)
		"missing_hint":
			var missing: Dictionary = _first_missing(sources, data)
			return str(missing["hint"]) if not missing.is_empty() else ""
		"prep":
			return _prep(sources, data)
		"checked":
			return _checked(sources, data)
		"unvisited":
			return _unvisited(sources, data)
	return ""


static func _puppy_name(sources: Dictionary) -> String:
	var puppy_name: Variant = _dict(sources.get("puppy")).get("name")
	if puppy_name is String and not puppy_name.strip_edges().is_empty():
		return puppy_name
	return PUPPY_FALLBACK_NAME


## True when the puppy's own name is Cooper (any case), so Emma's dog must be told apart from it.
static func _puppy_is_cooper(sources: Dictionary) -> bool:
	return _puppy_name(sources).strip_edges().to_lower() == COOPER.to_lower()


## The home phrases whose fact is recorded, in the data's order, each with its own slots filled. The FIRST one uses the
## item's `first` text, which names the puppy, so no "its" or "it" comes before the name (reflection-m2 R11a).
static func _prep(sources: Dictionary, data: DayData) -> String:
	var facts: Dictionary = _dict(sources.get("home_facts"))
	var parts: Array[String] = []
	for item: Dictionary in data.get_home_items():
		if _is_true(facts.get(item["id"])):
			var chosen: Dictionary = _home_wording(item, sources)
			parts.append(expand(str(chosen["first"] if parts.is_empty() else chosen["phrase"]), sources, data))
	return _join_naturally(parts)


## The wording of one home item: the first variant whose `when` details ALL match home-actions' completed-action details of the
## sources (HomeFacts.collect_details: valid published values only, "" = none), else the item itself (the choice-level phrase).
static func _home_wording(item: Dictionary, sources: Dictionary) -> Dictionary:
	var details: Dictionary = _dict(sources.get("home_details"))
	for variant: Variant in item.get("variants", []):
		if not variant is Dictionary:
			continue
		var when: Dictionary = variant["when"]
		var all: bool = not when.is_empty()
		for key: Variant in when:
			if str(details.get(key, "")) != str(when[key]):
				all = false
		if all:
			return variant
	return item


## What the player did before deciding, from the two recorded tags (each tag proves exactly its phrase).
static func _checked(sources: Dictionary, data: DayData) -> String:
	var tags: Array[String] = _strings(_dict(sources.get("encounter")).get("tags"))
	var parts: Array[String] = []
	if ASKED_TAG in tags:
		parts.append(expand(data.get_phrase("asked"), sources, data))
	if OBSERVED_TAG in tags:
		parts.append(expand(data.get_phrase("observed"), sources, data))
	return " and ".join(parts)


## The scenes with no record: the encounter not completed, Mrs. Wilson not met.
static func _unvisited(sources: Dictionary, data: DayData) -> String:
	var parts: Array[String] = []
	if not _is_true(_dict(sources.get("encounter")).get("completed")):
		parts.append(expand(data.get_phrase("unvisited_emma"), sources, data))
	if not _is_true(_dict(_dict(sources.get("npcs")).get(WILSON_ID)).get("met")):
		parts.append(expand(data.get_phrase("unvisited_wilson"), sources, data))
	return _join_naturally(parts)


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
			return _tags_all(value, _strings(encounter.get("tags")))
		"tags_any":
			return _tags_any(value, _strings(encounter.get("tags")))
		"tags_none":
			return _tags_none(value, _strings(encounter.get("tags")))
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
		"home_fact":
			return _home_fact_matches(value, sources)
	return false


## `actual` is a non-empty String equal to `wanted` (a String) or in `wanted` (an Array of Strings).
static func _one_of(wanted: Variant, actual: Variant) -> bool:
	if not actual is String or actual.is_empty():
		return false
	if wanted is String:
		return wanted == actual
	return wanted is Array and actual in wanted


static func _tags_all(wanted: Variant, have: Array[String]) -> bool:
	if not wanted is Array:
		return false
	for tag: Variant in wanted:
		if not tag in have:
			return false
	return true


static func _tags_any(wanted: Variant, have: Array[String]) -> bool:
	if not wanted is Array:
		return false
	for tag: Variant in wanted:
		if tag in have:
			return true
	return false


static func _tags_none(wanted: Variant, have: Array[String]) -> bool:
	if not wanted is Array:
		return false
	return not _tags_any(wanted, have)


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
		best = maxi(best, _rank(_dict(_dict(npcs[id]).get("familiarity")).get(subject)))
	return best


## The rank of a stored familiarity level (0 for none, a non-String or an unknown word).
static func _rank(level: Variant) -> int:
	if level is String:
		return maxi(FAMILIARITY_ORDER.find(level), 0)
	return 0


static func _home_fact_matches(wanted: Variant, sources: Dictionary) -> bool:
	if not wanted is Dictionary or wanted.is_empty():
		return false
	var facts: Dictionary = _dict(sources.get("home_facts"))
	for id: Variant in wanted:
		if not (id is String and (id in HomeFacts.IDS or id == HOME_ANY) and wanted[id] is bool):
			return false
		var have: bool = HomeFacts.any(facts) if id == HOME_ANY else _is_true(facts.get(id))
		if have != wanted[id]:
			return false
	return true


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
	var last: Dictionary = _dict(entry.get("last_outcome"))
	match sub:
		"exists", "met":
			return value is bool and _is_true(entry.get(sub)) == value
		"tone":
			var tone: Variant = last.get("tone")
			return value is String and (tone if tone is String else "") == value
		"outcome_id":
			return _one_of(value, last.get("id"))
		"tags_any":
			return _tags_any(value, _strings(entry.get("tags")))
		"tags_all":
			return _tags_all(value, _strings(entry.get("tags")))
		"tags_none":
			return _tags_none(value, _strings(entry.get("tags")))
		"familiarity":
			return _own_familiarity_matches(value, entry)
	return false


## {subject: met|comfortable} read from this npc's own familiarity dictionary only.
static func _own_familiarity_matches(wanted: Variant, entry: Dictionary) -> bool:
	if not wanted is Dictionary or wanted.is_empty():
		return false
	var have: Dictionary = _dict(entry.get("familiarity"))
	for subject: Variant in wanted:
		var asked: int = FAMILIARITY_ORDER.find(wanted[subject]) if wanted[subject] is String else -1
		if asked < 1 or _rank(have.get(subject)) < asked:
			return false
	return true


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

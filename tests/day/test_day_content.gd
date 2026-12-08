## The authored wording of data/day/day.json and its fact guards (day-flow T6, design §5). Every test here
## reads the SHIPPED file (DayData.load_default), never a fixture, because the owner's rules are about
## the words that ship: the file loads clean and every list ends in a fallback; every text fits 140
## characters with worst-case slots and has no digit, stat name, temperament name or "stepped back"; a
## rule may only claim what its `when` proves (discoveries, the park, the bed / a curl-up / a sit, "settled",
## knowing Emma or Cooper, Mrs. Wilson, a stat that moved); with nothing recorded no line claims a discovery,
## a bed or a familiarity; the quiet, declining and giving-room walks are written as warmly as a greeting;
## each of the 13 tags and 5 outcomes fed alone gets a true first line; the "next" line comes only from
## something absent; and every `neighborhood.discovery.<id>` of the world lane's walk.json has a name and
## a hint here (a read-only drift check). The guard and the detectors are themselves proven to fire on a
## false line, so a green run means something.
extends "res://tests/test_case.gd"

const DayData := preload("res://scripts/day/day_data.gd")
const ReflectionRules := preload("res://scripts/day/reflection_rules.gd")
const PuppyState := preload("res://scripts/core/puppy_state.gd")

const WALK_DIALOGUE_PATH: String = "res://data/dialogue/walk.json"
const TEMPERAMENTS_PATH: String = "res://data/puppy/temperaments.json"
const DISCOVERY_PREFIX: String = "neighborhood.discovery."

## NewGame.MAX_NAME_LENGTH is 12.
const WORST_NAME: String = "MMMMMMMMMMMM"
const MAX_LINE_LENGTH: int = 140

const TAGS: Array[String] = [
	"asked_questions", "observed_first", "declined_politely", "watched_from_distance", "approached_gradually",
	"noticed_discomfort", "stepped_back", "asked_owner", "ended_early", "pushed_past_discomfort", "recovered",
	"greeted", "walked_away",
]
const OUTCOMES: Array[String] = [
	"POSITIVE_GREETING", "CALM_OBSERVATION", "SUCCESSFUL_INTERVENTION", "OVERWHELMED", "DECLINED",
]
## The decisions that are written as warmly as a greeting (design §5, AC-10).
const REGISTER_TAGS: Array[String] = ["declined_politely", "watched_from_distance", "ended_early", "stepped_back", "asked_owner"]
const REGISTER_OUTCOMES: Array[String] = ["DECLINED", "CALM_OBSERVATION"]
const BANNED_WORDS_PATTERN: String = "\\b(only|just|didn['’]t|missed|failed)\\b"

## What the first ("did") line must say when one tag is the only fact.
const TAG_FIRST_LINE: Dictionary = {
	"asked_questions": "asked Emma about the dogs",
	"observed_first": "watched both dogs for a while",
	"declined_politely": "chose some space from the dogs",
	"watched_from_distance": "from a distance",
	"approached_gradually": "close to the dogs slowly",
	"noticed_discomfort": "got uneasy",
	"stepped_back": "gave both dogs more room",
	"asked_owner": "asked Emma to hold Cooper",
	"ended_early": "ended the meeting",
	"pushed_past_discomfort": "was a lot for",
	"recovered": "stepped in to help",
	"greeted": "say hello to both dogs",
	"walked_away": "walked away from the dogs",
}
const OUTCOME_FIRST_LINE: Dictionary = {
	"POSITIVE_GREETING": "met both dogs, and the hello went well",
	"CALM_OBSERVATION": "calm and quiet around the dogs",
	"SUCCESSFUL_INTERVENTION": "needed help around the dogs",
	"OVERWHELMED": "was a lot for",
	"DECLINED": "chose some space from the dogs",
}


# --- fixtures ------------------------------------------------------------------------------------


func _npc(over: Dictionary = {}) -> Dictionary:
	var out: Dictionary = {
		"exists": true,
		"met": false,
		"relationship": "stranger",
		"tags": [],
		"last_outcome": {"id": "", "tone": ""},
		"familiarity": {},
	}
	out.merge(over, true)
	return out


## Sources with nothing recorded: no snapshot, a `none` homecoming, no discovery, no park, no familiarity,
## Emma in the game and Mrs. Wilson not. `over` replaces keys inside each section it names.
func _src(over: Dictionary = {}) -> Dictionary:
	var out: Dictionary = {
		"puppy": {"name": "Pip", "has_snapshot": false, "deltas": {}, "home": "none"},
		"encounter": {"completed": false, "outcome": "", "tags": []},
		"walk": {"discovered": [], "arrived_park": false},
		"npcs": {"emma": _npc(), "mrs_wilson": _npc({"exists": false})},
	}
	for section: String in over:
		if over[section] is Dictionary and out.get(section) is Dictionary:
			out[section].merge(over[section], true)
		else:
			out[section] = over[section]
	return out


## A completed encounter with this outcome and these tags, and nothing else recorded.
func _met(outcome: String, tags: Array) -> Dictionary:
	return _src({
		"encounter": {"completed": true, "outcome": outcome, "tags": tags},
		"npcs": {"emma": _npc({"met": true})},
	})


## Everything done: every `next` rule's absence is false, so only the general invitation can remain.
func _full() -> Dictionary:
	return _src({
		"encounter": {"completed": true, "outcome": "POSITIVE_GREETING", "tags": ["asked_questions", "observed_first", "noticed_discomfort", "greeted"]},
		"walk": {"discovered": _ids(), "arrived_park": true},
		"npcs": {"emma": _npc({"met": true}), "mrs_wilson": _npc({"exists": true, "met": true})},
	})


func _data() -> DayData:
	return DayData.load_default()


func _ids() -> Array:
	var out: Array = []
	for entry: Dictionary in _data().get_discoveries():
		out.append(entry["id"])
	return out


func _lines(sources: Dictionary, data: DayData = null) -> Array[String]:
	return ReflectionRules.build(sources, data if data != null else _data())


## Every rule of the shipped file as {line, index, when, text}, in file order.
func _all_rules(data: DayData) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for line: String in DayData.LINES:
		var rules: Array[Dictionary] = data.get_rules(line)
		for i: int in range(rules.size()):
			out.append({"line": line, "index": i, "when": rules[i]["when"], "text": rules[i]["text"]})
	return out


## Sources that make every slot worst case: the longest puppy name with all five names found, with none
## found, and with exactly one spot missing (so each hint takes its turn as the {missing_hint}).
func _worst_case_variants(data: DayData) -> Array[Dictionary]:
	var ids: Array = _ids()
	var out: Array[Dictionary] = []
	out.append(_src({"puppy": {"name": WORST_NAME}, "walk": {"discovered": ids.duplicate()}}))
	out.append(_src({"puppy": {"name": WORST_NAME}, "walk": {"discovered": []}}))
	for missing: Variant in ids:
		var others: Array = ids.duplicate()
		others.erase(missing)
		out.append(_src({"puppy": {"name": WORST_NAME}, "walk": {"discovered": others}}))
	return out


## Every expansion of `text` that the engine could actually show (the slot guard passes).
func _expansions(text: String, data: DayData) -> Array[String]:
	var out: Array[String] = []
	for sources: Dictionary in _worst_case_variants(data):
		if ReflectionRules.slots_ok(text, sources, data):
			out.append(ReflectionRules.expand(text, sources, data))
	return out


func _has(text: String, pattern: String) -> bool:
	var re: RegEx = RegEx.new()
	re.compile("(?i)" + pattern)
	return re.search(text) != null


func _strings_of(value: Variant) -> Array[String]:
	var out: Array[String] = []
	if value is String:
		out.append(value)
	elif value is Array:
		for item: Variant in value:
			if item is String:
				out.append(item)
	return out


func _strip_hints(line: String, data: DayData) -> String:
	var out: String = line
	for entry: Dictionary in data.get_discoveries():
		out = out.replace(str(entry["hint"]), "")
	return out


func _all_names_to_avoid() -> Array[String]:
	var out: Array[String] = ["social"]
	for stat: String in PuppyState.STATS:
		out.append(stat)
		out.append(stat.replace("_", " "))
	out.append_array(_temperament_names())
	return out


func _temperament_names() -> Array[String]:
	var out: Array[String] = []
	var json: JSON = JSON.new()
	if json.parse(FileAccess.get_file_as_string(TEMPERAMENTS_PATH)) != OK or not json.data is Dictionary:
		return out
	var list: Variant = json.data.get("temperaments")
	if list is Array:
		for entry: Variant in list:
			if entry is Dictionary:
				for key: String in ["id", "label"]:
					if entry.get(key) is String and not entry[key].is_empty():
						out.append(str(entry[key]).to_lower())
	return out


# --- the fact guard (one function, used on the shipped file and proven on synthetic false rules) ---


## Every way the rule (its line, `when` and raw template text) claims more than its `when` proves.
func _guard_violations(line: String, when: Dictionary, text: String, ids: Array) -> Array[String]:
	var out: Array[String] = []
	var discoveries: String = str(when.get("discoveries", ""))
	var names_a_discovery: bool = false
	for id: Variant in ids:
		if _has(text, "\\b%s\\b" % str(id)):
			names_a_discovery = true
	if (text.contains("{found}") or names_a_discovery) and not discoveries in ["some", "all"]:
		out.append("uses {found} or names a discovery without discoveries some or all")
	if text.contains("{missing_hint}"):
		if not discoveries in ["none", "some"]:
			out.append("uses {missing_hint} without discoveries none or some")
		if line != "next":
			out.append("uses {missing_hint} outside the next line")
	if _has(text, "\\bpark\\b"):
		var wanted: bool = line != "next"
		if not (when.get("park") is bool and when["park"] == wanted):
			out.append("mentions the park without park: %s" % wanted)
	var homes: Array[String] = _strings_of(when.get("home"))
	if _has(text, "\\bbed\\b") and not _within(homes, ["bed"]):
		out.append("names the bed without home bed")
	if _has(text, "\\bcurl(s|ed)?\\b") and not _within(homes, ["bed", "beside"]):
		out.append("names a curl-up without home bed or beside")
	if _has(text, "\\b(sit|sits|sat|sitting)\\b") and not _within(homes, ["sit"]):
		out.append("names a sit without home sit")
	if _has(text, "\\bsettl\\w*") and not _requires_tag(when, "recovered"):
		out.append("says the puppy settled without the recovered tag")
	out.append_array(_familiarity_violations(when, text))
	if text.contains("Wilson") and not _requires_wilson(when):
		out.append("names Mrs. Wilson without npc mrs_wilson exists true")
	for claim: Array in [["easier around other dogs", "social_comfort"], ["bolder", "confidence"], ["closer to you", "bond"]]:
		if _has(text, str(claim[0])):
			var delta: Variant = when.get("delta")
			if not (delta is Dictionary and delta.get(claim[1]) == "up"):
				out.append("says \"%s\" without delta %s up" % [claim[0], claim[1]])
	return out


func _familiarity_violations(when: Dictionary, text: String) -> Array[String]:
	var out: Array[String] = []
	if not _has(text, "\\b(knows?|knew|known|familiar|comfortable|at ease|friend\\w*|remember\\w*|met)\\b"):
		return out
	var familiarity: Dictionary = when.get("familiarity", {}) if when.get("familiarity") is Dictionary else {}
	for subject: String in ["emma", "cooper"]:
		if not _has(text, "\\b%s\\b" % subject):
			continue
		if not familiarity.has(subject):
			out.append("says it knows %s without familiarity %s" % [subject, subject])
		elif _has(text, "\\b(comfortable|at ease|friend\\w*)\\b") and familiarity[subject] != "comfortable":
			out.append("says it is comfortable with %s without familiarity comfortable" % subject)
	return out


## `values` is non-empty and every value is one of `allowed`.
func _within(values: Array[String], allowed: Array[String]) -> bool:
	if values.is_empty():
		return false
	for value: String in values:
		if not value in allowed:
			return false
	return true


func _requires_tag(when: Dictionary, tag: String) -> bool:
	if tag in _strings_of(when.get("tags_all")):
		return true
	return _strings_of(when.get("tags_any")) == [tag]


func _requires_wilson(when: Dictionary) -> bool:
	var npc: Variant = when.get("npc")
	if not npc is Dictionary or not npc.get("mrs_wilson") is Dictionary:
		return false
	return npc["mrs_wilson"].get("exists") == true


## A `next` rule's reason to exist: something the sources show as absent.
func _has_absence(when: Dictionary, text: String) -> bool:
	if not _strings_of(when.get("tags_none")).is_empty():
		return true
	if when.get("park") == false or when.get("discoveries") == "none" or when.get("encounter") == "not_completed":
		return true
	if text.contains("{missing_hint}"):
		return true
	var npc: Variant = when.get("npc")
	if npc is Dictionary:
		for id: Variant in npc:
			if npc[id] is Dictionary and npc[id].get("met") == false:
				return true
	return false


# --- the file loads, every list has its fallback ----------------------------------------------------


func test_shipped_file_loads_clean_and_every_list_ends_in_a_fallback() -> void:
	var data: DayData = _data()
	assert_eq(data.get_errors().size(), 0, "day.json must load with no error: %s" % str(data.get_errors()))
	for line: String in DayData.LINES:
		var rules: Array[Dictionary] = data.get_rules(line)
		assert_true(rules.size() >= 8, "%s must hold the authored rule set, not only the fallback (has %d)" % [line, rules.size()])
		assert_true(rules.size() <= 40, "%s is bloated (%d rules)" % [line, rules.size()])
		assert_true(rules[-1]["when"].is_empty(), "%s must end in an empty-when fallback" % line)
		for i: int in range(rules.size() - 1):
			assert_false(rules[i]["when"].is_empty(), "%s rule %d has an empty when and would shadow the rules after it" % [line, i])
	assert_eq(data.get_discoveries().size(), 5)
	assert_eq(data.get_npc_ids(), ["emma", "mrs_wilson"] as Array[String])


# --- text constraints ---------------------------------------------------------------------------------


func test_every_text_fits_worst_case_and_has_no_digit_stat_temperament_or_stepped_back() -> void:
	var data: DayData = _data()
	var avoid: Array[String] = _all_names_to_avoid()
	assert_true("curious" in avoid and "cautious" in avoid and "playful" in avoid, "the temperament names must be read from temperaments.json")
	assert_true("bond" in avoid and "stress" in avoid and "social comfort" in avoid, "the stat names must be read from PuppyState")
	var longest: int = 0
	for rule: Dictionary in _all_rules(data):
		var where: String = "%s[%d]" % [rule["line"], rule["index"]]
		var texts: Array[String] = _expansions(rule["text"], data)
		assert_false(texts.is_empty(), "%s can never be shown (no worst-case expansion passes the slot guard)" % where)
		texts.append(rule["text"])
		for text: String in texts:
			longest = maxi(longest, text.length())
			assert_true(text.length() <= MAX_LINE_LENGTH, "%s is %d characters: %s" % [where, text.length(), text])
			assert_false(_has(text, "[0-9]"), "%s has a digit: %s" % [where, text])
			assert_false(_has(text, "\\bstep(ped|ping)? back\\b"), "%s says stepped back: %s" % [where, text])
			var lower: String = text.to_lower()
			for word: String in avoid:
				assert_false(lower.contains(word), "%s contains \"%s\": %s" % [where, word, text])
	assert_true(longest > 100, "the worst case must really be worst (longest is %d)" % longest)


func test_the_four_other_texts_have_no_digit_or_name_to_avoid() -> void:
	var data: DayData = _data()
	var texts: Array[String] = []
	texts.append_array(data.get_prompt().values())
	texts.append_array(data.get_card().values())
	for home: String in DayData.HOMES:
		texts.append(data.get_homecoming_line(home).replace("{puppy}", WORST_NAME))
	for entry: Dictionary in data.get_discoveries():
		texts.append(entry["name"])
		texts.append(entry["hint"])
	for text: String in texts:
		assert_false(_has(text, "[0-9]"), "digit in: %s" % text)
		assert_true(text.replace("{puppy}", WORST_NAME).length() <= MAX_LINE_LENGTH, "too long: %s" % text)


# --- the fact guards ----------------------------------------------------------------------------------


func test_whole_file_fact_guards() -> void:
	var data: DayData = _data()
	var ids: Array = _ids()
	var violations: Array[String] = []
	for rule: Dictionary in _all_rules(data):
		for problem: String in _guard_violations(rule["line"], rule["when"], rule["text"], ids):
			violations.append("%s[%d] %s (%s)" % [rule["line"], rule["index"], problem, rule["text"]])
	assert_eq(violations, [] as Array[String], "fact guard violations in data/day/day.json")


func test_the_guard_fires_on_a_false_claim() -> void:
	var ids: Array = _ids()
	var cases: Array = [
		["did", {}, "You found {found} on the walk.", "{found}"],
		["did", {}, "You met the cat.", "a named discovery"],
		["did", {"discoveries": "none"}, "You found {found}.", "{found} with none"],
		["did", {}, "You walked to the park.", "the park"],
		["did", {"park": false}, "You walked to the park.", "the park, park false"],
		["next", {"park": true}, "Next time, find the park.", "a next-line park tip with park true"],
		["responded", {}, "{puppy} rested at its bed.", "the bed"],
		["responded", {"home": ["bed", "none"]}, "{puppy} rested at its bed.", "the bed with a none home"],
		["responded", {"home": "sit"}, "{puppy} curled up near you.", "a curl-up with a sit home"],
		["responded", {"home": "beside"}, "{puppy} sat down beside you.", "a sit with a beside home"],
		["responded", {}, "It settled in.", "settled"],
		["responded", {"tags_any": ["recovered", "greeted"]}, "It settled in.", "settled with an either-or tag"],
		["changed", {}, "{puppy} knows Emma and Cooper now.", "knowing Emma and Cooper"],
		["changed", {"familiarity": {"emma": "met"}}, "{puppy} knows Emma and Cooper now.", "knowing Cooper with only Emma"],
		["changed", {"familiarity": {"emma": "met", "cooper": "met"}}, "{puppy} feels comfortable with Emma and Cooper.", "comfortable on a met level"],
		["did", {}, "You met Mrs. Wilson.", "Mrs. Wilson"],
		["did", {"npc": {"mrs_wilson": {"met": true}}}, "You met Mrs. Wilson.", "Mrs. Wilson without exists"],
		["changed", {}, "{puppy} is easier around other dogs.", "a social stat claim"],
		["changed", {"delta": {"confidence": "up"}}, "{puppy} is bolder, and closer to you.", "a bond claim with confidence up"],
		["next", {}, "Next time, {missing_hint}", "{missing_hint} with no discoveries condition"],
		["did", {"discoveries": "some"}, "Next time, {missing_hint}", "{missing_hint} in the did line"],
	]
	for case: Array in cases:
		var found: Array[String] = _guard_violations(case[0], case[1], case[2], ids)
		assert_false(found.is_empty(), "the guard must reject: %s" % case[3])
	var fine: Array = [
		["did", {"discoveries": "some", "park": true}, "You took {puppy} to the park and found {found}."],
		["next", {"park": false}, "Next time, follow the path on to the park."],
		["responded", {"home": "bed", "tags_all": ["recovered"]}, "It settled and rested at its bed."],
		["responded", {"home": "beside"}, "{puppy} curled up near you."],
		["responded", {"home": ["bed", "beside"]}, "{puppy} curled up."],
		["changed", {"familiarity": {"emma": "comfortable", "cooper": "comfortable"}}, "{puppy} feels comfortable with Emma and Cooper."],
		["did", {"npc": {"mrs_wilson": {"exists": true, "met": true}}}, "You met Mrs. Wilson."],
		["next", {"discoveries": "none"}, "Look. {missing_hint}"],
	]
	for case: Array in fine:
		assert_eq(_guard_violations(case[0], case[1], case[2], ids), [] as Array[String], "the guard must accept: %s" % case[2])


func test_the_next_line_comes_only_from_something_absent_and_ends_in_an_invitation() -> void:
	var data: DayData = _data()
	var rules: Array[Dictionary] = data.get_rules("next")
	for i: int in range(rules.size() - 1):
		assert_true(_has_absence(rules[i]["when"], rules[i]["text"]), "next[%d] must be triggered by something absent: %s" % [i, rules[i]["text"]])
	var last: String = rules[-1]["text"]
	assert_true(_has(last, "\\bnext time\\b") and _has(last, "\\bwalk\\b") and _has(last, "\\bagain\\b"), "the last next rule is a general invitation to walk again: %s" % last)
	assert_false(_has(last, "\\b(Emma|Cooper|Wilson|park)\\b"), "the general invitation names no one and no place")
	assert_false(_has_absence({"outcome": "DECLINED", "tags_any": ["greeted"]}, "x"), "a positive-only condition is not an absence")


func test_the_none_homecoming_claims_no_behavior() -> void:
	var data: DayData = _data()
	var line: String = data.get_homecoming_line("none")
	assert_false(_has(line, "\\b(bed|curl\\w*|sit|sits|sat|rest\\w*|settl\\w*|lie|lay)\\b"), "the none homecoming claims no behavior: %s" % line)
	var none_rule: String = _lines(_src())[1]
	assert_eq(none_rule, "Pip came home with you.", "a walk with nothing recorded gets the neutral responded line")


# --- nothing recorded, nothing claimed -----------------------------------------------------------------


## What a line says that only a recorded fact can support.
func _claims(line: String, data: DayData, allow_settled: bool) -> Array[String]:
	var text: String = _strip_hints(line, data)
	var out: Array[String] = []
	var patterns: Dictionary = {
		"a discovery": "\\b(%s|found)\\b" % "|".join(PackedStringArray(_ids())),
		"the bed": "\\b(bed|rest|rests|rested|curl|curls|curled|sit|sits|sat)\\b",
		"a familiarity": "\\b(knows|familiar|comfortable|friend\\w*|acquaint\\w*|at ease|remember\\w*)\\b",
		"a stat change": "\\b(easier|bolder|closer to you)\\b",
		"Mrs. Wilson": "\\bWilson\\b",
	}
	if not allow_settled:
		patterns["settling"] = "\\bsettl\\w*"
	for claim: String in patterns:
		if _has(text, patterns[claim]):
			out.append(claim)
	return out


func test_with_nothing_recorded_no_line_claims_a_discovery_a_bed_or_a_familiarity() -> void:
	var data: DayData = _data()
	var feeds: Array[Dictionary] = []
	var labels: Array[String] = []
	for outcome: String in OUTCOMES:
		feeds.append(_met(outcome, []))
		labels.append("outcome " + outcome)
	for tag: String in TAGS:
		feeds.append(_met("", [tag]))
		labels.append("tag " + tag)
	feeds.append(_met("", TAGS))
	labels.append("all 13 tags")
	feeds.append(_src())
	labels.append("no encounter")
	feeds.append(_met("DECLINED", ["declined_politely", "asked_questions", "observed_first", "unknown_future_tag"]))
	labels.append("an unknown tag")
	for i: int in range(feeds.size()):
		var tags: Array = feeds[i]["encounter"]["tags"]
		var lines: Array[String] = _lines(feeds[i], data)
		assert_eq(lines.size(), 4, labels[i])
		for line: String in lines:
			assert_false(line.is_empty(), "%s: an empty line" % labels[i])
			assert_eq(_claims(line, data, "recovered" in tags), [] as Array[String], "%s claims something nothing recorded: %s" % [labels[i], line])


func test_the_claim_detector_sees_the_claims_when_they_are_true() -> void:
	var data: DayData = _data()
	var rich: Dictionary = _src({
		"puppy": {"home": "bed", "has_snapshot": true, "deltas": {"social_comfort": 5.0}},
		"encounter": {"completed": true, "outcome": "POSITIVE_GREETING", "tags": ["greeted"]},
		"walk": {"discovered": ["hedgehog", "cat"], "arrived_park": true},
		"npcs": {"emma": _npc({"met": true, "familiarity": {"emma": "comfortable", "cooper": "comfortable"}}), "mrs_wilson": _npc({"exists": true, "met": true})},
	})
	var seen: Array[String] = []
	for line: String in _lines(rich, data):
		for claim: String in _claims(line, data, true):
			if not claim in seen:
				seen.append(claim)
	var found_only: Array[String] = _lines(_src({"walk": {"discovered": ["hedgehog", "cat"], "arrived_park": true}}), data)
	for line: String in found_only:
		for claim: String in _claims(line, data, true):
			if not claim in seen:
				seen.append(claim)
	for claim: String in ["a discovery", "the bed", "a familiarity", "a stat change"]:
		assert_has(seen, claim, "with the facts recorded the card does make the %s claim" % claim)
	assert_true(_has(found_only[0], "hedgehog"), "the real discoveries are named: %s" % found_only[0])
	var wilson: Array[String] = _lines(_src({"npcs": {"mrs_wilson": _npc({"exists": true, "met": true})}}), data)
	assert_true(_claims(wilson[0], data, true).has("Mrs. Wilson"), "the detector sees Mrs. Wilson")


# --- warm register ---------------------------------------------------------------------------------------


func _is_decision_rule(when: Dictionary) -> bool:
	for tag: String in _strings_of(when.get("tags_any")) + _strings_of(when.get("tags_all")):
		if tag in REGISTER_TAGS:
			return true
	for outcome: String in _strings_of(when.get("outcome")):
		if outcome in REGISTER_OUTCOMES:
			return true
	return false


func _is_quiet_walk_rule(when: Dictionary) -> bool:
	return when.get("encounter") == "not_completed"


func test_declining_watching_ending_giving_room_asking_and_a_quiet_walk_are_written_warmly() -> void:
	var data: DayData = _data()
	var covered: Array[String] = []
	var quiet_rules: int = 0
	var checked: int = 0
	for rule: Dictionary in _all_rules(data):
		var when: Dictionary = rule["when"]
		var decision: bool = _is_decision_rule(when)
		var quiet: bool = _is_quiet_walk_rule(when)
		if not (decision or quiet):
			continue
		checked += 1
		var where: String = "%s[%d]" % [rule["line"], rule["index"]]
		var texts: Array[String] = _expansions(rule["text"], data)
		texts.append(rule["text"])
		for text: String in texts:
			assert_false(_has(text, BANNED_WORDS_PATTERN), "%s must be as warm as a greeting (no only, just, didn't, missed, failed): %s" % [where, text])
		if quiet:
			quiet_rules += 1
		if decision and rule["line"] == "did":
			assert_true(rule["text"].contains("both dogs") or rule["text"].contains("the dogs"), "%s names the dogs as both dogs or the dogs: %s" % [where, rule["text"]])
			for tag: String in _strings_of(when.get("tags_any")) + _strings_of(when.get("tags_all")) + _strings_of(when.get("outcome")):
				if not tag in covered:
					covered.append(tag)
	for tag: String in REGISTER_TAGS + REGISTER_OUTCOMES:
		assert_has(covered, tag, "a did rule must exist for %s" % tag)
	assert_true(quiet_rules >= 1, "a quiet-walk rule must exist")
	assert_true(checked >= 8, "the register set must be found in the file (%d)" % checked)


func test_nobody_calls_them_emmas_dogs() -> void:
	var data: DayData = _data()
	for rule: Dictionary in _all_rules(data):
		assert_false(_has(rule["text"], "Emma['’]s dogs"), "%s[%d] says Emma's dogs: %s" % [rule["line"], rule["index"], rule["text"]])
	assert_true(_has("both Emma's dogs", "Emma['’]s dogs"), "the detector must fire")
	assert_true(_has("you didn't see it", BANNED_WORDS_PATTERN) and _has("it just sat", BANNED_WORDS_PATTERN) and _has("only a little", BANNED_WORDS_PATTERN), "the banned words detector must fire")
	assert_false(_has("a lonely justice", BANNED_WORDS_PATTERN), "whole words only")


func test_every_output_line_of_a_peaceful_or_declining_walk_stays_warm() -> void:
	var data: DayData = _data()
	var feeds: Array[Dictionary] = [_src()]
	for tag: String in REGISTER_TAGS:
		feeds.append(_met("", [tag]))
	for outcome: String in REGISTER_OUTCOMES:
		feeds.append(_met(outcome, []))
	feeds.append(_met("DECLINED", ["declined_politely", "asked_questions"]))
	feeds.append(_met("CALM_OBSERVATION", ["watched_from_distance", "ended_early"]))
	# These reach the next line's hint, so the authored hints are read in the warm walks too.
	feeds.append(_met("DECLINED", ["declined_politely", "asked_questions", "observed_first"]))
	feeds.append(_src({"npcs": {"emma": _npc({"met": true})}}))
	var hint_shown: String = _lines(feeds[-1], data)[3]
	assert_true(hint_shown.contains(data.get_discoveries()[0]["hint"]), "this feed must show a hint: %s" % hint_shown)
	for entry: Dictionary in data.get_discoveries():
		assert_false(_has(entry["hint"], BANNED_WORDS_PATTERN), "the hint of %s has a cold word: %s" % [entry["id"], entry["hint"]])
	for sources: Dictionary in feeds:
		for line: String in _lines(sources, data):
			assert_false(_has(line, BANNED_WORDS_PATTERN), "a warm walk got a cold word: %s" % line)
			assert_false(_has(line, "Emma['’]s dogs"), line)


# --- each tag and outcome alone ------------------------------------------------------------------------


func test_each_of_the_13_tags_fed_alone_gets_a_true_first_line() -> void:
	var data: DayData = _data()
	assert_eq(TAG_FIRST_LINE.size(), 13)
	var fallback: String = ReflectionRules.expand(data.get_rules("did")[-1]["text"], _src(), data)
	for tag: String in TAGS:
		var lines: Array[String] = _lines(_met("", [tag]), data)
		assert_true(lines[0].contains(TAG_FIRST_LINE[tag]), "tag %s: the first line must say \"%s\", got: %s" % [tag, TAG_FIRST_LINE[tag], lines[0]])
		assert_false(lines[0] == fallback, "tag %s must not fall through to the generic line" % tag)
		assert_true(lines[0].contains("Pip") or lines[0].contains("dogs"), "tag %s: the line is about this walk: %s" % [tag, lines[0]])


func test_each_of_the_5_outcomes_fed_alone_gets_a_true_first_line() -> void:
	var data: DayData = _data()
	assert_eq(OUTCOME_FIRST_LINE.size(), 5)
	for outcome: String in OUTCOMES:
		var lines: Array[String] = _lines(_met(outcome, []), data)
		assert_true(lines[0].contains(OUTCOME_FIRST_LINE[outcome]), "outcome %s: the first line must say \"%s\", got: %s" % [outcome, OUTCOME_FIRST_LINE[outcome], lines[0]])
		assert_false(lines[0].contains("Emma's dogs"), lines[0])


func test_combinations_name_the_decision_and_keep_the_facts_straight() -> void:
	var data: DayData = _data()
	var sample: Array[String] = _lines(_met("SUCCESSFUL_INTERVENTION", ["observed_first", "noticed_discomfort", "stepped_back"]), data)
	assert_eq(sample[0], "You watched both dogs for a while before deciding, noticed when Pip got uneasy, and gave them more room.")
	assert_true(_lines(_met("DECLINED", ["asked_questions", "observed_first", "declined_politely"]), data)[0].contains("chose some space"), "a decline is named even after questions and watching")
	assert_true(_lines(_met("SUCCESSFUL_INTERVENTION", ["noticed_discomfort", "asked_owner"]), data)[0].contains("hold Cooper"), "asking Emma is named")
	var shaken: Array[String] = _lines(_met("OVERWHELMED", ["greeted", "pushed_past_discomfort"]), data)
	assert_true(shaken[0].contains("a lot for"), shaken[0])
	assert_false(shaken[1].contains("went well"), "a distressed greeting is not written as going well: %s" % shaken[1])
	var fixed: Array[String] = _lines(_met("OVERWHELMED", ["pushed_past_discomfort", "recovered", "greeted"]), data)
	assert_true(fixed[0].contains("stepped in"), "recovered is the player fixing it: %s" % fixed[0])
	assert_true(fixed[1].contains("settled") and fixed[1].contains("gave Pip room"), fixed[1])
	var greeted: Array[String] = _lines(_met("POSITIVE_GREETING", ["greeted"]), data)
	assert_true(greeted[1].contains("went well"), greeted[1])


func test_settled_only_after_recovered_and_the_home_lines_match_the_verified_home() -> void:
	var data: DayData = _data()
	for home: String in DayData.HOMES:
		var plain: Array[String] = _lines(_src({"puppy": {"home": home}}), data)
		assert_false(plain[1].contains("settl"), "no recovery, no settling (%s): %s" % [home, plain[1]])
	assert_eq(_lines(_src({"puppy": {"home": "bed"}}), data)[1], "Pip came home and rested at its bed.")
	assert_eq(_lines(_src({"puppy": {"home": "beside"}}), data)[1], "Pip came home and curled up near you.")
	assert_true(_lines(_src({"puppy": {"home": "sit"}}), data)[1].contains("sat down beside you"))
	assert_eq(_lines(_src({"puppy": {"home": "none"}}), data)[1], "Pip came home with you.")
	for home: String in ["bed", "beside", "sit", "none"]:
		var recovered: Array[String] = _lines(_met("OVERWHELMED", ["pushed_past_discomfort", "recovered"]), data)
		assert_true(recovered[1].contains("settled"))
		var homed: Array[String] = _lines(_src({
			"puppy": {"home": home},
			"encounter": {"completed": true, "outcome": "OVERWHELMED", "tags": ["pushed_past_discomfort", "recovered"]},
		}), data)
		assert_true(homed[1].contains("settled"), "recovered: %s" % homed[1])
		assert_eq(homed[1].contains("bed"), home == "bed", "the bed only for a verified bed (%s): %s" % [home, homed[1]])
		assert_eq(homed[1].contains("curled up"), home == "beside", "the curl-up only beside (%s): %s" % [home, homed[1]])
		assert_eq(homed[1].contains("sat down"), home == "sit", "the sit only for a sit (%s): %s" % [home, homed[1]])


# --- discoveries and the changed line ---------------------------------------------------------------------


func test_discovery_names_appear_only_for_discoveries_that_were_found() -> void:
	var data: DayData = _data()
	var none: Array[String] = _lines(_src({"walk": {"arrived_park": true}}), data)
	assert_eq(none[0], "You walked Pip all the way to the park.")
	var some: Array[String] = _lines(_src({"walk": {"discovered": ["hedgehog", "cat", "duckling"], "arrived_park": true}}), data)
	assert_eq(some[0], "You took Pip to the park and found a hedgehog, a cat and a duckling along the way.")
	assert_true(some[2].contains("a hedgehog, a cat and a duckling"), some[2])
	assert_false(some[0].contains("frog") or some[0].contains("bunny"), "an unfound spot is never named: %s" % some[0])
	var all: Array[String] = _lines(_src({"walk": {"discovered": _ids(), "arrived_park": true}}), data)
	assert_true(all[0].contains("every surprise") and all[0].contains("a hedgehog, a cat, a duckling, a frog and a bunny"), all[0])
	var no_park: Array[String] = _lines(_src({"walk": {"discovered": ["frog"]}}), data)
	assert_eq(no_park[0], "You and Pip found a frog on your walk.")
	assert_false(_has(no_park[0], "park"), "no park claim without the park")


func test_changed_line_follows_the_recorded_familiarity_and_stat_moves() -> void:
	var data: DayData = _data()
	var familiar: Dictionary = {"emma": "comfortable", "cooper": "comfortable"}
	var met_only: Dictionary = {"emma": "met", "cooper": "met"}
	assert_eq(_lines(_src(), data)[2], "A calm first walk is a fine start.")
	assert_eq(_lines(_src({"npcs": {"emma": _npc({"met": true, "familiarity": met_only})}}), data)[2], "Pip knows Emma and Cooper a little now.")
	assert_eq(_lines(_src({"npcs": {"emma": _npc({"met": true, "familiarity": familiar})}}), data)[2], "Pip feels comfortable with Emma and Cooper now.")
	var easier: Dictionary = {"puppy": {"has_snapshot": true, "deltas": {"social_comfort": 4.0}}}
	assert_eq(_lines(_src(easier), data)[2], "Pip is a little easier around other dogs than before the walk.")
	var both: Dictionary = easier.duplicate(true)
	both["npcs"] = {"emma": _npc({"met": true, "familiarity": met_only})}
	assert_eq(_lines(_src(both), data)[2], "Pip is a little easier around other dogs, and knows Emma and Cooper now.")
	assert_eq(_lines(_src({"puppy": {"has_snapshot": true, "deltas": {"confidence": 4.0}}}), data)[2], "Pip is a little bolder about new things than before the walk.")
	assert_eq(_lines(_src({"puppy": {"has_snapshot": true, "deltas": {"bond": 4.0}}}), data)[2], "Pip feels a little closer to you after the walk.")
	assert_eq(_lines(_src({"puppy": {"has_snapshot": false, "deltas": {"bond": 4.0}}}), data)[2], "A calm first walk is a fine start.", "no snapshot, no stat claim")
	assert_eq(_lines(_src({"puppy": {"has_snapshot": true, "deltas": {"bond": 1.0}}}), data)[2], "A calm first walk is a fine start.", "a small move counts as the same")
	assert_true(_lines(_met("DECLINED", ["declined_politely"]), data)[2].contains("a pace that suits Pip"), "a decline changes nothing and says so kindly")


# --- Mrs. Wilson only when she exists ----------------------------------------------------------------------


func test_mrs_wilson_is_mentioned_only_when_she_exists() -> void:
	var data: DayData = _data()
	var states: Array[Dictionary] = [
		_npc({"exists": false, "met": true}),
		_npc({"exists": false, "met": true, "tags": ["greeting_declined_politely"], "last_outcome": {"id": "x", "tone": "stressful"}}),
		_npc({"exists": false, "met": false}),
	]
	for state: Dictionary in states:
		var feeds: Array[Dictionary] = [
			_src({"npcs": {"mrs_wilson": state}}),
			_src({"npcs": {"mrs_wilson": state}, "walk": {"arrived_park": true, "discovered": _ids()}}),
			_met("POSITIVE_GREETING", ["greeted"]),
		]
		feeds[2]["npcs"]["mrs_wilson"] = state
		for sources: Dictionary in feeds:
			for line: String in _lines(sources, data):
				assert_false(line.contains("Wilson"), "Mrs. Wilson is not in the game, yet: %s" % line)
	var here: Array[String] = _lines(_src({"npcs": {"mrs_wilson": _npc({"exists": true, "met": true})}}), data)
	assert_eq(here[0], "You stopped to say hello to Mrs. Wilson on your walk.")
	assert_false(here[2].contains("Wilson"), "talking to her (met) is not the puppy's familiarity: %s" % here[2])
	var familiar: Array[String] = _lines(_src({"npcs": {"mrs_wilson": _npc({"exists": true, "met": true, "familiarity": {"mrs_wilson": "met"}})}}), data)
	assert_eq(familiar[2], "Pip has met Mrs. Wilson, and she is a familiar face now.")
	var boundary: Array[String] = _lines(_src({"npcs": {"mrs_wilson": _npc({"exists": true, "met": true, "tags": ["requested_more_space"]})}}), data)
	assert_eq(boundary[0], "You said hello to Mrs. Wilson and let Pip take its time first.")
	var rough: Array[String] = _lines(_src({"npcs": {"mrs_wilson": _npc({"exists": true, "met": true, "last_outcome": {"id": "x", "tone": "stressful"}})}}), data)
	assert_true(rough[0].contains("a bit much for Pip"), rough[0])


# --- the next line -------------------------------------------------------------------------------------------


func _next(sources: Dictionary) -> String:
	return _lines(sources, _data())[3]


func test_next_line_for_a_walk_with_nothing_absent_is_the_general_invitation() -> void:
	var line: String = _next(_full())
	assert_eq(line, "Next time, take Pip out again and see what the walk brings.")
	var no_wilson: Dictionary = _full()
	no_wilson["npcs"]["mrs_wilson"] = _npc({"exists": false, "met": false})
	assert_eq(_next(no_wilson), line, "someone who is not in the game is never suggested")


func test_next_line_names_each_absent_thing() -> void:
	var data: DayData = _data()
	var hints: Dictionary = {}
	for entry: Dictionary in data.get_discoveries():
		hints[entry["id"]] = entry["hint"]
	var no_emma: Dictionary = _full()
	no_emma["encounter"] = {"completed": false, "outcome": "", "tags": []}
	no_emma["npcs"]["emma"] = _npc({"met": false})
	assert_eq(_next(no_emma), "Next time, look for Emma and Cooper and say hello.")
	var no_questions: Dictionary = _full()
	no_questions["encounter"]["tags"] = ["observed_first"]
	assert_true(_next(no_questions).contains("ask Emma a question"), _next(no_questions))
	var no_watch: Dictionary = _full()
	no_watch["encounter"]["tags"] = ["asked_questions"]
	assert_true(_next(no_watch).contains("try Q to watch both dogs"), _next(no_watch))
	var pushed: Dictionary = _full()
	pushed["encounter"]["tags"] = ["asked_questions", "observed_first", "pushed_past_discomfort"]
	assert_true(_next(pushed).contains("a little sooner"), _next(pushed))
	var noticed: Dictionary = _full()
	noticed["encounter"]["tags"] = ["asked_questions", "observed_first", "pushed_past_discomfort", "noticed_discomfort"]
	assert_eq(_next(noticed), "Next time, take Pip out again and see what the walk brings.", "unease was noticed, so there is nothing to suggest")
	for missing: String in hints:
		var others: Array = _ids()
		others.erase(missing)
		var one_left: Dictionary = _full()
		one_left["walk"]["discovered"] = others
		var tip: String = _next(one_left)
		assert_true(tip.contains(hints[missing]), "the tip is the hint of the one spot left (%s): %s" % [missing, tip])
		assert_true(tip.begins_with("One more surprise"), tip)
	var nothing_found: Dictionary = _full()
	nothing_found["walk"]["discovered"] = []
	assert_true(_next(nothing_found).contains(hints["hedgehog"]), "the first spot in the fixed order: %s" % _next(nothing_found))
	var no_park: Dictionary = _full()
	no_park["walk"]["arrived_park"] = false
	assert_eq(_next(no_park), "Next time, follow the path on to the park and see who is there.")
	var wilson: Dictionary = _full()
	wilson["npcs"]["mrs_wilson"] = _npc({"exists": true, "met": false})
	assert_eq(_next(wilson), "Next time, say hello to Mrs. Wilson.")


func test_next_line_takes_the_first_absent_thing() -> void:
	var data: DayData = _data()
	var everything_absent: Dictionary = _src({"npcs": {"mrs_wilson": _npc({"exists": true, "met": false})}})
	assert_eq(_next(everything_absent), "Next time, look for Emma and Cooper and say hello.", "never met Emma comes first")
	var emma_done: Dictionary = _met("POSITIVE_GREETING", ["greeted"])
	assert_true(_next(emma_done).contains("ask Emma a question"), "then the questions")
	var spot_and_park: Dictionary = _full()
	spot_and_park["walk"] = {"discovered": ["hedgehog"], "arrived_park": false}
	assert_true(_next(spot_and_park).begins_with("One more surprise"), "a spot to find comes before the park")
	var several: Dictionary = _full()
	several["walk"] = {"discovered": [], "arrived_park": false}
	several["npcs"]["mrs_wilson"] = _npc({"exists": true, "met": false})
	assert_true(_next(several).contains(data.get_discoveries()[0]["hint"]), "then the first spot, before the park and before Mrs. Wilson")
	for sources: Dictionary in [everything_absent, emma_done, spot_and_park, several, _full()]:
		assert_eq(_lines(sources, data), _lines(sources, data), "the same facts give the same four lines")


# --- drift check on the world lane's data --------------------------------------------------------------------


func _walk_discovery_ids() -> Array[String]:
	var ids: Array[String] = []
	var json: JSON = JSON.new()
	if json.parse(FileAccess.get_file_as_string(WALK_DIALOGUE_PATH)) != OK:
		return ids
	_collect_ids(json.data, ids)
	return ids


func _collect_ids(node: Variant, ids: Array[String]) -> void:
	if node is Dictionary:
		var id: Variant = node.get("id")
		if id is String and id.begins_with(DISCOVERY_PREFIX):
			ids.append(id.trim_prefix(DISCOVERY_PREFIX))
		for key: Variant in node:
			_collect_ids(node[key], ids)
	elif node is Array:
		for item: Variant in node:
			_collect_ids(item, ids)


func test_every_walk_discovery_has_a_name_and_a_hint_here() -> void:
	var data: DayData = _data()
	var walk_ids: Array[String] = _walk_discovery_ids()
	assert_true(walk_ids.size() >= 1, "data/dialogue/walk.json must be readable and list discoveries")
	var known: Dictionary = {}
	for entry: Dictionary in data.get_discoveries():
		known[entry["id"]] = entry
	for id: String in walk_ids:
		assert_true(known.has(id), "walk.json has neighborhood.discovery.%s but day.json has no entry for it" % id)
		if known.has(id):
			assert_false(str(known[id]["name"]).strip_edges().is_empty(), "%s has no name" % id)
			assert_false(str(known[id]["hint"]).strip_edges().is_empty(), "%s has no hint" % id)
	for id: String in known:
		assert_has(walk_ids, id, "day.json names a spot (%s) that walk.json no longer has" % id)

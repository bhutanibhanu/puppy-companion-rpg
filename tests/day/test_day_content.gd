## The authored wording of data/day/day.json and its static content rules (day-flow T6, restructured by
## reflection-m2 T2 for the twelve-id schema). Every test here reads the SHIPPED file (DayData.load_default),
## never a fixture, because the owner's rules are about the words that ship: the file loads clean and every list
## ends open; every rule text fits its worst case (12-character name, every slot at its longest) within the line
## bound and has no digit, stat name, temperament name or "stepped back"; no text uses the respect-list phrases of
## design §7.5 or calls them "Emma's dogs"; the other texts (prompt, homecoming, card, page titles, phrases) have no
## digit or hidden name; with nothing recorded the pages claim nothing; and every `neighborhood.discovery.<id>` of
## the world lane's walk.json has a name and a hint here (a read-only drift check).
## The per-claim proofs (what each sentence may say given its `when`) are tests/day/test_reflection_claims.gd, the
## scene tests are test_reflection_emma.gd, test_reflection_wilson.gd and test_reflection_closing.gd (reflection-m2
## T3 to T6). The old per-test migration is in docs/features/reflection-m2/verification.md.
extends "res://tests/test_case.gd"

const DayData := preload("res://scripts/day/day_data.gd")
const ReflectionRules := preload("res://scripts/day/reflection_rules.gd")
const PuppyState := preload("res://scripts/core/puppy_state.gd")

const WALK_DIALOGUE_PATH: String = "res://data/dialogue/walk.json"
const TEMPERAMENTS_PATH: String = "res://data/puppy/temperaments.json"
const DISCOVERY_PREFIX: String = "neighborhood.discovery."

## NewGame.MAX_NAME_LENGTH is 12.
const WORST_NAME: String = "MMMMMMMMMMMM"
## A logical line (one rule text, expanded at its worst) stays below this many characters; the wrapped height of the
## longest page combinations is the layout test of T7, not this count.
const MAX_LINE_CHARS: int = 220
## The respect list (design §7.5): no authored text uses these, so a decline, a watch or an early end never reads as
## a failure.
const RESPECT_PATTERN: String = "\\b(should have|should've|mistake|failed|failure|wrong|bad choice|didn['’]t manage|too slow|too timid|missed)\\b"
## Emma has one dog, Cooper: the player's puppy is the other dog. No text says "the dogs" or "Emma's dogs".
const PLURAL_DOGS_PATTERN: String = "\\b(both dogs|the dogs|emma['’]s dogs|her dogs)\\b"


# --- helpers -------------------------------------------------------------------------------------


func _data() -> DayData:
	return DayData.load_default()


func _npc(over: Dictionary = {}) -> Dictionary:
	var out: Dictionary = {
		"exists": true, "met": false, "relationship": "stranger", "tags": [],
		"last_outcome": {"id": "", "tone": ""}, "familiarity": {},
	}
	out.merge(over, true)
	return out


## Sources with nothing recorded: no snapshot, a `none` homecoming, no discovery, no park, no familiarity, Emma and
## Mrs. Wilson in the game and not met, no home fact.
func _src(over: Dictionary = {}) -> Dictionary:
	var out: Dictionary = {
		"puppy": {"name": "Pip", "has_snapshot": false, "deltas": {}, "home": "none"},
		"encounter": {"completed": false, "outcome": "", "tags": []},
		"walk": {"discovered": [], "arrived_park": false},
		"npcs": {"emma": _npc(), "mrs_wilson": _npc()},
		"home_facts": {"met": false, "fed": false, "played": false, "rested": false, "leash": false},
	}
	for section: String in over:
		if over[section] is Dictionary and out.get(section) is Dictionary:
			out[section].merge(over[section], true)
		else:
			out[section] = over[section]
	return out


func _ids() -> Array:
	var out: Array = []
	for entry: Dictionary in _data().get_discoveries():
		out.append(entry["id"])
	return out


## Every rule of the shipped file as {line, index, when, text, optional}, in file order.
func _all_rules(data: DayData) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for line: String in DayData.LINES:
		var rules: Array[Dictionary] = data.get_rules(line)
		for i: int in range(rules.size()):
			out.append({"line": line, "index": i, "when": rules[i]["when"], "text": rules[i]["text"], "optional": rules[i].get("optional", false)})
	return out


## Sources that make every slot worst case: the longest puppy name with all five names found, with none found, and
## with exactly one spot missing (each hint takes its turn), plus Cooper as the puppy's own name, every home fact, both
## tags of {checked} and both scenes unvisited.
func _worst_case_variants() -> Array[Dictionary]:
	var ids: Array = _ids()
	var out: Array[Dictionary] = []
	var rich: Dictionary = {
		"encounter": {"tags": ["asked_questions", "observed_first"]},
		"home_facts": {"met": true, "fed": true, "played": true, "rested": true, "leash": true},
	}
	for name: String in [WORST_NAME, "Cooper"]:
		var base: Dictionary = {"puppy": {"name": name}}
		out.append(_src(_merge(base, {"walk": {"discovered": ids.duplicate()}}, rich)))
		out.append(_src(_merge(base, {"walk": {"discovered": []}}, rich)))
		for missing: Variant in ids:
			var others: Array = ids.duplicate()
			others.erase(missing)
			out.append(_src(_merge(base, {"walk": {"discovered": others}}, rich)))
	return out


func _merge(a: Dictionary, b: Dictionary, c: Dictionary) -> Dictionary:
	var out: Dictionary = a.duplicate(true)
	for extra: Dictionary in [b, c]:
		for key: String in extra:
			out[key] = (out[key] as Dictionary).merged(extra[key], true) if out.get(key) is Dictionary else extra[key]
	return out


## Every expansion of `text` that the engine could actually show (the slot guards pass).
func _expansions(text: String, data: DayData) -> Array[String]:
	var out: Array[String] = []
	for sources: Dictionary in _worst_case_variants():
		if ReflectionRules.slots_ok(text, sources, data):
			out.append(ReflectionRules.expand(text, sources, data))
	return out


func _has(text: String, pattern: String) -> bool:
	var re: RegEx = RegEx.new()
	re.compile("(?i)" + pattern)
	return re.search(text) != null


func _strip_hints(line: String, data: DayData) -> String:
	var out: String = line
	for entry: Dictionary in data.get_discoveries():
		out = out.replace(str(entry["hint"]), "")
	return out


func _names_to_avoid() -> Array[String]:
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


## The raw texts of everything the file shows: rule texts, titles, home phrases, fragments, homecoming and the card.
func _every_text(data: DayData) -> Array[String]:
	var out: Array[String] = []
	for rule: Dictionary in _all_rules(data):
		out.append(str(rule["text"]))
	for page_id: String in DayData.PAGE_IDS:
		out.append(data.get_page_title(page_id))
	for item: Dictionary in data.get_home_items():
		out.append(str(item["phrase"]))
	for key: String in DayData.PHRASE_KEYS:
		out.append(data.get_phrase(key))
	for home: String in DayData.HOMES:
		out.append(data.get_homecoming_line(home))
	for value: Variant in data.get_card().values():
		out.append(str(value))
	for value: Variant in data.get_prompt().values():
		out.append(str(value))
	return out


# --- the file loads, every list ends open ---------------------------------------------------------


func test_shipped_file_loads_clean_and_every_list_ends_open() -> void:
	var data: DayData = _data()
	assert_eq(data.get_errors().size(), 0, "day.json must load with no error: %s" % str(data.get_errors()))
	for line: String in DayData.LINES:
		var rules: Array[Dictionary] = data.get_rules(line)
		assert_true(rules.size() <= 40, "%s is bloated (%d rules)" % [line, rules.size()])
		assert_true(rules[-1]["when"].is_empty(), "%s must end in an empty-when rule" % line)
		if line in DayData.REQUIRED_LINES:
			assert_false(str(rules[-1]["text"]).is_empty(), "%s always says something" % line)
		else:
			assert_eq(rules[-1].get("optional", false), true, "%s ends in optional silence" % line)
		for i: int in range(rules.size() - 1):
			if rules[i]["when"].is_empty():
				var text: String = str(rules[i]["text"])
				var guarded: bool = false
				for slot: String in ["{prep}", "{checked}", "{unvisited}", "{found}", "{missing_hint}"]:
					guarded = guarded or text.contains(slot)
				assert_true(guarded, "%s rule %d has an empty when and no guarded slot, so it would shadow the rules after it" % [line, i])
	assert_eq(data.get_discoveries().size(), 5)
	assert_eq(data.get_npc_ids(), ["emma", "mrs_wilson"] as Array[String])


# --- length and forbidden content -------------------------------------------------------------------


func test_every_rule_text_fits_worst_case_and_has_no_digit_stat_temperament_or_stepped_back() -> void:
	var data: DayData = _data()
	var avoid: Array[String] = _names_to_avoid()
	assert_true(avoid.size() > 10, "the names to avoid were read (stats and temperaments)")
	for rule: Dictionary in _all_rules(data):
		var text: String = str(rule["text"])
		if text.is_empty():
			continue
		var where: String = "%s[%d]" % [rule["line"], rule["index"]]
		assert_false(_has(text, "[0-9]"), where + ": no digit in the template")
		assert_false(_has(text, "stepped back"), where + ": no \"stepped back\" (the player did not move backward)")
		for expanded: String in _expansions(text, data):
			assert_true(_strip_hints(expanded, data).length() <= MAX_LINE_CHARS, "%s: %d characters at worst: %s" % [where, expanded.length(), expanded])
			var lower: String = _strip_hints(expanded, data).replace(WORST_NAME, "").to_lower()
			for name: String in avoid:
				assert_false(_has(lower, "\\b%s\\b" % name), "%s: no stat or temperament name (%s) in: %s" % [where, name, expanded])
			assert_false(_has(expanded, "[0-9]"), where + ": no digit once expanded: " + expanded)
		assert_true(not _expansions(text, data).is_empty() or text.contains("{found}") or text.contains("{missing_hint}"), where + ": the worst-case variants can show this text")


func test_the_other_texts_have_no_digit_or_hidden_name() -> void:
	var data: DayData = _data()
	var avoid: Array[String] = _names_to_avoid()
	for text: String in _every_text(data):
		assert_false(_has(text, "[0-9]"), "no digit in: " + text)
		for name: String in avoid:
			assert_false(_has(text, "\\b%s\\b" % name), "no stat or temperament name (%s) in: %s" % [name, text])


func test_no_text_uses_the_respect_list_or_plural_dogs() -> void:
	var data: DayData = _data()
	for text: String in _every_text(data):
		assert_false(_has(text, RESPECT_PATTERN), "respect list: " + text)
		assert_false(_has(text, PLURAL_DOGS_PATTERN), "Emma has one dog: " + text)


func test_no_template_attaches_a_state_or_a_pronoun_to_cooper() -> void:
	var data: DayData = _data()
	for rule: Dictionary in _all_rules(data):
		var text: String = str(rule["text"])
		for sentence: String in text.split(". "):
			if not (sentence.contains("{cooper}") or sentence.contains("Cooper")):
				continue
			assert_false(_has(sentence, "{cooper}\\W+(was|is|felt|feels|seemed|seems|looked|looks|got|became|stayed|stays)\\b"), "no state for Cooper in: " + sentence)
			assert_false(_has(sentence, "{cooper}\\W+\\w*\\W*(happy|excited|calm|nervous|uneasy|scared|worried|comfortable)"), "no feeling for Cooper in: " + sentence)


# --- nothing recorded means nothing claimed ----------------------------------------------------------


func test_with_nothing_recorded_the_pages_claim_nothing() -> void:
	var data: DayData = _data()
	var pages: Array[Dictionary] = ReflectionRules.build_pages(_src(), data)
	var ids: Array[String] = []
	var joined: String = ""
	for page: Dictionary in pages:
		ids.append(page["id"])
		joined += " " + " ".join(page["lines"])
	assert_eq(ids, ["looking"] as Array[String], "a bare outing is the Looking back page only, no empty pages")
	var lower: String = joined.to_lower()
	for word: String in ["hedgehog", " cat", "duckling", "frog", "bunny", "park", " bed", "curled", "sat down", "knows", "familiar", "comfortable", "calm", "pushed", "uneasy", "enjoyed", "held back"]:
		assert_false(lower.contains(word), "no claim (%s) from an empty record: %s" % [word, joined])
	assert_false(_has(joined, "[0-9]"))
	var lines: Array = pages[0]["lines"]
	assert_eq(lines[0], "That was your first walk together.", "no snapshot: the neutral comparison")
	assert_eq(lines[-1], "Pip came home with you.", "a none homecoming claims no behavior")


func test_the_none_homecoming_claims_no_behavior() -> void:
	var data: DayData = _data()
	var line: String = ""
	for page: Dictionary in ReflectionRules.build_pages(_src({"puppy": {"home": "none"}}), data, true):
		for i: int in range(page["lines"].size()):
			if page["explain"][i]["line"] == "home_end":
				line = page["lines"][i]
	assert_eq(line, "Pip came home with you.")
	assert_false(_has(line, "\\b(bed|curl\\w*|sit|sits|sat|rest\\w*|settl\\w*|nap\\w*|sleep\\w*)\\b"), line)
	for text: String in [data.get_homecoming_line("none")]:
		assert_false(_has(text, "\\b(bed|curl\\w*|sit|sits|sat|rest\\w*|settl\\w*)\\b"), text)


func test_discovery_names_appear_only_for_discoveries_that_were_found() -> void:
	var data: DayData = _data()
	var none_found: String = _joined_lines(_src({"walk": {"arrived_park": true}}), data)
	for entry: Dictionary in data.get_discoveries():
		assert_false(none_found.to_lower().contains(str(entry["id"])), "no %s when none was found: %s" % [entry["id"], none_found])
	for entry: Dictionary in data.get_discoveries():
		var one: String = _joined_lines(_src({"walk": {"discovered": [entry["id"]]}}), data)
		assert_true(one.contains(str(entry["name"])), "%s is named once found: %s" % [entry["id"], one])
		for other: Dictionary in data.get_discoveries():
			if other["id"] != entry["id"]:
				assert_false(_strip_hints(one, data).to_lower().contains(str(other["id"])), "%s is not named when only %s was found: %s" % [other["id"], entry["id"], one])
	var all: String = _joined_lines(_src({"walk": {"discovered": _ids(), "arrived_park": true}}), data)
	for entry: Dictionary in data.get_discoveries():
		assert_true(all.contains(str(entry["name"])), "every name appears when all were found")
	assert_false(all.contains("more surprises"), "nothing is missing, so no hint to a missing surprise")


func _joined_lines(sources: Dictionary, data: DayData) -> String:
	var out: Array[String] = []
	for page: Dictionary in ReflectionRules.build_pages(sources, data):
		out.append_array(page["lines"])
	return " ".join(out)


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

## The claim linter of reflection-m2 (design §7.1, R9d2 condition 4): a REGRESSION AID that checks authored wording
## against what each sentence is allowed to say. It is not a proof that all language is true: the human wording review
## (docs/features/reflection-m2/card-samples.md) and the fixture matrix stay the language gate.
##
## Two layers share one table of CLAIM FAMILIES (a phrase pattern and the facts that license it):
##  * STATIC layer: `lint_rule(line, when, text)` and `lint_raw(reflection)` read the UNEXPANDED templates in
##    data/day/day.json. Names are slots there ({puppy}, {cooper}, {emma_and_cooper}), so a name can never be mistaken
##    for wording. A claim is licensed only when the rule's `when` GUARANTEES the fact (a tag in `tags_all`, a single-tag
##    `tags_any`, an outcome that is one of the licensing ones, a familiarity level, a delta word, ...).
##  * DYNAMIC layer: `lint_pages(sources, data)` renders real coherent histories and checks every rendered line against
##    the SOURCES THEMSELVES (the facts of the history), through the rule that produced it (`explain`). The puppy's name is
##    replaced by a placeholder first, so wording is never matched against an owner-entered name ("Calm", "Stress").
## Plus placement and content checks that need no fact: no digit, the respect list, no plural dogs, no state or pronoun
## for Cooper, stat-delta wording only on the closing page, stronger-than-the-flag home words, dead Mrs. Wilson rules.
##
## `lint_*` return violation messages (an empty Array is clean). Reference: `const ClaimLint := preload("res://tests/day/claim_lint.gd")`.
extends RefCounted

const DayData := preload("res://scripts/day/day_data.gd")
const ReflectionRules := preload("res://scripts/day/reflection_rules.gd")
const PuppyState := preload("res://scripts/core/puppy_state.gd")

const PETTING_PATH: String = "res://data/npcs/petting/mrs_wilson.json"
const NAME_PLACEHOLDER: String = "@PUPPY@"
const LEVELS: Array[String] = ["unfamiliar", "met", "comfortable"]
const RESPECT_PATTERN: String = "\\b(should have|should've|mistake|failed|failure|wrong|bad choice|didn['’]t manage|too slow|too timid|missed)\\b"
const PLURAL_DOGS_PATTERN: String = "\\b(both dogs|the dogs|emma['’]s dogs|her dogs)\\b"
const HOME_LINES: Array[String] = ["home_did", "home_next", "home_end"]
const HOME_STRONGER_PATTERN: String = "\\b(ate|eaten|eating|enjoyed|clipped|attached|fastened|slept|asleep|wagged|settled|played happily|in its bed|into its bed|curled|curls|climbed|played with)\\b"
const DELTA_PHRASE_FAMILIES: Array[String] = [
	"easier_dogs", "bolder", "closer", "on_edge", "less_sure_dogs", "less_sure_new", "calmer", "much_same", "compared",
]

## The families. `re` is matched case-insensitively against the template (static) or the rendered line (dynamic); `need`
## is the fact expression that licenses it (see `_holds_static` and `_holds_dynamic`); `sample` is a template that
## contains the phrase (the lying-line tests build a rule from it). Name-free by design.
## T10: the home phrases that need home-actions' completed-action details (`need` = ["home_detail", detail id, published value or "any"]).
## They apply to the `home_items` (static: the variant's own `when`; dynamic: `sources.home_details`) and to the rendered `home_did` line only, never to
## the rule lists, so they are not in FAMILIES and need no license in a rule's `when`.
const HOME_DETAIL_FAMILIES: Array[Dictionary] = [
	{"id": "home_fed", "re": "\\b(fed|ate|eat|eating)\\b", "need": ["home_detail", "fed_result", "ate"], "sample": "fed it"},
	{"id": "home_clipped", "re": "\\b(clipped|attached|fastened)\\b", "need": ["home_detail", "leash_result", "clipped"], "sample": "clipped the leash on it"},
	{"id": "home_tug", "re": "\\bplayed tug\\b", "need": ["home_detail", "toy_choice", "tug"], "sample": "played tug with it"},
	{"id": "home_ball", "re": "\\bplayed ball\\b", "need": ["home_detail", "toy_choice", "ball"], "sample": "played ball with it"},
	{"id": "home_played", "re": "\\bplayed\\b", "need": ["home_detail", "toy_result", "played"], "sample": "played with it"},
	{"id": "home_stayed_still", "re": "\\bstayed still\\b", "need": ["home_detail", "meeting_choice", "kneel"], "sample": "stayed still and watched {puppy} come over"},
	{"id": "home_called", "re": "\\bcalled\\b", "need": ["home_detail", "meeting_choice", "call"], "sample": "called {puppy} and watched it come over"},
	{"id": "home_room", "re": "\\bsome room\\b", "need": ["home_detail", "meeting_choice", "space"], "sample": "gave {puppy} some room as it came over"},
	{"id": "home_came", "re": "\\b(come|came) over\\b", "need": ["home_detail", "meeting_result", "any"], "sample": "stayed still and watched {puppy} come over"},
	{"id": "home_came_slowly", "re": "\\b(come|came) over slowly\\b", "need": ["home_detail", "meeting_result", "came_over_slowly"], "sample": "called {puppy} and watched it come over slowly"},
	{"id": "home_hesitating", "re": "\\bafter hesitating\\b", "need": ["home_detail", "meeting_result", "hesitated_then_came"], "sample": "stayed still and watched {puppy} come over after hesitating"},
	{"id": "home_hop", "re": "\\bwith a hop\\b", "need": ["home_detail", "meeting_result", "came_over_with_hop"], "sample": "stayed still and watched {puppy} come over with a hop"},
	{"id": "home_exploring", "re": "\\bafter exploring\\b", "need": ["home_detail", "meeting_result", "explored_then_came"], "sample": "stayed still and watched {puppy} come over after exploring a little"},
	{"id": "home_nap", "re": "\\blie down for a nap\\b", "need": ["home_detail", "rest_result", "rested"], "sample": "watched it lie down for a nap"},
]
const FAMILIES: Array[Dictionary] = [
	{"id": "too_much", "re": "\\bbecame too much\\b", "need": ["outcome", ["OVERWHELMED"]], "sample": "It became too much for {puppy}."},
	{"id": "not_too_much", "re": "\\bdidn['’]t become too much\\b", "need": ["all", [["outcome", ["SUCCESSFUL_INTERVENTION"]], ["tag", "noticed_discomfort"]]], "sample": "When {puppy} looked uneasy, you stepped in, and it didn't become too much."},
	{"id": "continue_greeting", "re": "\\bchose to continue the greeting\\b", "need": ["tag", "pushed_past_discomfort"], "sample": "You chose to continue the greeting after {puppy} showed signs of unease."},
	{"id": "help_recover", "re": "\\bhelp it recover\\b", "need": ["tag", "recovered"], "sample": "It became too much for {puppy} at one point, and you stepped in to help it recover."},
	{"id": "later_hello", "re": "\\bdid say hello\\b", "need": ["all", [["outcome", ["OVERWHELMED"]], ["tag", "greeted"]]], "sample": "Later, {puppy} and {cooper} did say hello."},
	{"id": "stepped_in_early", "re": "\\bstepped in early\\b", "need": ["tag", "noticed_discomfort"], "sample": "You stepped in early when {puppy} looked uneasy."},
	{"id": "gave_room", "re": "\\bmore room\\b", "need": ["tag", "stepped_back"], "sample": "You gave {emma_and_cooper} more room."},
	{"id": "asked_hold", "re": "\\basked emma to hold\\b", "need": ["tag", "asked_owner"], "sample": "You asked Emma to hold {cooper}."},
	{"id": "ended_meeting", "re": "\\bended the meeting\\b", "need": ["tag", "ended_early"], "sample": "You ended the meeting."},
	{"id": "went_well", "re": "\\bit went well\\b", "need": ["all", [["outcome", ["POSITIVE_GREETING"]], ["tag", "greeted"]]], "sample": "{puppy} and {cooper} said hello, and it went well."},
	{"id": "comfortable_emma", "re": "\\bfeels comfortable with\\b", "need": ["emma_fam", "comfortable"], "sample": "{puppy} feels comfortable with {emma_and_cooper} now."},
	{"id": "knows_emma", "re": "\\bknows (\\{emma_and_cooper\\}|emma and (cooper|her dog)) a little now\\b", "need": ["emma_fam", "met"], "sample": "{puppy} knows {emma_and_cooper} a little now."},
	{"id": "knows_her", "re": "\\bknows mrs\\. wilson a little now\\b", "need": ["wilson_fam", "met"], "sample": "{puppy} knows Mrs. Wilson a little now."},
	{"id": "familiar_face", "re": "\\bfamiliar face\\b", "need": ["wilson_fam", "met"], "sample": "Mrs. Wilson is a familiar face now."},
	{"id": "enjoyed", "re": "\\benjoyed being petted\\b", "need": ["wilson_tag", "puppy_enjoyed_petting"], "sample": "{puppy} enjoyed being petted."},
	{"id": "held_back", "re": "\\bheld back from being petted\\b", "need": ["wilson_tag", "puppy_avoided_petting"], "sample": "{puppy} held back from being petted."},
	{"id": "fine_with", "re": "\\bwas fine with that\\b", "need": ["wilson_tag", "puppy_avoided_petting"], "sample": "Mrs. Wilson was fine with that."},
	{"id": "chat", "re": "\\bstopped to chat\\b", "need": ["wilson_met"], "sample": "You stopped to chat with Mrs. Wilson."},
	{"id": "not_ready_for_pets", "re": "\\bwasn['’]t ready for pets\\b", "need": ["wilson_tag", "petting_declined_politely"], "sample": "You told Mrs. Wilson that {puppy} wasn't ready for pets today."},
	{"id": "go_slowly", "re": "\\basked mrs\\. wilson to go slowly\\b", "need": ["wilson_tag", "asked_to_go_slowly"], "sample": "You asked Mrs. Wilson to go slowly."},
	{"id": "sniff_first", "re": "\\byou let .{0,40}sniff mrs\\. wilson['’]s hand first\\b", "need": ["wilson_tag", "let_puppy_sniff_first"], "sample": "You let {puppy} sniff Mrs. Wilson's hand first."},
	{"id": "nothing_pushed", "re": "\\bnothing was pushed\\b", "need": ["any", [["all", [["outcome", ["DECLINED"]], ["tag", "declined_politely"]]], ["wilson_tag", "petting_declined_politely"]]], "sample": "That is a fair choice: nothing was pushed."},
	{"id": "no_greeting", "re": "\\bno greeting this time\\b", "need": ["all", [["outcome", ["CALM_OBSERVATION"]], ["tag_none", "greeted"]]], "sample": "There was no greeting this time."},
	{"id": "watched", "re": "\\bwatched from a distance\\b", "need": ["tag", "watched_from_distance"], "sample": "You and {puppy} watched from a distance."},
	{"id": "walked_away", "re": "\\bwalked away\\b", "need": ["tag", "walked_away"], "sample": "You and {puppy} walked away from {emma_and_cooper}."},
	{"id": "slow_hello", "re": "\\bslow hello\\b", "need": ["tag", "approached_gradually"], "sample": "You began a slow hello with {emma_and_cooper}."},
	{"id": "close_distance", "re": "\\bclose the distance one step at a time\\b", "need": ["all", [["tag", "approached_gradually"], ["outcome", ["POSITIVE_GREETING", "SUCCESSFUL_INTERVENTION"]]]], "sample": "You let {puppy} close the distance one step at a time."},
	{"id": "stayed_calm", "re": "\\b(stayed|stays|stay|remained|remains|felt|feels|seemed|seems|looked|looks) (calm|relaxed|fine|settled|at ease)\\b|\\bcalmly\\b", "need": ["never"], "sample": "It stayed calm."},
	{"id": "home_bed", "re": "\\blay down beside its bed\\b", "need": ["home", "bed"], "sample": "Back home, {puppy} lay down beside its bed."},
	{"id": "home_beside", "re": "\\blay down beside you\\b", "need": ["home", "beside"], "sample": "Back home, {puppy} lay down beside you."},
	{"id": "home_sit", "re": "\\bsat down beside you\\b", "need": ["home", "sit"], "sample": "Back home, {puppy} sat down beside you."},
	{"id": "easier_dogs", "re": "\\beasier around other dogs\\b", "need": ["delta", "social_comfort", "up"], "sample": "Compared with when you set out, {puppy} is a little easier around other dogs."},
	{"id": "bolder", "re": "\\bbolder with new things\\b", "need": ["delta", "confidence", "up"], "sample": "{puppy} is a little bolder with new things."},
	{"id": "closer", "re": "\\bcloser to you\\b", "need": ["delta", "bond", "up"], "sample": "{puppy} feels a little closer to you."},
	{"id": "on_edge", "re": "\\bmore on edge\\b", "need": ["delta", "stress", "up"], "sample": "{puppy} is a little more on edge."},
	{"id": "less_sure_dogs", "re": "\\bless sure around other dogs\\b", "need": ["delta", "social_comfort", "down"], "sample": "{puppy} is a little less sure around other dogs."},
	{"id": "less_sure_new", "re": "\\bless sure with new things\\b", "need": ["delta", "confidence", "down"], "sample": "{puppy} is a little less sure with new things."},
	{"id": "calmer", "re": "\\bcalmer\\b", "need": ["delta", "stress", "down"], "sample": "{puppy} is calmer."},
	{"id": "much_same", "re": "\\bmuch the same\\b", "need": ["delta_all_same", ["bond", "confidence", "social_comfort", "stress"]], "sample": "{puppy} is much the same, which is a fine start."},
	{"id": "compared", "re": "\\bcompared with when you set out\\b", "need": ["snapshot"], "sample": "Compared with when you set out, {puppy} is a little calmer."},
	{"id": "every_surprise", "re": "\\bevery surprise\\b", "need": ["discoveries", ["all"]], "sample": "You found every surprise on the walk."},
	{"id": "more_surprises", "re": "\\bmore surprises\\b", "need": ["discoveries", ["some"]], "sample": "You found {found}, and there are more surprises out there."},
	{"id": "park", "re": "\\bto the park\\b", "need": ["park", true], "sample": "You walked {puppy} all the way to the park."},
]


# --- the layers ----------------------------------------------------------------------------------


## Static: one rule's template against its own `when`. `line` is the line id.
static func lint_rule(line: String, when: Dictionary, text: String) -> Array[String]:
	var out: Array[String] = []
	var where: String = "%s: \"%s\"" % [line, text]
	for family: Dictionary in FAMILIES:
		if _matches(family["re"], text) and not _holds_static(family["need"], when):
			out.append("%s needs the proof of '%s' (%s) in its when" % [where, family["id"], str(family["need"])])
		if family["id"] in DELTA_PHRASE_FAMILIES and _matches(family["re"], text) and line != "changed":
			out.append("%s: since-the-first-exit wording ('%s') belongs on the closing page's changed line only" % [where, family["id"]])
	out.append_array(_content(line, text, where))
	if text.contains("{missing_hint}"):
		if line != "walk":
			out.append("%s: {missing_hint} belongs in the walk line only" % where)
		if not _holds_static(["discoveries", ["none", "some"]], when):
			out.append("%s: {missing_hint} needs discoveries none or some" % where)
	if text.contains("{found}") and not _holds_static(["discoveries", ["some", "all"]], when):
		out.append("%s: {found} needs discoveries some or all" % where)
	return out


## Static: every rule of a raw `reflection` object ({line id: [rules]}) plus the dead Mrs. Wilson rules.
static func lint_raw(reflection: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for line: Variant in reflection:
		if str(line).begins_with("_") or not reflection[line] is Array:
			continue
		for i: int in range((reflection[line] as Array).size()):
			var rule: Variant = reflection[line][i]
			if not rule is Dictionary or not rule.get("when") is Dictionary or not rule.get("text") is String:
				continue
			for message: String in lint_rule(str(line), rule["when"], rule["text"]):
				out.append("%s[%d] %s" % [line, i, message])
			for message: String in dead_rules(rule["when"]):
				out.append("%s[%d]: %s" % [line, i, message])
	return out


## Static: the home phrases and the fragments (the {prep}, {checked}, {unvisited} building blocks) carry no claim
## stronger than their flag and no forbidden content.
static func lint_pieces(data: DayData) -> Array[String]:
	var out: Array[String] = []
	for item: Dictionary in data.get_home_items():
		for key: String in ["phrase", "first"]:
			var text: String = str(item[key])
			out.append_array(_content("home_item:%s:%s" % [item["id"], key], text, text))
			if _matches(HOME_STRONGER_PATTERN, text):
				out.append("home item %s (%s): \"%s\" claims more than the flag proves" % [item["id"], key, text])
			for family: Dictionary in HOME_DETAIL_FAMILIES:
				if _matches(family["re"], text) and not _holds_static(family["need"], {}):
					out.append("home item %s (%s): \"%s\" needs the proof of '%s' (a variant with its detail)" % [item["id"], key, text, family["id"]])
		# the completed-action variants (T10): every claim word needs its published detail in the variant's own `when`
		for variant: Dictionary in item.get("variants", []):
			for key: String in ["phrase", "first"]:
				var vtext: String = str(variant[key])
				out.append_array(_content("home_item:%s:variant:%s" % [item["id"], key], vtext, vtext))
				# words stronger than anything the details publish (enjoyed, slept, wagged, settled, ...) are never licensed; only
				# "clipped" and "played with" are, by their own detail in this variant's when
				var unproven: String = vtext
				if str(variant["when"].get("leash_result", "")) == "clipped":
					unproven = unproven.replace("clipped", "")
				if str(variant["when"].get("toy_result", "")) == "played":
					unproven = unproven.replace("played with", "")
				if _matches(HOME_STRONGER_PATTERN, unproven):
					out.append("home item %s variant %s (%s): \"%s\" claims more than its details prove" % [item["id"], str(variant["when"]), key, vtext])
				for family: Dictionary in HOME_DETAIL_FAMILIES:
					if _matches(family["re"], vtext) and not _holds_static(family["need"], variant["when"]):
						out.append("home item %s variant %s (%s): \"%s\" needs the proof of '%s' (%s) in its when" % [item["id"], str(variant["when"]), key, vtext, family["id"], str(family["need"])])
	for key: String in DayData.PHRASE_KEYS:
		out.append_array(_content("phrase:" + key, data.get_phrase(key), data.get_phrase(key)))
	for page_id: String in DayData.PAGE_IDS:
		out.append_array(_content("title:" + page_id, data.get_page_title(page_id), data.get_page_title(page_id)))
	return out


## Dynamic: the pages the real engine renders from `sources`, each line checked against the facts of the sources.
static func lint_pages(sources: Dictionary, data: DayData) -> Array[String]:
	var out: Array[String] = []
	var name: String = str((sources.get("puppy", {}) as Dictionary).get("name", ""))
	for page: Dictionary in ReflectionRules.build_pages(sources, data, true):
		for i: int in range(page["lines"].size()):
			var line: String = str(page["explain"][i]["line"])
			var text: String = str(page["lines"][i])
			if not name.is_empty():
				text = text.replace(name, NAME_PLACEHOLDER)
			out.append_array(lint_rendered(line, text, sources, data))
	return out


## Dynamic: one rendered line (names already replaced) against the sources.
static func lint_rendered(line: String, text: String, sources: Dictionary, data: DayData) -> Array[String]:
	var out: Array[String] = []
	var where: String = "%s: \"%s\"" % [line, text]
	for family: Dictionary in FAMILIES:
		if _matches(family["re"], text) and not _holds_dynamic(family["need"], sources, data):
			out.append("%s claims '%s' but the record does not prove it" % [where, family["id"]])
		if family["id"] in DELTA_PHRASE_FAMILIES and _matches(family["re"], text) and line != "changed":
			out.append("%s: since-the-first-exit wording ('%s') outside the changed line" % [where, family["id"]])
	if line == "home_did":
		for family: Dictionary in HOME_DETAIL_FAMILIES:
			if _matches(family["re"], text) and not _holds_dynamic(family["need"], sources, data):
				out.append("%s claims '%s' but the completed-action details do not prove it" % [where, family["id"]])
	out.append_array(_content(line, _without_proven_home_claims(line, text, sources), where, true))
	return out


## The home words the completed-action details PROVE (their families were checked above) are not "stronger than the flag" for the
## rendered stronger-words check; everything else in a home line still is.
static func _without_proven_home_claims(line: String, text: String, sources: Dictionary) -> String:
	if line != "home_did":
		return text
	var details: Dictionary = sources.get("home_details", {}) if sources.get("home_details") is Dictionary else {}
	var out: String = text
	if str(details.get("leash_result", "")) == "clipped":
		out = out.replace("clipped", "")
	if str(details.get("toy_result", "")) == "played":
		out = out.replace("played with", "")
	return out


## Mrs. Wilson rules that can never fire: a tag or outcome id she cannot be given, or a tone she cannot have.
static func dead_rules(when: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var npc: Variant = when.get("npc")
	if not npc is Dictionary or not (npc as Dictionary).get("mrs_wilson") is Dictionary:
		return out
	var vocab: Dictionary = _wilson_vocabulary()
	var sub: Dictionary = npc["mrs_wilson"]
	for key: String in ["tags_any", "tags_all", "tags_none"]:
		if sub.get(key) is Array:
			for tag: Variant in sub[key]:
				if not str(tag) in vocab["tags"]:
					out.append("dead Mrs. Wilson rule: she can never carry the tag '%s' (%s)" % [tag, vocab["tags"]])
	if sub.has("outcome_id"):
		var ids: Array = sub["outcome_id"] if sub["outcome_id"] is Array else [sub["outcome_id"]]
		for id: Variant in ids:
			if not str(id) in vocab["outcomes"]:
				out.append("dead Mrs. Wilson rule: she can never have the outcome id '%s'" % id)
	if sub.has("tone") and not str(sub["tone"]) in vocab["tones"]:
		out.append("dead Mrs. Wilson rule: she can never have the tone '%s' (%s)" % [sub["tone"], vocab["tones"]])
	return out


# --- content checks that need no fact -----------------------------------------------------------


static func _content(line: String, text: String, where: String, rendered: bool = false) -> Array[String]:
	var out: Array[String] = []
	if not rendered and _matches("[0-9]", text):
		out.append("%s: no digit in a template" % where)
	if _matches(RESPECT_PATTERN, text):
		out.append("%s: respect list" % where)
	if _matches(PLURAL_DOGS_PATTERN, text):
		out.append("%s: Emma has one dog (no \"both dogs\" / \"the dogs\")" % where)
	if _matches("\\bstepped back\\b", text):
		out.append("%s: \"stepped back\" says the player moved backward" % where)
	if not rendered:
		for sentence: String in text.split(". "):
			if sentence.contains("{cooper}") or sentence.contains("{emma_and_cooper}"):
				if _matches("\\{cooper\\}\\W+(was|is|felt|feels|seemed|seems|looked|looks|got|became|stayed|stays)\\b", sentence):
					out.append("%s: no state for Cooper in: %s" % [where, sentence])
	if line in HOME_LINES and _matches(HOME_STRONGER_PATTERN, text):
		out.append("%s: a home line claims more than the flags prove" % where)
	return out


static func _matches(pattern: String, text: String) -> bool:
	var re: RegEx = RegEx.new()
	re.compile("(?i)" + pattern)
	return re.search(text) != null


static func _rank(level: Variant) -> int:
	return maxi(LEVELS.find(level), 0) if level is String else 0


# --- what a `when` guarantees (static layer) -----------------------------------------------------


static func _strings(value: Variant) -> Array[String]:
	var out: Array[String] = []
	if value is String:
		out.append(value)
	elif value is Array:
		for item: Variant in value:
			if item is String:
				out.append(item)
	return out


static func _guaranteed_tags(when: Dictionary) -> Array[String]:
	var out: Array[String] = _strings(when.get("tags_all"))
	var any: Array[String] = _strings(when.get("tags_any"))
	if any.size() == 1:
		out.append(any[0])
	return out


static func _npc_sub(when: Dictionary, id: String) -> Dictionary:
	var npc: Variant = when.get("npc")
	if npc is Dictionary and (npc as Dictionary).get(id) is Dictionary:
		return npc[id]
	return {}


static func _sub_tags(sub: Dictionary) -> Array[String]:
	var out: Array[String] = _strings(sub.get("tags_all"))
	var any: Array[String] = _strings(sub.get("tags_any"))
	if any.size() == 1:
		out.append(any[0])
	return out


static func _holds_static(need: Array, when: Dictionary) -> bool:
	match need[0]:
		"never":
			return false
		"all":
			for sub: Array in need[1]:
				if not _holds_static(sub, when):
					return false
			return true
		"any":
			for sub: Array in need[1]:
				if _holds_static(sub, when):
					return true
			return false
		"outcome":
			var outcomes: Array[String] = _strings(when.get("outcome"))
			if outcomes.is_empty():
				return false
			for outcome: String in outcomes:
				if not outcome in need[1]:
					return false
			return true
		"tag":
			return need[1] in _guaranteed_tags(when)
		"tag_none":
			return need[1] in _strings(when.get("tags_none"))
		"wilson_tag":
			return need[1] in _sub_tags(_npc_sub(when, "mrs_wilson"))
		"wilson_fam":
			var fam: Variant = _npc_sub(when, "mrs_wilson").get("familiarity")
			return fam is Dictionary and _rank((fam as Dictionary).get("mrs_wilson")) >= _rank(need[1])
		"emma_fam":
			var emma: Variant = _npc_sub(when, "emma").get("familiarity")
			return emma is Dictionary and _rank((emma as Dictionary).get("emma")) >= _rank(need[1]) and _rank((emma as Dictionary).get("cooper")) >= _rank(need[1])
		"wilson_met":
			var sub: Dictionary = _npc_sub(when, "mrs_wilson")
			return sub.get("met") == true or not _sub_tags(sub).is_empty() or sub.has("outcome_id")
		"home":
			var homes: Array[String] = _strings(when.get("home"))
			return not homes.is_empty() and homes == [need[1]]
		"home_detail":
			return when.has(need[1]) and (str(need[2]) == "any" or str(when[need[1]]) == str(need[2]))
		"delta":
			var delta: Variant = when.get("delta")
			return delta is Dictionary and (delta as Dictionary).get(need[1]) == need[2]
		"delta_all_same":
			var all_same: Variant = when.get("delta")
			if not all_same is Dictionary:
				return false
			for stat: String in need[1]:
				if (all_same as Dictionary).get(stat) != "same":
					return false
			return true
		"snapshot":
			return when.get("delta") is Dictionary and not (when["delta"] as Dictionary).is_empty()
		"discoveries":
			return str(when.get("discoveries", "")) in need[1]
		"park":
			return when.get("park") is bool and when["park"] == need[1]
	return false


# --- what the sources prove (dynamic layer) --------------------------------------------------------


static func _holds_dynamic(need: Array, sources: Dictionary, data: DayData) -> bool:
	var encounter: Dictionary = sources.get("encounter", {}) if sources.get("encounter") is Dictionary else {}
	var tags: Array[String] = _strings(encounter.get("tags"))
	var npcs: Dictionary = sources.get("npcs", {}) if sources.get("npcs") is Dictionary else {}
	var wilson: Dictionary = npcs.get("mrs_wilson", {}) if npcs.get("mrs_wilson") is Dictionary else {}
	var emma: Dictionary = npcs.get("emma", {}) if npcs.get("emma") is Dictionary else {}
	var puppy: Dictionary = sources.get("puppy", {}) if sources.get("puppy") is Dictionary else {}
	match need[0]:
		"never":
			return false
		"all":
			for sub: Array in need[1]:
				if not _holds_dynamic(sub, sources, data):
					return false
			return true
		"any":
			for sub: Array in need[1]:
				if _holds_dynamic(sub, sources, data):
					return true
			return false
		"outcome":
			return encounter.get("completed") == true and str(encounter.get("outcome", "")) in need[1]
		"tag":
			return need[1] in tags
		"tag_none":
			return not need[1] in tags
		"wilson_tag":
			return need[1] in _strings(wilson.get("tags"))
		"wilson_fam":
			var fam: Variant = wilson.get("familiarity")
			return fam is Dictionary and _rank((fam as Dictionary).get("mrs_wilson")) >= _rank(need[1])
		"emma_fam":
			var fe: Variant = emma.get("familiarity")
			return fe is Dictionary and _rank((fe as Dictionary).get("emma")) >= _rank(need[1]) and _rank((fe as Dictionary).get("cooper")) >= _rank(need[1])
		"wilson_met":
			return wilson.get("met") == true
		"home":
			return str(puppy.get("home", "")) == need[1]
		"home_detail":
			var details: Variant = sources.get("home_details")
			var value: String = str((details as Dictionary).get(need[1], "")) if details is Dictionary else ""
			return value != "" if str(need[2]) == "any" else value == str(need[2])
		"delta":
			return _delta_word(str(need[1]), puppy, data) == str(need[2])
		"delta_all_same":
			for stat: String in need[1]:
				if _delta_word(stat, puppy, data) != "same":
					return false
			return true
		"snapshot":
			return puppy.get("has_snapshot") == true
		"discoveries":
			var walk: Dictionary = sources.get("walk", {}) if sources.get("walk") is Dictionary else {}
			var ids: Array[String] = _strings(walk.get("discovered"))
			var total: int = data.get_discoveries().size()
			var kind: String = "none" if ids.is_empty() else ("all" if ids.size() == total else "some")
			return kind in need[1]
		"park":
			var walk2: Dictionary = sources.get("walk", {}) if sources.get("walk") is Dictionary else {}
			return (walk2.get("arrived_park") == true) == need[1]
	return false


static func _delta_word(stat: String, puppy: Dictionary, data: DayData) -> String:
	if puppy.get("has_snapshot") != true or not puppy.get("deltas") is Dictionary:
		return ""
	var deltas: Dictionary = puppy["deltas"]
	if not (deltas.get(stat) is float or deltas.get(stat) is int):
		return ""
	var threshold: float = float(data.get_thresholds().get(stat, DayData.FALLBACK_THRESHOLD))
	var delta: float = float(deltas[stat])
	if delta >= threshold:
		return "up"
	if delta <= -threshold:
		return "down"
	return "same"


# --- Mrs. Wilson's real vocabulary (read from her petting data, so a change there shows up here) -----------


static func _wilson_vocabulary() -> Dictionary:
	var tags: Array[String] = []
	var outcomes: Array[String] = []
	var tones: Array[String] = []
	var json: JSON = JSON.new()
	if json.parse(FileAccess.get_file_as_string(PETTING_PATH)) == OK and json.data is Dictionary:
		for choice: Variant in (json.data.get("choices", {}) as Dictionary).values():
			if not choice is Dictionary:
				continue
			for branch: Variant in (choice as Dictionary).values():
				if branch is Dictionary and (branch as Dictionary).has("outcome"):
					outcomes.append(str(branch["outcome"]))
					tones.append(str(branch.get("tone", "")))
					for tag: Variant in branch.get("tags", []):
						tags.append(str(tag))
	return {"tags": tags, "outcomes": outcomes, "tones": tones}

## Q for the Emma and Cooper encounter: builds the observation lines from what the graybox shows.
## A static, pure RefCounted. It reads only the EncounterDB tables and BehaviorData's emote texts,
## and never calls DogController.describe() (its wording claims ears and a tail that are not
## drawn), never touches GameState, stats, locks or Events, and never changes the dogs.
##
## observe(db, view, data = null) -> Array[String], where view is
##   {"zone": observation | approach | close,
##    "puppy":  {"tier": int 0..2, "emote": String, "move": String},
##    "cooper": {"state": CALM | EXCITED | PULLING | SETTLED | GREETING, "emote": String, "move": String}}
## emote is the text shown above the dog right now ("?", "!", "..." or ""), as
## DogController.get_emote_text() returns it. move is what the dog is doing: none, approach,
## retreat or still. A missing key counts as "" for an emote and "none" for a move.
##
## For each dog it takes the first observation row of that dog's state (puppy: "tier_<n>") whose
## zone is the view's zone or empty (a row that names the zone wins over one that doesn't) and
## whose cue is consistent with what is shown: the cue's emote kind, mapped through behavior.json
## (curious "?", excited "!", uneasy "..."), equals the shown emote text, with "" meaning nothing
## shown, and the cue's move equals the shown move. A dog with no such row adds no line. The result
## is, in order: the puppy line, Cooper's line, then the distance phrase of the zone, in words.
## It is never empty: a view with no match at all gives the distance phrase alone, and an unknown
## zone gives FALLBACK_LINE.
extends RefCounted

const Self := preload("res://scripts/encounter/encounter_observe.gd")
const EncounterDB := preload("res://scripts/encounter/encounter_db.gd")
const BehaviorData := preload("res://scripts/puppy/behavior_data.gd")

## Used only when the distance phrase is unavailable (unknown zone or invalid data). No digits.
const FALLBACK_LINE: String = "The dogs are near each other."


static func observe(db: EncounterDB, view: Dictionary, data: BehaviorData = null) -> Array[String]:
	var lines: Array[String] = []
	var behavior: BehaviorData = data if data != null else BehaviorData.load_default()
	var rows: Array[Dictionary] = db.get_observations()
	var zone: String = str(view.get("zone", ""))
	var puppy: Dictionary = _dict(view.get("puppy"))
	var cooper: Dictionary = _dict(view.get("cooper"))
	var tier: int = clampi(int(puppy.get("tier", 0)), 0, 2)
	var puppy_line: String = _find(rows, "puppy", "tier_%d" % tier, zone, puppy, behavior)
	if not puppy_line.is_empty():
		lines.append(puppy_line)
	var cooper_line: String = _find(rows, "cooper", str(cooper.get("state", "")), zone, cooper, behavior)
	if not cooper_line.is_empty():
		lines.append(cooper_line)
	var phrase: String = str(db.get_distance_phrases().get(zone, ""))
	lines.append(phrase if not phrase.is_empty() else FALLBACK_LINE)
	return lines


## The text a cue's emote kind shows: BehaviorData's text for the kind, "" for "" (nothing shown).
static func cue_emote_text(kind: String, behavior: BehaviorData) -> String:
	if kind.is_empty():
		return ""
	return behavior.get_emote(kind)


## The line of the best row for `who` in `state` that fits `zone` and the shown cue, or "".
static func _find(rows: Array[Dictionary], who: String, state: String, zone: String, shown: Dictionary,
		behavior: BehaviorData) -> String:
	var any_zone: String = ""
	var shown_emote: String = str(shown.get("emote", ""))
	var shown_move: String = str(shown.get("move", "none"))
	for row: Dictionary in rows:
		if row["who"] != who or row["state"] != state:
			continue
		var row_zone: String = str(row.get("zone", ""))
		if not row_zone.is_empty() and row_zone != zone:
			continue
		var cue: Dictionary = row["cue"]
		if cue_emote_text(str(cue["emote"]), behavior) != shown_emote or str(cue["move"]) != shown_move:
			continue
		if not row_zone.is_empty():
			return str(row["line"])
		if any_zone.is_empty():
			any_zone = str(row["line"])
	return any_zone


static func _dict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}

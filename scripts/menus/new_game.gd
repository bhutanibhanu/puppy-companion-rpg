## NewGame (opening-flow T4, D-084): the ONE place that builds the player's profile and the puppy
## for a new game, and the ONLY place a puppy's temperament is assigned (spec 08, mvp-plan §5).
## RefCounted, deterministic (D-014): this file contains no random call. The random source is
## injected as a `picker` Callable(count: int) -> int (an index in 0..count-1). The node layer
## passes a RandomNumberGenerator-backed one (OpeningFlow.default_picker); tests pass a fixed one.
##
## Temperament, spec 08 §2:
##  - drawn once, when the puppy is created at the start of a new game;
##  - independent of breed, fur and name (the picker only ever receives the COUNT of temperaments);
##  - never re-drawn: ensure_temperament() on a puppy that already has a valid temperament returns
##    false without calling the picker, so a reload (GameState.from_dict), a scene change or a
##    second call keeps the first draw. A new game builds a new puppy and so draws again.
##  - starting stats are PuppyState.from_balance(), unchanged (balanced, provisional, spec 08 §4).
##
## Loader rules (D-027): validate before any side effect, never half-build, push_error and keep the
## messages in get_errors(). A bad request returns null (or false) and builds nothing.
## Reference it as `const NewGame := preload("res://scripts/menus/new_game.gd")` (D-017).
extends RefCounted

const Self := preload("res://scripts/menus/new_game.gd")
const ContentDB := preload("res://scripts/core/content_db.gd")
const PlayerProfile := preload("res://scripts/core/player_profile.gd")
const PuppyState := preload("res://scripts/core/puppy_state.gd")

const MAX_NAME_LENGTH: int = 12
const DEFAULT_PLAYER_NAME: String = "Sam"
const DEFAULT_PUPPY_NAME: String = "Biscuit"
## Letters (any script), digits, space, apostrophe, hyphen. No braces, so a name can never
## inject a `{puppy}` / `{player}` token into the dialogue text (A-034).
const NAME_PATTERN: String = "^[\\p{L}\\p{N} '\\-]+$"

var _db: ContentDB = null
var _errors: PackedStringArray = []


func _init(db: ContentDB = null) -> void:
	_db = db if db != null else ContentDB.load_default()


## Every problem reported by a failed request, in order.
func get_errors() -> PackedStringArray:
	return _errors.duplicate()


## Checks a typed name. Returns {"ok": bool, "name": String, "reason": String}.
## The name is trimmed. An empty name is accepted as `default_name` (the placeholder the screen
## shows). Over MAX_NAME_LENGTH characters, or a character outside NAME_PATTERN, is refused with a
## short player-facing reason.
static func check_name(raw: String, default_name: String = "") -> Dictionary:
	var name: String = raw.strip_edges()
	if name.is_empty():
		if default_name.is_empty():
			return {"ok": false, "name": "", "reason": "Please enter a name."}
		return {"ok": true, "name": default_name, "reason": ""}
	if name.length() > MAX_NAME_LENGTH:
		return {"ok": false, "name": name, "reason": "At most %d characters." % MAX_NAME_LENGTH}
	var pattern: RegEx = RegEx.create_from_string(NAME_PATTERN)
	if pattern.search(name) == null:
		return {"ok": false, "name": name, "reason": "Letters, numbers, spaces, ' and - only."}
	if RegEx.create_from_string("[\\p{L}\\p{N}]").search(name) == null:
		return {"ok": false, "name": name, "reason": "Use at least one letter or number."}
	return {"ok": true, "name": name, "reason": ""}


## The player's profile, or null (reported) for an unknown preset, a bad name, or a color that is
## not in the clothing palette.
func create_profile(preset_id: String, top_color: String, bottom_color: String, raw_name: String) -> PlayerProfile:
	var checked: Dictionary = check_name(raw_name, DEFAULT_PLAYER_NAME)
	if not checked["ok"]:
		return _fail("player name \"%s\": %s" % [raw_name, checked["reason"]])
	var preset: Dictionary = _db.get_preset(preset_id)
	if preset.is_empty():
		return _fail("unknown preset \"%s\"" % preset_id)
	var palette: Array[String] = []
	for entry: Dictionary in _db.get_clothing_palette():
		palette.append(String(entry["color"]).to_lower())
	for color: String in [top_color, bottom_color]:
		if not color.to_lower() in palette:
			return _fail("clothing color \"%s\" is not in the clothing palette" % color)
	var profile: PlayerProfile = PlayerProfile.new()
	profile.name = checked["name"]
	profile.preset_id = preset_id
	profile.top_color = top_color
	profile.bottom_color = bottom_color
	return profile


## The puppy, or null (reported) for an unknown breed or fur, a fur of another breed, or a bad
## name. It starts from the balance file's stats and gets its temperament from ensure_temperament().
func create_puppy(breed_id: String, fur_id: String, raw_name: String, picker: Callable) -> PuppyState:
	var checked: Dictionary = check_name(raw_name, DEFAULT_PUPPY_NAME)
	if not checked["ok"]:
		return _fail("puppy name \"%s\": %s" % [raw_name, checked["reason"]])
	if _db.get_breed(breed_id).is_empty():
		return _fail("unknown breed \"%s\"" % breed_id)
	if _db.get_fur(breed_id, fur_id).is_empty():
		return _fail("fur \"%s\" does not belong to breed \"%s\"" % [fur_id, breed_id])
	var puppy: PuppyState = PuppyState.from_balance()
	puppy.name = checked["name"]
	puppy.breed_id = breed_id
	puppy.fur_id = fur_id
	ensure_temperament(puppy, picker)
	return puppy


## Gives `puppy` a temperament if it has none (or an unknown one). Returns true only when it drew.
## A puppy that already has a valid temperament is left alone and the picker is NOT called.
func ensure_temperament(puppy: PuppyState, picker: Callable) -> bool:
	var temperaments: Array[Dictionary] = _db.list_temperaments()
	for entry: Dictionary in temperaments:
		if entry["id"] == puppy.temperament_id:
			return false
	if temperaments.is_empty():
		_fail("no temperaments in the content, the puppy keeps none")
		return false
	var index: int = 0
	if not picker.is_valid():
		_fail("no valid picker for the temperament draw, using index 0")
	else:
		var picked: Variant = picker.call(temperaments.size())
		if typeof(picked) == TYPE_INT and picked >= 0 and picked < temperaments.size():
			index = picked
		else:
			_fail("the picker returned %s for %d temperaments, using index 0" % [var_to_str(picked), temperaments.size()])
	puppy.temperament_id = temperaments[index]["id"]
	return true


func _fail(message: String) -> Variant:
	var full: String = "NewGame: " + message
	_errors.append(full)
	push_error(full)
	return null

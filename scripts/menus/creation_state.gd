## CreationState (opening-flow T7): the character and puppy choices as plain data, so the screens
## are thin and the rules are tested without a scene. RefCounted, deterministic, no RNG.
##
## Character: a preset (4), a top and a bottom clothing color from the palette (8), a name.
## Puppy: a breed (3), a fur of that breed (2), a name.
##  - Changing the preset resets the clothing to that preset's default colors.
##  - Changing the breed resets the fur to that breed's first fur, and the fur list is that breed's.
##  - Cycling wraps in both directions.
##  - It exposes NO temperament and NO stat (spec 08): the puppy is built through NewGame, which is
##    the only place a temperament is drawn, from the picker the caller injects.
## Reference it as `const CreationState := preload("res://scripts/menus/creation_state.gd")` (D-017).
extends RefCounted

const Self := preload("res://scripts/menus/creation_state.gd")
const ContentDB := preload("res://scripts/core/content_db.gd")
const NewGame := preload("res://scripts/menus/new_game.gd")
const PlayerProfile := preload("res://scripts/core/player_profile.gd")
const PuppyState := preload("res://scripts/core/puppy_state.gd")

## What the player typed (raw). NewGame trims and checks them when the profile and puppy are built.
var player_name: String = ""
var puppy_name: String = ""

var _db: ContentDB = null
var _new_game: NewGame = null
var _presets: Array[Dictionary] = []
var _palette: Array[Dictionary] = []
var _breeds: Array[Dictionary] = []
var _preset_at: int = 0
var _top_at: int = 0
var _bottom_at: int = 0
var _breed_at: int = 0
var _fur_at: int = 0


func _init(db: ContentDB = null) -> void:
	_db = db if db != null else ContentDB.load_default()
	_new_game = NewGame.new(_db)
	_presets = _db.list_presets()
	_palette = _db.get_clothing_palette()
	_breeds = _db.list_breeds()
	_reset_clothing()


# --- Character -----------------------------------------------------------------------------------

func get_preset_count() -> int:
	return _presets.size()


## The current preset {id, label, body_type, skin_color, top_color, bottom_color}, or {} if none.
func get_preset() -> Dictionary:
	return _presets[_preset_at].duplicate(true) if not _presets.is_empty() else {}


func get_palette_size() -> int:
	return _palette.size()


## The current clothing color as "#rrggbb" (falls back to the preset's default when there is no palette).
func get_top_color() -> String:
	return _color_at(_top_at, "top_color")


func get_bottom_color() -> String:
	return _color_at(_bottom_at, "bottom_color")


func get_top_label() -> String:
	return _label_at(_top_at)


func get_bottom_label() -> String:
	return _label_at(_bottom_at)


## Moves to the next (1) or previous (-1) preset, wrapping, and resets the clothing to its defaults.
func cycle_preset(dir: int) -> void:
	if _presets.is_empty():
		return
	_preset_at = posmod(_preset_at + dir, _presets.size())
	_reset_clothing()


func cycle_top(dir: int) -> void:
	if not _palette.is_empty():
		_top_at = posmod(_top_at + dir, _palette.size())


func cycle_bottom(dir: int) -> void:
	if not _palette.is_empty():
		_bottom_at = posmod(_bottom_at + dir, _palette.size())


## The player's profile, or null (reported by NewGame) for a bad name or choice.
func build_profile() -> PlayerProfile:
	return _new_game.create_profile(String(get_preset().get("id", "")), get_top_color(), get_bottom_color(), player_name)


# --- Puppy ----------------------------------------------------------------------------------------

func get_breed_count() -> int:
	return _breeds.size()


## The current breed {id, label, furs}, or {} if none.
func get_breed() -> Dictionary:
	return _breeds[_breed_at].duplicate(true) if not _breeds.is_empty() else {}


## The current breed's furs [{id, label, color}].
func get_furs() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for fur: Dictionary in get_breed().get("furs", []):
		out.append(fur)
	return out


## The current fur {id, label, color}, or {} if none.
func get_fur() -> Dictionary:
	var furs: Array[Dictionary] = get_furs()
	return furs[_fur_at].duplicate(true) if _fur_at < furs.size() else {}


func cycle_breed(dir: int) -> void:
	if _breeds.is_empty():
		return
	_breed_at = posmod(_breed_at + dir, _breeds.size())
	_fur_at = 0


func cycle_fur(dir: int) -> void:
	var furs: Array[Dictionary] = get_furs()
	if not furs.is_empty():
		_fur_at = posmod(_fur_at + dir, furs.size())


## The puppy, or null (reported) for a bad name or choice. `picker` is the temperament random source
## (see NewGame). It is called exactly once per successful build and never for a failed one.
func build_puppy(picker: Callable) -> PuppyState:
	return _new_game.create_puppy(String(get_breed().get("id", "")), String(get_fur().get("id", "")), puppy_name, picker)


## Problems reported while building (names, unknown ids).
func get_errors() -> PackedStringArray:
	return _new_game.get_errors()


# --- Internals ------------------------------------------------------------------------------------

func _reset_clothing() -> void:
	var preset: Dictionary = get_preset()
	_top_at = _palette_index(String(preset.get("top_color", "")))
	_bottom_at = _palette_index(String(preset.get("bottom_color", "")))


func _palette_index(color: String) -> int:
	for i: int in _palette.size():
		if String(_palette[i]["color"]).to_lower() == color.to_lower():
			return i
	return 0


func _color_at(index: int, preset_key: String) -> String:
	if _palette.is_empty():
		return String(get_preset().get(preset_key, PlayerProfile.DEFAULT_COLOR))
	return String(_palette[index]["color"])


func _label_at(index: int) -> String:
	return String(_palette[index]["label"]) if not _palette.is_empty() else ""

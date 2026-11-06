## Task E content (spec 01 §6): puppy breeds + fur colors, temperaments, player presets and the
## clothing palette, loaded from JSON in data/ (DECISIONS D-003, D-019). Adding a breed, fur,
## temperament or preset is a data change only.
## A RefCounted, not an autoload (D-004): callers (main boot, the opening lane) create one with
## load_default() and hold it. Reference it as
## `const ContentDB := preload("res://scripts/core/content_db.gd")` (D-017).
## Loading validates required fields, field types, `#rrggbb` colors, unique ids per file and
## fur ids unique across all breeds. Each violation is push_error'ed and recorded in
## get_errors(), naming the file and the offending id (or list index when the id is missing).
## Invalid records are skipped and the rest still load. Breeds are cosmetic only (spec 01 §2B):
## keys outside BREED_KEYS / FUR_KEYS only warn here, and the tests forbid them in the shipped data.
## Getters return deep copies, so callers can't change the loaded data. Deterministic: no RNG.
extends RefCounted

const Self := preload("res://scripts/core/content_db.gd")

const BREEDS_PATH: String = "res://data/puppy/breeds.json"
const TEMPERAMENTS_PATH: String = "res://data/puppy/temperaments.json"
const PRESETS_PATH: String = "res://data/player/presets.json"

## Required fields and their JSON types, per record kind. String fields must also be non-empty.
const BREED_FIELDS: Dictionary = {"id": TYPE_STRING, "label": TYPE_STRING, "furs": TYPE_ARRAY}
const FUR_FIELDS: Dictionary = {"id": TYPE_STRING, "label": TYPE_STRING, "color": TYPE_STRING}
const TEMPERAMENT_FIELDS: Dictionary = {
	"id": TYPE_STRING, "label": TYPE_STRING, "description": TYPE_STRING, "flavor": TYPE_DICTIONARY,
}
const PRESET_FIELDS: Dictionary = {
	"id": TYPE_STRING, "label": TYPE_STRING, "body_type": TYPE_STRING,
	"skin_color": TYPE_STRING, "top_color": TYPE_STRING, "bottom_color": TYPE_STRING,
}
const PALETTE_FIELDS: Dictionary = {"id": TYPE_STRING, "label": TYPE_STRING, "color": TYPE_STRING}
## Fields that must hold a "#rrggbb" color, per record kind.
const FUR_COLORS: Array[String] = ["color"]
const PRESET_COLORS: Array[String] = ["skin_color", "top_color", "bottom_color"]
const PALETTE_COLORS: Array[String] = ["color"]
## The only keys a breed or fur may have (cosmetic only, spec 01 §2B). Keys starting with "_"
## are comments and always allowed.
const BREED_KEYS: Array[String] = ["id", "label", "furs"]
const FUR_KEYS: Array[String] = ["id", "label", "color"]

var _breeds: Array[Dictionary] = []
var _breeds_by_id: Dictionary = {}
var _furs_by_id: Dictionary = {}  # fur id -> {"breed_id": String, "fur": Dictionary}
var _temperaments: Array[Dictionary] = []
var _temperaments_by_id: Dictionary = {}
var _presets: Array[Dictionary] = []
var _presets_by_id: Dictionary = {}
var _palette: Array[Dictionary] = []
var _errors: PackedStringArray = []
var _color_regex: RegEx = RegEx.create_from_string("^#[0-9a-fA-F]{6}$")


## Loads the shipped content from the three res://data paths.
static func load_default() -> Self:
	return load_files(BREEDS_PATH, TEMPERAMENTS_PATH, PRESETS_PATH)


## Loads content from the given files (tests point these at fixtures). Never fails: problems
## are reported through push_error and get_errors(), and the affected records are left out.
static func load_files(breeds_path: String, temperaments_path: String, presets_path: String) -> Self:
	var db: Self = new()
	db._breeds = db._load_list(breeds_path, "breeds", BREED_FIELDS, [], db._check_breed)
	db._temperaments = db._load_list(temperaments_path, "temperaments", TEMPERAMENT_FIELDS, [])
	db._presets = db._load_list(presets_path, "presets", PRESET_FIELDS, PRESET_COLORS)
	db._palette = db._load_list(presets_path, "clothing_palette", PALETTE_FIELDS, PALETTE_COLORS)
	db._breeds_by_id = _index(db._breeds)
	db._temperaments_by_id = _index(db._temperaments)
	db._presets_by_id = _index(db._presets)
	return db


## Every validation message from loading, in order. Empty when all content is valid.
func get_errors() -> PackedStringArray:
	return _errors.duplicate()


## Breeds in file order: {id, label, furs: [{id, label, color}, ...]}.
func list_breeds() -> Array[Dictionary]:
	return _breeds.duplicate(true)


## The breed with `id`, or {} (with a warning) if there is none.
func get_breed(id: String) -> Dictionary:
	return _lookup(_breeds_by_id, id, "breed")


## The fur {id, label, color} with `fur_id` belonging to `breed_id`, or {} (with a warning) if
## that breed has no such fur. Fur ids are unique across breeds (D-019).
func get_fur(breed_id: String, fur_id: String) -> Dictionary:
	var entry: Dictionary = _furs_by_id.get(fur_id, {})
	if entry.is_empty() or entry["breed_id"] != breed_id:
		push_warning("ContentDB: unknown fur \"%s\" for breed \"%s\"" % [fur_id, breed_id])
		return {}
	return entry["fur"].duplicate(true)


## Temperaments in file order: {id, label, description, flavor}.
func list_temperaments() -> Array[Dictionary]:
	return _temperaments.duplicate(true)


## The temperament with `id`, or {} (with a warning) if there is none.
func get_temperament(id: String) -> Dictionary:
	return _lookup(_temperaments_by_id, id, "temperament")


## Player presets in file order: {id, label, body_type, skin_color, top_color, bottom_color}.
func list_presets() -> Array[Dictionary]:
	return _presets.duplicate(true)


## The preset with `id`, or {} (with a warning) if there is none.
func get_preset(id: String) -> Dictionary:
	return _lookup(_presets_by_id, id, "preset")


## Clothing colors in file order: {id, label, color}.
func get_clothing_palette() -> Array[Dictionary]:
	return _palette.duplicate(true)


func _lookup(by_id: Dictionary, id: String, kind: String) -> Dictionary:
	if not by_id.has(id):
		push_warning("ContentDB: unknown %s \"%s\"" % [kind, id])
		return {}
	return by_id[id].duplicate(true)


## Reads the array under `key` in the JSON object at `path` and returns its valid records.
## `extra`, if given, runs last on a record that passed the common checks and returns whether
## to keep it.
func _load_list(path: String, key: String, fields: Dictionary, colors: Array[String],
		extra: Callable = Callable()) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var records: Array = _read_array(path, key)
	var seen: Dictionary = {}
	for i in records.size():
		var record: Variant = records[i]
		var where: String = _where(key, i, record)
		if not record is Dictionary:
			_error(path, where, "is not an object")
			continue
		if not _check_fields(record, fields, colors, path, where):
			continue
		if seen.has(record["id"]):
			_error(path, where, "duplicate id")
			continue
		if extra.is_valid() and not extra.call(record, path, where):
			continue
		seen[record["id"]] = true
		out.append(record)
	return out


func _read_array(path: String, key: String) -> Array:
	if not FileAccess.file_exists(path):
		_error(path, key, "file not found")
		return []
	var json: JSON = JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		_error(path, key, "invalid JSON at line %d: %s" % [json.get_error_line(), json.get_error_message()])
		return []
	var root: Variant = json.data
	var list: Variant = root.get(key) if root is Dictionary else null
	if not list is Array:
		_error(path, key, "missing \"%s\" array" % key)
		return []
	return list


## Checks presence and type of each required field, and the color format of `colors` fields.
## Reports every problem with the record, then returns whether it is valid.
func _check_fields(record: Dictionary, fields: Dictionary, colors: Array[String], path: String,
		where: String) -> bool:
	var ok: bool = true
	for field: String in fields:
		var value: Variant = record.get(field)
		if value == null:
			_error(path, where, "missing required field \"%s\"" % field)
			ok = false
		elif typeof(value) != fields[field] or (value is String and value.is_empty()):
			_error(path, where, "field \"%s\" has the wrong type or is empty" % field)
			ok = false
		elif field in colors and _color_regex.search(value) == null:
			_error(path, where, "field \"%s\" = \"%s\" is not a #rrggbb color" % [field, value])
			ok = false
	return ok


## Breed-specific checks: at least one fur, each fur valid, fur ids unique across all breeds.
## "Exactly two furs per breed" is the current spec's content, asserted by the tests, not a
## loader limit (D-019). On success, registers the breed's furs for get_fur().
func _check_breed(breed: Dictionary, path: String, where: String) -> bool:
	_warn_unknown_keys(breed, BREED_KEYS, path, where)
	var furs: Array = breed["furs"]
	if furs.is_empty():
		_error(path, where, "has no furs")
		return false
	var ok: bool = true
	var ids: Dictionary = {}
	for i in furs.size():
		var fur: Variant = furs[i]
		var fur_where: String = "%s %s" % [where, _where("furs", i, fur)]
		if not fur is Dictionary:
			_error(path, fur_where, "is not an object")
			ok = false
			continue
		if not _check_fields(fur, FUR_FIELDS, FUR_COLORS, path, fur_where):
			ok = false
			continue
		_warn_unknown_keys(fur, FUR_KEYS, path, fur_where)
		if ids.has(fur["id"]) or _furs_by_id.has(fur["id"]):
			_error(path, fur_where, "duplicate fur id (fur ids are unique across breeds)")
			ok = false
			continue
		ids[fur["id"]] = true
	if not ok:
		return false
	for fur: Dictionary in furs:
		_furs_by_id[fur["id"]] = {"breed_id": breed["id"], "fur": fur}
	return true


func _warn_unknown_keys(record: Dictionary, allowed: Array[String], path: String, where: String) -> void:
	for key: Variant in record:
		if not (str(key) in allowed or str(key).begins_with("_")):
			push_warning("ContentDB: %s: %s: unexpected key \"%s\" (breeds are cosmetic only)" % [path, where, key])


func _error(path: String, where: String, problem: String) -> void:
	var message: String = "ContentDB: %s: %s: %s" % [path, where, problem]
	_errors.append(message)
	push_error(message)


## "key[i] (id "x")" when the record has a string id, "key[i]" otherwise.
static func _where(key: String, index: int, record: Variant) -> String:
	var id: Variant = record.get("id") if record is Dictionary else null
	if id is String and not id.is_empty():
		return "%s[%d] (id \"%s\")" % [key, index, id]
	return "%s[%d]" % [key, index]


static func _index(records: Array[Dictionary]) -> Dictionary:
	var by_id: Dictionary = {}
	for record in records:
		by_id[record["id"]] = record
	return by_id

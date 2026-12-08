## NPC data loader and route resolution (npc-m1 T2; design §1; DECISIONS D-027, A-015..A-018).
## Reads one JSON file per NPC from data/npcs/, keeps only the NPCs that validate whole, and
## resolves an NPC's route against a world. A RefCounted, not an autoload (D-004). Reference it
## as `const NpcDB := preload("res://scripts/npc/npc_db.gd")` (D-017).
##
## Constructors (all static, all return an NpcDB, none ever fails):
##   load_default()              every *.json in DEFAULT_DIR (res://data/npcs/)
##   load_dir(path)              every *.json in `path`, in sorted filename order. Other names
##                               (.gitkeep, ...) are ignored. A missing directory is an error
##                               naming the path; an empty one loads nothing, with no error.
##   load_files(paths)           the given files, in the given order
##   from_data(data, source = "<data>")  one file's parsed body. When `source` ends in ".json"
##                               the id must match its base name, as for a real file.
##
## File format: one NPC object per file, its `id` equal to the file's base name (emma.json ->
## "emma"). Keys starting with "_" are comments at every level and are ignored.
##   id            String, required, non-empty
##   name          String, required, non-empty
##   scene         String, required, non-empty (a SceneRouter scene id)
##   route         Array of >= 2 waypoints, required
##   color         "#rrggbb" (default DEFAULT_COLOR)
##   dialogue_id   String (default "", reserved for the dialogue lane)
##   lines         Array of non-empty Strings (default [], placeholder lines)
##   notice_bubble String (default "")
##   repeat_notice_bubble String (default ""; npc-m3): the short bubble the NPC shows a player she has already
##                 met, applied by NpcMemoryWiring once her encounter is completed ("" = none, she stays silent)
##   companion     Object {name, temperament, color} (optional; npc-m3, S6): the NPC's dog. `name` a non-empty
##                 String, `temperament` a snake_case String (a content test cross-checks it against
##                 data/puppy/temperaments.json), `color` "#rrggbb" (lower-cased). NpcDirector spawns him beside
##                 the NPC as her bound follower (scripts/npc/npc_companion.gd). A def without it has no key.
##   step_time_s   Number > 0 and <= MAX_STEP_TIME_S (a bool is not a number), seconds per tile
##                 (default DEFAULT_STEP_TIME_S, GridMover's own step time; npc-m2 T8)
##   routine       Object of ROUTINE_DEFAULTS keys, each optional (default filled in)
## A waypoint is {marker?: non-empty String, cell?: [int x, int y], wait_s?: number >= 0,
## activity?: one of ACTIVITIES, face?: one of FACINGS}. It needs a marker, a cell, or both.
## Routine values: notice_radius, blocked_retries and blocked_replans are ints >= 1 (an integral
## float such as 2.0 counts), the *_s timings are numbers > 0.
##
## Normalized def (what get_def / list_for_scene return, deep copies, no comment keys):
##   {id, name, scene, color, dialogue_id, lines: Array[String], notice_bubble,
##    repeat_notice_bubble, companion (only when the file has one: {name, temperament, color}),
##    step_time_s: float (always present, DEFAULT_STEP_TIME_S when the file has none),
##    route: [{marker: String ("" if absent), cell: Vector2i (WorldGrid.NO_CELL if absent),
##             wait_s: float, activity: String ("idle" if absent), face: String ("" if absent)}],
##    routine: {notice_radius: int, notice_max_s: float, cooldown_s: float,
##              resume_delay_s: float, blocked_retry_s: float, blocked_retries: int,
##              blocked_replans: int}}
##
## Validation (D-027): every problem is push_error'ed and recorded in get_errors() as
##   "<file>: npc '<id>': <problem>" (or "npc <file>" when the id is missing or not a string).
## An NPC with any error is skipped whole (never half-loaded); other files still load. A missing
## file, invalid JSON or a root that isn't an object is an error naming the file. A duplicate id
## keeps the first one loaded and names both files.
##
## Queries: has(id), get_def(id) ({} if absent), list_ids() (sorted), list_for_scene(scene_id)
## (sorted by id), get_source(id) ("" if absent), get_errors().
##
## Route resolution: static resolve_route(def, world) -> {waypoints, errors, ok}. `world` is a
## world scene root (world_map.gd: get_markers(), get_grid()). Rules (owner clarification 2,
## 2026-11-10; A-015):
##  - A world whose map has ANY "waypoint:*" marker is a marker-contract map. There a waypoint's
##    `marker` must exist on the map with exactly one cell, which is used (source "marker"); a
##    missing marker or a wrong cell count is an error and the waypoint is dropped, with no
##    fallback to `cell` (a `cell` next to a marker is ignored). A waypoint with no marker is an
##    error and is dropped too: explicit cells are not accepted on a marker-contract map.
##  - A map with no "waypoint:*" marker (today's graybox) uses `cell` (source "fallback"). A
##    waypoint with only a marker is an error and is dropped.
##  - Every resolved cell must be in bounds, not solid, and not on any cell of a "door:*" or
##    "spawn:*" marker, or the waypoint is dropped with an error.
##  - ok is true when at least 2 waypoints remain; otherwise an error is added too.
## Each returned waypoint is a copy of the def's with "cell" set to the resolved cell and a
## "source" key added. Errors name the NPC id, the waypoint index and the marker (or, for a
## marker-less waypoint on a marker-contract map, its cell), are push_error'ed, and are returned
## in `errors`. The def is never changed. Occupancy is not checked (the spawner picks a free
## cell).
## Deterministic: no RNG, no autoload or UI access.
extends RefCounted

const Self := preload("res://scripts/npc/npc_db.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

const DEFAULT_DIR: String = "res://data/npcs/"
const DEFAULT_COLOR: String = "#a0a0a0"
const DEFAULT_ACTIVITY: String = "idle"
## Seconds per tile: the default is GridMover.step_time's (a def without the key walks as before),
## the maximum is a sanity cap.
const DEFAULT_STEP_TIME_S: float = 0.15
const MAX_STEP_TIME_S: float = 2.0
const ACTIVITIES: Array[String] = ["idle", "stand", "sit", "look_around"]
const FACINGS: Array[String] = ["up", "down", "left", "right"]
## Provisional tuning numbers (A-016, blocked_* tuned after the T9 visual check). Ints stay ints,
## seconds are floats. blocked_retries: failed step attempts in a row before a re-plan (2 = the
## first attempt plus one retry); blocked_replans: the most re-plans per leg (NpcRoutine header).
## cooldown_s: the greeting cooldown starts at the greeting bubble; a closed conversation starts a
## fresh one (NpcRoutine header).
const ROUTINE_DEFAULTS: Dictionary = {
	"notice_radius": 2,
	"notice_max_s": 6.0,
	"cooldown_s": 8.0,
	"resume_delay_s": 0.5,
	"blocked_retry_s": 0.5,
	"blocked_retries": 2,
	"blocked_replans": 2,
}
const REQUIRED_KEYS: Array[String] = ["id", "name", "scene", "route"]
const NPC_KEYS: Array[String] = ["id", "name", "scene", "color", "dialogue_id", "lines",
		"notice_bubble", "repeat_notice_bubble", "companion", "step_time_s", "route", "routine"]
const COMPANION_KEYS: Array[String] = ["name", "temperament", "color"]
const WAYPOINT_KEYS: Array[String] = ["marker", "cell", "wait_s", "activity", "face"]
const MIN_WAYPOINTS: int = 2
const WAYPOINT_PREFIX: String = "waypoint:"
## Markers whose cells no waypoint may use.
const RESERVED_PREFIXES: Array[String] = ["door:", "spawn:"]
const SOURCE_MARKER: String = "marker"
const SOURCE_FALLBACK: String = "fallback"

var _defs: Dictionary = {}  # id -> normalized def
var _sources: Dictionary = {}  # id -> file (or source label)
var _errors: PackedStringArray = []


# --- Constructors ---

## Loads every NPC file in res://data/npcs/.
static func load_default() -> Self:
	return load_dir(DEFAULT_DIR)


## Loads every `*.json` file in `path`, in sorted filename order.
static func load_dir(path: String) -> Self:
	var db: Self = new()
	if not DirAccess.dir_exists_absolute(path):
		db._error("%s: npc directory not found" % path)
		return db
	var names: Array[String] = []
	for file_name: String in DirAccess.get_files_at(path):
		if file_name.ends_with(".json"):
			names.append(file_name)
	names.sort()
	for file_name: String in names:
		db._load_file(path.path_join(file_name))
	return db


## Loads the given files in the given order.
static func load_files(paths: PackedStringArray) -> Self:
	var db: Self = new()
	for path: String in paths:
		db._load_file(path)
	return db


## Loads one already parsed NPC object. `source` stands in for the file name in messages.
static func from_data(data: Variant, source: String = "<data>") -> Self:
	var db: Self = new()
	db._load_npc(data, source)
	return db


# --- Queries ---

func has(id: String) -> bool:
	return _defs.has(id)


## A deep copy of the normalized def, or {} if there is none.
func get_def(id: String) -> Dictionary:
	if not _defs.has(id):
		return {}
	return _defs[id].duplicate(true)


func list_ids() -> PackedStringArray:
	var ids := PackedStringArray(_defs.keys())
	ids.sort()
	return ids


## Deep copies of every def whose `scene` is `scene_id`, sorted by id.
func list_for_scene(scene_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: String in list_ids():
		if _defs[id]["scene"] == scene_id:
			out.append(_defs[id].duplicate(true))
	return out


## The file (or from_data source) the NPC came from, or "".
func get_source(id: String) -> String:
	return _sources.get(id, "")


## Every validation message from loading, in order. Empty when everything is valid.
func get_errors() -> PackedStringArray:
	return _errors.duplicate()


# --- Route resolution ---

## Resolves `def`'s route against `world` (see the header for the rules). Never changes `def`.
static func resolve_route(def: Dictionary, world: Node) -> Dictionary:
	var npc_id: String = str(def.get("id", "?"))
	var errors := PackedStringArray()
	var waypoints: Array[Dictionary] = []
	if world == null or not world.has_method("get_markers") or not world.has_method("get_grid"):
		_route_error(errors, "npc '%s': world has no get_markers() / get_grid(), route not resolved" % npc_id)
		return {"waypoints": waypoints, "errors": errors, "ok": false}
	var markers: Dictionary = world.get_markers()
	var grid: WorldGrid = world.get_grid()
	var contract: bool = false
	var reserved: Dictionary = {}  # cell -> reserved marker name (first in sorted name order)
	var names: Array = markers.keys()
	names.sort()
	for name: Variant in names:
		var marker_name: String = str(name)
		if marker_name.begins_with(WAYPOINT_PREFIX):
			contract = true
		for prefix: String in RESERVED_PREFIXES:
			if marker_name.begins_with(prefix):
				for cell: Vector2i in markers[name]:
					if not reserved.has(cell):
						reserved[cell] = marker_name
	var route: Variant = def.get("route")
	if not route is Array:
		route = []
	for i in route.size():
		var wp: Variant = route[i]
		if not wp is Dictionary:
			_route_error(errors, "npc '%s' waypoint %d: is not an object" % [npc_id, i])
			continue
		var marker: String = str(wp.get("marker", ""))
		var fallback: Variant = wp.get("cell", WorldGrid.NO_CELL)
		var has_cell: bool = fallback is Vector2i and fallback != WorldGrid.NO_CELL
		var where: String = "npc '%s' waypoint %d%s" % [npc_id, i,
				"" if marker.is_empty() else " (marker \"%s\")" % marker]
		var cell: Vector2i = WorldGrid.NO_CELL
		var source: String = ""
		if contract:
			if marker.is_empty():
				if has_cell:
					_route_error(errors, "%s: cell %s has no marker, and this map uses the waypoint marker contract (it has waypoint:* markers), so explicit cells are not accepted; waypoint dropped" % [where, _cell_str(fallback)])
				else:
					_route_error(errors, "%s: has neither a marker nor a cell; waypoint dropped" % where)
				continue
			if not markers.has(marker):
				_route_error(errors, "%s: marker is not on this map (a map with waypoint:* markers has no cell fallback); waypoint dropped" % where)
				continue
			var cells: Array = markers[marker]
			if cells.size() != 1:
				_route_error(errors, "%s: marker has %d cells, expected exactly 1; waypoint dropped" % [where, cells.size()])
				continue
			cell = cells[0]
			source = SOURCE_MARKER
		elif has_cell:
			cell = fallback
			source = SOURCE_FALLBACK
		elif not marker.is_empty():
			_route_error(errors, "%s: this map has no waypoint:* markers and the waypoint has no cell fallback; waypoint dropped" % where)
			continue
		else:
			_route_error(errors, "%s: has neither a marker nor a cell; waypoint dropped" % where)
			continue
		var at: String = "%s cell %s" % [source, _cell_str(cell)]
		if not grid.in_bounds(cell):
			_route_error(errors, "%s: %s is out of bounds; waypoint dropped" % [where, at])
			continue
		if grid.is_solid(cell):
			_route_error(errors, "%s: %s is solid; waypoint dropped" % [where, at])
			continue
		if reserved.has(cell):
			_route_error(errors, "%s: %s is on %s; waypoint dropped" % [where, at, reserved[cell]])
			continue
		var out: Dictionary = wp.duplicate(true)
		out["cell"] = cell
		out["source"] = source
		waypoints.append(out)
	var ok: bool = waypoints.size() >= MIN_WAYPOINTS
	if not ok:
		_route_error(errors, "npc '%s': only %d valid waypoint(s), need at least %d; route not usable" % [
				npc_id, waypoints.size(), MIN_WAYPOINTS])
	return {"waypoints": waypoints, "errors": errors, "ok": ok}


static func _route_error(errors: PackedStringArray, message: String) -> void:
	errors.append(message)
	push_error("NpcDB: " + message)


# --- Loading ---

func _load_file(path: String) -> void:
	if not FileAccess.file_exists(path):
		_error("%s: file not found" % path)
		return
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		_error("%s: invalid JSON at line %d: %s" % [path, json.get_error_line(), json.get_error_message()])
		return
	_load_npc(json.data, path)


func _load_npc(data: Variant, source: String) -> void:
	if not data is Dictionary:
		_error("%s: the file is not a JSON object (one NPC per file), got %s" % [source, _fmt(data)])
		return
	var d: Dictionary = data
	var id: Variant = d.get("id")
	var named: bool = id is String and not id.strip_edges().is_empty()
	var loc: String = "npc '%s'" % id if named else "npc %s" % source.get_file()
	var errs := PackedStringArray()
	var def: Dictionary = _normalize(d, errs)
	if named and source.ends_with(".json") and id != source.get_file().get_basename():
		errs.append("id \"%s\" must match the file name \"%s\"" % [id, source.get_file().get_basename()])
	if named and _defs.has(id):
		errs.append("duplicate id, already loaded from %s; this one is skipped" % _sources[id])
	for message: String in errs:
		_error("%s: %s: %s" % [source, loc, message])
	if not errs.is_empty():
		return
	_defs[id] = def
	_sources[id] = source


func _error(message: String) -> void:
	_errors.append(message)
	push_error("NpcDB: " + message)


# --- Validation + normalization (each appends "<problem>" messages to errs) ---

## Validates `d` and returns the normalized def (only meaningful when errs stays empty).
func _normalize(d: Dictionary, errs: PackedStringArray) -> Dictionary:
	_check_keys(d, NPC_KEYS, "", errs)
	for key: String in REQUIRED_KEYS:
		if not d.has(key):
			errs.append("missing \"%s\"" % key)
	var def: Dictionary = {
		"id": _req_string(d, "id", errs),
		"name": _req_string(d, "name", errs),
		"scene": _req_string(d, "scene", errs),
		"color": DEFAULT_COLOR,
		"dialogue_id": _opt_string(d, "dialogue_id", errs),
		"lines": [] as Array[String],
		"notice_bubble": _opt_string(d, "notice_bubble", errs),
		"repeat_notice_bubble": _opt_string(d, "repeat_notice_bubble", errs),
		"step_time_s": DEFAULT_STEP_TIME_S,
		"route": [] as Array[Dictionary],
		"routine": ROUTINE_DEFAULTS.duplicate(true),
	}
	if d.has("color"):
		var color: Variant = d["color"]
		if color is String and _is_hex_color(color):
			def["color"] = color.to_lower()
		else:
			errs.append("color must be \"#rrggbb\", got %s" % _fmt(color))
	if d.has("companion"):
		var companion: Dictionary = _normalize_companion(d["companion"], errs)
		if not companion.is_empty():
			def["companion"] = companion
	if d.has("step_time_s"):
		var step: Variant = d["step_time_s"]
		if _is_number(step) and float(step) > 0.0 and float(step) <= MAX_STEP_TIME_S:
			def["step_time_s"] = float(step)
		else:
			errs.append("step_time_s must be a number > 0 and <= %s, got %s" % [
					MAX_STEP_TIME_S, _fmt(step)])
	if d.has("lines"):
		var lines: Variant = d["lines"]
		if not lines is Array:
			errs.append("lines must be a list of strings, got %s" % _fmt(lines))
		else:
			for i in lines.size():
				if lines[i] is String and not lines[i].strip_edges().is_empty():
					def["lines"].append(lines[i])
				else:
					errs.append("lines[%d] must be a non-empty string, got %s" % [i, _fmt(lines[i])])
	if d.has("route"):
		var route: Variant = d["route"]
		if not route is Array:
			errs.append("route must be a list of waypoints, got %s" % _fmt(route))
		else:
			if route.size() < MIN_WAYPOINTS:
				errs.append("route has %d waypoint(s), needs at least %d" % [route.size(), MIN_WAYPOINTS])
			for i in route.size():
				def["route"].append(_normalize_waypoint(route[i], "route[%d]" % i, errs))
	if d.has("routine"):
		var routine: Variant = d["routine"]
		if not routine is Dictionary:
			errs.append("routine must be an object, got %s" % _fmt(routine))
		else:
			_check_keys(routine, ROUTINE_DEFAULTS.keys(), "routine", errs)
			for key: String in ROUTINE_DEFAULTS:
				if routine.has(key):
					_normalize_routine_value(routine[key], key, def["routine"], errs)
	return def


## The normalized companion, or {} after appending its problems to errs.
func _normalize_companion(value: Variant, errs: PackedStringArray) -> Dictionary:
	if not value is Dictionary:
		errs.append("companion must be an object, got %s" % _fmt(value))
		return {}
	var c: Dictionary = value
	var before: int = errs.size()
	_check_keys(c, COMPANION_KEYS, "companion", errs)
	var out: Dictionary = {}
	var name: Variant = c.get("name")
	if name is String and not name.strip_edges().is_empty():
		out["name"] = name
	else:
		errs.append("companion: name must be a non-empty string, got %s" % _fmt(name))
	var temperament: Variant = c.get("temperament")
	if temperament is String and _is_snake_case(temperament):
		out["temperament"] = temperament
	else:
		errs.append("companion: temperament must be a snake_case string, got %s" % _fmt(temperament))
	var color: Variant = c.get("color")
	if color is String and _is_hex_color(color):
		out["color"] = color.to_lower()
	else:
		errs.append("companion: color must be \"#rrggbb\", got %s" % _fmt(color))
	return out if errs.size() == before else {}


func _normalize_waypoint(value: Variant, loc: String, errs: PackedStringArray) -> Dictionary:
	var wp: Dictionary = {"marker": "", "cell": WorldGrid.NO_CELL, "wait_s": 0.0,
			"activity": DEFAULT_ACTIVITY, "face": ""}
	if not value is Dictionary:
		errs.append("%s: is not an object, got %s" % [loc, _fmt(value)])
		return wp
	var w: Dictionary = value
	_check_keys(w, WAYPOINT_KEYS, loc, errs)
	if not w.has("marker") and not w.has("cell"):
		errs.append("%s: needs a \"marker\" or a \"cell\"" % loc)
	if w.has("marker"):
		var marker: Variant = w["marker"]
		if marker is String and not marker.strip_edges().is_empty():
			wp["marker"] = marker
		else:
			errs.append("%s: marker must be a non-empty string, got %s" % [loc, _fmt(marker)])
	if w.has("cell"):
		var cell: Variant = w["cell"]
		if cell is Array and cell.size() == 2 and _is_int(cell[0]) and _is_int(cell[1]):
			wp["cell"] = Vector2i(int(cell[0]), int(cell[1]))
		else:
			errs.append("%s: cell must be [x, y] with two integers, got %s" % [loc, _fmt(cell)])
	if w.has("wait_s"):
		var wait: Variant = w["wait_s"]
		if _is_number(wait) and float(wait) >= 0.0:
			wp["wait_s"] = float(wait)
		else:
			errs.append("%s: wait_s must be a number >= 0, got %s" % [loc, _fmt(wait)])
	if w.has("activity"):
		var activity: Variant = w["activity"]
		if activity is String and activity in ACTIVITIES:
			wp["activity"] = activity
		else:
			errs.append("%s: unknown activity %s (known: %s)" % [loc, _fmt(activity), ", ".join(ACTIVITIES)])
	if w.has("face"):
		var face: Variant = w["face"]
		if face is String and face in FACINGS:
			wp["face"] = face
		else:
			errs.append("%s: unknown face %s (known: %s)" % [loc, _fmt(face), ", ".join(FACINGS)])
	return wp


func _normalize_routine_value(value: Variant, key: String, routine: Dictionary,
		errs: PackedStringArray) -> void:
	if ROUTINE_DEFAULTS[key] is int:
		if _is_int(value) and int(value) >= 1:
			routine[key] = int(value)
		else:
			errs.append("routine.%s must be an integer >= 1, got %s" % [key, _fmt(value)])
	elif _is_number(value) and float(value) > 0.0:
		routine[key] = float(value)
	else:
		errs.append("routine.%s must be a number > 0, got %s" % [key, _fmt(value)])


func _req_string(d: Dictionary, key: String, errs: PackedStringArray) -> String:
	if not d.has(key):
		return ""  # reported as missing
	var value: Variant = d[key]
	if not value is String or value.strip_edges().is_empty():
		errs.append("%s must be a non-empty string, got %s" % [key, _fmt(value)])
		return ""
	return value


func _opt_string(d: Dictionary, key: String, errs: PackedStringArray) -> String:
	if not d.has(key):
		return ""
	if not d[key] is String:
		errs.append("%s must be a string, got %s" % [key, _fmt(d[key])])
		return ""
	return d[key]


func _check_keys(dict: Dictionary, allowed: Array, loc: String, errs: PackedStringArray) -> void:
	var prefix: String = "" if loc.is_empty() else loc + ": "
	for key: Variant in dict:
		if not key is String:
			errs.append("%skey %s is not a string" % [prefix, _fmt(key)])
		elif not (key in allowed or key.begins_with("_")):
			errs.append("%sunknown key \"%s\"" % [prefix, key])


static func _is_number(value: Variant) -> bool:
	return value is int or value is float


## An int, or a float with no fractional part (JSON numbers parse as floats).
static func _is_int(value: Variant) -> bool:
	return value is int or (value is float and is_finite(value) and value == floorf(value))


static func _is_snake_case(text: String) -> bool:
	if text.is_empty() or not text[0] in "abcdefghijklmnopqrstuvwxyz":
		return false
	for ch: String in text:
		if not ch in "abcdefghijklmnopqrstuvwxyz0123456789_":
			return false
	return true


static func _is_hex_color(text: String) -> bool:
	if text.length() != 7 or not text.begins_with("#"):
		return false
	for ch: String in text.substr(1):
		if not ch in "0123456789abcdefABCDEF":
			return false
	return true


static func _cell_str(cell: Vector2i) -> String:
	return "(%d, %d)" % [cell.x, cell.y]


## One-line rendering of a value for messages (JSON-like).
static func _fmt(value: Variant) -> String:
	if value is Object:
		return str(value)
	return JSON.stringify(value)

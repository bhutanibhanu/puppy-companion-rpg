## Dialogue loader (design dialogue-m1 §3, §5; DECISIONS D-027, D-030): reads the JSON dialogue
## graphs in data/dialogue/ and keeps only the dialogues that validate whole. A RefCounted, not an
## autoload (D-004). Reference it as
## `const DialogueDB := preload("res://scripts/dialogue/dialogue_db.gd")` (D-017).
##
## Constructors (all static, all return a DialogueDB, none ever fails):
##   load_default(rules = null)              every *.json in DEFAULT_DIR (res://data/dialogue/)
##   load_dir(path, rules = null)            every *.json in `path`, in sorted filename order.
##                                           Other names (.gitkeep, .import, .remap, ...) are
##                                           ignored. A missing directory is an error naming the
##                                           path; an empty one loads nothing, with no error.
##   load_files(paths, rules = null)         the given files, in the given order (tests)
##   from_data(data, source = "<data>", rules = null)  a parsed {"dialogues": [...]} (tests)
## `rules` is the DialogueRules instance used to validate every condition and effect (null = a
## fresh DialogueRules). get_rules() returns it, so the runner evaluates with the same registry.
## Custom forms (npc-m2's register_condition / register_effect) must be registered on that
## instance BEFORE loading: the loader validates against the registry, and an unregistered key
## is an error, not a silent false.
##
## File format: {"dialogues": [dialogue, ...]}. A dialogue is
##   {"id": String, "start": node id, "nodes": {node id: node}, "variants"?: [{"if", "start"}]}
## A node is {"speaker"?: String, "text"?: String | [Strings], "effects"?: [effects],
##   then "choices": [choice, ...] (non-empty) OR "next", and "cancel_next"?: node id | null
##   (choice nodes only)}. A node with neither choices nor next ends the dialogue.
## A choice is {"text": String, "next": ..., "if"?: condition, "effects"?: [effects], "once"?: bool}.
## `next` is a node id, null (end), or a non-empty list of {"to": node id | null, "if"?: condition}.
## Text is a non-empty String or a non-empty list of non-empty Strings. A node with no text, no
## choices, no effects and no conditional (list) `next` is an "empty node" error, so pure effect
## nodes and pure branch nodes are allowed.
## Keys starting with "_" are comments at every level (file, dialogue, node ids, node, choice,
## variant, next entry) and are ignored. Any other unknown key is an error (catches typos). An
## unknown top-level file key only warns.
##
## Validation (D-027): every problem is push_error'ed and recorded in get_errors() as
##   "<file>: dialogue '<id>' node '<node>' choice <i>: <problem>"
## (or "dialogues[<i>]" when the id is missing or invalid). A dialogue with any error is skipped
## whole (never half-loaded) and the others still load. A file that isn't valid JSON or has no
## "dialogues" array is an error naming the file, and nothing loads from it. A duplicate id keeps
## the first one loaded; the later one is skipped with an error naming both files.
## A node with a `stats` effect (its own or one of its choices') that can reach itself through
## next / choices edges only warns (push_warning, not in get_errors()): its stats apply again on
## every pass (design §4.2).
##
## Queries: has(id), get_dialogue(id) (a deep copy, {} if absent), list_ids() (sorted),
## get_source(id) (the file it came from, "" if absent), get_errors(), get_rules().
## Stored dialogues are the validated dictionaries as parsed (JSON numbers are floats; comment keys
## are kept). Deterministic: no RNG, no node, UI or autoload access.
extends RefCounted

const Self := preload("res://scripts/dialogue/dialogue_db.gd")
const DialogueRules := preload("res://scripts/dialogue/dialogue_rules.gd")

const DEFAULT_DIR: String = "res://data/dialogue/"
const FILE_KEYS: Array[String] = ["dialogues"]
const DIALOGUE_KEYS: Array[String] = ["id", "start", "nodes", "variants"]
const NODE_KEYS: Array[String] = ["speaker", "text", "effects", "choices", "next", "cancel_next"]
const CHOICE_KEYS: Array[String] = ["text", "next", "if", "effects", "once"]
const VARIANT_KEYS: Array[String] = ["if", "start"]
const NEXT_ENTRY_KEYS: Array[String] = ["to", "if"]

var _rules: DialogueRules
var _dialogues: Dictionary = {}  # id -> validated dialogue Dictionary
var _sources: Dictionary = {}  # id -> file (or source label) it came from
var _errors: PackedStringArray = []


# --- Constructors ---

## Loads every dialogue file in res://data/dialogue/.
static func load_default(rules: DialogueRules = null) -> Self:
	return load_dir(DEFAULT_DIR, rules)


## Loads every `*.json` file in `path`, in sorted filename order.
static func load_dir(path: String, rules: DialogueRules = null) -> Self:
	var db: Self = _create(rules)
	if not DirAccess.dir_exists_absolute(path):
		db._error("%s: dialogue directory not found" % path)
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
static func load_files(paths: PackedStringArray, rules: DialogueRules = null) -> Self:
	var db: Self = _create(rules)
	for path: String in paths:
		db._load_file(path)
	return db


## Loads an already parsed file body. `source` stands in for the file name in messages.
static func from_data(data: Dictionary, source: String = "<data>", rules: DialogueRules = null) -> Self:
	var db: Self = _create(rules)
	db._load_root(data, source)
	return db


static func _create(rules: DialogueRules) -> Self:
	var db: Self = new()
	db._rules = rules if rules != null else DialogueRules.new()
	return db


# --- Queries ---

func has(id: String) -> bool:
	return _dialogues.has(id)


## A deep copy of the dialogue, or {} if there is none.
func get_dialogue(id: String) -> Dictionary:
	if not _dialogues.has(id):
		return {}
	return _dialogues[id].duplicate(true)


func list_ids() -> PackedStringArray:
	var ids := PackedStringArray(_dialogues.keys())
	ids.sort()
	return ids


## The file (or from_data source) the dialogue came from, or "".
func get_source(id: String) -> String:
	return _sources.get(id, "")


## Every validation message from loading, in order. Empty when everything is valid.
func get_errors() -> PackedStringArray:
	return _errors.duplicate()


## The DialogueRules instance the dialogues were validated with.
func get_rules() -> DialogueRules:
	return _rules


# --- Loading ---

func _load_file(path: String) -> void:
	if not FileAccess.file_exists(path):
		_error("%s: file not found" % path)
		return
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		_error("%s: invalid JSON at line %d: %s" % [path, json.get_error_line(), json.get_error_message()])
		return
	_load_root(json.data, path)


func _load_root(root: Variant, source: String) -> void:
	var list: Variant = root.get("dialogues") if root is Dictionary else null
	if not list is Array:
		_error("%s: missing \"dialogues\" array" % source)
		return
	for key: Variant in root:
		if not (str(key) in FILE_KEYS or str(key).begins_with("_")):
			push_warning("DialogueDB: %s: unknown top-level key %s ignored" % [source, _fmt(key)])
	for i in list.size():
		_load_dialogue(list[i], i, source)


func _load_dialogue(entry: Variant, index: int, source: String) -> void:
	var id: Variant = entry.get("id") if entry is Dictionary else null
	var named: bool = id is String and not id.strip_edges().is_empty()
	var loc: String = "dialogue '%s'" % id if named else "dialogues[%d]" % index
	var errs := PackedStringArray()
	_validate_dialogue(entry, loc, errs)
	if named and _dialogues.has(id):
		errs.append("%s: duplicate id, already loaded from %s; this one is skipped" % [loc, _sources[id]])
	for message: String in errs:
		_error("%s: %s" % [source, message])
	if not errs.is_empty():
		return
	var dialogue: Dictionary = entry.duplicate(true)
	_dialogues[id] = dialogue
	_sources[id] = source
	_warn_stat_loops(dialogue, "%s: %s" % [source, loc])


func _error(message: String) -> void:
	_errors.append(message)
	push_error("DialogueDB: " + message)


# --- Validation (each appends "<loc>: <problem>" messages to errs) ---

func _validate_dialogue(entry: Variant, loc: String, errs: PackedStringArray) -> void:
	if not entry is Dictionary:
		errs.append("%s: is not an object, got %s" % [loc, _fmt(entry)])
		return
	var d: Dictionary = entry
	_check_keys(d, DIALOGUE_KEYS, loc, errs)
	if not d.has("id"):
		errs.append("%s: missing \"id\"" % loc)
	elif not d["id"] is String:
		errs.append("%s: id must be a string, got %s" % [loc, _fmt(d["id"])])
	elif d["id"].strip_edges().is_empty():
		errs.append("%s: id is empty" % loc)

	var nodes: Dictionary = {}
	var nodes_ok: bool = false
	if not d.has("nodes"):
		errs.append("%s: missing \"nodes\"" % loc)
	elif not d["nodes"] is Dictionary:
		errs.append("%s: nodes must be an object of {node id: node}, got %s" % [loc, _fmt(d["nodes"])])
	else:
		nodes = d["nodes"]
		nodes_ok = true
		var count: int = 0
		for key: Variant in nodes:
			if not key is String:
				errs.append("%s: node id %s is not a string" % [loc, _fmt(key)])
			elif key.begins_with("_"):
				continue
			elif key.strip_edges().is_empty():
				errs.append("%s: a node id is empty" % loc)
			else:
				count += 1
		if count == 0:
			errs.append("%s: nodes is empty" % loc)

	if not d.has("start"):
		errs.append("%s: missing \"start\"" % loc)
	else:
		_check_target(d["start"], "start", false, nodes, nodes_ok, loc, errs)

	if d.has("variants"):
		var variants: Variant = d["variants"]
		if not variants is Array:
			errs.append("%s: variants must be a list of {if, start}, got %s" % [loc, _fmt(variants)])
		else:
			for i in variants.size():
				_validate_variant(variants[i], nodes, nodes_ok, "%s variant %d" % [loc, i], errs)

	if nodes_ok:
		for key: Variant in nodes:
			if key is String and not key.begins_with("_") and not key.strip_edges().is_empty():
				_validate_node(nodes[key], nodes, "%s node '%s'" % [loc, key], errs)


func _validate_variant(value: Variant, nodes: Dictionary, nodes_ok: bool, loc: String,
		errs: PackedStringArray) -> void:
	if not value is Dictionary:
		errs.append("%s: is not an object, got %s" % [loc, _fmt(value)])
		return
	var variant: Dictionary = value
	_check_keys(variant, VARIANT_KEYS, loc, errs)
	if not variant.has("if"):
		errs.append("%s: missing \"if\" condition" % loc)
	else:
		_check_condition(variant["if"], loc, errs)
	if not variant.has("start"):
		errs.append("%s: missing \"start\"" % loc)
	else:
		_check_target(variant["start"], "start", false, nodes, nodes_ok, loc, errs)


func _validate_node(value: Variant, nodes: Dictionary, loc: String, errs: PackedStringArray) -> void:
	if not value is Dictionary:
		errs.append("%s: is not an object, got %s" % [loc, _fmt(value)])
		return
	var node: Dictionary = value
	_check_keys(node, NODE_KEYS, loc, errs)
	if node.has("speaker") and not node["speaker"] is String:
		errs.append("%s: speaker must be a string, got %s" % [loc, _fmt(node["speaker"])])
	if node.has("text"):
		_check_text(node["text"], loc, errs)
	if node.has("effects"):
		_check_effects(node["effects"], loc, errs)

	var has_choices: bool = node.has("choices")
	var has_next: bool = node.has("next")
	if has_choices and has_next:
		errs.append("%s: has both \"choices\" and \"next\" (use one)" % loc)
	if has_choices:
		var choices: Variant = node["choices"]
		if not choices is Array:
			errs.append("%s: choices must be a list, got %s" % [loc, _fmt(choices)])
		elif choices.is_empty():
			errs.append("%s: choices is empty" % loc)
		else:
			for i in choices.size():
				_validate_choice(choices[i], nodes, "%s choice %d" % [loc, i], errs)
	if has_next:
		_check_next(node["next"], nodes, loc, errs)
	if node.has("cancel_next"):
		if not has_choices:
			errs.append("%s: cancel_next is only allowed on a node with choices" % loc)
		else:
			_check_target(node["cancel_next"], "cancel_next", true, nodes, true, loc, errs)

	var has_effects: bool = node.get("effects") is Array and not node["effects"].is_empty()
	var branches: bool = has_next and node["next"] is Array
	if not node.has("text") and not has_choices and not has_effects and not branches:
		errs.append("%s: empty node (no text, choices, effects or conditional next)" % loc)


func _validate_choice(value: Variant, nodes: Dictionary, loc: String, errs: PackedStringArray) -> void:
	if not value is Dictionary:
		errs.append("%s: is not an object, got %s" % [loc, _fmt(value)])
		return
	var choice: Dictionary = value
	_check_keys(choice, CHOICE_KEYS, loc, errs)
	if not choice.has("text"):
		errs.append("%s: missing \"text\"" % loc)
	elif not choice["text"] is String or choice["text"].strip_edges().is_empty():
		errs.append("%s: text must be a non-empty string, got %s" % [loc, _fmt(choice["text"])])
	if not choice.has("next"):
		errs.append("%s: missing \"next\" (use null to end the dialogue)" % loc)
	else:
		_check_next(choice["next"], nodes, loc, errs)
	if choice.has("if"):
		_check_condition(choice["if"], loc, errs)
	if choice.has("effects"):
		_check_effects(choice["effects"], loc, errs)
	if choice.has("once") and not choice["once"] is bool:
		errs.append("%s: once must be true or false, got %s" % [loc, _fmt(choice["once"])])


## `next`: a node id, null, or a non-empty list of {to: node id | null, if?: condition}.
func _check_next(value: Variant, nodes: Dictionary, loc: String, errs: PackedStringArray) -> void:
	if value == null:
		return
	if value is String:
		_check_target(value, "next", false, nodes, true, loc, errs)
		return
	if not value is Array:
		errs.append("%s: next must be a node id, null or a list of {if, to}, got %s" % [loc, _fmt(value)])
		return
	if value.is_empty():
		errs.append("%s: next list is empty" % loc)
		return
	for i in value.size():
		var entry_loc: String = "%s next[%d]" % [loc, i]
		var entry: Variant = value[i]
		if not entry is Dictionary:
			errs.append("%s: is not an object, got %s" % [entry_loc, _fmt(entry)])
			continue
		_check_keys(entry, NEXT_ENTRY_KEYS, entry_loc, errs)
		if not entry.has("to"):
			errs.append("%s: missing \"to\" (use null to end the dialogue)" % entry_loc)
		else:
			_check_target(entry["to"], "to", true, nodes, true, entry_loc, errs)
		if entry.has("if"):
			_check_condition(entry["if"], entry_loc, errs)


## A reference to a node: a non-empty String naming a node (null too when `allow_null`).
## The node check is skipped when the nodes object itself is invalid (already reported).
func _check_target(value: Variant, what: String, allow_null: bool, nodes: Dictionary,
		nodes_ok: bool, loc: String, errs: PackedStringArray) -> void:
	if value == null and allow_null:
		return
	if not value is String:
		errs.append("%s: %s must be a node id%s, got %s" % [loc, what, " or null" if allow_null else "", _fmt(value)])
	elif value.strip_edges().is_empty():
		errs.append("%s: %s is empty" % [loc, what])
	elif nodes_ok and (value.begins_with("_") or not nodes.has(value)):
		errs.append("%s: %s \"%s\" is not a node" % [loc, what, value])


func _check_text(value: Variant, loc: String, errs: PackedStringArray) -> void:
	if value is String:
		if value.strip_edges().is_empty():
			errs.append("%s: text is empty" % loc)
	elif value is Array:
		if value.is_empty():
			errs.append("%s: text list is empty" % loc)
		for i in value.size():
			var line: Variant = value[i]
			if not line is String or line.strip_edges().is_empty():
				errs.append("%s: text[%d] must be a non-empty string, got %s" % [loc, i, _fmt(line)])
	else:
		errs.append("%s: text must be a string or a list of strings, got %s" % [loc, _fmt(value)])


func _check_effects(value: Variant, loc: String, errs: PackedStringArray) -> void:
	if not value is Array:
		errs.append("%s: effects must be a list, got %s" % [loc, _fmt(value)])
		return
	for i in value.size():
		for message: String in _rules.validate_effect(value[i]):
			errs.append("%s: effects[%d]: %s" % [loc, i, message])


func _check_condition(value: Variant, loc: String, errs: PackedStringArray) -> void:
	for message: String in _rules.validate_condition(value):
		errs.append("%s: if: %s" % [loc, message])


func _check_keys(dict: Dictionary, allowed: Array[String], loc: String, errs: PackedStringArray) -> void:
	for key: Variant in dict:
		if not key is String:
			errs.append("%s: key %s is not a string" % [loc, _fmt(key)])
		elif not (key in allowed or key.begins_with("_")):
			errs.append("%s: unknown key \"%s\"" % [loc, key])


# --- Loop warning (design §4.2) ---

## Warns for each node with a `stats` effect that can reach itself again.
func _warn_stat_loops(dialogue: Dictionary, where: String) -> void:
	var nodes: Dictionary = dialogue["nodes"]
	var edges: Dictionary = {}
	for key: String in nodes:
		if not key.begins_with("_"):
			edges[key] = _targets(nodes[key])
	for key: String in edges:
		if _has_stats(nodes[key]) and _reaches_itself(edges, key):
			push_warning("DialogueDB: %s node '%s': has stats effects and can be reached again from itself; they apply on every pass" % [where, key])


## Node ids a (valid) node can move to through its `next` or its choices' `next`.
static func _targets(node: Dictionary) -> Array[String]:
	var out: Array[String] = []
	_add_targets(node.get("next"), out)
	for choice: Dictionary in node.get("choices", []):
		_add_targets(choice.get("next"), out)
	return out


static func _add_targets(next: Variant, out: Array[String]) -> void:
	if next is String:
		out.append(next)
	elif next is Array:
		for entry: Dictionary in next:
			if entry["to"] is String:
				out.append(entry["to"])


static func _has_stats(node: Dictionary) -> bool:
	var lists: Array = [node.get("effects", [])]
	for choice: Dictionary in node.get("choices", []):
		lists.append(choice.get("effects", []))
	for effects: Array in lists:
		for effect: Dictionary in effects:
			if effect.has("stats"):
				return true
	return false


## Depth-first search from `start`'s successors back to `start`.
static func _reaches_itself(edges: Dictionary, start: String) -> bool:
	var stack: Array[String] = []
	stack.append_array(edges[start])
	var seen: Dictionary = {}
	while not stack.is_empty():
		var current: String = stack.pop_back()
		if current == start:
			return true
		if seen.has(current):
			continue
		seen[current] = true
		stack.append_array(edges.get(current, []))
	return false


## One-line rendering of a value for messages (JSON-like, so lists and objects stay on one line).
static func _fmt(value: Variant) -> String:
	if value is Object:
		return str(value)
	return JSON.stringify(value)

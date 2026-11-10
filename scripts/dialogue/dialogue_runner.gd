## Dialogue runner (design dialogue-m1 §3–5, DECISIONS D-030): walks one validated dialogue graph
## from a DialogueDB, deterministically, with variants, conditional branches, choices and effects.
## UI-free: no nodes, no UI, no RNG (D-014). The DialogueDirector presents its output. Reference it
## as `const DialogueRunner := preload("res://scripts/dialogue/dialogue_runner.gd")` (D-017).
##
## Construction: `DialogueRunner.new(db, state = null)`.
##   db     a DialogueDB. Its get_rules() instance evaluates every condition and applies every
##          effect, so custom forms registered there (npc-m2) work here too. A null db makes every
##          start() fail (false), never crash.
##   state  the duck-typed state the rules read and write (`get_flag`, `set_flag`, `puppy`,
##          `player`). null = the GameState autoload. Tests always pass a fresh
##          `preload("res://scripts/core/game_state.gd").new()`, so the autoload is never touched.
##
## Walk:
##   start(id) -> bool   Resets any previous run (trail, once-picked choices, position), then
##                       enters the start node: the first `variants` entry whose `if` holds, in
##                       authored order (A-010), else `start`. Returns false for an unknown id (or
##                       a null db), staying finished with get_dialogue_id() == "". Calling it
##                       while a run is going restarts from scratch; effects already applied stay.
##                       Returns true for a known id even if the walk ends at once (check
##                       is_finished()).
##   advance() -> bool   On a line node (no choices): follows `next` and returns true (also when
##                       that ends the dialogue). On a choice node, or when finished: false, and
##                       nothing changes.
##   choose(i) -> bool   On a choice node: `i` is a VISIBLE index (0..n-1, as in current()). Applies
##                       that choice's effects in order, then follows its `next`. A `once` choice
##                       is remembered as picked for the rest of this run, keyed by (node id,
##                       authored choice index). An out-of-range `i`, a line node or a finished
##                       runner gives false and changes nothing. choose(-1) is cancel().
##   cancel() -> bool    On a choice node that declares `cancel_next`: follows it (null = end) and
##                       returns true, applying no choice effects. Otherwise false, nothing changes.
##
## Entering a node: append its id to the trail, apply its `effects` in order (through
## rules.apply), then fix its visible choices. Effects apply once per entry: a node reached again
## (a loop back to a menu) applies them again (design §4.2; the loader warns about stats loops).
## Calling current() never applies anything.
## Automatic moves (no player input):
##   - A node with no text and no choices (a pure effect or branch node) is passed through: its
##     `next` is followed at once.
##   - A choice node whose choices are ALL hidden follows its `cancel_next` if it declares one,
##     else the dialogue finishes.
##   More than MAX_AUTO_STEPS automatic moves in a row (a loop of pass-through nodes) push_warning
##   and finish the dialogue.
## `next` resolution: a String is that node; null or a missing `next` ends the dialogue; a list
## gives the `to` of its first entry whose `if` holds (no `if` = always; `to` null = end), and no
## match ends it. A target that names no node (impossible for validated data) warns and ends it.
##
## Queries:
##   current() -> Dictionary  {} when finished, else
##       {"speaker": String, "text": PackedStringArray, "choices": [{"text": String, "index": int}],
##        "cancel_allowed": bool, "node": String}
##     `text` is the node text (a String gives one entry, a list one entry per panel, no text = an
##     empty array). `choices` are the visible ones only (a failing `if`, or a `once` choice picked
##     earlier in this run, is hidden), `index` is the visible index to pass to choose(). It is
##     empty on a line node. `cancel_allowed` is true on a choice node that declares `cancel_next`.
##     Tokens in speaker, text and choice text: `{puppy}` -> state.puppy.name, `{player}` ->
##     state.player.name. An empty (or missing) name becomes "your puppy" / "you". Replacement is a
##     single pass, so a name containing a token is not substituted again. Nothing else is touched.
##   is_finished(), is_choice() (on a choice node, not finished), get_dialogue_id() (the started
##   id, kept after the walk ends; "" after a failed start), get_trail() (a copy of the node ids
##   entered in this run, in order, pass-through nodes included).
extends RefCounted

const DialogueDB := preload("res://scripts/dialogue/dialogue_db.gd")
const DialogueRules := preload("res://scripts/dialogue/dialogue_rules.gd")

## Automatic moves allowed in a row before the runner gives up on a pass-through loop.
const MAX_AUTO_STEPS: int = 256
const PUPPY_FALLBACK: String = "your puppy"
const PLAYER_FALLBACK: String = "you"

var _db: DialogueDB
var _rules: DialogueRules
var _state: Object

var _dialogue_id: String = ""
var _nodes: Dictionary = {}
var _node_id: String = ""
var _node: Dictionary = {}
var _finished: bool = true
var _trail: PackedStringArray = []
## "<node id>#<authored choice index>" -> true, for `once` choices picked in this run.
var _picked_once: Dictionary = {}
## Authored indices of the current node's visible choices, in order (fixed on entry).
var _visible: Array[int] = []


func _init(db: DialogueDB, state: Object = null) -> void:
	_db = db
	_rules = db.get_rules() if db != null else null
	if _rules == null:
		_rules = DialogueRules.new()
	_state = state if state != null else GameState


# --- Walk ---

func start(id: String) -> bool:
	_trail = PackedStringArray()
	_picked_once = {}
	_dialogue_id = ""
	_nodes = {}
	_finish()
	if _db == null or not _db.has(id):
		return false
	var dialogue: Dictionary = _db.get_dialogue(id)
	var nodes: Variant = dialogue.get("nodes")
	_nodes = nodes if nodes is Dictionary else {}
	_dialogue_id = id
	_finished = false
	var target: Variant = dialogue.get("start")
	var variants: Variant = dialogue.get("variants", [])
	if variants is Array:
		for variant: Variant in variants:
			if variant is Dictionary and _holds(variant, "if"):
				target = variant.get("start")
				break
	_go(target)
	return true


func advance() -> bool:
	if _finished or is_choice():
		return false
	_go(_resolve_next(_node.get("next")))
	return true


func choose(index: int) -> bool:
	if index == -1:
		return cancel()
	if not is_choice() or index < 0 or index >= _visible.size():
		return false
	var authored: int = _visible[index]
	var choice: Dictionary = _node["choices"][authored]
	if choice.get("once", false) == true:
		_picked_once[_once_key(_node_id, authored)] = true
	_apply_effects(choice.get("effects", []))
	_go(_resolve_next(choice.get("next")))
	return true


func cancel() -> bool:
	if not is_choice() or not _node.has("cancel_next"):
		return false
	_go(_resolve_next(_node["cancel_next"]))
	return true


# --- Queries ---

func current() -> Dictionary:
	if _finished:
		return {}
	var choices: Array = []
	for i in _visible.size():
		var choice: Dictionary = _node["choices"][_visible[i]]
		choices.append({"text": _substitute(_as_string(choice.get("text"))), "index": i})
	var lines: PackedStringArray = []
	var text: Variant = _node.get("text")
	if text is String:
		lines.append(_substitute(text))
	elif text is Array:
		for line: Variant in text:
			lines.append(_substitute(_as_string(line)))
	return {
		"speaker": _substitute(_as_string(_node.get("speaker", ""))),
		"text": lines,
		"choices": choices,
		"cancel_allowed": is_choice() and _node.has("cancel_next"),
		"node": _node_id,
	}


func is_finished() -> bool:
	return _finished


func is_choice() -> bool:
	return not _finished and _node.has("choices")


func get_dialogue_id() -> String:
	return _dialogue_id


func get_trail() -> PackedStringArray:
	return _trail.duplicate()


# --- Internals ---

## Moves to `target` (a node id, or null = end), then keeps moving through automatic steps.
func _go(target: Variant) -> void:
	var auto_steps: int = 0
	while true:
		if target == null:
			_finish()
			return
		if not target is String or not _nodes.get(target) is Dictionary or (target as String).begins_with("_"):
			push_warning("DialogueRunner: dialogue '%s' points at missing node %s; ending it" % [
				_dialogue_id, target])
			_finish()
			return
		_enter(target)
		if _node.has("choices"):
			if not _visible.is_empty():
				return
			if not _node.has("cancel_next"):
				_finish()
				return
			target = _resolve_next(_node["cancel_next"])
		elif _has_text(_node):
			return
		else:
			target = _resolve_next(_node.get("next"))
		if auto_steps >= MAX_AUTO_STEPS:
			push_warning("DialogueRunner: dialogue '%s' made %d automatic moves in a row (a loop of pass-through nodes at '%s'); ending it" % [
				_dialogue_id, MAX_AUTO_STEPS, _node_id])
			_finish()
			return
		auto_steps += 1


func _enter(id: String) -> void:
	_node_id = id
	_node = _nodes[id]
	_trail.append(id)
	_apply_effects(_node.get("effects", []))
	_visible = []
	var choices: Variant = _node.get("choices")
	if choices is Array:
		for i in choices.size():
			var choice: Variant = choices[i]
			if not choice is Dictionary:
				continue
			if not _holds(choice, "if"):
				continue
			if choice.get("once", false) == true and _picked_once.has(_once_key(id, i)):
				continue
			_visible.append(i)


func _finish() -> void:
	_finished = true
	_node_id = ""
	_node = {}
	_visible = []


func _apply_effects(effects: Variant) -> void:
	if not effects is Array:
		return
	for effect: Variant in effects:
		_rules.apply(effect, _state)


## The node id `next` leads to, or null for the end.
func _resolve_next(next: Variant) -> Variant:
	if next is String:
		return next
	if next is Array:
		for entry: Variant in next:
			if entry is Dictionary and _holds(entry, "if"):
				return entry.get("to")
	return null


## True when `dict` has no `key` condition, or that condition holds.
func _holds(dict: Dictionary, key: String) -> bool:
	return not dict.has(key) or _rules.evaluate(dict[key], _state)


func _has_text(node: Dictionary) -> bool:
	var text: Variant = node.get("text")
	return (text is String and not text.is_empty()) or (text is Array and not text.is_empty())


func _substitute(text: String) -> String:
	var puppy_name: String = _name_of("puppy", PUPPY_FALLBACK)
	var player_name: String = _name_of("player", PLAYER_FALLBACK)
	var parts: PackedStringArray = text.split("{puppy}")
	for i in parts.size():
		parts[i] = parts[i].replace("{player}", player_name)
	return puppy_name.join(parts)


func _name_of(member: String, fallback: String) -> String:
	if _state == null:
		return fallback
	var holder: Variant = _state.get(member)
	if not holder is Object or not "name" in holder:
		return fallback
	var value: Variant = holder.get("name")
	if (value is String or value is StringName) and not str(value).is_empty():
		return str(value)
	return fallback


static func _once_key(node_id: String, authored_index: int) -> String:
	return "%s#%d" % [node_id, authored_index]


static func _as_string(value: Variant) -> String:
	return value if value is String else ""

## HomeSequences (home-actions T1, design 4.1): loads and validates `data/opening/home_actions.json`, the data of every home action sequence.
## RefCounted, deterministic, no RNG. A load validates EVERYTHING before it keeps anything: one bad record makes `load` return false, keep
## NOTHING (`get_ids()` is empty), `push_error` once per problem naming the file and the record, and keep the messages in `get_errors()` (D-027).
## It never crashes. Reference it as `const HomeSequences := preload("res://scripts/menus/home_sequences.gd")` (D-017).
##
## File shape:
##   {"cap_s": 8.0, "sequences": {"<id>": {"ask": "<dialogue id>", "result": "<dialogue id>", "done_flag": "<flag>",
##       "variants": {"default": {...}, "curious": {...}, "cautious": {...}, "playful": {...}}}}}
## A variant: {"result_fact": "<String the commit publishes for this sequence>", "facts": {"<home.* fact>": "<value>", ...}, "stats": {"<stat>": <delta>, ...}, "steps": [ {"op": ...}, ... ]}.
## `stats` (optional) are the stat deltas of the completed action. The completion effects (the done flag, `stats`, then each fact, see `effects_for`) are applied by `HomeActions`
## itself, one at a time, with the run's game checked before each (round 3); the result dialogue is text only.
## `result_fact` is the value of the sequence's `home.*.result` fact (the data test pairs it with the result dialogue node). `facts` is the whole set of
## home.* facts the commit block writes (the data tests pair them with the result dialogue text). A `default` variant is required; a temperament without its own
## variant uses `default` (`variant_for`).
##
## Ops (design 4.1) and their parameters (all validated here):
##   wait {s>0}              mark {id}              pose {pose: stand|sit|lie_down}        react {kind}            hop {}
##   bob {count>=1, px 1..3} jiggle {count>=1}      bubble {text}                          preview {on: bool}
##   walk {who: dog|player, to: <target>}           face {who: dog|player, toward: <facing target>}
##   prop {name: bowl|hook, state: full|empty|taken|hanging}
##   sprite {name: ball|bone, action: spawn|move|free|tug, to: <target>}   (`to` only with `move`; `spawn` takes `at`: player_front|player_side;
##           `tug` takes `count` >= 1: the sprite nudges one pixel side to side while the puppy jiggles, count x 0.3 s, and costs that much)
## Walk targets: make_room (`step_back` that takes a free side cell when the one behind is taken), player_side, bowl_side, bed_side, hook_side, far_side, toward_player:N, away_from_player:N, back_off:N, ball, bone_spot, step_back, origin.
## `step_back` (the player's one real step away from what it faces, so the prop and the puppy are not hidden behind the player's sprite; it stays put
## when that cell is not free) remembers where the actor stood, and `origin` walks it back there (stays put when that cell is taken). Neither blocks a run.
## `back_off:N` (1..8, N cells at most): the actor walks in a straight line away from the other actor (the player makes room), as far as free cells allow; it stays put
## when there is none, so it never blocks a run.
## Facing targets: player, dog, bowl, bed, hook, ball, bone, away_from_player, away_from_dog, up, down, left, right, turn_around (a full turn through the four facings).
## Sprite move targets: ball_end, ball_back, bone_spot.
## Cost: the declared wait seconds plus 0.3 s per bob and per jiggle count must stay at most `cap_s - MIN_WALK_BUDGET_S`, so a run always has time to walk.
extends RefCounted

const Self := preload("res://scripts/menus/home_sequences.gd")
const PuppyState := preload("res://scripts/core/puppy_state.gd")

const DATA_PATH: String = "res://data/opening/home_actions.json"
const DEFAULT_CAP_S: float = 8.0
## Seconds of the cap kept free for real walking, beyond the declared waits.
const MIN_WALK_BUDGET_S: float = 2.0
const PER_COUNT_S: float = 0.3
const OPS: Array[String] = ["wait", "mark", "pose", "react", "hop", "bob", "jiggle", "bubble", "preview", "walk", "face", "prop", "sprite"]
const POSES: Array[String] = ["stand", "sit", "lie_down"]
const WHO: Array[String] = ["dog", "player"]
const TEMPERAMENTS: Array[String] = ["default", "curious", "cautious", "playful"]
const WALK_TARGETS: Array[String] = ["player_side", "bowl_side", "bed_side", "hook_side", "far_side", "ball", "bone_spot", "step_back", "make_room", "origin"]
const FACE_TARGETS: Array[String] = ["player", "dog", "bowl", "bed", "hook", "ball", "bone", "away_from_player", "away_from_dog", "up", "down", "left", "right", "turn_around"]
const SPRITE_MOVE_TARGETS: Array[String] = ["ball_end", "ball_back", "bone_spot"]
const PROP_STATES: Dictionary = {"bowl": ["full", "empty"], "hook": ["taken", "hanging"]}

var _path: String = DATA_PATH
var _cap_s: float = DEFAULT_CAP_S
var _sequences: Dictionary = {}
var _errors: PackedStringArray = PackedStringArray()


## Loads `path` (default DATA_PATH). True when everything validated and was kept.
func load_file(path: String = DATA_PATH) -> bool:
	_path = path
	_cap_s = DEFAULT_CAP_S
	_sequences = {}
	_errors = PackedStringArray()
	var parsed: Variant = _read(path)
	if parsed == null:
		_report()
		return false
	var data: Dictionary = parsed
	var cap: Variant = data.get("cap_s", DEFAULT_CAP_S)
	if not (cap is float or cap is int) or float(cap) <= MIN_WALK_BUDGET_S:
		_errors.append("%s: cap_s must be a number above %s, got %s" % [path, MIN_WALK_BUDGET_S, str(cap)])
	else:
		_cap_s = float(cap)
	var sequences: Variant = data.get("sequences")
	if not sequences is Dictionary:
		_errors.append("%s: `sequences` must be an object" % path)
	else:
		for id: Variant in (sequences as Dictionary):
			_validate_sequence(str(id), (sequences as Dictionary)[id])
	if not _errors.is_empty():
		_cap_s = DEFAULT_CAP_S
		_report()
		return false
	_sequences = (sequences as Dictionary).duplicate(true)
	return true


func get_errors() -> PackedStringArray:
	return _errors.duplicate()


func get_cap_s() -> float:
	return _cap_s


func get_ids() -> Array[String]:
	var out: Array[String] = []
	for id: Variant in _sequences:
		out.append(str(id))
	out.sort()
	return out


func has_sequence(id: String) -> bool:
	return _sequences.has(id)


## The sequence record (a copy) or {}.
func get_sequence(id: String) -> Dictionary:
	return (_sequences[id] as Dictionary).duplicate(true) if _sequences.has(id) else {}


## The variant of `id` for `temperament` (the `default` one when it has no own): {} for an unknown sequence.
func variant_for(id: String, temperament: String) -> Dictionary:
	if not _sequences.has(id):
		return {}
	var variants: Dictionary = (_sequences[id] as Dictionary)["variants"]
	var key: String = temperament if variants.has(temperament) else "default"
	return (variants[key] as Dictionary).duplicate(true)


## The sequence id whose `ask` dialogue is `ask_id` and which a request value names: the request value IS the sequence id.
func ids_for_ask(ask_id: String) -> Array[String]:
	var out: Array[String] = []
	for id: String in get_ids():
		if str((_sequences[id] as Dictionary).get("ask", "")) == ask_id:
			out.append(id)
	return out


## Problems of this data against a dialogue DB (an object with `has(id) -> bool`): every ask and result id must exist.
func validate_against(db: Object) -> PackedStringArray:
	var out := PackedStringArray()
	if db == null or not db.has_method("has"):
		out.append("no dialogue db to validate the home actions against")
		return out
	for id: String in get_ids():
		var seq: Dictionary = _sequences[id]
		for key: String in ["ask", "result"]:
			if not bool(db.call("has", str(seq.get(key, "")))):
				out.append("%s: sequence %s names the missing %s dialogue \"%s\"" % [_path, id, key, str(seq.get(key, ""))])
	return out


## The completion effects of a sequence for `variant` (as `variant_for` returned it), in the order the result used to apply them: the done flag, the stat
## deltas (when the variant has `stats`), then each published fact. Plain `DialogueRules` effect dictionaries ({"set_flag": id}, {"stats": {...}},
## {"set_flag": id, "value": v}). `HomeActions` applies them itself, one at a time, checking the run's game before each (round 3: the result dialogue is text only).
func effects_for(id: String, variant: Dictionary) -> Array:
	var out: Array = []
	if not _sequences.has(id):
		return out
	out.append({"set_flag": str((_sequences[id] as Dictionary)["done_flag"])})
	var stats: Variant = variant.get("stats", {})
	if stats is Dictionary and not (stats as Dictionary).is_empty():
		out.append({"stats": (stats as Dictionary).duplicate(true)})
	var facts: Variant = variant.get("facts", {})
	if facts is Dictionary:
		for fact: Variant in (facts as Dictionary):
			out.append({"set_flag": str(fact), "value": (facts as Dictionary)[fact]})
	return out


## The estimated declared cost of `steps` (waits, bobs, jiggles), seconds. Static: tests and the loader use it.
static func declared_cost(steps: Array) -> float:
	var total: float = 0.0
	for step: Variant in steps:
		if not step is Dictionary:
			continue
		var op: String = str((step as Dictionary).get("op", ""))
		if op == "wait":
			total += float((step as Dictionary).get("s", 0.0))
		elif op == "bob" or op == "jiggle" or (op == "sprite" and str((step as Dictionary).get("action", "")) == "tug"):
			total += PER_COUNT_S * float((step as Dictionary).get("count", 0))
	return total


## True when `target` is a valid walk target token.
static func is_walk_target(target: String) -> bool:
	if target in WALK_TARGETS:
		return true
	for prefix: String in ["toward_player:", "away_from_player:", "back_off:"]:
		if target.begins_with(prefix):
			var n: String = target.substr(prefix.length())
			return n.is_valid_int() and int(n) >= 1 and int(n) <= 8
	return false


# --- validation ---

func _read(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		_errors.append("%s: file not found" % path)
		return null
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		_errors.append("%s: cannot open (error %d)" % [path, FileAccess.get_open_error()])
		return null
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK:
		_errors.append("%s: invalid JSON at line %d: %s" % [path, json.get_error_line(), json.get_error_message()])
		return null
	if not json.data is Dictionary:
		_errors.append("%s: the top level must be an object" % path)
		return null
	return json.data


func _report() -> void:
	for message: String in _errors:
		push_error("HomeSequences: " + message)


func _validate_sequence(id: String, record: Variant) -> void:
	var where: String = "%s: sequence \"%s\"" % [_path, id]
	if id.is_empty() or not record is Dictionary:
		_errors.append("%s must be a non-empty id with an object body" % where)
		return
	var seq: Dictionary = record
	for key: String in ["ask", "result", "done_flag"]:
		if not seq.get(key) is String or str(seq.get(key)).is_empty():
			_errors.append("%s: `%s` must be a non-empty string" % [where, key])
	var variants: Variant = seq.get("variants")
	if not variants is Dictionary:
		_errors.append("%s: `variants` must be an object" % where)
		return
	if not (variants as Dictionary).has("default"):
		_errors.append("%s: `variants` needs a `default` entry" % where)
	for name: Variant in (variants as Dictionary):
		if not str(name) in TEMPERAMENTS:
			_errors.append("%s: unknown variant \"%s\" (allowed: %s)" % [where, str(name), ", ".join(TEMPERAMENTS)])
			continue
		_validate_variant("%s variant \"%s\"" % [where, str(name)], (variants as Dictionary)[name])


func _validate_variant(where: String, record: Variant) -> void:
	if not record is Dictionary:
		_errors.append("%s must be an object" % where)
		return
	var variant: Dictionary = record
	if not variant.get("result_fact") is String or str(variant.get("result_fact")).is_empty():
		_errors.append("%s: `result_fact` must be a non-empty string" % where)
	if not variant.get("facts", {}) is Dictionary:
		_errors.append("%s: `facts` must be an object" % where)
	var stats: Variant = variant.get("stats", {})
	if not stats is Dictionary:
		_errors.append("%s: `stats` must be an object of stat deltas" % where)
	else:
		for stat: Variant in (stats as Dictionary):
			if not str(stat) in PuppyState.STATS or not _is_number((stats as Dictionary)[stat]):
				_errors.append("%s: `stats` entry \"%s\" must name a puppy stat (%s) with a number" % [where, str(stat), ", ".join(PuppyState.STATS)])
	var steps: Variant = variant.get("steps")
	if not steps is Array or (steps as Array).is_empty():
		_errors.append("%s: `steps` must be a non-empty array" % where)
		return
	var cap: float = float((_cap_value()))
	for i in (steps as Array).size():
		_validate_step("%s step %d" % [where, i], (steps as Array)[i])
	var cost: float = declared_cost(steps)
	if cost > cap - MIN_WALK_BUDGET_S:
		_errors.append("%s: declared waits and counts cost %.2f s, above cap_s %.2f minus %.1f s for walking" % [where, cost, cap, MIN_WALK_BUDGET_S])


func _cap_value() -> float:
	return _cap_s if _cap_s > 0.0 else DEFAULT_CAP_S


func _validate_step(where: String, step: Variant) -> void:
	if not step is Dictionary:
		_errors.append("%s must be an object" % where)
		return
	var s: Dictionary = step
	var op: String = str(s.get("op", ""))
	if not op in OPS:
		_errors.append("%s: unknown op \"%s\"" % [where, op])
		return
	match op:
		"wait":
			if not _is_number(s.get("s")) or float(s.get("s")) <= 0.0:
				_errors.append("%s: wait needs `s` > 0" % where)
		"mark":
			if not s.get("id") is String or str(s.get("id")).is_empty():
				_errors.append("%s: mark needs a non-empty `id`" % where)
		"pose":
			if not str(s.get("pose", "")) in POSES:
				_errors.append("%s: pose must be one of %s" % [where, ", ".join(POSES)])
		"react":
			if not s.get("kind") is String or str(s.get("kind")).is_empty():
				_errors.append("%s: react needs a `kind`" % where)
		"hop":
			pass
		"bob":
			if not _is_count(s.get("count")) or not _is_number(s.get("px")) or float(s.get("px")) < 1.0 or float(s.get("px")) > 3.0 \
					or float(s.get("px")) != floorf(float(s.get("px"))):
				_errors.append("%s: bob needs `count` >= 1 and a whole `px` from 1 to 3" % where)
		"jiggle":
			if not _is_count(s.get("count")):
				_errors.append("%s: jiggle needs `count` >= 1" % where)
		"bubble":
			if not s.get("text") is String or str(s.get("text")).is_empty():
				_errors.append("%s: bubble needs `text`" % where)
		"preview":
			if not s.get("on") is bool:
				_errors.append("%s: preview needs a Bool `on`" % where)
		"walk":
			if not str(s.get("who", "")) in WHO:
				_errors.append("%s: walk needs `who` dog or player" % where)
			if not is_walk_target(str(s.get("to", ""))):
				_errors.append("%s: unknown walk target \"%s\"" % [where, str(s.get("to", ""))])
		"face":
			if not str(s.get("who", "")) in WHO:
				_errors.append("%s: face needs `who` dog or player" % where)
			if not str(s.get("toward", "")) in FACE_TARGETS:
				_errors.append("%s: unknown facing target \"%s\"" % [where, str(s.get("toward", ""))])
		"prop":
			var name: String = str(s.get("name", ""))
			if not PROP_STATES.has(name) or not str(s.get("state", "")) in (PROP_STATES[name] as Array):
				_errors.append("%s: prop needs a known `name` and one of its states" % where)
		"sprite":
			_validate_sprite(where, s)


func _validate_sprite(where: String, s: Dictionary) -> void:
	if not str(s.get("name", "")) in ["ball", "bone"]:
		_errors.append("%s: sprite name must be ball or bone" % where)
	var action: String = str(s.get("action", ""))
	if not action in ["spawn", "move", "free", "tug"]:
		_errors.append("%s: sprite action must be spawn, move, free or tug" % where)
	elif action == "tug" and not _is_count(s.get("count")):
		_errors.append("%s: sprite tug needs `count` >= 1" % where)
	elif action == "move" and not str(s.get("to", "")) in SPRITE_MOVE_TARGETS:
		_errors.append("%s: unknown sprite target \"%s\"" % [where, str(s.get("to", ""))])
	elif action == "spawn" and not str(s.get("at", "")) in ["player_front", "player_side"]:
		_errors.append("%s: sprite spawn needs `at` player_front or player_side" % where)


static func _is_number(value: Variant) -> bool:
	return value is float or value is int


static func _is_count(value: Variant) -> bool:
	return _is_number(value) and float(value) >= 1.0 and float(value) == floorf(float(value))

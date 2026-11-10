## dialogue-m1 T2: DialogueDB loading and validation (D-027). File-level cases use fixtures in
## tests/fixtures/dialogue/. Per-dialogue error cases use from_data: each puts one broken
## dialogue ("bad") next to a valid one ("good") and checks that the message names the source and
## the dialogue (and node / choice), that "bad" is skipped whole and that "good" still loads.
extends "res://tests/test_case.gd"

const DialogueDB := preload("res://scripts/dialogue/dialogue_db.gd")
const DialogueRules := preload("res://scripts/dialogue/dialogue_rules.gd")

const FIXTURES: String = "res://tests/fixtures/dialogue/"
const VALID_DIR: String = FIXTURES + "valid"
const DUP_DIR: String = FIXTURES + "dup"
const EMPTY_DIR: String = FIXTURES + "empty"
const BAD_JSON: String = FIXTURES + "bad_json.json"
const NO_DIALOGUES: String = FIXTURES + "no_dialogues.json"
const SRC: String = "mem_fixture.json"


## Records push_warning messages while installed (OS.add_logger), to check the loop warning.
class WarningCapture extends Logger:
	var warnings: Array[String] = []

	func _log_error(_function: String, _file: String, _line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_WARNING:
			warnings.append(rationale if not rationale.is_empty() else code)


# --- Helpers ---

func _has_error(errors: PackedStringArray, parts: Array) -> bool:
	for e in errors:
		var all: bool = true
		for p: String in parts:
			if not e.contains(p):
				all = false
				break
		if all:
			return true
	return false


func _assert_error(errors: PackedStringArray, parts: Array, msg: String = "") -> void:
	assert_true(_has_error(errors, parts), "%san error mentions %s; errors: %s" % [
		"" if msg.is_empty() else msg + ": ", parts, errors])


func _good() -> Dictionary:
	return {"id": "good", "start": "a", "nodes": {"a": {"text": "Hi.", "next": "b"}, "b": {"text": "Bye."}}}


## A valid dialogue with a menu, which each error case breaks in exactly one place.
func _base() -> Dictionary:
	return {
		"id": "bad",
		"start": "menu",
		"nodes": {
			"menu": {"text": "Pick one.", "choices": [
				{"text": "One", "next": "one"},
				{"text": "Done", "next": null},
			]},
			"one": {"text": "One.", "next": "menu"},
		},
	}


## A mutator for _rejects: points `start` at a comment key (comments are never nodes).
func _start_at_comment_key(d: Dictionary) -> void:
	d["nodes"]["_c"] = {"text": "x"}
	d["start"] = "_c"


## Breaks _base() with `mutate`, loads it before _good(), and checks the outcome.
## `parts` are fragments one error message must contain (SRC is always required).
func _rejects(case_name: String, mutate: Callable, parts: Array) -> void:
	var bad: Dictionary = _base()
	mutate.call(bad)
	var db: DialogueDB = DialogueDB.from_data({"dialogues": [bad, _good()]}, SRC)
	_assert_error(db.get_errors(), [SRC] + parts, case_name)
	assert_eq(db.list_ids(), PackedStringArray(["good"]), "%s: bad skipped whole, good still loads" % case_name)
	assert_eq(db.get_dialogue("good"), _good(), "%s: good loaded intact" % case_name)


# --- Valid content ---

func test_base_case_is_valid() -> void:
	var db: DialogueDB = DialogueDB.from_data({"dialogues": [_base(), _good()]}, SRC)
	assert_eq(db.get_errors(), PackedStringArray(), "the error cases start from valid data")
	assert_eq(db.list_ids(), PackedStringArray(["bad", "good"]))


func test_valid_fixture_dir_loads_every_json_file_sorted() -> void:
	var db: DialogueDB = DialogueDB.load_dir(VALID_DIR)
	assert_eq(db.get_errors(), PackedStringArray(), "valid fixtures load cleanly")
	assert_eq(db.list_ids(), PackedStringArray(["fx.alpha", "fx.bowl", "fx.branch"]), "sorted ids, .json.txt ignored")
	assert_false(db.has("fx.should_not_load"), "only names ending in .json are read")
	assert_eq(db.get_source("fx.bowl"), VALID_DIR.path_join("10_first.json"))
	assert_eq(db.get_source("fx.alpha"), VALID_DIR.path_join("20_second.json"))
	var bowl: Dictionary = db.get_dialogue("fx.bowl")
	assert_eq(bowl["start"], "intro")
	assert_eq(bowl["variants"][0]["start"], "already")
	assert_eq(bowl["nodes"]["intro"]["text"], ["{puppy}'s bowl is empty.", "It rattles a little."])
	assert_eq(bowl["nodes"]["fill"]["effects"][1], {"stats": {"energy": 10.0, "bond": 2.0}}, "JSON numbers are floats")
	assert_eq(bowl["_comment"].is_empty(), false, "comment keys are kept as data")


func test_load_files_keeps_given_order_and_from_data_source() -> void:
	var db: DialogueDB = DialogueDB.load_files(PackedStringArray([
		VALID_DIR.path_join("20_second.json"), VALID_DIR.path_join("10_first.json")]))
	assert_eq(db.get_errors(), PackedStringArray())
	assert_eq(db.list_ids(), PackedStringArray(["fx.alpha", "fx.bowl", "fx.branch"]), "list_ids is sorted anyway")
	var mem: DialogueDB = DialogueDB.from_data({"dialogues": [_good()]})
	assert_eq(mem.get_source("good"), "<data>", "default source label")


func test_load_default_reads_data_dialogue_without_errors() -> void:
	assert_eq(DialogueDB.DEFAULT_DIR, "res://data/dialogue/")
	var db: DialogueDB = DialogueDB.load_default()
	assert_eq(db.get_errors(), PackedStringArray(), "shipped dialogue data is valid")
	for id in db.list_ids():
		assert_true(db.get_source(id).begins_with(DialogueDB.DEFAULT_DIR), "%s comes from data/dialogue" % id)


func test_missing_dir_is_an_error_and_empty_dir_is_not() -> void:
	var missing: String = FIXTURES + "no_such_dir"
	var db: DialogueDB = DialogueDB.load_dir(missing)
	_assert_error(db.get_errors(), [missing, "dialogue directory not found"])
	assert_eq(db.list_ids(), PackedStringArray())
	var empty: DialogueDB = DialogueDB.load_dir(EMPTY_DIR)
	assert_eq(empty.get_errors(), PackedStringArray(), "an empty dir is not an error")
	assert_eq(empty.list_ids(), PackedStringArray(), "and loads nothing")


func test_underscore_keys_are_comments_everywhere() -> void:
	var d: Dictionary = _base()
	d["_note"] = "dialogue comment"
	d["nodes"]["_todo"] = {"anything": "goes"}
	d["nodes"]["menu"]["_c"] = 1
	d["nodes"]["menu"]["choices"][0]["_c"] = 1
	d["nodes"]["one"]["next"] = [{"to": "menu", "_c": 1}]
	d["variants"] = [{"if": {"flag": "x"}, "start": "one", "_c": 1}]
	var db: DialogueDB = DialogueDB.from_data({"_provisional": true, "dialogues": [d]}, SRC)
	assert_eq(db.get_errors(), PackedStringArray())
	assert_true(db.has("bad"))


func test_pure_effect_and_branch_nodes_are_allowed() -> void:
	var d: Dictionary = {"id": "fx", "start": "branch", "nodes": {
		"branch": {"next": [{"if": {"flag": "x"}, "to": "mark"}, {"to": null}]},
		"mark": {"effects": [{"set_flag": "y"}]},
		"menu_only": {"choices": [{"text": "Ok", "next": null}], "cancel_next": "mark"},
	}}
	var db: DialogueDB = DialogueDB.from_data({"dialogues": [d]}, SRC)
	assert_eq(db.get_errors(), PackedStringArray())
	assert_true(db.has("fx"))


# --- File-level errors ---

func test_bad_json_file_loads_nothing_and_others_still_load() -> void:
	var db: DialogueDB = DialogueDB.load_files(PackedStringArray([BAD_JSON, VALID_DIR.path_join("20_second.json")]))
	_assert_error(db.get_errors(), [BAD_JSON, "invalid JSON"])
	assert_eq(db.get_errors().size(), 1, "one error for the file")
	assert_false(db.has("broken.one"))
	assert_eq(db.list_ids(), PackedStringArray(["fx.alpha"]), "the other file still loads")


func test_missing_dialogues_array_loads_nothing_from_that_file() -> void:
	var db: DialogueDB = DialogueDB.load_files(PackedStringArray([NO_DIALOGUES, VALID_DIR.path_join("20_second.json")]))
	_assert_error(db.get_errors(), [NO_DIALOGUES, "missing \"dialogues\" array"])
	assert_false(db.has("typo.one"))
	assert_eq(db.list_ids(), PackedStringArray(["fx.alpha"]))
	var not_object: DialogueDB = DialogueDB.from_data({"dialogues": "nope"}, SRC)
	_assert_error(not_object.get_errors(), [SRC, "missing \"dialogues\" array"])


func test_missing_file_is_an_error_naming_it() -> void:
	var missing: String = FIXTURES + "nope.json"
	var db: DialogueDB = DialogueDB.load_files(PackedStringArray([missing]))
	_assert_error(db.get_errors(), [missing, "file not found"])


func test_duplicate_id_across_files_keeps_the_first_in_sorted_order() -> void:
	var a: String = DUP_DIR.path_join("a.json")
	var b: String = DUP_DIR.path_join("b.json")
	var db: DialogueDB = DialogueDB.load_dir(DUP_DIR)
	assert_eq(db.get_errors().size(), 1, "exactly one error")
	_assert_error(db.get_errors(), [b, "dialogue 'dup.shared'", "duplicate id", a])
	assert_eq(db.list_ids(), PackedStringArray(["dup.a", "dup.b", "dup.shared"]), "the rest of both files load")
	assert_eq(db.get_source("dup.shared"), a, "a.json sorts first and wins")
	assert_eq(db.get_dialogue("dup.shared")["nodes"]["s"]["text"], "from a")
	# load_files takes the given order, which proves load_dir sorted the names.
	var reversed: DialogueDB = DialogueDB.load_files(PackedStringArray([b, a]))
	assert_eq(reversed.get_source("dup.shared"), b)
	_assert_error(reversed.get_errors(), [a, "dialogue 'dup.shared'", "duplicate id", b])


func test_duplicate_id_in_one_file_names_it() -> void:
	var db: DialogueDB = DialogueDB.from_data({"dialogues": [_good(), _good()]}, SRC)
	_assert_error(db.get_errors(), [SRC, "dialogue 'good'", "duplicate id, already loaded from " + SRC])
	assert_eq(db.list_ids(), PackedStringArray(["good"]))


# --- Per-dialogue errors (each skips "bad" whole, keeps "good") ---

func test_missing_or_invalid_id_names_the_list_index() -> void:
	_rejects("missing id", func(d: Dictionary) -> void: d.erase("id"), ["dialogues[0]", "missing \"id\""])
	_rejects("empty id", func(d: Dictionary) -> void: d["id"] = "  ", ["dialogues[0]", "id is empty"])
	_rejects("non-string id", func(d: Dictionary) -> void: d["id"] = 7, ["dialogues[0]", "id must be a string"])
	var db: DialogueDB = DialogueDB.from_data({"dialogues": [_good(), "text"]}, SRC)
	_assert_error(db.get_errors(), [SRC, "dialogues[1]", "is not an object"])
	assert_eq(db.list_ids(), PackedStringArray(["good"]))


func test_start_must_name_a_node() -> void:
	_rejects("missing start", func(d: Dictionary) -> void: d.erase("start"), ["dialogue 'bad'", "missing \"start\""])
	_rejects("dangling start", func(d: Dictionary) -> void: d["start"] = "nowhere",
		["dialogue 'bad'", "start \"nowhere\" is not a node"])
	_rejects("start at a comment key", _start_at_comment_key, ["dialogue 'bad'", "start \"_c\" is not a node"])
	_rejects("variant start dangling", func(d: Dictionary) -> void: d["variants"] = [{"if": {"flag": "x"}, "start": "nowhere"}],
		["dialogue 'bad' variant 0", "start \"nowhere\" is not a node"])
	_rejects("variant without start", func(d: Dictionary) -> void: d["variants"] = [{"if": {"flag": "x"}}],
		["dialogue 'bad' variant 0", "missing \"start\""])
	_rejects("variants not a list", func(d: Dictionary) -> void: d["variants"] = {"if": {"flag": "x"}},
		["dialogue 'bad'", "variants must be a list"])


func test_next_targets_must_name_nodes() -> void:
	_rejects("dangling next", func(d: Dictionary) -> void: d["nodes"]["one"]["next"] = "nowhere",
		["dialogue 'bad' node 'one'", "next \"nowhere\" is not a node"])
	_rejects("dangling to", func(d: Dictionary) -> void: d["nodes"]["one"]["next"] = [{"to": "nowhere"}],
		["dialogue 'bad' node 'one' next[0]", "to \"nowhere\" is not a node"])
	_rejects("next entry without to", func(d: Dictionary) -> void: d["nodes"]["one"]["next"] = [{"if": {"flag": "x"}}],
		["dialogue 'bad' node 'one' next[0]", "missing \"to\""])
	_rejects("empty next list", func(d: Dictionary) -> void: d["nodes"]["one"]["next"] = [],
		["dialogue 'bad' node 'one'", "next list is empty"])
	_rejects("next of a wrong type", func(d: Dictionary) -> void: d["nodes"]["one"]["next"] = 3,
		["dialogue 'bad' node 'one'", "next must be a node id, null or a list"])
	_rejects("dangling choice next", func(d: Dictionary) -> void: d["nodes"]["menu"]["choices"][0]["next"] = "nowhere",
		["dialogue 'bad' node 'menu' choice 0", "next \"nowhere\" is not a node"])
	_rejects("dangling cancel_next", func(d: Dictionary) -> void: d["nodes"]["menu"]["cancel_next"] = "nowhere",
		["dialogue 'bad' node 'menu'", "cancel_next \"nowhere\" is not a node"])
	_rejects("cancel_next on a line node", func(d: Dictionary) -> void: d["nodes"]["one"]["cancel_next"] = null,
		["dialogue 'bad' node 'one'", "cancel_next is only allowed on a node with choices"])


func test_node_shape_errors() -> void:
	_rejects("missing nodes", func(d: Dictionary) -> void: d.erase("nodes"), ["dialogue 'bad'", "missing \"nodes\""])
	_rejects("empty nodes", func(d: Dictionary) -> void: d["nodes"] = {"_only": "a comment"},
		["dialogue 'bad'", "nodes is empty"])
	_rejects("node not an object", func(d: Dictionary) -> void: d["nodes"]["one"] = "One.",
		["dialogue 'bad' node 'one'", "is not an object"])
	_rejects("choices and next", func(d: Dictionary) -> void: d["nodes"]["menu"]["next"] = "one",
		["dialogue 'bad' node 'menu'", "has both \"choices\" and \"next\""])
	_rejects("empty choices", func(d: Dictionary) -> void: d["nodes"]["menu"]["choices"] = [],
		["dialogue 'bad' node 'menu'", "choices is empty"])
	_rejects("choices not a list", func(d: Dictionary) -> void: d["nodes"]["menu"]["choices"] = {"text": "x"},
		["dialogue 'bad' node 'menu'", "choices must be a list"])
	_rejects("empty node", func(d: Dictionary) -> void: d["nodes"]["one"] = {"next": "menu"},
		["dialogue 'bad' node 'one'", "empty node"])
	_rejects("speaker not a string", func(d: Dictionary) -> void: d["nodes"]["one"]["speaker"] = 1,
		["dialogue 'bad' node 'one'", "speaker must be a string"])


func test_text_must_be_a_non_empty_string_or_list() -> void:
	_rejects("number text", func(d: Dictionary) -> void: d["nodes"]["one"]["text"] = 42,
		["dialogue 'bad' node 'one'", "text must be a string or a list of strings"])
	_rejects("empty text list", func(d: Dictionary) -> void: d["nodes"]["one"]["text"] = [],
		["dialogue 'bad' node 'one'", "text list is empty"])
	_rejects("non-string line", func(d: Dictionary) -> void: d["nodes"]["one"]["text"] = ["ok", 5],
		["dialogue 'bad' node 'one'", "text[1] must be a non-empty string"])
	_rejects("empty text", func(d: Dictionary) -> void: d["nodes"]["one"]["text"] = "",
		["dialogue 'bad' node 'one'", "text is empty"])


func test_choice_errors() -> void:
	_rejects("choice without text", func(d: Dictionary) -> void: d["nodes"]["menu"]["choices"][0].erase("text"),
		["dialogue 'bad' node 'menu' choice 0", "missing \"text\""])
	_rejects("choice with empty text", func(d: Dictionary) -> void: d["nodes"]["menu"]["choices"][1]["text"] = "",
		["dialogue 'bad' node 'menu' choice 1", "text must be a non-empty string"])
	_rejects("choice with list text", func(d: Dictionary) -> void: d["nodes"]["menu"]["choices"][1]["text"] = ["a"],
		["dialogue 'bad' node 'menu' choice 1", "text must be a non-empty string"])
	_rejects("choice without next", func(d: Dictionary) -> void: d["nodes"]["menu"]["choices"][1].erase("next"),
		["dialogue 'bad' node 'menu' choice 1", "missing \"next\""])
	_rejects("choice not an object", func(d: Dictionary) -> void: d["nodes"]["menu"]["choices"][1] = "Done",
		["dialogue 'bad' node 'menu' choice 1", "is not an object"])
	_rejects("once not a bool", func(d: Dictionary) -> void: d["nodes"]["menu"]["choices"][0]["once"] = 1,
		["dialogue 'bad' node 'menu' choice 0", "once must be true or false"])


func test_unknown_keys_are_errors_at_every_level() -> void:
	_rejects("dialogue typo", func(d: Dictionary) -> void: d["strat"] = "menu", ["dialogue 'bad'", "unknown key \"strat\""])
	_rejects("node typo", func(d: Dictionary) -> void: d["nodes"]["one"]["efects"] = [],
		["dialogue 'bad' node 'one'", "unknown key \"efects\""])
	_rejects("choice typo", func(d: Dictionary) -> void: d["nodes"]["menu"]["choices"][0]["iff"] = {"flag": "x"},
		["dialogue 'bad' node 'menu' choice 0", "unknown key \"iff\""])
	_rejects("variant typo", func(d: Dictionary) -> void: d["variants"] = [{"if": {"flag": "x"}, "start": "one", "to": "one"}],
		["dialogue 'bad' variant 0", "unknown key \"to\""])
	_rejects("next entry typo", func(d: Dictionary) -> void: d["nodes"]["one"]["next"] = [{"to": "menu", "when": {"flag": "x"}}],
		["dialogue 'bad' node 'one' next[0]", "unknown key \"when\""])


func test_invalid_conditions_and_effects_use_the_rules_validators() -> void:
	_rejects("unknown condition key", func(d: Dictionary) -> void: d["nodes"]["menu"]["choices"][0]["if"] = {"flg": "x"},
		["dialogue 'bad' node 'menu' choice 0", "if: unknown condition key \"flg\""])
	_rejects("bad stat name in condition", func(d: Dictionary) -> void: d["nodes"]["one"]["next"] = [{"if": {"stat": "hunger", "gte": 1}, "to": "menu"}],
		["dialogue 'bad' node 'one' next[0]", "if: stat \"hunger\" is not one of"])
	_rejects("two comparators in a variant", func(d: Dictionary) -> void: d["variants"] = [{"if": {"stat": "bond", "gte": 1, "lt": 5}, "start": "one"}],
		["dialogue 'bad' variant 0", "if: stat has more than one comparator"])
	_rejects("unknown effect key", func(d: Dictionary) -> void: d["nodes"]["one"]["effects"] = [{"give_treat": 1}],
		["dialogue 'bad' node 'one'", "effects[0]: unknown effect key \"give_treat\""])
	_rejects("bad stat name in effect", func(d: Dictionary) -> void: d["nodes"]["one"]["effects"] = [{"stats": {"hunger": 1}}],
		["dialogue 'bad' node 'one'", "effects[0]: stats \"hunger\" is not one of"])
	_rejects("bad choice effect", func(d: Dictionary) -> void: d["nodes"]["menu"]["choices"][1]["effects"] = [{"set_flag": "ok"}, {"set_flag": ""}],
		["dialogue 'bad' node 'menu' choice 1", "effects[1]: set_flag id is empty"])
	_rejects("effects not a list", func(d: Dictionary) -> void: d["nodes"]["one"]["effects"] = {"set_flag": "x"},
		["dialogue 'bad' node 'one'", "effects must be a list"])


func test_missing_conditions_are_errors() -> void:
	_rejects("empty choice if", func(d: Dictionary) -> void: d["nodes"]["menu"]["choices"][0]["if"] = {},
		["dialogue 'bad' node 'menu' choice 0", "if: condition is empty"])
	_rejects("null choice if", func(d: Dictionary) -> void: d["nodes"]["menu"]["choices"][0]["if"] = null,
		["dialogue 'bad' node 'menu' choice 0", "if: condition must be an object"])
	_rejects("variant without if", func(d: Dictionary) -> void: d["variants"] = [{"start": "one"}],
		["dialogue 'bad' variant 0", "missing \"if\" condition"])
	_rejects("empty next-entry if", func(d: Dictionary) -> void: d["nodes"]["one"]["next"] = [{"if": {}, "to": "menu"}],
		["dialogue 'bad' node 'one' next[0]", "if: condition is empty"])
	_rejects("empty nested condition", func(d: Dictionary) -> void: d["nodes"]["menu"]["choices"][0]["if"] = {"all": [{"flag": "x"}, {}]},
		["dialogue 'bad' node 'menu' choice 0", "if: all[1]: condition is empty"])


func test_one_error_skips_the_whole_dialogue_and_reports_every_problem() -> void:
	var bad: Dictionary = _base()
	bad["nodes"]["one"]["next"] = "nowhere"
	bad["nodes"]["menu"]["choices"][0].erase("text")
	var db: DialogueDB = DialogueDB.from_data({"dialogues": [_good(), bad, {"id": "later", "start": "a",
		"nodes": {"a": {"text": "Still here."}}}]}, SRC)
	assert_eq(db.get_errors().size(), 2, "both problems reported")
	assert_false(db.has("bad"), "never half-loaded")
	assert_eq(db.list_ids(), PackedStringArray(["good", "later"]), "dialogues before and after still load")


# --- Loop warning ---

func test_stats_on_a_loop_warns_but_still_loads() -> void:
	var looped: Dictionary = {"id": "loop", "start": "menu", "nodes": {
		"menu": {"text": "Pet {puppy}?", "choices": [
			{"text": "Pet", "next": "pet"},
			{"text": "Treat", "next": "menu", "effects": [{"stats": {"bond": 1}}]},
			{"text": "Stop", "next": null},
		]},
		"pet": {"text": "Good dog.", "effects": [{"stats": {"bond": 1}}], "next": [{"if": {"flag": "x"}, "to": "menu"}, {"to": null}]},
	}}
	var linear: Dictionary = {"id": "linear", "start": "a", "nodes": {
		"a": {"text": "Fed.", "effects": [{"stats": {"energy": 10}}], "next": "b"},
		"b": {"text": "Done."},
	}}
	var capture := WarningCapture.new()
	OS.add_logger(capture)
	var db: DialogueDB = DialogueDB.from_data({"dialogues": [looped, linear]}, SRC)
	OS.remove_logger(capture)
	assert_eq(db.get_errors(), PackedStringArray(), "a loop is a warning, not an error")
	assert_eq(db.list_ids(), PackedStringArray(["linear", "loop"]))
	var loop_warnings: Array[String] = capture.warnings.filter(func(w: String) -> bool: return w.contains("reached again"))
	assert_eq(loop_warnings.size(), 2, "one warning per looping stats node; got %s" % [capture.warnings])
	assert_true(loop_warnings.any(func(w: String) -> bool: return w.contains("dialogue 'loop' node 'menu'")))
	assert_true(loop_warnings.any(func(w: String) -> bool: return w.contains("dialogue 'loop' node 'pet'")))
	assert_false(loop_warnings.any(func(w: String) -> bool: return w.contains("'linear'")), "no warning without a loop")


# --- Queries and copies ---

func test_get_dialogue_returns_deep_copies() -> void:
	var data: Dictionary = {"dialogues": [_base()]}
	var db: DialogueDB = DialogueDB.from_data(data, SRC)
	data["dialogues"][0]["nodes"]["one"]["text"] = "changed in the source"
	var got: Dictionary = db.get_dialogue("bad")
	assert_eq(got, _base(), "the DB copied the source data")
	got["nodes"]["menu"]["choices"][0]["text"] = "changed by a caller"
	got["nodes"].erase("one")
	assert_eq(db.get_dialogue("bad"), _base(), "callers can't mutate the DB")
	var errors: PackedStringArray = db.get_errors()
	errors.append("x")
	assert_eq(db.get_errors(), PackedStringArray(), "get_errors returns a copy")


func test_queries_for_an_unknown_id() -> void:
	var db: DialogueDB = DialogueDB.from_data({"dialogues": [_good()]}, SRC)
	assert_true(db.has("good"))
	assert_false(db.has("nope"))
	assert_eq(db.get_dialogue("nope"), {})
	assert_eq(db.get_source("nope"), "")
	assert_eq(db.get_source("good"), SRC)


# --- Rules registry ---

func test_custom_condition_registered_before_loading_validates() -> void:
	var rules := DialogueRules.new()
	var validator := func(c: Dictionary) -> PackedStringArray:
		return PackedStringArray() if c["npc"] is String else PackedStringArray(["npc id must be a string"])
	assert_true(rules.register_condition("npc", func(_c: Dictionary, _s: Object) -> bool: return true, validator))
	var talk: Dictionary = {"id": "npc.talk", "start": "a", "nodes": {
		"a": {"text": "Hi.", "next": [{"if": {"npc": "emma"}, "to": "b"}, {"to": null}]},
		"b": {"text": "Emma waves."},
	}}
	var db: DialogueDB = DialogueDB.from_data({"dialogues": [talk]}, SRC, rules)
	assert_eq(db.get_errors(), PackedStringArray(), "the custom form validates")
	assert_true(db.has("npc.talk"))
	assert_true(db.get_rules() == rules, "the runner gets the same registry")
	assert_true(db.get_rules().evaluate({"npc": "emma"}, null), "and evaluates through it")

	var plain: DialogueDB = DialogueDB.from_data({"dialogues": [talk]}, SRC)
	_assert_error(plain.get_errors(), [SRC, "dialogue 'npc.talk' node 'a' next[0]", "unknown condition key \"npc\""],
		"unregistered key")
	assert_false(plain.has("npc.talk"))
	assert_true(plain.get_rules() != null and plain.get_rules() != rules, "a fresh registry by default")

	talk["nodes"]["a"]["next"][0]["if"] = {"npc": 5}
	var rejected: DialogueDB = DialogueDB.from_data({"dialogues": [talk]}, SRC, rules)
	_assert_error(rejected.get_errors(), [SRC, "dialogue 'npc.talk'", "npc: npc id must be a string"], "custom validator")

## Base class for headless tests run by tests/run_tests.gd.
## A test file is tests/**/test_*.gd that does `extends "res://tests/test_case.gd"` and defines
## `test_*` methods. Each method runs on a fresh instance. Failed assertions are recorded and
## the method keeps running. The runner reports every failure at the end.
## Autoloads (Events, GameState, ...) are in the tree and ready when tests run.
extends RefCounted

var failures: Array[String] = []


func assert_eq(actual: Variant, expected: Variant, msg: String = "") -> void:
	if not _same(actual, expected):
		_fail("expected %s, got %s" % [_fmt(expected), _fmt(actual)], msg)


func assert_true(value: Variant, msg: String = "") -> void:
	if value != true:
		_fail("expected true, got %s" % _fmt(value), msg)


func assert_false(value: Variant, msg: String = "") -> void:
	if value != false:
		_fail("expected false, got %s" % _fmt(value), msg)


## Passes if `item in container` (Array, Dictionary keys, String substring, ...).
func assert_has(container: Variant, item: Variant, msg: String = "") -> void:
	if not item in container:
		_fail("expected %s to contain %s" % [_fmt(container), _fmt(item)], msg)


# Strict equality: types must match too, so 1 != 1.0 and "a" != &"a".
func _same(a: Variant, b: Variant) -> bool:
	return typeof(a) == typeof(b) and a == b


func _fmt(value: Variant) -> String:
	if value is String or value is StringName:
		return "\"%s\"" % value
	if value is Object:
		return str(value)
	return var_to_str(value)


func _fail(expectation: String, msg: String) -> void:
	var where: String = ""
	var stack: Array = get_stack()
	# [0] _fail, [1] assert_*, [2] the test method. get_stack() is empty in release builds.
	if stack.size() > 2:
		where = "line %d: " % stack[2]["line"]
	failures.append(where + expectation + ("" if msg.is_empty() else " (%s)" % msg))

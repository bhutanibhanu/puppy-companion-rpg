## Dependency-free headless test runner (DECISIONS D-015).
##   godot --headless --path . -s tests/run_tests.gd [-- <path-substring> ...]
## Discovers tests/**/test_*.gd scripts that extend tests/test_case.gd, runs each `test_*`
## method on a fresh instance (files and methods sorted), prints PASS/FAIL per test, and
## exits 0 if everything passed, 1 otherwise. Optional user args after `--` keep only files
## whose res:// path contains one of them.
## A test also fails if a GDScript runtime error (SCRIPT ERROR) happens while it runs.
## push_error() alone does not fail a test, so tests can exercise error paths.
extends SceneTree

const TESTS_DIR: String = "res://tests"
const BASE_PATH: String = "res://tests/test_case.gd"


## Captures script runtime errors so a test that crashes midway is not counted as passed.
class ScriptErrorCapture extends Logger:
	var errors: Array[String] = []

	func _log_error(_function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_SCRIPT:
			errors.append("script error at %s:%d: %s" % [file, line, rationale if not rationale.is_empty() else code])


var _started: bool = false
var _passed: int = 0
var _failed: int = 0
var _failure_lines: Array[String] = []


func _process(_delta: float) -> bool:
	# Autoloads enter the tree and run _ready before the first frame, not before
	# _initialize, so tests start here.
	if not _started:
		_started = true
		_run()
	return false


func _run() -> void:
	# The headless root window is a 64x64 square, and the project's aspect "expand" (D-037) would
	# grow the view to 480x480 there. Tests are written against the 480x270 base view, so the
	# runner pins its own root to "keep". Expand itself is tested on SubViewports
	# (tests/core/test_display_fill.gd), and real play is unaffected.
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	await process_frame
	var filters: PackedStringArray = OS.get_cmdline_user_args()
	var files: PackedStringArray = []
	_collect(TESTS_DIR, files)
	files.sort()
	var base: GDScript = load(BASE_PATH)
	var capture := ScriptErrorCapture.new()
	OS.add_logger(capture)
	for path in files:
		if filters.is_empty() or _matches(path, filters):
			await _run_file(path, base, capture)
	OS.remove_logger(capture)

	print("")
	if not _failure_lines.is_empty():
		print("Failures:")
		for f in _failure_lines:
			print("  " + f)
	if _passed + _failed == 0:
		print("No tests ran.")
	print("%d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 and _passed > 0 else 1)


func _run_file(path: String, base: GDScript, capture: ScriptErrorCapture) -> void:
	if path == BASE_PATH:
		return
	var script: GDScript = load(path) as GDScript
	if script == null or not script.can_instantiate():
		_record_fail(path, "<load>", ["script failed to load or parse"])
		return
	if not _extends(script, base):
		_record_fail(path, "<load>", ["does not extend %s" % BASE_PATH])
		return
	var methods: PackedStringArray = []
	for m in script.get_script_method_list():
		var method_name: String = m["name"]
		if method_name.begins_with("test_") and not method_name in methods:
			methods.append(method_name)
	methods.sort()
	if methods.is_empty():
		_record_fail(path, "<load>", ["no test_* methods"])
		return
	for method_name in methods:
		capture.errors.clear()
		var test: Object = script.new()
		await test.call(method_name)
		var problems: Array[String] = []
		problems.append_array(test.get("failures"))
		problems.append_array(capture.errors)
		if problems.is_empty():
			_passed += 1
			print("PASS %s::%s" % [path, method_name])
		else:
			_record_fail(path, method_name, problems)


func _record_fail(path: String, method_name: String, problems: Array[String]) -> void:
	_failed += 1
	print("FAIL %s::%s" % [path, method_name])
	for p in problems:
		print("     " + p)
		_failure_lines.append("%s::%s: %s" % [path, method_name, p])


func _extends(script: Script, base: Script) -> bool:
	var s: Script = script.get_base_script()
	while s != null:
		if s == base:
			return true
		s = s.get_base_script()
	return false


func _matches(path: String, filters: PackedStringArray) -> bool:
	for f in filters:
		if path.contains(f):
			return true
	return false


func _collect(dir_path: String, out: PackedStringArray) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		push_error("run_tests: cannot open %s" % dir_path)
		return
	for sub in dir.get_directories():
		if not sub.begins_with("."):
			_collect(dir_path.path_join(sub), out)
	for file in dir.get_files():
		if file.begins_with("test_") and file.ends_with(".gd"):
			out.append(dir_path.path_join(file))

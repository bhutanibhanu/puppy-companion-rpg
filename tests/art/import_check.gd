## Pre-check for imported art (art lane, D-055).
## A fresh clone has the source PNG/TTF and the committed `.import` file, but not `.godot/imported/`.
## Loading such a resource fails deep inside the engine with an unclear error. Tests call this first,
## so a missing import produces one message that names the files and the procedure document.
## Use: `const ImportCheck := preload("res://tests/art/import_check.gd")`.
extends RefCounted

const PROCEDURE_DOC: String = "docs/lanes/art.md"
const IMPORT_COMMAND: String = "godot --headless --path . --import"


## True when `<res_path>.import` exists and the imported file it points at exists.
static func is_imported(res_path: String) -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(res_path + ".import") != OK:
		return false
	var dest: Variant = cfg.get_value("remap", "path", "")
	return dest is String and not (dest as String).is_empty() and FileAccess.file_exists(dest as String)


## The subset of `res_paths` that is not imported yet, in input order.
static func missing_imports(res_paths: Array) -> Array[String]:
	var missing: Array[String] = []
	for p in res_paths:
		if not is_imported(p as String):
			missing.append(p as String)
	return missing


## One message for the whole set: which files, and where the fix is written down.
static func message(missing: Array) -> String:
	return "art not imported yet: %s. Run `%s` once in this checkout (see %s)." % [
		", ".join(missing), IMPORT_COMMAND, PROCEDURE_DOC]

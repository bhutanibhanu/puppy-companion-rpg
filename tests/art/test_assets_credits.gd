## Every art file under assets/ is credited, and every file CREDITS.md names exists (art-pass-1 T6,
## spec 05, AC-12). Pure file checks: needs no import step.
## Excluded from the "every file is credited" direction: assets/audio/ (its own lane), the
## generated placeholder_tiles.png (world's, D-022), and the `.import` / `.uid` files Godot writes.
extends "res://tests/test_case.gd"

const ASSETS_DIR: String = "res://assets"
const CREDITS_FILE: String = "res://CREDITS.md"
const EXCLUDED_DIRS: Array[String] = ["audio"]
const EXCLUDED_FILES: Array[String] = ["assets/tiles/placeholder_tiles.png"]
const SKIPPED_SUFFIXES: Array[String] = [".import", ".uid"]
## A repo-relative path named in the credits text: `assets/<dirs>/<name>.<ext>`.
const PATH_PATTERN: String = "assets/[A-Za-z0-9_/\\-]+\\.[A-Za-z0-9]+"


func test_every_file_under_assets_is_credited() -> void:
	var credited: Dictionary = _credited_paths()
	var files: Array[String] = _asset_files()
	assert_true(files.size() > 0, "assets/ holds files")
	for rel in files:
		assert_true(credited.has(rel), "CREDITS.md does not name %s (add a row: asset, author, source, licence, version, files, changes)" % rel)


func test_every_file_named_in_credits_exists() -> void:
	for rel: String in _credited_paths():
		assert_true(FileAccess.file_exists("res://" + rel), "CREDITS.md names %s but the file does not exist" % rel)


func test_the_scan_sees_the_files_this_pr_imports() -> void:
	var files: Array[String] = _asset_files()
	for rel in ["assets/proof/roguelikeSheet_transparent.png", "assets/tiles/roguelike_home.png",
			"assets/props/prop_draft_dog_bed.png"]:
		assert_has(files, rel)
	for rel in EXCLUDED_FILES:
		assert_false(rel in files, rel + " is excluded")
	for rel in files:
		assert_false(rel.begins_with("assets/audio/"), rel)
		assert_false(rel.ends_with(".import") or rel.ends_with(".uid"), rel)


func test_credits_rows_give_the_required_columns() -> void:
	var text: String = FileAccess.get_file_as_string(CREDITS_FILE)
	assert_false(text.is_empty(), "CREDITS.md readable")
	for column in ["Asset", "Author", "Source", "Licence", "Version", "Files", "Changes", "Credited in game"]:
		assert_has(text, "| " + column, "column " + column)
	# Baked grades are modifications of CC0 art and must be said so.
	assert_has(text, "modification of CC0 art")
	assert_has(text, "Colour grade baked in")


## Path (without "res://") -> true, for every file path CREDITS.md names.
func _credited_paths() -> Dictionary:
	var text: String = FileAccess.get_file_as_string(CREDITS_FILE)
	var regex := RegEx.new()
	assert_eq(regex.compile(PATH_PATTERN), OK)
	var out: Dictionary = {}
	for m in regex.search_all(text):
		out[m.get_string()] = true
	return out


## Repo-relative paths of every credited-kind file under assets/ (sorted).
func _asset_files() -> Array[String]:
	var out: Array[String] = []
	_collect(ASSETS_DIR, out)
	out.sort()
	return out


func _collect(dir_path: String, out: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for name in dir.get_files():
		var rel: String = dir_path.path_join(name).trim_prefix("res://")
		if _skipped(name) or rel in EXCLUDED_FILES:
			continue
		out.append(rel)
	for sub in dir.get_directories():
		if dir_path == ASSETS_DIR and sub in EXCLUDED_DIRS:
			continue
		_collect(dir_path.path_join(sub), out)


func _skipped(file_name: String) -> bool:
	for suffix in SKIPPED_SUFFIXES:
		if file_name.ends_with(suffix):
			return true
	return false

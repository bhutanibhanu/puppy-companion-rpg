## Every audio file is credited, every audio row names a file that exists, and the Credits panel text
## names each audio author (audio-m1 T2, AC-12). Pure file checks: needs no import step. Art's
## tests/art/test_assets_credits.gd skips assets/audio/ for the "every file is credited" direction, so
## this lane adds it.
extends "res://tests/test_case.gd"

const AUDIO_DIR: String = "res://assets/audio"
const CREDITS_FILE: String = "res://CREDITS.md"
const CREDITS_TEXT: String = "res://assets/credits/credits.txt"
const EXPECTED_FILE_COUNT: int = 15


func _audio_files() -> Array[String]:
	var out: Array[String] = []
	_collect(AUDIO_DIR, out)
	out.sort()
	return out


func _collect(dir_path: String, out: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for file_name: String in dir.get_files():
		if file_name.ends_with(".import") or file_name.ends_with(".uid"):
			continue
		out.append(dir_path.path_join(file_name).trim_prefix("res://"))
	for sub: String in dir.get_directories():
		_collect(dir_path.path_join(sub), out)


## Table rows of CREDITS.md that name a file under assets/audio/: {asset, author, licence, files, changes, line}.
func _audio_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for line: String in FileAccess.get_file_as_string(CREDITS_FILE).split("\n"):
		if not line.begins_with("|") or not "assets/audio/" in line:
			continue
		var cells: PackedStringArray = line.split("|")
		# A leading and a trailing empty cell around the 8 columns.
		if cells.size() != 10:
			rows.append({"bad": line})
			continue
		rows.append({
			"asset": cells[1].strip_edges(), "author": cells[2].strip_edges(), "licence": cells[4].strip_edges(),
			"files": cells[6].strip_edges(), "changes": cells[7].strip_edges(), "line": line,
		})
	return rows


func test_the_audio_folder_holds_the_expected_files() -> void:
	var files: Array[String] = _audio_files()
	assert_eq(files.size(), EXPECTED_FILE_COUNT)
	for rel: String in files:
		assert_true(rel.ends_with(".ogg"), "only .ogg files under assets/audio/: " + rel)


func test_every_audio_file_has_a_credits_row() -> void:
	var text: String = FileAccess.get_file_as_string(CREDITS_FILE)
	for rel: String in _audio_files():
		assert_has(text, "`" + rel + "`", "CREDITS.md has no row for " + rel)


func test_every_audio_row_names_one_existing_file_and_is_well_formed() -> void:
	var rows: Array[Dictionary] = _audio_rows()
	assert_eq(rows.size(), EXPECTED_FILE_COUNT)
	var seen: Dictionary = {}
	for r: Dictionary in rows:
		assert_false(r.has("bad"), "a row with 8 cells: " + str(r.get("bad", "")))
		if r.has("bad"):
			continue
		var files_cell: String = r["files"]
		var path: String = files_cell.replace("`", "").strip_edges()
		assert_true(FileAccess.file_exists("res://" + path), "the file exists: " + path)
		assert_false(seen.has(path), "one row per file: " + path)
		seen[path] = true
		assert_true(str(r["licence"]).begins_with("CC0"), "an audio row is CC0: " + path)
		assert_has(r["changes"], "unmodified", "a row says the file is unmodified: " + path)
		assert_false(str(r["author"]).is_empty(), "an author: " + path)


func test_the_credits_panel_text_names_every_audio_author_and_source() -> void:
	var text: String = FileAccess.get_file_as_string(CREDITS_TEXT)
	assert_false(text.is_empty(), "credits.txt readable")
	for r: Dictionary in _audio_rows():
		if r.has("bad"):
			continue
		var author: String = str(r["author"]).get_slice(" ", 0).strip_edges()
		assert_has(text, author, "credits.txt names " + author)
	for needle: String in ["MintoDog", "Kenney", "Cozy Puzzle In-Game 3", "Cozy Puzzle In-Game 1", "Interface Sounds", "Impact Sounds",
			"https://opengameart.org/content/cozy-puzzle-in-game-3", "https://opengameart.org/content/cozy-puzzle-in-game-1",
			"https://kenney.nl/assets/interface-sounds", "https://kenney.nl/assets/impact-sounds"]:
		assert_has(text, needle, "credits.txt names " + needle)


func test_the_audio_files_were_added_without_a_cc_by_group() -> void:
	# Every audio row is CC0, so the Credits panel keeps exactly one CC BY group (Frakassets, art's).
	for r: Dictionary in _audio_rows():
		if r.has("bad"):
			continue
		assert_false("CC BY" in str(r["licence"]), "no CC BY audio: " + str(r["files"]))

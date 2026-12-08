## Guards export_presets.cfg (exports-e1, design E-5 and E-6): the two development presets exist, the Web preset is single-threaded,
## every file type the game reads at runtime is covered by the include filter, the dev-only folders are excluded, nothing
## points into an excluded folder, and no credential-like option holds a value.
## A broken preset, an uncovered data file type or a pasted credential must fail here, not in a build.
extends "res://tests/test_case.gd"

const PRESETS_PATH: String = "res://export_presets.cfg"
const GITIGNORE_PATH: String = "res://.gitignore"

## Extensions Godot packs by itself (resources, import data, scripts), plus two marker files that are never read. Any OTHER extension
## found under data/ or assets/ is a file the game would read as plain data, so it must match the include filter. `json` is deliberately
## NOT in this list: it is packed today because Godot treats it as a resource (measured, T4), and requiring the pattern guards against
## that changing. `csv` is not in it either: the raw file is not packed (only the converted `.translation`, measured), so a raw CSV
## the game opens needs a pattern.
const SELF_PACKED_EXTENSIONS: PackedStringArray = [
	"png", "jpg", "jpeg", "webp", "svg", "tscn", "tres", "res", "gd", "uid", "import", "remap",
	"ttf", "otf", "woff", "woff2", "ogg", "wav", "mp3", "gdshader", "gdignore", "gitkeep",
]

## Plain-data types the game reads with FileAccess. A file of one of these types must never be dropped by the exclude filter.
const PLAIN_DATA_EXTENSIONS: PackedStringArray = ["json", "txt", "csv", "cfg", "dat", "ini", "xml", "yaml", "yml"]

const EXPORT_CHECK_PATH: String = "res://docs/workflow/export-check.sh"

const DEV_ONLY_FOLDERS: PackedStringArray = ["tests/*", "docs/*", "tools/*", "builds/*"]

## Option keys that hold credentials or identities. Each must be empty, false or 0 in the committed file.
const CREDENTIAL_WORDS: PackedStringArray = [
	"password", "secret", "token", "api_key", "api_uuid", "private_key", "identity", "team_id", "certificate",
	"provisioning_profile", "apple_id_name", "key_id", "encryption_key",
]


func _load() -> ConfigFile:
	var cfg := ConfigFile.new()
	var err: int = cfg.load(PRESETS_PATH)
	assert_eq(err, OK, "export_presets.cfg loads (error code)")
	return cfg


## Sections named preset.<n> (not their .options), in numeric order.
func _preset_sections(cfg: ConfigFile) -> PackedStringArray:
	var out: PackedStringArray = []
	for section: String in cfg.get_sections():
		if section.begins_with("preset.") and not section.ends_with(".options"):
			out.append(section)
	return out


func _filter_patterns(text: String) -> PackedStringArray:
	var out: PackedStringArray = []
	for part: String in text.split(","):
		var pattern: String = part.strip_edges()
		if pattern != "":
			out.append(pattern)
	return out


## Export filters are globs over the res:// path.
func _matches_any(path: String, patterns: PackedStringArray) -> bool:
	for pattern: String in patterns:
		if path.matchn(pattern) or ("res://" + path.trim_prefix("res://")).matchn(pattern):
			return true
	return false


func _files_under(dir_path: String, out: PackedStringArray) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	for sub: String in dir.get_directories():
		_files_under(dir_path.path_join(sub), out)
	for file: String in dir.get_files():
		out.append(dir_path.path_join(file))


func test_exactly_the_two_development_presets_exist_in_order() -> void:
	var cfg: ConfigFile = _load()
	assert_eq(Array(_preset_sections(cfg)), ["preset.0", "preset.1"], "preset sections")
	assert_eq(cfg.get_value("preset.0", "name"), "macOS", "preset 0 name")
	assert_eq(cfg.get_value("preset.0", "platform"), "macOS", "preset 0 platform")
	assert_eq(cfg.get_value("preset.1", "name"), "Web", "preset 1 name")
	assert_eq(cfg.get_value("preset.1", "platform"), "Web", "preset 1 platform")


func test_export_paths_are_relative_and_under_builds() -> void:
	var cfg: ConfigFile = _load()
	assert_eq(cfg.get_value("preset.0", "export_path"), "builds/macos/PuppyCompanionRPG-dev.zip", "macOS export path")
	assert_eq(cfg.get_value("preset.1", "export_path"), "builds/web/index.html", "Web export path")
	for section: String in _preset_sections(cfg):
		var path: String = cfg.get_value(section, "export_path", "")
		assert_true(path.begins_with("builds/"), "%s export_path stays under builds/ (is '%s')" % [section, path])
		assert_false(path.is_absolute_path(), "%s export_path is relative" % section)


func test_web_preset_is_single_threaded_without_hosting_headers() -> void:
	var cfg: ConfigFile = _load()
	assert_eq(cfg.get_value("preset.1.options", "variant/thread_support"), false, "variant/thread_support")
	assert_eq(cfg.get_value("preset.1.options", "variant/extensions_support"), false, "variant/extensions_support")
	assert_eq(cfg.get_value("preset.1.options", "progressive_web_app/enabled"), false, "progressive_web_app/enabled")


func test_macos_preset_is_an_unsigned_unnotarized_development_build() -> void:
	var cfg: ConfigFile = _load()
	assert_eq(cfg.get_value("preset.0.options", "codesign/codesign"), 0, "codesign/codesign (0 = disabled)")
	assert_eq(cfg.get_value("preset.0.options", "notarization/notarization"), 0, "notarization/notarization (0 = disabled)")
	assert_eq(cfg.get_value("preset.0.options", "binary_format/architecture"), "universal", "architecture")
	assert_eq(cfg.get_value("preset.0.options", "application/bundle_identifier"), "com.example.puppycompanion", "placeholder bundle id (OQ-D40)")


## An arm64 or universal macOS export is refused unless the project imports ETC2/ASTC (found in T2). The setting is the one
## approved change to project.godot; if it disappears the macOS export breaks on Apple Silicon.
func test_project_allows_arm64_macos_export() -> void:
	assert_eq(ProjectSettings.get_setting("rendering/textures/vram_compression/import_etc2_astc"), true, "import_etc2_astc")


func test_dev_only_folders_are_excluded_in_every_preset() -> void:
	var cfg: ConfigFile = _load()
	for section: String in _preset_sections(cfg):
		var patterns: PackedStringArray = _filter_patterns(cfg.get_value(section, "exclude_filter", ""))
		for folder: String in DEV_ONLY_FOLDERS:
			assert_true(patterns.has(folder), "%s exclude_filter lists '%s'" % [section, folder])
		assert_eq(cfg.get_value(section, "export_filter"), "all_resources", "%s export_filter" % section)


func test_include_filter_covers_every_plain_data_file_the_game_ships() -> void:
	var cfg: ConfigFile = _load()
	var files: PackedStringArray = []
	_files_under("res://data", files)
	_files_under("res://assets", files)
	assert_true(files.size() > 0, "found files under data/ and assets/")
	for section: String in _preset_sections(cfg):
		var patterns: PackedStringArray = _filter_patterns(cfg.get_value(section, "include_filter", ""))
		assert_true(patterns.size() > 0, "%s include_filter is not empty" % section)
		for path: String in files:
			var ext: String = path.get_extension().to_lower()
			if SELF_PACKED_EXTENSIONS.has(ext):
				continue
			var excluded: bool = _matches_any(path, _filter_patterns(cfg.get_value(section, "exclude_filter", "")))
			# A documentation-like file the exclude filter drops (for example a .md) is fine; a plain-data file it drops is not.
			if excluded and not PLAIN_DATA_EXTENSIONS.has(ext):
				continue
			assert_false(excluded, "%s exclude_filter drops %s, a plain-data file the game may read" % [section, path])
			assert_true(_matches_any(path, patterns), "%s include_filter covers %s (extension '.%s' is not packed by Godot itself; add a pattern)" % [section, path, ext])


## The probe's own pattern check, on a known text path: `*.txt` must match the credits file art PR #12 adds.
func test_include_patterns_match_the_credits_text_and_data_json() -> void:
	var cfg: ConfigFile = _load()
	for section: String in _preset_sections(cfg):
		var patterns: PackedStringArray = _filter_patterns(cfg.get_value(section, "include_filter", ""))
		assert_true(_matches_any("res://assets/credits/credits.txt", patterns), "%s include_filter matches assets/credits/credits.txt" % section)
		assert_true(_matches_any("res://data/scenes.json", patterns), "%s include_filter matches data/scenes.json" % section)
		assert_false(_matches_any("res://tests/core/test_export_presets.gd", patterns), "%s include_filter does not pull in tests/" % section)


func test_no_shipped_file_points_into_an_excluded_folder() -> void:
	var files: PackedStringArray = []
	for top: String in ["scripts", "scenes", "data", "assets"]:
		_files_under("res://" + top, files)
	var checked: int = 0
	for path: String in files:
		if not (path.get_extension() in ["gd", "tscn", "tres", "json", "txt", "cfg"]):
			continue
		checked += 1
		var text: String = FileAccess.get_file_as_string(path)
		for line: String in text.split("\n"):
			if line.strip_edges().begins_with("#"):
				continue
			for folder: String in ["res://tests/", "res://docs/", "res://tools/", "res://builds/"]:
				assert_false(line.contains(folder), "%s refers to '%s', which the export excludes: %s" % [path, folder, line.strip_edges()])
	assert_true(checked > 50, "scanned a realistic number of files (%d), so the scan really ran" % checked)


func test_no_credential_like_option_holds_a_value() -> void:
	var cfg: ConfigFile = _load()
	var checked: int = 0
	for section: String in cfg.get_sections():
		for key: String in cfg.get_section_keys(section):
			var lowered: String = key.to_lower()
			var sensitive: bool = false
			for word: String in CREDENTIAL_WORDS:
				if lowered.contains(word):
					sensitive = true
					break
			if not sensitive:
				continue
			checked += 1
			var value: Variant = cfg.get_value(section, key)
			var empty: bool = (value is String and value == "") or (value is bool and value == false) or (value is int and value == 0)
			# The message names the key only; a value that is present must never be printed.
			assert_true(empty, "%s %s holds a value; credentials must never be committed" % [section, key])
	assert_true(checked >= 8, "found the credential-like keys to check (%d)" % checked)


func test_credentials_files_are_absent_and_builds_are_ignored_but_gdignored() -> void:
	assert_false(FileAccess.file_exists("res://export_credentials.cfg"), "no export_credentials.cfg in the project")
	assert_true(FileAccess.file_exists("res://builds/.gdignore"), "builds/.gdignore exists (keeps exports from being imported)")
	var ignore: String = FileAccess.get_file_as_string(GITIGNORE_PATH)
	var lines: PackedStringArray = ignore.split("\n")
	assert_true(lines.has("builds/*"), ".gitignore ignores builds/*")
	assert_true(lines.has("!builds/.gdignore"), ".gitignore keeps builds/.gdignore")
	assert_true(lines.has("export_credentials.cfg"), ".gitignore ignores export_credentials.cfg")


## export-check.sh runs the suite in explicit groups (E-9). A tests/<dir>/ with test files that is in no group would silently never run in the
## chain (the script fails on it, but only after a 3-minute run), so this pins the two lists together here, early.
func test_every_test_directory_is_in_exactly_one_export_check_suite_group() -> void:
	var script: String = FileAccess.get_file_as_string(EXPORT_CHECK_PATH)
	assert_true(script != "", "export-check.sh is readable")
	var start: int = script.find("GROUPS_LIST=(")
	var end: int = script.find("\n)", start)
	assert_true(start >= 0 and end > start, "found the GROUPS_LIST block in export-check.sh")
	var block: String = script.substr(start, end - start)
	var regex := RegEx.new()
	regex.compile("tests/[A-Za-z0-9_]+/")
	var counts: Dictionary = {}
	for hit: RegExMatch in regex.search_all(block):
		var dir_name: String = hit.get_string()
		counts[dir_name] = int(counts.get(dir_name, 0)) + 1
	var dirs: PackedStringArray = DirAccess.get_directories_at("res://tests")
	var with_tests: int = 0
	for dir_name: String in dirs:
		var files: PackedStringArray = []
		_files_under("res://tests/" + dir_name, files)
		var has_tests: bool = false
		for file: String in files:
			if file.get_file().begins_with("test_") and file.get_extension() == "gd":
				has_tests = true
				break
		if not has_tests:
			continue
		with_tests += 1
		var key: String = "tests/%s/" % dir_name
		assert_eq(int(counts.get(key, 0)), 1, "%s is in exactly one suite group of export-check.sh" % key)
	assert_true(with_tests >= 7, "found the test directories (%d)" % with_tests)
	for key: String in counts:
		assert_true(DirAccess.dir_exists_absolute("res://" + key.trim_suffix("/")), "suite group entry %s exists" % key)

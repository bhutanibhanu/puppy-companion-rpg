extends SceneTree
## Export probe (exports-e1, design E-8 layer 1): checks what an exported pack really contains.
##
## NOT SHIPPED: `export_presets.cfg` excludes `docs/*`, so this file is never in a pack. It is run by
## `docs/workflow/export-check.sh`, from an EMPTY directory, against the pack only:
##
##   cd <empty dir> && Godot --headless --main-pack <game.pck> -s <repo>/docs/workflow/export_probe.gd -- [options]
##
## With `--main-pack` and no `--path`, `res://` is the pack and nothing else, so the loaders below read
## only packaged files. Without `--main-pack` (`--path <repo>`) the same probe reads the source tree, and
## the two outputs can be diffed (the `LOADER` and `COUNT` lines must match; `FILE` lines differ only by
## the files the export excludes or remaps).
##
## Options (after `--`):
##   --require-present=res://a,res://b   each must exist (a file, an imported resource or a folder), else FAIL
##   --require-absent=res://a,res://b    each must NOT exist, else FAIL (used for the no-source-fallback proof)
##   --expect-pack=<file>                the run must be pack-only and <file> must exist, else FAIL (no source fallback)
##   --list=data,assets                  top folders of res:// to list file by file (default data,assets)
##
## Output: one `KEY ...` line per fact on stdout. Last line: `PROBE OK` or `PROBE FAIL: <reason>`.
## Exit code 0 only on `PROBE OK`. Never writes anywhere. No `class_name` (D-017).

const ContentDB := preload("res://scripts/core/content_db.gd")
const DialogueDB := preload("res://scripts/dialogue/dialogue_db.gd")
const NpcDB := preload("res://scripts/npc/npc_db.gd")
const EncounterDB := preload("res://scripts/encounter/encounter_db.gd")
const NeedsData := preload("res://scripts/puppy/needs_data.gd")
const BehaviorData := preload("res://scripts/puppy/behavior_data.gd")
const AsciiMap := preload("res://scripts/world/ascii_map.gd")
const AudioCatalog := preload("res://scripts/audio/audio_catalog.gd")

## SceneRouter reads the GameState autoload, so it cannot be preloaded at compile time here; it is loaded in _load_scenes.
const ROUTER_PATH: String = "res://scripts/core/scene_router.gd"
const STAGES: PackedStringArray = ["mode", "presence", "files", "loaders", "scenes", "art", "audio"]

var _fails: PackedStringArray = []
var _stages_done: PackedStringArray = []


func _initialize() -> void:
	var opts: Dictionary = _parse_options(OS.get_cmdline_user_args())
	_print_mode(opts)
	_stages_done.append("mode")
	_check_presence(opts)
	_stages_done.append("presence")
	_list_files(opts)
	_stages_done.append("files")
	_run_loaders()
	_stages_done.append("loaders")
	_load_scenes()
	_stages_done.append("scenes")
	await _check_art()
	_stages_done.append("art")
	_check_audio()
	_stages_done.append("audio")
	# A script error inside a stage does not stop the run, so OK also requires every stage to have finished.
	for stage: String in STAGES:
		if not _stages_done.has(stage):
			_fail("stage did not finish: " + stage)
	for reason: String in _fails:
		print("FAIL ", reason)
	if _fails.is_empty():
		print("PROBE OK")
		quit(0)
	else:
		print("PROBE FAIL: ", "; ".join(_fails))
		quit(1)


## `MODE pack` only when `res://` has no folder behind it: the root is empty and `res://project.godot` does not
## exist (a pack carries `project.binary`, never `project.godot`). Anything else is `MODE source`.
## `--expect-pack=<file>` makes a source-mode run a FAILURE, and the pack file must exist: that is the
## no-source-fallback guard (the run is started from an empty directory, so a source tree cannot be reached).
func _print_mode(opts: Dictionary) -> void:
	var root: String = ProjectSettings.globalize_path("res://")
	var has_project_file: bool = FileAccess.file_exists("res://project.godot")
	var mode: String = "pack" if (root == "" and not has_project_file) else "source"
	print("MODE ", mode)
	print("ROOT ", root)
	print("RES_PROJECT_GODOT ", has_project_file)
	print("CWD ", OS.get_environment("PWD"))
	print("PROJECT_NAME ", ProjectSettings.get_setting("application/config/name", "<unset>"))
	var expected_pack: String = opts.get("expect_pack", "")
	if expected_pack != "":
		print("EXPECT_PACK ", expected_pack)
		if not FileAccess.file_exists(expected_pack):
			_fail("the expected pack file does not exist: " + expected_pack)
		if mode != "pack":
			_fail("expected to run from a pack, but res:// is a source folder (" + root + ")")


## Files that exist in the source tree and must never be readable from a pack (the exclude filter drops docs/ and
## tests/, and `project.godot` is replaced by `project.binary`). With `--expect-pack` they are always checked, so a run
## that quietly reads the source tree fails even if the caller forgot `--require-absent`.
const SOURCE_ONLY_MARKERS: PackedStringArray = [
	"res://project.godot",
	"res://docs/workflow/export_probe.gd",
	"res://tests/run_tests.gd",
	"res://tests/test_case.gd",
]


func _check_presence(opts: Dictionary) -> void:
	if opts.has("expect_pack"):
		var absent: PackedStringArray = opts.get("absent", PackedStringArray())
		for marker: String in SOURCE_ONLY_MARKERS:
			if not absent.has(marker):
				absent.append(marker)
		opts["absent"] = absent
	for path: String in opts.get("present", PackedStringArray()):
		var raw: bool = FileAccess.file_exists(path)
		var imported: bool = ResourceLoader.exists(path)
		var folder: bool = DirAccess.dir_exists_absolute(path)
		var ok: bool = raw or imported or folder
		print("PRESENT ", path, " ", ok, " raw=", raw, " resource=", imported, " folder=", folder)
		if not ok:
			_fail("required file missing: " + path)
	for path: String in opts.get("absent", PackedStringArray()):
		var there: bool = FileAccess.file_exists(path) or ResourceLoader.exists(path) or DirAccess.dir_exists_absolute(path)
		print("ABSENT ", path, " ", not there)
		if there:
			_fail("file that must be absent is readable (source fallback?): " + path)


## One `FILE <path> <bytes>` line per file under each listed top folder, plus `EXT <ext> <count>`.
func _list_files(opts: Dictionary) -> void:
	var by_ext: Dictionary = {}
	var total: int = 0
	for top: String in opts.get("list", PackedStringArray(["data", "assets"])):
		var files: PackedStringArray = []
		_walk("res://" + top, files)
		files.sort()
		for path: String in files:
			var f: FileAccess = FileAccess.open(path, FileAccess.READ)
			var size: int = f.get_length() if f != null else -1
			print("FILE ", path, " ", size)
			# Plain data the game reads with FileAccess (json, txt) also gets a SHA-256, so a pack can be compared with the source byte for byte.
			if path.get_extension() in ["json", "txt"]:
				print("SHA256 ", path, " ", FileAccess.get_sha256(path))
			total += 1
			var ext: String = path.get_extension()
			by_ext[ext] = int(by_ext.get(ext, 0)) + 1
	var exts: Array = by_ext.keys()
	exts.sort()
	for ext: String in exts:
		print("EXT ", ext, " ", by_ext[ext])
	print("COUNT files ", total)
	_list_top()


## Every top-level folder of res:// with its recursive file count, and every top-level file. Shows at a glance
## whether tests/, docs/, tools/ or builds/ made it into the pack (the exclude filter must keep them out).
func _list_top() -> void:
	var root: DirAccess = DirAccess.open("res://")
	if root == null:
		print("NOTE cannot open res://")
		return
	var dirs: PackedStringArray = root.get_directories()
	dirs.sort()
	for name: String in dirs:
		var files: PackedStringArray = []
		_walk("res://" + name, files)
		print("TOPDIR ", name, " ", files.size())
	var top_files: PackedStringArray = root.get_files()
	top_files.sort()
	for name: String in top_files:
		print("TOPFILE ", name)


func _walk(dir_path: String, out: PackedStringArray) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		print("NOTE cannot open folder ", dir_path)
		return
	for sub: String in dir.get_directories():
		_walk(dir_path.path_join(sub), out)
	for file: String in dir.get_files():
		out.append(dir_path.path_join(file))


func _run_loaders() -> void:
	var content: ContentDB = ContentDB.load_default()
	_report("content_db", content.get_errors(), {
		"breeds": content.list_breeds().size(),
		"temperaments": content.list_temperaments().size(),
		"presets": content.list_presets().size(),
	})
	# The two FOLDER loaders (DirAccess over res://data/dialogue/ and res://data/npcs/).
	var dialogue: DialogueDB = DialogueDB.load_default()
	_report("dialogue_db", dialogue.get_errors(), {"ids": dialogue.list_ids().size()})
	var npcs: NpcDB = NpcDB.load_default()
	_report("npc_db", npcs.get_errors(), {"ids": npcs.list_ids().size()})
	var encounter: EncounterDB = EncounterDB.load_default()
	_report("encounter_db", encounter.get_errors(), {})
	var needs: NeedsData = NeedsData.load_default()
	_report("needs_data", PackedStringArray(needs.get_errors()), {})
	var behavior: BehaviorData = BehaviorData.load_default()
	_report("behavior_data", PackedStringArray(behavior.get_errors()), {})
	if dialogue.list_ids().is_empty():
		_fail("dialogue_db loaded zero ids")
	if npcs.list_ids().is_empty():
		_fail("npc_db loaded zero ids")


## The scene registry, then every scene file and map it names.
func _load_scenes() -> void:
	var router_script: GDScript = load(ROUTER_PATH)
	if router_script == null:
		_fail("cannot load " + ROUTER_PATH)
		return
	var router: Node = router_script.new()
	var ok: bool = router.load_registry()
	_report("scene_registry", router.get_errors(), {"scenes": router.get_scene_ids().size(), "loaded": 1 if ok else 0})
	if not ok:
		_fail("scene registry did not load")
	for scene_id: String in router.get_scene_ids():
		var path: String = router.get_scene_path(scene_id)
		var packed: Resource = load(path)
		print("SCENE ", scene_id, " ", path, " ", packed != null)
		if packed == null:
			_fail("scene did not load: " + path)
	for map_path: String in ["res://data/maps/house.json", "res://data/maps/neighborhood.json"]:
		var map: AsciiMap = AsciiMap.load_file(map_path)
		_report("map " + map_path.get_file(), map.get_errors(), {"markers": map.get_markers().size()})
	router.free()


## The real art, loaded from where the probe runs (the pack, in pack mode): every PNG as a Texture2D with a size, the Monogram font as a
## font that has glyphs, every JSON under assets/ parses, credits.txt has the attribution, and the credits panel scene shows it.
## The printed ART line is identical for a source run and a pack run when the pack is complete (the two are diffed).
func _check_art() -> void:
	var files: PackedStringArray = []
	_walk("res://assets", files)
	var pngs: Dictionary = {}
	var jsons: PackedStringArray = []
	for path: String in files:
		if path.ends_with(".png.import"):
			pngs[path.trim_suffix(".import")] = true
		elif path.ends_with(".png"):
			pngs[path] = true
		elif path.ends_with(".json"):
			jsons.append(path)
	var loaded: int = 0
	var names: Array = pngs.keys()
	names.sort()
	for path: String in names:
		var texture: Texture2D = load(path) as Texture2D
		if texture == null or texture.get_width() <= 0 or texture.get_height() <= 0:
			_fail("texture did not load with a size: " + path)
		else:
			loaded += 1
	var json_ok: int = 0
	jsons.sort()
	for path: String in jsons:
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if parsed == null:
			_fail("json does not parse: " + path)
		else:
			json_ok += 1
	var font_ok: bool = false
	var font: Font = load("res://assets/proof/monogram-extended.ttf") as Font
	if font != null and font.has_char(65) and font.has_char(97):
		font_ok = true
	else:
		_fail("the Monogram font did not load")
	var credits: String = FileAccess.get_file_as_string("res://assets/credits/credits.txt")
	var credits_ok: bool = credits.contains("Frakassets") and credits.contains("CC BY 4.0")
	if not credits_ok:
		_fail("credits.txt is missing or lacks the Frakassets / CC BY 4.0 attribution")
	var panel_ok: bool = false
	var panel_scene: PackedScene = load("res://assets/credits/credits_panel.tscn") as PackedScene
	if panel_scene == null:
		_fail("credits_panel.tscn did not load")
	else:
		var panel: Node = panel_scene.instantiate()
		root.add_child(panel)
		await process_frame  # its _ready (which reads credits.txt) runs once the node is in the tree
		var text: String = str(panel.get_text())
		panel_ok = text.contains("Frakassets") and text == credits
		if not panel_ok:
			_fail("the credits panel does not show credits.txt")
		root.remove_child(panel)
		panel.free()
	print("ART textures=%d/%d json=%d/%d font=%s credits_txt=%s credits_panel=%s" % [loaded, names.size(), json_ok, jsons.size(), font_ok, credits_ok, panel_ok])
	if names.is_empty():
		_fail("no PNG textures found under res://assets")


## The audio lane's pack contents (audio-m1): the catalog loads with no error, every music loop and every sound
## file named by it loads as an AudioStream with a length, both loops loop, `default_bus_layout.tres` loads with
## the Music and SFX buses, and the running AudioServer has them (the project loads that layout at start).
## The AUDIO line is identical for a source run and a pack run when the pack is complete.
func _check_audio() -> void:
	var catalog: AudioCatalog = AudioCatalog.load_default()
	_report("audio_catalog", catalog.get_errors(), {"music": catalog.list_music_ids().size(), "sfx": catalog.list_sfx_ids().size()})
	if catalog.is_empty():
		_fail("the audio catalog is empty")
		return
	var paths: PackedStringArray = []
	var looping: int = 0
	for id: String in catalog.list_music_ids():
		var path: String = str(catalog.get_music(id)["path"])
		paths.append(path)
		var stream: AudioStream = load(path) as AudioStream
		if stream != null and stream.get("loop") == true:
			looping += 1
		elif stream != null:
			_fail("music does not loop: " + path)
	for id: String in catalog.list_sfx_ids():
		for path: String in catalog.get_sfx(id)["paths"]:
			paths.append(path)
	var loaded: int = 0
	for path: String in paths:
		var stream: AudioStream = load(path) as AudioStream
		if stream == null or stream.get_length() <= 0.0:
			_fail("audio did not load with a length: " + path)
		else:
			loaded += 1
	var layout: AudioBusLayout = load("res://default_bus_layout.tres") as AudioBusLayout
	var layout_ok: bool = layout != null and str(layout.get("bus/1/name")) == "Music" and str(layout.get("bus/2/name")) == "SFX"
	if not layout_ok:
		_fail("default_bus_layout.tres did not load with the Music and SFX buses")
	var music_bus: int = AudioServer.get_bus_index("Music")
	var sfx_bus: int = AudioServer.get_bus_index("SFX")
	if music_bus == -1 or sfx_bus == -1:
		_fail("the AudioServer has no Music or SFX bus")
	print("AUDIO files=%d/%d looping=%d layout=%s server_buses=%s" % [loaded, paths.size(), looping, layout_ok, music_bus != -1 and sfx_bus != -1])


func _report(name: String, errors: PackedStringArray, counts: Dictionary) -> void:
	var parts: PackedStringArray = []
	var keys: Array = counts.keys()
	keys.sort()
	for key: String in keys:
		parts.append("%s=%s" % [key, counts[key]])
	print("LOADER ", name, " errors=", errors.size(), " ", " ".join(parts))
	for message: String in errors:
		print("LOADER_ERROR ", name, ": ", message)
		_fail(name + ": " + message)


func _fail(reason: String) -> void:
	_fails.append(reason)


func _parse_options(args: PackedStringArray) -> Dictionary:
	var out: Dictionary = {}
	for arg: String in args:
		if arg.begins_with("--require-present="):
			out["present"] = PackedStringArray(arg.trim_prefix("--require-present=").split(",", false))
		elif arg.begins_with("--require-absent="):
			out["absent"] = PackedStringArray(arg.trim_prefix("--require-absent=").split(",", false))
		elif arg.begins_with("--expect-pack="):
			out["expect_pack"] = arg.trim_prefix("--expect-pack=")
		elif arg.begins_with("--list="):
			out["list"] = PackedStringArray(arg.trim_prefix("--list=").split(",", false))
	return out

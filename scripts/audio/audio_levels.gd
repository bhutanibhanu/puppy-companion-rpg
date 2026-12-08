## AudioLevels (audio-m1 T3): the player's Music and SFX volume levels.
##
## A level is an integer 0..10 (`DEFAULT_LEVEL` 7). 0 is silence (the bus is muted and sits at
## -80 dB); 1..10 follow a perceptual curve: the amplitude is `(level / 10) ^ 2`, so level 10 is
## 0 dB, level 7 about -6.2 dB and level 1 -40 dB, and each step feels about even.
##
## `apply_all()` writes both levels to the `Music` and `SFX` buses of `AudioServer` (the layout is
## `res://default_bus_layout.tres`). `load_from(path)` and `save_to(path)` keep the levels in a
## `ConfigFile` (`user://settings.cfg` in the game, an injected path in tests). This is a SETTINGS
## file, not a save game (spec 07 §1 defers saving the game). A missing, empty or corrupt file gives
## the defaults and a message in `get_errors()`, never a crash, and a bad value is skipped alone
## (D-027). Pure logic apart from the explicit `apply*` calls: no input, no nodes, no randomness.
## Reference it as `const AudioLevels := preload("res://scripts/audio/audio_levels.gd")` (D-017).
extends RefCounted

const Self := preload("res://scripts/audio/audio_levels.gd")

const BUS_MUSIC: String = "Music"
const BUS_SFX: String = "SFX"
const CHANNEL_MUSIC: String = "music"
const CHANNEL_SFX: String = "sfx"
const CHANNELS: Array[String] = ["music", "sfx"]
const MIN_LEVEL: int = 0
const MAX_LEVEL: int = 10
const DEFAULT_LEVEL: int = 7
const MUTE_DB: float = -80.0
const SETTINGS_PATH: String = "user://settings.cfg"
const SECTION: String = "audio"

var _levels: Dictionary = {CHANNEL_MUSIC: DEFAULT_LEVEL, CHANNEL_SFX: DEFAULT_LEVEL}
var _errors: PackedStringArray = PackedStringArray()


## The bus a channel drives, or "" for an unknown channel.
static func bus_for(channel: String) -> String:
	match channel:
		CHANNEL_MUSIC:
			return BUS_MUSIC
		CHANNEL_SFX:
			return BUS_SFX
	return ""


## Decibels for a level: MUTE_DB at 0, then 40 * log10(level / 10) (0 dB at 10). Out-of-range
## levels are clamped.
static func db_for(level: int) -> float:
	var l: int = clampi(level, MIN_LEVEL, MAX_LEVEL)
	if l == 0:
		return MUTE_DB
	return linear_to_db(pow(float(l) / float(MAX_LEVEL), 2.0))


## Sets the named bus to a level's volume. Level 0 also mutes it. False (and an error) when the bus
## does not exist; nothing else is touched.
static func apply(bus_name: String, level: int) -> bool:
	var index: int = AudioServer.get_bus_index(bus_name)
	if index < 0:
		push_error("AudioLevels: no audio bus named \"%s\" (default_bus_layout.tres)" % bus_name)
		return false
	var l: int = clampi(level, MIN_LEVEL, MAX_LEVEL)
	AudioServer.set_bus_volume_db(index, db_for(l))
	AudioServer.set_bus_mute(index, l == 0)
	return true


func get_level(channel: String) -> int:
	return _levels.get(channel, DEFAULT_LEVEL)


## Stores a level (clamped to 0..10). False for an unknown channel (nothing changes). Does not touch
## the bus: call `apply_channel` or `apply_all`.
func set_level(channel: String, level: int) -> bool:
	if not _levels.has(channel):
		return false
	_levels[channel] = clampi(level, MIN_LEVEL, MAX_LEVEL)
	return true


## Moves a level by `delta` steps (clamped) and returns the new level, or -1 for an unknown channel.
func step(channel: String, delta: int) -> int:
	if not _levels.has(channel):
		return -1
	set_level(channel, get_level(channel) + delta)
	return get_level(channel)


func apply_channel(channel: String) -> bool:
	var bus_name: String = bus_for(channel)
	if bus_name == "":
		return false
	return apply(bus_name, get_level(channel))


## Applies both channels. True only when both buses exist.
func apply_all() -> bool:
	var ok: bool = true
	for channel: String in CHANNELS:
		ok = apply_channel(channel) and ok
	return ok


func get_errors() -> PackedStringArray:
	return _errors


## Reads the levels from `path`. Missing file: defaults, no error (a first run). Unreadable, empty
## or corrupt file: defaults and a message. A level that is not an integer 0..10 keeps its default
## and is reported alone. Returns true when the file was read cleanly.
func load_from(path: String = SETTINGS_PATH) -> bool:
	_errors = PackedStringArray()
	_levels = {CHANNEL_MUSIC: DEFAULT_LEVEL, CHANNEL_SFX: DEFAULT_LEVEL}
	if not FileAccess.file_exists(path):
		return true
	var cfg := ConfigFile.new()
	var err: int = cfg.load(path)
	if err != OK:
		_report("%s: cannot read the settings file (error %d); using the default levels" % [path, err])
		return false
	if not cfg.has_section(SECTION):
		_report("%s: no [%s] section; using the default levels" % [path, SECTION])
		return false
	var clean: bool = true
	for channel: String in CHANNELS:
		var key: String = channel + "_level"
		if not cfg.has_section_key(SECTION, key):
			continue
		var value: Variant = cfg.get_value(SECTION, key)
		if typeof(value) != TYPE_INT or int(value) < MIN_LEVEL or int(value) > MAX_LEVEL:
			_report("%s: [%s] %s must be an integer %d..%d, got %s; keeping the default" % [path, SECTION, key, MIN_LEVEL, MAX_LEVEL, str(value)])
			clean = false
			continue
		_levels[channel] = int(value)
	return clean


## Writes both levels to `path`, keeping every other section and key a readable file already has (another lane
## may keep its own settings there). An unreadable existing file is replaced. False (and a message) when the
## file cannot be written.
func save_to(path: String = SETTINGS_PATH) -> bool:
	var cfg := ConfigFile.new()
	if FileAccess.file_exists(path) and cfg.load(path) != OK:
		cfg = ConfigFile.new()
	for channel: String in CHANNELS:
		cfg.set_value(SECTION, channel + "_level", get_level(channel))
	var err: int = cfg.save(path)
	if err != OK:
		_report("%s: cannot write the settings file (error %d)" % [path, err])
		return false
	return true


func _report(message: String) -> void:
	_errors.append(message)
	push_error("AudioLevels: " + message)

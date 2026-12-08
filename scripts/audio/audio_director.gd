## AudioDirector (audio-m1 T5): the game's music and sound effects. A Node child of Main (no fifth
## autoload, D-004), installed by `Main._install_audio()` (design 3.2). Built in code: no scene.
##
## It only LISTENS. It never reads input and never holds an input lock. What it hears:
##   - `Events.scene_changed`: the music follows the scene (home in the house, outside in the
##     neighborhood, a 1.2 s crossfade, a track is never restarted), and a real change of scene plays
##     the door sound (never for the first arrival of a session);
##   - `Events.player_moved`: a quiet step sound on the step voices, by the scene's surface;
##   - `Events.interaction_requested`: the interact click;
##   - `Events.puppy_stat_changed`: the one small `good` cue for a RISE of bond, confidence or social
##     comfort. There is NO failure or distress sound anywhere (design 3.7);
##   - the EncounterDirector's `encounter_completed` (through `bind_main`): the same neutral
##     `encounter_done` sound for every outcome;
##   - `Main.game_started` (arms gameplay sounds) and `OpeningFlow.title_shown` (a session reset);
##   - every `MenuList` that enters the tree: `chosen` and `cancelled`, and `moved` when the list has
##     that signal (T6).
## Guards (design 3.7, `SfxRules.may_play`): no gameplay sound before the game is armed (boot, the
## title, creation, loading, `new_game`, `from_dict`, a puppy swap, a session reset), none while the
## tree is paused, no steps, interact or `good` during a scene transition, no `good` during an
## encounter or in the quiet window after one. Menu sounds and music are never guarded, so both
## continue under the pause menu (this node runs PROCESS_MODE_ALWAYS).
##
## Voices: two music players (a crossfade pair, bus Music), a pool of cue voices and a SEPARATE pool of
## step voices (bus SFX). The pools never share a player, so footsteps cannot take a cue's voice, a cue
## never cuts a step short, and a burst of steps cannot exceed the step pool: the oldest step voice is
## retaken.
##
## Levels (T9): when it enters the tree it reads the saved Music and SFX levels from `settings_path`
## (user://settings.cfg; missing = defaults, a bad value is reported and defaulted, never fatal) and applies them to the
## buses, writing nothing. `get_level(channel)` / `set_level(channel, level)` are what the Settings screen
## (`volume_panel.gd`) uses: a change goes to the bus at once and is saved.
##
## Everything is injectable: `events` (default the Events autoload), `state` (default GameState),
## `catalog`, `rng` (RandomNumberGenerator, a seeded one in tests, never inside the rules, D-014),
## `clock` (a Callable returning seconds), `encounter_probe` (a Callable returning bool).
## Every connection is made once, guarded by `is_connected`, and undone in `_exit_tree`, so a second
## New Game adds none. `get_play_log()` keeps the last `LOG_SIZE` sounds played (tests assert on it).
## Reference it as `const AudioDirector := preload("res://scripts/audio/audio_director.gd")` (D-017).
extends Node

const Self := preload("res://scripts/audio/audio_director.gd")
const AudioCatalog := preload("res://scripts/audio/audio_catalog.gd")
const MusicRules := preload("res://scripts/audio/music_rules.gd")
const SfxRules := preload("res://scripts/audio/sfx_rules.gd")
const AudioLevels := preload("res://scripts/audio/audio_levels.gd")
const MenuList := preload("res://scripts/menus/menu_list.gd")

const LOCK_TRANSITION: String = "scene_transition"
const LOG_SIZE: int = 32
const SILENT_DB: float = -80.0
## How long leaving the tree waits for the mixer to let go of stopped playbacks (only if one was playing).
const MIXER_SETTLE_MS: int = 100

## The catalog. null = `AudioCatalog.load_default()` when the node enters the tree.
var catalog: AudioCatalog = null
## The random source for variants and pitch. null = a new randomized one.
var rng: RandomNumberGenerator = null
## The signal bus. null = the Events autoload.
var events: Node = null
## The game state (input locks). null = the GameState autoload.
var state: Node = null
## Seconds, from any clock. Empty = `Time.get_ticks_msec() / 1000`.
var clock: Callable = Callable()
## Returns true while an encounter is live. Empty = asked from the EncounterDirector bound by `bind_main`.
var encounter_probe: Callable = Callable()
## Prints one line for each music start (the Web check reads it). Off in tests and on desktop.
var verbose: bool = false
## Where the Music and SFX levels are kept (a settings file, not a save game). Tests inject a temp path.
var settings_path: String = AudioLevels.SETTINGS_PATH
## The two levels. null = read from `settings_path` when the node enters the tree, then applied to the buses.
var levels: AudioLevels = null

var _armed: bool = false
var _scene_id: String = ""
var _music_id: String = ""
var _music_a: AudioStreamPlayer = null
var _music_b: AudioStreamPlayer = null
var _active: AudioStreamPlayer = null
var _fading_out: AudioStreamPlayer = null
var _fade: Tween = null
var _music_starts: int = 0
var _cue_voices: Array[AudioStreamPlayer] = []
var _step_voices: Array[AudioStreamPlayer] = []
var _cue_next: int = 0
var _step_next: int = 0
var _streams: Dictionary = {}
var _last_variant: Dictionary = {}
var _log: Array[Dictionary] = []
var _since_good_at: float = -INF
var _encounter_done_at: float = -INF
var _main: Node = null
var _opening: Node = null
var _encounters: Node = null
var _built: bool = false
var _was_paused: bool = false


func _init() -> void:
	name = "AudioDirector"
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	if catalog == null:
		catalog = AudioCatalog.load_default()
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	if events == null:
		events = Events
	if state == null:
		state = GameState
	verbose = verbose or OS.has_feature("web")
	if levels == null:
		levels = AudioLevels.new()
		levels.load_from(settings_path)  # a missing file is a first run (the defaults); a bad one is reported, never fatal
	levels.apply_all()  # reading and applying never write the file: only a change made by the player does
	if verbose:
		for channel: String in AudioLevels.CHANNELS:
			print(bus_report(channel))
	_build_players()
	_connect(events.scene_changed, _on_scene_changed)
	_connect(events.player_moved, _on_player_moved)
	_connect(events.interaction_requested, _on_interaction_requested)
	_connect(events.puppy_stat_changed, _on_stat_changed)
	_connect(get_tree().node_added, _on_node_added)
	# NOT in _exit_tree: children leave the tree first, and a player that left keeps its playback.
	_connect(tree_exiting, _release_audio)


func _exit_tree() -> void:
	if events != null:
		_disconnect(events.scene_changed, _on_scene_changed)
		_disconnect(events.player_moved, _on_player_moved)
		_disconnect(events.interaction_requested, _on_interaction_requested)
		_disconnect(events.puppy_stat_changed, _on_stat_changed)
	if get_tree() != null:
		_disconnect(get_tree().node_added, _on_node_added)
	if is_instance_valid(_main) and _main.has_signal("game_started"):
		_disconnect(Signal(_main, &"game_started"), _on_game_started)
	if is_instance_valid(_opening) and _opening.has_signal("title_shown"):
		_disconnect(Signal(_opening, &"title_shown"), _on_title_shown)
	if is_instance_valid(_encounters) and _encounters.has_signal("encounter_completed"):
		_disconnect(Signal(_encounters, &"encounter_completed"), _on_encounter_completed)
	if _fade != null and _fade.is_valid():
		_fade.kill()


## Stops every player and lets go of every stream, so nothing still plays (or is still referenced) when
## the engine quits: a stream left playing at exit is reported as a leaked resource (an ERROR line in
## the boot smoke). Runs on `tree_exiting` (connected in _ready), which fires BEFORE the child players
## leave the tree; _exit_tree would be too late (measured: a player that left no longer stops its playback).
## The short wait lets the mixer thread free the stopped playbacks; measured 6 of 6 clean boot smokes at 80 ms.
func _release_audio() -> void:
	var all_players: Array[AudioStreamPlayer] = [_music_a, _music_b]
	all_players.append_array(_cue_voices)
	all_players.append_array(_step_voices)
	var had_stream: bool = false
	for player: AudioStreamPlayer in all_players:
		if is_instance_valid(player):
			had_stream = had_stream or player.stream != null
			player.stop()
			player.stream = null
	_streams.clear()
	if had_stream:
		# The mixer thread frees a stopped playback on its next steps. Quitting at once leaves it
		# referenced ("resources still in use at exit"), so give it a few steps (one is about 23 ms).
		OS.delay_msec(MIXER_SETTLE_MS)


# --- wiring -----------------------------------------------------------------------------------------

## Hooks `Main`: its `game_started` arms the gameplay sounds, and its EncounterDirector's
## `encounter_completed` plays the neutral end sound. Idempotent.
func bind_main(main: Node) -> void:
	if main == null:
		return
	_main = main
	if main.has_signal("game_started"):
		_connect(Signal(main, &"game_started"), _on_game_started)
	if main.has_method("get_encounter_director"):
		bind_encounters(main.get_encounter_director())


## Hooks an encounter director (anything with `encounter_completed` and `is_active()`). Idempotent.
func bind_encounters(director: Node) -> void:
	if director == null or not director.has_signal("encounter_completed"):
		return
	_encounters = director
	_connect(Signal(director, &"encounter_completed"), _on_encounter_completed)


## Hooks the opening flow: `title_shown` resets the session. Idempotent.
func bind_opening(flow: Node) -> void:
	if flow == null or not flow.has_signal("title_shown"):
		return
	_opening = flow
	_connect(Signal(flow, &"title_shown"), _on_title_shown)


func _connect(sig: Signal, callable: Callable) -> void:
	if not sig.is_connected(callable):
		sig.connect(callable)


func _disconnect(sig: Signal, callable: Callable) -> void:
	if sig.is_connected(callable):
		sig.disconnect(callable)


# --- public API -------------------------------------------------------------------------------------

## The level (0 to 10) of a channel, "music" or "sfx" (`AudioLevels.CHANNELS`). -1 for an unknown channel.
func get_level(channel: String) -> int:
	if levels == null or not AudioLevels.CHANNELS.has(channel):
		return -1
	return levels.get_level(channel)


## Sets a channel's level (clamped), puts it on its bus and saves it to `settings_path`. Returns the new
## level, or -1 for an unknown channel (nothing changes). A save that fails is reported by AudioLevels
## (push_error, `levels.get_errors()`); the level still applies for this run.
func set_level(channel: String, level: int) -> int:
	if levels == null or not levels.set_level(channel, level):
		return -1
	levels.apply_channel(channel)
	levels.save_to(settings_path)
	if verbose:
		print(bus_report(channel))
	return levels.get_level(channel)


## One line with a channel's level and what the AudioServer reports for its bus (the Web check reads it from the
## browser console): `AudioDirector: level music=6 bus Music -8.87 dB mute=false`.
func bus_report(channel: String) -> String:
	var bus_name: String = AudioLevels.bus_for(channel)
	var index: int = AudioServer.get_bus_index(bus_name)
	if index < 0:
		return "AudioDirector: level %s: no bus" % channel
	return "AudioDirector: level %s=%d bus %s %.2f dB mute=%s" % [channel, get_level(channel), bus_name, AudioServer.get_bus_volume_db(index), str(AudioServer.is_bus_mute(index))]


## True between a successful `game_started` and the next `title_shown` or `reset_session()`.
func is_armed() -> bool:
	return _armed


## Arms gameplay sounds directly (what `Main.game_started(true)` does).
func arm() -> void:
	_armed = true


## Ends a session: gameplay sounds are disarmed, the timers and the remembered scene are cleared, the
## step voices stop and the music goes back to the home loop. Public and idempotent: `title_shown`
## calls it, and so may anything that tears a game down.
func reset_session() -> void:
	_armed = false
	_scene_id = ""
	_since_good_at = -INF
	_encounter_done_at = -INF
	_stop_gameplay_voices()
	_start_music(catalog.get_default_music())


## Stops every voice that is playing a gameplay sound (steps, interact, good, door, the end sound). A menu sound
## on a cue voice and the music are left alone. Called when the tree becomes paused and on a session reset, so a
## footstep or a door started just before cannot carry on under the pause menu or into the title.
func _stop_gameplay_voices() -> void:
	for voice: AudioStreamPlayer in _step_voices + _cue_voices:
		if voice.playing and bool(voice.get_meta("gameplay", false)):
			voice.stop()


func _process(_delta: float) -> void:
	var paused: bool = is_inside_tree() and get_tree().paused
	if paused and not _was_paused:
		_stop_gameplay_voices()
	_was_paused = paused


## The id of the music playing or fading in ("" before the first).
func get_current_music() -> String:
	return _music_id


## The music ids of the players currently playing: more than one only during a crossfade.
func get_playing_music() -> Array[String]:
	var out: Array[String] = []
	for p: AudioStreamPlayer in [_music_a, _music_b]:
		if p != null and p.playing:
			out.append(String(p.get_meta("track", "")))
	return out


func get_music_player() -> AudioStreamPlayer:
	return _active


## How many times a music track was started or crossfaded in (a repeat of the same track adds none).
func get_music_start_count() -> int:
	return _music_starts


## Completes a running crossfade at once (tests, and a scene change that arrives mid-fade).
func finish_fade() -> void:
	if _fade != null and _fade.is_valid():
		_fade.kill()
	_fade = null
	if _fading_out != null:
		_fading_out.stop()
		_fading_out.volume_db = SILENT_DB
		_fading_out = null
	if _active != null and _active.playing:
		_active.volume_db = float(catalog.get_music(_music_id).get("volume_db", 0.0))


func is_crossfading() -> bool:
	return _fade != null and _fade.is_valid() and _fade.is_running()


## The last sounds played, oldest first: {id, voice, bus, variant, pitch, volume_db}.
func get_play_log() -> Array[Dictionary]:
	return _log


func clear_play_log() -> void:
	_log.clear()


func get_cue_voices() -> Array[AudioStreamPlayer]:
	return _cue_voices


func get_step_voices() -> Array[AudioStreamPlayer]:
	return _step_voices


## The scene id the last `scene_changed` named ("" at the start of a session).
func get_scene_id() -> String:
	return _scene_id


## Plays a menu sound by id ("menu_move", "menu_confirm", "menu_back"). Menu sounds are never guarded.
func play_menu_sound(id: String) -> bool:
	if not catalog.has_sfx(id) or str(catalog.get_sfx(id)["kind"]) != "menu":
		return false
	return _play(id)


# --- music ------------------------------------------------------------------------------------------

func _start_music(id: String) -> void:
	if id == "" or not catalog.has_music(id):
		return
	var plan: Dictionary = MusicRules.plan(_music_id, id, catalog.get_crossfade_s())
	if plan["action"] == MusicRules.ACTION_NONE:
		return
	var def: Dictionary = catalog.get_music(id)
	var stream: AudioStream = _stream(str(def["path"]))
	if stream == null:
		return
	finish_fade()
	var target_db: float = float(def["volume_db"])
	var incoming: AudioStreamPlayer = _music_b if _active == _music_a else _music_a
	if _active == null:
		incoming = _music_a
	_music_id = id
	_music_starts += 1
	incoming.stream = stream
	incoming.set_meta("track", id)
	if plan["action"] == MusicRules.ACTION_START or float(plan["seconds"]) <= 0.0:
		if _active != null and _active != incoming:
			_active.stop()
		incoming.volume_db = target_db
		incoming.play()
		_active = incoming
	else:
		var outgoing: AudioStreamPlayer = _active
		incoming.volume_db = SILENT_DB
		incoming.play()
		_active = incoming
		_fading_out = outgoing
		_fade = create_tween()
		_fade.set_parallel(true)
		_fade.tween_property(incoming, "volume_db", target_db, float(plan["seconds"]))
		_fade.tween_property(outgoing, "volume_db", SILENT_DB, float(plan["seconds"]))
		_fade.chain().tween_callback(finish_fade)
	if verbose:
		print("AudioDirector: music %s started (bus %s)" % [id, incoming.bus])


# --- sounds -----------------------------------------------------------------------------------------

## The guard context for `SfxRules.may_play` (design 3.7).
func _context() -> Dictionary:
	var now: float = _now()
	return {
		"armed": _armed,
		"paused": is_inside_tree() and get_tree().paused,
		"transition_lock": state.get_input_lock_reasons().has(LOCK_TRANSITION),
		"encounter_active": _encounter_active(),
		"since_encounter_s": now - _encounter_done_at,
		"since_good_s": now - _since_good_at,
		"good_cooldown_s": catalog.get_good_cooldown_s(),
		"encounter_window_s": catalog.get_encounter_window_s(),
	}


func _now() -> float:
	if clock.is_valid():
		return float(clock.call())
	return float(Time.get_ticks_msec()) / 1000.0


func _encounter_active() -> bool:
	if encounter_probe.is_valid():
		return bool(encounter_probe.call())
	if is_instance_valid(_encounters) and _encounters.has_method("is_active"):
		return bool(_encounters.is_active())
	return false


## Plays sfx `id` on its voice pool. False when the id is unknown or its stream cannot be loaded.
func _play(id: String) -> bool:
	if not catalog.has_sfx(id):
		return false
	var def: Dictionary = catalog.get_sfx(id)
	var paths: Array = def["paths"]
	var variant: int = SfxRules.pick_variant(paths.size(), int(_last_variant.get(id, -1)), rng)
	if variant < 0:
		return false
	var stream: AudioStream = _stream(str(paths[variant]))
	if stream == null:
		return false
	_last_variant[id] = variant
	var is_step: bool = str(def["voice"]) == "step"
	var voice: AudioStreamPlayer = _take_voice(is_step)
	if voice == null:
		return false
	voice.stream = stream
	voice.volume_db = float(def["volume_db"])
	voice.pitch_scale = SfxRules.pitch_for(float(def["pitch_jitter"]), rng)
	voice.set_meta("gameplay", str(def["kind"]) == "gameplay")
	voice.play()
	_log.append({"id": id, "voice": "step" if is_step else "cue", "bus": String(voice.bus), "variant": variant,
			"pitch": voice.pitch_scale, "volume_db": voice.volume_db})
	if _log.size() > LOG_SIZE:
		_log.pop_front()
	return true


## A free voice of the pool, else the pool's oldest (round robin). The pools never mix.
func _take_voice(step: bool) -> AudioStreamPlayer:
	var pool: Array[AudioStreamPlayer] = _step_voices if step else _cue_voices
	if pool.is_empty():
		return null
	for voice: AudioStreamPlayer in pool:
		if not voice.playing:
			return voice
	var at: int = _step_next if step else _cue_next
	var taken: AudioStreamPlayer = pool[at % pool.size()]
	if step:
		_step_next = (at + 1) % pool.size()
	else:
		_cue_next = (at + 1) % pool.size()
	return taken


func _stream(path: String) -> AudioStream:
	if _streams.has(path):
		return _streams[path]
	var stream := load(path) as AudioStream
	if stream == null:
		push_error("AudioDirector: cannot load %s" % path)
	_streams[path] = stream
	return stream


func _build_players() -> void:
	if _built:
		return
	_built = true
	_music_a = _new_player("MusicA", AudioLevels.BUS_MUSIC)
	_music_b = _new_player("MusicB", AudioLevels.BUS_MUSIC)
	for i: int in catalog.get_cue_voices():
		_cue_voices.append(_new_player("Cue%d" % i, AudioLevels.BUS_SFX))
	for i: int in catalog.get_step_voices():
		_step_voices.append(_new_player("Step%d" % i, AudioLevels.BUS_SFX))


func _new_player(player_name: String, bus_name: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = player_name
	player.bus = bus_name
	player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(player)
	return player


# --- handlers ---------------------------------------------------------------------------------------

func _on_scene_changed(scene_id: String) -> void:
	var changed: bool = _scene_id != "" and scene_id != _scene_id
	_scene_id = scene_id
	_start_music(MusicRules.track_for_scene(scene_id, catalog, _music_id))
	if changed and SfxRules.may_play(SfxRules.KIND_DOOR, _context()):
		_play("door")


func _on_player_moved(_cell: Vector2i) -> void:
	if not SfxRules.may_play(SfxRules.KIND_STEP, _context()):
		return
	var id: String = catalog.surface_for_scene(_scene_id)
	if id != "":
		_play(id)


func _on_interaction_requested(_target: Node) -> void:
	if SfxRules.may_play(SfxRules.KIND_INTERACT, _context()):
		_play("interact")


func _on_stat_changed(stat: String, old_value: float, new_value: float) -> void:
	var id: String = SfxRules.stat_cue(stat, old_value, new_value)
	if id == "":
		return
	if SfxRules.may_play(SfxRules.KIND_GOOD, _context()) and _play(id):
		_since_good_at = _now()


func _on_encounter_completed(_encounter_id: String, _outcome: String, _tags: PackedStringArray) -> void:
	_encounter_done_at = _now()
	# The same sound for every outcome: the completion is neutral (design 3.7).
	if SfxRules.may_play(SfxRules.KIND_ENCOUNTER_DONE, _context()):
		_play("encounter_done")


func _on_game_started(ok: bool) -> void:
	_armed = ok


func _on_title_shown() -> void:
	reset_session()


func _on_node_added(node: Node) -> void:
	if not node is MenuList:
		return
	_connect(Signal(node, &"chosen"), _on_menu_chosen)
	_connect(Signal(node, &"cancelled"), _on_menu_cancelled)
	if node.has_signal("moved"):
		_connect(Signal(node, &"moved"), _on_menu_moved)


func _on_menu_moved(_id: String) -> void:
	_play("menu_move")


func _on_menu_chosen(_id: String) -> void:
	_play("menu_confirm")


func _on_menu_cancelled() -> void:
	_play("menu_back")

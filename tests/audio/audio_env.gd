## Shared test helper for tests/audio (audio-m1). NOT a test (no `test_` prefix).
## Builds an AudioDirector in the real SceneTree with a seeded RNG, a manual clock and an encounter
## probe, either on a FRESH Events instance (so nothing leaks into the autoload) or on the real
## Events autoload (for tests that drive GameState). The fakes below stand in for Main, the opening
## flow and the EncounterDirector: only the signals and methods the director uses.
extends RefCounted

const AudioDirector := preload("res://scripts/audio/audio_director.gd")
const AudioCatalog := preload("res://scripts/audio/audio_catalog.gd")
const EventsScript := preload("res://scripts/core/events.gd")


class FakeMain extends Node:
	signal game_started(ok: bool)
	var encounters: Node = null

	func get_encounter_director() -> Node:
		return encounters


class FakeOpening extends Node:
	signal title_shown


class FakeEncounters extends Node:
	signal encounter_completed(encounter_id: String, outcome: String, tags: PackedStringArray)
	var active: bool = false

	func is_active() -> bool:
		return active


var director: AudioDirector = null
var events: Node = null
var main: FakeMain = null
var opening: FakeOpening = null
var encounters: FakeEncounters = null
## The manual clock (seconds) the director reads.
var now: float = 100.0
## A private settings file for this helper (never the real user://settings.cfg); removed by free_all().
var settings_path: String = "user://audio_env_%d.cfg" % Time.get_ticks_usec()
## What the encounter probe answers.
var encounter_active: bool = false

var _owns_events: bool = false
var _saved_paused: bool = false


static func tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


## Makes and enters a director. `real_events` true uses the Events autoload. `armed` arms it.
## `bind` also creates and binds the fakes (main, opening, encounters).
func make(real_events: bool = false, armed: bool = true, bind: bool = false) -> AudioDirector:
	director = AudioDirector.new()
	director.settings_path = settings_path
	if real_events:
		events = Events
	else:
		events = EventsScript.new()
		events.name = "TestEvents"
		_owns_events = true
		tree().root.add_child(events)
		director.events = events
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	director.rng = rng
	director.clock = func() -> float: return now
	director.encounter_probe = func() -> bool: return encounter_active
	director.catalog = AudioCatalog.load_default()
	_saved_paused = tree().paused
	tree().root.add_child(director)
	if bind:
		main = FakeMain.new()
		opening = FakeOpening.new()
		encounters = FakeEncounters.new()
		main.encounters = encounters
		for n: Node in [main, opening, encounters]:
			tree().root.add_child(n)
		director.bind_main(main)
		director.bind_opening(opening)
	if armed:
		director.arm()
	return director


## The ids in the play log, oldest first.
func ids() -> Array[String]:
	var out: Array[String] = []
	for entry: Dictionary in director.get_play_log():
		out.append(str(entry["id"]))
	return out


func playing_count(voices: Array[AudioStreamPlayer]) -> int:
	var n: int = 0
	for v: AudioStreamPlayer in voices:
		if v.playing:
			n += 1
	return n


func connection_count(sig: Signal) -> int:
	return sig.get_connections().size()


## Frees everything this helper made and puts the pause state back.
func free_all() -> void:
	tree().paused = _saved_paused
	for n: Node in [director, main, opening, encounters]:
		if is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	if _owns_events and is_instance_valid(events):
		tree().root.remove_child(events)
		events.free()
	if FileAccess.file_exists(settings_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(settings_path))
	director = null
	events = null
	main = null
	opening = null
	encounters = null

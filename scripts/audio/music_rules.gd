## MusicRules (audio-m1 T4): which music plays where, and how it changes. Pure and static: no nodes,
## no playback, no randomness. The AudioDirector (T5) does the playing.
##
## - `track_for_scene(scene_id, catalog, current)`: the music id the scene claims; an unknown scene
##   keeps the track already playing (`current`), and with nothing playing yet gives the catalog's
##   default (the home loop).
## - `plan(current, wanted, crossfade_s)`: what to do to get from `current` to `wanted`: nothing when
##   they are the same (a track is never restarted), a plain start when nothing plays, else a
##   crossfade.
## Reference it as `const MusicRules := preload("res://scripts/audio/music_rules.gd")` (D-017).
extends RefCounted

const AudioCatalog := preload("res://scripts/audio/audio_catalog.gd")

const ACTION_NONE: String = "none"
const ACTION_START: String = "start"
const ACTION_CROSSFADE: String = "crossfade"


static func track_for_scene(scene_id: String, catalog: AudioCatalog, current: String = "") -> String:
	var claimed: String = catalog.music_for_scene(scene_id)
	if claimed != "":
		return claimed
	if current != "" and catalog.has_music(current):
		return current
	return catalog.get_default_music()


## {action, from, to, seconds}. `wanted` "" (nothing to play) gives ACTION_NONE.
static func plan(current: String, wanted: String, crossfade_s: float) -> Dictionary:
	if wanted == "" or wanted == current:
		return {"action": ACTION_NONE, "from": current, "to": current, "seconds": 0.0}
	if current == "":
		return {"action": ACTION_START, "from": "", "to": wanted, "seconds": 0.0}
	return {"action": ACTION_CROSSFADE, "from": current, "to": wanted, "seconds": maxf(crossfade_s, 0.0)}

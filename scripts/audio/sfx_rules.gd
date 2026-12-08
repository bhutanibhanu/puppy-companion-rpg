## SfxRules (audio-m1 T4): when a sound may play (the guard table of design 3.7) and which stat
## changes make a cue. Pure and static: a function of a context Dictionary, no nodes, no playback,
## no randomness, no clock (the caller passes elapsed times).
##
## There is NO failure or distress sound in this slice. The only stat cue is `good`, for a rise of
## bond, confidence or social comfort. A fall, a stress or energy change, a decline, an end, a
## request for space and every encounter outcome make no stat sound at all.
##
## Context keys (all optional, missing = the safe value, which is "do not play"):
##   armed             bool   a game is running: between Main.game_started(ok) and the next title
##   paused            bool   SceneTree.paused (the pause menu)
##   transition_lock   bool   the input lock `scene_transition` is held (a scene is loading)
##   encounter_active  bool   an encounter is live
##   since_encounter_s float  seconds since the last encounter_completed (INF when none)
##   since_good_s      float  seconds since the last `good` (INF when none)
##   good_cooldown_s   float  the cooldown (catalog)
##   encounter_window_s float the quiet window after an encounter (catalog)
## Reference it as `const SfxRules := preload("res://scripts/audio/sfx_rules.gd")` (D-017).
extends RefCounted

## What the director asks about.
const KIND_MENU: String = "menu"
const KIND_STEP: String = "step"
const KIND_INTERACT: String = "interact"
const KIND_DOOR: String = "door"
const KIND_GOOD: String = "good"
const KIND_ENCOUNTER_DONE: String = "encounter_done"

## Stats whose RISE makes the `good` cue. Stress and energy never make a sound.
const REWARD_STATS: Array[String] = ["bond", "confidence", "social_comfort"]


## The sfx id a stat change makes: "good" for a rise of a reward stat, else "".
static func stat_cue(stat: String, old_value: float, new_value: float) -> String:
	if stat in REWARD_STATS and new_value > old_value:
		return "good"
	return ""


## True when a sound of `kind` may play in `ctx` (the guard table, design 3.7).
static func may_play(kind: String, ctx: Dictionary) -> bool:
	if kind == KIND_MENU:
		return true  # menu sounds always play, also while paused and before a game starts
	if not bool(ctx.get("armed", false)):
		return false  # boot, title, creation, loading, new_game, from_dict, a session reset
	if bool(ctx.get("paused", false)):
		return false  # gameplay sounds are suspended while the pause menu holds the tree
	var in_transition: bool = bool(ctx.get("transition_lock", false))
	match kind:
		KIND_STEP, KIND_INTERACT:
			return not in_transition
		KIND_DOOR, KIND_ENCOUNTER_DONE:
			return true  # the door sound is played by the scene change itself; the end sound is neutral
		KIND_GOOD:
			if in_transition or bool(ctx.get("encounter_active", false)):
				return false
			if float(ctx.get("since_encounter_s", INF)) < float(ctx.get("encounter_window_s", 2.0)):
				return false
			return float(ctx.get("since_good_s", INF)) >= float(ctx.get("good_cooldown_s", 0.6))
	return false


## The sfx id that a step in `scene_id` uses, "" when the scene has none.
static func step_sfx(scene_id: String, catalog: Object) -> String:
	return catalog.surface_for_scene(scene_id)


## Index of the variant to play, from an injected RNG: never the same as `last` when there is more
## than one variant. `count` <= 0 gives -1.
static func pick_variant(count: int, last: int, rng: RandomNumberGenerator) -> int:
	if count <= 0:
		return -1
	if count == 1:
		return 0
	var pick: int = rng.randi_range(0, count - 2)
	if last >= 0 and pick >= last:
		pick += 1
	return pick


## Pitch scale for a jitter fraction (0.04 = +-4%), from an injected RNG.
static func pitch_for(jitter: float, rng: RandomNumberGenerator) -> float:
	if jitter <= 0.0:
		return 1.0
	return 1.0 + rng.randf_range(-jitter, jitter)

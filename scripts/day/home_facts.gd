## HomeFacts (reflection-m2 T1): the ONE place that names the home-preparation facts the ending reads (design §6).
## RefCounted with static functions and constants only: no node, no RNG, deterministic, read-only (it never writes
## a flag). Reference it as `const HomeFacts := preload("res://scripts/day/home_facts.gd")` (D-017).
##
## What each fact PROVES today (the five dialogue-effect flags, `data/dialogue/puppy.json` and `house.json`):
##   met      `day1.met_puppy`          the player chose a way to say hello (not WHICH way).
##   fed      `day1.fed_puppy`          the player filled the bowl (not that the puppy ate).
##   played   `day1.played_with_puppy`  the player chose a toy (not which one, not that play happened).
##   rested   `day1.puppy_rested`       the player let the puppy nap (not that it rested).
##   leash    `day1.has_leash`          the player COLLECTED the leash. It never proves the leash was attached
##                                      (the leash's attach flag is cleared before the card is built and is not a source).
## The completed-action facts of home-actions (L4: which option, what the puppy did, that the leash was clipped on)
## are consumed here ONLY once L4 publishes its names (reflection-m2 T10, R8 condition 1). Until then no claim goes
## beyond the table above.
##
## `state` is any object with `get_flag(id, default)` (the GameState autoload when null). A flag counts as true ONLY
## when it is exactly Bool true: a String "true", the int 1 or null is not.
extends RefCounted

const Self := preload("res://scripts/day/home_facts.gd")

## The fact ids, in the order the card names them.
const IDS: Array[String] = ["met", "fed", "played", "rested", "leash"]
const FLAGS: Dictionary = {
	"met": "day1.met_puppy",
	"fed": "day1.fed_puppy",
	"played": "day1.played_with_puppy",
	"rested": "day1.puppy_rested",
	"leash": "day1.has_leash",
}


## {id: bool} for every id in IDS (always all five keys).
static func collect(state: Object = null) -> Dictionary:
	var s: Object = state if state != null else GameState
	var out: Dictionary = {}
	for id: String in IDS:
		var value: Variant = s.call("get_flag", FLAGS[id], false) if s != null and s.has_method("get_flag") else false
		out[id] = typeof(value) == TYPE_BOOL and value == true
	return out


## True when at least one fact is recorded.
static func any(facts: Dictionary) -> bool:
	for id: String in IDS:
		var value: Variant = facts.get(id)
		if typeof(value) == TYPE_BOOL and value == true:
			return true
	return false

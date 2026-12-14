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
## The completed-action facts of home-actions (L4, published D-233, `docs/lanes/opening.md`) are the DETAIL facts below.
## L4 writes each only inside its guarded commit block, so a cancelled, blocked, capped or scene-changed run writes
## NOTHING (neither the flag above nor a detail) and a repeat writes nothing new. Since L4 the five flags above are
## also written only on completion; a flag with no detail (a QUICK or debug path, an older save) keeps the
## choice-level wording. A detail counts only when (a) its value is in the published vocabulary below and (b) the
## flag of its own action is true; anything else (a stale or unknown value, an orphan detail) is "" = no claim.
## `kneel` is a LEGACY id: it is the "Stay still" choice (the player turned toward the puppy and waited quietly).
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


## The detail ids, the flag each one is published under, the action (IDS entry) whose flag must also be true, and the
## published vocabulary (D-233). Order = the order the card may name them.
const DETAIL_IDS: Array[String] = ["meeting_choice", "meeting_result", "fed_result", "toy_choice", "toy_result", "rest_result", "leash_result"]
const DETAIL_FLAGS: Dictionary = {
	"meeting_choice": "home.first_meeting.choice",
	"meeting_result": "home.first_meeting.result",
	"fed_result": "home.fed.result",
	"toy_choice": "home.toy.choice",
	"toy_result": "home.toy.result",
	"rest_result": "home.rest.result",
	"leash_result": "home.leash.result",
}
const DETAIL_ACTION: Dictionary = {
	"meeting_choice": "met", "meeting_result": "met", "fed_result": "fed", "toy_choice": "played", "toy_result": "played",
	"rest_result": "rested", "leash_result": "leash",
}
const DETAIL_VOCAB: Dictionary = {
	"meeting_choice": ["kneel", "call", "space"],
	"meeting_result": ["came_over", "came_over_slowly", "hesitated_then_came", "came_over_with_hop", "explored_then_came"],
	"fed_result": ["ate"],
	"toy_choice": ["tug", "ball"],
	"toy_result": ["played"],
	"rest_result": ["rested"],
	"leash_result": ["clipped"],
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


## {detail id: String} for every id in DETAIL_IDS (always all seven keys): the published value when it is in the vocabulary
## AND the flag of its own action is true in `facts` (from `collect`), else "" (no claim). Read-only.
static func collect_details(facts: Dictionary, state: Object = null) -> Dictionary:
	var s: Object = state if state != null else GameState
	var out: Dictionary = {}
	for id: String in DETAIL_IDS:
		var value: Variant = s.call("get_flag", DETAIL_FLAGS[id], "") if s != null and s.has_method("get_flag") else ""
		var action_true: bool = typeof(facts.get(DETAIL_ACTION[id])) == TYPE_BOOL and facts.get(DETAIL_ACTION[id]) == true
		out[id] = value if typeof(value) == TYPE_STRING and action_true and value in DETAIL_VOCAB[id] else ""
	return out


## HomeProgress (opening-flow T14): what is still missing before the first outing, as pure rules over
## the day-1 flags. RefCounted, static, deterministic.
##   meet   `day1.met_puppy`  the first meeting happened (owner amendment: required, A-032)
##   food   `day1.fed_puppy`  the bowl was filled (A-008)
##   leash  `day1.has_leash`  the leash was collected (A-008; it keeps meaning "collected")
## An item is done only when its flag is exactly Bool true (a String "true" or a missing flag is not).
## `goal_ready` adds the leash being ATTACHED (Leash.is_attached, the puppy lane's helper), so the
## outing-goal line always follows a successful attachment.
## `state` is any object with get_flag(id, default): the GameState autoload when null.
## Reference it as `const HomeProgress := preload("res://scripts/menus/home_progress.gd")` (D-017).
extends RefCounted

const Leash := preload("res://scripts/puppy/leash.gd")

const MEET: String = "meet"
const FOOD: String = "food"
const LEASH: String = "leash"
## The items in the order they are reported.
const ORDER: Array[String] = [MEET, FOOD, LEASH]
const FLAGS: Dictionary = {
	MEET: "day1.met_puppy",
	FOOD: "day1.fed_puppy",
	LEASH: "day1.has_leash",
}
## Set (once) when the outing-goal line has played.
const GOAL_GIVEN_FLAG: String = "opening.goal_given"


## The items not yet done, in ORDER.
static func missing(state: Object = null) -> Array[String]:
	var out: Array[String] = []
	for item: String in ORDER:
		if not _is_true(_state(state).call("get_flag", FLAGS[item], false)):
			out.append(item)
	return out


## True when nothing is missing.
static func is_ready(state: Object = null) -> bool:
	return missing(state).is_empty()


## True when nothing is missing, the leash is attached, and the goal line has not played yet.
static func goal_ready(state: Object = null) -> bool:
	if not is_ready(state) or not Leash.is_attached(state):
		return false
	return not _is_true(_state(state).call("get_flag", GOAL_GIVEN_FLAG, false))


## The dialogue ids whose end can complete the opening's requirements (home-actions: the breakfast and leash RESULT ids are the ones whose end
## completes the food and leash requirements; the asks' own ends are listed too and are harmless: nothing is done yet then).
static func is_home_dialogue(dialogue_id: String) -> bool:
	return dialogue_id in ["house.food_bowl", "house.food_bowl_ate", "house.leash", "house.leash_clipped", "puppy.first_meeting", "puppy.first_meeting_kneel", "puppy.first_meeting_call", "puppy.first_meeting_space"]


static func _state(state: Object) -> Object:
	return state if state != null else GameState


static func _is_true(value: Variant) -> bool:
	return typeof(value) == TYPE_BOOL and value == true

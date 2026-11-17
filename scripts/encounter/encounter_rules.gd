## Pure rules A of the Emma and Cooper encounter (encounter-emma-cooper T3; design §5.5, §6.1,
## §6.2). Zones, the puppy's reaction tier, overwhelm pressure and Cooper's state machine. A
## RefCounted holding only `static func`s: no node, no autoload, no GameState, no file reads, no
## RNG. Every number comes in as a dictionary the caller got from EncounterDB (get_tuning(name),
## get_puppy_tiers()). Same inputs always give the same output.
## Reference it as `const EncounterRules := preload("res://scripts/encounter/encounter_rules.gd")` (D-017).
##
## Constants: ZONE_OBSERVATION / ZONE_APPROACH / ZONE_CLOSE (zone names), COOPER_CALM /
## COOPER_EXCITED / COOPER_PULLING / COOPER_SETTLED / COOPER_GREETING (Cooper's states, the same
## strings as EncounterDB.COOPER_STATES), EV_PUPPY_IN_APPROACH / EV_PLAYER_CONTINUES /
## EV_ASK_OWNER / EV_GIVE_ROOM / EV_CONTACT / EV_RESET (Cooper's events).
##
## Functions:
##  distance(a: Vector2i, b: Vector2i) -> int
##      Manhattan distance in cells (WorldGrid.manhattan). A diagonal neighbor is 2.
##  zone_of(distance: int, zones: Dictionary) -> String
##      `zones` is get_tuning("zones"): observation_min, approach_min, approach_max, close_max.
##      Returns ZONE_OBSERVATION for distance >= observation_min, ZONE_APPROACH for
##      approach_min..approach_max, ZONE_CLOSE for distance <= close_max (0 counts as close).
##      A distance between close_max and approach_min, or between approach_max and
##      observation_min, does not exist with the shipped tuning (5 / 3..4 / 2). Nothing is
##      validated here (EncounterDB checks the ordering); such a gap value would read as close.
##  tier_of(stats: Dictionary, tiers: Dictionary) -> int
##      `stats` maps PuppyState stat names to numbers (only stress, confidence, social_comfort
##      and energy are read). `tiers` is get_tuning("tiers"). One point for each of: stress >=
##      stress_gte, confidence <= confidence_lte, social_comfort <= social_comfort_lte, energy <=
##      energy_lte. A stat missing from `stats` is neutral and adds nothing. The sum is capped at
##      tier_cap (0..2 with the shipped tuning).
##  overwhelm_limit(tier: int, pressure_cfg: Dictionary) -> int
##      `pressure_cfg` is get_tuning("pressure"). overwhelm_limit, or overwhelm_limit_tier2 when
##      tier is 2 or more, never below min_limit.
##  add_pressure(current: int, delta: int) -> int
##      current + delta, never below 0.
##  puppy_reaction(tier: int, temperament_id: String, puppy_tiers: Dictionary) -> Dictionary
##      `puppy_tiers` is EncounterDB.get_puppy_tiers() ({tier_0, tier_1, tier_2: {emote, move}}).
##      Returns {"emote": String, "move": String} for the tier (clamped to 0..2). When a tier's
##      emote is a dictionary of temperament styles, the entry for temperament_id is used, else
##      its "default". Only the emote can depend on the temperament, never the move. A missing
##      tier returns {"emote": "", "move": "none"}.
##  cooper_can(state: String, event: String) -> bool
##      True when the event is legal in the state (see the table below).
##  cooper_next(state: String, event: String) -> String
##      The new state for a legal pair. For an illegal pair, or an unknown state or event, the
##      state comes back unchanged.
##
## Cooper's transitions (every other pair is illegal):
##   CALM --puppy_in_approach--> EXCITED
##   EXCITED --player_continues--> PULLING
##   EXCITED or PULLING --ask_owner--> SETTLED
##   EXCITED, PULLING or SETTLED --give_room--> SETTLED
##   CALM, EXCITED, PULLING or SETTLED --contact--> GREETING (the caller decides when contact
##       happens, this only allows it)
##   any state --reset--> CALM
extends RefCounted

const Self := preload("res://scripts/encounter/encounter_rules.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

const ZONE_OBSERVATION: String = "observation"
const ZONE_APPROACH: String = "approach"
const ZONE_CLOSE: String = "close"

const COOPER_CALM: String = "CALM"
const COOPER_EXCITED: String = "EXCITED"
const COOPER_PULLING: String = "PULLING"
const COOPER_SETTLED: String = "SETTLED"
const COOPER_GREETING: String = "GREETING"

const EV_PUPPY_IN_APPROACH: String = "puppy_in_approach"
const EV_PLAYER_CONTINUES: String = "player_continues"
const EV_ASK_OWNER: String = "ask_owner"
const EV_GIVE_ROOM: String = "give_room"
const EV_CONTACT: String = "contact"
const EV_RESET: String = "reset"

## event -> {from state -> to state}. A pair absent here is illegal.
const COOPER_TRANSITIONS: Dictionary = {
	EV_PUPPY_IN_APPROACH: {COOPER_CALM: COOPER_EXCITED},
	EV_PLAYER_CONTINUES: {COOPER_EXCITED: COOPER_PULLING},
	EV_ASK_OWNER: {COOPER_EXCITED: COOPER_SETTLED, COOPER_PULLING: COOPER_SETTLED},
	EV_GIVE_ROOM: {COOPER_EXCITED: COOPER_SETTLED, COOPER_PULLING: COOPER_SETTLED,
			COOPER_SETTLED: COOPER_SETTLED},
	EV_CONTACT: {COOPER_CALM: COOPER_GREETING, COOPER_EXCITED: COOPER_GREETING,
			COOPER_PULLING: COOPER_GREETING, COOPER_SETTLED: COOPER_GREETING},
	EV_RESET: {COOPER_CALM: COOPER_CALM, COOPER_EXCITED: COOPER_CALM, COOPER_PULLING: COOPER_CALM,
			COOPER_SETTLED: COOPER_CALM, COOPER_GREETING: COOPER_CALM},
}

const TIER_MAX: int = 2


# --- Zones ---

static func distance(a: Vector2i, b: Vector2i) -> int:
	return WorldGrid.manhattan(a, b)


static func zone_of(distance: int, zones: Dictionary) -> String:
	if distance >= int(zones["observation_min"]):
		return ZONE_OBSERVATION
	if distance >= int(zones["approach_min"]) and distance <= int(zones["approach_max"]):
		return ZONE_APPROACH
	return ZONE_CLOSE


# --- Reaction tier and pressure ---

static func tier_of(stats: Dictionary, tiers: Dictionary) -> int:
	var points: int = 0
	if stats.has("stress") and float(stats["stress"]) >= float(tiers["stress_gte"]):
		points += 1
	if stats.has("confidence") and float(stats["confidence"]) <= float(tiers["confidence_lte"]):
		points += 1
	if stats.has("social_comfort") and float(stats["social_comfort"]) <= float(tiers["social_comfort_lte"]):
		points += 1
	if stats.has("energy") and float(stats["energy"]) <= float(tiers["energy_lte"]):
		points += 1
	return mini(points, int(tiers["tier_cap"]))


static func overwhelm_limit(tier: int, pressure_cfg: Dictionary) -> int:
	var limit: int = int(pressure_cfg["overwhelm_limit"])
	if tier >= TIER_MAX:
		limit = int(pressure_cfg["overwhelm_limit_tier2"])
	return maxi(limit, int(pressure_cfg["min_limit"]))


static func add_pressure(current: int, delta: int) -> int:
	return maxi(current + delta, 0)


static func puppy_reaction(tier: int, temperament_id: String, puppy_tiers: Dictionary) -> Dictionary:
	var key: String = "tier_%d" % clampi(tier, 0, TIER_MAX)
	var entry: Variant = puppy_tiers.get(key)
	if not (entry is Dictionary):
		return {"emote": "", "move": "none"}
	var emote: Variant = entry.get("emote", "")
	if emote is Dictionary:
		emote = emote.get(temperament_id, emote.get("default", ""))
	return {"emote": str(emote), "move": str(entry.get("move", "none"))}


# --- Cooper's states ---

static func cooper_can(state: String, event: String) -> bool:
	var row: Variant = COOPER_TRANSITIONS.get(event)
	return row is Dictionary and row.has(state)


static func cooper_next(state: String, event: String) -> String:
	if not cooper_can(state, event):
		return state
	return COOPER_TRANSITIONS[event][state]

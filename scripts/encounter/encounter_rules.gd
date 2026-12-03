## Pure rules of the Emma and Cooper encounter (encounter-emma-cooper T3 and T4; design §5.5,
## §6.1 to §6.5). Part A: zones, the puppy's reaction tier, overwhelm pressure and Cooper's state
## machine. Part B: outcome, tags, consequences, menu availability and the once-only completion
## block. A RefCounted holding only `static func`s: no node, no autoload, no file reads, no RNG.
## Every number comes in as a dictionary the caller got from EncounterDB (get_tuning(name),
## get_puppy_tiers(), get_tuning("consequences"), get_tags()). Same inputs always give the same
## output. The one function that writes state is `complete()`, which writes to the GameState
## instance it is handed (duck-typed, never the autoload by name).
## A temperament never enters any function here except the puppy_reaction emote (design §6.1).
## Reference it as `const EncounterRules := preload("res://scripts/encounter/encounter_rules.gd")` (D-017).
##
## Constants: ZONE_OBSERVATION / ZONE_APPROACH / ZONE_CLOSE (zone names), COOPER_CALM /
## COOPER_EXCITED / COOPER_PULLING / COOPER_SETTLED / COOPER_GREETING (Cooper's states, the same
## strings as EncounterDB.COOPER_STATES), EV_PUPPY_IN_APPROACH / EV_PLAYER_CONTINUES /
## EV_ASK_OWNER / EV_GIVE_ROOM / EV_CONTACT / EV_RESET (Cooper's events), OUTCOME_* (the five
## outcome ids, the same strings as EncounterDB.OUTCOMES), OUTCOME_RECOVERED_KEY (the consequences
## key for an overwhelmed-then-recovered puppy), PHASE_* (the menu phases).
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
##
## Part B (T4). The `history` Dictionary is what the session recorded; all keys are optional and a
## missing key means false (or "" for `decision`). `decision`: "decline" | "watch" | "greet" | "".
## Bools: asked_experience, asked_excited (Emma's two optional questions), observed_before_decision
## (Q used before the decision), watch_only (the no-room "watch here" branch), staged, unease_shown,
## continued_while_uneasy (a Continue chosen while the puppy showed unease), gave_room, asked_owner,
## ended, contact, limit_reached, recovered, acted_before_limit (Give room, Ask Emma or End chosen
## after unease was shown and before the limit), walked_away.
##
##  decide_outcome(history: Dictionary) -> String
##      Design §6.3, first match wins: decision "decline" -> DECLINED; limit_reached ->
##      OVERWHELMED; contact -> POSITIVE_GREETING; unease_shown and acted_before_limit ->
##      SUCCESSFUL_INTERVENTION; else CALM_OBSERVATION (watch-and-end, a greeting ended or given
##      room with no unease and no contact, and walking away from a calm state).
##  derive_tags(history: Dictionary, vocabulary: Array) -> Array[String]
##      Only tags in `vocabulary` (pass EncounterDB.get_tags()), in vocabulary order, no
##      duplicates, defined as in docs/lanes/encounter.md. `stepped_back` means the player gave
##      them more room (Emma led Cooper back), NOT that the player moved.
##  consequences(outcome: String, recovered: bool, consequences_cfg: Dictionary) -> Dictionary
##      `consequences_cfg` is get_tuning("consequences"). Returns a copy of the stat deltas: the
##      OVERWHELMED_RECOVERED entry when outcome is OVERWHELMED and recovered, DECLINED gives {}
##      (no penalty). An unknown outcome returns {} with a push_warning.
##  menu(state: Dictionary) -> Array[String]
##      Action ids that apply, in this order. `state`: phase (PHASE_OBSERVING / PHASE_GREETING /
##      PHASE_RECOVERY / PHASE_NO_STAGE), cooper_state, has_room_behind, staged, checkpoint.
##      GREETING: continue (only at a checkpoint), give_room (only with room behind), ask_owner
##      (only while Cooper is EXCITED or PULLING), end. OBSERVING: keep_watching, say_hi (only when
##      staged), end. RECOVERY: give_room (only with room behind), ask_owner, end. NO_STAGE:
##      watch_here, goodbye. Unknown phase gives [].
##  complete(state: Object, encounter_id, outcome, tags_flag, tags: Array, deltas: Dictionary) -> bool
##      The once-only block, synchronous, never emits. `state` is a GameState (autoload or a fresh
##      instance). Calls state.record_encounter first. When that returns false, returns false and
##      changes nothing. Otherwise sets the tags flag (a plain Array of Strings), then applies the
##      deltas to state.puppy (skipped when empty) and returns true. The controller emits its signal
##      after a true return.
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

const OUTCOME_POSITIVE_GREETING: String = "POSITIVE_GREETING"
const OUTCOME_CALM_OBSERVATION: String = "CALM_OBSERVATION"
const OUTCOME_SUCCESSFUL_INTERVENTION: String = "SUCCESSFUL_INTERVENTION"
const OUTCOME_OVERWHELMED: String = "OVERWHELMED"
const OUTCOME_DECLINED: String = "DECLINED"
const OUTCOME_RECOVERED_KEY: String = "OVERWHELMED_RECOVERED"

const PHASE_OBSERVING: String = "OBSERVING"
const PHASE_GREETING: String = "GREETING"
const PHASE_RECOVERY: String = "RECOVERY"
const PHASE_NO_STAGE: String = "NO_STAGE"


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


# --- Outcome, tags, consequences (design §6.3 to §6.5) ---

static func _flag(history: Dictionary, key: String) -> bool:
	return history.get(key, false) == true


static func decide_outcome(history: Dictionary) -> String:
	if str(history.get("decision", "")) == "decline":
		return OUTCOME_DECLINED
	if _flag(history, "limit_reached"):
		return OUTCOME_OVERWHELMED
	if _flag(history, "contact"):
		return OUTCOME_POSITIVE_GREETING
	if _flag(history, "unease_shown") and _flag(history, "acted_before_limit"):
		return OUTCOME_SUCCESSFUL_INTERVENTION
	return OUTCOME_CALM_OBSERVATION


static func derive_tags(history: Dictionary, vocabulary: Array) -> Array[String]:
	var decision: String = str(history.get("decision", ""))
	var limit: bool = _flag(history, "limit_reached")
	var contact: bool = _flag(history, "contact")
	var held: Dictionary = {
		"asked_questions": _flag(history, "asked_experience") or _flag(history, "asked_excited"),
		"observed_first": _flag(history, "observed_before_decision"),
		"declined_politely": decision == "decline",
		"watched_from_distance": decision == "watch" or _flag(history, "watch_only"),
		"approached_gradually": decision == "greet" and _flag(history, "staged")
				and not _flag(history, "continued_while_uneasy"),
		"noticed_discomfort": _flag(history, "unease_shown") and _flag(history, "acted_before_limit"),
		# stepped_back means the player GAVE THEM MORE ROOM (Emma led Cooper back). The player
		# did not move backward, and no text may claim they did.
		"stepped_back": _flag(history, "gave_room"),
		"asked_owner": _flag(history, "asked_owner"),
		"ended_early": _flag(history, "ended") and not contact,
		"pushed_past_discomfort": limit,
		"recovered": limit and _flag(history, "recovered"),
		"greeted": contact,
		"walked_away": _flag(history, "walked_away"),
	}
	var tags: Array[String] = []
	for entry: Variant in vocabulary:
		var tag: String = str(entry)
		if held.get(tag, false) == true and not tags.has(tag):
			tags.append(tag)
	return tags


static func consequences(outcome: String, recovered: bool, consequences_cfg: Dictionary) -> Dictionary:
	var key: String = outcome
	if outcome == OUTCOME_OVERWHELMED and recovered:
		key = OUTCOME_RECOVERED_KEY
	var entry: Variant = consequences_cfg.get(key)
	if entry is Dictionary:
		return entry.duplicate(true)
	if outcome == OUTCOME_DECLINED:
		return {}
	push_warning("EncounterRules.consequences: no consequences for outcome \"%s\"" % outcome)
	return {}


# --- Menu availability ---

static func menu(state: Dictionary) -> Array[String]:
	var phase: String = str(state.get("phase", ""))
	var room: bool = state.get("has_room_behind", false) == true
	var ids: Array[String] = []
	match phase:
		PHASE_GREETING:
			var cooper: String = str(state.get("cooper_state", ""))
			if state.get("checkpoint", false) == true:
				ids.append("continue")
			if room:
				ids.append("give_room")
			if cooper == COOPER_EXCITED or cooper == COOPER_PULLING:
				ids.append("ask_owner")
			ids.append("end")
		PHASE_OBSERVING:
			ids.append("keep_watching")
			if state.get("staged", false) == true:
				ids.append("say_hi")
			ids.append("end")
		PHASE_RECOVERY:
			if room:
				ids.append("give_room")
			ids.append("ask_owner")
			ids.append("end")
		PHASE_NO_STAGE:
			ids.append("watch_here")
			ids.append("goodbye")
	return ids


# --- The once-only completion block ---

static func complete(state: Object, encounter_id: String, outcome: String, tags_flag: String,
		tags: Array, deltas: Dictionary) -> bool:
	if not state.record_encounter(encounter_id, outcome):
		return false
	var plain: Array = []
	for tag: Variant in tags:
		plain.append(str(tag))
	state.set_flag(tags_flag, plain)
	if not deltas.is_empty():
		state.puppy.apply(deltas)
	return true

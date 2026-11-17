## encounter-emma-cooper T3: EncounterRules zones, reaction tier, pressure, the puppy's reaction
## and Cooper's state machine, against the shipped tuning (EncounterDB.load_default()).
extends "res://tests/test_case.gd"

const EncounterRules := preload("res://scripts/encounter/encounter_rules.gd")
const EncounterDB := preload("res://scripts/encounter/encounter_db.gd")

const TEMPERAMENTS: Array[String] = ["curious", "cautious", "playful"]
const COOPER_STATES: Array[String] = ["CALM", "EXCITED", "PULLING", "SETTLED", "GREETING"]
const EVENTS: Array[String] = ["puppy_in_approach", "player_continues", "ask_owner", "give_room",
		"contact", "reset"]


func _db() -> EncounterDB:
	var db: EncounterDB = EncounterDB.load_default()
	assert_eq(db.get_errors().size(), 0, "shipped data loads clean")
	return db


## A stat set that adds no tier point.
func _neutral() -> Dictionary:
	return {"stress": 10, "confidence": 80, "social_comfort": 80, "energy": 80, "bond": 10}


# --- Zones ---

func test_zone_every_distance() -> void:
	var zones: Dictionary = _db().get_tuning("zones")
	var expected: Array[String] = ["close", "close", "close", "approach", "approach",
			"observation", "observation", "observation", "observation", "observation"]
	for d in 10:
		assert_eq(EncounterRules.zone_of(d, zones), expected[d], "zone at distance %d" % d)
	assert_eq(EncounterRules.ZONE_OBSERVATION, "observation")
	assert_eq(EncounterRules.ZONE_APPROACH, "approach")
	assert_eq(EncounterRules.ZONE_CLOSE, "close")


func test_distance_is_manhattan_and_diagonal_is_close() -> void:
	var zones: Dictionary = _db().get_tuning("zones")
	assert_eq(EncounterRules.distance(Vector2i(2, 3), Vector2i(2, 3)), 0)
	assert_eq(EncounterRules.distance(Vector2i(2, 3), Vector2i(5, 3)), 3)
	assert_eq(EncounterRules.distance(Vector2i(5, 3), Vector2i(2, 3)), 3)
	var diagonal: int = EncounterRules.distance(Vector2i(4, 4), Vector2i(5, 5))
	assert_eq(diagonal, 2, "a diagonal neighbor is 2")
	assert_eq(EncounterRules.zone_of(diagonal, zones), "close")
	var side: int = EncounterRules.distance(Vector2i(0, 0), Vector2i(1, 0))
	assert_eq(EncounterRules.zone_of(side, zones), "close")


# --- Tier ---

func test_tier_each_stat_edge() -> void:
	var tiers: Dictionary = _db().get_tuning("tiers")
	assert_eq(EncounterRules.tier_of(_neutral(), tiers), 0, "neutral stats give tier 0")
	# [stat, value at the edge (counts), value just past it (does not count)]
	var edges: Array = [["stress", 50, 49], ["confidence", 40, 41], ["social_comfort", 40, 41],
			["energy", 30, 31]]
	for edge in edges:
		var at: Dictionary = _neutral()
		at[edge[0]] = edge[1]
		assert_eq(EncounterRules.tier_of(at, tiers), 1, "%s at its edge counts" % edge[0])
		var past: Dictionary = _neutral()
		past[edge[0]] = edge[2]
		assert_eq(EncounterRules.tier_of(past, tiers), 0, "%s past its edge does not" % edge[0])


func test_tier_cap_and_missing_stat() -> void:
	var tiers: Dictionary = _db().get_tuning("tiers")
	var two: Dictionary = _neutral()
	two["stress"] = 60
	two["energy"] = 10
	assert_eq(EncounterRules.tier_of(two, tiers), 2)
	var all_four: Dictionary = {"stress": 100, "confidence": 0, "social_comfort": 0, "energy": 0}
	assert_eq(EncounterRules.tier_of(all_four, tiers), 2, "four conditions cap at 2")
	var three: Dictionary = {"stress": 100, "confidence": 0, "social_comfort": 0, "energy": 100}
	assert_eq(EncounterRules.tier_of(three, tiers), 2, "three conditions cap at 2")
	assert_eq(EncounterRules.tier_of({}, tiers), 0, "no stats at all is neutral")
	var no_stress: Dictionary = {"confidence": 0, "social_comfort": 80, "energy": 80}
	assert_eq(EncounterRules.tier_of(no_stress, tiers), 1, "a missing stat adds nothing")
	var lower_cap: Dictionary = tiers.duplicate()
	lower_cap["tier_cap"] = 1
	assert_eq(EncounterRules.tier_of(all_four, lower_cap), 1, "the cap comes from the tuning")


# --- Pressure ---

func test_limits_and_pressure_clamp() -> void:
	var cfg: Dictionary = _db().get_tuning("pressure")
	assert_eq(EncounterRules.overwhelm_limit(0, cfg), 3)
	assert_eq(EncounterRules.overwhelm_limit(1, cfg), 3)
	assert_eq(EncounterRules.overwhelm_limit(2, cfg), 2)
	var low: Dictionary = cfg.duplicate()
	low["overwhelm_limit_tier2"] = 1
	low["min_limit"] = 2
	assert_eq(EncounterRules.overwhelm_limit(2, low), 2, "never below min_limit")
	assert_eq(EncounterRules.add_pressure(0, 1), 1)
	assert_eq(EncounterRules.add_pressure(2, 1), 3)
	assert_eq(EncounterRules.add_pressure(1, -1), 0)
	assert_eq(EncounterRules.add_pressure(0, -1), 0, "pressure clamps at 0")
	assert_eq(EncounterRules.add_pressure(1, -5), 0)


# --- Puppy reaction and temperament ---

func test_reaction_values() -> void:
	var pt: Dictionary = _db().get_puppy_tiers()
	assert_eq(EncounterRules.puppy_reaction(0, "playful", pt), {"emote": "excited", "move": "none"})
	assert_eq(EncounterRules.puppy_reaction(0, "curious", pt), {"emote": "curious", "move": "none"})
	assert_eq(EncounterRules.puppy_reaction(0, "cautious", pt), {"emote": "curious", "move": "none"})
	assert_eq(EncounterRules.puppy_reaction(0, "unknown_id", pt), {"emote": "curious", "move": "none"})
	assert_eq(EncounterRules.puppy_reaction(1, "playful", pt), {"emote": "uneasy", "move": "none"})
	assert_eq(EncounterRules.puppy_reaction(2, "playful", pt), {"emote": "uneasy", "move": "retreat"})
	assert_eq(EncounterRules.puppy_reaction(7, "curious", pt),
			EncounterRules.puppy_reaction(2, "curious", pt), "a tier above 2 reads as 2")
	assert_eq(EncounterRules.puppy_reaction(1, "curious", {}), {"emote": "", "move": "none"})


func test_temperament_changes_only_tier0_emote() -> void:
	var db: EncounterDB = _db()
	var tiers: Dictionary = db.get_tuning("tiers")
	var pressure: Dictionary = db.get_tuning("pressure")
	var pt: Dictionary = db.get_puppy_tiers()
	var grid: Array = [[10, 80, 80, 80], [50, 80, 80, 80], [50, 40, 80, 80], [50, 40, 40, 30],
			[10, 40, 80, 20], [100, 0, 0, 0]]
	for g in grid:
		var stats: Dictionary = {"stress": g[0], "confidence": g[1], "social_comfort": g[2],
				"energy": g[3]}
		var tier: int = EncounterRules.tier_of(stats, tiers)
		var limit: int = EncounterRules.overwhelm_limit(tier, pressure)
		var base: Dictionary = EncounterRules.puppy_reaction(tier, "curious", pt)
		for t in TEMPERAMENTS:
			# tier_of and overwhelm_limit take no temperament, so the tier and limit are the same
			# for all three by construction. Recompute them per temperament to pin that.
			assert_eq(EncounterRules.tier_of(stats, tiers), tier, "%s tier" % t)
			assert_eq(EncounterRules.overwhelm_limit(tier, pressure), limit, "%s limit" % t)
			var r: Dictionary = EncounterRules.puppy_reaction(tier, t, pt)
			assert_eq(r["move"], base["move"], "%s move at tier %d" % [t, tier])
			if tier == 0:
				var want: String = "excited" if t == "playful" else "curious"
				assert_eq(r["emote"], want, "%s tier 0 emote" % t)
			else:
				assert_eq(r["emote"], base["emote"], "%s emote at tier %d" % [t, tier])


# --- Cooper ---

func test_cooper_legal_transitions_and_full_grid() -> void:
	var legal: Array = [
		["CALM", "puppy_in_approach", "EXCITED"],
		["EXCITED", "player_continues", "PULLING"],
		["EXCITED", "ask_owner", "SETTLED"],
		["PULLING", "ask_owner", "SETTLED"],
		["EXCITED", "give_room", "SETTLED"],
		["PULLING", "give_room", "SETTLED"],
		["SETTLED", "give_room", "SETTLED"],
		["CALM", "contact", "GREETING"],
		["EXCITED", "contact", "GREETING"],
		["PULLING", "contact", "GREETING"],
		["SETTLED", "contact", "GREETING"],
		["CALM", "reset", "CALM"],
		["EXCITED", "reset", "CALM"],
		["PULLING", "reset", "CALM"],
		["SETTLED", "reset", "CALM"],
		["GREETING", "reset", "CALM"],
	]
	for row in legal:
		assert_true(EncounterRules.cooper_can(row[0], row[1]), "%s + %s is legal" % [row[0], row[1]])
		assert_eq(EncounterRules.cooper_next(row[0], row[1]), row[2], "%s + %s" % [row[0], row[1]])
	# The whole 5 x 6 grid: every pair not listed is illegal and leaves the state unchanged.
	var illegal_count: int = 0
	for s in COOPER_STATES:
		for e in EVENTS:
			var listed: bool = false
			for row in legal:
				if row[0] == s and row[1] == e:
					listed = true
			if listed:
				continue
			illegal_count += 1
			assert_false(EncounterRules.cooper_can(s, e), "%s + %s is illegal" % [s, e])
			assert_eq(EncounterRules.cooper_next(s, e), s, "%s + %s leaves the state" % [s, e])
	assert_eq(illegal_count, 14, "30 pairs minus 16 legal")


func test_cooper_unknown_inputs() -> void:
	assert_eq(EncounterRules.cooper_next("CALM", "nope"), "CALM")
	assert_false(EncounterRules.cooper_can("CALM", "nope"))
	assert_eq(EncounterRules.cooper_next("BOGUS", "reset"), "BOGUS")
	assert_false(EncounterRules.cooper_can("BOGUS", "reset"))
	assert_eq(EncounterRules.cooper_next("", ""), "")


func test_cooper_constants_match_db() -> void:
	assert_eq(COOPER_STATES, EncounterDB.COOPER_STATES)
	var db_states: Array = _db().get_cooper_states().keys()
	for s in COOPER_STATES:
		assert_has(db_states, s)
	assert_eq(EncounterRules.COOPER_GREETING, "GREETING")
	assert_eq(EncounterRules.EV_RESET, "reset")

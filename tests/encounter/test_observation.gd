## encounter-emma-cooper T16: the Q observation builder (scripts/encounter/encounter_observe.gd) and
## the cue table in the shipped encounter.json. Pure checks of every row (the cue's emote kind is a
## behavior.json emote, the line is non-empty and has no digit), of matching and the neutral
## fallback, of coverage (every puppy tier and Cooper state has a row where it can occur) and of
## purity (no GameState change, no lock), then a real-dogs check: for each row a real DogController
## (npc mode for Cooper, plain for the puppy, auto_tick = false, a fresh fixture grid) is driven into
## the cue and what it shows (get_emote_text(), the step it takes, or standing still) equals the cue.
## There is no word filter here (owner decision, checkpoint 2).
extends "res://tests/test_case.gd"

const EncounterDB := preload("res://scripts/encounter/encounter_db.gd")
const Observe := preload("res://scripts/encounter/encounter_observe.gd")
const Rules := preload("res://scripts/encounter/encounter_rules.gd")
const BehaviorData := preload("res://scripts/puppy/behavior_data.gd")
const DogController := preload("res://scripts/puppy/dog_controller.gd")
const DogScene := preload("res://scenes/actors/dog/dog.tscn")
const GridMover := preload("res://scripts/core/grid_mover.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

const ZONES: Array[String] = ["observation", "approach", "close"]
const COOPER_STATES: Array[String] = ["CALM", "EXCITED", "PULLING", "SETTLED", "GREETING"]
## Zones in which each Cooper state can occur (design §6.2). Puppy tiers occur in every zone.
const COOPER_ZONES: Dictionary = {
	"CALM": ["observation", "approach", "close"],
	"EXCITED": ["observation", "approach", "close"],
	"PULLING": ["observation", "approach", "close"],
	"SETTLED": ["observation", "approach", "close"],
	"GREETING": ["close"],
}
const BOUNDS: Rect2i = Rect2i(0, 0, 12, 8)
const STEP: float = 0.02
const WAIT_MS: int = 3000
const HOME: Vector2i = Vector2i(4, 3)
const TARGET: Vector2i = Vector2i(8, 3)


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _db() -> EncounterDB:
	var db: EncounterDB = EncounterDB.load_default()
	assert_true(db.is_valid(), "the shipped encounter data loads: %s" % [db.get_errors()])
	return db


func _has_digit(text: String) -> bool:
	for c: String in text:
		if c >= "0" and c <= "9":
			return true
	return false


func _row(db: EncounterDB, id: String) -> Dictionary:
	for row: Dictionary in db.get_observations():
		if row["id"] == id:
			return row
	assert_true(false, "row %s exists" % id)
	return {}


## The view that matches `row`'s cue exactly for its own dog, and a different calm Cooper or a
## tier-0 puppy for the other dog. `zone` is the zone of the view.
func _view_for(row: Dictionary, zone: String, behavior: BehaviorData) -> Dictionary:
	var shown: Dictionary = {"emote": Observe.cue_emote_text(str(row["cue"]["emote"]), behavior),
			"move": str(row["cue"]["move"])}
	var view: Dictionary = {"zone": zone,
			"puppy": {"tier": 0, "emote": "", "move": "none"},
			"cooper": {"state": "SETTLED", "emote": "", "move": "none"}}
	if row["who"] == "puppy":
		view["puppy"] = {"tier": int(str(row["state"]).trim_prefix("tier_")), "emote": shown["emote"],
				"move": shown["move"]}
	else:
		view["cooper"] = {"state": row["state"], "emote": shown["emote"], "move": shown["move"]}
	return view


func _zones_of(row: Dictionary) -> Array[String]:
	var zone: String = str(row.get("zone", ""))
	return [zone] as Array[String] if not zone.is_empty() else ZONES


# --- Every shipped row ---

func test_every_row_has_a_drawn_cue_a_line_and_no_digit() -> void:
	var db: EncounterDB = _db()
	var behavior: BehaviorData = BehaviorData.load_default()
	var rows: Array[Dictionary] = db.get_observations()
	assert_true(rows.size() >= 9, "the table has rows: %d" % rows.size())
	for row: Dictionary in rows:
		var id: String = row["id"]
		var kind: String = str(row["cue"]["emote"])
		assert_true(kind.is_empty() or BehaviorData.is_emote_kind(kind), "%s: emote kind '%s' exists in behavior.json" % [id, kind])
		if not kind.is_empty():
			assert_false(behavior.get_emote(kind).is_empty(), "%s: the emote has text" % id)
		assert_true(str(row["cue"]["move"]) in ["none", "approach", "retreat", "still"], "%s: move is a known one" % id)
		assert_false(str(row["line"]).strip_edges().is_empty(), "%s: line is not empty" % id)
		assert_false(_has_digit(str(row["line"])), "%s: line has no digit" % id)
	for zone: String in ZONES:
		var phrase: String = str(db.get_distance_phrases()[zone])
		assert_false(phrase.strip_edges().is_empty(), "distance phrase %s is not empty" % zone)
		assert_false(_has_digit(phrase), "distance phrase %s has no digit" % zone)


func test_observe_returns_a_rows_line_for_its_cue_and_not_for_a_mismatch() -> void:
	var db: EncounterDB = _db()
	var behavior: BehaviorData = BehaviorData.load_default()
	for row: Dictionary in db.get_observations():
		var id: String = row["id"]
		var who: String = row["who"]
		for zone: String in _zones_of(row):
			var lines: Array[String] = Observe.observe(db, _view_for(row, zone, behavior))
			assert_has(lines, row["line"], "%s in %s: matching cue returns the line" % [id, zone])
			# A wrong emote text never matches.
			var bad_emote: Dictionary = _view_for(row, zone, behavior)
			bad_emote[who]["emote"] = "?" if bad_emote[who]["emote"] != "?" else "!"
			assert_false(row["line"] in Observe.observe(db, bad_emote), "%s in %s: wrong emote is skipped" % [id, zone])
			# Nothing shown never matches a row that draws an emote, and vice versa.
			var no_emote: Dictionary = _view_for(row, zone, behavior)
			no_emote[who]["emote"] = "" if not str(row["cue"]["emote"]).is_empty() else "!"
			assert_false(row["line"] in Observe.observe(db, no_emote), "%s in %s: emote presence must agree" % [id, zone])
			# A wrong move never matches.
			var bad_move: Dictionary = _view_for(row, zone, behavior)
			bad_move[who]["move"] = "retreat" if bad_move[who]["move"] != "retreat" else "approach"
			assert_false(row["line"] in Observe.observe(db, bad_move), "%s in %s: wrong move is skipped" % [id, zone])


func test_a_zone_named_row_only_matches_its_zone() -> void:
	var db: EncounterDB = _db()
	var behavior: BehaviorData = BehaviorData.load_default()
	var found: bool = false
	for row: Dictionary in db.get_observations():
		var zone: String = str(row.get("zone", ""))
		if zone.is_empty():
			continue
		found = true
		for other: String in ZONES:
			if other == zone:
				continue
			assert_false(row["line"] in Observe.observe(db, _view_for(row, other, behavior)),
					"%s does not show in %s" % [row["id"], other])
	assert_true(found, "the shipped table has a zone-named row (GREETING)")


func test_lines_come_in_order_puppy_cooper_distance() -> void:
	var db: EncounterDB = _db()
	var view: Dictionary = {"zone": "approach",
			"puppy": {"tier": 1, "emote": "...", "move": "none"},
			"cooper": {"state": "EXCITED", "emote": "!", "move": "approach"}}
	var lines: Array[String] = Observe.observe(db, view)
	assert_eq(lines.size(), 3)
	assert_eq(lines[0], _row(db, "puppy_tier1")["line"])
	assert_eq(lines[1], _row(db, "cooper_excited")["line"])
	assert_eq(lines[2], db.get_distance_phrases()["approach"])


func test_neutral_fallback_is_the_distance_phrase_alone() -> void:
	var db: EncounterDB = _db()
	var view: Dictionary = {"zone": "observation",
			"puppy": {"tier": 2, "emote": "!", "move": "approach"},
			"cooper": {"state": "GREETING", "emote": "...", "move": "retreat"}}
	var lines: Array[String] = Observe.observe(db, view)
	assert_eq(lines, [db.get_distance_phrases()["observation"]] as Array[String])
	assert_eq(Observe.observe(db, {}), [Observe.FALLBACK_LINE] as Array[String], "an empty view never gives an empty array")
	assert_false(_has_digit(Observe.FALLBACK_LINE))
	# One dog matching, the other not: that dog's line plus the distance.
	view["cooper"] = {"state": "CALM", "emote": "", "move": "still"}
	lines = Observe.observe(db, view)
	assert_eq(lines, [_row(db, "cooper_calm")["line"], db.get_distance_phrases()["observation"]] as Array[String])


func test_distance_phrase_per_zone() -> void:
	var db: EncounterDB = _db()
	var phrases: Dictionary = db.get_distance_phrases()
	assert_eq(phrases["observation"], "far apart")
	assert_eq(phrases["approach"], "a few steps apart")
	assert_eq(phrases["close"], "right next to each other")
	for zone: String in ZONES:
		var lines: Array[String] = Observe.observe(db, {"zone": zone})
		assert_eq(lines[lines.size() - 1], phrases[zone], "last line is the %s phrase" % zone)


# --- Coverage ---

func test_every_puppy_tier_and_cooper_state_has_a_row_where_it_can_occur() -> void:
	var db: EncounterDB = _db()
	var behavior: BehaviorData = BehaviorData.load_default()
	var rows: Array[Dictionary] = db.get_observations()
	# Every shown cue a puppy tier can produce: tier 0 once per emote its temperament mapping gives.
	var tiers: Dictionary = db.get_puppy_tiers()
	var wanted: Array = []  # [state, cue emote kind, move, zones]
	for tier in 3:
		var key: String = "tier_%d" % tier
		var emote: Variant = tiers[key]["emote"]
		var kinds: Array = emote.values() if emote is Dictionary else [emote]
		var seen: Dictionary = {}
		for kind: Variant in kinds:
			if not seen.has(kind):
				seen[kind] = true
				wanted.append([key, str(kind), str(tiers[key]["move"]), ZONES, "puppy"])
	assert_eq(wanted.size(), 4, "tier 0 gives two emotes, tiers 1 and 2 one each")
	var cooper_states: Dictionary = db.get_cooper_states()
	for state: String in COOPER_STATES:
		var cue: Dictionary = cooper_states[state]
		wanted.append([state, str(cue["emote"]), str(cue["move"]), COOPER_ZONES[state], "cooper"])
	for want: Array in wanted:
		for zone: String in want[3]:
			var hit: bool = false
			for row: Dictionary in rows:
				if row["who"] == want[4] and row["state"] == want[0] and str(row["cue"]["emote"]) == want[1] \
						and str(row["cue"]["move"]) == want[2] and (str(row.get("zone", "")).is_empty() or row["zone"] == zone):
					hit = true
			assert_true(hit, "a row for %s (%s, %s) in %s" % [want[0], want[1], want[2], zone])
			# And Q finds it from the real shown state.
			var view: Dictionary = {"zone": zone,
					"puppy": {"tier": 0, "emote": "", "move": "none"},
					"cooper": {"state": "SETTLED", "emote": "", "move": "none"}}
			var shown: Dictionary = {"emote": Observe.cue_emote_text(want[1], behavior), "move": want[2]}
			if want[4] == "puppy":
				shown["tier"] = int(str(want[0]).trim_prefix("tier_"))
				view["puppy"] = shown
			else:
				shown["state"] = want[0]
				view["cooper"] = shown
			assert_eq(Observe.observe(db, view).size(), 2, "Q finds %s in %s: its line and the distance" % [want[0], zone])


func test_the_tier_cues_equal_the_dogs_tier_reaction() -> void:
	# Rules.puppy_reaction is what the controller will show; each of its outputs has a row.
	var db: EncounterDB = _db()
	for temperament: String in ["playful", "curious", "cautious"]:
		for tier in 3:
			var cue: Dictionary = Rules.puppy_reaction(tier, temperament, db.get_puppy_tiers())
			var found: bool = false
			for row: Dictionary in db.get_observations():
				if row["who"] == "puppy" and row["state"] == "tier_%d" % tier and row["cue"]["emote"] == cue["emote"] \
						and row["cue"]["move"] == cue["move"]:
					found = true
			assert_true(found, "%s tier %d (%s, %s) has a row" % [temperament, tier, cue["emote"], cue["move"]])


# --- Purity ---

func test_observe_changes_no_state_and_no_lock() -> void:
	var db: EncounterDB = _db()
	var before: Dictionary = GameState.to_dict()
	var locked: bool = GameState.is_input_locked()
	var lines: Array[String] = Observe.observe(db, {"zone": "close",
			"puppy": {"tier": 2, "emote": "...", "move": "retreat"},
			"cooper": {"state": "GREETING", "emote": "!", "move": "still"}})
	assert_eq(lines.size(), 3)
	assert_eq(GameState.to_dict(), before, "GameState is unchanged")
	assert_eq(GameState.is_input_locked(), locked, "no lock was pushed or popped")
	GameState.push_input_lock("test_observation")
	Observe.observe(db, {"zone": "close"})
	assert_true(GameState.is_input_locked(), "a held lock stays held")
	GameState.pop_input_lock("test_observation")
	assert_eq(GameState.is_input_locked(), locked, "and is released only by its owner")
	assert_eq(GameState.to_dict(), before)


# --- Real dogs ---

func _new_dog() -> DogController:
	var dog: DogController = DogScene.instantiate()
	dog.auto_tick = false
	dog.get_mover().step_time = STEP
	_tree().root.add_child(dog)
	return dog


## A dog placed on `grid` at HOME facing right: Cooper (npc mode) or the plain puppy.
func _place_dog(grid: WorldGrid, who: String, db: EncounterDB) -> DogController:
	var dog: DogController = _new_dog()
	if who == "cooper":
		var info: Dictionary = db.get_dog()
		dog.configure(str(info["name"]), str(info["temperament"]), Color(str(info["color"])))
	else:
		dog.apply_temperament("playful")
		dog.dog_name = "Puppy"
	assert_true(dog.get_mover().setup(grid, HOME, Vector2i.RIGHT), "%s placed" % who)
	return dog


func _wait_still(dog: DogController) -> void:
	var deadline: int = Time.get_ticks_msec() + WAIT_MS
	while dog.get_mover().is_moving() and Time.get_ticks_msec() < deadline:
		await _tree().process_frame
	assert_false(dog.get_mover().is_moving(), "the step finished within the budget")


func test_real_dogs_show_what_every_row_says() -> void:
	var db: EncounterDB = _db()
	var behavior: BehaviorData = BehaviorData.load_default()
	for row: Dictionary in db.get_observations():
		var id: String = row["id"]
		var grid: WorldGrid = WorldGrid.from_cells(BOUNDS)
		var dog: DogController = _place_dog(grid, row["who"], db)
		var kind: String = str(row["cue"]["emote"])
		var move: String = str(row["cue"]["move"])
		# The emote.
		if kind.is_empty():
			assert_eq(dog.get_emote_text(), "", "%s: nothing shown before any reaction" % id)
		else:
			assert_true(dog.react(kind), "%s: react(%s)" % [id, kind])
			assert_eq(dog.get_emote_text(), behavior.get_emote(kind), "%s: the dog shows the cue's emote" % id)
		# The move, held like the encounter holds the dogs.
		dog.hold()
		assert_true(dog.is_held(), id)
		var start: Vector2i = dog.get_mover().cell
		if move == "approach" or move == "retreat":
			var ok: bool = dog.approach(TARGET) if move == "approach" else dog.retreat(TARGET)
			assert_true(ok, "%s: the %s step started" % [id, move])
			await _wait_still(dog)
			var gain: int = WorldGrid.manhattan(start, TARGET) - WorldGrid.manhattan(dog.get_mover().cell, TARGET)
			assert_eq(gain, 1 if move == "approach" else -1, "%s: one step %s the target" % [id, "toward" if move == "approach" else "away from"])
			assert_eq(WorldGrid.manhattan(start, dog.get_mover().cell), 1, "%s: exactly one step" % id)
		else:
			for i in 5:
				await _tree().process_frame
			assert_eq(dog.get_mover().cell, start, "%s: a held dog with no call stays put (%s)" % [id, move])
		# The emote survived the hold and the step, and Q reads the same state back.
		assert_eq(dog.get_emote_text(), Observe.cue_emote_text(kind, behavior), "%s: emote text still the cue's" % id)
		var shown: Dictionary = {"emote": dog.get_emote_text(), "move": move}
		var view: Dictionary = {"zone": _zones_of(row)[0],
				"puppy": {"tier": 0, "emote": "", "move": "none"},
				"cooper": {"state": "SETTLED", "emote": "", "move": "none"}}
		if row["who"] == "puppy":
			shown["tier"] = int(str(row["state"]).trim_prefix("tier_"))
			view["puppy"] = shown
		else:
			shown["state"] = row["state"]
			view["cooper"] = shown
		assert_has(Observe.observe(db, view), row["line"], "%s: Q describes what the real dog shows" % id)
		dog.free()

## day-flow T13 (part 2): the homecoming and the card's facts on the REAL Main (tests/day/day_env.gd). Real keys, real movement, the
## real DogController.play_homecoming() and the real end card; a walk with no encounter keeps each run short.
##
## AC-9. The puppy's Stress and Energy are set in the test setup (a documented precondition: the puppy state, never inside
## day-flow) right after the player left the house. The REAL plan is PuppyNeeds.homecoming (docs/lanes/puppy.md, design §4.7):
## Stress >= stress_high (50) lies down BESIDE the player, else Energy <= energy_low (30) lies down AT THE BED, else a SIT by the
## player (the emote follows the temperament). It maps exactly as AC-9 says, with Stress first when both hold. DayFlow's verified
## `home` is `beside`, `bed` or `sit`: it is read here from what really happened (the pose, the rest direction at the bed, the
## distance to the player) and from the words the card and the narration used for it.
##
## Facts. A walk with no discovery says nothing of one, and a control walk that really finds the hedgehog says so (so the check
## is not vacuous). A homecoming forced to fail (the puppy held by someone else, unplaced, or cut short) gives the neutral line and
## no bed, curl-up or sit claim.
extends "res://tests/test_case.gd"

const DayEnv := preload("res://tests/day/day_env.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

const CLAIM_WORDS: Array[String] = ["bed", "curl", "sat ", "sits", "settled", "rest"]
const DISCOVERY_WORDS: Array[String] = ["hedgehog", " cat", "duckling", "frog", "bunny", "found", "surprise", "discover"]
## The neutral wording of data/day/day.json for a homecoming that was not verified.
const NEUTRAL_NARRATION: String = "Biscuit is home with you."
const NEUTRAL_LINE: String = "Biscuit came home with you."


## Boots (temperament pick 0), plays the opening, walks out, then sets the stats of the precondition.
func _begin(label: String, stress: float, energy: float) -> DayEnv:
	var d := DayEnv.new()
	assert_true(await d.start(0), label + ": the game started")
	assert_true(await d.play_opening(), label + ": the opening ran")
	assert_true(await d.leave_house(), label + ": out of the door")
	d.prepare_neighborhood()
	d.set_stats(stress, energy)
	return d


func _finish(d: DayEnv, label: String) -> void:
	assert_eq(d.errors.errors, [] as Array[String], label + ": no push_error and no SCRIPT ERROR")
	await d.finish()


## The narration with the `{puppy}` placeholder filled in. The narration line reaches the player with the placeholder still in it
## (a production defect, reported in the T13 hand-off and asserted alone in test_the_narration_line_names_the_puppy), so every
## other check compares this plain text and does not depend on that defect.
func _plain(text: Variant) -> String:
	return str(text).replace("{puppy}", "Biscuit")


func _near(a: Vector2i, b: Vector2i) -> bool:
	return WorldGrid.manhattan(a, b) <= 2


func _assert_no_claim(out: Dictionary, label: String) -> void:
	var texts: Array = [_plain(out["narration"])] + out["lines"].slice(1, 2)  # the narration and line 2: the homecoming's words
	for text: Variant in texts:
		var lower: String = str(text).to_lower()
		for word: String in CLAIM_WORDS:
			assert_false(lower.contains(word), label + ": no homecoming claim (%s) in: %s" % [word, lower])


# --- AC-9 ------------------------------------------------------------------------------------------------------------------

func test_high_stress_lies_down_beside_the_player() -> void:
	var label: String = "AC-9 high stress"
	var d: DayEnv = await _begin(label, 80.0, 80.0)
	var out: Dictionary = await d.complete_walk(self, label)
	assert_true(out["ok"], label + ": the walk ended")
	assert_eq(out["pose"], "lie_down", label + ": the puppy lies down")
	assert_eq(out["rest"], Vector2i.ZERO, label + ": not resting at the bed")
	assert_true(_near(out["puppy_cell"], out["player_cell"]), label + ": beside the player: %s and %s" % [out["puppy_cell"], out["player_cell"]])
	assert_eq(_plain(out["narration"]), "Biscuit curls up near you.", label + ": the verified home is `beside`")
	assert_eq(out["lines"][1], "Biscuit came home and curled up near you.", label + ": the card says the same")
	await _finish(d, label)


func test_low_energy_lies_down_at_the_bed() -> void:
	var label: String = "AC-9 low energy"
	var d: DayEnv = await _begin(label, 10.0, 10.0)
	var out: Dictionary = await d.complete_walk(self, label)
	assert_true(out["ok"], label + ": the walk ended")
	assert_eq(out["pose"], "lie_down", label + ": the puppy lies down")
	assert_true(out["rest"] != Vector2i.ZERO, label + ": resting beside the bed (the puppy lane's evidence): %s" % [out["rest"]])
	assert_eq(_plain(out["narration"]), "Biscuit wanders over to its bed and settles in to rest.", label + ": the verified home is `bed`")
	assert_eq(out["lines"][1], "Biscuit came home and rested at its bed.", label + ": the card says the same")
	await _finish(d, label)


func test_neither_high_stress_nor_low_energy_sits_by_the_player() -> void:
	var label: String = "AC-9 neither"
	var d: DayEnv = await _begin(label, 10.0, 80.0)
	var out: Dictionary = await d.complete_walk(self, label)
	assert_true(out["ok"], label + ": the walk ended")
	assert_eq(out["pose"], "sit", label + ": the puppy sits")
	assert_true(_near(out["puppy_cell"], out["player_cell"]), label + ": beside the player: %s and %s" % [out["puppy_cell"], out["player_cell"]])
	assert_eq(_plain(out["narration"]), "Biscuit sits down beside you, happy to be home.", label + ": the verified home is `sit`")
	assert_eq(out["lines"][1], "Biscuit came home and sat down beside you, happy to be home.", label + ": the card says the same")
	await _finish(d, label)


func test_stress_comes_first_when_the_puppy_is_also_tired() -> void:
	var label: String = "AC-9 stressed and tired"
	var d: DayEnv = await _begin(label, 80.0, 10.0)
	var out: Dictionary = await d.complete_walk(self, label)
	assert_true(out["ok"], label + ": the walk ended")
	assert_eq(out["pose"], "lie_down", label + ": lies down")
	assert_eq(out["rest"], Vector2i.ZERO, label + ": beside the player, not at the bed: stress outranks energy in PuppyNeeds.homecoming")
	assert_eq(_plain(out["narration"]), "Biscuit curls up near you.", label + ": `beside`")
	await _finish(d, label)


## The homecoming narration is the held line the player reads: it must name the puppy, never show the raw `{puppy}` slot.
## Today DayFlow says DayData.get_homecoming_line(home) without expanding it (the card's title is expanded, the narration is not).
func test_the_narration_line_names_the_puppy() -> void:
	var label: String = "narration"
	var d: DayEnv = await _begin(label, 10.0, 80.0)
	var out: Dictionary = await d.complete_walk(self, label)
	assert_true(out["ok"], label + ": the walk ended")
	assert_false(str(out["narration"]).contains("{"), label + ": no raw slot in the narration the player reads: " + str(out["narration"]))
	assert_true(str(out["narration"]).contains("Biscuit"), label + ": the narration names the puppy: " + str(out["narration"]))
	await _finish(d, label)


# --- A walk with no discovery, and the control that has one ----------------------------------------------------------------

func test_a_walk_with_no_discovery_mentions_none_anywhere() -> void:
	var label: String = "no discovery"
	var d: DayEnv = await _begin(label, 20.0, 80.0)
	for flag: String in ["hedgehog", "cat", "duckling", "frog", "bunny"]:
		assert_false(GameState.get_flag("walk.discovered." + flag, false) == true, label + ": %s not found" % flag)
	var out: Dictionary = await d.complete_walk(self, label)
	assert_true(out["ok"], label + ": the walk ended")
	var texts: Array = [_plain(out["narration"]), out["title"]] + out["lines"]
	for text: Variant in texts:
		var lower: String = str(text).to_lower()
		for word: String in DISCOVERY_WORDS:
			assert_false(lower.contains(word), label + ": no discovery word (%s) in: %s" % [word, lower])
	await _finish(d, label)


## The control: the hedgehog in the front yard is really discovered with the player's E, and then the card says so.
func test_a_walk_that_finds_the_hedgehog_says_so() -> void:
	var label: String = "control: the hedgehog"
	var d: DayEnv = await _begin(label, 20.0, 80.0)
	assert_true(await d.walk_to_cell(Vector2i(4, 8)), label + ": next to the hedgehog")
	await d.env.turn_toward(Vector2i.LEFT)
	await d.env.talk(1)
	assert_eq(GameState.get_flag("walk.discovered.hedgehog", false), true, label + ": the discovery was recorded by its own node")
	var out: Dictionary = await d.complete_walk(self, label)
	assert_true(out["ok"], label + ": the walk ended")
	var joined: String = " ".join(out["lines"]).to_lower()
	assert_true(joined.contains("hedgehog"), label + ": the card names the hedgehog: " + joined)
	await _finish(d, label)


# --- A homecoming forced to fail -----------------------------------------------------------------------------------------------

func _assert_neutral(out: Dictionary, label: String) -> void:
	assert_true(out["ok"], label + ": the walk still ended")
	assert_eq(_plain(out["narration"]), NEUTRAL_NARRATION, label + ": the neutral narration")
	assert_eq(out["lines"][1], NEUTRAL_LINE, label + ": the neutral homecoming line on the card")
	_assert_no_claim(out, label)


func test_a_puppy_held_by_someone_else_gets_the_neutral_line() -> void:
	var label: String = "held by someone else"
	var d: DayEnv = await _begin(label, 80.0, 10.0)  # a plan exists (beside), but it cannot run
	var out: Dictionary = await d.complete_walk(self, label, func() -> void:
		d.puppy().hold())
	_assert_neutral(out, label)
	assert_true(d.puppy().is_held(), label + ": the puppy is still held by its other owner (nothing took it over)")
	await _finish(d, label)


func test_an_unplaced_puppy_gets_the_neutral_line() -> void:
	var label: String = "unplaced"
	var d: DayEnv = await _begin(label, 80.0, 10.0)
	var out: Dictionary = await d.complete_walk(self, label, func() -> void:
		d.puppy().get_mover().release())  # off the grid: play_homecoming() answers ""
	_assert_neutral(out, label)
	await _finish(d, label)


## The homecoming is cut short: the puppy is far from the player and walks at the real pace (0.2 s a step), the player's
## setup releases it mid-walk, so its pose never arrives and the capped wait (6 unpaused seconds,
## DayFlow.HOMECOMING_WAIT_SECONDS) ends with `none`.
func test_a_homecoming_cut_short_gets_the_neutral_line() -> void:
	var label: String = "cut short"
	# Energy stays high: a TIRED puppy released from a hold lies down by itself (its own idle pose), which is not a cut-short one.
	var d: DayEnv = await _begin(label, 80.0, 80.0)
	var far_away := func() -> void:
		d.puppy().get_mover().step_time = 0.2
		await d.env.wait_until(func() -> bool: return not d.puppy().get_mover().is_moving())
		var placed: bool = false
		for cell: Vector2i in [Vector2i(1, 1), Vector2i(10, 1), Vector2i(1, 7), Vector2i(10, 7), Vector2i(3, 3)]:
			if WorldGrid.manhattan(cell, d.env.player_cell()) >= 5 and d.puppy().get_mover().place(cell):
				placed = true
				break
		assert_true(placed, label + ": the puppy was put far from the player")
	var cut := func() -> void:
		assert_true(await d.env.wait_until(func() -> bool: return d.puppy().get_mover().is_moving()), label + ": the puppy is on its way")
		assert_true(d.puppy().release(), label + ": the homecoming held the puppy, and it was released mid-walk")
	var out: Dictionary = await d.complete_walk(self, label, far_away, cut)
	_assert_neutral(out, label)
	await _finish(d, label)

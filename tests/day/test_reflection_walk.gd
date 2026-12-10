## The walk line (reflection-m2 T5, design §3.4): the park and the surprises found, read from the walk flags the real
## game writes (`walk.arrived_park`, `walk.discovered.<id>`) through the real `ReflectionSources` (tests/day/reflection_fixtures.gd).
## The line says only what was found, never a count or a score (no digit), hints at ONE surprise still out there with the
## data's own hint, never claims "every surprise" unless all are found, and never claims the park without the flag.
extends "res://tests/test_case.gd"

const Fixtures := preload("res://tests/day/reflection_fixtures.gd")
const DayData := preload("res://scripts/day/day_data.gd")
const ClaimLint := preload("res://tests/day/claim_lint.gd")

const NONE: String = "<none>"
const HINT_CAT: String = "Someone is watching the street from the crosswalk."


func _walk(found: Array, park: bool) -> String:
	var w := Fixtures.new()
	w.find(found)
	if park:
		w.arrive_at_park()
	var text: String = str(w.lines().get("walk", NONE))
	w.free_all()
	return text


func test_nothing_found_and_no_park_is_silent() -> void:
	assert_eq(_walk([], false), NONE, "no walk line, no 'you found nothing'")


func test_the_park_alone() -> void:
	assert_eq(_walk([], true), "You walked Biscuit all the way to the park.")


func test_some_surprises_without_the_park() -> void:
	assert_eq(_walk(["hedgehog"], false), "You and Biscuit found a hedgehog, and there are more surprises out there. " + HINT_CAT)
	assert_eq(_walk(["hedgehog", "cat"], false), "You and Biscuit found a hedgehog and a cat, and there are more surprises out there. Something small is paddling on the east side of the pond.")
	assert_eq(_walk(["hedgehog", "cat", "duckling"], false), "You and Biscuit found a hedgehog, a cat and a duckling, and there are more surprises out there. Something is sitting very still on the west side of the pond.")


func test_the_hint_is_the_first_missing_one_in_the_datas_order() -> void:
	assert_eq(_walk(["cat"], false), "You and Biscuit found a cat, and there are more surprises out there. Something prickly is curled up in a front yard, west of the path.")
	assert_eq(_walk(["bunny", "frog", "duckling", "hedgehog"], false), "You and Biscuit found a hedgehog, a duckling, a frog and a bunny, and there are more surprises out there. " + HINT_CAT, "names and hint follow the data's order, not the order found")


func test_some_surprises_with_the_park() -> void:
	assert_eq(_walk(["cat"], true), "You took Biscuit to the park and found a cat, and there are more surprises out there. Something prickly is curled up in a front yard, west of the path.")


func test_every_surprise() -> void:
	var all: Array = ["hedgehog", "cat", "duckling", "frog", "bunny"]
	assert_eq(_walk(all, false), "You and Biscuit found every surprise on the walk: a hedgehog, a cat, a duckling, a frog and a bunny.")
	assert_eq(_walk(all, true), "You took Biscuit all the way to the park and found every surprise along the way: a hedgehog, a cat, a duckling, a frog and a bunny.")
	assert_false(_walk(all, true).contains("more surprises"), "nothing left to hint at")


func test_an_id_the_data_does_not_know_is_not_a_discovery() -> void:
	assert_eq(_walk(["unicorn"], false), NONE, "only the data's discoveries count")
	assert_eq(_walk(["unicorn", "cat"], false), "You and Biscuit found a cat, and there are more surprises out there. Something prickly is curled up in a front yard, west of the path.")


func test_only_exact_true_counts_as_found_or_arrived() -> void:
	var w := Fixtures.new()
	w.state.set_flag("walk.discovered.cat", "yes")
	w.state.set_flag("walk.discovered.frog", 1)
	w.state.set_flag("walk.arrived_park", "true")
	assert_false(w.lines().has("walk"), "strings and numbers are not facts")
	w.free_all()


func test_no_digit_no_count_and_the_linter_agrees() -> void:
	var data: DayData = DayData.load_default()
	for found: Array in [[], ["cat"], ["cat", "frog"], ["hedgehog", "cat", "duckling", "frog", "bunny"]]:
		for park: bool in [false, true]:
			var w := Fixtures.new()
			w.find(found)
			if park:
				w.arrive_at_park()
			var text: String = str(w.lines(data).get("walk", ""))
			for c: String in "0123456789":
				assert_false(text.contains(c), "no digit: " + text)
			assert_eq(ClaimLint.lint_pages(w.sources(data), data), [] as Array[String], "linter: %s park=%s" % [str(found), park])
			w.free_all()


func test_the_walk_line_sits_on_the_along_page_and_the_legacy_summary_keeps_it() -> void:
	var w := Fixtures.new()
	w.find(["cat"])
	w.arrive_at_park()
	var along: Dictionary = {}
	for page: Dictionary in w.pages():
		if page["id"] == "along":
			along = page
	assert_true(not along.is_empty(), "an along page exists for a walk with a find")
	assert_true("walk" in (along["explain"] as Array).map(func(e: Dictionary) -> String: return e["line"]), "the walk line is on it")
	w.free_all()

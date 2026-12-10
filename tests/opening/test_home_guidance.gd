## home-actions T10: the preparation checklist (HomeGuide). The pure lines tick each item from the HomeProgress flags in ANY order and add the ready line only when
## nothing is missing; the node is on screen only in the house, after the opening intro, with no dialogue, no input lock and no pause, and is gone on a return to
## the title; it writes nothing (no flag, no stat, no lock). Every wait has a budget.
extends "res://tests/test_case.gd"

const Env := preload("res://tests/opening/opening_env.gd")
const HomeGuide := preload("res://scripts/menus/home_guide.gd")
const HomeProgress := preload("res://scripts/menus/home_progress.gd")

const NO_LOCKS: PackedStringArray = []


## A router stand-in that says the current scene is outdoors.
class _Outdoors extends Node:
	func get_current_scene_id() -> String:
		return "neighborhood"


func _state_with(flags: Dictionary) -> Node:
	var gs: Node = preload("res://scripts/core/game_state.gd").new()
	for id: String in flags:
		gs.set_flag(id, flags[id])
	return gs


# --- the lines (pure) --------------------------------------------------------------------------------------

func test_nothing_done_shows_three_unticked_items_and_no_ready_line() -> void:
	var gs: Node = _state_with({})
	var lines: PackedStringArray = HomeGuide.lines_for("Biscuit", gs)
	assert_eq(lines, PackedStringArray([
		"Before the walk (any order):", "[ ] Say hello to Biscuit", "[ ] Give Biscuit breakfast", "[ ] Get the leash"]))
	gs.free()


func test_each_item_ticks_on_its_own_flag_in_any_order() -> void:
	var order: Array = [[HomeProgress.LEASH, HomeProgress.MEET, HomeProgress.FOOD], [HomeProgress.FOOD, HomeProgress.LEASH, HomeProgress.MEET],
			[HomeProgress.MEET, HomeProgress.FOOD, HomeProgress.LEASH]]
	for items: Array in order:
		var gs: Node = _state_with({})
		var ticked: Array[String] = []
		for item: String in items:
			gs.set_flag(HomeProgress.FLAGS[item], true)
			ticked.append(item)
			var lines: PackedStringArray = HomeGuide.lines_for("Biscuit", gs)
			for i: int in HomeProgress.ORDER.size():
				var done: bool = HomeProgress.ORDER[i] in ticked
				assert_true(lines[i + 1].begins_with("[x]" if done else "[ ]"), "%s after %s: line %d" % [items, ticked, i + 1])
			assert_eq(lines.size(), 4 if ticked.size() < 3 else 5, "the ready line comes only when all three are done")
		assert_eq(HomeGuide.lines_for("Biscuit", gs)[-1], "Ready: the front door")
		gs.free()


func test_only_a_real_true_ticks_an_item() -> void:
	var gs: Node = _state_with({"day1.met_puppy": "true", "day1.fed_puppy": 1, "day1.has_leash": true})
	var lines: PackedStringArray = HomeGuide.lines_for("Biscuit", gs)
	assert_true(lines[1].begins_with("[ ]") and lines[2].begins_with("[ ]") and lines[3].begins_with("[x]"), "%s" % [lines])
	gs.free()


func test_the_text_says_nothing_is_required_first_and_names_no_order() -> void:
	var gs: Node = _state_with({})
	var text: String = " ".join(HomeGuide.lines_for("Biscuit", gs)).to_lower()
	gs.free()
	assert_has(text, "any order")
	for word: String in ["first", "then", "before you", "must", "need to"]:
		assert_false(word in text, "no ordering word: %s" % word)


# --- the node ----------------------------------------------------------------------------------------------

func _guide(env: Env) -> HomeGuide:
	return env.main.get_opening().get_guide()


func test_the_guide_shows_in_the_house_hides_during_dialogue_locks_pause_and_outdoors_and_writes_nothing() -> void:
	var env := Env.new()
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"], "the game started")
	var guide: HomeGuide = _guide(env)
	assert_true(guide != null and guide.is_active(), "the guide is on after the opening intro")
	await env.frames(3)
	assert_true(guide.is_showing(), "shown in the house")
	assert_has(guide.get_text(), "[ ] Say hello to Biscuit")
	assert_has(guide.get_text(), "any order")
	var flags: Dictionary = GameState.flags.duplicate(true)
	var stats: Dictionary = GameState.puppy.to_dict()
	# A dialogue hides it, closing the dialogue brings it back.
	env.ui.play_dialogue("test.guide", "", PackedStringArray(["A line."]), "test.guide", env.player)
	await env.frames(3)
	assert_true(env.ui.is_dialogue_open(), "a dialogue is open")
	assert_false(guide.is_showing(), "hidden during a dialogue")
	assert_true(await env.finish_dialogue(), "the dialogue closed")
	await env.frames(3)
	assert_true(guide.is_showing(), "back after it")
	# Any input lock (a home action run holds `home_action`, the pause menu `pause`) hides it.
	GameState.push_input_lock("home_action")
	await env.frames(2)
	assert_false(guide.is_showing(), "hidden while a home action holds its lock")
	GameState.pop_input_lock("home_action")
	await env.frames(2)
	assert_true(guide.is_showing())
	env.tree().paused = true
	await env.frames(2)
	assert_false(guide.is_showing(), "hidden while the tree is paused")
	env.tree().paused = false
	await env.frames(2)
	assert_true(guide.is_showing())
	# Progress shows as the flags change, in any order, and the ready line appears last.
	GameState.set_flag("day1.has_leash", true)
	await env.frames(2)
	assert_has(guide.get_text(), "[x] Get the leash")
	assert_has(guide.get_text(), "[ ] Say hello to Biscuit")
	assert_false("Ready" in guide.get_text())
	# Outdoors it is hidden, back in the house it is shown again.
	var real_router: Node = guide.router
	var outdoors := _Outdoors.new()
	guide.router = outdoors  # the walk prompt of a real exit would hide it too; this isolates the scene rule
	await env.frames(3)
	assert_false(guide.is_showing(), "hidden outdoors")
	guide.router = real_router
	outdoors.free()
	await env.frames(3)
	assert_true(guide.is_showing(), "shown again in the house")
	GameState.set_flag("day1.fed_puppy", true)
	GameState.set_flag("day1.met_puppy", true)
	await env.frames(2)
	assert_has(guide.get_text(), "Ready: the front door")
	# The guide wrote nothing of its own.
	var after: Dictionary = GameState.flags.duplicate(true)
	for id: String in ["day1.has_leash", "day1.fed_puppy", "day1.met_puppy"]:
		after.erase(id)
	assert_eq(after, flags, "no flag was written by the guide")
	# Once the walk has started (DayFlow writes `day1.walk_started`) the pre-walk checklist never returns, e.g. back in the house after the outing.
	GameState.set_flag("day1.walk_started", true)
	await env.frames(3)
	assert_false(guide.is_showing(), "hidden after the walk started")
	GameState.flags.erase("day1.walk_started")
	assert_eq(GameState.puppy.to_dict(), stats, "no stat changed")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "no lock was left")
	await env.free_all()


func test_the_guide_is_gone_on_a_return_to_the_title_and_not_shown_on_the_title() -> void:
	var env := Env.new()
	var log: Dictionary = await env.start_game(0)
	assert_true(log["ok"], "the game started")
	var guide: HomeGuide = _guide(env)
	await env.frames(3)
	assert_true(guide.is_showing())
	assert_true(await env.main.return_to_title(), "returned to the title")
	await env.frames(3)
	assert_false(guide.is_active(), "inactive after a return to the title")
	assert_false(guide.is_showing(), "not shown on the title")
	await env.free_all()

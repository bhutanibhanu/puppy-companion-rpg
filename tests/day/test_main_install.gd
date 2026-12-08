## day-flow T12: Main._install_day() (design §9). MENU mode installs the DayFlow child with the router, the UI
## (the injected one), a puppy getter bound to Main.get_puppy, the encounter director, a card hand-off and
## `game_started` connected; QUICK installs nothing; the install order (dialogue, npcs, encounters, day, then the first
## go_to) is unchanged; a second `_install_day()` keeps one child; the real card is a child of Main whose "Back to
## the menu" is a safe false while no game is running (T17: it goes through `request_return_to_title`); and nothing leaks after Main is freed (children, the
## input lock, the connections on the Events autoload). Uses the real-Main environment of tests/opening (a fresh
## router and UI, the autoloads stay idle). "Quit" is never activated: it would quit the test run.
extends "res://tests/test_case.gd"

const Env := preload("res://tests/opening/opening_env.gd")
const Main := preload("res://scripts/core/main.gd")
const DayFlow := preload("res://scripts/day/day_flow.gd")
const EndCard := preload("res://scripts/day/end_card.gd")

const TITLE: String = "Biscuit's first walk"
const LINES: Array[String] = ["One.", "Two.", "Three.", "Four."]


func _menu(m: Main) -> void:
	m.start_mode = Main.StartMode.MENU


func _day_count(main: Main) -> int:
	var n: int = 0
	for child: Node in main.get_children():
		if child is DayFlow:
			n += 1
	return n


func _names(main: Main) -> Array[String]:
	var names: Array[String] = []
	for child: Node in main.get_children():
		names.append(String(child.name))
	return names


## How many callables the autoload bus holds on each signal the day lane listens to, in one array.
func _bus_connections() -> Array[int]:
	return [
		Events.scene_changed.get_connections().size(),
		Events.dialogue_started.get_connections().size(),
		Events.dialogue_ended.get_connections().size(),
		Events.world_phase_changed.get_connections().size(),
	]


func test_menu_mode_installs_a_wired_day_flow() -> void:
	var env := Env.new()
	assert_true(await env.boot(_menu), "booted")
	var main: Main = env.main
	var day: DayFlow = main.get_day_flow()
	assert_true(day != null, "MENU installs the day flow")
	if day == null:
		await env.free_all()
		return
	assert_eq(String(day.name), "DayFlow", "named DayFlow")
	assert_true(day.get_parent() == main, "a child of Main")
	assert_true(day.router == env.router, "the router is Main's router")
	assert_true(day.ui == env.ui, "the UI is Main's injected UI")
	assert_true(day.puppy_getter.is_valid(), "a puppy getter")
	assert_true(day.puppy_getter.call() == main.get_puppy(), "the getter is bound to Main.get_puppy")
	assert_true(main.get_puppy() != null, "the puppy exists (outside the tree before the first swap)")
	assert_true(day.encounter_director == main.get_encounter_director(), "the encounter director")
	assert_true(main.get_encounter_director() != null, "and it exists")
	assert_true(day.show_card.is_valid(), "a card hand-off")
	assert_eq(day.playtime_log_path, DayFlow.DEFAULT_PLAYTIME_LOG, "the playtime log path stays the default")
	assert_true(main.game_started.is_connected(day.on_game_started), "game_started is wired to the clock start")
	assert_eq(_listeners_of(main, day), 1, "and it is connected exactly once (other lanes, such as audio, listen too)")
	await env.free_all()


func test_game_started_true_starts_the_clock_once_and_false_does_not() -> void:
	var env := Env.new()
	assert_true(await env.boot(_menu), "booted")
	var day: DayFlow = env.main.get_day_flow()
	var wall_reads: Array[int] = [0]
	day.get_clock().wall_source = func() -> float:
		wall_reads[0] += 1
		return 100.0
	env.main.game_started.emit(false)
	assert_eq(wall_reads[0], 0, "a failed start does not start the clock")
	env.main.game_started.emit(true)
	assert_eq(wall_reads[0], 1, "game_started(true) starts the clock")
	env.main.game_started.emit(true)
	assert_eq(wall_reads[0], 1, "a second start does not restart it")
	await env.free_all()


func test_install_order_is_unchanged_and_the_day_flow_exists_before_the_first_go_to() -> void:
	var env := Env.new()
	var at_swap: Array[Dictionary] = []
	var wall_reads: Array[int] = [0]
	var on_scene := func(scene_id: String) -> void:
		var main: Main = env.main
		at_swap.append({
			"scene": scene_id,
			"day": main != null and main.get_day_flow() != null and main.get_day_flow().is_inside_tree(),
			"names": _names(main) if main != null else [],
		})
	Events.scene_changed.connect(on_scene)
	var log: Dictionary = await env.start_game(0, _menu, func() -> void:
		env.main.get_day_flow().get_clock().wall_source = func() -> float:
			wall_reads[0] += 1
			return 5.0)
	Events.scene_changed.disconnect(on_scene)
	assert_true(log["ok"], "the game started")
	assert_eq(log["started"], [true], "game_started fired once")
	assert_true(not at_swap.is_empty(), "a scene was swapped in")
	if not at_swap.is_empty():
		var first: Dictionary = at_swap[0]
		assert_eq(first["scene"], "house", "the first go_to is the house")
		assert_true(first["day"], "the day flow was installed before the first go_to")
		var names: Array = first["names"]
		var dialogue_at: int = names.find("DialogueDirector")
		var npc_at: int = names.find("NpcDirector")
		var encounter_at: int = names.find("EncounterDirector")
		var day_at: int = names.find("DayFlow")
		assert_true(dialogue_at >= 0 and dialogue_at < npc_at and npc_at < encounter_at and encounter_at < day_at,
				"child order DialogueDirector, NpcDirector, EncounterDirector, DayFlow: %s" % [names])
	assert_eq(wall_reads[0], 1, "the real game_started (after the first go_to) started the clock once")
	await env.free_all()


func test_quick_mode_has_no_day_flow() -> void:
	var env := Env.new()
	assert_true(await env.boot(func(m: Main) -> void: m.start_mode = Main.StartMode.QUICK), "booted")
	assert_true(env.main.get_day_flow() == null, "QUICK installs no day flow")
	assert_eq(_day_count(env.main), 0, "no DayFlow child")
	await env.free_all()


func test_install_day_twice_keeps_one_child_and_one_connection() -> void:
	var env := Env.new()
	assert_true(await env.boot(_menu), "booted")
	var main: Main = env.main
	var first: DayFlow = main.get_day_flow()
	main._install_day()
	main._install_day()
	assert_true(main.get_day_flow() == first, "the same node")
	assert_eq(_day_count(main), 1, "one DayFlow child")
	assert_eq(_listeners_of(main, first), 1, "DayFlow stays connected to game_started once")
	await env.free_all()


func test_no_leaks_after_main_is_freed() -> void:
	var before: Array[int] = _bus_connections()
	var saved_locks: PackedStringArray = GameState.get_input_lock_reasons()
	var env := Env.new()
	assert_true(await env.boot(_menu), "booted")
	var day: DayFlow = env.main.get_day_flow()
	var during: Array[int] = _bus_connections()
	assert_true(during[0] > before[0], "DayFlow listens to scene_changed while Main lives")
	# A card in the tree too: it must go with Main and give its lock back.
	day.show_card.call(TITLE, LINES)
	var card: EndCard = null
	for child: Node in env.main.get_children():
		if child is EndCard:
			card = child
	assert_true(card != null, "the card is a child of Main")
	assert_true(card != null and card.is_open(), "and it is open")
	assert_has(GameState.get_input_lock_reasons(), "day_end", "the card holds its lock")
	env.main.queue_free()
	await env.frames(3)
	assert_false(is_instance_valid(day), "DayFlow freed with Main")
	assert_false(is_instance_valid(card), "the card freed with Main")
	assert_eq(GameState.get_input_lock_reasons(), saved_locks, "the card's lock is gone")
	await env.free_all()
	assert_eq(_bus_connections(), before, "no Events connection leaked (scene_changed, dialogue_*, world_phase_changed)")


func test_the_card_back_entry_is_a_safe_false_when_no_game_is_running() -> void:
	var env := Env.new()
	assert_true(await env.boot(_menu), "booted")
	var main: Main = env.main
	assert_false(main.can_return_to_title(), "precondition: at the title no game is running, so a return is refused (T17)")
	main.get_day_flow().show_card.call(TITLE, LINES)
	var card: EndCard = null
	for child: Node in main.get_children():
		if child is EndCard:
			card = child
	assert_true(card != null and card.is_open(), "the card is up")
	if card == null:
		await env.free_all()
		return
	assert_eq(card.get_beat(), 1, "beat 1")
	await env.press(KEY_ENTER)  # Continue
	assert_eq(card.get_beat(), 2, "beat 2")
	assert_eq(card.get_list().get_current_id(), "back", "the cursor starts on Back to the menu")
	await env.press(KEY_ENTER)  # Back to the menu: Main.request_return_to_title refuses (no game is running)
	assert_true(card.is_open(), "the card stays up when going back is not possible")
	assert_true(env.ui.is_toast_visible(), "a toast says it could not go back, on Main's injected UI")
	assert_has(GameState.get_input_lock_reasons(), "day_end", "the lock is unchanged")
	await env.free_all()


## How many connections of Main.game_started belong to `day` (audio-m1's director listens to it as well).
func _listeners_of(main: Main, day: DayFlow) -> int:
	var count: int = 0
	for connection: Dictionary in main.game_started.get_connections():
		if (connection["callable"] as Callable).get_object() == day:
			count += 1
	return count

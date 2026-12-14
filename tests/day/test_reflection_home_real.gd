## reflection-m2 T10, the REAL home-actions path (completed, repeated, cancelled, blocked): the production feeding action on the real Main
## (QUICK start, the real HomeActions with the real driver at a 4x sequence clock, the real UI and real keys, as in
## tests/opening/test_home_feeding.gd), then the card's home line read by the real ReflectionSources and ReflectionRules from the REAL
## GameState. What L4 publishes is read, never written, here:
##   completed: `home.fed.result = ate` and `day1.fed_puppy`, so the card says "You fed Biscuit." (a proven claim);
##   repeated:  a second E on the bowl starts no run and writes nothing new, so the card is unchanged;
##   cancelled: Esc at the ask writes nothing, so the card makes no claim about food;
##   blocked:   a boxed-in puppy writes nothing ("Not right now."), so the card makes no claim about food.
## The other actions (first meeting, toy, rest, leash) are covered with the published names in tests/day/test_reflection_home_actions.gd
## and, through the real MENU opening, in tests/day/test_complete_outing.gd (the card names "fed it" and "clipped the leash on it").
extends "res://tests/test_case.gd"

const Env := preload("res://tests/opening/opening_env.gd")
const Main := preload("res://scripts/core/main.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const HomeActions := preload("res://scripts/menus/home_actions.gd")
const HomeProps := preload("res://scripts/menus/home_props.gd")
const DogController := preload("res://scripts/puppy/dog_controller.gd")
const DayData := preload("res://scripts/day/day_data.gd")
const NpcMemory := preload("res://scripts/npc/npc_memory.gd")
const ReflectionSources := preload("res://scripts/day/reflection_sources.gd")
const ReflectionRules := preload("res://scripts/day/reflection_rules.gd")
const Fixtures := preload("res://tests/day/reflection_fixtures.gd")

const BOWL_FRONT: Vector2i = Vector2i(10, 2)
const SCALE: float = 4.0
const FED: String = "day1.fed_puppy"
const NO_LOCKS: PackedStringArray = []
const NONE: String = "<none>"


func _quick(env: Env) -> bool:
	env.home_instant = false
	env.home_tick_scale = SCALE
	return await env.boot(func(m: Main) -> void: m.start_mode = Main.StartMode.QUICK)


func _to_the_bowl(env: Env) -> void:
	var arrived: bool = await env.walk_to(BOWL_FRONT)
	if not arrived:
		arrived = await env.walk_to(BOWL_FRONT)
	assert_true(arrived, "walked to the bowl")
	await env.turn_toward(Vector2i.UP)


## The home line the real engine builds from the REAL GameState right now ("<none>" when it says nothing).
func _home_line() -> String:
	var memory := NpcMemory.new(GameState, Events)
	var sources: Dictionary = ReflectionSources.collect(GameState, memory, Fixtures.FakeDb.new(), GameState.puppy, "bed", DayData.load_default())
	for page: Dictionary in ReflectionRules.build_pages(sources, DayData.load_default(), true):
		for i: int in range(page["lines"].size()):
			if page["explain"][i]["line"] == "home_did":
				return str(page["lines"][i])
	return NONE


func _ask(env: Env) -> void:
	await env.press(KEY_E)
	var guard: int = 0
	while (env.ui.is_dialogue_open() or env.ui.is_choice_open()) and guard < 12:
		await env.press(KEY_1 if env.ui.is_choice_open() else KEY_E)
		guard += 1
	await env.frames(1)


func test_a_completed_feeding_and_its_repeat() -> void:
	var env := Env.new()
	assert_true(await _quick(env), "QUICK booted")
	var actions: HomeActions = env.main.get_home_actions()
	await _to_the_bowl(env)
	assert_eq(_home_line(), NONE, "before anything: the card says nothing about home")
	await _ask(env)
	assert_true(await env.wait_until(func() -> bool: return actions.get_phase() != HomeActions.ACTING), "the run left ACTING")
	var shown: PackedStringArray = []
	await env.finish_home_action(shown)
	await env.frames(2)
	assert_eq(actions.get_last_outcome(), "committed", "the feeding committed")
	assert_eq(GameState.get_flag("home.fed.result"), "ate", "L4 published home.fed.result = ate")
	var line: String = _home_line()
	assert_eq(line, "You fed Biscuit.", "completed: the card says the puppy was fed (the first phrase names the puppy)")
	# repeated: the second visit starts no run, writes nothing, the card is unchanged
	var started: int = actions.get_started_count()
	var flags: Dictionary = GameState.flags.duplicate(true)
	var second: PackedStringArray = await env.talk(1)
	assert_true(second.size() >= 1, "the already-fed line was shown")
	assert_eq(actions.get_started_count(), started, "no second run")
	assert_eq(GameState.flags, flags, "no flag changed")
	assert_eq(_home_line(), line, "repeated: the card is unchanged")
	await env.free_all()


func test_a_cancelled_feeding_makes_no_claim() -> void:
	var env := Env.new()
	assert_true(await _quick(env), "QUICK booted")
	var actions: HomeActions = env.main.get_home_actions()
	await _to_the_bowl(env)
	await env.press(KEY_E)
	var guard: int = 0
	while (env.ui.is_dialogue_open() or env.ui.is_choice_open()) and guard < 12:
		await env.press(KEY_ESCAPE if env.ui.is_choice_open() else KEY_E)
		guard += 1
	await env.frames(2)
	assert_eq(actions.get_started_count(), 0, "Esc at the ask started no run")
	assert_eq(GameState.get_flag(FED), null, "nothing written")
	assert_eq(GameState.get_flag("home.fed.result"), null, "no published fact")
	assert_eq(_home_line(), NONE, "cancelled: no claim about food")
	await env.free_all()


func test_a_blocked_feeding_makes_no_claim() -> void:
	var env := Env.new()
	assert_true(await _quick(env), "QUICK booted")
	var actions: HomeActions = env.main.get_home_actions()
	await _to_the_bowl(env)
	var probe := HomeProps.new()
	assert_true(probe.bind(env.router.get_world()), "the bowl props bind")
	var grid: WorldGrid = env.router.get_world().call("get_grid")
	var dog: DogController = env.puppy()
	var blockers: Array[Node] = []
	var cells: Array[Vector2i] = [BOWL_FRONT + Vector2i.DOWN]
	for d: Vector2i in WorldGrid.DIRECTIONS_4:
		cells.append(probe.get_bowl_cell() + d)
	for c: Vector2i in cells:
		if grid.in_bounds(c) and not grid.is_blocked(c, dog):
			var blocker := Node.new()
			assert_true(grid.occupy(blocker, c), "boxed in at %s" % c)
			blockers.append(blocker)
	await _ask(env)
	assert_true(await env.wait_until(func() -> bool: return actions.get_phase() == HomeActions.IDLE), "the run ended")
	assert_eq(actions.get_last_outcome(), "blocked", "blocked")
	assert_eq(GameState.get_flag(FED), null, "nothing written")
	assert_eq(GameState.get_flag("home.fed.result"), null, "no published fact")
	assert_eq(_home_line(), NONE, "blocked: no claim about food")
	assert_eq(GameState.get_input_lock_reasons(), NO_LOCKS, "no stuck lock")
	for blocker: Node in blockers:
		grid.vacate(blocker)
		blocker.free()
	await env.free_all()

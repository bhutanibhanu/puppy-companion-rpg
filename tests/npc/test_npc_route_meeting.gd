## npc-m5 T5 (D-190), is Mrs. Wilson NATURALLY MET on the ordinary house-to-park walk? Two parts, labelled.
## (1) SCENARIOS from the simulated timeline (a SIMULATION, tests/npc/route_sim.gd: her route with the player parked away, so her timeline is
## unperturbed by notices; real step times: the player's 0.15 s, hers 0.30 s). A scripted player walks the default route from `spawn:from_house`
## to the park gate (outbound, starting at t = 3, 20, 45, 75 s after the neighborhood was entered) and back from the gate to the house (return,
## starting at t = 120, 240, 360, 480 s). For every walk the test records, over the player's steps, where she is: ON SCREEN (inside a 30 x 17 cell
## window around the player: an ESTIMATE of the camera's view, not read from the camera), IN NOTICE RANGE (Manhattan <= 2, her notice radius), and
## WITHIN REACH (a static path of <= 5 steps from the player to a walkable cell next to her: the player could walk up and face her). It requires
## WITHIN REACH at some step in >= 3 of the 4 outbound and >= 3 of the 4 return timings, and REVISIT: in every 60 s window of the first ten minutes
## she is within 5 cells (Manhattan) of the outbound corridor at some moment. The thresholds are probes, never lowered to pass; no guarantee is claimed
## for every player timing. The table goes to $NPC_M5_SCRATCH (default /tmp/npc-m5) as route_meeting.md (the evidence). Emma is reported, not asserted.
## (2) ONE LIVE, KEY-DRIVEN approach and talk with both routines RUNNING (the real Main, real keys through Input.parse_input_event, the player on real
## 0.15 s steps, her real 0.30 s routine on the director's own clock): the player walks up to her, presses E, reads her conversation and leaves it
## with Esc, and her route goes on afterwards.
extends "res://tests/test_case.gd"

const RouteSim := preload("res://tests/npc/route_sim.gd")
const EncounterFixture := preload("res://tests/encounter/encounter_fixture.gd")
const GridPath := preload("res://scripts/npc/grid_path.gd")
const NpcActor := preload("res://scripts/npc/npc_actor.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const NeighborhoodScene := preload("res://scenes/world/neighborhood.tscn")

const SECONDS: float = 600.0
const PLAYER_STEP_S: float = 0.15
const OUTBOUND_STARTS: Array[float] = [3.0, 20.0, 45.0, 75.0]
const RETURN_STARTS: Array[float] = [120.0, 240.0, 360.0, 480.0]
const SCREEN_HALF: Vector2i = Vector2i(15, 8)  # a 30 x 17 window: an estimate
const NOTICE_RADIUS: int = 2
const REACH_STEPS: int = 5
const REVISIT_CELLS: int = 5
const WINDOW_S: float = 60.0


## The player's walk as [cell per step] (index 0 = the start cell): shortest static paths through the via cells in order, doors avoided. The
## default house-to-park walk MODELLED here goes down the front path to the north sidewalk, east along it to the west crosswalk and across it
## to the gate; a plain shortest path would cut straight down across the road, which a player who follows the sidewalk and crosswalk does not.
func _walk(grid: WorldGrid, via: Array[Vector2i], avoid: Array[Vector2i]) -> Array[Vector2i]:
	var out: Array[Vector2i] = [via[0]]
	for i: int in range(1, via.size()):
		out.append_array(GridPath.find_path(grid, via[i - 1], via[i], avoid))
	return out


func _reach(grid: WorldGrid, from: Vector2i, npc: Vector2i) -> int:
	var best: int = 1 << 30
	for n: Vector2i in WorldGrid.neighbors4(npc):
		if not grid.in_bounds(n) or grid.is_solid(n):
			continue
		if n == from:
			return 0
		var path: Array[Vector2i] = GridPath.find_path(grid, from, n)
		if not path.is_empty():
			best = mini(best, path.size())
	return best


## {screen: bool, notice: bool, reach: bool, best_reach: int, first_reach_s: float} for one NPC over one walk.
func _scenario(grid: WorldGrid, sim: Dictionary, key: String, walk: Array[Vector2i], start_s: float) -> Dictionary:
	var out: Dictionary = {"screen": false, "notice": false, "reach": false, "best_reach": 1 << 30, "first_reach_s": -1.0}
	var log: Array = sim[key]
	for k: int in walk.size():
		var t: float = start_s + float(k) * PLAYER_STEP_S
		var npc: Vector2i = log[mini(int(t / float(sim["dt"])), log.size() - 1)]
		var p: Vector2i = walk[k]
		if absi(npc.x - p.x) <= SCREEN_HALF.x and absi(npc.y - p.y) <= SCREEN_HALF.y:
			out["screen"] = true
		if WorldGrid.manhattan(npc, p) <= NOTICE_RADIUS:
			out["notice"] = true
		var r: int = _reach(grid, p, npc)
		out["best_reach"] = mini(out["best_reach"], r)
		if r <= REACH_STEPS and not out["reach"]:
			out["reach"] = true
			out["first_reach_s"] = t
	return out


func test_she_is_naturally_met_on_the_house_to_park_walk_and_comes_back_around() -> void:
	var sim: Dictionary = await RouteSim.baseline(self, SECONDS)
	assert_true(sim["ok"], "the simulation ran")
	if not sim["ok"]:
		return
	var world: Node = NeighborhoodScene.instantiate()
	var grid: WorldGrid = world.call("get_grid")
	var avoid: Array[Vector2i] = NpcActor.reserved_cells(world)
	var spawn: Vector2i = world.call("get_marker_cell", "spawn:from_house")
	var gate: Vector2i = (world.call("get_marker_cells", "area:park_arrival") as Array)[0]
	var sidewalk_west: Vector2i = Vector2i(spawn.x, 9)  # where the front path meets the north sidewalk
	var crosswalk_top: Vector2i = Vector2i(gate.x, 9)
	var crosswalk_bottom: Vector2i = Vector2i(gate.x, 12)
	var out_walk: Array[Vector2i] = _walk(grid, [spawn, sidewalk_west, crosswalk_top, crosswalk_bottom, gate] as Array[Vector2i], avoid)
	var back_walk: Array[Vector2i] = _walk(grid, [gate, crosswalk_bottom, crosswalk_top, sidewalk_west, spawn] as Array[Vector2i], avoid)
	assert_true(out_walk.size() > 10 and back_walk.size() > 10, "the walks exist (%d and %d cells)" % [out_walk.size(), back_walk.size()])
	var md: PackedStringArray = ["# Mrs. Wilson on the house-to-park walk (SIMULATED timeline, player parked away in the sim; scripted player, 0.15 s steps)", "",
			"Player walk (modelled): spawn %s -> north sidewalk -> west crosswalk -> park gate %s (%d steps outbound), and back. Screen = 30x17 cell window ESTIMATE; notice = Manhattan <= 2; reach = static path <= 5 steps to a cell beside her." % [spawn, gate, out_walk.size() - 1], "",
			"| walk | start t (s) | she on screen | in notice range | within reach (<=5) | best reach (steps) | first reach at t (s) | Emma within reach |", "|---|---|---|---|---|---|---|---|"]
	var met: Dictionary = {"outbound": 0, "return": 0}
	for pair: Array in [["outbound", OUTBOUND_STARTS, out_walk], ["return", RETURN_STARTS, back_walk]]:
		for start: float in pair[1]:
			var w: Dictionary = _scenario(grid, sim, "wilson", pair[2], start)
			var e: Dictionary = _scenario(grid, sim, "emma", pair[2], start)
			if w["reach"]:
				met[pair[0]] += 1
			md.append("| %s | %.0f | %s | %s | %s | %s | %s | %s |" % [pair[0], start, w["screen"], w["notice"], w["reach"],
					w["best_reach"] if w["best_reach"] < (1 << 29) else "none", ("%.1f" % w["first_reach_s"]) if w["reach"] else "-", e["reach"]])
	md.append("")
	md.append("Met (within reach at some step): outbound %d of 4, return %d of 4 (required: >= 3 each)." % [met["outbound"], met["return"]])
	assert_true(met["outbound"] >= 3, "outbound: within reach in %d of 4 timings (>= 3 required)" % met["outbound"])
	assert_true(met["return"] >= 3, "return: within reach in %d of 4 timings (>= 3 required)" % met["return"])
	# Revisit: every 60 s window of the first ten minutes has a moment with her within 5 cells of the outbound corridor.
	var windows_ok: int = 0
	var window_lines: PackedStringArray = []
	var log: Array = sim["wilson"]
	var per_window: int = int(WINDOW_S / float(sim["dt"]))
	for w: int in int(SECONDS / WINDOW_S):
		var first_t: float = -1.0
		for i: int in range(w * per_window, mini((w + 1) * per_window, log.size())):
			var near: bool = false
			for c: Vector2i in out_walk:
				if WorldGrid.manhattan(log[i], c) <= REVISIT_CELLS:
					near = true
					break
			if near:
				first_t = float(i + 1) * float(sim["dt"])
				break
		assert_true(first_t >= 0.0, "revisit: in the window %d-%d s she comes within %d cells of the corridor" % [w * 60, (w + 1) * 60, REVISIT_CELLS])
		if first_t >= 0.0:
			windows_ok += 1
		window_lines.append("| %d-%d | %s |" % [w * 60, (w + 1) * 60, ("%.1f" % first_t) if first_t >= 0.0 else "never"])
	md.append("")
	md.append("Revisit (within %d cells of the outbound corridor, per 60 s window): %d of %d windows." % [REVISIT_CELLS, windows_ok, int(SECONDS / WINDOW_S)])
	md.append("| window (s) | first moment (s) |")
	md.append("|---|---|")
	md.append_array(window_lines)
	for line: String in md:
		print("[route_meeting] " + line)
	RouteSim.write_log("route_meeting.md", "\n".join(md) + "\n")
	world.free()


# --- The live, key-driven approach and talk with her routine running ------------------------------------------------------------

func _key(action: StringName) -> void:
	var events: Array[InputEvent] = InputMap.action_get_events(action)
	assert_false(events.is_empty(), "the action %s has a key" % action)
	if events.is_empty():
		return
	var down: InputEvent = events[0].duplicate()
	down.set("pressed", true)
	Input.parse_input_event(down)
	await EncounterFixture.wait_frames(self, 1)
	var up: InputEvent = events[0].duplicate()
	up.set("pressed", false)
	Input.parse_input_event(up)
	await EncounterFixture.wait_frames(self, 1)


func _cell(f: Dictionary, actor: Node) -> Vector2i:
	return (f["grid"] as WorldGrid).get_cell(actor)


func _distance(f: Dictionary) -> int:
	return WorldGrid.manhattan(_cell(f, f["player"]), _cell(f, f["wilson"]))


## Real steps (planned again before each one, she moves) until the player stands next to her. True when it got there.
func _walk_up(f: Dictionary, budget_steps: int = 200) -> bool:
	var grid: WorldGrid = f["grid"]
	for i: int in budget_steps:
		if _distance(f) == 1:
			return true
		var ui: Node = f["ui"]
		if ui.is_dialogue_open():
			await _key(&"interact")
			continue
		var at: Vector2i = _cell(f, f["player"])
		var best: Array[Vector2i] = []
		for next: Vector2i in WorldGrid.neighbors4(_cell(f, f["wilson"])):
			if not grid.in_bounds(next) or grid.is_blocked(next):
				continue
			var path: Array[Vector2i] = GridPath.find_path(grid, at, next)
			if (path.size() > 0 or next == at) and (best.is_empty() or path.size() < best.size()):
				best = path
		if best.is_empty():
			await EncounterFixture.wait_frames(self, 5)
			continue
		await EncounterFixture.step_player(f, best[0] - at)
	return _distance(f) == 1


func test_a_live_key_driven_approach_and_talk_with_her_routine_running() -> void:
	var f: Dictionary = await EncounterFixture.build(self, {"keep_main_director": true, "emma_ticks": false, "dogs_tick": false})
	assert_true(f["ok"], "the real boot path built")
	if not f["ok"]:
		await EncounterFixture.dispose(f)
		return
	var main: Node = f["main"]
	var dd: Node = main.get_dialogue_director()
	dd.ui = f["ui"]
	(f["ui"] as Node).set_dialogue_handler(dd.handle)
	var wilson: Node = main.get_npc_director().get_npc("mrs_wilson")
	assert_true(wilson != null, "she is outside")
	if wilson == null:
		dd.ui = UI
		await EncounterFixture.dispose(f)
		return
	f["wilson"] = wilson
	wilson.auto_tick = true  # her REAL routine, on the director's own clock, at her data's 0.30 s pace
	wilson.get_mover().step_time = float(wilson.get_def()["step_time_s"])
	f["player_mover"].step_time = PLAYER_STEP_S
	await EncounterFixture.settle(f)
	f["player_mover"].place(Vector2i(17, 9), Vector2i.LEFT)
	f["puppy"].get_mover().place(Vector2i(18, 9))
	f["puppy"].follow.reset()
	var opened: bool = false
	for attempt: int in 3:
		if not await _walk_up(f):
			continue
		var toward: Vector2i = _cell(f, wilson) - _cell(f, f["player"])
		if f["player_mover"].facing != toward:
			await EncounterFixture.step_player(f, toward)  # a blocked step only turns
		await _key(&"interact")
		var ui: Node = f["ui"]
		opened = await EncounterFixture.wait_until(self, func() -> bool: return ui.is_dialogue_open(), 2.0)
		if opened:
			break
	assert_true(opened, "walking up on real steps and pressing E opened her conversation while her routine ran")
	if opened:
		var ui: Node = f["ui"]
		var deadline: int = Time.get_ticks_msec() + 8000
		while ui.is_dialogue_open() and Time.get_ticks_msec() < deadline:
			if ui.is_choice_open():
				await _key(&"cancel")
			else:
				await _key(&"interact")
		assert_false(ui.is_dialogue_open(), "she was left cleanly (the dialogue closed)")
		await EncounterFixture.wait_frames(self, 2)
		assert_false(GameState.is_input_locked(), "no input lock left (%s)" % [GameState.get_input_lock_reasons()])
		assert_false(wilson.get_interactable().is_busy(), "her interactable is free")
		# Her route goes on: she leaves the cell she stood on within her longest dwell plus a notice, after the player walked away.
		var here: Vector2i = _cell(f, wilson)
		f["player_mover"].place(Vector2i(46, 17))
		var moved: bool = await EncounterFixture.wait_until(self, func() -> bool: return _cell(f, wilson) != here, 16.0)
		assert_true(moved, "her route goes on after the talk (she left %s)" % [here])
	dd.ui = UI
	await EncounterFixture.dispose(f)

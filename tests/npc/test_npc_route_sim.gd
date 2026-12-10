## npc-m5 T5 (D-190), the LONG SIMULATION of the two routes (a labelled SIMULATION, see tests/npc/route_sim.gd: real Main, world, NpcActors, NpcRoutine and
## GridMovers; one shared clock, fixed dt 0.05 s, step tweens advanced by the same dt; the player parked far away). 600 simulated seconds (10 minutes; the plan asks for >= 5).
## Measured and asserted for each of Emma and Mrs. Wilson: every stop is reached; the longest time on one cell is within the longest dwell of her route
## plus 2.0 s (the block-retry and resume bound: blocked_retry_s 0.5 x 2 retries + resume_delay_s 0.5, plus a tick); she is on the move for more than 35 %
## of the ticks (a provisional probe, never lowered to pass); the pair never ends a tick within 2 cells (Manhattan) of each other; no cell changes by
## more than one cell between ticks (nothing teleports). The (tick, cell) log of both goes to $NPC_M5_SCRATCH (default /tmp/npc-m5) as route_sim_*.csv
## for the evidence. Then two runs with a second actor parked ON Mrs. Wilson's route (her stop cell, and the cell before it): a blocked step only turns,
## no NPC cell changes except by a started step, nothing teleports, she never stands on the blocker, and she still reaches her flower beds.
extends "res://tests/test_case.gd"

const RouteSim := preload("res://tests/npc/route_sim.gd")
const NpcDB := preload("res://scripts/npc/npc_db.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const NeighborhoodScene := preload("res://scenes/world/neighborhood.tscn")

const SECONDS: float = 600.0
const RETRY_BOUND_S: float = 2.0
const MIN_MOVING_FRACTION: float = 0.35


func _route(npc_id: String) -> Dictionary:
	var world: Node = NeighborhoodScene.instantiate()
	var def: Dictionary = NpcDB.load_default().get_def(npc_id)
	var route: Dictionary = NpcDB.resolve_route(def, world)
	world.free()
	assert_true(route["ok"], "%s's route resolves" % npc_id)
	var stops: Array[Vector2i] = []
	var longest_dwell: float = 0.0
	for wp: Dictionary in route["waypoints"]:
		stops.append(wp["cell"])
		longest_dwell = maxf(longest_dwell, float(wp.get("wait_s", 0.0)))
	return {"stops": stops, "dwell": longest_dwell}


func _longest_stay_s(log: Array, dt: float) -> float:
	var longest: int = 1
	var run: int = 1
	for i: int in range(1, log.size()):
		run = run + 1 if log[i] == log[i - 1] else 1
		longest = maxi(longest, run)
	return float(longest) * dt


func _moving_fraction(moving: Array) -> float:
	var n: int = 0
	for m: Variant in moving:
		if m:
			n += 1
	return float(n) / float(maxi(moving.size(), 1))


func _csv(sim: Dictionary, key: String) -> String:
	var lines: PackedStringArray = ["t_s,x,y,moving"]
	var log: Array = sim[key]
	var moving: Array = sim[key + "_moving"]
	for i: int in log.size():
		lines.append("%.2f,%d,%d,%d" % [float(i + 1) * float(sim["dt"]), log[i].x, log[i].y, 1 if moving[i] else 0])
	return "\n".join(lines) + "\n"


func test_both_routes_run_ten_simulated_minutes_and_always_keep_moving() -> void:
	var sim: Dictionary = await RouteSim.baseline(self, SECONDS)
	assert_true(sim["ok"], "the simulation ran")
	if not sim["ok"]:
		return
	assert_eq(sim["errors"], PackedStringArray(), "no NPC jumped between ticks")
	assert_eq(sim["ticks"], int(SECONDS / sim["dt"]), "600 simulated seconds")
	RouteSim.write_log("route_sim_emma.csv", _csv(sim, "emma"))
	RouteSim.write_log("route_sim_wilson.csv", _csv(sim, "wilson"))
	var summary: PackedStringArray = ["[route_sim] SIMULATION, one shared clock, fixed dt %.2f s, %d simulated seconds, player parked away" % [sim["dt"], int(SECONDS)]]
	for pair: Array in [["emma", "emma"], ["wilson", "mrs_wilson"]]:
		var key: String = pair[0]
		var info: Dictionary = _route(pair[1])
		var log: Array = sim[key]
		for stop: Vector2i in info["stops"]:
			assert_true(stop in log, "%s reaches %s within 10 simulated minutes" % [key, stop])
		var stay: float = _longest_stay_s(log, sim["dt"])
		var bound: float = float(info["dwell"]) + RETRY_BOUND_S
		assert_true(stay <= bound, "%s: the longest time on one cell %.1f s is within the longest dwell %.1f s + %.1f s" % [key, stay, info["dwell"], RETRY_BOUND_S])
		var frac: float = _moving_fraction(sim[key + "_moving"])
		assert_true(frac > MIN_MOVING_FRACTION, "%s moves %.0f %% of the time (> 35 %%)" % [key, frac * 100.0])
		summary.append("[route_sim] %s: longest stay %.1f s (bound %.1f), moving (a step in progress) %.0f %% of ticks, %d stops all reached" % [key, stay, bound, frac * 100.0, info["stops"].size()])
	var closest: int = 1 << 30
	for i: int in sim["ticks"]:
		closest = mini(closest, WorldGrid.manhattan(sim["emma"][i], sim["wilson"][i]))
	assert_true(closest > 2, "the pair never ends a tick within 2 cells of each other (closest %d)" % closest)
	summary.append("[route_sim] closest the pair ever ended a tick: %d cells (Manhattan)" % closest)
	for line: String in summary:
		print(line)
	RouteSim.write_log("route_sim_summary.txt", "\n".join(summary) + "\n")


func _blocked_run(blocker: Vector2i, label: String) -> void:
	var sim: Dictionary = await RouteSim.run(self, 240.0, {"blocker_cell": blocker})
	assert_true(sim["ok"], label + ": the simulation ran")
	if not sim["ok"]:
		return
	assert_eq(sim["errors"], PackedStringArray(), label + ": nothing teleported or was pushed (no cell changed by more than one)")
	assert_false(blocker in sim["wilson"], label + ": she never stands on the blocker")
	assert_false(blocker in sim["emma"], label + ": nor does Emma")
	assert_true(Vector2i(27, 8) in sim["wilson"], label + ": she still reaches her flower beds past the blocker")
	assert_true(_longest_stay_s(sim["wilson"], sim["dt"]) <= 6.0 + RETRY_BOUND_S + 3.0, label + ": she is not stuck")
	print("[route_sim] %s: longest stay %.1f s, moving %.0f %%" % [label, _longest_stay_s(sim["wilson"], sim["dt"]), _moving_fraction(sim["wilson_moving"]) * 100.0])


func test_a_second_actor_on_her_stop_cell_is_waited_for_politely() -> void:
	await _blocked_run(Vector2i(22, 9), "blocker on north_sidewalk")


func test_a_second_actor_on_the_cell_before_her_stop_is_waited_for_politely() -> void:
	await _blocked_run(Vector2i(21, 9), "blocker beside north_sidewalk")

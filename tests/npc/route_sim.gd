## A helper, NOT a test (the runner only loads tests/**/test_*.gd): the labelled SIMULATION of Emma and Mrs. Wilson on the real neighborhood
## (npc-m5 T5, design 4.1). SIMULATION, not play: the real Main, world, NpcDirector actors, NpcRoutine and GridMovers are used, but time is driven by
## the test: the director's gate and both NPCs' own _process are off and NO frame runs during the loop. Each iteration advances ONE shared clock by a
## FIXED dt (default 0.05 s): each NPC's step tween is paused and advanced by exactly dt with Tween.custom_step (the private `_tween` of GridMover is
## read only for that), then the NPC's routine is ticked with the same dt. So the routine clock and the mover clock are the same clock, a step takes the
## data's real 0.30 s, and 600 simulated seconds cost no frames. The player is parked far away (nobody notices anybody), the puppy stands by the player,
## Cooper stands where the director put him (he does not follow here: it is a route test, not a companion test).
## run(test_case, seconds, options) -> {ok, dt, ticks, emma / wilson: Array[Vector2i] (the mover's cell after each tick; a step's target from its
##   start), emma_moving / wilson_moving: Array[bool] (a step in progress after the tick), blocker (cell or NO_CELL), errors}
##   options: dt (float, 0.05), blocker_cell (Vector2i): a bare parked actor on that cell for the whole run.
## baseline(test_case, seconds) -> the same Dictionary for the plain run, computed once per process and cached (the logs are plain data).
## write_log(name, text): writes to $NPC_M5_SCRATCH (default /tmp/npc-m5) when that folder exists (the evidence tables); never fails a test.
extends RefCounted

const EncounterFixture := preload("res://tests/encounter/encounter_fixture.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

const DT: float = 0.05
const PARKED_PLAYER: Vector2i = Vector2i(45, 17)

static var _cache: Dictionary = {}


static func run(tc: Object, seconds: float, options: Dictionary = {}) -> Dictionary:
	var dt: float = float(options.get("dt", DT))
	var out: Dictionary = {"ok": false, "dt": dt, "ticks": 0, "emma": [] as Array[Vector2i], "wilson": [] as Array[Vector2i],
			"emma_moving": [] as Array[bool], "wilson_moving": [] as Array[bool], "blocker": options.get("blocker_cell", WorldGrid.NO_CELL), "errors": PackedStringArray()}
	var f: Dictionary = await EncounterFixture.build(tc, {})
	if not f["ok"]:
		await EncounterFixture.dispose(f)
		return out
	var director: Node = f["main"].get_npc_director()
	director.set_process(false)
	var emma: Node = f["emma"]
	var wilson: Node = director.get_npc("mrs_wilson")
	if wilson == null:
		tc.call("assert_true", false, "route_sim: Mrs. Wilson is outside")
		await EncounterFixture.dispose(f)
		return out
	var movers: Array = []
	for npc: Node in [emma, wilson]:
		npc.auto_tick = false
		npc.get_mover().step_time = float(npc.get_def().get("step_time_s", 0.30))  # the data's own pace (the fixture sets 0.02 for its tests)
		movers.append(npc.get_mover())
	f["player_mover"].place(PARKED_PLAYER)
	f["puppy"].get_mover().place(PARKED_PLAYER + Vector2i(1, 0))
	f["puppy"].follow.reset()
	var blocker: Node2D = null
	if out["blocker"] != WorldGrid.NO_CELL:
		blocker = Node2D.new()
		var bm := GridMover.new()
		bm.name = "GridMover"
		blocker.add_child(bm)
		f["world"].get_node("Actors").add_child(blocker)
		tc.call("assert_true", bm.setup(f["grid"], out["blocker"]), "route_sim: the blocker stands on %s" % [out["blocker"]])
	# Both NPCs restart at their first stop (the director put them there on the scene entry).
	var ticks: int = int(round(seconds / dt))
	var prev: Array[Vector2i] = [emma.get_mover().cell, wilson.get_mover().cell]
	for i: int in ticks:
		for mover: GridMover in movers:
			var tween: Variant = mover.get("_tween")
			if tween != null and (tween as Tween).is_valid():
				(tween as Tween).pause()
				(tween as Tween).custom_step(dt)
		emma.tick(dt)
		wilson.tick(dt)
		(out["emma"] as Array[Vector2i]).append(emma.get_mover().cell)
		(out["wilson"] as Array[Vector2i]).append(wilson.get_mover().cell)
		(out["emma_moving"] as Array[bool]).append(emma.get_mover().is_moving())
		(out["wilson_moving"] as Array[bool]).append(wilson.get_mover().is_moving())
		# A cell changes only by a started step, one cell at a time: nothing teleports and nobody is pushed.
		var now: Array[Vector2i] = [emma.get_mover().cell, wilson.get_mover().cell]
		for k: int in 2:
			if WorldGrid.manhattan(prev[k], now[k]) > 1:
				(out["errors"] as PackedStringArray).append("tick %d: NPC %d jumped %s -> %s" % [i, k, prev[k], now[k]])
		prev = now
	out["ticks"] = ticks
	out["ok"] = true
	if blocker != null:
		blocker.get_node("GridMover").release()
		blocker.free()
	await EncounterFixture.dispose(f)
	return out


static func baseline(tc: Object, seconds: float) -> Dictionary:
	if _cache.has(seconds):
		return _cache[seconds]
	var result: Dictionary = await run(tc, seconds)
	if result["ok"]:
		_cache[seconds] = result
	return result


static func write_log(file_name: String, text: String) -> void:
	var dir: String = OS.get_environment("NPC_M5_SCRATCH")
	if dir.is_empty():
		dir = "/tmp/npc-m5"
	if not DirAccess.dir_exists_absolute(dir):
		return
	var file := FileAccess.open(dir.path_join(file_name), FileAccess.WRITE)
	if file != null:
		file.store_string(text)
		file.close()

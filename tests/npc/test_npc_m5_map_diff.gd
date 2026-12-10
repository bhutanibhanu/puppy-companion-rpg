## npc-m5 T4 (D-190): the neighborhood map changed by exactly four additive waypoint markers and nothing else. The map as it was on `main` before
## this lane is committed as tests/fixtures/npc/neighborhood_before_npc_m5.json; every cell's tile id, solidity and marker set is compared with it
## and only the four named cells may differ, each only by its one new marker (the tile stays). Also: the discovery props, signs, doors, spawn and
## the park gate stay reachable from spawn:from_house with an NPC standing on any one of the route stops, no stop is a door/spawn cell or adjacent to
## one, and no stop lies inside area:encounter.
extends "res://tests/test_case.gd"

const AsciiMap := preload("res://scripts/world/ascii_map.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

const NOW: String = "res://data/maps/neighborhood.json"
const BEFORE: String = "res://tests/fixtures/npc/neighborhood_before_npc_m5.json"

const NEW_MARKERS: Dictionary = {
	Vector2i(10, 7): "waypoint:front_yard",
	Vector2i(22, 9): "waypoint:north_sidewalk",
	Vector2i(27, 8): "waypoint:flower_beds",
	Vector2i(25, 12): "waypoint:sidewalk_east",
}

## Props and signs that must stay usable: each needs a walkable neighbor reachable from the house door.
const PROPS: Array[String] = ["object:discovery_cat", "object:discovery_hedgehog", "object:discovery_duckling", "object:discovery_frog",
		"object:discovery_bunny", "object:sign", "object:park_sign"]


func _markers_by_cell(map: AsciiMap) -> Dictionary:
	var out: Dictionary = {}
	var markers: Dictionary = map.get_markers()
	for name: String in markers:
		for cell: Vector2i in markers[name]:
			if not out.has(cell):
				out[cell] = []
			(out[cell] as Array).append(name)
	for cell: Variant in out:
		(out[cell] as Array).sort()
	return out


func _reachable(map: AsciiMap, start: Vector2i, blocked: Array[Vector2i] = []) -> Dictionary:
	var seen: Dictionary = {}
	if not map.is_walkable(start) or start in blocked:
		return seen
	var queue: Array[Vector2i] = [start]
	seen[start] = true
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		for next: Vector2i in WorldGrid.neighbors4(cell):
			if not seen.has(next) and not next in blocked and map.is_walkable(next):
				seen[next] = true
				queue.append(next)
	return seen


func test_only_the_four_new_markers_differ_from_the_map_before_npc_m5() -> void:
	var before: AsciiMap = AsciiMap.load_file(BEFORE)
	var now: AsciiMap = AsciiMap.load_file(NOW)
	assert_eq(before.get_errors(), PackedStringArray(), "the saved baseline map is valid")
	assert_eq(now.get_errors(), PackedStringArray(), "the current map is valid")
	assert_eq(now.get_size(), before.get_size(), "same size")
	var before_markers: Dictionary = _markers_by_cell(before)
	var now_markers: Dictionary = _markers_by_cell(now)
	var size: Vector2i = now.get_size()
	var changed: Array[Vector2i] = []
	for y: int in size.y:
		for x: int in size.x:
			var cell := Vector2i(x, y)
			assert_eq(now.get_tile_id(cell), before.get_tile_id(cell), "tile id at %s" % [cell])
			assert_eq(now.is_solid(cell), before.is_solid(cell), "solidity at %s" % [cell])
			if now_markers.get(cell, []) != before_markers.get(cell, []):
				changed.append(cell)
	changed.sort()
	var expected: Array[Vector2i] = []
	for cell: Vector2i in NEW_MARKERS:
		expected.append(cell)
	expected.sort()
	assert_eq(changed, expected, "exactly the four named cells carry a different marker set")
	for cell: Vector2i in NEW_MARKERS:
		assert_eq(before_markers.get(cell, []), [], "%s had no marker before" % [cell])
		assert_eq(now_markers.get(cell, []), [NEW_MARKERS[cell]], "%s has exactly its new marker" % [cell])


func test_props_signs_door_spawn_and_gate_stay_reachable_with_an_npc_on_any_stop() -> void:
	var now: AsciiMap = AsciiMap.load_file(NOW)
	var spawn: Vector2i = now.get_marker_cell("spawn:from_house")
	var stops: Array[Vector2i] = []
	for name: String in now.get_markers():
		if name.begins_with("waypoint:"):
			stops.append(now.get_marker_cell(name))
	assert_eq(stops.size(), 12, "twelve stops")
	var targets: Array[Vector2i] = []
	for name: String in PROPS:
		assert_true(now.has_marker(name), "%s exists" % name)
		for cell: Vector2i in now.get_marker_cells(name):
			targets.append(cell)
	targets.append(now.get_marker_cell("door:player_house"))
	for cell: Vector2i in now.get_marker_cells("area:park_arrival"):
		targets.append(cell)
	for blocked_stop: Vector2i in stops:
		var reach: Dictionary = _reachable(now, spawn, [blocked_stop] as Array[Vector2i])
		for target: Vector2i in targets:
			var ok: bool = reach.has(target)
			if not ok:  # a solid prop or door: it must have a reachable walkable neighbor
				for n: Vector2i in WorldGrid.neighbors4(target):
					if reach.has(n):
						ok = true
						break
			assert_true(ok, "%s stays reachable with an NPC on %s" % [target, blocked_stop])


func test_no_stop_is_on_or_beside_a_door_or_spawn_or_inside_the_encounter_area() -> void:
	var now: AsciiMap = AsciiMap.load_file(NOW)
	var keep_off: Array[Vector2i] = []
	for name: String in now.get_markers():
		if name.begins_with("door:") or name.begins_with("spawn:"):
			keep_off.append_array(now.get_marker_cells(name))
	var encounter: Array[Vector2i] = now.get_marker_cells("area:encounter")
	for name: String in now.get_markers():
		if not name.begins_with("waypoint:"):
			continue
		var cell: Vector2i = now.get_marker_cell(name)
		assert_false(cell in keep_off, "%s is not on a door or spawn" % name)
		for k: Vector2i in keep_off:
			assert_true(WorldGrid.manhattan(cell, k) > 1, "%s is not beside a door or spawn %s" % [name, k])
		assert_false(cell in encounter, "%s is outside area:encounter" % name)

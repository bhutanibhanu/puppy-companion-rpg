## The NPC's Visual (art-pass-1 T14): Emma and Mrs. Wilson show their own baked sheets by NPC id, an unknown id
## shows the labelled grey placeholder, the walk cadence is half of each NPC's OWN step time (Emma's 0.30 s is
## twice as slow as the player's 0.15 s; no constant), and npc.tscn keeps its hidden Body and FacingIndicator,
## its GridMover and Interactable and gains only `Visual`. `npc_actor.gd` is not touched by this task.
## Needs the import step (docs/lanes/art.md): without it exactly one test fails with one message.
extends "res://tests/test_case.gd"

const ImportCheck := preload("res://tests/art/import_check.gd")
const NpcVisual := preload("res://assets/actors/npc_visual.gd")
const NpcActor := preload("res://scripts/npc/npc_actor.gd")
const NpcScene := preload("res://scenes/actors/npc/npc.tscn")
const NpcDB := preload("res://scripts/npc/npc_db.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")
const Interactable := preload("res://scripts/core/interactable.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

const NPC_IDS: Array[String] = ["emma", "mrs_wilson"]
const R: Vector2i = Vector2i.RIGHT


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _all_paths() -> Array:
	var out: Array = []
	var data: Dictionary = NpcVisual.sheets_data()
	var prefixes: Array = (data.get("npcs", {}) as Dictionary).values()
	prefixes.append(data.get("fallback", ""))
	for prefix in prefixes:
		for pose in ["walk", "idle"]:
			out.append(NpcVisual.sheet_path(str(prefix), pose))
	return out


func _imported() -> bool:
	return ImportCheck.missing_imports(_all_paths()).is_empty()


## An NpcActor from the real scene, configured with `id` (and `pace` seconds per step when > 0), in the tree with
## manual time on its Visual.
func _npc(id: String, pace: float = 0.0) -> NpcActor:
	var npc: NpcActor = NpcScene.instantiate()
	var def: Dictionary = {"id": id, "name": id.capitalize(), "color": "#c0607a", "lines": ["Hi."]}
	if pace > 0.0:
		def["step_time_s"] = pace
	npc.auto_tick = false
	npc.configure(def, [] as Array[Dictionary])
	_tree().root.add_child(npc)
	(npc.get_node("Visual") as NpcVisual).auto_advance = false
	return npc


func _visual(npc: Node) -> NpcVisual:
	return npc.get_node("Visual") as NpcVisual


func _idle_path(npc: Node) -> String:
	return _visual(npc).get_layer(NpcVisual.LAYER_ID).texture.resource_path


## Reports a missing import once, naming the files and the procedure.
func test_a_import_has_run() -> void:
	var missing: Array[String] = ImportCheck.missing_imports(_all_paths())
	if not missing.is_empty():
		failures.append(ImportCheck.message(missing))


func test_the_mapping_names_emma_and_mrs_wilson_and_a_labelled_fallback() -> void:
	var data: Dictionary = NpcVisual.sheets_data()
	var npcs: Dictionary = data["npcs"]
	var ids: Array = npcs.keys()
	ids.sort()
	assert_eq(ids, NPC_IDS as Array, "exactly the two NPCs of this pass")
	assert_true("PLACEHOLDER" in str(data["fallback"]), "the fallback is labelled in its file name")
	for path: String in _all_paths():
		assert_true(FileAccess.file_exists(path), path + " exists")


func test_every_npc_sheet_has_the_contract_size_and_pixels() -> void:
	if not _imported():
		return
	for path: String in _all_paths():
		var tex: Texture2D = load(path)
		assert_true(tex != null, path)
		var expected := Vector2i(128, 128) if path.ends_with("_walk.png") else Vector2i(64, 128)
		assert_eq(tex.get_size(), Vector2(expected), path)
		var img: Image = tex.get_image()
		assert_true(img.detect_alpha() != Image.ALPHA_NONE, "alpha " + path)
		var opaque: int = 0
		for y in img.get_height():
			for x in img.get_width():
				if img.get_pixel(x, y).a > 0.0:
					opaque += 1
		assert_true(opaque > 0, "not empty " + path)


func test_emma_and_mrs_wilson_show_their_own_sheets() -> void:
	if not _imported():
		return
	var seen: Dictionary = {}
	for id in NPC_IDS:
		var npc: NpcActor = _npc(id)
		var prefix: String = (NpcVisual.sheets_data()["npcs"] as Dictionary)[id]
		assert_eq(_visual(npc).get_layer_ids(), ["npc"] as Array[String], "one baked layer for " + id)
		assert_eq(_idle_path(npc), NpcVisual.sheet_path(prefix, "idle"), id + " idle sheet")
		assert_eq(_visual(npc).get_frame_count(), 4, id + " idle has 4 frames")
		_visual(npc).set_pose("walk")
		assert_eq(_idle_path(npc), NpcVisual.sheet_path(prefix, "walk"), id + " walk sheet")
		assert_eq(_visual(npc).get_frame_count(), 8, id + " walk has 8 frames")
		assert_eq(_visual(npc).get_layer(NpcVisual.LAYER_ID).modulate, Color.WHITE, id + " is baked, never tinted")
		seen[prefix] = true
		npc.free()
	assert_eq(seen.size(), 2, "the two characters do not share a sheet")


func test_the_two_characters_look_different() -> void:
	if not _imported():
		return
	var a: Image = (load(NpcVisual.sheet_path("res://assets/characters/npc_emma", "idle")) as Texture2D).get_image()
	var b: Image = (load(NpcVisual.sheet_path("res://assets/characters/npc_mrs_wilson", "idle")) as Texture2D).get_image()
	assert_false(a.get_data() == b.get_data(), "Emma and Mrs. Wilson are different drawings")


func test_an_unknown_id_shows_the_labelled_placeholder_and_warns_once() -> void:
	if not _imported():
		return
	var fallback: String = NpcVisual.sheets_data()["fallback"]
	var id: String = "nobody_t14_" + str(Time.get_ticks_usec())
	assert_false(NpcVisual._warned.has(id), "not warned yet")
	var npc: NpcActor = _npc(id)
	assert_eq(_idle_path(npc), NpcVisual.sheet_path(fallback, "idle"))
	assert_true("PLACEHOLDER" in _idle_path(npc), "the file name says placeholder")
	assert_true(NpcVisual._warned.has(id), "warned for this id")
	npc.free()
	var again: NpcActor = _npc(id)
	assert_eq(_idle_path(again), NpcVisual.sheet_path(fallback, "idle"), "still the placeholder")
	assert_eq(NpcVisual.resolve_prefix(id), fallback, "resolving again gives the fallback")
	again.free()


func test_an_unconfigured_npc_shows_the_placeholder_without_a_warning() -> void:
	if not _imported():
		return
	var before: int = NpcVisual._warned.size()
	var npc: NpcActor = NpcScene.instantiate()
	_tree().root.add_child(npc)
	var visual: NpcVisual = _visual(npc)
	visual.auto_advance = false
	assert_eq(visual.current_id(), "")
	assert_true("PLACEHOLDER" in visual.get_layer(NpcVisual.LAYER_ID).texture.resource_path)
	assert_eq(NpcVisual._warned.size(), before, "an empty id does not warn")
	npc.free()


func test_configuring_after_the_scene_is_ready_swaps_to_that_npcs_sheets() -> void:
	if not _imported():
		return
	var npc: NpcActor = NpcScene.instantiate()
	_tree().root.add_child(npc)
	var visual: NpcVisual = _visual(npc)
	visual.auto_advance = false
	assert_true("PLACEHOLDER" in _idle_path(npc), "before configure: the placeholder")
	npc.configure({"id": "emma", "name": "Emma", "color": "#c0607a", "lines": ["Hi."]}, [] as Array[Dictionary])
	visual.advance(0.016)
	visual.refresh_appearance()
	assert_eq(_idle_path(npc), "res://assets/characters/npc_emma_idle.png", "after configure: Emma")
	npc.free()


func test_emmas_walk_cadence_is_a_quarter_of_the_step_time_of_her_own_mover() -> void:
	var npc: NpcActor = _npc("emma", 0.30)
	var visual: NpcVisual = _visual(npc)
	var mover: GridMover = npc.get_mover()
	assert_eq(mover.step_time, 0.30, "npc-m2: the def's pace reaches the mover")
	mover.step_started.emit(Vector2i.ZERO, R)
	assert_eq(visual.get_pose(), "walk")
	visual.advance(0.074)
	assert_eq(visual.get_col(), 0, "0.074 s of a 0.30 s step is still frame 0 (8 frames over two steps, D-201)")
	visual.advance(0.002)
	assert_eq(visual.get_col(), 1, "the frame changes at 0.075 s")
	npc.free()


func test_a_faster_npc_walks_faster_so_no_constant_cadence_is_used() -> void:
	var npc: NpcActor = _npc("mrs_wilson", 0.15)
	var visual: NpcVisual = _visual(npc)
	npc.get_mover().step_started.emit(Vector2i.ZERO, R)
	visual.advance(0.037)
	assert_eq(visual.get_col(), 0, "just before 0.0375 s")
	visual.advance(0.001)
	assert_eq(visual.get_col(), 1, "0.038 s: a quarter of a 0.15 s step")
	npc.free()
	var slow: NpcActor = _npc("emma", 0.40)
	var slow_visual: NpcVisual = _visual(slow)
	slow.get_mover().step_started.emit(Vector2i.ZERO, R)
	slow_visual.advance(0.099)
	assert_eq(slow_visual.get_col(), 0, "0.099 s of a 0.40 s step")
	slow_visual.advance(0.002)
	assert_eq(slow_visual.get_col(), 1, "0.101 s: a quarter of 0.40 s")
	slow.free()


func test_facing_picks_the_sheet_row() -> void:
	if not _imported():
		return
	var npc: NpcActor = _npc("emma", 0.30)
	var mover: GridMover = npc.get_mover()
	for pair in [[Vector2i.DOWN, 0], [Vector2i.LEFT, 1], [Vector2i.RIGHT, 2], [Vector2i.UP, 3]]:
		mover.facing_changed.emit(pair[0])
		assert_eq(_visual(npc).get_row(), pair[1], "row for %s" % pair[0])
	npc.free()


func test_npc_scene_keeps_its_hidden_contract_nodes_and_gains_visual() -> void:
	var npc: NpcActor = NpcScene.instantiate()
	assert_true(npc is NpcActor, "root script unchanged")
	assert_true(npc.get_mover() is GridMover, "GridMover child and script")
	assert_true(npc.get_interactable() is Interactable, "Interactable child and script")
	assert_true(npc.get_interactable().follow_owner_cell, "Interactable still follows the owner's cell")
	var body: ColorRect = npc.get_body()
	assert_false(body.visible, "Body is hidden, not removed")
	assert_eq(body.size, Vector2(16, 32))
	assert_eq(body.position, Vector2(-8, -24))
	assert_eq(body.color, Color(0.627451, 0.627451, 0.627451, 1), "Body keeps its scene colour until configure")
	var ind := npc.get_node("FacingIndicator") as ColorRect
	assert_false(ind.visible, "FacingIndicator is hidden, not removed")
	assert_eq(ind.size, Vector2(4, 4))
	var visual: Node = npc.get_node("Visual")
	assert_true(visual is NpcVisual, "Visual runs npc_visual.gd")
	assert_eq(visual.get_index(), ind.get_index() + 1, "Visual comes after FacingIndicator")
	npc.free()


func test_configure_still_colours_the_hidden_body_and_the_feet_sit_on_the_cells_bottom_edge() -> void:
	if not _imported():
		return
	var npc: NpcActor = _npc("emma", 0.30)
	assert_eq(npc.get_body().color, Color.html("#c0607a"), "npc_actor.gd still writes Body.color")
	assert_false(npc.get_body().visible)
	var rect: Rect2 = _visual(npc).get_rect()
	assert_eq(rect.size, Vector2(16, 32), "16x32")
	assert_eq(rect.end.y, WorldGrid.TILE_SIZE * 0.5, "frame bottom at +8 from the origin")
	assert_eq(rect.position.x + rect.size.x * 0.5, 0.0, "centred on the cell")
	npc.free()


func test_the_visual_never_writes_the_body_the_indicator_or_the_actor() -> void:
	var npc: NpcActor = _npc("emma", 0.30)
	var body: ColorRect = npc.get_body()
	var ind := npc.get_node("FacingIndicator") as ColorRect
	var before := [body.position, body.size, body.visible, body.color, ind.position, ind.size, ind.visible, npc.position]
	var visual: NpcVisual = _visual(npc)
	npc.get_mover().step_started.emit(Vector2i.ZERO, R)
	visual.advance(0.5)
	npc.get_mover().step_finished.emit(R)
	visual.advance(0.5)
	var after := [body.position, body.size, body.visible, body.color, ind.position, ind.size, ind.visible, npc.position]
	assert_eq(after, before, "the Visual only reads")
	npc.free()


func test_each_npc_gets_its_own_idle_holds_and_the_fallback_has_them_too() -> void:
	for id: String in ["emma", "mrs_wilson", "unlisted_npc"]:
		var holds: Array = NpcVisual.npc_frame_times(id)["idle"]
		assert_eq(holds.size(), 4, id + ": one hold per idle frame")
		assert_true(holds[3] < holds[0] and holds[3] < holds[2], id + ": the blink is the shortest hold")
	assert_true(NpcVisual.npc_frame_times("emma")["idle"] != NpcVisual.npc_frame_times("mrs_wilson")["idle"], "their rhythms differ")
	if not _imported():
		return
	var npc: NpcActor = _npc("emma")
	var visual: NpcVisual = _visual(npc)
	assert_eq(visual.frame_times["idle"], [0.9, 0.6, 0.7, 0.12], "the visual applies Emma's holds")
	visual.advance(0.89)
	assert_eq(visual.get_col(), 0, "Emma's stand holds 0.9 s")
	visual.advance(0.02)
	assert_eq(visual.get_col(), 1, "then the breath")
	npc.free()

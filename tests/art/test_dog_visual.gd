## The dog's Visual and EmoteIcon (art-pass-1 T11): the placeholder sheet for each fur id and for Cooper, the
## pose table, the hop, and the emote regression (get_emote_text(), the label's text and visibility are exactly
## what dog_controller.gd sets, the icon mirrors the label). Needs the import step (docs/lanes/art.md): without it
## exactly one test fails with one message and the rest stand down. The brain is driven by hand (auto_tick off).
extends "res://tests/test_case.gd"

const ImportCheck := preload("res://tests/art/import_check.gd")
const Visual := preload("res://assets/actors/visual.gd")
const DogVisual := preload("res://assets/actors/dog_visual.gd")
const EmoteIcon := preload("res://assets/actors/emote_icon.gd")
const DogScene := preload("res://scenes/actors/dog/dog.tscn")
const DogController := preload("res://scripts/puppy/dog_controller.gd")
const PuppyBrain := preload("res://scripts/puppy/puppy_brain.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const ContentDB := preload("res://scripts/core/content_db.gd")

const POSES: Array[String] = ["walk", "idle", "happy", "sleep"]
## pose -> [width, height] of one sheet (16x16 frames, four rows).
const SHEET_SIZES: Dictionary = {"walk": [96, 64], "idle": [128, 64], "happy": [96, 64], "sleep": [192, 64]}
const FRAMES: Dictionary = {"walk": 6, "idle": 8, "happy": 6, "sleep": 12}
## What dog_controller.gd shows today for each reaction kind (data/puppy/behavior.json).
const EMOTE_TEXT: Dictionary = {"curious": "?", "excited": "!", "uneasy": "..."}
const BALLOON: Dictionary = {
	"?": "res://assets/emotes/emote_question.png",
	"!": "res://assets/emotes/emote_exclamation.png",
	"...": "res://assets/emotes/emote_dots3.png",
}


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _fur_ids() -> Array[String]:
	var out: Array[String] = []
	var db: ContentDB = ContentDB.load_default()
	for breed: Dictionary in db.list_breeds():
		for fur: Dictionary in breed["furs"]:
			out.append(fur["id"])
	return out


func _all_paths() -> Array:
	var out: Array = []
	var data: Dictionary = DogVisual.sheets_data()
	var entries: Array = (data["furs"] as Dictionary).values() + (data["npc_dogs"] as Dictionary).values() + [data["fallback"]]
	for entry: Dictionary in entries:
		for pose in POSES:
			out.append(entry[pose])
	for path in BALLOON.values():
		out.append(path)
	return out


func _imported() -> bool:
	return ImportCheck.missing_imports(_all_paths()).is_empty()


## A dog in the tree with manual ticking and manual Visual time.
func _dog() -> DogController:
	var dog: DogController = DogScene.instantiate()
	dog.auto_tick = false
	(dog.get_node("Visual") as Visual).auto_advance = false
	(dog.get_node("EmoteIcon") as EmoteIcon).set_process(false)
	_tree().root.add_child(dog)
	return dog


func _visual(dog: Node) -> DogVisual:
	return dog.get_node("Visual") as DogVisual


func _icon(dog: Node) -> EmoteIcon:
	return dog.get_node("EmoteIcon") as EmoteIcon


## The path of the sheet the dog layer shows now.
func _shown_sheet(visual: Visual) -> String:
	return visual.get_layer("dog").texture.resource_path


## The sheet for a pose; a fur without a sheet for it (sit, uneasy) shows its idle sheet.
func _sheet(entry: Dictionary, pose: String) -> String:
	return entry.get(pose, entry["idle"])


## Reports a missing import once, naming the files and the procedure.
func test_a_import_has_run() -> void:
	var missing: Array[String] = ImportCheck.missing_imports(_all_paths())
	if not missing.is_empty():
		failures.append(ImportCheck.message(missing))


func test_sheets_json_covers_every_fur_of_breeds_json_cooper_and_a_fallback() -> void:
	var data: Dictionary = DogVisual.sheets_data()
	var furs: Dictionary = data["furs"]
	var ids: Array[String] = _fur_ids()
	assert_eq(ids.size(), 6, "three breeds with two furs each")
	for id in ids:
		assert_true(furs.has(id), "sheets for fur " + id)
		for pose in POSES:
			assert_true((furs[id] as Dictionary).has(pose), "%s %s" % [id, pose])
	var extra: Array = furs.keys().filter(func(k: Variant) -> bool: return not (k in ids))
	assert_eq(extra, [], "no sheets for a fur that does not exist")
	assert_true((data["npc_dogs"] as Dictionary).has("cooper"), "Cooper entry")
	assert_true((data["fallback"] as Dictionary).has("label"), "the fallback is labelled")
	assert_true("PLACEHOLDER" in str(data["fallback"]["label"]))
	for path: String in _all_paths():
		if path.contains("/dogs/"):
			assert_true(path.contains("PLACEHOLDER") or path.contains("/retriever_"),
				"every delivered dog sheet is a labelled placeholder or the redrawn Retriever: " + path)


func test_every_dog_sheet_has_the_contract_size_alpha_and_frame_count() -> void:
	if not _imported():
		return
	var checked: Dictionary = {}
	for path: String in _all_paths():
		if not path.contains("/dogs/") or checked.has(path):
			continue
		checked[path] = true
		var pose: String = path.get_basename().get_slice("_", path.get_basename().get_slice_count("_") - 1)
		var tex: Texture2D = load(path)
		assert_true(tex != null, path)
		assert_eq(tex.get_size(), Vector2((SHEET_SIZES[pose] as Array)[0], (SHEET_SIZES[pose] as Array)[1]), path)
		assert_eq(int(tex.get_width()) / 16, FRAMES[pose], "frames in " + path)
		var img: Image = tex.get_image()
		assert_true(img.detect_alpha() != Image.ALPHA_NONE, "alpha " + path)
		for row in 4:
			var opaque: int = 0
			for y in 16:
				for x in tex.get_width():
					if img.get_pixel(x, row * 16 + y).a > 0.0:
						opaque += 1
			assert_true(opaque > 0, "row %d of %s is not empty" % [row, path])
	for path in BALLOON.values():
		assert_eq((load(path) as Texture2D).get_size(), Vector2(16, 16), path)


func test_each_fur_id_shows_its_sheet_from_sheets_json() -> void:
	if not _imported():
		return
	var saved: Dictionary = GameState.to_dict()
	var furs: Dictionary = DogVisual.sheets_data()["furs"]
	var seen: Dictionary = {}
	for id in _fur_ids():
		GameState.puppy.fur_id = id
		var dog: DogController = _dog()
		var visual: DogVisual = _visual(dog)
		assert_eq(visual.appearance_key(), "fur:" + id)
		assert_eq(_shown_sheet(visual), _sheet(furs[id], "idle"), "%s idle" % id)
		visual.set_pose("happy")
		assert_eq(_shown_sheet(visual), _sheet(furs[id], "happy"), "%s happy" % id)
		seen[_sheet(furs[id], "idle")] = true
		dog.free()
	assert_eq(seen.size(), 6, "six distinct placeholder sheets")
	GameState.new_game()
	GameState.from_dict(saved)


func test_a_fur_change_swaps_the_sheets() -> void:
	if not _imported():
		return
	var saved: Dictionary = GameState.to_dict()
	var furs: Dictionary = DogVisual.sheets_data()["furs"]
	GameState.puppy.fur_id = "corgi_red"
	var dog: DogController = _dog()
	var visual: DogVisual = _visual(dog)
	assert_eq(_shown_sheet(visual), _sheet(furs["corgi_red"], "idle"))
	GameState.puppy.fur_id = "beagle_lemon"
	visual.advance(0.0)
	assert_eq(_shown_sheet(visual), _sheet(furs["beagle_lemon"], "idle"))
	dog.free()
	GameState.new_game()
	GameState.from_dict(saved)


func test_an_unknown_or_empty_fur_id_shows_the_labelled_fallback_and_never_crashes() -> void:
	if not _imported():
		return
	var saved: Dictionary = GameState.to_dict()
	var fallback: Dictionary = DogVisual.sheets_data()["fallback"]
	for bad in ["no_such_fur", ""]:
		GameState.puppy.fur_id = bad
		var dog: DogController = _dog()
		var visual: DogVisual = _visual(dog)
		assert_eq(_shown_sheet(visual), _sheet(fallback, "idle"), "fallback for '%s'" % bad)
		visual.advance(0.5)
		dog.free()
	assert_true(DogVisual._warned.has("fur:no_such_fur"), "the unknown id was warned about")
	assert_false(DogVisual._warned.has("fur:"), "an empty id (no puppy yet) is not a warning")
	GameState.new_game()
	GameState.from_dict(saved)


func test_cooper_shows_the_cooper_sheets_and_never_reads_the_puppys_fur() -> void:
	if not _imported():
		return
	var saved: Dictionary = GameState.to_dict()
	GameState.puppy.fur_id = "corgi_tricolor"
	var dog: DogController = _dog()
	var visual: DogVisual = _visual(dog)
	var cooper: Dictionary = DogVisual.sheets_data()["npc_dogs"]["cooper"]
	dog.configure("Cooper", "playful", Color(0.4, 0.3, 0.2))
	visual.advance(0.0)
	assert_eq(visual.appearance_key(), "npc:cooper")
	assert_eq(_shown_sheet(visual), _sheet(cooper, "idle"))
	visual.set_pose("happy")
	assert_eq(_shown_sheet(visual), _sheet(cooper, "happy"))
	# An NPC dog the data does not list gets the labelled fallback, not the puppy's sheets.
	dog.dog_name = "Rex"
	visual.advance(0.0)
	assert_eq(_shown_sheet(visual), _sheet(DogVisual.sheets_data()["fallback"], "idle"))
	dog.free()
	GameState.new_game()
	GameState.from_dict(saved)


func test_the_scene_keeps_the_hidden_contract_nodes_and_gains_visual_and_emote_icon() -> void:
	var dog: DogController = DogScene.instantiate()
	var body := dog.get_node("Body") as ColorRect
	assert_false(body.visible, "Body hidden, not removed")
	assert_eq(body.position, Vector2(-8, -8))
	assert_eq(body.size, Vector2(16, 16))
	var ind := dog.get_node("FacingIndicator") as ColorRect
	assert_false(ind.visible, "FacingIndicator hidden, not removed")
	assert_true(dog.get_mover() is GridMover)
	var visual: Node = dog.get_node("Visual")
	assert_true(visual is DogVisual)
	assert_eq(visual.get_index(), ind.get_index() + 1, "Visual after FacingIndicator")
	var emote := dog.get_node("Emote") as Label
	assert_eq(emote.get_index() + 1, dog.get_node("EmoteIcon").get_index(), "EmoteIcon after Emote")
	assert_false(emote.visible, "the label is hidden while no emote runs, as before")
	assert_eq(emote.self_modulate.a, 0.0, "the label is drawn fully transparent")
	dog.free()


func test_the_pose_follows_the_dogs_state_and_reactions() -> void:
	if not _imported():
		return
	var saved: Dictionary = GameState.to_dict()
	GameState.puppy.fur_id = "retriever_golden"
	var entry: Dictionary = DogVisual.sheets_data()["furs"]["retriever_golden"]
	var dog: DogController = _dog()
	var visual: DogVisual = _visual(dog)
	var mover: GridMover = dog.get_mover()
	# FOLLOW, standing: idle.
	assert_eq(dog.get_state(), PuppyBrain.State.FOLLOW)
	assert_eq(visual.get_pose(), "idle")
	assert_eq(_shown_sheet(visual), _sheet(entry, "idle"))
	assert_eq(visual.get_frame_count(), 8)
	# FOLLOW, stepping: walk, six frames.
	mover.step_started.emit(Vector2i.ZERO, Vector2i.RIGHT)
	assert_eq(visual.get_pose(), "walk")
	assert_eq(_shown_sheet(visual), _sheet(entry, "walk"))
	assert_eq(visual.get_frame_count(), 6)
	mover.step_finished.emit(Vector2i.RIGHT)
	assert_eq(visual.get_pose(), "idle", "idle again after the step")
	# react excited: the happy frames.
	assert_true(dog.react("excited"))
	visual.advance(0.0)
	assert_eq(visual.get_pose(), "happy")
	assert_eq(_shown_sheet(visual), _sheet(entry, "happy"))
	assert_eq(visual.get_frame_count(), 6)
	# a step during a reaction still shows walk, then the reaction pose returns.
	mover.step_started.emit(Vector2i.ZERO, Vector2i.RIGHT)
	assert_eq(visual.get_pose(), "walk")
	mover.step_finished.emit(Vector2i.RIGHT)
	visual.advance(0.0)
	assert_eq(visual.get_pose(), "happy")
	# react uneasy: the uneasy pose; the Retriever has its own sheet (T12), a placeholder fur shows idle.
	assert_true(dog.react("uneasy"))
	visual.advance(0.0)
	assert_eq(visual.get_pose(), "uneasy")
	assert_eq(_shown_sheet(visual), _sheet(entry, "uneasy"))
	# react curious: idle (the "?" balloon carries it).
	assert_true(dog.react("curious"))
	visual.advance(0.0)
	assert_eq(visual.get_pose(), "idle")
	# the reaction runs out: back to the FOLLOW pose.
	dog.tick(dog.data.get_timing("react_s") + 0.1)
	visual.advance(0.0)
	assert_eq(dog.brain.describe_key(), "follow")
	assert_eq(visual.get_pose(), "idle")
	# IDLE with nothing in progress ("sits nearby"): sit (the Retriever's sit sheet, T12).
	dog.brain.tick(dog.data.get_timing("idle_delay_s"), {"leader_moving": false, "settled": true})
	assert_eq(dog.get_state(), PuppyBrain.State.IDLE)
	visual.advance(0.0)
	assert_eq(dog.brain.describe_key(), "idle")
	assert_eq(visual.get_pose(), "sit")
	assert_eq(_shown_sheet(visual), _sheet(entry, "sit"))
	# HELD, not stepping: sit; a held step is walking.
	dog.hold()
	visual.advance(0.0)
	assert_eq(visual.get_pose(), "sit")
	mover.step_started.emit(Vector2i.ZERO, Vector2i.RIGHT)
	assert_eq(visual.get_pose(), "walk")
	mover.step_finished.emit(Vector2i.RIGHT)
	assert_eq(visual.get_pose(), "sit")
	dog.release()
	visual.advance(0.0)
	assert_eq(visual.get_pose(), "idle")
	# lying down (set later by puppy-m2 / day-flow): the sleep frames.
	visual.lying = true
	visual.advance(0.0)
	assert_eq(visual.get_pose(), "lie")
	assert_eq(_shown_sheet(visual), _sheet(entry, "sleep"))
	assert_eq(visual.get_frame_count(), 12)
	dog.free()
	GameState.new_game()
	GameState.from_dict(saved)


func test_walk_cadence_is_read_from_the_dogs_mover() -> void:
	if not _imported():
		return
	var dog: DogController = _dog()
	var visual: DogVisual = _visual(dog)
	var mover: GridMover = dog.get_mover()
	mover.step_time = 0.30
	mover.step_started.emit(Vector2i.ZERO, Vector2i.RIGHT)
	visual.advance(0.149)
	assert_eq(visual.get_col(), 0)
	visual.advance(0.002)
	assert_eq(visual.get_col(), 1, "a 0.30 s step: a frame every 0.15 s")
	dog.free()


func test_the_hop_raises_visual_and_emote_icon_with_body_and_leaves_the_grid_alone() -> void:
	if not _imported():
		return
	var grid: WorldGrid = WorldGrid.from_cells(Rect2i(0, 0, 12, 8))
	var leader := Node2D.new()
	var lm: GridMover = GridMover.new()
	lm.name = "GridMover"
	leader.add_child(lm)
	_tree().root.add_child(leader)
	assert_true(lm.setup(grid, Vector2i(5, 3), Vector2i.RIGHT))
	var dog: DogController = _dog()
	var visual: DogVisual = _visual(dog)
	var icon: EmoteIcon = _icon(dog)
	dog.get_mover().step_time = 0.02
	assert_true(dog.setup_follow(lm, grid, Vector2i(4, 3), Vector2i.RIGHT))
	dog.apply_temperament("playful")
	var body: ColorRect = dog.get_body()
	var rest: Vector2 = body.position
	var cell: Vector2i = dog.get_mover().cell
	var problems: Array[String] = []
	var peak: Array[float] = [0.0]
	var watch := func() -> void:
		visual.advance(0.0)
		icon.sync()
		var raised: float = body.position.y - rest.y
		peak[0] = minf(peak[0], raised)
		if visual.position != Vector2(0, raised).round():
			problems.append("visual %s vs body offset %s" % [visual.position, raised])
		if icon.position != Vector2(0, raised).round():
			problems.append("icon %s vs body offset %s" % [icon.position, raised])
		if dog.get_mover().cell != cell or grid.get_occupant(cell) != dog:
			problems.append("the grid changed")
	dog.tick(dog.data.get_timing("idle_delay_s"))
	var waited: float = 0.0
	while dog.brain.describe_key() != "idle_hop" and waited < 6.0:
		dog.tick(0.25)
		waited += 0.25
	assert_eq(dog.brain.describe_key(), "idle_hop", "the playful dog hops")
	var deadline: int = Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < deadline and (body.position.y == rest.y or dog.brain.describe_key() == "idle_hop"):
		await _tree().process_frame
		watch.call()
	assert_eq(problems, [] as Array[String], "Visual and EmoteIcon rose with Body, the grid never moved")
	assert_true(peak[0] <= -1.0, "a visible hop (%s)" % peak[0])
	watch.call()
	assert_eq(visual.position, Vector2.ZERO, "Visual at rest after the hop")
	assert_eq(icon.position, Vector2.ZERO, "EmoteIcon at rest after the hop")
	assert_eq(body.position, rest)
	dog.free()
	leader.free()


func test_emote_text_label_and_icon_for_every_kind() -> void:
	if not _imported():
		return
	var dog: DogController = _dog()
	var label: Label = dog.get_node("Emote") as Label
	var icon: EmoteIcon = _icon(dog)
	icon.sync()
	assert_eq(dog.get_emote_text(), "", "no emote before a reaction")
	assert_false(label.visible)
	assert_false(icon.is_balloon_shown() or icon.is_text_shown(), "no icon either")
	assert_eq(icon.get_shown_text(), "")
	for kind: String in EMOTE_TEXT:
		var text: String = EMOTE_TEXT[kind]
		assert_eq(dog.data.get_emote(kind), text, "behavior.json still says %s for %s" % [text, kind])
		assert_true(dog.react(kind))
		icon.sync()
		assert_eq(dog.get_emote_text(), text, "get_emote_text() for " + kind)
		assert_true(label.visible, "the label stays visible while the emote runs: " + kind)
		assert_eq(label.text, text, "label text for " + kind)
		assert_eq(label.self_modulate.a, 0.0, "but is drawn transparent: " + kind)
		assert_true(icon.is_balloon_shown(), "a balloon for " + kind)
		assert_false(icon.is_text_shown(), "no fallback text for " + kind)
		assert_eq(icon.get_balloon_path(), BALLOON[text], "the balloon mapped from " + text)
		assert_eq(icon.get_shown_text(), text, "the icon mirrors the label")
		dog.tick(dog.data.get_timing("react_s") + 0.1)  # the reaction runs out
		icon.sync()
		assert_eq(dog.get_emote_text(), "", "no emote after the reaction: " + kind)
		assert_false(label.visible, "label hidden again: " + kind)
		assert_false(icon.is_balloon_shown() or icon.is_text_shown(), "icon hidden again: " + kind)
	dog.free()


func test_the_icon_never_changes_the_label_and_an_unmapped_text_shows_as_text() -> void:
	if not _imported():
		return
	var dog: DogController = _dog()
	var label: Label = dog.get_node("Emote") as Label
	var icon: EmoteIcon = _icon(dog)
	# Anything the controller (or a later lane) puts in the label that emotes.json does not list:
	label.text = "hm"
	label.visible = true
	icon.sync()
	assert_eq(dog.get_emote_text(), "hm", "get_emote_text() is the label's text")
	assert_true(label.visible)
	assert_eq(label.text, "hm", "the icon did not touch the label")
	assert_false(icon.is_balloon_shown(), "no balloon for an unmapped text")
	assert_true(icon.is_text_shown(), "the label text is shown instead")
	assert_eq(icon.get_shown_text(), "hm")
	label.visible = false
	icon.sync()
	assert_false(icon.is_text_shown())
	assert_eq(dog.get_emote_text(), "")
	# The listed texts that no current behaviour produces yet.
	for text in ["♥", "zzz", "♪"]:
		label.text = text
		label.visible = true
		icon.sync()
		assert_true(icon.is_balloon_shown(), "balloon for " + text)
	dog.free()


func test_the_encounters_label_backing_does_not_leak_through_the_transparent_label() -> void:
	# scripts/encounter/encounter_controller.gd gives the Emote label a dark StyleBoxFlat while an encounter runs.
	# The label is drawn through self_modulate alpha 0, so that backing is invisible too: only the balloon shows.
	var dog: DogController = _dog()
	var label: Label = dog.get_node("Emote") as Label
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.1, 0.1, 0.1, 0.85)
	label.add_theme_stylebox_override("normal", box)
	assert_eq(label.self_modulate.a, 0.0, "the whole label, backing included, is transparent")
	assert_eq(label.modulate, Color.WHITE, "modulate is untouched (children and tests may use it)")
	dog.free()

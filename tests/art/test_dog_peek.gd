## The dog's peek (art-completion T2, OQ-D31, D-140): a dog drawn under a taller actor's picture that covers it (the following
## puppy one cell above a player who walks down) slides its picture sideways, and only its picture. The rule lives in
## assets/actors/dog_visual.gd; the measurements in the real game are in docs/lanes/art.md (art-completion T1). Movers and grids
## are real; the "human" is a Node2D with a GridMover and the shared art Visual (16x32), the same shape the player and NPC
## scenes have. The coverage test reads the real sheets, so it needs the import step (one failure names it, the rest stand down).
extends "res://tests/test_case.gd"

const ImportCheck := preload("res://tests/art/import_check.gd")
const Visual := preload("res://assets/actors/visual.gd")
const DogVisual := preload("res://assets/actors/dog_visual.gd")
const PlayerVisual := preload("res://assets/actors/player_visual.gd")
const NpcVisual := preload("res://assets/actors/npc_visual.gd")
const EmoteIcon := preload("res://assets/actors/emote_icon.gd")
const DogScene := preload("res://scenes/actors/dog/dog.tscn")
const DogController := preload("res://scripts/puppy/dog_controller.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

var _nodes: Array[Node] = []


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


## Frees what the previous test built (each test starts with it; the last test builds no nodes).
func _cleanup() -> void:
	for n in _nodes:
		if is_instance_valid(n):
			n.free()
	_nodes.clear()


## A y-sorted parent, like a world's `Actors`.
func _actors() -> Node2D:
	var actors := Node2D.new()
	actors.name = "Actors"
	actors.y_sort_enabled = true
	_tree().root.add_child(actors)
	_nodes.append(actors)
	return actors


## A person-sized actor (GridMover + a 16x32 Visual with no layers) placed on `cell`, or left at `pos` when `grid` is null.
func _human(actors: Node2D, grid: WorldGrid, cell: Vector2i, pos: Vector2 = Vector2.ZERO) -> Node2D:
	var human := Node2D.new()
	human.name = "Human"
	var mover: GridMover = GridMover.new()
	mover.name = "GridMover"
	human.add_child(mover)
	var visual: Visual = Visual.new()
	visual.name = "Visual"
	visual.auto_advance = false
	human.add_child(visual)
	actors.add_child(human)
	if grid != null:
		assert_true(mover.setup(grid, cell, Vector2i.DOWN), "the human is placed")
	else:
		human.position = pos
	return human


## A dog under `actors`, manual time, following `leader` from `cell` when a grid is given, else at `pos`.
func _dog(actors: Node2D, grid: WorldGrid, leader: Node2D, cell: Vector2i, pos: Vector2 = Vector2.ZERO) -> DogController:
	var dog: DogController = DogScene.instantiate()
	dog.auto_tick = false
	(dog.get_node("Visual") as Visual).auto_advance = false
	(dog.get_node("EmoteIcon") as EmoteIcon).set_process(false)
	actors.add_child(dog)
	if grid != null:
		assert_true(dog.setup_follow(leader.get_node("GridMover"), grid, cell, Vector2i.DOWN), "the dog follows")
	else:
		dog.position = pos
	return dog


func _visual(dog: Node) -> DogVisual:
	return dog.get_node("Visual") as DogVisual


func _sprite(dog: Node) -> Sprite2D:
	return _visual(dog).get_layer(DogVisual.LAYER_ID)


func test_a_dog_on_the_cell_above_a_person_peeks_twelve_pixels_and_only_its_picture_moves() -> void:
	_cleanup()
	var grid: WorldGrid = WorldGrid.from_cells(Rect2i(0, 0, 12, 10))
	var actors: Node2D = _actors()
	var human: Node2D = _human(actors, grid, Vector2i(5, 4))
	var dog: DogController = _dog(actors, grid, human, Vector2i(5, 3))
	var visual: DogVisual = _visual(dog)
	var body_rest: Vector2 = dog.get_body().position
	var rect_before: Rect2 = visual.get_rect()
	visual.advance(1.0)
	assert_eq(visual.get_covering_actor(), human, "the person below covers the dog")
	assert_eq(visual.get_peek_offset(), DogVisual.PEEK_PX, "peeks east by default when exactly centred")
	assert_eq(DogVisual.PEEK_PX, 12)
	if _sprite(dog) != null:
		assert_eq(_sprite(dog).position, Vector2(visual.anchor) + Vector2(12, 0), "the layer sprite carries the peek")
	assert_eq(visual.position, Vector2.ZERO, "the Visual node itself stays (hop only)")
	assert_eq(visual.get_rect(), rect_before, "get_rect (the bubble anchor) is unchanged")
	assert_eq(dog.get_body().position, body_rest, "Body untouched")
	assert_eq(dog.get_mover().cell, Vector2i(5, 3), "the grid cell is unchanged")
	assert_eq(grid.get_occupant(Vector2i(5, 3)), dog, "occupancy unchanged")
	assert_eq(dog.position, WorldGrid.cell_to_world(Vector2i(5, 3)), "the actor did not move")
	var icon: EmoteIcon = dog.get_node("EmoteIcon")
	icon.sync()
	assert_eq(icon.position, Vector2(12, 0), "the emote balloon slides with the picture, so it stays over the dog's head")
	# The person moves off the column: the picture slides back.
	assert_true(human.get_node("GridMover").place(Vector2i(8, 4)))
	visual.advance(1.0)
	assert_eq(visual.get_covering_actor(), null)
	assert_eq(visual.get_peek_offset(), 0, "back to the cell once nothing covers it")
	icon.sync()
	assert_eq(icon.position, Vector2.ZERO, "and the balloon with it")


func test_the_peek_eases_in_whole_pixels_and_never_pops() -> void:
	_cleanup()
	var grid: WorldGrid = WorldGrid.from_cells(Rect2i(0, 0, 12, 10))
	var actors: Node2D = _actors()
	var human: Node2D = _human(actors, grid, Vector2i(5, 4))
	var dog: DogController = _dog(actors, grid, human, Vector2i(5, 3))
	var visual: DogVisual = _visual(dog)
	var last: int = 0
	var max_jump: int = int(ceil(DogVisual.PEEK_RATE_PX_S / 60.0))
	var frames: int = 0
	while visual.get_peek_offset() < DogVisual.PEEK_PX and frames < 120:
		visual.advance(1.0 / 60.0)
		var now: int = visual.get_peek_offset()
		assert_true(now >= last and now - last <= max_jump, "eases %d -> %d" % [last, now])
		last = now
		frames += 1
	assert_eq(last, DogVisual.PEEK_PX)
	assert_true(frames >= 4, "takes several frames (%d)" % frames)


func test_after_a_real_walk_down_the_following_dog_is_above_the_person_and_peeks() -> void:
	_cleanup()
	# The OQ-D31 situation with the real trail: the leader walks down three cells, the dog follows into the cell it left.
	var grid: WorldGrid = WorldGrid.from_cells(Rect2i(0, 0, 12, 12))
	var actors: Node2D = _actors()
	var human: Node2D = _human(actors, grid, Vector2i(5, 3))
	var dog: DogController = _dog(actors, grid, human, Vector2i(5, 2))
	var lm: GridMover = human.get_node("GridMover")
	lm.step_time = 0.02
	dog.get_mover().step_time = 0.02
	var visual: DogVisual = _visual(dog)
	for i in 3:
		var deadline: int = Time.get_ticks_msec() + 1000
		while lm.is_moving() and Time.get_ticks_msec() < deadline:
			await _tree().process_frame
		assert_true(lm.try_step(Vector2i.DOWN), "step %d" % i)
	var settle: int = Time.get_ticks_msec() + 1500
	while (lm.is_moving() or dog.get_mover().is_moving() or dog.get_mover().cell != Vector2i(5, 5)) and Time.get_ticks_msec() < settle:
		await _tree().process_frame
	assert_eq(lm.cell, Vector2i(5, 6))
	assert_eq(dog.get_mover().cell, Vector2i(5, 5), "the trail put the dog on the cell above the person's feet")
	visual.advance(1.0)
	assert_eq(visual.get_peek_offset(), DogVisual.PEEK_PX, "so the picture peeks out")
	assert_eq(dog.get_mover().cell, Vector2i(5, 5), "following unchanged")


func test_cooper_drawn_above_people_is_left_alone() -> void:
	_cleanup()
	var grid: WorldGrid = WorldGrid.from_cells(Rect2i(0, 0, 12, 10))
	var actors: Node2D = _actors()
	var human: Node2D = _human(actors, grid, Vector2i(5, 4))
	var dog: DogController = _dog(actors, grid, human, Vector2i(5, 3))
	dog.z_index = 1  # what Cooper has (the encounter's spawner, the companion): he draws above every person
	var visual: DogVisual = _visual(dog)
	visual.advance(1.0)
	assert_eq(visual.get_covering_actor(), null, "nothing draws over Cooper, so nothing covers him (design 3)")
	assert_eq(visual.get_peek_offset(), 0, "he is left alone, even with the person on the cell below him")
	assert_eq(dog.z_index, 1, "his z_index is never touched")
	assert_eq(visual.z_index, 0)
	# A dog that draws below a person at a higher z_index is covered however the cells lie (the depth rule is the draw order).
	dog.z_index = 0
	human.z_index = 1
	visual.advance(1.0)
	assert_eq(visual.get_covering_actor(), human, "a person drawn after the dog covers it")
	assert_eq(visual.get_peek_offset(), DogVisual.PEEK_PX, "so the dog peeks")
	assert_eq(human.z_index, 1, "the person's z_index is never touched")
	human.z_index = 0
	# Cooper beside or below a person: nothing changes.
	dog.z_index = 1
	for cell in [Vector2i(4, 3), Vector2i(6, 3), Vector2i(5, 2)]:
		assert_true(human.get_node("GridMover").place(cell), "place %s" % cell)
		visual.advance(1.0)
		assert_eq(visual.get_peek_offset(), 0, "no peek with the person at %s" % cell)


func test_a_person_above_beside_or_diagonal_does_not_make_the_dog_peek() -> void:
	_cleanup()
	var grid: WorldGrid = WorldGrid.from_cells(Rect2i(0, 0, 12, 10))
	var actors: Node2D = _actors()
	var human: Node2D = _human(actors, grid, Vector2i(5, 4))
	var dog: DogController = _dog(actors, grid, human, Vector2i(5, 5))  # the dog below: it draws over the person's legs
	var visual: DogVisual = _visual(dog)
	for cell in [Vector2i(5, 4), Vector2i(4, 5), Vector2i(6, 5), Vector2i(4, 6), Vector2i(6, 6), Vector2i(5, 7)]:
		assert_true(human.get_node("GridMover").place(cell), "place %s" % cell)
		visual.advance(1.0)
		assert_eq(visual.get_peek_offset(), 0, "no peek with the person at %s" % cell)


func test_a_smaller_actor_never_counts_and_the_switch_turns_it_off() -> void:
	_cleanup()
	var grid: WorldGrid = WorldGrid.from_cells(Rect2i(0, 0, 12, 10))
	var actors: Node2D = _actors()
	var human: Node2D = _human(actors, grid, Vector2i(5, 4))
	(human.get_node("Visual") as Visual).frame_size = Vector2i(16, 16)  # a dog-sized picture below: not a cover
	var dog: DogController = _dog(actors, grid, human, Vector2i(5, 3))
	var visual: DogVisual = _visual(dog)
	visual.advance(1.0)
	assert_eq(visual.get_peek_offset(), 0, "an equal-height picture is not a cover")
	(human.get_node("Visual") as Visual).frame_size = Vector2i(16, 32)
	visual.peek_enabled = false
	visual.advance(1.0)
	assert_eq(visual.get_peek_offset(), 0, "switched off")
	visual.peek_enabled = true
	visual.advance(1.0)
	assert_eq(visual.get_peek_offset(), DogVisual.PEEK_PX, "switched on again")


func test_the_side_is_away_from_the_covering_persons_centre_and_holds_while_it_lasts() -> void:
	_cleanup()
	var actors: Node2D = _actors()
	var human: Node2D = _human(actors, null, Vector2i.ZERO, Vector2(103, 116))  # 3 px east of the dog, 16 px lower
	var dog: DogController = _dog(actors, null, null, Vector2i.ZERO, Vector2(100, 100))
	var visual: DogVisual = _visual(dog)
	visual.advance(1.0)
	assert_eq(visual.get_covering_actor(), human)
	assert_eq(visual.get_peek_offset(), -DogVisual.PEEK_PX, "peeks west, away from a person slightly east")
	human.position = Vector2(97, 116)  # the person drifts to the other side while still covering
	visual.advance(1.0 / 60.0)
	assert_eq(visual.get_peek_offset(), -DogVisual.PEEK_PX, "the side holds while the cover lasts")


func test_the_peek_adds_to_the_bed_rest_nudge() -> void:
	_cleanup()
	var actors: Node2D = _actors()
	var human: Node2D = _human(actors, null, Vector2i.ZERO, Vector2(100, 116))
	var dog: DogController = _dog(actors, null, null, Vector2i.ZERO, Vector2(100, 100))
	var visual: DogVisual = _visual(dog)
	visual.lying = true
	visual.advance(1.0)
	if _sprite(dog) == null:
		return
	# No bed beside it here, so only the peek shows; the nudge itself is pinned in test_dog_visual.gd.
	assert_eq(_sprite(dog).position, Vector2(visual.anchor) + Vector2(DogVisual.PEEK_PX, 0), "a lying dog peeks too")


# --- Coverage from the real sheets ---------------------------------------------------------------

func _opaque(img: Image, frame: Rect2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in frame.size.y:
		for x in frame.size.x:
			if img.get_pixel(frame.position.x + x, frame.position.y + y).a > 0.0:
				out.append(Vector2i(x, y))
	return out


## Every person picture the game draws (the four player presets with all their layers, Emma, Mrs. Wilson), standing, facing
## down (walking away from the dog behind them), as a set of opaque pixels in the person's 16x32 frame.
func _person_masks() -> Dictionary:
	var out: Dictionary = {}
	var pdata: Dictionary = PlayerVisual.sheets_data()
	for preset: String in (pdata["presets"] as Dictionary).keys():
		var mask: Dictionary = {}
		for layer: Dictionary in pdata["layers"]:
			var tex: Texture2D = Visual.load_texture(PlayerVisual.sheet_path(preset, str(layer["id"]), "idle"))
			if tex == null:
				return {}
			for p in _opaque(tex.get_image(), Rect2i(0, 0, 16, 32)):
				mask[p] = true
		out["player:" + preset] = mask
	var ndata: Dictionary = NpcVisual.sheets_data()
	for npc_id: String in (ndata["npcs"] as Dictionary).keys():
		var tex: Texture2D = Visual.load_texture(NpcVisual.sheet_path(str(ndata["npcs"][npc_id]), "idle"))
		if tex == null:
			return {}
		var mask: Dictionary = {}
		for p in _opaque(tex.get_image(), Rect2i(0, 0, 16, 32)):
			mask[p] = true
		out["npc:" + npc_id] = mask
	return out


func test_every_puppy_fur_shows_at_least_seventy_percent_beside_every_person_when_peeking() -> void:
	_cleanup()
	var persons: Dictionary = _person_masks()
	if persons.is_empty():
		assert_true(false, "art not imported: run the import step (docs/lanes/art.md)")
		return
	var furs: Dictionary = DogVisual.sheets_data()["furs"]
	for fur: String in furs.keys():
		var tex: Texture2D = Visual.load_texture(str(furs[fur]["idle"]))
		assert_true(tex != null, "idle sheet of " + fur)
		if tex == null:
			continue
		# The dog's frame sits one cell above the person's feet cell: frame (dx, dy) in the person's frame is (dx + peek, dy).
		for row in 4:
			var dog_px: Array[Vector2i] = _opaque(tex.get_image(), Rect2i(0, row * 16, 16, 16))
			for who: String in persons.keys():
				var mask: Dictionary = persons[who]
				var free: int = 0
				for p in dog_px:
					if not mask.has(Vector2i(p.x + DogVisual.PEEK_PX, p.y)):
						free += 1
				var share: float = float(free) / float(maxi(dog_px.size(), 1))
				assert_true(share >= 0.70, "%s row %d beside %s: %.2f of the puppy shows" % [fur, row, who, share])

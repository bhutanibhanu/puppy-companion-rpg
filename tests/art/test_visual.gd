## The art-owned `Visual` on its own (art-pass-1 T9): the frame row follows the facing, the walk cadence is
## read from the mover (one walk cycle spans two steps, art-quality T4 / D-201: step_time / 2 per frame for the
## 4-frame sheets here, doubling at 0.30 s; step_time / 3 for 6 frames, / 4 for 8), idle comes back after a step, the
## sprite follows the hidden Body's hop offset, Body and FacingIndicator are never written, positions are
## whole pixels. A pass against the hidden rectangle alone would prove nothing, so every check reads the
## Visual's own frame (row, column, pose, region of each layer sprite).
## Synthetic sheets are built in code, so these tests need no imported art. Time is manual: advance(dt).
extends "res://tests/test_case.gd"

const Visual := preload("res://assets/actors/visual.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const FixtureScene := preload("res://tests/fixtures/art/visual_fixture.tscn")

const R: Vector2i = Vector2i.RIGHT
const EPS: float = 0.0001


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


## A sheet of `cols` frames per row and 4 rows (16x32 frames); every frame has its own colour.
func _sheet(cols: int, fw: int = 16, fh: int = 32) -> Texture2D:
	var img := Image.create(cols * fw, 4 * fh, false, Image.FORMAT_RGBA8)
	for row in 4:
		for col in cols:
			img.fill_rect(Rect2i(col * fw, row * fh, fw, fh), Color8(40 + col * 20, 40 + row * 50, 200, 255))
	return ImageTexture.create_from_image(img)


## The fixture actor in the tree with a two-layer Visual (body + top), manual time. Returns the root.
func _actor(step_time: float = 0.15) -> Node2D:
	var actor: Node2D = FixtureScene.instantiate()
	_tree().root.add_child(actor)
	(actor.get_node("GridMover") as GridMover).step_time = step_time
	var visual: Visual = actor.get_node("Visual")
	visual.add_layer("body", {"walk": _sheet(4), "idle": _sheet(2)})
	visual.add_layer("top", {"walk": _sheet(4), "idle": _sheet(2)}, Color("#3b6ea5"))
	return actor


func _visual(actor: Node) -> Visual:
	return actor.get_node("Visual") as Visual


func _mover(actor: Node) -> GridMover:
	return actor.get_node("GridMover") as GridMover


## A 3x3 grid whose centre cell (1, 1) has solid neighbours, so a step from it only turns the mover.
func _boxed_grid() -> WorldGrid:
	var grid := WorldGrid.new(Rect2i(0, 0, 3, 3))
	var solid: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(2, 1), Vector2i(1, 2)]
	grid.set_solid_cells(solid)
	return grid


func _begin_step(actor: Node) -> void:
	_mover(actor).step_started.emit(Vector2i.ZERO, R)


func _end_step(actor: Node) -> void:
	_mover(actor).step_finished.emit(R)


## The region each layer sprite currently shows, as (column, row) in frames.
func _shown(visual: Visual) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for id in visual.get_layer_ids():
		var r: Rect2 = visual.get_layer(id).region_rect
		out.append(Vector2i(int(r.position.x) / 16, int(r.position.y) / 32))
	return out


func test_the_fixture_is_a_sibling_visual_with_its_layers() -> void:
	var actor: Node2D = _actor()
	var visual: Visual = _visual(actor)
	assert_eq(visual.get_parent(), actor, "Visual is a child of the actor root")
	assert_eq(visual.get_layer_ids(), ["body", "top"] as Array[String])
	assert_eq(visual.get_pose(), "idle")
	assert_eq(visual.get_frame_count(), 2, "idle sheet has 2 columns")
	actor.free()


func test_frame_row_follows_each_facing_down_left_right_up() -> void:
	var actor: Node2D = _actor()
	var visual: Visual = _visual(actor)
	var mover: GridMover = _mover(actor)
	var grid: WorldGrid = _boxed_grid()
	assert_true(mover.setup(grid, Vector2i(1, 1), Vector2i.DOWN))
	assert_eq(visual.get_row(), 0, "down")
	var expected: Dictionary = {Vector2i.LEFT: 1, Vector2i.RIGHT: 2, Vector2i.UP: 3, Vector2i.DOWN: 0}
	for dir: Vector2i in expected:
		assert_false(mover.try_step(dir), "the neighbour is solid: the real mover only turns and emits facing_changed")
		assert_eq(visual.get_row(), expected[dir], "row for %s" % [dir])
		for shown in _shown(visual):
			assert_eq(shown.y, expected[dir], "every layer shows row %d for %s" % [expected[dir], dir])
	actor.free()


func test_a_visual_added_after_the_mover_already_faces_takes_that_row() -> void:
	var actor: Node2D = FixtureScene.instantiate()
	var grid: WorldGrid = _boxed_grid()
	_tree().root.add_child(actor)
	assert_true(_mover(actor).setup(grid, Vector2i(1, 1), Vector2i.LEFT))
	assert_eq(_visual(actor).get_row(), 1)
	actor.free()


func test_walk_cadence_is_half_the_step_time_per_frame() -> void:
	var actor: Node2D = _actor(0.15)
	var visual: Visual = _visual(actor)
	_begin_step(actor)
	assert_eq(visual.get_pose(), "walk")
	assert_true(visual.is_walking())
	assert_eq(visual.get_frame_count(), 4)
	assert_eq(visual.get_col(), 0)
	visual.advance(0.074)
	assert_eq(visual.get_col(), 0, "just before step_time / 2 = 0.075")
	visual.advance(0.002)
	assert_eq(visual.get_col(), 1, "just after 0.075")
	visual.advance(0.073)
	assert_eq(visual.get_col(), 1, "0.149 s: still the second frame")
	visual.advance(0.003)
	assert_eq(visual.get_col(), 2, "0.152 s: third frame")
	assert_eq(_shown(visual)[0].x, 2, "the sprite region follows the column")
	assert_eq(_shown(visual)[1].x, 2, "all layers share the frame index")
	actor.free()


func test_the_cadence_doubles_when_step_time_is_0_30() -> void:
	var actor: Node2D = _actor(0.30)
	var visual: Visual = _visual(actor)
	_begin_step(actor)
	visual.advance(0.149)
	assert_eq(visual.get_col(), 0, "0.149 s of a 0.30 s step is still the first frame")
	visual.advance(0.002)
	assert_eq(visual.get_col(), 1, "the frame changes at 0.15 s, twice the 0.075 s of a 0.15 s step")
	visual.advance(0.148)
	assert_eq(visual.get_col(), 1, "0.299 s")
	visual.advance(0.003)
	assert_eq(visual.get_col(), 2, "0.302 s")
	actor.free()


func test_the_cadence_is_read_from_the_mover_when_each_step_starts() -> void:
	var actor: Node2D = _actor(0.15)
	var visual: Visual = _visual(actor)
	var mover: GridMover = _mover(actor)
	_begin_step(actor)
	mover.step_time = 0.30  # changed mid-step: this step keeps its cadence
	visual.advance(0.076)
	assert_eq(visual.get_col(), 1, "the running step still ticks at 0.075 s")
	_end_step(actor)
	assert_eq(visual.get_pose(), "idle")
	visual.advance(1.0)  # a pause long enough that the next step is not a chained one
	_begin_step(actor)  # now reads 0.30
	visual.advance(0.076)
	assert_eq(visual.get_col(), 0, "0.076 s into a 0.30 s step is still frame 0")
	visual.advance(0.08)
	assert_eq(visual.get_col(), 1, "0.156 s")
	actor.free()


func test_the_walk_cycle_wraps_at_the_sheets_frame_count() -> void:
	var actor: Node2D = _actor(0.15)
	var visual: Visual = _visual(actor)
	_begin_step(actor)
	for i in 4:
		visual.advance(0.0751)
	assert_eq(visual.get_col(), 0, "four frames later the cycle is back at the first")
	actor.free()


func test_idle_pose_after_step_finished_with_no_further_step() -> void:
	var actor: Node2D = _actor()
	var visual: Visual = _visual(actor)
	_begin_step(actor)
	visual.advance(0.08)
	assert_eq(visual.get_col(), 1)
	_end_step(actor)
	assert_eq(visual.get_pose(), "idle")
	assert_false(visual.is_walking())
	assert_eq(visual.get_col(), 0, "idle starts at its first frame")
	assert_eq(visual.get_frame_count(), 2, "the idle sheet")
	# The idle sheet has 2 columns: it keeps cycling at its own pace, not the walk cadence.
	visual.advance(0.49)
	assert_eq(visual.get_col(), 0)
	visual.advance(0.02)
	assert_eq(visual.get_col(), 1, "idle frames last 0.5 s")
	actor.free()


func test_a_chained_step_continues_the_walk_cycle() -> void:
	var actor: Node2D = _actor(0.15)
	var visual: Visual = _visual(actor)
	_begin_step(actor)
	visual.advance(0.08)
	visual.advance(0.075)
	assert_eq(visual.get_col(), 2, "second step of the cycle starts at frame 2")
	_end_step(actor)
	_begin_step(actor)  # the same moment: a held key or a trail step
	assert_eq(visual.get_pose(), "walk")
	assert_eq(visual.get_col(), 2, "the cycle continues instead of restarting")
	_end_step(actor)
	visual.advance(0.5)
	_begin_step(actor)
	assert_eq(visual.get_col(), 0, "after a pause the cycle starts again")
	actor.free()


func test_a_walk_whose_finish_never_comes_returns_to_idle() -> void:
	var actor: Node2D = _actor(0.15)
	var visual: Visual = _visual(actor)
	_begin_step(actor)
	visual.advance(0.15)
	assert_eq(visual.get_pose(), "walk", "within the step")
	visual.advance(0.3)  # beyond step_time plus the slack and no step_finished (a mover re-placed mid-step)
	assert_eq(visual.get_pose(), "idle")
	actor.free()


func test_the_sprite_follows_the_hidden_body_during_a_hop_and_rests_after() -> void:
	var actor: Node2D = _actor()
	var visual: Visual = _visual(actor)
	var body: ColorRect = actor.get_node("Body") as ColorRect
	assert_eq(visual.position, Vector2.ZERO, "rest")
	body.position += Vector2(0, -2)
	visual.advance(0.0)
	assert_eq(visual.position, Vector2(0, -2), "up by the hop offset")
	assert_eq(visual.get_rect().position, Vector2(-8, -26), "the frame rectangle is raised too")
	assert_eq(visual.get_rect().end.y, 6.0, "frame bottom at +8 - 2")
	body.position = Vector2(-8, -24 - 3)
	visual.advance(0.0)
	assert_eq(visual.position, Vector2(0, -3), "peak")
	body.position = Vector2(-8, -24)
	visual.advance(0.0)
	assert_eq(visual.position, Vector2.ZERO, "back at rest with Body")
	assert_eq(visual.get_rect().end.y, 8.0, "frame bottom on the cell's bottom edge")
	actor.free()


func test_the_grid_is_untouched_by_a_hop() -> void:
	var actor: Node2D = _actor()
	var mover: GridMover = _mover(actor)
	var grid := WorldGrid.new(Rect2i(0, 0, 4, 4))
	assert_true(mover.setup(grid, Vector2i(2, 2), Vector2i.DOWN))
	var body: ColorRect = actor.get_node("Body") as ColorRect
	body.position += Vector2(0, -3)
	_visual(actor).advance(0.016)
	assert_eq(mover.cell, Vector2i(2, 2), "the mover's cell")
	assert_eq(grid.get_occupant(Vector2i(2, 2)), actor, "occupancy")
	assert_false(grid.get_occupant(Vector2i(2, 1)) != null, "nothing was moved or reserved")
	assert_eq(actor.position, WorldGrid.cell_to_world(Vector2i(2, 2)), "the actor root stays on its cell")
	actor.free()


func test_visual_never_writes_body_or_the_facing_indicator() -> void:
	var actor: Node2D = _actor()
	var visual: Visual = _visual(actor)
	var body: ColorRect = actor.get_node("Body") as ColorRect
	var ind: ColorRect = actor.get_node("FacingIndicator") as ColorRect
	var before: Array = [body.color, body.size, body.position, body.visible, body.offset_left, body.offset_top,
			ind.color, ind.size, ind.position, ind.visible]
	var root_before: Vector2 = actor.position
	var mover: GridMover = _mover(actor)
	assert_true(mover.setup(_boxed_grid(), Vector2i(1, 1), Vector2i.DOWN))
	root_before = actor.position
	for dir: Vector2i in [Vector2i.LEFT, Vector2i.UP, Vector2i.RIGHT]:
		assert_false(mover.try_step(dir))
	for i in 3:
		_begin_step(actor)
		for j in 5:
			visual.advance(0.05)
		_end_step(actor)
	visual.set_pose("happy")
	visual.clear_pose()
	var after: Array = [body.color, body.size, body.position, body.visible, body.offset_left, body.offset_top,
			ind.color, ind.size, ind.position, ind.visible]
	assert_eq(after, before, "Body and FacingIndicator are exactly as the scene made them")
	assert_eq(actor.position, root_before, "the actor root was not moved by the Visual")
	actor.free()


func test_positions_are_whole_pixels_even_for_fractional_hop_offsets() -> void:
	var actor: Node2D = _actor()
	var visual: Visual = _visual(actor)
	var body: ColorRect = actor.get_node("Body") as ColorRect
	for dy in [-0.4, -1.4, -1.6, -2.5, -2.99]:
		body.position = Vector2(-8, -24 + dy)
		visual.advance(0.0)
		assert_eq(visual.position, visual.position.round(), "offset %s" % dy)
		for id in visual.get_layer_ids():
			var s: Sprite2D = visual.get_layer(id)
			assert_eq(s.position, s.position.round(), "layer position %s" % id)
			assert_eq(s.region_rect.position, s.region_rect.position.round(), "region %s" % id)
			assert_eq(s.region_rect.size, Vector2(16, 32), "region size %s" % id)
	actor.free()


func test_tint_is_the_layers_modulate_and_set_layer_tint_changes_only_that_layer() -> void:
	var actor: Node2D = _actor()
	var visual: Visual = _visual(actor)
	assert_eq(visual.get_layer("body").modulate, Color.WHITE)
	assert_eq(visual.get_layer("top").modulate, Color("#3b6ea5"))
	visual.set_layer_tint("top", Color("#c0504d"))
	assert_eq(visual.get_layer("top").modulate, Color("#c0504d"))
	assert_eq(visual.get_layer("body").modulate, Color.WHITE)
	actor.free()


func test_a_missing_pose_sheet_falls_back_to_idle_and_set_pose_holds_until_a_step() -> void:
	var actor: Node2D = _actor()
	var visual: Visual = _visual(actor)
	visual.set_pose("sit")  # no "sit" sheet on these layers
	assert_eq(visual.get_pose(), "sit")
	assert_eq(visual.get_frame_count(), 2, "the idle sheet stands in")
	assert_eq(_shown(visual).size(), 2)
	_begin_step(actor)
	assert_eq(visual.get_pose(), "walk", "a step always shows walking")
	_end_step(actor)
	assert_eq(visual.get_pose(), "sit", "then the held pose returns")
	visual.clear_pose()
	assert_eq(visual.get_pose(), "idle")
	actor.free()


func test_it_unbinds_from_the_mover_when_it_leaves_the_tree() -> void:
	var actor: Node2D = _actor()
	var visual: Visual = _visual(actor)
	var mover: GridMover = _mover(actor)
	assert_true(mover.step_started.is_connected(visual._on_step_started))
	_tree().root.remove_child(actor)
	assert_false(mover.step_started.is_connected(visual._on_step_started))
	_tree().root.add_child(actor)
	assert_true(mover.step_started.is_connected(visual._on_step_started), "bound again on re-entry")
	actor.free()


# --- art-quality T4 (D-201): one walk cycle spans two steps, per-frame holds, the signal order ---------------

## The fixture actor with one layer whose walk has `walk_cols` frames and whose idle has `idle_cols`.
func _actor_n(walk_cols: int, idle_cols: int = 2, step_time: float = 0.15) -> Node2D:
	var actor: Node2D = FixtureScene.instantiate()
	_tree().root.add_child(actor)
	(actor.get_node("GridMover") as GridMover).step_time = step_time
	_visual(actor).add_layer("body", {"walk": _sheet(walk_cols), "idle": _sheet(idle_cols)})
	return actor


## Columns shown at each multiple of `dt` (the first entry is before any time passes).
func _cols(visual: Visual, dt: float, n: int) -> Array[int]:
	var out: Array[int] = [visual.get_col()]
	for i in n:
		visual.advance(dt)
		out.append(visual.get_col())
	return out


func test_a_four_frame_walk_keeps_todays_cadence_exactly() -> void:
	var actor: Node2D = _actor_n(4)
	var visual: Visual = _visual(actor)
	_begin_step(actor)
	assert_eq(visual._walk_frame_s, 0.075, "2 * 0.15 / 4 = step_time / 2, the old FRAMES_PER_STEP = 2")
	actor.free()


func test_a_six_frame_dog_walk_spans_two_steps() -> void:
	var actor: Node2D = _actor_n(6)
	var visual: Visual = _visual(actor)
	_begin_step(actor)
	assert_true(absf(visual._walk_frame_s - 0.05) < EPS, "2 * 0.15 / 6 = step_time / 3")
	visual.advance(0.049)
	assert_eq(visual.get_col(), 0)
	visual.advance(0.002)
	assert_eq(visual.get_col(), 1, "0.051 s")
	visual.advance(0.1)
	assert_eq(visual.get_col(), 3, "0.151 s: the second step starts at frame 3, half the cycle")
	_end_step(actor)
	_begin_step(actor)  # chained
	visual.advance(0.148)
	assert_eq(visual.get_col(), 5, "0.299 s: the last frame")
	visual.advance(0.002)
	assert_eq(visual.get_col(), 0, "0.301 s: two steps = one whole cycle")
	actor.free()


func test_an_eight_frame_walk_spans_two_steps_and_a_chained_step_continues_it() -> void:
	var actor: Node2D = _actor_n(8, 4)
	var visual: Visual = _visual(actor)
	_begin_step(actor)
	assert_true(absf(visual._walk_frame_s - 0.0375) < EPS, "2 * 0.15 / 8 = step_time / 4")
	assert_eq(_cols(visual, 0.0376, 4), [0, 1, 2, 3, 4] as Array[int], "four frames per step")
	_end_step(actor)
	_begin_step(actor)  # a held key: the same moment
	assert_eq(visual.get_col(), 4, "the second step continues at frame 4")
	visual.advance(0.0376 * 4)
	assert_eq(visual.get_col(), 0, "and ends the cycle")
	_end_step(actor)
	assert_eq(visual.get_pose(), "idle")
	assert_eq(visual.get_frame_count(), 4, "the 4-frame idle")
	actor.free()


func test_an_eight_frame_walk_scales_with_a_slower_mover() -> void:
	var actor: Node2D = _actor_n(8, 2, 0.30)  # Emma's 0.30 s steps
	var visual: Visual = _visual(actor)
	_begin_step(actor)
	assert_true(absf(visual._walk_frame_s - 0.075) < EPS, "2 * 0.30 / 8")
	actor.free()


func test_per_frame_holds_show_each_frame_for_its_own_time() -> void:
	var actor: Node2D = _actor_n(4, 3)
	var visual: Visual = _visual(actor)
	visual.frame_times = {"idle": [0.3, 0.1, 0.2]}
	assert_eq(visual.get_pose(), "idle")
	visual.advance(0.299)
	assert_eq(visual.get_col(), 0, "frame 0 holds 0.3 s")
	visual.advance(0.002)
	assert_eq(visual.get_col(), 1, "0.301 s")
	visual.advance(0.1)
	assert_eq(visual.get_col(), 2, "0.401 s: frame 1 held 0.1 s")
	visual.advance(0.2)
	assert_eq(visual.get_col(), 0, "0.601 s: the cycle (0.6 s) wrapped")
	actor.free()


func test_a_plain_number_hold_still_works() -> void:
	var actor: Node2D = _actor_n(4, 3)
	var visual: Visual = _visual(actor)
	visual.frame_times = {"idle": 0.25}
	assert_eq(_cols(visual, 0.2501, 3), [0, 1, 2, 0] as Array[int])
	actor.free()


func test_malformed_holds_fall_back_to_the_default_seconds() -> void:
	var bad: Array = [[], [0.3, 0.1], [0.3, -0.1, 0.2], [0.3, 0.0, 0.2], [0.3, NAN, 0.2], [0.3, INF, 0.2], ["a", 0.1, 0.2], -1.0, 0.0, NAN, "x"]
	for value: Variant in bad:
		var actor: Node2D = _actor_n(4, 3)
		var visual: Visual = _visual(actor)
		visual.frame_times = {"idle": value}
		visual.advance(Visual.DEFAULT_FRAME_S - 0.001)
		assert_eq(visual.get_col(), 0, "%s: still frame 0 just before the default" % [value])
		visual.advance(0.002)
		assert_eq(visual.get_col(), 1, "%s: the default %s s per frame" % [value, Visual.DEFAULT_FRAME_S])
		actor.free()


func test_a_large_dt_advances_deterministically_and_boundedly() -> void:
	var a: Node2D = _actor_n(4, 3)
	var b: Node2D = _actor_n(4, 3)
	_visual(a).frame_times = {"idle": [0.3, 0.1, 0.2]}
	_visual(b).frame_times = {"idle": [0.3, 0.1, 0.2]}
	var start: int = Time.get_ticks_msec()
	_visual(a).advance(1.0e9 + 0.35)
	assert_true(Time.get_ticks_msec() - start < 50, "a huge dt does not loop frame by frame")
	_visual(b).advance(1.0e9 + 0.35)
	assert_eq(_visual(a).get_col(), _visual(b).get_col(), "the same dt gives the same frame")
	var c: Node2D = _actor_n(4, 3)
	_visual(c).frame_times = {"idle": [0.3, 0.1, 0.2]}
	_visual(c).advance(6.0 + 0.35)  # ten whole cycles and 0.35 s
	assert_eq(_visual(c).get_col(), 1, "ten cycles drop out; 0.35 s is inside frame 1")
	a.free()
	b.free()
	c.free()


## The outdoor bug (T1, findings.md): after a scene change the controller's step_finished handler runs BEFORE the
## Visual's (the Visual rebinds after it), starts the next step inside the signal, and the Visual then stopped the
## walk, so the player glided in the idle pose. A step that is already running when step_finished reaches the
## Visual must keep the walk.
func test_a_step_started_by_an_earlier_listener_inside_step_finished_keeps_the_walk() -> void:
	var actor: Node2D = _actor_n(8, 4)
	var visual: Visual = _visual(actor)
	var mover: GridMover = _mover(actor)
	var grid := WorldGrid.new(Rect2i(0, 0, 6, 1))
	assert_true(mover.setup(grid, Vector2i(0, 0), R))
	var steps: Array[int] = [0]
	var controller := func(_cell: Vector2i) -> void:
		if steps[0] < 1:
			steps[0] += 1
			mover.try_step(R)  # a held key: the controller starts the next step at once
	mover.step_finished.connect(controller)
	visual.bind(mover, actor.get_node("Body") as Control)  # the Visual's handlers now run AFTER the controller's
	assert_true(mover.try_step(R))
	assert_eq(visual.get_pose(), "walk")
	visual.advance(0.0376 * 4)
	assert_eq(visual.get_col(), 4)
	mover._finish_step(mover.cell)  # what the tween's callback does at the end of the step
	assert_true(mover.is_moving(), "the controller started the next step inside the signal")
	assert_eq(visual.get_pose(), "walk", "the walk goes on (it used to show idle while moving)")
	assert_true(visual.is_walking())
	assert_eq(visual.get_col(), 4, "the cycle continues")
	mover._finish_step(mover.cell)  # the second step ends with no key held
	assert_eq(visual.get_pose(), "idle", "then idle")
	mover.step_finished.disconnect(controller)
	mover.release()
	actor.free()


func test_the_walk_cycle_is_phase_locked_to_each_step_start_when_real_steps_run_long() -> void:
	# Measured in the running game (art-quality T7): a chained 0.15 s step lasts 10 frames of 1/60 s, because the next
	# step starts one frame after the last finishes. Unlocked, an 8-frame cycle drifted (step-start frames 0, 4, 0, 5, 1,
	# 6, 2). Locked, every even step starts at frame 0 and every odd step at frame 4, at 60 fps or at any frame rate.
	var actor: Node2D = _actor_n(8, 4)
	var visual: Visual = _visual(actor)
	var at_start: Array[int] = []
	for step in 8:
		_begin_step(actor)
		at_start.append(visual.get_col())
		for i in 10:  # the step runs 10 frames, then finishes and the held key starts the next one at once
			visual.advance(1.0 / 60.0)
		_end_step(actor)
	assert_eq(at_start, [0, 4, 0, 4, 0, 4, 0, 4] as Array[int], "a contact frame at every step start")
	actor.free()


func test_a_step_started_inside_step_finished_also_locks_the_phase() -> void:
	# The order after a scene change (T1): the controller starts the next step inside step_finished, before this
	# Visual's own handler, so step_started arrives while the walk still runs.
	var actor: Node2D = _actor_n(6, 8)
	var visual: Visual = _visual(actor)
	var mover: GridMover = _mover(actor)
	_begin_step(actor)
	visual.advance(0.21)  # a long step: the unlocked cycle would be at frame 4 already
	mover.step_started.emit(Vector2i.ZERO, R)  # the next step, started first
	assert_eq(visual.get_col(), 3, "the second step of a 6-frame cycle starts at frame 3")
	assert_eq(visual.get_pose(), "walk")
	visual.advance(0.21)
	mover.step_started.emit(Vector2i.ZERO, R)
	assert_eq(visual.get_col(), 0, "the third step starts the cycle again")
	actor.free()


func test_a_walk_that_resumes_after_a_short_pause_uses_the_other_foot() -> void:
	# Cooper trailing Emma (T7 log): 0.15 s steps every ~0.32 s, so each step is a new walk. It must alternate the two
	# halves of the cycle (other diagonal pair), not repeat frames 0-2 on every step. A long pause starts over.
	var actor: Node2D = _actor_n(6, 8)
	var visual: Visual = _visual(actor)
	var at_start: Array[int] = []
	for step in 4:
		_begin_step(actor)
		at_start.append(visual.get_col())
		visual.advance(0.15)
		_end_step(actor)
		assert_eq(visual.get_pose(), "idle", "the stand shows during the pause")
		visual.advance(0.17)
	assert_eq(at_start, [0, 3, 0, 3] as Array[int], "the legs alternate across paused steps")
	visual.advance(0.5)
	_begin_step(actor)
	assert_eq(visual.get_col(), 0, "after a longer pause the walk starts on the first foot")
	actor.free()

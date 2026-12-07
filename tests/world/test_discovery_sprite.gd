## world-m2 T7: the Discovery sprite (scripts/world/discovery.gd, design §2). A fixture world is built
## in code from tests/fixtures/maps/discovery_world.json: a Node2D with world_map.gd, `Tiles` and a
## y-sorted `Actors`, plus a Discovery child. The Discovery's _ready runs before the world root's
## _ready (children first), so these tests also prove the sprite does not depend on that order.
## Manual ticks drive the animation (auto_tick off). The real sheets need the import step
## (`Godot --headless --path . --import`) once per clone or worktree.
## Every await has a frame budget and every node is freed at the end of its test.
extends "res://tests/test_case.gd"

const Discovery := preload("res://scripts/world/discovery.gd")
const WorldMap := preload("res://scripts/world/world_map.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

const MAP_PATH: String = "res://tests/fixtures/maps/discovery_world.json"
const MARKER: String = "object:discovery_test"
const CELL: Vector2i = Vector2i(3, 2)
const STEP: float = 0.083
const WAIT_FRAMES: int = 3
const STEMS: Array[String] = ["hedgehog-brown", "cat-orange", "duckling-yellow", "frog-green", "bunny-white"]


class FakeUI extends Node:
	var calls: Array = []

	func play_dialogue(dialogue_id: String, speaker: String, lines: PackedStringArray,
			fallback_id: String = "", source: Node = null) -> void:
		calls.append({"dialogue_id": dialogue_id, "lines": lines})
		await (Engine.get_main_loop() as SceneTree).process_frame


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _frames(n: int) -> void:
	for i: int in n:
		await _tree().process_frame


## Builds the fixture world and a Discovery child (not yet in the tree). Returns [world, discovery].
func _build(sheet: String = "hedgehog-brown", child_of_actors: bool = false) -> Array:
	var world := Node2D.new()
	world.set_script(WorldMap)
	world.set("scene_id", "discovery_test")
	world.set("map_path", MAP_PATH)
	var tiles := TileMapLayer.new()
	tiles.name = "Tiles"
	world.add_child(tiles)
	var actors := Node2D.new()
	actors.name = "Actors"
	actors.y_sort_enabled = true
	world.add_child(actors)
	var d: Discovery = Discovery.new()
	d.sheet_name = sheet
	d.marker = MARKER
	d.discovery_id = "test"
	d.interaction_id = "test.discovery"
	d.dialogue_id = "test.discovery"
	d.lines = PackedStringArray(["A line."])
	d.auto_tick = false
	if child_of_actors:
		actors.add_child(d)
	else:
		world.add_child(d)
	return [world, d]


func _start(rig: Array) -> void:
	_tree().root.add_child(rig[0] as Node)
	await _frames(WAIT_FRAMES)


func _sprites(world: Node) -> Array[Sprite2D]:
	var out: Array[Sprite2D] = []
	for child: Node in world.get_node("Actors").get_children():
		if child is Sprite2D:
			out.append(child as Sprite2D)
	return out


func _region_x(sprite: Sprite2D) -> int:
	return int(sprite.region_rect.position.x)


# --- Placement ---------------------------------------------------------------------------------

func test_two_sprites_shadow_first_on_the_cell_centre_on_whole_pixels() -> void:
	var rig: Array = _build()
	var world: Node2D = rig[0]
	var d: Discovery = rig[1]
	await _start(rig)
	var found: Array[Vector2i] = world.call("get_marker_cells", MARKER)
	assert_eq(found, [CELL] as Array[Vector2i], "the fixture marker sits where the test expects")
	var sprites: Array[Sprite2D] = _sprites(world)
	assert_eq(sprites.size(), 2, "two Sprite2D under Actors")
	if sprites.size() == 2:
		assert_true(sprites[0] == d.get_shadow_sprite(), "the shadow comes first")
		assert_true(sprites[1] == d.get_body_sprite(), "the body comes second")
		for sprite: Sprite2D in sprites:
			assert_eq(sprite.position, WorldGrid.cell_to_world(CELL), "on the cell centre")
			assert_eq(sprite.position, sprite.position.round(), "on whole pixels")
			assert_true(sprite.centered, "centred, so the frame covers the cell")
			assert_eq(sprite.offset, Vector2.ZERO)
			assert_true(sprite.region_enabled)
			assert_eq(sprite.region_rect, Rect2(0, 64, 16, 16), "frame 0 of Idle_South")
			assert_true(sprite.texture != null)
			assert_eq(sprite.texture_filter, CanvasItem.TEXTURE_FILTER_PARENT_NODE, "texture_filter untouched")
		assert_true(sprites[0].texture.resource_path.ends_with("hedgehog-brown_16px_scroller_shadow.png"))
		assert_true(sprites[1].texture.resource_path.ends_with("hedgehog-brown_16px_scroller_outline_lit.png"))
	assert_true((world.get_node("Actors") as Node2D).y_sort_enabled, "Actors' y-sort stays on")
	assert_eq(d.get_errors().size(), 0)
	world.free()
	await _frames(1)


func test_the_sprite_does_not_depend_on_ready_order_when_nested_under_actors() -> void:
	var rig: Array = _build("hedgehog-brown", true)
	var world: Node2D = rig[0]
	await _start(rig)
	assert_eq(_sprites(world).size(), 2)
	world.free()
	await _frames(1)


func test_no_sprite_before_the_deferred_build_and_exactly_two_after() -> void:
	var rig: Array = _build()
	var world: Node2D = rig[0]
	var d: Discovery = rig[1]
	_tree().root.add_child(world)
	assert_eq(_sprites(world).size(), 0, "nothing is built inside _ready (the world is not ready then)")
	assert_false(d.has_sprites())
	await _frames(WAIT_FRAMES)
	assert_eq(_sprites(world).size(), 2)
	world.free()
	await _frames(1)


# --- Animation ---------------------------------------------------------------------------------

func test_ticks_advance_the_body_and_shadow_and_wrap() -> void:
	var rig: Array = _build()
	var world: Node2D = rig[0]
	var d: Discovery = rig[1]
	await _start(rig)
	var body: Sprite2D = d.get_body_sprite()
	var shadow: Sprite2D = d.get_shadow_sprite()
	d.tick(0.04)
	assert_eq(d.get_frame_index(), 0, "less than one step: no change")
	d.tick(STEP - 0.04)
	assert_eq(d.get_frame_index(), 1, "83 ms in total: frame 1")
	assert_eq(body.region_rect, Rect2(16, 64, 16, 16))
	assert_eq(shadow.region_rect, Rect2(16, 64, 16, 16), "the shadow shows the same frame")
	for i: int in 7:
		d.tick(STEP)
	assert_eq(d.get_frame_index(), 0, "eight frames later: wrapped to 0")
	assert_eq(body.region_rect, Rect2(0, 64, 16, 16))
	assert_eq(shadow.region_rect, Rect2(0, 64, 16, 16))
	for i: int in 8:
		d.tick(STEP)
		assert_eq(_region_x(body), ((i + 1) % 8) * 16)
		assert_eq(_region_x(shadow), _region_x(body))
	world.free()
	await _frames(1)


func test_a_big_dt_lands_on_a_valid_frame() -> void:
	var rig: Array = _build()
	var world: Node2D = rig[0]
	var d: Discovery = rig[1]
	await _start(rig)
	for dt: float in [1.0, 0.5, 12.345, 100.0]:
		d.tick(dt)
		var body: Sprite2D = d.get_body_sprite()
		var x: int = _region_x(body)
		assert_true(x >= 0 and x <= 112 and x % 16 == 0, "x %d is a frame start (dt %s)" % [x, dt])
		assert_eq(int(body.region_rect.position.y), 64)
		assert_eq(body.region_rect.size, Vector2(16, 16))
		assert_eq(_region_x(d.get_shadow_sprite()), x)
	d.tick(-1.0)
	d.tick(0.0)
	world.free()
	await _frames(1)


func test_auto_tick_drives_process_only_when_enabled() -> void:
	var rig: Array = _build()
	var world: Node2D = rig[0]
	var d: Discovery = rig[1]
	await _start(rig)
	await _frames(5)
	assert_eq(d.get_frame_index(), 0, "auto_tick off: process does not advance")
	d.auto_tick = true
	d._process(STEP)
	assert_eq(d.get_frame_index(), 1, "auto_tick on: process ticks")
	d.auto_tick = false
	d._process(STEP)
	assert_eq(d.get_frame_index(), 1)
	world.free()
	await _frames(1)


# --- The grid ----------------------------------------------------------------------------------

func test_the_sprites_never_touch_the_grid() -> void:
	var rig: Array = _build()
	var world: Node2D = rig[0]
	var grid: WorldGrid = world.call("get_grid")
	assert_true(grid.is_solid(CELL), "the discovery cell is solid before")
	assert_true(grid.get_occupant(CELL) == null, "no occupant before")
	await _start(rig)
	assert_true(grid.is_solid(CELL), "still solid after")
	assert_true(grid.get_occupant(CELL) == null, "no occupant after")
	for sprite: Sprite2D in _sprites(world):
		assert_false(grid.has_actor(sprite), "a sprite is not on the grid")
	assert_eq(world.call("get_grid"), grid, "the same grid")
	world.free()
	await _frames(1)


# --- Lifetime ----------------------------------------------------------------------------------

func test_freeing_the_node_frees_its_sprites() -> void:
	var rig: Array = _build()
	var world: Node2D = rig[0]
	var d: Discovery = rig[1]
	await _start(rig)
	var shadow: Sprite2D = d.get_shadow_sprite()
	var body: Sprite2D = d.get_body_sprite()
	d.free()
	await _frames(1)
	assert_false(is_instance_valid(shadow), "the shadow is gone")
	assert_false(is_instance_valid(body), "the body is gone")
	assert_eq(_sprites(world).size(), 0)
	world.free()
	await _frames(1)


func test_queue_freeing_the_node_frees_its_sprites() -> void:
	var rig: Array = _build()
	var world: Node2D = rig[0]
	var d: Discovery = rig[1]
	await _start(rig)
	d.queue_free()
	await _frames(WAIT_FRAMES)
	assert_eq(_sprites(world).size(), 0)
	world.free()
	await _frames(1)


func test_freeing_the_world_frees_everything() -> void:
	var rig: Array = _build()
	var world: Node2D = rig[0]
	var d: Discovery = rig[1]
	await _start(rig)
	var shadow: Sprite2D = d.get_shadow_sprite()
	var body: Sprite2D = d.get_body_sprite()
	world.free()
	await _frames(2)
	assert_false(is_instance_valid(d))
	assert_false(is_instance_valid(shadow))
	assert_false(is_instance_valid(body))


func test_freeing_a_world_whose_discovery_sits_under_actors() -> void:
	var rig: Array = _build("hedgehog-brown", true)
	var world: Node2D = rig[0]
	var d: Discovery = rig[1]
	await _start(rig)
	var body: Sprite2D = d.get_body_sprite()
	world.free()
	await _frames(2)
	assert_false(is_instance_valid(body))


func test_detaching_and_re_adding_the_world_keeps_exactly_two_sprites() -> void:
	var rig: Array = _build()
	var world: Node2D = rig[0]
	var d: Discovery = rig[1]
	await _start(rig)
	var shadow: Sprite2D = d.get_shadow_sprite()
	var body: Sprite2D = d.get_body_sprite()
	_tree().root.remove_child(world)
	await _frames(WAIT_FRAMES)
	assert_true(is_instance_valid(shadow) and is_instance_valid(body), "the sprites survive the detach")
	assert_eq(_sprites(world).size(), 2)
	_tree().root.add_child(world)
	await _frames(WAIT_FRAMES)
	assert_eq(_sprites(world).size(), 2, "still exactly two after the re-add")
	assert_true(d.get_shadow_sprite() == shadow and d.get_body_sprite() == body, "the same sprites")
	# detach and re-add several times inside one frame
	for i: int in 3:
		_tree().root.remove_child(world)
		_tree().root.add_child(world)
	await _frames(WAIT_FRAMES)
	assert_eq(_sprites(world).size(), 2, "no duplicates after repeated re-adds")
	d.tick(STEP)
	assert_eq(_region_x(body), 16, "the surviving sprites still animate")
	world.free()
	await _frames(1)


# --- Sheet failures ----------------------------------------------------------------------------

func _failing_sheet(sheet: String) -> void:
	var rig: Array = _build(sheet)
	var world: Node2D = rig[0]
	var d: Discovery = rig[1]
	var ui := FakeUI.new()
	d.ui = ui
	_tree().root.add_child(ui)
	await _start(rig)
	assert_eq(d.get_errors().size(), 1, "exactly one error for sheet '%s'" % sheet)
	if d.get_errors().size() == 1:
		var msg: String = d.get_errors()[0]
		assert_true("test.discovery" in msg, "names the interaction: %s" % msg)
		assert_true("test" in msg and "(test)" in msg, "names the discovery id: %s" % msg)
		if not sheet.is_empty():
			assert_true(sheet + "_16px_scroller_outline_lit.png" in msg, "names the file: %s" % msg)
	assert_eq(_sprites(world).size(), 0, "no sprite, and no half-built pair")
	assert_false(d.has_sprites())
	# the failure is reported once, not on every re-entry
	_tree().root.remove_child(world)
	_tree().root.add_child(world)
	await _frames(WAIT_FRAMES)
	assert_eq(d.get_errors().size(), 1, "still one error after a re-entry")
	assert_eq(_sprites(world).size(), 0)
	d.tick(1.0)
	# interact still works exactly as before
	d.interact()
	await _frames(1)
	assert_eq(ui.calls.size(), 1, "the dialogue still plays")
	await _frames(WAIT_FRAMES)
	assert_false(d.is_busy())
	world.free()
	ui.free()
	await _frames(1)


func test_a_missing_sheet_reports_once_shows_nothing_and_still_interacts() -> void:
	await _failing_sheet("no-such-animal")


func test_an_empty_sheet_name_reports_once_shows_nothing_and_still_interacts() -> void:
	await _failing_sheet("")


# --- No world or no cell -----------------------------------------------------------------------

func test_a_node_with_no_world_builds_nothing_and_does_not_crash() -> void:
	var host := Node2D.new()
	_tree().root.add_child(host)
	var d: Discovery = Discovery.new()
	d.sheet_name = "hedgehog-brown"
	d.marker = MARKER
	d.discovery_id = "test"
	d.auto_tick = true
	host.add_child(d)
	await _frames(WAIT_FRAMES)
	assert_false(d.has_sprites())
	assert_eq(host.get_child_count(), 1, "nothing was added anywhere")
	assert_eq(d.get_errors().size(), 0)
	d.tick(1.0)
	host.free()
	await _frames(1)


func test_a_marker_with_no_cell_builds_nothing_and_reports_no_error() -> void:
	var rig: Array = _build()
	var world: Node2D = rig[0]
	var d: Discovery = rig[1]
	d.marker = "object:not_in_this_map"
	await _start(rig)
	assert_eq(_sprites(world).size(), 0)
	assert_eq(d.get_errors().size(), 0)
	world.free()
	await _frames(1)


# --- The real sheets ---------------------------------------------------------------------------

func test_the_five_real_sheets_load_and_show_idle_south() -> void:
	for stem: String in STEMS:
		var rig: Array = _build(stem)
		var world: Node2D = rig[0]
		var d: Discovery = rig[1]
		await _start(rig)
		var hint: String = "%s must load (has `Godot --headless --path . --import` been run in this worktree?)" % stem
		assert_eq(d.get_errors().size(), 0, hint)
		assert_eq(_sprites(world).size(), 2, hint)
		if _sprites(world).size() == 2:
			var body: Sprite2D = d.get_body_sprite()
			assert_true(body.texture.get_width() >= 128 and body.texture.get_height() >= 80, "%s sheet is big enough" % stem)
			assert_eq(body.region_rect, Rect2(0, 64, 16, 16))
			d.tick(STEP * 3.0)
			assert_eq(_region_x(body), 48, "%s frame 3" % stem)
		world.free()
		await _frames(1)

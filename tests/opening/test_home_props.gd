## home-actions T3: HomeProps, the bowl and hook cell swaps on the house art layer, outcome-based restore, and the
## ball and bone sprites. Uses the real house scene (needs the art import; stands down quietly without it, as
## tests/art does). Fresh GameState instances only; nothing global is touched.
extends "res://tests/test_case.gd"

const HomeProps := preload("res://scripts/menus/home_props.gd")
const ArtTileset := preload("res://assets/tiles/art_tileset.gd")
const TileVariants := preload("res://assets/tiles/tile_variants.gd")
const PlaceholderTileset := preload("res://scripts/world/placeholder_tileset.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const GameStateScript := preload("res://scripts/core/game_state.gd")
const HouseScene := preload("res://scenes/world/house.tscn")

const BOWL_CELL: Vector2i = Vector2i(10, 1)
const FREE_A: Vector2i = Vector2i(6, 5)
const FREE_B: Vector2i = Vector2i(7, 5)
const FREE_C: Vector2i = Vector2i(8, 5)


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _imported() -> bool:
	return ArtTileset.is_available()


## A real house in the tree plus a HomeProps bound to it. Returns [world, props].
func _house() -> Array:
	var world: Node2D = HouseScene.instantiate()
	_tree().root.add_child(world)
	var props := HomeProps.new()
	assert_true(props.bind(world), "bound to the house")
	return [world, props]


func _state(has_leash: Variant = null) -> Node:
	var state: Node = GameStateScript.new()
	if has_leash != null:
		state.set_flag("day1.has_leash", has_leash)
	return state


func _logical_coords(world: Node, cell: Vector2i) -> Vector2i:
	return (world.call("get_tile_layer") as TileMapLayer).get_cell_atlas_coords(cell)


# --- the two cells -------------------------------------------------------------------------------

func test_it_binds_the_house_and_finds_the_marker_cells() -> void:
	if not _imported():
		return
	var parts: Array = _house()
	var props: HomeProps = parts[1]
	assert_true(props.is_bound())
	assert_eq(props.get_bowl_cell(), BOWL_CELL)
	assert_eq(props.get_hook_cell(), (parts[0] as Node).call("get_marker_cells", "object:leash")[0])
	assert_false(props.is_bowl_full(), "the bowl starts empty")
	assert_false(props.is_hook_taken(), "the leash starts on the hook")
	(parts[0] as Node).free()


func test_the_bowl_swaps_and_keeps_its_solidity_and_logical_tile() -> void:
	if not _imported():
		return
	var parts: Array = _house()
	var world: Node = parts[0]
	var props: HomeProps = parts[1]
	var grid: WorldGrid = world.call("get_grid")
	var logical_before: Vector2i = _logical_coords(world, BOWL_CELL)
	var solid_before: bool = grid.is_solid(BOWL_CELL)
	assert_true(props.set_bowl_full(true))
	assert_true(props.is_bowl_full())
	var art: TileMapLayer = (world.call("get_tile_layer") as TileMapLayer).get_node(TileVariants.ART_NAME) as TileMapLayer
	assert_eq(art.get_cell_atlas_coords(BOWL_CELL), ArtTileset.tile_ref("food_bowl_full")["coords"], "draws the full bowl")
	assert_eq(grid.is_solid(BOWL_CELL), solid_before, "same solidity")
	assert_eq(_logical_coords(world, BOWL_CELL), logical_before, "the logical layer is untouched")
	assert_true(props.set_bowl_full(false))
	assert_false(props.is_bowl_full())
	assert_eq(art.get_cell_atlas_coords(BOWL_CELL), ArtTileset.tile_ref("food_bowl")["coords"], "back to the empty bowl")
	world.free()


func test_the_hook_swaps_and_keeps_its_solidity_and_logical_tile() -> void:
	if not _imported():
		return
	var parts: Array = _house()
	var world: Node = parts[0]
	var props: HomeProps = parts[1]
	var grid: WorldGrid = world.call("get_grid")
	var cell: Vector2i = props.get_hook_cell()
	var logical_before: Vector2i = _logical_coords(world, cell)
	var solid_before: bool = grid.is_solid(cell)
	assert_true(props.set_hook_taken(true))
	assert_true(props.is_hook_taken())
	assert_eq(grid.is_solid(cell), solid_before)
	assert_eq(_logical_coords(world, cell), logical_before)
	assert_true(props.set_hook_taken(false))
	assert_false(props.is_hook_taken())
	world.free()


func test_snapshot_and_restore_return_the_cells_to_exactly_the_saved_state() -> void:
	if not _imported():
		return
	var parts: Array = _house()
	var props: HomeProps = parts[1]
	var snap: Dictionary = props.snapshot()
	assert_eq(snap, {"bowl_full": false, "hook_taken": false})
	props.set_bowl_full(true)
	props.set_hook_taken(true)
	assert_eq(props.snapshot(), {"bowl_full": true, "hook_taken": true})
	assert_true(props.restore(snap))
	assert_eq(props.snapshot(), snap)
	props.set_bowl_full(true)
	var mid: Dictionary = props.snapshot()
	props.set_bowl_full(false)
	props.set_hook_taken(true)
	assert_true(props.restore(mid))
	assert_eq(props.snapshot(), mid, "any saved state comes back")
	assert_false(props.restore({}), "not a snapshot")
	assert_false(props.restore({"bowl_full": 1, "hook_taken": 0}), "not Bools")
	(parts[0] as Node).free()


func test_apply_from_flags_shows_the_hook_empty_only_for_a_bool_true_and_the_bowl_empty() -> void:
	if not _imported():
		return
	var parts: Array = _house()
	var props: HomeProps = parts[1]
	props.set_bowl_full(true)
	var yes: Node = _state(true)
	assert_true(props.apply_from_flags(yes))
	assert_true(props.is_hook_taken(), "has_leash true: the hook is empty")
	assert_false(props.is_bowl_full(), "the bowl is empty")
	assert_true(props.apply_from_flags(yes), "idempotent")
	assert_eq(props.snapshot(), {"bowl_full": false, "hook_taken": true})
	for other: Variant in [null, false, "true", 1, 0]:
		var state: Node = _state(other)
		props.apply_from_flags(state)
		assert_false(props.is_hook_taken(), "has_leash %s: the leash hangs" % str(other))
		state.free()
	yes.free()
	(parts[0] as Node).free()


func test_a_world_without_the_art_layer_is_left_alone() -> void:
	var world := Node2D.new()
	_tree().root.add_child(world)
	var props := HomeProps.new()
	assert_false(props.bind(world), "no tile layer")
	assert_false(props.is_bound())
	assert_false(props.set_bowl_full(true))
	assert_false(props.set_hook_taken(true))
	assert_false(props.restore({"bowl_full": true, "hook_taken": true}))
	assert_false(props.apply_from_flags(null))
	assert_false(props.show_sprite("ball", FREE_A), "no grid either")
	assert_eq(props.snapshot(), {"bowl_full": false, "hook_taken": false})
	props.settle({}, true, null)  # safe
	props.settle({}, false, null)
	world.free()
	assert_false(props.bind(null), "a freed or null world")


# --- by outcome ----------------------------------------------------------------------------------

func test_an_uncommitted_run_restores_its_snapshot_and_frees_the_sprites() -> void:
	if not _imported():
		return
	var parts: Array = _house()
	var props: HomeProps = parts[1]
	var snap: Dictionary = props.snapshot()
	props.set_bowl_full(true)
	props.set_hook_taken(true)
	assert_true(props.show_sprite("ball", FREE_A))
	var state: Node = _state(false)
	props.settle(snap, false, state)
	assert_eq(props.snapshot(), snap, "restored")
	assert_false(props.has_sprite("ball"), "the ball is gone")
	state.free()
	(parts[0] as Node).free()


func test_a_committed_leash_leaves_the_hook_empty_and_a_finished_meal_the_bowl_empty() -> void:
	if not _imported():
		return
	var parts: Array = _house()
	var props: HomeProps = parts[1]
	var snap: Dictionary = props.snapshot()
	props.set_hook_taken(true)
	props.show_sprite("bone", FREE_A)
	var state: Node = _state(true)
	props.settle(snap, true, state)
	assert_true(props.is_hook_taken(), "the committed leash leaves the hook empty")
	assert_false(props.has_sprite("bone"), "the bone is freed")
	props.set_bowl_full(true)
	props.settle(snap, true, state)
	assert_false(props.is_bowl_full(), "a finished meal leaves the bowl empty")
	state.free()
	(parts[0] as Node).free()


# --- ball and bone -------------------------------------------------------------------------------

func test_a_sprite_uses_the_existing_texture_unscaled_with_nearest_filtering_under_actors() -> void:
	if not _imported():
		return
	var parts: Array = _house()
	var world: Node = parts[0]
	var props: HomeProps = parts[1]
	for kind: String in ["ball", "bone"]:
		assert_true(props.show_sprite(kind, FREE_A), kind)
		var sprite: Sprite2D = props.get_sprite(kind)
		assert_eq(sprite.texture.resource_path, HomeProps.SPRITE_FILES[kind])
		assert_eq(sprite.scale, Vector2.ONE)
		assert_eq(sprite.rotation, 0.0)
		assert_eq(sprite.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST)
		assert_eq(sprite.get_parent(), world.get_node("Actors"))
		assert_eq(props.get_sprite_cell(kind), FREE_A)
	world.free()


func test_a_sprite_is_only_placed_on_a_free_cell() -> void:
	if not _imported():
		return
	var parts: Array = _house()
	var world: Node = parts[0]
	var props: HomeProps = parts[1]
	var grid: WorldGrid = world.call("get_grid")
	assert_false(props.show_sprite("ball", BOWL_CELL), "a solid cell")
	assert_false(props.show_sprite("ball", Vector2i(-1, 0)), "out of bounds")
	assert_false(props.show_sprite("ball", Vector2i(99, 99)), "out of bounds")
	assert_false(props.show_sprite("rope", FREE_A), "unknown kind")
	var other := Node2D.new()
	assert_true(grid.occupy(other, FREE_B))
	assert_false(props.show_sprite("ball", FREE_B), "an occupied cell")
	assert_false(props.has_sprite("ball"), "nothing was drawn")
	grid.vacate(other)
	other.free()
	world.free()


func test_a_sprite_moves_one_cell_at_a_time_through_free_cells_only() -> void:
	if not _imported():
		return
	var parts: Array = _house()
	var world: Node = parts[0]
	var props: HomeProps = parts[1]
	var grid: WorldGrid = world.call("get_grid")
	assert_true(props.show_sprite("ball", FREE_A))
	assert_false(props.move_sprite("ball", FREE_C), "two cells away")
	assert_false(props.move_sprite("ball", FREE_A), "the same cell")
	var blocker := Node2D.new()
	assert_true(grid.occupy(blocker, FREE_B))
	assert_false(props.move_sprite("ball", FREE_B), "never through an occupied cell")
	grid.vacate(blocker)
	blocker.free()
	assert_true(props.move_sprite("ball", FREE_B), "a free neighbour")
	assert_true(props.is_gliding("ball"))
	assert_false(props.move_sprite("ball", FREE_C), "not while it glides")
	assert_eq(props.get_sprite_cell("ball"), FREE_B)
	var sprite: Sprite2D = props.get_sprite("ball")
	var start: Vector2 = sprite.position
	props.tick(HomeProps.STEP_S * 0.5)
	assert_true(sprite.position.x > start.x, "half way")
	assert_true(sprite.position.x < WorldGrid.cell_to_world(FREE_B).x, "not there yet")
	props.tick(HomeProps.STEP_S)
	assert_false(props.is_gliding("ball"))
	assert_eq(sprite.position, WorldGrid.cell_to_world(FREE_B) + HomeProps.FLOOR_OFFSET)
	assert_true(props.move_sprite("ball", FREE_C))
	world.free()


func test_a_sprite_glide_does_not_advance_without_ticks() -> void:
	if not _imported():
		return
	var parts: Array = _house()
	var props: HomeProps = parts[1]
	props.show_sprite("bone", FREE_A)
	props.move_sprite("bone", FREE_B)
	var sprite: Sprite2D = props.get_sprite("bone")
	var before: Vector2 = sprite.position
	await _tree().process_frame
	await _tree().process_frame
	assert_eq(sprite.position, before, "frozen until the owner ticks (a paused tree stops the owner)")
	(parts[0] as Node).free()


func test_sprites_are_freed_by_free_sprites_clear_a_new_world_and_the_world_leaving() -> void:
	if not _imported():
		return
	var parts: Array = _house()
	var props: HomeProps = parts[1]
	props.show_sprite("ball", FREE_A)
	props.show_sprite("bone", FREE_B)
	props.free_sprites()
	assert_false(props.has_sprite("ball"))
	assert_false(props.has_sprite("bone"))
	props.show_sprite("ball", FREE_A)
	var second: Array = _house()
	assert_true(props.bind(second[0]), "another world")
	assert_false(props.has_sprite("ball"), "the old world's sprite is freed on rebind")
	props.show_sprite("bone", FREE_A)
	(second[0] as Node).free()
	await _tree().process_frame
	assert_false(props.has_sprite("bone"), "the world left: the sprite is gone")
	assert_false(props.is_bound())
	props.tick(0.1)  # a stray tick after that is safe
	(parts[0] as Node).free()
	var third: Array = _house()
	(third[1] as HomeProps).show_sprite("ball", FREE_A)
	(third[1] as HomeProps).clear()
	assert_false((third[1] as HomeProps).has_sprite("ball"), "clear frees them")
	assert_false((third[1] as HomeProps).is_bound(), "and forgets the world")
	(third[0] as Node).free()

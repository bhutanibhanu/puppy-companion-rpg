## Encounter test scene (encounter-emma-cooper T21; design §5.1 "test scene" row, §9, owner decision
## 6). Script of scenes/debug/encounter_test.tscn, a plain Node root. Run it directly
## (`Godot --path . res://scenes/debug/encounter_test.tscn`, or open it in the editor and press F6
## there); it is NOT the project's main scene and adds no autoload. Its job is spec 02 §14's last line:
## reach any branch of the Emma and Cooper encounter in seconds, and adjust the numbers after playing.
## No class_name; reference it with `preload("res://scripts/encounter/encounter_test.gd")` (D-017).
##
## Boot (boot(), run from _ready unless `auto_boot` is false): it instances the REAL game's
## res://scenes/main/main.tscn (`main_scene`, null = that path) as a child, so the quick-start boot,
## NpcDirector and EncounterDirector are exactly the game's. When Main has booted (bounded wait) it
## runs `go_to("neighborhood", "from_house")` on Main's router, which makes Main's EncounterDirector
## build the encounter, then places the player on a free cell beside Emma (facing her), Cooper on a
## free cell beside her and the puppy next to the player. Emma keeps her own routine and the director's
## controller owns her once the player presses E on her. The scene changes nothing in the real boot.
## `ready_to_play(ok)` is emitted when that is done (`is_ready_to_play()`).
##
## Injection (tests, set before adding the node to the tree): `main_scene` (a PackedScene),
## `auto_boot` (false: build the key list only, boot nothing), `router` (a SceneRouter given to Main,
## null = the autoload) and `ui` (a ui.gd instance given to Main's overlay, the NpcDirector, the
## EncounterDirector and the neighborhood's Interactables, null = the UI autoload).
##
## Debug keys (`_unhandled_input`, letters F6 to F9, none of them a game key; F3 stays the game's debug
## overlay; Q, E, Space, WASD and 1-4 are the game's). Each key is also a public method, so tests call
## the methods directly:
##   F6  cycle_temperament()   curious -> cautious -> playful. Sets GameState.puppy.temperament_id,
##                             calls the puppy's refresh_color() so its idle flavor follows, and
##                             rebuilds a controller whose conversation has not started (the controller
##                             reads the temperament once, at setup). During a conversation it only
##                             takes effect after F8.
##   F7  cycle_stats()         calm -> wary -> uneasy -> tired. Sets all five stats exactly (see
##                             STAT_PRESETS) with PuppyState.set_stat. The tiers are 0, 1, 2 and 2 for the
##                             shipped tuning (the tired preset only has to be >= 1). The controller reads
##                             the stats live, so no restart is needed.
##   F8  restart_encounter()   a coroutine. Resets only this scene: erases GameState.encounters of the
##                             encounter id and the flag EncounterController.TAGS_FLAG, tears the director's
##                             controller down with the reason "controller_freed" (one the director never
##                             rebuilds after by itself), then calls the director's build_for_current_world(), which
##                             builds a fresh controller because the old one is torn down. Emma goes back to
##                             her first route cell (a fresh routine) and Cooper, the player and the puppy are
##                             put beside her again. The puppy's stats are NOT reverted (a completed
##                             encounter's stat changes stay; press F7 to set them).
##   F9  reload_tuning(path)   a coroutine, returns bool. Loads a NEW EncounterDB from `path` (a tuning.json)
##                             with the shipped encounter.json, or from the two shipped files when `path` is
##                             empty. Only a valid db replaces director.db and restarts the encounter (the
##                             same steps as F8); an invalid one changes nothing (the old db and the running
##                             encounter stay) and its errors go to the key list. A broken file never half-
##                             applies. Hand-edit data/encounters/emma_cooper/tuning.json, press F9.
##
## Key list: a CanvasLayer (layer HUD_LAYER, above the debug overlay's 50, below the fade at 100) with one
## Label at the bottom left on a dark, nearly opaque panel (plain white text, no outline: owner playtest 1
## found the outlined text unreadable): the keys, the puppy's temperament, the stat preset and the tier it gives, the
## encounter state (phase, or the recorded outcome, or none) and the last tuning-reload result. Refreshed
## every frame from build_text().
extends Node

const Self := preload("res://scripts/encounter/encounter_test.gd")
const EncounterDB := preload("res://scripts/encounter/encounter_db.gd")
const EncounterRules := preload("res://scripts/encounter/encounter_rules.gd")
const EncounterController := preload("res://scripts/encounter/encounter_controller.gd")
const DogController := preload("res://scripts/puppy/dog_controller.gd")
const NpcActor := preload("res://scripts/npc/npc_actor.gd")
const Interactable := preload("res://scripts/core/interactable.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")

const MAIN_SCENE_PATH: String = "res://scenes/main/main.tscn"
const SCENE_ID: String = "neighborhood"
const SPAWN_ID: String = "from_house"
const HUD_LAYER: int = 60
const HUD_FONT_SIZE: int = 10  # the size the UI facade uses for its own text
const HUD_MARGIN: float = 3.0
const HUD_TOP_Y: float = 26.0  # just under the toast
const HUD_BG: Color = Color(0.04, 0.04, 0.07, 0.9)
const BOOT_BUDGET_S: float = 10.0
const SETTLE_BUDGET_S: float = 2.0
const BUILD_BUDGET_S: float = 2.0
## The teardown reason used before a rebuild (EncounterController.REASONS).
const REBUILD_REASON: String = "controller_freed"

## Temperament ids in F6 order (data/puppy/temperaments.json).
const TEMPERAMENTS: Array[String] = ["curious", "cautious", "playful"]
## F7 presets, in order. Each one sets all five stats.
const STAT_PRESETS: Array[Dictionary] = [
	{"id": "calm", "stats": {"bond": 50.0, "confidence": 60.0, "social_comfort": 60.0, "energy": 100.0, "stress": 0.0}},
	{"id": "wary", "stats": {"bond": 50.0, "confidence": 60.0, "social_comfort": 60.0, "energy": 100.0, "stress": 60.0}},
	{"id": "uneasy", "stats": {"bond": 50.0, "confidence": 30.0, "social_comfort": 60.0, "energy": 100.0, "stress": 70.0}},
	{"id": "tired", "stats": {"bond": 50.0, "confidence": 60.0, "social_comfort": 60.0, "energy": 20.0, "stress": 55.0}},
]
## Placement preferences: the cell of the player and of Cooper beside Emma, in neighbor order.
const PLAYER_SIDES: Array[Vector2i] = [Vector2i.LEFT, Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN]
const COOPER_SIDES: Array[Vector2i] = [Vector2i.DOWN, Vector2i.RIGHT, Vector2i.UP, Vector2i.LEFT]
## Short lines, so the panel stays narrow (the toast is centered at the top, the dialogue at the bottom).
const KEYS_TEXT: String = "F6 temperament   F7 stats\nF8 restart   F9 reload tuning\nE talk   Q observe   Space actions\nWASD move   F3 info"

## Emitted when boot() has finished (`ok`: the neighborhood loaded and the encounter was built).
signal ready_to_play(ok: bool)

var main_scene: PackedScene = null
var auto_boot: bool = true
var router: Node = null
var ui: Node = null

var _main: Node = null
var _hud: CanvasLayer = null
var _label: Label = null
var _panel: PanelContainer = null
var _ready_to_play: bool = false
var _stat_index: int = -1  # -1 = the game's start values
var _reload_message: String = "none yet"
var _home_cell: Vector2i = WorldGrid.NO_CELL  # Emma's cell when the scene loaded: her first route cell
var _last_text: String = ""


func _ready() -> void:
	_build_hud()
	if auto_boot:
		boot()  # a coroutine, deliberately not awaited here


func _process(_delta: float) -> void:
	_refresh_label()


# --- Boot ----------------------------------------------------------------------------------------

## The Main instance this scene created (null before boot, or when boot never got that far).
func get_main() -> Node:
	return _main if _main != null and is_instance_valid(_main) else null


func is_ready_to_play() -> bool:
	return _ready_to_play


## The encounter director of the Main this scene booted (null before boot).
func get_director() -> Node:
	var main: Node = get_main()
	return main.call("get_encounter_director") if main != null else null


## Boots the real game and walks to the neighborhood (see the header). A coroutine; true on success.
func boot() -> bool:
	var ok: bool = await _boot()
	_ready_to_play = true
	ready_to_play.emit(ok)
	return ok


func _boot() -> bool:
	var scene: PackedScene = main_scene if main_scene != null else load(MAIN_SCENE_PATH) as PackedScene
	if scene == null:
		return _fail("cannot load %s" % MAIN_SCENE_PATH)
	_main = scene.instantiate()
	if router != null:
		_main.set("router", router)
	add_child(_main)  # Main._ready: new_game, World, puppy, directors, go_to("house")
	if not await _wait_until(func() -> bool: return _main.call("is_booted"), BOOT_BUDGET_S):
		return _fail("Main did not finish booting in %d s" % int(BOOT_BUDGET_S))
	var game_router: Node = _main.call("get_router")
	var director: Node = get_director()
	if director == null:
		return _fail("Main has no EncounterDirector")
	if ui != null:
		_inject_ui()
	if not await game_router.call("go_to", SCENE_ID, SPAWN_ID):
		return _fail("could not go to %s/%s: %s" % [SCENE_ID, SPAWN_ID, game_router.call("get_errors")])
	if ui != null:
		_inject_ui_into_world()
	if not await _wait_until(func() -> bool: return director.call("get_controller") != null, BUILD_BUDGET_S):
		return _fail("the encounter was not built (see the errors above)")
	var emma: NpcActor = _emma()
	if emma != null:
		_home_cell = emma.get_mover().cell
	await _place_party()
	return true


func _fail(problem: String) -> bool:
	push_error("EncounterTest: " + problem)
	_reload_message = "BOOT FAILED: " + problem
	return false


func _inject_ui() -> void:
	var main: Node = get_main()
	main.call("get_overlay").set("ui", ui)
	main.call("get_npc_director").set("ui", ui)
	get_director().set("ui", ui)


func _inject_ui_into_world() -> void:
	var world: Node = _router().call("get_world")
	for node: Node in get_tree().get_nodes_in_group(Interactable.GROUP):
		var npc: NpcActor = node.get_parent() as NpcActor
		if npc != null and npc.has_talk_override():
			continue  # the encounter's override facade on Emma's Interactable stays as it is
		if world != null and world.is_ancestor_of(node):
			node.set("ui", ui)


# --- Debug keys ----------------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	var code: Key = key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
	match code:
		KEY_F6:
			cycle_temperament()
		KEY_F7:
			cycle_stats()
		KEY_F8:
			restart_encounter()  # a coroutine, fire and forget
		KEY_F9:
			reload_tuning()  # a coroutine, fire and forget
		_:
			return
	if is_inside_tree():
		get_viewport().set_input_as_handled()


## F6: the puppy's next temperament (see the header). Returns the new id.
func cycle_temperament() -> String:
	var current: int = TEMPERAMENTS.find(GameState.puppy.temperament_id)
	var next_id: String = TEMPERAMENTS[(current + 1) % TEMPERAMENTS.size()]
	GameState.puppy.temperament_id = next_id
	var puppy: DogController = _puppy()
	if puppy != null:
		puppy.refresh_color()
	var director: Node = get_director()
	var controller: Node = director.call("get_controller") if director != null else null
	if controller != null and not controller.call("is_active"):
		_rebuild_controller()
	return next_id


## F7: the next stat preset (see the header). Returns the preset id.
func cycle_stats() -> String:
	_stat_index = (_stat_index + 1) % STAT_PRESETS.size()
	var preset: Dictionary = STAT_PRESETS[_stat_index]
	var stats: Dictionary = preset["stats"]
	for stat: String in stats:
		GameState.puppy.set_stat(stat, float(stats[stat]))
	return str(preset["id"])


## F8: a fresh encounter in this scene (see the header). A coroutine; true when a live controller
## exists afterwards.
func restart_encounter() -> bool:
	var director: Node = get_director()
	if director == null:
		return false
	var encounter_id: String = _db().get_encounter_id()
	var state: Object = _state()
	state.encounters.erase(encounter_id)
	state.flags.erase(EncounterController.TAGS_FLAG)
	var built: bool = _rebuild_controller()
	await _place_party(true)
	return built and director.call("get_controller") != null


## F9: reload the tuning without restarting the game (see the header). A coroutine; true when the new
## data was valid and is in use.
func reload_tuning(path: String = "") -> bool:
	var director: Node = get_director()
	if director == null:
		_reload_message = "no director: the scene is not booted"
		return false
	var fresh: EncounterDB
	if path.is_empty():
		fresh = EncounterDB.load_default()
	else:
		fresh = EncounterDB.load_files(EncounterDB.DEFAULT_ENCOUNTER, path)
	if not fresh.is_valid():
		var errors: PackedStringArray = fresh.get_errors()
		_reload_message = "FAILED, old tuning kept (%d errors): %s" % [errors.size(), _short(errors[0])]
		push_warning("EncounterTest: tuning reload rejected: %s" % [errors])
		return false
	director.set("db", fresh)
	_reload_message = "OK, new tuning in use (%s)" % [path if not path.is_empty() else "shipped files"]
	await restart_encounter()
	return true


## Tears down the director's controller (if any) and builds a fresh one with the director's public
## API. The reason "controller_freed" is one the director never rebuilds after (a "cancelled",
## "scene_changed" or "world_detached" teardown makes it rebuild by itself), so there is no second,
## automatic build. Returns build_for_current_world()'s result. Synchronous.
func _rebuild_controller() -> bool:
	var director: Node = get_director()
	if director == null:
		return false
	var old: Node = director.call("get_controller")
	if old != null:
		old.call("teardown", REBUILD_REASON)
	return director.call("build_for_current_world")


# --- Placement -----------------------------------------------------------------------------------

## Puts Emma (when `reset_emma`), Cooper, the player and the puppy beside each other. Waits (bounded)
## for everyone to stop first, because GridMover.place refuses a mover that is mid-step.
func _place_party(reset_emma: bool = false) -> void:
	var emma: NpcActor = _emma()
	var world: Node = _router().call("get_world")
	if emma == null or world == null or not emma.is_placed():
		return
	var grid: WorldGrid = world.call("get_grid")
	var player: Node = _router().call("get_player")
	var puppy: DogController = _puppy()
	var cooper: DogController = _cooper(world)
	var actors: Array = [emma, player, puppy, cooper]
	await _wait_until(func() -> bool: return not _any_moving(actors), SETTLE_BUDGET_S)
	if reset_emma and _home_cell != WorldGrid.NO_CELL and not grid.is_blocked(_home_cell, emma):
		emma.place_on(grid, _home_cell, Vector2i.DOWN)  # a fresh routine, from her first cell
	var reserved: Array[Vector2i] = NpcActor.reserved_cells(world)
	var emma_cell: Vector2i = emma.get_mover().cell
	if cooper != null:
		var cooper_cell: Vector2i = _free_side(grid, emma_cell, COOPER_SIDES, reserved, cooper)
		if cooper_cell != WorldGrid.NO_CELL and cooper.get_mover().place(cooper_cell, DogController.facing_toward(cooper_cell, emma_cell)):
			cooper.follow.reset()
	var player_mover: GridMover = player.call("get_mover")
	var player_cell: Vector2i = player_mover.cell
	if WorldGrid.manhattan(player_cell, emma_cell) != 1:
		player_cell = _free_side(grid, emma_cell, PLAYER_SIDES, reserved, player)
		if player_cell != WorldGrid.NO_CELL:
			player_mover.place(player_cell, DogController.facing_toward(player_cell, emma_cell))
	if player_cell != WorldGrid.NO_CELL:
		player_mover.place(player_mover.cell, DogController.facing_toward(player_mover.cell, emma_cell))
	if puppy != null:
		puppy.follow.reset()
		puppy.follow.place_near_leader()


## The first neighbor of `from` along `sides` that `actor` may stand on and that is no door or spawn.
func _free_side(grid: WorldGrid, from: Vector2i, sides: Array[Vector2i], reserved: Array[Vector2i],
		actor: Object) -> Vector2i:
	for side: Vector2i in sides:
		var cell: Vector2i = from + side
		if grid.in_bounds(cell) and not grid.is_blocked(cell, actor) and not cell in reserved:
			return cell
	return WorldGrid.NO_CELL


func _any_moving(actors: Array) -> bool:
	for actor: Variant in actors:
		if actor != null and is_instance_valid(actor):
			var mover: GridMover = (actor as Node).call("get_mover") as GridMover
			if mover != null and mover.is_moving():
				return true
	return false


# --- Lookups -------------------------------------------------------------------------------------

func _router() -> Node:
	var main: Node = get_main()
	return main.call("get_router") if main != null else SceneRouter


func _state() -> Object:
	var director: Node = get_director()
	var injected: Variant = director.get("state") if director != null else null
	return injected if injected != null and is_instance_valid(injected) else GameState


func _db() -> EncounterDB:
	return get_director().call("get_db")


func _emma() -> NpcActor:
	var main: Node = get_main()
	if main == null or get_director() == null:
		return null
	return main.call("get_npc_director").call("get_npc", _db().get_npc_id()) as NpcActor


func _puppy() -> DogController:
	var main: Node = get_main()
	return main.call("get_puppy") as DogController if main != null else null


func _cooper(world: Node) -> DogController:
	var actors: Node = world.get_node_or_null("Actors")
	if actors == null:
		return null
	for child: Node in actors.get_children():
		var dog: DogController = child as DogController
		if dog != null and dog.npc_mode and not dog.is_queued_for_deletion():
			return dog
	return null


# --- Key list ------------------------------------------------------------------------------------

func _build_hud() -> void:
	_hud = CanvasLayer.new()
	_hud.name = "KeyList"
	_hud.layer = HUD_LAYER
	add_child(_hud)
	# A plain dark panel with plain white text: no outline (it smeared the small font into a blur).
	var panel: PanelContainer = PanelContainer.new()
	panel.name = "Panel"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel = panel
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = HUD_BG
	box.content_margin_left = 5.0
	box.content_margin_right = 5.0
	box.content_margin_top = 3.0
	box.content_margin_bottom = 3.0
	panel.add_theme_stylebox_override("panel", box)
	_hud.add_child(panel)
	_label = Label.new()
	_label.name = "Text"
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", HUD_FONT_SIZE)
	_label.add_theme_color_override("font_color", Color.WHITE)
	_label.add_theme_constant_override("line_spacing", 1)
	panel.add_child(_label)
	_refresh_label()


func get_label() -> Label:
	return _label


## The key list text now (what the label shows).
func get_text() -> String:
	return build_text(_snapshot())


func _snapshot() -> Dictionary:
	var preset: String = "start values"
	if _stat_index >= 0:
		preset = str(STAT_PRESETS[_stat_index]["id"])
	var tier: Variant = null
	var phase: String = "not booted"
	var director: Node = get_director()
	if director != null:
		var encounter: EncounterDB = _db()
		var tiers: Variant = encounter.get_tuning("tiers")
		if tiers is Dictionary:
			var stats: Dictionary = {}
			for stat: String in GameState.puppy.STATS:
				stats[stat] = GameState.puppy.get_stat(stat)
			tier = EncounterRules.tier_of(stats, tiers)
		var controller: Node = director.call("get_controller")
		var encounter_id: String = encounter.get_encounter_id()
		if _state().call("is_encounter_completed", encounter_id):
			phase = "done: " + str(_state().call("get_encounter", encounter_id).get("outcome", "?"))
		elif controller != null:
			phase = str(controller.call("get_phase_name"))
		else:
			phase = "no encounter"
	return {
		"temperament": GameState.puppy.temperament_id, "preset": preset, "tier": tier,
		"phase": phase, "reload": _reload_message,
	}


## The key list text for `snapshot` {temperament, preset, tier (int or null), phase, reload}. Pure.
static func build_text(snapshot: Dictionary) -> String:
	var tier: Variant = snapshot.get("tier")
	return "%s\ntemperament: %s\nstats: %s (tier %s)\nencounter: %s\ntuning reload: %s" % [
		KEYS_TEXT, snapshot.get("temperament", "-"), snapshot.get("preset", "-"),
		str(tier) if tier != null else "-", snapshot.get("phase", "-"), snapshot.get("reload", "-")]


func _refresh_label() -> void:
	if _label == null:
		return
	var text: String = get_text()
	if text != _last_text:
		_last_text = text
		_label.text = text
		_panel.reset_size()
	_place_panel()


## Bottom left normally (the bubbles, toasts and emotes are drawn higher up); top left, under the toast,
## while a dialogue or menu is open (the dialogue box fills the bottom of the view and the panel would
## hide the start of its lines).
func _place_panel() -> void:
	if _panel == null:
		return
	var talking: bool = false
	var facade: Node = ui if ui != null and is_instance_valid(ui) else UI
	if facade != null and facade.has_method("is_dialogue_open"):
		talking = facade.call("is_dialogue_open") or facade.call("is_choice_open")
	var view: Vector2 = get_viewport().get_visible_rect().size
	var y: float = HUD_TOP_Y if talking else view.y - _panel.size.y - HUD_MARGIN
	_panel.position = Vector2(HUD_MARGIN, y)


## `text` cut to one short line for the key list.
static func _short(text: String, limit: int = 46) -> String:
	var line: String = text.get_slice("\n", 0)
	return line if line.length() <= limit else line.substr(0, limit - 3) + "..."


# --- Waiting -------------------------------------------------------------------------------------

## Waits (frames) until `cond` is true or `budget_s` seconds pass. Returns the final value.
func _wait_until(cond: Callable, budget_s: float) -> bool:
	var deadline: int = Time.get_ticks_msec() + int(budget_s * 1000.0)
	while not cond.call() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	return cond.call()

## Main boot scene (foundation T12, DECISIONS D-026). Script on the `Main` root `Node` of
## scenes/main/main.tscn, the project's `run/main_scene` (D-008).
##
## DEBUG QUICK-START, NOT THE OPENING FLOW. Running the project drops you straight into the
## house with default content so the foundation is playable. The opening lane replaces this
## quick-start (title menu, character and puppy creation) and owns this file's _ready() from then
## on. Keep it thin: it only wires the pieces the other modules already provide.
##
## _ready():
##  0. WindowFit.fit(get_window()) (D-037): sizes the windowed game to the largest whole multiple
##     of the 480×270 base that fits the screen. It skips headless, editor-embedded and movie
##     runs. opening-flow: keep this call first when you replace the quick-start _ready() body.
##  1. Defaults from ContentDB (never hard-coded ids): build_defaults(). Player = the first preset
##     (its id and default top/bottom colors), name PLAYER_NAME ("Sam", D-013). Puppy =
##     PuppyState.from_balance() with the first breed, that breed's first fur, temperament
##     TEMPERAMENT_ID, name PUPPY_NAME. Missing content is push_error'ed and replaced by empty ids
##     (the puppy then shows its gray placeholder), never a crash.
##  2. GameState.new_game(profile, puppy).
##  3. A `World` Node2D child, handed to the router with set_world_parent() (D-023).
##  4. The puppy (DogController, puppy-m1; D-024, D-033): instanced, refresh_color(),
##     attach_to_player(router). It joins the house on the first swap.
##  5. The F3 debug overlay (scripts/core/debug_overlay.gd), hidden until F3.
##  6. _install_dialogue(): a `DialogueDirector` child (the dialogue lane's presenter,
##     scripts/dialogue/dialogue_director.gd, D-031). On entering the tree it registers its
##     handler on the `UI` autoload (UI.set_dialogue_handler; this neither builds the UI nor loads
##     dialogue files, its DialogueDB loads lazily on the first conversation) and it clears that
##     handler when it leaves the tree with Main. Idempotent.
##     opening-flow: keep calling _install_dialogue() before the first dialogue can play when you
##     replace this quick-start _ready() body (contract change D-031, docs/lanes/dialogue.md).
##  7. _install_npcs(): an `NpcDirector` child (the npc lane's spawner,
##     scripts/npc/npc_director.gd, D-039) bound to this Main's router (get_router()). On that
##     router's Events.scene_changed it spawns the NPCs of data/npcs/ whose `scene` matches into
##     the new world's `Actors` (spec 03 M1: Emma in the neighborhood). It reads nothing at boot
##     (its NpcDB loads lazily on the first scene change) and is freed with Main. Idempotent.
##     opening-flow: keep calling _install_npcs() before the first go_to when you replace this
##     quick-start _ready() body (contract change D-039, docs/lanes/npc.md).
##  8. _install_encounters(): an `EncounterDirector` child (the encounter lane's director,
##     scripts/encounter/encounter_director.gd, design §7) bound to this Main's router
##     (get_router()). It defaults its NPC director and puppy from this Main
##     (get_npc_director(), get_puppy()), so it must be installed after _install_npcs(). On that
##     router's Events.scene_changed it builds the Emma and Cooper encounter for the
##     neighborhood; it connects after the NpcDirector, so Emma already exists when it looks her
##     up (it also retries once on the next frame). It reads nothing at boot (its EncounterDB
##     loads lazily) and is freed with Main. Idempotent.
##  9. `await router.go_to(START_SCENE, START_SPAWN)`, then `booted(ok)`.
##
## Install order, exactly: `WindowFit.fit` -> `_install_dialogue()` -> `_install_npcs()` ->
## `_install_encounters()` -> first `go_to`. opening-flow: keep this order when you replace
## _ready() (the encounter director must connect Events.scene_changed after the NpcDirector, and
## both before the first go_to; contract change, docs/lanes/encounter.md).
##
## `router` is the SceneRouter to drive. It defaults to the `SceneRouter` autoload; tests assign a
## fresh router instance BEFORE adding Main to the tree, so the autoload stays idle.
## The director always uses the `UI` and `GameState` autoloads: its handler lives on the UI
## autoload only while Main is in the tree. `get_dialogue_director()` returns it (null before
## _ready). `get_npc_director()` returns the NPC director (null before _ready); its `ui` is null
## (NPCs use the `UI` autoload) unless a test injects one. `get_encounter_director()` returns the
## encounter director (null before _ready); its `ui` is likewise null unless a test injects one.
## Reference it as `const Main := preload("res://scripts/core/main.gd")` (D-017).
extends Node

const ContentDB := preload("res://scripts/core/content_db.gd")
const PlayerProfile := preload("res://scripts/core/player_profile.gd")
const PuppyState := preload("res://scripts/core/puppy_state.gd")
const SceneRouterScript := preload("res://scripts/core/scene_router.gd")
const DogController := preload("res://scripts/puppy/dog_controller.gd")
const DebugOverlay := preload("res://scripts/core/debug_overlay.gd")
const DialogueDirector := preload("res://scripts/dialogue/dialogue_director.gd")
const NpcDirector := preload("res://scripts/npc/npc_director.gd")
const EncounterDirector := preload("res://scripts/encounter/encounter_director.gd")
const WindowFit := preload("res://scripts/core/window_fit.gd")

const PUPPY_SCENE_PATH: String = "res://scenes/actors/dog/dog.tscn"
## Debug default player name. Not "Alex": spec 03 has a pedestrian NPC named Alex (D-013).
const PLAYER_NAME: String = "Sam"
const PUPPY_NAME: String = "Biscuit"
const TEMPERAMENT_ID: String = "curious"
const START_SCENE: String = "house"
const START_SPAWN: String = "start"

## Emitted once the first go_to finishes (`ok` is its result).
signal booted(ok: bool)

## The router to drive. null = the `SceneRouter` autoload. Set before _ready (tests).
var router: SceneRouterScript = null

var _world: Node2D = null
var _puppy: DogController = null
var _overlay: DebugOverlay = null
var _dialogue_director: DialogueDirector = null
var _npc_director: NpcDirector = null
var _encounter_director: EncounterDirector = null
var _booted: bool = false


func _ready() -> void:
	WindowFit.fit(get_window())
	var r: SceneRouterScript = get_router()
	var db: ContentDB = ContentDB.load_default()
	var defaults: Dictionary = build_defaults(db)
	GameState.new_game(defaults["profile"], defaults["puppy"])

	_world = Node2D.new()
	_world.name = "World"
	add_child(_world)
	r.set_world_parent(_world)

	_puppy = (load(PUPPY_SCENE_PATH) as PackedScene).instantiate() as DogController
	_puppy.refresh_color(db)
	_puppy.attach_to_player(r)

	_overlay = DebugOverlay.new()
	_overlay.name = "DebugOverlay"
	_overlay.router = r
	_overlay.puppy = _puppy
	add_child(_overlay)

	_install_dialogue()
	_install_npcs()
	_install_encounters()

	var ok: bool = await r.go_to(START_SCENE, START_SPAWN)
	if not ok:
		push_error("Main: could not start in %s/%s: %s" % [START_SCENE, START_SPAWN, r.get_errors()])
	_booted = true
	booted.emit(ok)


func _notification(what: int) -> void:
	# Before the first swap the puppy is outside the tree; nothing else would free it.
	if what == NOTIFICATION_PREDELETE and is_instance_valid(_puppy) and not _puppy.is_inside_tree():
		_puppy.free()


## The router in use: `router`, else the SceneRouter autoload.
func get_router() -> SceneRouterScript:
	return router if router != null else SceneRouter


## The `World` node world scenes go under (null before _ready).
func get_world_host() -> Node2D:
	return _world


func get_puppy() -> DogController:
	return _puppy if is_instance_valid(_puppy) else null


func get_overlay() -> DebugOverlay:
	return _overlay


## The DialogueDirector child added by _install_dialogue() (null before it ran).
func get_dialogue_director() -> DialogueDirector:
	return _dialogue_director if is_instance_valid(_dialogue_director) else null


## Adds the `DialogueDirector` child (default UI and GameState autoloads, lazy DB), which
## registers the dialogue handler on the UI autoload while Main is in the tree (D-031). Does
## nothing if it is already installed. opening-flow: keep calling this from _ready() before the
## first dialogue can play.
func _install_dialogue() -> void:
	if get_dialogue_director() != null:
		return
	_dialogue_director = DialogueDirector.new()
	_dialogue_director.name = "DialogueDirector"
	add_child(_dialogue_director)


## The NpcDirector child added by _install_npcs() (null before it ran).
func get_npc_director() -> NpcDirector:
	return _npc_director if is_instance_valid(_npc_director) else null


## Adds the `NpcDirector` child, bound to get_router(), which spawns data/npcs/ NPCs into each
## world its router swaps in (D-039). Does nothing if it is already installed. opening-flow: keep
## calling this from _ready() before the first go_to.
func _install_npcs() -> void:
	if get_npc_director() != null:
		return
	_npc_director = NpcDirector.new()
	_npc_director.name = "NpcDirector"
	_npc_director.router = get_router()
	add_child(_npc_director)


## The EncounterDirector child added by _install_encounters() (null before it ran).
func get_encounter_director() -> EncounterDirector:
	return _encounter_director if is_instance_valid(_encounter_director) else null


## Adds the `EncounterDirector` child, bound to get_router(), which builds the Emma and Cooper
## encounter in the neighborhood its router swaps in. Does nothing if it is already installed.
## It takes its NPC director and puppy from this Main, so call it after _install_npcs().
## opening-flow: keep calling this from _ready() right after _install_npcs() and before the first
## go_to.
func _install_encounters() -> void:
	if get_encounter_director() != null:
		return
	_encounter_director = EncounterDirector.new()
	_encounter_director.name = "EncounterDirector"
	_encounter_director.router = get_router()
	add_child(_encounter_director)


## True once the first go_to has finished (successfully or not).
func is_booted() -> bool:
	return _booted


## The quick-start defaults from `db`: {"profile": PlayerProfile, "puppy": PuppyState}. Pure
## apart from push_error: missing content (load errors, no presets, no breeds, a breed without
## furs, no TEMPERAMENT_ID) is reported and left as empty ids, so boot never crashes.
static func build_defaults(db: ContentDB) -> Dictionary:
	for problem: String in db.get_errors():
		push_error("Main: content problem (booting anyway): " + problem)

	var profile: PlayerProfile = PlayerProfile.new()
	profile.name = PLAYER_NAME
	var presets: Array[Dictionary] = db.list_presets()
	if presets.is_empty():
		push_error("Main: no player presets in ContentDB, using an empty preset")
	else:
		profile.preset_id = presets[0]["id"]
		profile.top_color = presets[0]["top_color"]
		profile.bottom_color = presets[0]["bottom_color"]

	var puppy: PuppyState = PuppyState.from_balance()
	puppy.name = PUPPY_NAME
	var breeds: Array[Dictionary] = db.list_breeds()
	if breeds.is_empty():
		push_error("Main: no breeds in ContentDB, the puppy has no breed or fur")
	else:
		puppy.breed_id = breeds[0]["id"]
		var furs: Array = breeds[0]["furs"]
		if furs.is_empty():
			push_error("Main: breed \"%s\" has no furs" % puppy.breed_id)
		else:
			puppy.fur_id = furs[0]["id"]
	var has_temperament: bool = false
	for temperament: Dictionary in db.list_temperaments():
		if temperament["id"] == TEMPERAMENT_ID:
			has_temperament = true
	if has_temperament:
		puppy.temperament_id = TEMPERAMENT_ID
	else:
		push_error("Main: temperament \"%s\" not in ContentDB, the puppy has none" % TEMPERAMENT_ID)
	return {"profile": profile, "puppy": puppy}

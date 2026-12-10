## Main boot scene (foundation T12, DECISIONS D-026). Script on the `Main` root `Node` of
## scenes/main/main.tscn, the project's `run/main_scene` (D-008).
##
## START MODES (opening-flow T3, D-083). `start_mode` picks what _ready() does after the shared wiring:
##  - QUICK: the debug quick-start (D-026). Default content, GameState.new_game, straight into the
##    house, the F3 overlay installed, no opening sequence and no gates. Tests and debugging use it.
##    `booted(ok)` fires after the first go_to and `game_started(ok)` right after it.
##  - MENU: the real game. The same install order, but NO new_game, NO go_to, NO world, and the
##    puppy is created outside the tree. The title screen is shown (opening lane, T6) and
##    `booted(true)` means only "boot wiring done, the title is up". `game_started(ok)` fires after a
##    New Game's first go_to. Code that needs "the world is loaded and the player can act" waits for
##    `game_started`, not `booted`. The F3 overlay (it prints the temperament and the raw stats,
##    which spec 08 keeps out of the normal game) is installed only with the user arg
##    `-- --debug-overlay`.
##  - AUTO (the default): MENU when this node is the tree's `current_scene` (the project's main scene
##    in a real run; verified at T1: true in a real run, null under the test runner) and the user arg
##    `-- --quick-start` is absent, else QUICK. So every test that instances main.tscn under the runner
##    keeps getting QUICK without any edit.
## Keep it thin: _ready() only wires the pieces the other modules already provide.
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
##  8b. _install_audio(): an `AudioDirector` child (audio-m1, scripts/audio/audio_director.gd, D-100):
##     the music and the sound effects. It only listens (Events, `game_started`, the encounter
##     director's `encounter_completed`), so it comes right after _install_encounters() and before
##     _install_opening() (which hands the opening flow to it). Idempotent. `get_audio_director()`.
##  9. `await router.go_to(START_SCENE, START_SPAWN)`, then `booted(ok)`.
## MENU only, day-flow T12 (design §9): `_install_day()` runs straight after `_install_encounters()`
## (QUICK never installs it, so `get_day_flow()` is null there). It adds the day lane's `DayFlow` child
## (scripts/day/day_flow.gd: the first exit, the end-of-walk prompt, the confirmed sequence and the end card),
## bound to this Main's router, `ui`, `get_puppy` and encounter director, and connects `game_started` to its
## `on_game_started` once (the playtime clock). Its `show_card` builds an `EndCard` child of Main. Idempotent.
##
## Return to the title (day-flow T17, design §10, MENU mode only, additive): `await return_to_title()` ends the game as a
## fresh session. `request_return_to_title()` is its synchronous front door (the end card's "Back to the menu" needs an
## answer at once): it runs the same checks and, when they pass, starts the return without awaiting it and returns true.
## Both refuse (false, NOTHING changed, no signal) in QUICK mode, with no game running (no `game_started(true)` since the
## last title), with a dialogue or choice open on the UI, with the pause menu open, while the router transitions, or while a
## return already runs. Otherwise: `returning_to_title` (the session is still intact: audio may fade out), the input lock
## `returning`, then `router.reset_session(callable)`, whose callable runs while the screen is black and in this order:
## DayFlow.reset(), the OLD puppy detached, taken out of the tree and freed and a NEW one built by `_make_puppy()` (the same
## code `_ready()` uses) and attached to the router, the debug overlay's puppy re-pointed, `returning` popped, then
## `GameState.new_game()` (it clears every lock), then `OpeningFlow.reset_for_title(new puppy)` (which shows the title).
## After the fade-in `returned_to_title` is emitted (the title is up, GameState fresh, no world, the puppy a new node).
## It never touches AudioServer, a bus, a setting or a node this script did not make, and connects nothing on Events.
## Holders of the puppy: the directors and DayFlow ask `get_puppy()` each time; OpeningFlow gets the new node from
## reset_for_title; the overlay is re-pointed here.
##
## Install order, exactly (`_install_home_actions()` and `_install_day()` only add a call after the third install): `WindowFit.fit` ->
## `_install_dialogue()` -> `_install_npcs()` -> `_install_encounters()` -> `_install_home_actions()` (both modes) -> (MENU only) `_install_day()` ->
## `_install_audio()` -> first `go_to`. opening-flow: keep this order when you replace
## _ready() (the encounter director must connect Events.scene_changed after the NpcDirector, and
## both before the first go_to; contract change, docs/lanes/encounter.md).
##
## `router` is the SceneRouter to drive. It defaults to the `SceneRouter` autoload; tests assign a
## fresh router instance BEFORE adding Main to the tree, so the autoload stays idle.
## The dialogue director uses the `UI` autoload (or the injected `ui`) and the `GameState` autoload: its
## handler lives on that UI only while Main is in the tree. `get_dialogue_director()` returns it (null before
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
const OpeningFlow := preload("res://scripts/menus/opening_flow.gd")
const HomeActions := preload("res://scripts/menus/home_actions.gd")
const DayFlow := preload("res://scripts/day/day_flow.gd")
const EndCard := preload("res://scripts/day/end_card.gd")
const AudioDirector := preload("res://scripts/audio/audio_director.gd")
const WindowFit := preload("res://scripts/core/window_fit.gd")

const PUPPY_SCENE_PATH: String = "res://scenes/actors/dog/dog.tscn"
## Debug default player name. Not "Alex": spec 03 has a pedestrian NPC named Alex (D-013).
const PLAYER_NAME: String = "Sam"
const PUPPY_NAME: String = "Biscuit"
const TEMPERAMENT_ID: String = "curious"
const START_SCENE: String = "house"
const START_SPAWN: String = "start"
## User args (after `--` on the command line).
const ARG_QUICK_START: String = "--quick-start"
const ARG_DEBUG_OVERLAY: String = "--debug-overlay"

enum StartMode { AUTO, MENU, QUICK }

## Emitted once boot is done. QUICK: after the first go_to (`ok` is its result). MENU: once the title
## is up (`ok` is true), before any world, player or puppy is in the tree.
signal booted(ok: bool)
## Emitted after a game's first go_to finishes (`ok` is its result): the world is loaded and the
## player can act. QUICK fires it right after `booted`. MENU fires it after New Game's go_to.
signal game_started(ok: bool)
## Emitted once at the start of a return to the title (day-flow T17), the session still intact. audio-m1 may fade out.
signal returning_to_title
## Emitted once at the end of a return, after the fade-in: the title is up, GameState is fresh, the world, the player's
## placement and the old puppy are gone (the puppy is a new node).
signal returned_to_title

## The input lock held for the whole of a return to the title (popped before GameState.new_game()).
const LOCK_RETURNING: String = "returning"

## The router to drive. null = the `SceneRouter` autoload. Set before _ready (tests).
var router: SceneRouterScript = null
## Which boot to run (see the header). Set before _ready (tests, debugging).
var start_mode: StartMode = StartMode.AUTO
## The UI facade the directors and the opening flow talk to. null = the `UI` autoload. Set before
## _ready (tests inject a fresh instance so the autoload stays idle).
var ui: Node = null
## The user args (after `--`). Tests assign before _ready.
var user_args: PackedStringArray = OS.get_cmdline_user_args()
## Where the audio levels are kept (audio-m1). Empty = the default `user://settings.cfg`. Tests set a temp
## path BEFORE Main enters the tree, so no test writes the player's real settings file.
var audio_settings_path: String = ""

var _world: Node2D = null
var _puppy: DogController = null
var _overlay: DebugOverlay = null
var _dialogue_director: DialogueDirector = null
var _npc_director: NpcDirector = null
var _encounter_director: EncounterDirector = null
var _opening: OpeningFlow = null
var _home_actions: HomeActions = null
var _day: DayFlow = null
var _audio_director: AudioDirector = null
var _booted: bool = false
## True from a `game_started(true)` until a completed return (see return_to_title).
var _game_running: bool = false
## True while a return to the title runs.
var _returning: bool = false


func _ready() -> void:
	WindowFit.fit(get_window())
	var mode: StartMode = resolve_mode(start_mode, get_tree().current_scene == self, user_args)
	var r: SceneRouterScript = get_router()
	var db: ContentDB = ContentDB.load_default()
	if mode == StartMode.QUICK:
		var defaults: Dictionary = build_defaults(db)
		GameState.new_game(defaults["profile"], defaults["puppy"])

	_world = Node2D.new()
	_world.name = "World"
	add_child(_world)
	r.set_world_parent(_world)

	game_started.connect(_on_game_started)  # the "a game is running" marker of return_to_title (one connection, ever)
	_puppy = _make_puppy(mode == StartMode.QUICK, db)
	_puppy.attach_to_player(r)

	if wants_overlay(mode, user_args):
		_overlay = DebugOverlay.new()
		_overlay.name = "DebugOverlay"
		_overlay.router = r
		_overlay.puppy = _puppy
		add_child(_overlay)

	_install_dialogue()
	_install_npcs()
	_install_encounters()
	_install_home_actions()
	if mode == StartMode.MENU:
		_install_day()
	_install_audio()

	if mode == StartMode.MENU:
		_install_opening()
		_opening.show_title()
		_booted = true
		booted.emit(true)
		return

	var ok: bool = await r.go_to(START_SCENE, START_SPAWN)
	if not ok:
		push_error("Main: could not start in %s/%s: %s" % [START_SCENE, START_SPAWN, r.get_errors()])
	_booted = true
	booted.emit(ok)
	game_started.emit(ok)


## A new puppy node, outside the tree and not attached (day-flow T17: `_ready()`'s own lines, extracted unchanged).
## `quick` (QUICK mode) refreshes its colors from `db`; MENU leaves that to the opening flow once the puppy has been created.
func _make_puppy(quick: bool, db: ContentDB) -> DogController:
	var puppy: DogController = (load(PUPPY_SCENE_PATH) as PackedScene).instantiate() as DogController
	if quick:
		puppy.refresh_color(db)  # MENU: the opening flow does it once the puppy has been created
	return puppy


## The mode `_ready` runs for `requested` (see the header): AUTO becomes MENU only for the project's
## main scene (`is_current_scene`) without `--quick-start`, else QUICK. MENU and QUICK stay as asked.
## Pure, so it is tested without booting.
static func resolve_mode(requested: StartMode, is_current_scene: bool, args: PackedStringArray) -> StartMode:
	if requested != StartMode.AUTO:
		return requested
	if is_current_scene and not args.has(ARG_QUICK_START):
		return StartMode.MENU
	return StartMode.QUICK


## True when the F3 debug overlay is installed: always in QUICK, and in MENU only with
## `--debug-overlay` (it prints the temperament and the raw stats: spec 08 §1). Pure.
static func wants_overlay(mode: StartMode, args: PackedStringArray) -> bool:
	return mode == StartMode.QUICK or args.has(ARG_DEBUG_OVERLAY)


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
	_dialogue_director.ui = ui  # null = the UI autoload (resolved on enter)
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
	_npc_director.ui = ui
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
	_encounter_director.ui = ui
	add_child(_encounter_director)


## The HomeActions child added by _install_home_actions() (home-actions; BOTH modes, null before _ready and once freed).
func get_home_actions() -> HomeActions:
	return _home_actions if is_instance_valid(_home_actions) else null


## Adds the ONE `HomeActions` executor of the home ask-act-result sequences (home-actions), in QUICK and MENU alike because the ask
## dialogues are shared by every mode. It is bound to this Main's router, `ui`, puppy and dialogue director. In MENU, `_install_opening()`
## binds the opening to it (the leash commit and the hold generation) and `_reset_for_return()` rebinds the new puppy. Idempotent.
## Keep it right after `_install_encounters()`.
func _install_home_actions() -> void:
	if get_home_actions() != null:
		return
	_home_actions = HomeActions.new()
	_home_actions.router = get_router()
	_home_actions.ui = ui
	_home_actions.dog = _puppy
	_home_actions.director = _dialogue_director
	add_child(_home_actions)


## The DayFlow child added by _install_day() in MENU mode (null in QUICK mode, before _ready and once freed).
func get_day_flow() -> DayFlow:
	return _day if is_instance_valid(_day) else null


## Adds the day lane's `DayFlow` child (day-flow T12), bound to get_router(), `ui` (null = the UI autoload),
## `get_puppy` (a Callable, so DayFlow never caches the dog) and the encounter director, with a `show_card` that
## builds an `EndCard` under this Main. `game_started` is connected to `on_game_started` once. MENU mode only
## (called from _ready() right after _install_encounters()). Does nothing if it is already installed.
func _install_day() -> void:
	if get_day_flow() != null:
		return
	_day = DayFlow.new()
	_day.name = "DayFlow"
	_day.router = get_router()
	_day.ui = ui
	_day.puppy_getter = get_puppy
	_day.encounter_director = get_encounter_director()
	_day.show_card = _show_end_card
	if not game_started.is_connected(_day.on_game_started):
		game_started.connect(_day.on_game_started)
	add_child(_day)


## DayFlow's card hand-off: a fresh `EndCard` child of this Main, returned so DayFlow can free it on a reset. "Quit"
## quits the tree; "Back to the menu" calls `request_return_to_title()` (true = the return started, the card frees itself).
func _show_end_card(title: String, lines: Array[String]) -> EndCard:
	var card: EndCard = EndCard.new()
	var options: Dictionary = {
		"quit": func() -> void: get_tree().quit(),
		"return_to_title": func() -> bool: return request_return_to_title(),
	}
	if ui != null:
		options["ui"] = ui
	add_child(card)
	card.show(title, lines, options)
	return card


## The AudioDirector child added by _install_audio() (null before it ran).
func get_audio_director() -> AudioDirector:
	return _audio_director if is_instance_valid(_audio_director) else null


## Adds the audio lane's `AudioDirector` (music, sound effects; audio-m1, D-100). It only listens:
## to Events, to this Main's `game_started` (arms the gameplay sounds) and to the EncounterDirector's
## `encounter_completed`, so it comes after _install_encounters(). Nothing is loaded before
## it enters the tree and nothing plays until a scene or a menu asks. Idempotent. In MENU mode
## _install_opening() hands the opening flow over to it (title_shown resets the session).
## opening-flow, day-flow: keep this call between _install_encounters() and _install_opening().
func _install_audio() -> void:
	if get_audio_director() != null:
		return
	_audio_director = AudioDirector.new()
	if audio_settings_path != "":
		_audio_director.settings_path = audio_settings_path
	add_child(_audio_director)
	_audio_director.bind_main(self)


## The OpeningFlow child added in MENU mode (null in QUICK mode and before _ready).
func get_opening() -> OpeningFlow:
	return _opening if is_instance_valid(_opening) else null


## Adds the opening lane's `OpeningFlow` (title, creation, the opening sequence), bound to this
## Main's router and `ui`. MENU mode only. Does nothing if it is already installed. It comes after
## the three directors, so everything it may start a dialogue or a swap with exists.
func _install_opening() -> void:
	if get_opening() != null:
		return
	_opening = OpeningFlow.new()
	_opening.router = get_router()
	_opening.ui = ui
	_opening.dog = _puppy
	_opening.db = ContentDB.load_default()
	_opening.game_started.connect(func(ok: bool) -> void: game_started.emit(ok))
	if get_audio_director() != null:
		get_audio_director().bind_opening(_opening)  # audio-m1: title_shown resets the audio session
		_opening.audio = get_audio_director()  # audio-m1 T9: what the Settings screen changes
	add_child(_opening)
	if get_home_actions() != null:
		get_home_actions().bind_opening(_opening)  # home-actions: the leash commit and the borrowable hold generation


func _on_game_started(ok: bool) -> void:
	if ok:
		_game_running = true


## True while a return to the title runs.
func is_returning_to_title() -> bool:
	return _returning


## True when a return to the title may start now (see the header): MENU mode, a game running, no return running, no
## dialogue or choice open on the UI, the pause menu closed and the router idle. Pure: changes nothing.
func can_return_to_title() -> bool:
	if _opening == null or not is_instance_valid(_opening) or not _game_running or _returning:
		return false
	var u: Node = ui if ui != null and is_instance_valid(ui) else UI
	if u.call("is_dialogue_open") == true or u.call("is_choice_open") == true:
		return false
	var pause: Node = _opening.get_pause_menu()
	if pause != null and pause.is_open():
		return false
	return not get_router().is_transitioning()


## The synchronous front door of return_to_title(): runs the same checks and, when they pass, starts the return WITHOUT
## awaiting it and returns true (accepted: `returning_to_title` was already emitted). False = refused, nothing changed.
func request_return_to_title() -> bool:
	if not can_return_to_title():
		return false
	return_to_title()  # runs synchronously up to its first await (the checks, the signal, the lock, the fade start)
	return true


## Ends the game and shows the title again as a fresh session (see the header). A coroutine: `await return_to_title()`.
## Returns true once `returned_to_title` was emitted, false (nothing changed) when refused.
func return_to_title() -> bool:
	if not can_return_to_title():
		return false
	_returning = true
	returning_to_title.emit()
	GameState.push_input_lock(LOCK_RETURNING)
	var ok: bool = await get_router().reset_session(_reset_for_return)
	if not ok:
		if GameState.get_input_lock_reasons().has(LOCK_RETURNING):
			GameState.pop_input_lock(LOCK_RETURNING)
		_returning = false
		return false
	_game_running = false
	_returning = false
	returned_to_title.emit()
	return true


## What runs while the screen is black (see the header), synchronously and in this order.
func _reset_for_return() -> void:
	if get_day_flow() != null:
		get_day_flow().reset()
	var r: SceneRouterScript = get_router()
	var old: DogController = get_puppy()
	if old != null:
		old.detach_from_player()
		if old.get_parent() != null:
			old.get_parent().remove_child(old)  # its GridMover vacates the grid before it is freed (D-020, D-021)
		old.free()
	_puppy = _make_puppy(false, null)
	_puppy.attach_to_player(r)
	if get_home_actions() != null:
		get_home_actions().rebind_puppy(_puppy)  # home-actions: a clean executor on the new puppy, before any new interaction
	if is_instance_valid(_overlay):
		_overlay.puppy = _puppy
	if GameState.get_input_lock_reasons().has(LOCK_RETURNING):
		GameState.pop_input_lock(LOCK_RETURNING)  # before new_game(), which clears every lock
	GameState.new_game()
	if get_opening() != null:
		get_opening().reset_for_title(_puppy)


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

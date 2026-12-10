## OpeningFlow (opening-flow, D-083): the director of the real game's beginning. A Node, a child of
## Main, installed only in MENU mode (scripts/core/main.gd). It owns the screens and the sequence from
## the title to the front door (design.md §4.2). This file grows task by task:
##   T6  the title screen and its signals (this skeleton);
##   T8+ creation screens, begin_game, the first meeting, the gates, the pause menu.
##
## Injectables, all set before add_child (tests): `router` (null = the SceneRouter autoload, Main
## passes its own), `ui` (null = the UI autoload), `quit` (a Callable that ends the game, default
## `get_tree().quit()`; tests pass a recorder so the tree is never quit), `picker` (the temperament
## random source, `Callable(count) -> int`; default `default_picker`, a RandomNumberGenerator the node
## owns. The randomness lives HERE, in the node layer, never in NewGame (D-014, spec 08)).
##
## `reset_for_title(new_dog)` (day-flow T16, additive): the return to the title as a fresh session. It clears every
## per-game field and the screens and panels, pops the locks this flow holds (once each), releases a hold this flow
## took on the old puppy, disables the pause menu, resets the gates, takes the new puppy and shows the title. It
## bumps a session counter, so a `begin_game` or goal coroutine still waiting from the old game does nothing when it
## resumes. It never touches the audio director, the buses or the volume settings.
## Reference it as `const OpeningFlow := preload("res://scripts/menus/opening_flow.gd")` (D-017).
extends Node

const MenuStyle := preload("res://scripts/menus/menu_style.gd")
const TitleScreen := preload("res://scripts/menus/title_screen.gd")
const VolumePanel := preload("res://scripts/audio/volume_panel.gd")
const CreationState := preload("res://scripts/menus/creation_state.gd")
const CharacterScreen := preload("res://scripts/menus/character_screen.gd")
const PuppyScreen := preload("res://scripts/menus/puppy_screen.gd")
const PuppyState := preload("res://scripts/core/puppy_state.gd")
const ContentDB := preload("res://scripts/core/content_db.gd")
const DogController := preload("res://scripts/puppy/dog_controller.gd")
const FirstSpawn := preload("res://scripts/menus/first_spawn.gd")
const FirstMeeting := preload("res://scripts/menus/first_meeting.gd")
const HomeProgress := preload("res://scripts/menus/home_progress.gd")
const HomeGates := preload("res://scripts/menus/home_gates.gd")
const PauseMenu := preload("res://scripts/menus/pause_menu.gd")
const CreditsScene := preload("res://assets/credits/credits_panel.tscn")
const PlayerProfile := preload("res://scripts/core/player_profile.gd")
const LeashCommit := preload("res://scripts/menus/leash_commit.gd")
const HomeGuide := preload("res://scripts/menus/home_guide.gd")

const LOCK_OPENING: String = "opening"
## The reasons the Credits and Settings panels take themselves (assets/credits/credits_panel.gd, volume_panel.gd).
const LOCK_CREDITS: String = "credits"
const LOCK_SETTINGS: String = "settings"
## Held between the end of a home dialogue and the goal line, so nothing (the pause menu, a step) slips in.
const LOCK_GOAL: String = "opening_goal"
## The pose the held puppy waits in until the first meeting (an unleased action pose).
const WAITING_POSE: String = "sit"
const HOUSE_SCENE: String = "house"
const HOUSE_SPAWN: String = "start"

## The player chose New Game on the title (T8 shows the character screen).
signal new_game_requested
## The player chose Credits, on the title or in the pause menu (the panel opens too: open_credits).
signal credits_requested
## The character screen was confirmed (the profile NewGame built). The puppy screen follows.
signal character_chosen(profile: PlayerProfile)
## The title screen is up (shown or shown again, after a game ended or creation was left). audio-m1 uses
## it to reset its session and bring the home music back. Additive.
signal title_shown
## A game's first go_to finished and the opening intro is over: the player can act (`ok` false when the
## swap failed). Main re-emits it as its own `game_started`.
signal game_started(ok: bool)
## Both creation screens were confirmed: the profile, and the puppy with its temperament already
## drawn (once, by NewGame, through the picker). T12 starts the game from this.
signal creation_finished(profile: PlayerProfile, puppy: PuppyState)

var router: Node = null
var ui: Node = null
var quit: Callable = Callable()
var picker: Callable = Callable()
## The puppy node (a DogController) Main created. null in tests that build the flow alone.
var dog: Node = null
## The content the puppy is refreshed from (breed and fur colors, temperament flavor). null = load default.
var db: ContentDB = null
## What the Settings screen changes (the AudioDirector: get_level, set_level, play_menu_sound). Main hands it
## over (audio-m1). null: Settings does nothing.
var audio: Node = null

var _title_layer: CanvasLayer = null
var _title: TitleScreen = null
var _screen_layer: CanvasLayer = null
var _screen_root: Control = null
var _screen: Control = null
var _creation: CreationState = null
var _profile: PlayerProfile = null
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _gates: HomeGates = null
var _pause: PauseMenu = null
var _guide: HomeGuide = null
var _credits: Node = null
var _credits_source: String = ""
var _settings: Node = null
var _settings_source: String = ""
var _beginning: bool = false
var _goal_running: bool = false
## True while the opening holds the puppy (T12/T13): only a hold THIS flow took (on an unheld dog).
var _own_hold: bool = false
## The puppy's hold generation right after this flow's own hold (home-actions): -1 = none. A home action may borrow the hold only at exactly
## this generation, and this flow releases its hold only while the generation still matches (a foreign touch means it is no longer ours alone).
var _hold_gen: int = -1
## The pose the waiting puppy shows while this flow holds it ("" = none). Restored after an action that borrowed the hold.
var _waiting_pose: String = ""
## Bumped by reset_for_title: a coroutine of an older game that resumes with a stale value does nothing.
var _session: int = 0


func _init() -> void:
	name = "OpeningFlow"
	_rng.randomize()


func _enter_tree() -> void:
	if not Events.dialogue_ended.is_connected(_on_dialogue_ended):
		Events.dialogue_ended.connect(_on_dialogue_ended)
	if not Events.scene_changed.is_connected(_on_scene_changed):
		Events.scene_changed.connect(_on_scene_changed)


func _ready() -> void:
	# The front-door gate exists before any door does (the first go_to makes them), so it runs first on
	# Events.player_moved. MENU mode only: this flow is only installed there.
	_gates = HomeGates.new()
	_gates.name = "HomeGates"
	_gates.router = router
	_gates.ui = ui
	add_child(_gates)
	_pause = PauseMenu.new()
	_pause.quit = Callable(self, "_quit")
	_pause.credits_requested.connect(func() -> void:
		credits_requested.emit()
		open_credits("pause"))
	_pause.settings_requested.connect(func() -> void: open_settings("pause"))
	add_child(_pause)
	_guide = HomeGuide.new()
	_guide.router = _router()
	_guide.ui = _ui()
	add_child(_guide)


## The preparation checklist (home-actions T10), or null before `_ready`.
func get_guide() -> HomeGuide:
	return _guide if is_instance_valid(_guide) else null


## Opens the art lane's Credits panel over the screen that asked (`source` is "title" or "pause"), once:
## asking again while it is open does nothing. The asking screen's list stops reading keys until the panel
## closes (Esc), then gets them back with its cursor where it was. The panel takes and releases the input
## lock "credits" itself. It runs PROCESS_MODE_ALWAYS so it works over the pause menu, which pauses the tree.
## Returns true if a panel was opened now.
func open_credits(source: String) -> bool:
	if is_instance_valid(_credits) or is_instance_valid(_settings):
		return false
	_credits = CreditsScene.instantiate()
	_credits.name = "CreditsPanel"
	_credits.process_mode = Node.PROCESS_MODE_ALWAYS
	_credits_source = source
	add_child(_credits)
	_set_source_active(source, false)
	_credits.closed.connect(_on_credits_closed)
	_credits.call("open")
	return true


## Opens the Settings screen (the two volume sliders, audio-m1 T9) over the screen that asked (`source` is "title"
## or "pause"), once: asking again while it, or the Credits panel, is open does nothing. The asking screen's list
## stops reading keys until the panel closes (Esc or Back), then gets them back with its cursor where it was. The
## panel takes and releases the input lock "settings" itself and runs PROCESS_MODE_ALWAYS (it opens over the
## paused tree). Returns true if a panel was opened now. Without `audio` it does nothing.
func open_settings(source: String) -> bool:
	if audio == null or is_instance_valid(_settings) or is_instance_valid(_credits):
		return false
	_settings = VolumePanel.new()
	_settings.audio = audio
	_settings_source = source
	add_child(_settings)
	_set_source_active(source, false)
	_settings.closed.connect(_on_settings_closed)
	_settings.open()
	return true


## The open Settings screen, or null.
func get_settings_panel() -> Node:
	return _settings if is_instance_valid(_settings) else null


func _on_settings_closed() -> void:
	var source: String = _settings_source
	if is_instance_valid(_settings):
		remove_child(_settings)
		_settings.queue_free()
	_settings = null
	_settings_source = ""
	_set_source_active(source, true)


## The open Credits panel, or null.
func get_credits_panel() -> Node:
	return _credits if is_instance_valid(_credits) else null


func _on_credits_closed() -> void:
	var source: String = _credits_source
	if is_instance_valid(_credits):
		remove_child(_credits)
		_credits.queue_free()
	_credits = null
	_credits_source = ""
	_set_source_active(source, true)


func _set_source_active(source: String, value: bool) -> void:
	if source == "title" and get_title() != null:
		_title.set_active(value)
	elif source == "pause" and get_pause_menu() != null:
		_pause.set_list_active(value)


## The pause menu (Esc in play; see PauseMenu).
func get_pause_menu() -> PauseMenu:
	return _pause if is_instance_valid(_pause) else null


## The front-door gate (see HomeGates).
func get_gates() -> HomeGates:
	return _gates if is_instance_valid(_gates) else null


func _exit_tree() -> void:
	if Events.dialogue_ended.is_connected(_on_dialogue_ended):
		Events.dialogue_ended.disconnect(_on_dialogue_ended)
	if Events.scene_changed.is_connected(_on_scene_changed):
		Events.scene_changed.disconnect(_on_scene_changed)
	_release_goal_lock()
	_release_opening_lock()
	_end_meeting(false)  # leaving the tree with Main: the world and the dog go too, nothing to hand back


## The default temperament source: an index in 0..count-1 from this node's own generator.
func default_picker(count: int) -> int:
	return _rng.randi_range(0, maxi(count, 1) - 1)


## The picker in use: the injected one, else default_picker.
func get_picker() -> Callable:
	return picker if picker.is_valid() else default_picker


func get_title() -> TitleScreen:
	return _title if is_instance_valid(_title) else null


## Shows the title screen (and gives it the keyboard). Showing an open title does nothing.
func show_title() -> void:
	if get_title() != null:
		_title_layer.visible = true
		_title.set_active(true)
		title_shown.emit()
		return
	var made: Dictionary = MenuStyle.make_layer("TitleLayer")
	_title_layer = made["layer"]
	_title = TitleScreen.new()
	(made["root"] as Control).add_child(_title)
	_title.new_game_chosen.connect(_on_new_game_chosen)
	_title.credits_chosen.connect(func() -> void:
		credits_requested.emit()
		open_credits("title"))
	_title.quit_chosen.connect(_quit)
	_title.settings_chosen.connect(func() -> void: open_settings("title"))
	add_child(_title_layer)
	title_shown.emit()


## Returns this flow to a clean title for a NEW game (day-flow T16): the caller (Main.return_to_title) has already
## replaced the puppy with `new_dog` (null is tolerated) and called GameState.new_game(). It clears `_beginning`,
## `_own_hold`, `_goal_running`, the creation state, the profile and the screens; closes an open Credits or Settings
## panel through the panel's own close (so its lock is popped once); closes the pause menu if it is somehow open and
## disables it (begin_game enables it again); pops `opening` and `opening_goal` if held (never a lock that is not
## held); frees the first-meeting target and releases the hold THIS flow took on the OLD puppy, only if that puppy is
## still valid; resets the gates; takes `new_dog`; and shows the title (which emits `title_shown`). Safe at any time
## after `_ready` and repeatedly. It does not call GameState.new_game(), emits no `game_started`, and touches no
## audio node, bus or setting. A begin_game or goal coroutine of the old game finds a stale session and does nothing.
func reset_for_title(new_dog: Node) -> void:
	_session += 1
	_close_panel_for_reset(_credits, LOCK_CREDITS, _on_credits_closed)
	_close_panel_for_reset(_settings, LOCK_SETTINGS, _on_settings_closed)
	var pause: PauseMenu = get_pause_menu()
	if pause != null:
		pause.close()  # pops its own `pause` lock and restores the pause state, if it was open
		pause.enabled = false
	_end_meeting()  # the target on the OLD dog and the hold this flow took (a freed old dog is skipped)
	_release_goal_lock()
	_release_opening_lock()
	_beginning = false
	_own_hold = false
	_hold_gen = -1
	_waiting_pose = ""
	_goal_running = false
	if _guide != null:
		_guide.set_active(false)
	_creation = null
	_profile = null
	_clear_screen()
	var gates: HomeGates = get_gates()
	if gates != null:
		gates.reset()
	dog = new_dog
	show_title()


## Closes `panel` (a Credits or Settings panel, or a stale reference) through its own close, so `closed` runs
## `handler`. The panel pops its lock when it closes: if something cleared the lock already (GameState.new_game),
## it is pushed back first so the pop is exactly one and never of a lock that is not held.
func _close_panel_for_reset(panel: Node, lock: String, handler: Callable) -> void:
	if is_instance_valid(panel):
		if bool(panel.call("is_open")) and not GameState.get_input_lock_reasons().has(lock):
			GameState.push_input_lock(lock)
		panel.call("close")  # emits `closed`, which runs the handler
	handler.call()  # idempotent: frees a panel that was not open, clears a stale reference


## Hides the title (another screen takes over). The title keeps its state.
func hide_title() -> void:
	if get_title() == null:
		return
	_title.set_active(false)
	_title_layer.visible = false


## The character screen on screen, or null.
func get_character_screen() -> CharacterScreen:
	return _screen as CharacterScreen if is_instance_valid(_screen) else null


## The screen on top (character or puppy), or null.
func get_screen() -> Control:
	return _screen if is_instance_valid(_screen) else null


func _on_new_game_chosen() -> void:
	new_game_requested.emit()
	_creation = CreationState.new()
	_profile = null
	hide_title()
	_show_character()


func _show_character() -> void:
	var screen := CharacterScreen.new(_creation)
	screen.back_requested.connect(_on_creation_back)
	screen.character_confirmed.connect(_on_character_confirmed)
	_set_screen(screen)


func _show_puppy() -> void:
	var screen := PuppyScreen.new(_creation)
	screen.picker = get_picker()
	screen.back_requested.connect(_show_character)
	screen.puppy_confirmed.connect(_on_puppy_confirmed)
	_set_screen(screen)


## Esc on the character screen returns to the title.
func _on_creation_back() -> void:
	_clear_screen()
	show_title()


func _on_character_confirmed(profile: PlayerProfile) -> void:
	_profile = profile
	character_chosen.emit(profile)
	_show_puppy()


func _on_puppy_confirmed(puppy: PuppyState) -> void:
	creation_finished.emit(_profile, puppy)
	begin_game(_profile, puppy)


## Starts a new game from the finished creation: GameState.new_game, the dog refreshed from the new
## puppy, the first swap into the house, the puppy placed by FirstSpawn and held, then `opening.intro`
## (a dialogue, so the player cannot act during it), and `game_started(true)` once the lock is gone.
## The temperament is NOT drawn here: the puppy arrives with the one NewGame drew (spec 08), so calling
## this again with the same puppy never changes it. A failed swap is reported, `game_started(false)`
## fires and the title comes back, with no lock left. A second call while one runs does nothing.
func begin_game(profile: PlayerProfile, puppy: PuppyState) -> void:
	if _beginning:
		return
	_beginning = true
	var session: int = _session
	if _pause != null:
		_pause.enabled = false
	if _guide != null:
		_guide.set_active(false)
	hide_title()
	_clear_screen()
	GameState.new_game(profile, puppy)  # clears every lock, so the opening's own is taken AFTER it
	GameState.push_input_lock(LOCK_OPENING)
	var content: ContentDB = db if db != null else ContentDB.load_default()
	if dog != null and dog.has_method("refresh_color"):
		dog.call("refresh_color", content)
	var ok: bool = await _router().call("go_to", HOUSE_SCENE, HOUSE_SPAWN)
	if session != _session:
		return  # reset_for_title ran meanwhile: that game is over, nothing of it is this flow's any more
	if not ok:
		push_error("OpeningFlow: could not enter %s/%s: %s" % [HOUSE_SCENE, HOUSE_SPAWN, _router().call("get_errors")])
		_release_opening_lock()
		_beginning = false
		show_title()
		game_started.emit(false)
		return
	_place_and_hold_puppy()
	await _ui().call("play_dialogue", "opening.intro", "", PackedStringArray(["Welcome home."]), "opening.intro", _player())
	if not is_inside_tree():
		return  # Main was freed during the intro: the world, the dog and this flow are gone, nothing to hand back
	if session != _session:
		return  # reset_for_title ran during the intro: it already popped the lock and cleared the flags
	_release_opening_lock()
	_beginning = false
	if _pause != null:
		_pause.enabled = true
	if _guide != null:
		_guide.set_active(true)
	game_started.emit(true)


func _release_opening_lock() -> void:
	if GameState.get_input_lock_reasons().has(LOCK_OPENING):
		GameState.pop_input_lock(LOCK_OPENING)


## True while the opening still holds the puppy (the first meeting has not released it yet).
func is_holding_puppy() -> bool:
	return _own_hold and dog != null and bool(dog.call("is_held"))


## The hold generation a home action may borrow this flow's hold at, or -1 when there is nothing to borrow: this flow holds the puppy, it is
## still held, and nobody touched the hold since (the generation is the recorded one).
func get_borrow_generation() -> int:
	if not _own_hold or _hold_gen < 0 or not is_instance_valid(dog) or not bool(dog.call("is_held")):
		return -1
	return _hold_gen if int(dog.call("get_hold_generation")) == _hold_gen else -1


## After a home action that borrowed the hold at `generation`: the waiting pose comes back, only if this flow still owns that same hold,
## the meeting is still pending and a waiting pose is set. A foreign takeover is neither restored over nor released.
func restore_waiting_pose(generation: int) -> void:
	if generation < 0 or generation != get_borrow_generation() or FirstMeeting.is_done() or _waiting_pose.is_empty():
		return
	dog.call("set_action_pose", _waiting_pose)


## The guarded, non-yielding commit of "the leash is clipped on the puppy" (home-actions): the one implementation, shared with QUICK mode
## through LeashCommit. `Leash.attach()` stays the only writer of the attached flag. See LeashCommit for the all-or-nothing rules.
func commit_leash_clip() -> bool:
	if not is_inside_tree():
		return false
	return LeashCommit.commit_clip()


## FirstSpawn (never the player's cell or the one above), then hold. Only a hold taken on an unheld dog
## is recorded as this flow's own.
func _place_and_hold_puppy() -> void:
	if dog == null:
		return
	var world: Node = _router().call("get_world")
	var player: Node = _router().call("get_player")
	if world == null or player == null:
		return
	var player_mover: Object = player.call("get_mover")
	var grid: Object = world.call("get_grid")
	if not bool(dog.call("is_held")):
		dog.call("hold")
		_own_hold = true
		_hold_gen = int(dog.call("get_hold_generation"))
		if bool(dog.call("set_action_pose", WAITING_POSE)):  # "sits across the room" is now true: the waiting puppy sits (a run stands it up and the opening sits it again)
			_waiting_pose = WAITING_POSE
	FirstMeeting.attach_to(dog, ui)
	var cell: Vector2i = FirstSpawn.choose_cell(grid, player_mover.get("cell"), DogController.door_cells(world), dog)
	if cell == FirstSpawn.NO_CELL:
		push_warning("OpeningFlow: no free first cell for the puppy; it stays where it was placed")
		return
	var facing: Vector2i = DogController.facing_toward(cell, player_mover.get("cell"))
	var mover: Object = dog.call("get_mover")
	if mover.call("place", cell, facing):
		(dog.get("follow") as Object).call("reset")


## `puppy.first_meeting` ended: if the meeting really happened (its flag), the opening gives the puppy
## back. A meeting that was interrupted before a choice leaves everything as it was, so it can be retried.
func _on_dialogue_ended(dialogue_id: String) -> void:
	if (dialogue_id == FirstMeeting.DIALOGUE_ID or dialogue_id in FirstMeeting.RESULT_IDS) and FirstMeeting.is_done():
		_end_meeting()  # the hold is given back at the RESULT's end (home-actions); an ask end never completes a meeting (the flag is the result's)
	# The leash is no longer attached here: the home action commits it (commit_leash_clip) before its result text, spec 09 stays as it was.
	if HomeProgress.is_home_dialogue(dialogue_id):
		_check_goal()  # after the attachment: the goal line follows a successful attach


## Plays `opening.goal` once, when the puppy has been met and fed and the leash is collected AND
## attached (HomeProgress.goal_ready). The flag is set before the line plays, so a second completion
## can never replay it. It waits a frame so it never starts inside the ending dialogue's own call stack.
func _check_goal() -> void:
	if _goal_running or not HomeProgress.goal_ready():
		return
	_goal_running = true
	var session: int = _session
	GameState.push_input_lock(LOCK_GOAL)
	await get_tree().process_frame
	var guard: int = 0
	while is_inside_tree() and session == _session and bool(_ui().call("is_dialogue_open")) and guard < 60:
		await get_tree().process_frame
		guard += 1
	if session != _session:
		return  # reset_for_title ran meanwhile: it popped the lock and cleared the flag, the line never plays
	# Mark it given only when it is about to play: a dialogue that stays open past the wait leaves the flag
	# unset, so the next home dialogue's end tries again instead of losing the line for good.
	var can_play: bool = is_inside_tree() and not bool(_ui().call("is_dialogue_open"))
	if can_play:
		GameState.set_flag(HomeProgress.GOAL_GIVEN_FLAG, true)
		await _ui().call("play_dialogue", "opening.goal", "", PackedStringArray(["Let's take the puppy to the park."]), "opening.goal", _player())
		if session != _session:
			return  # reset_for_title ran during the line: a new game may hold this lock now, never pop it
	_release_goal_lock()


func _release_goal_lock() -> void:
	_goal_running = false
	if GameState.get_input_lock_reasons().has(LOCK_GOAL):
		GameState.pop_input_lock(LOCK_GOAL)


## The player left the house with the meeting still pending: give the puppy back and drop the target,
## so the walk is not spent with a held puppy.
func _on_scene_changed(scene_id: String) -> void:
	if _own_hold and scene_id != HOUSE_SCENE:
		_end_meeting()


## Ends the opening's claim on the puppy. Idempotent. Releases a hold ONLY if this flow took it (on a
## puppy that was not already held) and only while the puppy is still held: the dog's API cannot tell
## this flow's hold from another caller's, so the flow never claims more than it recorded. Frees the
## target either way.
func _end_meeting(release_hold: bool = true) -> void:
	var node: Node = dog if is_instance_valid(dog) else null
	if node == null:
		_own_hold = false
		return
	var release: bool = release_hold and _own_hold and bool(node.call("is_held")) \
			and (_hold_gen < 0 or int(node.call("get_hold_generation")) == _hold_gen)
	_own_hold = false
	_hold_gen = -1
	_waiting_pose = ""
	FirstMeeting.remove_from(node)
	if release:
		node.call("release")


func _router() -> Node:
	return router if router != null else SceneRouter


## The player node: the `source` of the opening's own dialogues, so art's anchor rule keeps the box off them.
func _player() -> Node:
	var r: Node = _router()
	return r.call("get_player") if r != null else null


func _ui() -> Node:
	return ui if ui != null else UI


## Puts `screen` on the screen layer, freeing the previous one.
func _set_screen(screen: Control) -> void:
	_clear_screen()
	if _screen_layer == null:
		var made: Dictionary = MenuStyle.make_layer("ScreenLayer")
		_screen_layer = made["layer"]
		_screen_root = made["root"]
		add_child(_screen_layer)
	_screen = screen
	_screen_root.add_child(screen)
	if screen.has_method("set_active"):
		screen.call("set_active", true)


func _clear_screen() -> void:
	if is_instance_valid(_screen):
		_screen.get_parent().remove_child(_screen)
		_screen.queue_free()
	_screen = null


func _quit() -> void:
	if quit.is_valid():
		quit.call()
	else:
		get_tree().quit()

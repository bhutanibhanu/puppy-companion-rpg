extends SceneTree
## Play probe (exports-e1, design E-8 layer 3, scripted part): boots the game's Main scene and plays a short fixed route with
## REAL key events (`Input.parse_input_event` of InputEventKey, so the project's input map turns them into actions), then
## checks that movement and one interaction work. Not shipped (`docs/*` is excluded from every pack).
##
## It runs in either mode, and the two outputs can be compared line by line:
##   source:   Godot --headless --path <repo> -s docs/workflow/export_play_probe.gd
##   exported: "<app>/Contents/MacOS/<binary>" --headless -s <repo>/docs/workflow/export_play_probe.gd
##             (the exported binary reads res:// from its own pack, not from the repo)
##
## What it proves, and what it does not: keyboard events reach the game through the exported build's own input pipeline and the
## packaged data (map, scene registry, dialogue text) is in use. It does NOT prove that the operating system delivers hardware
## keystrokes to a GUI window (that needs a person or a UI-automation permission); see docs/workflow/exports.md.
##
## Route (the house map): spawn (5,5) facing down; S x3 to (5,8); D x2 to (7,8); S turns toward the leash hook at (7,9) (blocked,
## so it only turns); E opens "house.leash"; Enter advances twice and the dialogue closes.
## Output: `STEP ...` lines and a final `PLAY OK` or `PLAY FAIL: ...`. Exit 0 only on `PLAY OK`. Never writes anywhere.

const MAIN_SCENE: String = "res://scenes/main/main.tscn"
const HOLD_SECONDS: float = 0.12  # one step: the mover steps in 0.15 s, so a shorter hold is exactly one step
const SETTLE_SECONDS: float = 0.35
const BOOT_TIMEOUT_SECONDS: float = 15.0

var _main: Node
var _ui: Node
var _fails: PackedStringArray = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var packed: PackedScene = load(MAIN_SCENE)
	if packed == null:
		_finish("cannot load " + MAIN_SCENE)
		return
	_main = packed.instantiate()
	root.add_child(_main)
	_ui = root.get_node_or_null("UI")
	if _ui == null:
		_finish("the UI autoload is missing")
		return
	var waited: float = 0.0
	while not _main.is_booted() and waited < BOOT_TIMEOUT_SECONDS:
		await create_timer(0.1).timeout
		waited += 0.1
	if not _main.is_booted():
		_finish("Main did not boot within %d s" % int(BOOT_TIMEOUT_SECONDS))
		return
	await create_timer(SETTLE_SECONDS).timeout
	print("STEP boot scene=", _scene(), " cell=", _cell(), " facing=", _facing())
	_expect(_scene() == "house", "boots into the house")
	_expect(_cell() == Vector2i(5, 5), "spawns at (5, 5)")

	for expected: Vector2i in [Vector2i(5, 6), Vector2i(5, 7), Vector2i(5, 8)]:
		await _hold(KEY_S)
		_expect(_cell() == expected, "S moves the player to %s (is %s)" % [expected, _cell()])
		print("STEP key=S cell=", _cell())
	for expected: Vector2i in [Vector2i(6, 8), Vector2i(7, 8)]:
		await _hold(KEY_D)
		_expect(_cell() == expected, "D moves the player to %s (is %s)" % [expected, _cell()])
		print("STEP key=D cell=", _cell())
	await _hold(KEY_S)
	_expect(_cell() == Vector2i(7, 8), "S against the wall only turns (cell stays (7, 8), is %s)" % _cell())
	_expect(_facing() == Vector2i.DOWN, "the player now faces down (is %s)" % _facing())
	print("STEP key=S (turn) cell=", _cell(), " facing=", _facing())

	await _tap(KEY_E)
	await create_timer(SETTLE_SECONDS).timeout
	var opened: bool = _ui.is_dialogue_open()
	print("STEP key=E dialogue_open=", opened, " line=", _ui.get_current_line())
	_expect(opened, "E opens a dialogue")
	_expect(str(_ui.get_current_line()) != "", "the dialogue shows a line of text")
	var first_line: String = str(_ui.get_current_line())

	var guard: int = 0
	while _ui.is_dialogue_open() and guard < 6:
		await _tap(KEY_ENTER)
		await create_timer(SETTLE_SECONDS).timeout
		guard += 1
		print("STEP key=Enter dialogue_open=", _ui.is_dialogue_open(), " line=", _ui.get_current_line())
	_expect(not _ui.is_dialogue_open(), "Enter advances and closes the dialogue (within %d presses)" % guard)
	_expect(guard >= 2, "the leash dialogue has more than one line (pressed Enter %d times)" % guard)
	_expect(first_line != "", "first line was read")
	_finish("")


func _scene() -> String:
	return _main.get_router().get_current_scene_id()


func _mover() -> Node:
	return _main.get_router().get_player().get_mover()


func _cell() -> Vector2i:
	return _mover().cell


func _facing() -> Vector2i:
	return _mover().facing


## Holds a key for one step's time: movement is polled each frame, so a zero-length tap would not register.
func _hold(keycode: Key) -> void:
	_send(keycode, true)
	await create_timer(HOLD_SECONDS).timeout
	_send(keycode, false)
	await create_timer(SETTLE_SECONDS).timeout


func _tap(keycode: Key) -> void:
	_send(keycode, true)
	await create_timer(0.05).timeout
	_send(keycode, false)


func _send(keycode: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	event.keycode = keycode
	event.pressed = pressed
	Input.parse_input_event(event)


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_fails.append(what)
		print("CHECK FAIL ", what)


func _finish(early_failure: String) -> void:
	if early_failure != "":
		_fails.append(early_failure)
	if _fails.is_empty():
		print("PLAY OK")
		quit(0)
	else:
		print("PLAY FAIL: ", "; ".join(_fails))
		quit(1)

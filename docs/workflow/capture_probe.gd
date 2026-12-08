## capture_probe.gd: a known-good starting point for SEEING the running game (movie mode). Copy it to your
## scratchpad, edit the input timeline, and run it WITHOUT --headless (see docs/workflow/seeing-the-game.md):
##
##   perl -e 'alarm 60; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --path . \
##     -s <scratch>/capture_probe.gd --write-movie <scratch>/capN/f.png --fixed-fps 30 --max-fps 30 --quit-after 150
##
## Then check the frames: `Godot --headless --path . -s docs/workflow/frame_check.gd -- <scratch>/capN`.
##
## Rules this file follows (each one has produced a black or empty window before):
##  - NO `preload()` of a game scene or script at the top of a `-s` script. It is compiled before the autoloads are
##    registered, so main.gd fails with "Identifier not found: GameState" and the window stays empty grey.
##    `load()` at runtime, in _initialize(), works.
##  - The main scene added by a probe is not the tree's current_scene, so Main starts in QUICK mode (the house,
##    a new game). To capture the title and menus, run the game normally instead (no -s) and drive it with input.
##  - The first frames are dark by design: SceneRouter snaps its fade overlay to black and fades in (about frames
##    0 to 8 at 30 fps). Never judge a capture from its first 10 to 20 frames.
##  - Autoloads are not identifiers here: use root.get_node("SceneRouter") and friends.
##  - Movement is polled, so Input.action_press / action_release works for move_*. Interact, observe, actions,
##    cancel and confirm are event based: send an InputEventAction through Input.parse_input_event.
extends SceneTree

const SCENE_PATH: String = "res://scenes/main/main.tscn"

var _frame: int = 0


func _initialize() -> void:
	var scene: PackedScene = load(SCENE_PATH)
	if scene == null:
		push_error("capture_probe: cannot load %s (run the import step first)" % SCENE_PATH)
		quit(1)
		return
	root.add_child.call_deferred(scene.instantiate())


func _process(_delta: float) -> bool:
	_frame += 1
	# The input timeline, in frames at 30 fps. Edit for your scenario; frame 30 is about one second in.
	match _frame:
		30:
			Input.action_press("move_down")
		60:
			Input.action_release("move_down")
		75:
			_tap("interact")
	return false


func _tap(action: String) -> void:
	var down := InputEventAction.new()
	down.action = action
	down.pressed = true
	Input.parse_input_event(down)
	var up := InputEventAction.new()
	up.action = action
	up.pressed = false
	Input.parse_input_event(up)

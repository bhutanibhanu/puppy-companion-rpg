## evidence_probe.gd (npc-m5 T7): a SCRIPTED capture/log probe of the real game, copied from docs/workflow/capture_probe.gd.
## SCRIPTED, not a human playthrough: a script presses the production keys (the move_* actions held for one frame, `interact`, `confirm`, `cancel`, `move_down`
## through Input.parse_input_event) the way a player would, but the choices of where to walk and when to press are made by this script. The only shortcut:
## the probe leaves the house with `SceneRouter.go_to("neighborhood", "from_house")` instead of walking out of the door. Both NPC routines run on their own
## clock throughout (Emma's and Mrs. Wilson's, the real NpcDirector, the real conversation gate, the real UI).
##
## Run (never --headless for the modes that record frames; see docs/workflow/seeing-the-game.md):
##   Godot --path . -s <this file> --write-movie <scratch>/capN/f.png --fixed-fps 30 --max-fps 30 --quit-after N -- <mode>
## Modes: talk_wilson (walk up to Mrs. Wilson and talk, Emma's route running), talk_emma (the same toward Emma: the encounter offer is declined with Esc),
##   encounter (toward Emma, accept the gradual greeting, run the staging and the first lines, Mrs. Wilson roaming), log (the player parked far away, a position
##   log of both NPCs and the gate; run it headless with `--fixed-fps 30` and a large --quit-after for several simulated minutes).
## Every second it prints `[ev] t=.. player=.. emma=.. wilson=.. gate=.. dialogue=.. choice=.. bubbles=..` and each state change as `[ev] state ...`.
extends SceneTree

const SCENE_PATH: String = "res://scenes/main/main.tscn"
const GRID_PATH: String = "res://scripts/npc/grid_path.gd"
const FPS: int = 30

var _frame: int = 0
var _main: Node = null
var _mode: String = "talk_wilson"
var _state: String = "boot"
var _state_frame: int = 0
var _held: String = ""
var _grid_path: GDScript = null
var _settle: int = 0
var _tapped_at: int = -1000
var _picked: bool = false
var _target_id: String = "mrs_wilson"


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() > 0:
		_mode = args[0]
	_target_id = "emma" if _mode in ["talk_emma", "encounter"] else "mrs_wilson"
	_grid_path = load(GRID_PATH)
	var scene: PackedScene = load(SCENE_PATH)
	if scene == null or _grid_path == null:
		push_error("evidence_probe: cannot load the main scene (run the import step first)")
		quit(1)
		return
	_main = scene.instantiate()
	root.add_child.call_deferred(_main)


func _router() -> Node:
	return root.get_node("SceneRouter")


func _ui() -> Node:
	return root.get_node("UI")


func _set_state(name: String) -> void:
	_state = name
	_state_frame = _frame
	print("[ev] state %s at t=%.1f" % [name, float(_frame) / FPS])


func _npc(id: String) -> Node:
	if _main == null or _main.get_npc_director() == null:
		return null
	return _main.get_npc_director().get_npc(id)


func _cell(node: Node) -> Variant:
	if node == null or not is_instance_valid(node):
		return null
	return node.get_mover().cell


func _release() -> void:
	if _held != "":
		Input.action_release(_held)
		_held = ""


func _hold(action: String) -> void:
	Input.action_press(action)
	_held = action


func _tap(action: String) -> void:
	var down := InputEventAction.new()
	down.action = action
	down.pressed = true
	Input.parse_input_event(down)
	var up := InputEventAction.new()
	up.action = action
	up.pressed = false
	Input.parse_input_event(up)
	_tapped_at = _frame


func _dir_action(d: Vector2i) -> String:
	if d == Vector2i.UP:
		return "move_up"
	if d == Vector2i.DOWN:
		return "move_down"
	if d == Vector2i.LEFT:
		return "move_left"
	return "move_right"


func _log_line() -> void:
	var player: Node = _router().get_player()
	var gate: Variant = _main.get_npc_director().get_conversation_gate() if _main != null and _main.get_npc_director() != null else null
	var bubbles: Array[String] = []
	for id: String in ["emma", "mrs_wilson"]:
		var n: Node = _npc(id)
		if n != null and _ui().get_bubble(n) != null:
			bubbles.append(id)
	print("[ev] t=%.1f player=%s emma=%s wilson=%s gate=%s dialogue=%s choice=%s bubbles=%s" % [
			float(_frame) / FPS, _cell(player) if player != null else "-", _cell(_npc("emma")), _cell(_npc("mrs_wilson")),
			gate.get_phase() if gate != null else "-", _ui().is_dialogue_open(), _ui().is_choice_open(), bubbles])


func _process(_delta: float) -> bool:
	_frame += 1
	_release()
	if _main == null or not is_instance_valid(_main):
		return false
	if _frame % FPS == 0 and _state != "boot":
		_log_line()
	match _state:
		"boot":
			if _main.is_booted() and not _router().is_transitioning():
				_router().go_to("neighborhood", "from_house")  # the one shortcut (see the header)
				_set_state("leaving")
		"leaving":
			if _router().get_current_scene_id() == "neighborhood" and not _router().is_transitioning():
				_settle = _frame
				_set_state("settle")
		"settle":
			if _frame - _settle > 20:
				if _mode == "log":
					var pm: Node = _router().get_player().get_mover()
					pm.place(Vector2i(45, 17))
					_set_state("log")
				else:
					_set_state("approach")
		"approach":
			_approach()
		"await_dialogue":
			if _ui().is_dialogue_open() or _ui().is_choice_open():
				_set_state("talk")
			elif _frame - _tapped_at > 45:
				_set_state("approach")
		"talk":
			_talk()
		"after":
			if _ui().is_dialogue_open() or _ui().is_choice_open():
				_set_state("talk")  # a later line of the same conversation: keep reading it like a player
			elif _frame - _state_frame > (450 if _mode == "encounter" else 90):
				print("[ev] done at t=%.1f" % (float(_frame) / FPS))
				quit(0)
		"log":
			pass
	return false


func _approach() -> void:
	var npc: Node = _npc(_target_id)
	var player: Node = _router().get_player()
	if npc == null or player == null:
		return
	if _ui().is_dialogue_open() or _ui().is_choice_open():
		if _frame - _tapped_at > 20:
			_tap("interact")  # the park-arrival line: dismiss it like a player
		return
	var pm: Node = player.get_mover()
	if pm.is_moving():
		return
	var at: Vector2i = pm.cell
	var target_cell: Vector2i = npc.get_mover().cell
	var grid: Object = _router().get_world().get_grid()
	if absi(at.x - target_cell.x) + absi(at.y - target_cell.y) == 1:
		var toward: Vector2i = target_cell - at
		if pm.facing != toward:
			_hold(_dir_action(toward))  # a blocked step only turns
		elif _frame - _tapped_at > 20:
			_tap("interact")
			_set_state("await_dialogue")
		return
	var avoid: Array[Vector2i] = []
	for c: Vector2i in _router().get_world().get_marker_cells("door:player_house"):
		avoid.append(c)
	var best: Array = []
	for n: Vector2i in [target_cell + Vector2i.UP, target_cell + Vector2i.DOWN, target_cell + Vector2i.LEFT, target_cell + Vector2i.RIGHT]:
		if not grid.in_bounds(n) or grid.is_blocked(n, player):
			continue
		var path: Array = _grid_path.find_path(grid, at, n, avoid)
		if (not path.is_empty() or n == at) and (best.is_empty() or path.size() < best.size()):
			best = path
	if not best.is_empty():
		_hold(_dir_action(best[0] - at))


func _talk() -> void:
	var ui: Node = _ui()
	if not ui.is_dialogue_open() and not ui.is_choice_open():
		_set_state("after")
		return
	if _frame - _tapped_at < 25:
		return
	if ui.is_choice_open():
		var options: PackedStringArray = ui.get_choice_options()
		print("[ev] choice options: %s" % [Array(options)])
		var want: String = ""
		if _mode == "encounter":
			want = "A gradual greeting sounds good"
		elif _mode == "talk_emma":
			want = "No thanks, let's give them space"
		if want != "" and not _picked:
			var index: int = options.find(want)
			if index >= 0:
				if ui.get_choice_cursor() != index:
					_tap("move_down")  # one key per visit: the UI ignores a second key in the same frame
				else:
					_tap("confirm")
					_picked = true
				return
		_tap("cancel")
	else:
		_tap("interact")

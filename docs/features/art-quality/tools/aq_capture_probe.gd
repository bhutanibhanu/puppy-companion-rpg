## aq_capture_probe.gd (art-quality T1/T7): drives the NORMAL menu path of the real game with real input and logs what the
## engine actually draws, for the before/after sample captures. Based on docs/workflow/capture_probe.gd (read
## docs/workflow/seeing-the-game.md first). Run WITHOUT --headless, from the repo root, through the heavy lease:
##
##   heavy-lease.sh art-quality:cap -- perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --path . \
##     -s docs/features/art-quality/tools/aq_capture_probe.gd --write-movie <out>/f.png --fixed-fps 60 --quit-after 9000 \
##     -- --aq-out=<out> [--aq-rights=N]
##
## --aq-rights=N: how many Right presses on the puppy screen's breed row (0 Retriever, 1 Corgi, 2 Beagle, the default).
##
## Path: the probe calls change_scene_to_file(main.tscn), so Main is the current scene and starts in MENU mode (the title).
## Then: New Game -> character screen (male_light, default colours; held so the preview's idle animates) -> puppy screen
## (Beagle, tricolor) -> the house intro -> the first meeting (E on the puppy, first choice) -> breakfast (the bowl, first
## choice) -> the leash (the hook) -> a walk square in the house (down, left, up, right, a stop after each leg) -> the front
## door -> a walk square outdoors (right, down, left, up, a stop after each leg) -> quit. Routines are not parked, no UI is
## replaced, no state is written by the probe: only input events (Input.action_press / parse_input_event) are sent.
## Dialogue lines are advanced with E after a short read time; a choice takes the cursor's first option with Enter.
##
## Output (<out> from --aq-out): f########.png frames (movie mode), log.jsonl (one JSON object per frame: phase, segment label,
## scene, viewport/stretch/zoom, the player's and puppy's cell, facing, Visual pose/row/col, screen-space sprite origins and
## whether they are whole pixels, the layer sprites' texture filters; the NPC dog Cooper as "cooper" when present), preview.jsonl (the creation preview's picture extents
## against its laid-out content rect, every frame while a creation screen is up) and events.txt (phase changes, timings).
## Nothing is preloaded at the top (autoloads are not registered yet when -s scripts compile).
extends SceneTree

const MAIN: String = "res://scenes/main/main.tscn"
const READ_FRAMES: int = 24  # how long a dialogue line stays before E (0.4 s at 60 fps)
const STOP_FRAMES: int = 90  # standing time after each walk leg (1.5 s at 60 fps)
const PHASE_LIMIT: int = 1800  # a phase that takes longer than 30 s ends the run (logged)

var _out: String = ""
var _frame: int = 0
var _phase: String = "boot"
var _phase_start: int = 0
var _segment: String = ""
var _wait: int = 0
var _queue: Array = []  # walk legs: [goal Vector2i, label String]
var _dialogue_seen: int = -1
var _log: FileAccess = null
var _plog: FileAccess = null
var _events: FileAccess = null
var _held: String = ""
var _taps: Array = []  # [frame, kind, value]
var _stage: int = 0
var _rights: int = 2


func _initialize() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--aq-out="):
			_out = a.substr(9)
		elif a.begins_with("--aq-rights="):
			_rights = clampi(int(a.substr(12)), 0, 2)
	if _out.is_empty():
		push_error("aq_capture_probe: pass -- --aq-out=<dir>")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	_log = FileAccess.open(_out.path_join("log.jsonl"), FileAccess.WRITE)
	_plog = FileAccess.open(_out.path_join("preview.jsonl"), FileAccess.WRITE)
	_events = FileAccess.open(_out.path_join("events.txt"), FileAccess.WRITE)
	change_scene_to_file(MAIN)
	_set_phase("title")


func _finalize() -> void:
	for f: FileAccess in [_log, _plog, _events]:
		if f != null:
			f.close()


func _set_phase(p: String) -> void:
	_phase = p
	_phase_start = _frame
	_stage = 0
	_event("phase " + p)


func _event(text: String) -> void:
	if _events != null:
		_events.store_line("%d %.3f %s" % [_frame, _frame / 60.0, text])
		_events.flush()


# --- Input ------------------------------------------------------------------------------------

func _tap_action(action: String) -> void:
	for pressed: bool in [true, false]:
		var e := InputEventAction.new()
		e.action = action
		e.pressed = pressed
		Input.parse_input_event(e)
	_event("tap " + action)


func _tap_enter() -> void:
	_tap_key(KEY_ENTER)


## A real key press and release (the creation screens read InputEventKey only).
func _tap_key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = pressed
		Input.parse_input_event(e)
	_event("key %d" % code)


func _hold(action: String) -> void:
	if _held == action:
		return
	if not _held.is_empty():
		Input.action_release(_held)
	_held = action
	if not action.is_empty():
		Input.action_press(action)


# --- Game lookups -----------------------------------------------------------------------------

func _node(path: String) -> Node:
	return root.get_node_or_null(path)


func _ui() -> Node:
	return _node("UI")


func _router() -> Node:
	return _node("SceneRouter")


func _player() -> Node2D:
	var r: Node = _router()
	return r.call("get_player") as Node2D if r != null else null


func _find_script(from: Node, suffix: String) -> Node:
	if from == null:
		return null
	var s: Script = from.get_script() as Script
	if s != null and s.resource_path.ends_with(suffix):
		return from
	for c: Node in from.get_children():
		var hit: Node = _find_script(c, suffix)
		if hit != null:
			return hit
	return null


func _puppy() -> Node2D:
	return _dog(false)


## The NPC dog (Cooper) in the current world, or null (logged as "cooper" so his walk cadence can be checked, R9c 4).
func _npc_dog() -> Node2D:
	return _dog(true)


func _dog(npc: bool) -> Node2D:
	var world: Node = _router().call("get_world") if _router() != null else null
	if world == null:
		return null
	var actors: Node = world.get_node_or_null("Actors")
	for c: Node in (actors.get_children() if actors != null else []):
		var s: Script = c.get_script() as Script
		if s != null and s.resource_path.ends_with("dog_controller.gd") and bool(c.get("npc_mode")) == npc:
			return c as Node2D
	return null


func _visible_screen(suffix: String) -> Control:
	var n: Node = _find_script(root, suffix)
	if n is Control and (n as Control).is_visible_in_tree():
		return n as Control
	return null


# --- Walking ----------------------------------------------------------------------------------

const DIRS: Dictionary = {Vector2i.DOWN: "move_down", Vector2i.LEFT: "move_left", Vector2i.RIGHT: "move_right", Vector2i.UP: "move_up"}


## One frame of walking toward `goal` (a BFS over the world grid; the puppy's cell counts as open, the player swaps with it).
## Returns true when the player stands on `goal` and is idle.
func _walk_to(goal: Vector2i) -> bool:
	var p: Node2D = _player()
	if p == null:
		return false
	var mover: Object = p.call("get_mover")
	var cell: Vector2i = mover.get("cell")
	if cell == goal:
		_hold("")
		return not bool(mover.call("is_moving"))
	# `cell` is already the reserved target while a step runs, and a held key continues at the step's end, so the
	# direction for the NEXT step is chosen from `cell` on every frame (no overshoot, chained steps keep chaining).
	var step: Vector2i = _next_step(mover.call("get_grid"), cell, goal, p)
	if step == Vector2i.ZERO:
		_hold("")
		return false
	_hold(DIRS[step])
	return false


func _next_step(grid: Object, from: Vector2i, goal: Vector2i, player: Node) -> Vector2i:
	var pup: Node2D = _puppy()
	var prev: Dictionary = {from: from}
	var queue: Array[Vector2i] = [from]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		if c == goal:
			break
		for d: Vector2i in DIRS:
			var n: Vector2i = c + d
			if prev.has(n) or not bool(grid.call("in_bounds", n)):
				continue
			var occ: Object = grid.call("get_occupant", n)
			if bool(grid.call("is_solid", n)) or (occ != null and occ != player and occ != pup):
				continue
			prev[n] = c
			queue.append(n)
	if not prev.has(goal):
		return Vector2i.ZERO
	var at: Vector2i = goal
	while prev[at] != from:
		at = prev[at]
	return at - from


## Turns the idle player toward `dir` (a blocked cell: pressing turns only). True once facing it.
func _face(dir: Vector2i) -> bool:
	var p: Node2D = _player()
	var mover: Object = p.call("get_mover")
	if Vector2i(mover.get("facing")) == dir:
		_hold("")
		return true
	_hold(DIRS[dir])
	return false


# --- Dialogue pump ----------------------------------------------------------------------------

## Advances an open dialogue like a player: E after READ_FRAMES; a choice takes the first option (Enter). True while busy.
func _pump() -> bool:
	var ui: Node = _ui()
	if ui == null:
		return false
	var open: bool = bool(ui.call("is_dialogue_open")) or bool(ui.call("is_choice_open"))
	if not open:
		_dialogue_seen = -1
		return false
	_hold("")
	if _dialogue_seen < 0:
		_dialogue_seen = _frame
	elif _frame - _dialogue_seen >= READ_FRAMES:
		if bool(ui.call("is_choice_open")):
			_tap_enter()
		else:
			_tap_action("interact")
		_dialogue_seen = _frame
	return true


# --- Main loop --------------------------------------------------------------------------------

func _process(_delta: float) -> bool:
	_frame += 1
	_log_frame()
	if _frame - _phase_start > PHASE_LIMIT:
		_event("TIMEOUT in phase " + _phase)
		quit(3)
		return true
	if _wait > 0:
		_wait -= 1
		return false
	match _phase:
		"title":
			if _frame > 40 and _visible_screen("title_screen.gd") != null:
				_tap_enter()
				_wait = 10
				_set_phase("character")
		"character":
			if _stage == 0 and _visible_screen("character_screen.gd") == null:
				return false
			_stage += 1
			if _stage == 1:
				_wait = 120  # the preview idles for 2 s
			elif _stage <= 5:
				_tap_enter()  # character -> top -> bottom -> name row; the last Enter submits the default name
				_wait = 20
			else:
				_set_phase("puppy")
		"puppy":
			if _stage == 0 and _visible_screen("puppy_screen.gd") == null:
				return false
			_stage += 1
			if _stage == 1:
				_wait = 30
			elif _stage <= 3:
				if _stage - 1 <= _rights:
					_tap_key(KEY_RIGHT)  # retriever -> corgi -> beagle
				_wait = 20
			elif _stage == 4:
				_wait = 120  # the Beagle preview idles for 2 s
			elif _stage <= 7:
				_tap_enter()  # breed -> fur (tricolor) -> name row -> submit
				_wait = 20
			else:
				_set_phase("house_intro")
		"house_intro":
			if _pump():
				return false
			if _router().call("get_current_scene_id") == "house" and not bool(_router().call("is_transitioning")) \
					and _puppy() != null and _frame - _phase_start > 60:
				_set_phase("meet")
		"meet":
			if _pump():
				return false
			var pup: Node2D = _puppy()
			if pup == null:
				return false
			var gm: Object = _node("GameState")
			if gm.call("get_flag", "day1.met_puppy", false) == true:
				_set_phase("feed")
				return false
			var pc: Vector2i = pup.call("get_mover").get("cell")
			var here: Vector2i = _player().call("get_mover").get("cell")
			var target: Vector2i = pc + Vector2i.UP if not _blocked(pc + Vector2i.UP) else pc + Vector2i.LEFT
			if absi(here.x - pc.x) + absi(here.y - pc.y) == 1:
				target = here  # already beside the (held) puppy: just face it
			var face: Vector2i = pc - target
			if _stage == 0:
				if _walk_to(target):
					_stage = 1
			elif _stage == 1:
				if _face(face):
					_tap_action("interact")
					_stage = 2
					_wait = 10
		"feed":
			_prop_phase(Vector2i(10, 2), Vector2i.UP, "day1.fed_puppy", "leash")
		"leash":
			_prop_phase(Vector2i(7, 8), Vector2i.DOWN, "day1.has_leash", "house_walk")
		"house_walk":
			_walk_square([[Vector2i(9, 3), "house_start"], [Vector2i(9, 7), "house_down"], [Vector2i(5, 7), "house_left"],
					[Vector2i(5, 3), "house_up"], [Vector2i(9, 3), "house_right"]], "exit")
		"exit":
			if _pump():
				return false
			if _router().call("get_current_scene_id") == "neighborhood":
				_hold("")
				_set_phase("outside_arrive")
				return false
			if _stage == 0:
				if _walk_to(Vector2i(6, 8)):
					_stage = 1
			else:
				_hold("move_down")
		"outside_arrive":
			if _pump():
				return false
			if not bool(_router().call("is_transitioning")) and _frame - _phase_start > 90:
				_set_phase("outside_walk")
		"outside_walk":
			_walk_square([[Vector2i(5, 6), "out_start"], [Vector2i(10, 6), "out_right"], [Vector2i(10, 10), "out_down"],
					[Vector2i(6, 10), "out_left"], [Vector2i(6, 6), "out_up"]], "done")
		"done":
			_event("done")
			quit(0)
			return true
	return false


func _blocked(cell: Vector2i) -> bool:
	var p: Node2D = _player()
	var grid: Object = p.call("get_mover").call("get_grid")
	return bool(grid.call("is_blocked", cell, p))


func _prop_phase(stand: Vector2i, face: Vector2i, flag: String, next: String) -> void:
	if _pump():
		return
	if _node("GameState").call("get_flag", flag, false) == true:
		_set_phase(next)
		return
	if _stage == 0:
		if _walk_to(stand):
			_stage = 1
	elif _stage == 1:
		if _face(face):
			_tap_action("interact")
			_stage = 2
			_wait = 10
	elif _stage == 2 and _frame - _phase_start > 600:
		_stage = 1  # the line never opened: face and press again


## Walks each leg in order, standing STOP_FRAMES after it. Legs are [goal, label]; the first leg is the approach.
func _walk_square(legs: Array, next: String) -> void:
	if _pump():
		return
	var i: int = _stage / 2
	if i >= legs.size():
		_segment = ""
		_set_phase(next)
		return
	var goal: Vector2i = legs[i][0]
	if _stage % 2 == 0:
		_segment = "walk:" + str(legs[i][1])
		if _walk_to(goal):
			_stage += 1
			_segment = "stand:" + str(legs[i][1])
			_event("arrived " + str(legs[i][1]))
			_wait = STOP_FRAMES
	else:
		_stage += 1


# --- Logging ----------------------------------------------------------------------------------

func _log_frame() -> void:
	if _log == null:
		return
	var vp: Viewport = root
	var rec: Dictionary = {
		"f": _frame, "t": snappedf(_frame / 60.0, 0.001), "phase": _phase, "seg": _segment,
		"window": [DisplayServer.window_get_size().x, DisplayServer.window_get_size().y],
		"root_size": [root.size.x, root.size.y],
		"visible": [vp.get_visible_rect().size.x, vp.get_visible_rect().size.y],
		"content_scale_size": [root.content_scale_size.x, root.content_scale_size.y],
		"content_scale_mode": root.content_scale_mode, "content_scale_aspect": root.content_scale_aspect,
		"content_scale_stretch": root.content_scale_stretch, "content_scale_factor": root.content_scale_factor,
		"default_filter": root.canvas_item_default_texture_filter,
		"snap_transforms": root.snap_2d_transforms_to_pixel, "snap_vertices": root.snap_2d_vertices_to_pixel,
	}
	var r: Node = _router()
	if r != null:
		rec["scene"] = r.call("get_current_scene_id")
	var cam: Camera2D = vp.get_camera_2d()
	if cam != null:
		rec["zoom"] = [cam.zoom.x, cam.zoom.y]
		rec["cam_center"] = [cam.get_screen_center_position().x, cam.get_screen_center_position().y]
	var canvas: Transform2D = vp.get_canvas_transform()
	rec["canvas_origin"] = [canvas.origin.x, canvas.origin.y]
	var p: Node2D = _player()
	if p != null and p.is_inside_tree():
		rec["player"] = _actor_rec(p, canvas)
	var d: Node2D = _puppy() if r != null else null
	if d != null and d.is_inside_tree():
		rec["puppy"] = _actor_rec(d, canvas)
	var npc_dog: Node2D = _npc_dog() if r != null else null
	if npc_dog != null and npc_dog.is_inside_tree():
		rec["cooper"] = _actor_rec(npc_dog, canvas)
	_log.store_line(JSON.stringify(rec))
	_log_preview()


func _actor_rec(actor: Node2D, canvas: Transform2D) -> Dictionary:
	var out: Dictionary = {}
	var mover: Object = actor.call("get_mover") if actor.has_method("get_mover") else actor.get_node_or_null("GridMover")
	if mover != null:
		out["cell"] = [Vector2i(mover.get("cell")).x, Vector2i(mover.get("cell")).y]
		out["facing"] = [Vector2i(mover.get("facing")).x, Vector2i(mover.get("facing")).y]
		out["moving"] = bool(mover.call("is_moving"))
		out["step_time"] = float(mover.get("step_time"))
	var v: Node2D = actor.get_node_or_null("Visual") as Node2D
	if v != null:
		out["pose"] = v.call("get_pose")
		out["row"] = v.call("get_row")
		out["col"] = v.call("get_col")
		out["frames"] = v.call("get_frame_count")
		var filters: Array = []
		var origins: Array = []
		var whole: bool = true
		for id: String in v.call("get_layer_ids"):
			var s: Sprite2D = v.call("get_layer", id)
			filters.append(s.texture_filter)
			var scr: Vector2 = canvas * s.global_position
			origins.append([snappedf(scr.x, 0.001), snappedf(scr.y, 0.001)])
			if absf(scr.x - roundf(scr.x)) > 0.01 or absf(scr.y - roundf(scr.y)) > 0.01:
				whole = false
		out["layer_filters"] = filters
		out["screen_origin"] = origins[0] if not origins.is_empty() else []
		out["whole_px"] = whole
	return out


## The creation preview: the union of every layer sprite's NON-TRANSPARENT pixels of the frame on screen, in the preview's
## own coordinates, against the laid-out content rect of its frame (the PanelContainer minus its stylebox content margins).
func _log_preview() -> void:
	var pv: Node = _find_script(root, "menus/preview.gd")
	if not (pv is Control) or not (pv as Control).is_visible_in_tree():
		return
	var panel: PanelContainer = null
	for c: Node in pv.get_children():
		if c is PanelContainer:
			panel = c
	if panel == null:
		return
	var sb: StyleBox = panel.get_theme_stylebox("panel")
	var pr: Rect2 = panel.get_global_rect()
	var content := Rect2(pr.position + Vector2(sb.get_margin(SIDE_LEFT), sb.get_margin(SIDE_TOP)),
			pr.size - Vector2(sb.get_margin(SIDE_LEFT) + sb.get_margin(SIDE_RIGHT), sb.get_margin(SIDE_TOP) + sb.get_margin(SIDE_BOTTOM)))
	var v: Node = pv.call("get_visual")
	var rec: Dictionary = {"f": _frame, "phase": _phase, "shown": pv.call("get_shown"),
		"panel": [pr.position.x, pr.position.y, pr.size.x, pr.size.y],
		"content": [content.position.x, content.position.y, content.size.x, content.size.y]}
	if v != null:
		var ext := Rect2()
		var have: bool = false
		for id: String in v.call("get_layer_ids"):
			var s: Sprite2D = v.call("get_layer", id)
			if s.texture == null:
				continue
			var img: Image = s.texture.get_image()
			var reg: Rect2i = Rect2i(s.region_rect)
			var used: Rect2i = img.get_region(reg).get_used_rect()
			if used.size == Vector2i.ZERO:
				continue
			var xf: Transform2D = s.get_global_transform()
			var a: Vector2 = xf * Vector2(used.position)
			var b: Vector2 = xf * Vector2(used.position + used.size)
			var r := Rect2(a, b - a).abs()
			ext = r if not have else ext.merge(r)
			have = true
		if have:
			rec["picture"] = [ext.position.x, ext.position.y, ext.size.x, ext.size.y]
			rec["inside"] = content.encloses(ext)
			rec["overflow_right"] = maxf(0.0, ext.end.x - content.end.x)
			rec["overflow_left"] = maxf(0.0, content.position.x - ext.position.x)
			rec["overflow_top"] = maxf(0.0, content.position.y - ext.position.y)
			rec["overflow_bottom"] = maxf(0.0, ext.end.y - content.end.y)
			rec["col"] = v.call("get_col")
	_plog.store_line(JSON.stringify(rec))

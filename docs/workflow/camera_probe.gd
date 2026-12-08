## camera_probe.gd (camera-fix T3): drives the real game with real move-key input and logs, for every RENDERED frame, what
## the window, the viewport and the camera actually were when that frame was drawn. Reusable for any camera question.
## Built on capture_probe.gd's rules (read docs/workflow/seeing-the-game.md first): no top-level preload of game code,
## autoloads through root.get_node(), never --headless together with --write-movie.
##
##   perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --path . -s docs/workflow/camera_probe.gd \
##     --write-movie <scratch>/capN/f.png --fixed-fps 120 --max-fps 120 -- \
##     --window fullscreen --timeline south_updown --log <scratch>/capN.csv
##
## (wrap it in the heavy-job lease when other lanes run Godot). The probe quits by itself when its timeline ends.
##
## User args (after `--`):
##   --window fullscreen | WxH | fit | keep
##        fullscreen: Window.MODE_FULLSCREEN on the current screen (the owner's recorded configuration on the built-in
##        display). WxH: a windowed size in window units. fit: the windowed size WindowFit.fit() would choose on this screen.
##        WindowFit.fit() itself SKIPS movie runs (Engine.get_write_movie_path() != ""), so `fit` here is an EMULATION of
##        the normal boot fit and the log's `window_note` column says so; only a normal (non-movie) launch shows the real fit.
##        keep: leave the window as the game made it; in a normal (non-movie) launch that is the REAL WindowFit.fit result.
##   --timeline <name>   one of TIMELINES below (default south_updown).
##   --log <path.csv>    where the per-frame rows go (default user://camera_probe.csv).
##
## Frame <-> state alignment (coordination R9b condition 2): rows are written from RenderingServer.frame_pre_draw, i.e.
## after this frame's process, tweens and camera scroll updates and immediately before the frame is drawn, so the row holds
## the transform the renderer uses for that image. The movie writer adds one frame per main-loop ITERATION, also when an
## iteration draws nothing (a macOS fullscreen animation, a hidden window; it then repeats the last image), so the movie
## frame of a row is its `process_frame`: f<process_frame>.png. Verified on two captures (camera-fix T4): the clamp step
## at process frame 113 of a 60 fps run, and 131 of 131 one-frame jumps of a 120 fps fullscreen run in which one early
## iteration drew nothing (from then on seq = process_frame - 1). `seq` counts drawn rows.
## Movie frames keep the size of the first frame (480x270 here). A larger 2D view is center-cropped to that aspect and, if
## the crop is not exactly that size, resized bilinearly (movie_writer.cpp 4.7.2 lines 204-231): a 480x301 view is saved
## as its rows 15..284, pixel-exact; a view such as 504x327 would be resampled, so judge such sizes from the log.
## The last log line counts undrawn iterations during the measured phase: they make a capture invalid as evidence.
##
## Columns and their coordinate spaces:
##   seq, frames_drawn, process_frame, game_time_s (sum of process deltas), wall_usec
##   window_mode, window_w/h (DisplayServer.window_get_size: window units, physical px on this Retina Mac),
##   screen_scale, window_note (emulation marker), root_w/h (root viewport render size, viewport px),
##   visible_w/h (root.get_visible_rect().size, viewport px), final_xx/final_ox/final_oy (root.get_final_transform(): viewport
##   px -> window px), stretch_xx/ox/oy (root.get_stretch_transform()), content_scale_factor,
##   cam_current, zoom, lim_l/t/r/b (world px), cam_gx/gy (camera global position = its parent's, world px),
##   center_x/y (get_screen_center_position(), world px), canvas_xx (canvas transform scale), canvas_ox/oy (canvas transform
##   origin: world -> viewport px, %.6f), snap_ox/oy (the whole-pixel origin the renderer draws with: with 2D transform
##   snapping the viewport snaps the camera's canvas origin with ceil(origin - 0.5) on an axis whose viewport size is even
##   and ceil(origin) on an odd one; renderer_viewport.cpp 4.7.2 lines 56-72), player_gx/gy (world px), player_cell,
##   moving, scene, keys, phase.
extends SceneTree

const SCENE_PATH: String = "res://scenes/main/main.tscn"
const WINDOW_FIT_PATH: String = "res://scripts/core/window_fit.gd"

## Timelines: [op, arg...]. Times are seconds of game time (fixed fps makes them exact).
##   ["goto", Vector2i]          walk there with held keys (shortest free path; waits when an actor blocks)
##   ["hold", "move_x", secs]    hold one move key (others released)
##   ["tap", "move_x"]           press for 2 frames: one step
##   ["wait", secs]              no keys
##   ["mode", "fullscreen"|"windowed"]   window mode change
##   ["size", Vector2i]          windowed size change (window units)
##   ["scene", "neighborhood"|"house", spawn]   SceneRouter.go_to (declared start only)
##   ["place", Vector2i]         GridMover.place() of the player (declared start only, logged in `phase` as place:x;y; it keeps
##                               each run short enough for the 120 s budget at 120 fps). Every measured movement is held keys.
##   ["mark", "text"]            writes `text` into the `phase` column from now on
const TIMELINES: Dictionary = {
	"south_updown": [
		["scene", "neighborhood", "from_house"], ["place", Vector2i(31, 16)], ["goto", Vector2i(31, 19)], ["mark", "measure"], ["wait", 0.5],
		["hold", "move_down", 1.2], ["wait", 0.5], ["hold", "move_up", 0.6], ["wait", 0.3], ["hold", "move_down", 0.6],
		["wait", 0.3], ["tap", "move_up"], ["wait", 0.3], ["tap", "move_up"], ["wait", 0.3], ["tap", "move_down"],
		["wait", 0.3], ["tap", "move_down"], ["wait", 0.3], ["hold", "move_up", 0.4], ["hold", "move_down", 0.4],
		["hold", "move_up", 0.4], ["hold", "move_down", 0.6], ["wait", 0.3], ["hold", "move_up", 1.4],
		["hold", "move_down", 1.6], ["wait", 0.5]],
	"south_lateral": [
		["scene", "neighborhood", "from_house"], ["place", Vector2i(36, 21)], ["goto", Vector2i(36, 24)], ["mark", "measure"], ["wait", 0.5],
		["hold", "move_left", 1.0], ["wait", 0.3], ["hold", "move_right", 1.2], ["wait", 0.3], ["tap", "move_left"],
		["wait", 0.3], ["hold", "move_left", 0.4], ["hold", "move_right", 0.4], ["wait", 0.5]],
	"north_edge": [
		["scene", "neighborhood", "from_house"], ["place", Vector2i(13, 8)], ["goto", Vector2i(12, 8)], ["mark", "measure"], ["wait", 0.5],
		["hold", "move_up", 1.2], ["wait", 0.4], ["hold", "move_down", 0.6], ["wait", 0.3], ["hold", "move_up", 0.6],
		["tap", "move_down"], ["wait", 0.3], ["hold", "move_down", 0.4], ["hold", "move_up", 0.6], ["wait", 0.5]],
	"west_edge": [
		["scene", "neighborhood", "from_house"], ["place", Vector2i(13, 7)], ["goto", Vector2i(13, 6)], ["mark", "measure"], ["wait", 0.5],
		["hold", "move_left", 1.9], ["wait", 0.4], ["hold", "move_right", 0.6], ["wait", 0.3], ["hold", "move_left", 0.6],
		["tap", "move_right"], ["wait", 0.3], ["hold", "move_right", 0.4], ["hold", "move_left", 0.6], ["wait", 0.5]],
	"east_edge": [
		["scene", "neighborhood", "from_house"], ["place", Vector2i(34, 16)], ["goto", Vector2i(34, 14)], ["mark", "measure"], ["wait", 0.5],
		["hold", "move_right", 1.9], ["wait", 0.4], ["hold", "move_left", 0.6], ["wait", 0.3], ["hold", "move_right", 0.6],
		["tap", "move_left"], ["wait", 0.3], ["hold", "move_left", 0.4], ["hold", "move_right", 0.6], ["wait", 0.5]],
	"fullscreen_toggle": [
		["scene", "neighborhood", "from_house"], ["place", Vector2i(31, 18)], ["goto", Vector2i(31, 21)], ["mark", "measure"], ["wait", 0.3],
		["hold", "move_down", 0.6], ["mode", "fullscreen"], ["hold", "move_up", 0.6], ["hold", "move_down", 0.6],
		["wait", 1.0], ["hold", "move_up", 0.6], ["hold", "move_down", 0.6], ["mode", "windowed"], ["hold", "move_up", 0.6],
		["hold", "move_down", 0.6], ["wait", 1.0], ["hold", "move_up", 0.6], ["hold", "move_down", 0.6], ["wait", 0.5]],
	"resize": [
		["scene", "neighborhood", "from_house"], ["place", Vector2i(31, 18)], ["goto", Vector2i(31, 21)], ["mark", "measure"], ["wait", 0.3],
		["hold", "move_down", 0.6], ["size", Vector2i(2880, 1800)], ["wait", 0.5], ["hold", "move_up", 0.6],
		["hold", "move_down", 0.8], ["size", Vector2i(2500, 1501)], ["wait", 0.5], ["hold", "move_up", 0.6],
		["hold", "move_down", 0.8], ["size", Vector2i(2400, 1350)], ["wait", 0.5], ["hold", "move_up", 0.6],
		["hold", "move_down", 0.8], ["wait", 0.5]],
	"house_roundtrip": [
		# Key holds only (blocked moves just turn, D-020), from the house spawn (5, 5): top edge, bottom edge, out the door
		# (6, 9), a short walk outside, back in. The house is zoom 2: at 480x301 its y axis clamps at both edges.
		["mark", "house"], ["wait", 0.5], ["hold", "move_up", 0.8], ["wait", 0.3], ["hold", "move_down", 0.3],
		["hold", "move_up", 0.3], ["wait", 0.3], ["hold", "move_down", 1.3], ["wait", 0.3], ["hold", "move_up", 0.3],
		["hold", "move_down", 0.4], ["wait", 0.3], ["tap", "move_right"], ["wait", 0.3], ["hold", "move_down", 0.4],
		["wait", 1.0], ["mark", "outside"], ["hold", "move_down", 0.6], ["wait", 0.3], ["hold", "move_up", 1.2],
		["wait", 1.0], ["mark", "house_again"], ["hold", "move_up", 0.6], ["wait", 0.5]],
}

const DIRS: Dictionary = {
	"move_up": Vector2i.UP, "move_down": Vector2i.DOWN, "move_left": Vector2i.LEFT, "move_right": Vector2i.RIGHT,
}

var _router: Node = null
var _timeline: Array = []
var _step: int = -1
var _step_left: float = 0.0
var _tap_frames: int = 0
var _phase: String = "boot"
var _window_note: String = ""
var _log: FileAccess = null
var _seq: int = 0
var _game_time: float = 0.0
var _ready_to_run: bool = false
var _scene_wait: bool = false
var _done: bool = false
var _quit_in: int = -1
var _window_arg: String = ""
var _window_applied: bool = false
var _last_drawn_process: int = -1
var _undrawn_measure: int = 0
var _drawn_streak: int = 0
var _windowed_size: Vector2i = Vector2i.ZERO
var _finished: bool = false
var _fullscreen_tries: int = 0
var _fullscreen_wait: int = 0


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var window_arg: String = _arg(args, "--window", "fit")
	var name: String = _arg(args, "--timeline", "south_updown")
	var log_path: String = _arg(args, "--log", "user://camera_probe.csv")
	if not TIMELINES.has(name):
		push_error("camera_probe: unknown timeline %s" % name)
		quit(64)
		return
	_timeline = TIMELINES[name]
	_log = FileAccess.open(log_path, FileAccess.WRITE)
	if _log == null:
		push_error("camera_probe: cannot write %s" % log_path)
		quit(1)
		return
	_log.store_line("# camera_probe timeline=%s window=%s movie=%s" % [name, window_arg, Engine.get_write_movie_path()])
	_log.store_line(",".join(PackedStringArray([
		"seq", "frames_drawn", "process_frame", "game_time_s", "wall_usec", "window_mode", "window_w", "window_h",
		"screen_scale", "window_note", "root_w", "root_h", "visible_w", "visible_h", "final_xx", "final_ox", "final_oy",
		"stretch_xx", "stretch_ox", "stretch_oy", "content_scale_factor", "cam_current", "zoom", "lim_l", "lim_t", "lim_r",
		"lim_b", "cam_gx", "cam_gy", "center_x", "center_y", "canvas_xx", "canvas_ox", "canvas_oy", "snap_ox", "snap_oy",
		"player_gx", "player_gy", "player_cell", "moving", "scene", "keys", "phase"])))
	_window_arg = window_arg
	RenderingServer.frame_pre_draw.connect(_on_pre_draw)
	var scene: PackedScene = load(SCENE_PATH)
	if scene == null:
		push_error("camera_probe: cannot load %s (run the import step first)" % SCENE_PATH)
		quit(1)
		return
	root.add_child.call_deferred(scene.instantiate())


func _arg(args: PackedStringArray, key: String, fallback: String) -> String:
	var i: int = args.find(key)
	return args[i + 1] if i >= 0 and i + 1 < args.size() else fallback


func _apply_window(window_arg: String) -> void:
	if window_arg == "fullscreen":
		_windowed_size = DisplayServer.window_get_size()
		_request_fullscreen()
		_window_note = "fullscreen"
	elif window_arg == "fit":
		var fit: GDScript = load(WINDOW_FIT_PATH)
		var screen: int = root.current_screen
		var usable: Rect2i = DisplayServer.screen_get_usable_rect(screen)
		var base: Vector2i = fit.base_size()
		var k: int = fit.plan(fit.configured_size(), fit.configured_size(), usable.size, base, fit.units_per_pixel(screen))
		if k > 0:
			root.size = base * k
			root.position = usable.position + (usable.size - base * k) / 2
		_window_note = "EMULATION of WindowFit.fit (movie runs skip the real fit): %dx" % k
	elif window_arg == "keep":
		# Leave the window as the game made it: in a normal (non-movie) launch that is the REAL WindowFit.fit result.
		var movie: bool = Engine.get_write_movie_path() != ""
		_window_note = "as launched (%s)" % ("movie run: WindowFit skipped" if movie else "real WindowFit.fit")
	else:
		var parts: PackedStringArray = window_arg.split("x")
		root.mode = Window.MODE_WINDOWED
		root.size = Vector2i(int(parts[0]), int(parts[1]))
		_window_note = "windowed %s" % window_arg


# macOS only honours a fullscreen request reliably for the frontmost window: raise it first. A request that did not take
# (the window keeps its windowed size) is repeated by _fullscreen_tick().
func _request_fullscreen() -> void:
	_fullscreen_tries += 1
	_fullscreen_wait = 0
	DisplayServer.window_move_to_foreground()
	root.grab_focus()
	if root.mode == Window.MODE_FULLSCREEN:
		root.mode = Window.MODE_WINDOWED
	root.mode = Window.MODE_FULLSCREEN


# True once a requested fullscreen really changed the window size; retries twice, then fails the run (exit 3) rather
# than measuring another configuration (coordination R9b condition 5).
func _fullscreen_tick() -> bool:
	if _window_arg != "fullscreen":
		return true
	if DisplayServer.window_get_size() != _windowed_size and root.mode == Window.MODE_FULLSCREEN:
		return true
	_fullscreen_wait += 1
	if _fullscreen_wait > 600:
		if _fullscreen_tries >= 3:
			push_error("camera_probe: fullscreen not reached after %d requests (window %s)" % [_fullscreen_tries,
					DisplayServer.window_get_size()])
			if _log != null:
				_log.store_line("# FAILED: fullscreen not reached after %d requests; this run is not evidence" % _fullscreen_tries)
			_finish(3)
			return false
		_request_fullscreen()
	return false


func _process(delta: float) -> bool:
	if _done:
		_quit_in -= 1
		if _quit_in <= 0:
			_finish()
		return false
	_game_time += delta
	if not _window_applied:
		# Applied on the first iteration, not in _initialize: the window only exists with its project size from here on.
		_window_applied = true
		_apply_window(_window_arg)
	# A movie writer adds one frame per iteration even when nothing was drawn (a hidden or occluded window): count those,
	# a capture with undrawn iterations in the measured phase is not valid evidence.
	var drew_last: bool = Engine.get_process_frames() - 1 <= _last_drawn_process
	if not drew_last and _last_drawn_process >= 0 and _phase == "measure":
		_undrawn_measure += 1
	_drawn_streak = _drawn_streak + 1 if drew_last else 0
	if _router == null:
		_router = root.get_node_or_null("SceneRouter")
		return false
	if not _ready_to_run:
		# QUICK boot: wait until the house is loaded, the router is idle and the window has drawn 30 iterations in a row
		# (a macOS fullscreen switch draws nothing while it animates, for 1 to 5 s).
		if not _fullscreen_tick():
			return false
		if _router.get_current_scene_id() != "" and not _router.is_transitioning() and _drawn_streak >= 30:
			_ready_to_run = true
		return false
	if _scene_wait:
		if _router.is_transitioning():
			return false
		_scene_wait = false
	_run_timeline(delta)
	return false


func _run_timeline(delta: float) -> void:
	if _tap_frames > 0:
		_tap_frames -= 1
		if _tap_frames == 0:
			_release_all()
		return
	if _step >= 0 and _step < _timeline.size():
		var cur: Array = _timeline[_step]
		match cur[0]:
			"hold", "wait":
				_step_left -= delta
				if _step_left > 0.0:
					return
			"goto":
				if not _goto_tick(cur[1]):
					return
	_release_all()
	_step += 1
	if _step >= _timeline.size():
		_done = true
		_quit_in = 30
		return
	var op: Array = _timeline[_step]
	match op[0]:
		"hold":
			Input.action_press(op[1])
			_step_left = op[2]
		"wait":
			_step_left = op[1]
		"tap":
			Input.action_press(op[1])
			_tap_frames = 2
		"mark":
			_phase = op[1]
		"mode":
			root.mode = Window.MODE_FULLSCREEN if op[1] == "fullscreen" else Window.MODE_WINDOWED
			_window_note = op[1]
		"size":
			root.mode = Window.MODE_WINDOWED
			root.size = op[1]
			_window_note = "windowed %dx%d" % [op[1].x, op[1].y]
		"scene":
			_phase = "scene:%s" % op[1]
			_router.go_to(op[1], op[2])
			_scene_wait = true
		"goto":
			_phase = "goto"
		"place":
			var mover: Node = _router.get_player().get_node_or_null("GridMover")
			var ok: bool = mover != null and mover.place(op[1])
			_phase = "place:%d;%d:%s" % [op[1].x, op[1].y, "ok" if ok else "FAILED"]
			if not ok:
				push_error("camera_probe: place(%s) failed" % op[1])


# One tick of a walk to `goal` with held keys. True when the player stands on the goal (or no path exists).
func _goto_tick(goal: Vector2i) -> bool:
	var player: Node2D = _router.get_player()
	var mover: Node = player.get_node_or_null("GridMover") if player != null else null
	if mover == null:
		push_error("camera_probe: no player GridMover")
		return true
	if mover.cell == goal:
		# mover.cell is the step target while moving: let go now, or the held key starts the next step past the goal.
		_release_all()
		return not mover.is_moving()
	if mover.is_moving():
		return false
	var grid: Object = mover.get_grid()
	var dir: Vector2i = _next_dir(grid, mover.cell, goal)
	if dir == Vector2i.ZERO:
		push_warning("camera_probe: no path from %s to %s" % [mover.cell, goal])
		return true
	for action: String in DIRS:
		if DIRS[action] == dir:
			if not Input.is_action_pressed(action):
				_release_all()
				Input.action_press(action)
	return false


# BFS over non-solid cells (actors are ignored for the path; a blocked step only turns and is retried).
func _next_dir(grid: Object, from: Vector2i, goal: Vector2i) -> Vector2i:
	var prev: Dictionary = {from: from}
	var queue: Array[Vector2i] = [from]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		if c == goal:
			break
		for d: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var n: Vector2i = c + d
			if prev.has(n) or not grid.in_bounds(n) or grid.is_solid(n):
				continue
			prev[n] = c
			queue.push_back(n)
	if not prev.has(goal):
		return Vector2i.ZERO
	var c2: Vector2i = goal
	while prev[c2] != from:
		c2 = prev[c2]
	return c2 - from


func _release_all() -> void:
	for action: String in DIRS:
		if Input.is_action_pressed(action):
			Input.action_release(action)


func _on_pre_draw() -> void:
	if _log == null:
		return
	var cam: Camera2D = null
	var player: Node2D = null
	var scene_id: String = ""
	if _router != null:
		player = _router.get_player() if _router.get_world() != null else null
		cam = _router.get_camera() if player != null else null
		scene_id = _router.get_current_scene_id()
	var vp: Viewport = root
	var fin: Transform2D = root.get_final_transform()
	var st: Transform2D = root.get_stretch_transform()
	var ct: Transform2D = vp.get_canvas_transform()
	var keys: PackedStringArray = []
	for action: String in DIRS:
		if Input.is_action_pressed(action):
			keys.append(action.trim_prefix("move_"))
	var mover: Node = player.get_node_or_null("GridMover") if player != null else null
	var row: PackedStringArray = [
		str(_seq), str(Engine.get_frames_drawn()), str(Engine.get_process_frames()), "%.6f" % _game_time,
		str(Time.get_ticks_usec()), str(root.mode), str(DisplayServer.window_get_size().x),
		str(DisplayServer.window_get_size().y), "%.3f" % DisplayServer.screen_get_scale(root.current_screen),
		_window_note.replace(",", ";"), str(root.size.x), str(root.size.y), "%.6f" % root.get_visible_rect().size.x,
		"%.6f" % root.get_visible_rect().size.y, "%.6f" % fin.x.x, "%.6f" % fin.origin.x, "%.6f" % fin.origin.y,
		"%.6f" % st.x.x, "%.6f" % st.origin.x, "%.6f" % st.origin.y, "%.6f" % root.content_scale_factor,
	]
	if cam != null:
		row.append_array([str(cam.is_current()), "%.6f" % cam.zoom.x, str(cam.limit_left), str(cam.limit_top),
				str(cam.limit_right), str(cam.limit_bottom), "%.6f" % cam.global_position.x, "%.6f" % cam.global_position.y,
				"%.6f" % cam.get_screen_center_position().x, "%.6f" % cam.get_screen_center_position().y])
	else:
		row.append_array(["", "", "", "", "", "", "", "", "", ""])
	# The viewport's own snap of the camera transform (renderer_viewport.cpp 4.7.2 lines 56-72).
	var vp_px: Vector2i = Vector2i(root.get_visible_rect().size)
	var snap_x: float = ceil(ct.origin.x + (0.0 if vp_px.x % 2 == 1 else -0.5))
	var snap_y: float = ceil(ct.origin.y + (0.0 if vp_px.y % 2 == 1 else -0.5))
	row.append_array(["%.6f" % ct.x.x, "%.6f" % ct.origin.x, "%.6f" % ct.origin.y, str(int(snap_x)), str(int(snap_y))])
	if player != null:
		row.append_array(["%.6f" % player.global_position.x, "%.6f" % player.global_position.y,
				("%d;%d" % [mover.cell.x, mover.cell.y]) if mover != null else "",
				str(mover.is_moving()) if mover != null else ""])
	else:
		row.append_array(["", "", "", ""])
	row.append_array([scene_id, "+".join(keys), _phase])
	_log.store_line(",".join(row))
	_last_drawn_process = Engine.get_process_frames()
	_seq += 1


func _finish(code: int = 0) -> void:
	if _finished:
		return
	_finished = true
	_done = true
	if _log != null:
		_log.store_line("# end: rows %d, process_frames %d, undrawn iterations during measure %d" % [_seq,
				Engine.get_process_frames(), _undrawn_measure])
		_log.flush()
		_log.close()
		_log = null
	quit(code)

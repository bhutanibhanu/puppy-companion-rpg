## renderer_probe.gd (camera-fix T5 evidence): isolates the renderer from the camera. Shows the neighborhood world with NO
## camera and sets the root viewport's canvas transform directly, alternating a reference origin with tiny deviations, then
## reads back each drawn image (RenderingServer.frame_post_draw, root.get_texture().get_image()) and reports how many whole
## pixels the picture moved against the reference image. Run WITHOUT --headless (a real window draws):
##
##   Godot --path . -s docs/features/camera-fix/renderer_probe.gd -- --window fullscreen|WxH --out <report.txt>
##
## Output: one line per test frame: requested origin y (%.7f), its float32 offset from the reference, the measured picture
## shift in viewport px (rows), the view size; a summary at the end.
extends SceneTree

const WORLD: String = "res://scenes/world/neighborhood.tscn"
## The reference canvas origin (the clamped south-edge origin of a 480x301 view: limit 448 - 301 = 147).
const REF_Y: float = -147.0
const ORIGIN_X: float = -264.0
## Deviations tried around the reference (float32 ulp at 147 is 1.52587890625e-05).
const DEVS: Array[float] = [0.0, 3.0517578125e-05, 0.0, -3.0517578125e-05, 0.0, 1.52587890625e-05, 0.0, -1.52587890625e-05,
		0.0, 0.001, 0.0, -0.001, 0.0, 0.1, 0.0, -0.1, 0.0, 0.49, 0.0, -0.49, 0.0, 0.51, 0.0, -0.51]

var _frame: int = 0
var _test: int = -1
var _ref: Image = null
var _out: PackedStringArray = []
var _out_path: String = "user://renderer_probe.txt"
var _window_arg: String = "fullscreen"
var _pending: float = 0.0
var _pending_valid: bool = false
var _last_size: Vector2 = Vector2.ZERO
var _stable: int = 0


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var i: int = args.find("--window")
	if i >= 0 and i + 1 < args.size():
		_window_arg = args[i + 1]
	i = args.find("--out")
	if i >= 0 and i + 1 < args.size():
		_out_path = args[i + 1]
	var world: PackedScene = load(WORLD)
	root.add_child.call_deferred(world.instantiate())
	RenderingServer.frame_post_draw.connect(_on_post_draw)


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame == 2:
		if _window_arg == "fullscreen":
			root.mode = Window.MODE_FULLSCREEN
		else:
			var p: PackedStringArray = _window_arg.split("x")
			root.size = Vector2i(int(p[0]), int(p[1]))
	# Wait for the window change to finish: the view size must hold for 90 frames (a macOS fullscreen switch animates).
	var size_now: Vector2 = root.get_visible_rect().size
	if size_now != _last_size:
		_last_size = size_now
		_stable = 0
	_stable += 1
	if _test < 0 and (_frame < 30 or _stable < 90):
		root.canvas_transform = Transform2D(0.0, Vector2(ORIGIN_X, REF_Y))
		return false
	if _test >= 0 and _stable < 1:
		_out.append("SIZE CHANGED during the test to %s: results after this line are not comparable" % size_now)
	_test += 1
	if _test >= DEVS.size() * 3:
		_finish()
		return false
	var dev: float = DEVS[_test % DEVS.size()]
	_pending = REF_Y + dev
	_pending_valid = true
	root.canvas_transform = Transform2D(0.0, Vector2(ORIGIN_X, _pending))
	return false


func _on_post_draw() -> void:
	if not _pending_valid:
		return
	_pending_valid = false
	var img: Image = root.get_texture().get_image()
	var dev: float = _pending - REF_Y
	if _ref == null:
		if dev != 0.0:
			return
		_ref = img
		_out.append("# view %dx%d, window %s, mode %d, reference origin (%.1f, %.1f)" % [img.get_width(), img.get_height(),
				DisplayServer.window_get_size(), root.mode, ORIGIN_X, REF_Y])
		return
	if img.get_size() != _ref.get_size():
		_out.append("SIZE CHANGED %s -> %s" % [_ref.get_size(), img.get_size()])
		_ref = img
		return
	_out.append("origin_y %.7f dev %+.10f shift_rows %s view %dx%d" % [_pending, dev, _shift(img), img.get_width(),
			img.get_height()])


# Rows the picture moved against the reference (+ = down), by exact comparison of a central band; "?" if no exact match.
func _shift(img: Image) -> String:
	var w: int = img.get_width()
	var h: int = img.get_height()
	for dy: int in [0, 1, -1, 2, -2]:
		var ok: bool = true
		for y: int in range(20, h - 20, 3):
			for x: int in range(10, w - 10, 7):
				if img.get_pixel(x, y) != _ref.get_pixel(x, y - dy):
					ok = false
					break
			if not ok:
				break
		if ok:
			return str(dy)
	return "?"


func _finish() -> void:
	var counts: Dictionary = {}
	for line: String in _out:
		if line.begins_with("origin_y"):
			var dev: String = line.split(" ")[3]
			var sh: String = line.split(" ")[5]
			var key: String = "dev %s -> shift %s" % [dev, sh]
			counts[key] = int(counts.get(key, 0)) + 1
	_out.append("# summary:")
	for k: String in counts:
		_out.append("#   %s  x%d" % [k, counts[k]])
	var f: FileAccess = FileAccess.open(_out_path, FileAccess.WRITE)
	f.store_string("\n".join(_out) + "\n")
	f.close()
	quit(0)

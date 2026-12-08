## frame_check.gd: tells whether captured frames show the game or a black / empty window. Headless is fine here.
##
##   perl -e 'alarm 60; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . \
##     -s docs/workflow/frame_check.gd -- <capture folder> [more folders]
##
## For every folder it samples about ten PNGs across the run and prints, per frame, the mean brightness (0 to 255)
## and the number of distinct colours among sampled pixels. A frame is EMPTY when it is nearly one flat colour
## (fewer than 4 distinct colours: a black window, the grey clear colour, or the black fade). The last line is
## `frame_check: OK <n> frames` or `frame_check: EMPTY ...`, and the exit code is 0 only when the LAST frame of
## every folder has content (early frames are dark by design while the screen fades in).
## See docs/workflow/seeing-the-game.md.
extends SceneTree

const SAMPLES: int = 10
const STEP_PX: int = 4
const MIN_COLOURS: int = 4


func _initialize() -> void:
	var dirs: PackedStringArray = OS.get_cmdline_user_args()
	if dirs.is_empty():
		print("frame_check: give one or more capture folders after --")
		quit(2)
		return
	var bad: PackedStringArray = PackedStringArray()
	var checked: int = 0
	for dir_path in dirs:
		var files: PackedStringArray = _pngs(dir_path)
		if files.is_empty():
			print("frame_check: %s has no PNG frames" % dir_path)
			bad.append(dir_path)
			continue
		var picks: Array[int] = []
		for i in SAMPLES:
			var idx: int = int(round(float(i) * float(files.size() - 1) / float(maxi(SAMPLES - 1, 1))))
			if not picks.has(idx):
				picks.append(idx)
		var last_ok: bool = false
		for idx in picks:
			var path: String = dir_path.path_join(files[idx])
			var img: Image = Image.load_from_file(path)
			if img == null:
				print("frame_check: cannot read %s" % path)
				continue
			var result: Array = _measure(img)
			var empty: bool = int(result[1]) < MIN_COLOURS
			print("%s  mean %5.1f  colours %3d  %s" % [files[idx], float(result[0]), int(result[1]), "EMPTY" if empty else "ok"])
			checked += 1
			if idx == files.size() - 1:
				last_ok = not empty
		if not last_ok:
			bad.append(dir_path)
	if bad.is_empty():
		print("frame_check: OK %d frames" % checked)
		quit(0)
	else:
		print("frame_check: EMPTY last frame in %s (see docs/workflow/seeing-the-game.md)" % ", ".join(bad))
		quit(1)


func _pngs(dir_path: String) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return out
	for f in dir.get_files():
		if f.ends_with(".png"):
			out.append(f)
	out.sort()
	return out


## [mean brightness, distinct colours among sampled pixels (capped at 64)]
func _measure(img: Image) -> Array:
	var total: float = 0.0
	var n: int = 0
	var colours: Dictionary = {}
	for y in range(0, img.get_height(), STEP_PX):
		for x in range(0, img.get_width(), STEP_PX):
			var c: Color = img.get_pixel(x, y)
			total += (c.r + c.g + c.b) / 3.0 * 255.0
			n += 1
			if colours.size() < 64:
				colours[c.to_html(false)] = true
	return [total / maxf(float(n), 1.0), colours.size()]

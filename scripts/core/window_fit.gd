## Boot-time window sizing (display-fill, DECISIONS D-037). The game renders at the 480×270 base
## (D-006) and scales by whole numbers only. Godot on macOS measures every screen in units of
## the highest-scale screen attached (`screen_get_max_scale()`): with a 2× MacBook screen, a 1×
## 1080p monitor reports 3840×2160. The fixed 1440×810 override is in those units, so it showed
## at half size on both screens (measured 2026-11-10). fit() resizes the windowed game to
## the largest whole multiple of the base that fits FRACTION of the current screen's usable area,
## and centers it there. Fullscreen and resizing are left to the engine: `aspect="expand"` with
## integer scaling fills the extra space with more world instead of black bars (D-037).
##
## - best_scale(base, usable, fraction) is pure (tested): the largest k >= 1 with base * k
##   <= usable * fraction on both axes, else 1.
## - plan(current, configured, usable, base) is pure (tested): the scale fit() would apply, or 0
##   to leave the window alone. 0 when the window is not at the project's configured size
##   (someone chose a size: `--resolution`, the editor's run settings) or when the usable area
##   can't hold even the 1x base (the OS keeps its own clamp). `units_per_pixel` is how many
##   Godot units one real screen pixel spans (max scale / that screen's scale: 1 on the Retina
##   screen, 2 on a 1× monitor next to it). The scale is rounded down to a multiple of it, so each
##   art pixel covers whole real pixels (7× in units on the 1080p monitor would be 3.5 real
##   pixels; 6× gives exactly 3).
## - opted_out(user_args) is pure (tested): true when the user args (after `--`) contain
##   NO_FIT_ARG. Godot doesn't show engine flags to scripts, so `--resolution 1440x810` (the
##   configured size) looks exactly like a default launch (checked in 4.7.2). To keep that size,
##   launch with `godot --path . --resolution 1440x810 -- --no-window-fit`.
## - fit(window) returns the scale it applied, or 0 when it skipped: the opt-out flag, plan()
##   said 0, a headless display, a game embedded in the editor, a movie capture (--write-movie
##   keeps its fixed size), a window that is not in windowed mode, or a null window. `--position` alone is not
##   detectable and is overridden by the centering.
## Main calls fit() once at the start of _ready (opening-flow: keep that call when you replace
## the quick-start body). Reference it as
## `const WindowFit := preload("res://scripts/core/window_fit.gd")` (D-017).
extends RefCounted

## Share of the usable screen area the window may take on each axis.
const FRACTION: float = 0.9
## User arg (after `--`) that skips the boot fit.
const NO_FIT_ARG: String = "--no-window-fit"


static func opted_out(user_args: PackedStringArray) -> bool:
	return NO_FIT_ARG in user_args


static func best_scale(base: Vector2i, usable: Vector2i, fraction: float = FRACTION) -> int:
	if base.x <= 0 or base.y <= 0:
		return 1
	var room: Vector2 = Vector2(usable) * fraction
	var k: int = mini(floori(room.x / base.x), floori(room.y / base.y))
	return maxi(k, 1)


static func base_size() -> Vector2i:
	return Vector2i(ProjectSettings.get_setting("display/window/size/viewport_width"),
			ProjectSettings.get_setting("display/window/size/viewport_height"))


## The window size the project asks for (the override, else the base).
static func configured_size() -> Vector2i:
	var w: int = ProjectSettings.get_setting("display/window/size/window_width_override", 0)
	var h: int = ProjectSettings.get_setting("display/window/size/window_height_override", 0)
	if w > 0 and h > 0:
		return Vector2i(w, h)
	return base_size()


static func plan(current: Vector2i, configured: Vector2i, usable: Vector2i, base: Vector2i,
		units_per_pixel: int = 1) -> int:
	if current != configured:
		return 0
	var step: int = maxi(units_per_pixel, 1)
	if base.x <= 0 or base.y <= 0 or usable.x < base.x * step or usable.y < base.y * step:
		return 0
	var k: int = best_scale(base, usable)
	k -= k % step
	return maxi(k, step)


## Godot units per real pixel on `screen` (macOS: max scale / screen scale; 1 elsewhere).
static func units_per_pixel(screen: int) -> int:
	var own: float = DisplayServer.screen_get_scale(screen)
	if own <= 0.0:
		return 1
	return maxi(roundi(DisplayServer.screen_get_max_scale() / own), 1)


static func fit(window: Window) -> int:
	if window == null or DisplayServer.get_name() == "headless":
		return 0
	if opted_out(OS.get_cmdline_user_args()):
		return 0
	if Engine.is_embedded_in_editor() or Engine.get_write_movie_path() != "":
		return 0
	if window.mode != Window.MODE_WINDOWED:
		return 0
	var screen: int = window.current_screen
	var usable: Rect2i = DisplayServer.screen_get_usable_rect(screen)
	if usable.size.x <= 0 or usable.size.y <= 0:
		return 0
	var base: Vector2i = base_size()
	var k: int = plan(window.size, configured_size(), usable.size, base, units_per_pixel(screen))
	if k == 0:
		return 0
	var size: Vector2i = base * k
	window.size = size
	window.position = usable.position + (usable.size - size) / 2
	return k

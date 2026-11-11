## Boot-time window sizing (display-fill, DECISIONS D-037). The game renders at the 480×270 base
## (D-006) and scales by whole numbers only. The fixed 1440×810 window override is in screen
## pixels, so on a 2× (Retina) screen it showed at half size. fit() resizes the windowed game to
## the largest whole multiple of the base that fits FRACTION of the current screen's usable area,
## and centers it there. Fullscreen and resizing are left to the engine: `aspect="expand"` with
## integer scaling fills the extra space with more world instead of black bars (D-037).
##
## - best_scale(base, usable, fraction) is pure (tested): the largest k >= 1 with base * k
##   <= usable * fraction on both axes, else 1.
## - fit(window) returns the scale it applied, or 0 when it skipped: a headless display, a game
##   embedded in the editor, a movie capture (--write-movie keeps its fixed size), a window that
##   is not in windowed mode, or a null window.
## Main calls fit() once at the start of _ready (opening-flow: keep that call when you replace
## the quick-start body). Reference it as
## `const WindowFit := preload("res://scripts/core/window_fit.gd")` (D-017).
extends RefCounted

## Share of the usable screen area the window may take on each axis.
const FRACTION: float = 0.9


static func best_scale(base: Vector2i, usable: Vector2i, fraction: float = FRACTION) -> int:
	if base.x <= 0 or base.y <= 0:
		return 1
	var room: Vector2 = Vector2(usable) * fraction
	var k: int = mini(floori(room.x / base.x), floori(room.y / base.y))
	return maxi(k, 1)


static func base_size() -> Vector2i:
	return Vector2i(ProjectSettings.get_setting("display/window/size/viewport_width"),
			ProjectSettings.get_setting("display/window/size/viewport_height"))


static func fit(window: Window) -> int:
	if window == null or DisplayServer.get_name() == "headless":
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
	var k: int = best_scale(base, usable.size)
	var size: Vector2i = base * k
	window.size = size
	window.position = usable.position + (usable.size - size) / 2
	return k

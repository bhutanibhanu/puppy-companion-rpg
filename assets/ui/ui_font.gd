## The art-owned UI font and theme (art-pass-1 T16, the Monogram 16 trial; docs/lanes/art.md).
## Monogram (CC0, assets/proof/monogram-extended.ttf) at the integer size 16, as a `Theme` that `ui.gd`
## puts on its panels (bubble, toast) and on the dialogue box. The render flags live in the font's committed
## import file: antialiasing off, hinting off, subpixel positioning off, oversampling 0 (D-060), and the project
## stretches the viewport by integer factors, so the glyphs land on whole pixels. `project.godot` is never touched.
##
## Needs the import step (D-060). In a checkout that has not imported the font, `theme()` returns null with one
## push_error naming the fix; callers then leave the engine's default font in place, so nothing crashes.
## Reference it as `const UiFont := preload("res://assets/ui/ui_font.gd")`, no `class_name` (D-017).
extends RefCounted

const Visual := preload("res://assets/actors/visual.gd")

const FONT_PATH: String = "res://assets/proof/monogram-extended.ttf"
## The size every UI text uses in the trial (an integer, the font is a 1:1 pixel font at 16).
const SIZE: int = 16

static var _theme: Theme = null
static var _warned: bool = false


## True when the font is imported and loadable.
static func is_available() -> bool:
	return Visual.is_loadable(FONT_PATH)


## The Monogram font, or null when it is not imported.
static func font() -> Font:
	return load(FONT_PATH) as Font if is_available() else null


## A shared `Theme` whose default font is Monogram at SIZE, or null (one push_error) when the font is not imported.
static func theme() -> Theme:
	if _theme != null:
		return _theme
	var f: Font = font()
	if f == null:
		if not _warned:
			_warned = true
			push_error("UiFont: %s is not imported yet. Run `godot --headless --path . --import` once in this checkout (see docs/lanes/art.md)." % FONT_PATH)
		return null
	_theme = Theme.new()
	_theme.default_font = f
	_theme.default_font_size = SIZE
	return _theme

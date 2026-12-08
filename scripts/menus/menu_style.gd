## MenuStyle (opening-flow T5): the one place the menus get their look (spec 05 §7, the dialogue
## panel's style): plum panel at 94%, 1 px warm border, light body text, warm accent.
## Static helpers only (RefCounted, no state). The font: the art lane's `UiFont` theme (Monogram 16,
## art PR 2) is picked up when `res://assets/ui/ui_font.gd` exists, so the font arrives with a merge
## and no menu code changes. Before that the project default font is used and nothing errors.
## Reference it as `const MenuStyle := preload("res://scripts/menus/menu_style.gd")` (D-017).
extends RefCounted

const PANEL_COLOR: Color = Color("291F33", 0.94)
const BORDER_COLOR: Color = Color("EDDBBD")
const BODY_COLOR: Color = Color("F5F0E6")
const ACCENT_COLOR: Color = Color("FFD673")
const DISABLED_COLOR: Color = Color("8C8294")
const BACKDROP_COLOR: Color = Color("17111d")
const FONT_SIZE: int = 10
const FONT_SCRIPT_PATH: String = "res://assets/ui/ui_font.gd"
const CURSOR_PREFIX: String = "> "
const NO_CURSOR_PREFIX: String = "  "
## Layer for the menu screens: above the UI (10), below the Credits panel (20) and the fade (100).
const MENU_LAYER: int = 12


## The dialogue panel's look: plum fill, 1 px warm border, 3 px radius, no antialiasing.
static func panel_style() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = PANEL_COLOR
	box.border_color = BORDER_COLOR
	box.set_border_width_all(1)
	box.set_corner_radius_all(3)
	box.anti_aliasing = false
	box.content_margin_left = 8.0
	box.content_margin_right = 8.0
	box.content_margin_top = 6.0
	box.content_margin_bottom = 6.0
	return box


## The art lane's UI font theme, or null when it does not exist yet (the default font stays).
static func font_theme() -> Theme:
	if not ResourceLoader.exists(FONT_SCRIPT_PATH):
		return null
	var script: Variant = load(FONT_SCRIPT_PATH)
	if script == null or not script.has_method("theme"):
		return null
	var theme: Variant = script.call("theme")
	return theme if theme is Theme else null


static var _art_font: int = -1  # -1 unknown, 0 no, 1 yes


## True when the art lane's UI font theme exists. Then the theme's size (Monogram 16, spec 05 §4.5) applies and
## the menus set no size of their own; without it the old 10 px default keeps the screens usable.
static func art_font_active() -> bool:
	if _art_font < 0:
		_art_font = 1 if font_theme() != null else 0
	return _art_font == 1


## Gives `label` the menu text look. `color` defaults to the body color.
static func style_label(label: Label, color: Color = BODY_COLOR) -> void:
	label.add_theme_color_override("font_color", color)
	if not art_font_active():
		label.add_theme_font_size_override("font_size", FONT_SIZE)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE


## A full-rect Control on a CanvasLayer at MENU_LAYER with the art font theme applied when it exists.
## Returns {"layer": CanvasLayer, "root": Control}. The caller adds `layer` to the tree.
static func make_layer(layer_name: String) -> Dictionary:
	var layer := CanvasLayer.new()
	layer.name = layer_name
	layer.layer = MENU_LAYER
	var root := Control.new()
	root.name = "Root"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var theme: Theme = font_theme()
	if theme != null:
		root.theme = theme
	layer.add_child(root)
	return {"layer": layer, "root": root}

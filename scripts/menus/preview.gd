## Preview (opening-flow T8, A-035): the creation screens' picture of the character or the puppy.
## **DEVELOPMENT PLACEHOLDER.** Until art #12 is on `main` this draws flat swatches from the same data
## the real actors use (the preset's skin color and the chosen clothing colors, the fur color). It is
## NOT the final creation screen and a release must not ship with it (06 §2.8). Every picture on
## the creation screens goes through this one node, so T21 swaps the swatches for the actual player
## and puppy sprites in this file alone.
## `get_shown()` returns what was last drawn (colors only) so tests do not read pixels.
## Reference it as `const Preview := preload("res://scripts/menus/preview.gd")` (D-017).
extends Control

const MenuStyle := preload("res://scripts/menus/menu_style.gd")

## Pixel scale of the swatch: the player is 16x32 and the dog 16x16 in the game.
const SCALE: int = 4

var _shown: Dictionary = {}
var _frame: PanelContainer = null
var _holder: Control = null


func _init() -> void:
	name = "Preview"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(16 * SCALE + 16, 32 * SCALE + 16)
	_frame = PanelContainer.new()
	_frame.add_theme_stylebox_override("panel", MenuStyle.panel_style())
	_frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_frame)
	_holder = Control.new()
	_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.add_child(_holder)


## Draws the player: skin, top and bottom colors ("#rrggbb").
func show_character(skin_color: String, top_color: String, bottom_color: String) -> void:
	_shown = {"kind": "character", "skin": skin_color, "top": top_color, "bottom": bottom_color}
	_clear()
	_rect(Rect2(4, 0, 8, 9), skin_color)    # head
	_rect(Rect2(2, 9, 12, 11), top_color)   # top
	_rect(Rect2(3, 20, 10, 12), bottom_color)  # bottom (a leg block)


## Draws the puppy: the fur color ("#rrggbb"). Breed silhouettes arrive with the art lane (T21).
func show_puppy(fur_color: String, _breed_id: String = "") -> void:
	_shown = {"kind": "puppy", "fur": fur_color}
	_clear()
	_rect(Rect2(1, 20, 14, 10), fur_color)  # body
	_rect(Rect2(10, 14, 6, 8), fur_color)   # head
	_rect(Rect2(12, 12, 2, 3), Color.html(fur_color).darkened(0.3).to_html(false) if Color.html_is_valid(fur_color) else fur_color)  # ear


## What was last drawn: {"kind": "character" | "puppy", ...colors}, or {} before the first draw.
func get_shown() -> Dictionary:
	return _shown.duplicate()


func _clear() -> void:
	for child: Node in _holder.get_children():
		_holder.remove_child(child)
		child.queue_free()


func _rect(area: Rect2, color: String) -> void:
	var swatch := ColorRect.new()
	swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	swatch.color = Color.html(color) if Color.html_is_valid(color) else Color.MAGENTA
	swatch.position = area.position * SCALE + Vector2(8, 8)
	swatch.size = area.size * SCALE
	_holder.add_child(swatch)

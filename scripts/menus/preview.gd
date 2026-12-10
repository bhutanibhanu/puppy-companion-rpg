## Preview (opening-flow T8, T21): the creation screens' picture of the character or the puppy.
## It draws the ACTUAL sprites (T21, A-035 resolved): the character is the art lane's `PlayerVisual` fed an
## injected profile (the preset's five layer sheets, with the chosen top and bottom colors as layer tints,
## the same recolor the game uses), and the puppy is the art lane's fur sheet for the chosen fur id, resolved
## through `DogVisual.resolve_entry` and drawn by the shared `Visual` at the dog's frame size. Both are art's
## public surface, so no sheet path or recolor code is copied here. Scaled 4x with the project's nearest filter.
## FALLBACK ONLY: when the art is not imported (a checkout without the import step) the sheets cannot load
## and a flat swatch is drawn instead so the screen still works. That swatch is a development placeholder,
## never the shipped look (06 §2.8); `get_shown()["source"]` says which one is on screen ("sprite" or "swatch").
## Every picture on the creation screens goes through this one node.
## Framing (art-quality T2, D-200, a listed change to this opening-lane file): every picture is placed in the frame's CONTENT
## area. The holder sits inside the PanelContainer's stylebox margins (8 px left and right, 6 px top and bottom), so the
## character is centred there with its feet on the content area's bottom edge, the dog is centred across it, and no opaque
## pixel crosses the frame. Before, the stage was centred on the whole frame's width inside the margin: 8 px to the right and
## 3 px low, which put the right edge of the picture on the frame (the owner's 11.02.09 screenshot). Nothing else changed.
## Reference it as `const Preview := preload("res://scripts/menus/preview.gd")` (D-017).
extends Control

const MenuStyle := preload("res://scripts/menus/menu_style.gd")
const PlayerProfile := preload("res://scripts/core/player_profile.gd")
const Visual := preload("res://assets/actors/visual.gd")
const PlayerVisual := preload("res://assets/actors/player_visual.gd")
const DogVisual := preload("res://assets/actors/dog_visual.gd")

## Pixel scale of the picture: the player is 16x32 and the dog 16x16 in the game.
const SCALE: int = 4
const SIZE: Vector2 = Vector2(16 * SCALE + 16, 32 * SCALE + 16)
## The panel style's content margins (MenuStyle.panel_style()) and the content area they leave: the holder's coordinates,
## in which every picture is placed.
const MARGIN_X: float = 8.0
const MARGIN_Y: float = 6.0
const CONTENT: Vector2 = Vector2(SIZE.x - 2.0 * MARGIN_X, SIZE.y - 2.0 * MARGIN_Y)

## Tests set this false to exercise the no-art fallback (a checkout without the import step).
var art_available: bool = true

var _shown: Dictionary = {}
var _frame: PanelContainer = null
var _holder: Control = null
var _profile: PlayerProfile = PlayerProfile.new()


func _init() -> void:
	name = "Preview"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = SIZE
	_frame = PanelContainer.new()
	_frame.add_theme_stylebox_override("panel", MenuStyle.panel_style())
	_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_frame)
	_holder = Control.new()
	_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.add_child(_holder)


## Draws the player: the preset's sprites with `top_color` and `bottom_color` ("#rrggbb"). `skin_color` is only
## the swatch fallback's.
func show_character(preset_id: String, top_color: String, bottom_color: String, skin_color: String = "#808080") -> void:
	_clear()
	_profile.preset_id = preset_id
	_profile.top_color = top_color
	_profile.bottom_color = bottom_color
	if art_available:
		var visual: Node2D = PlayerVisual.new()
		visual.set("profile", _profile)
		visual.set("auto_advance", true)
		var stage: Node2D = _stage(Vector2(CONTENT.x * 0.5, CONTENT.y - 8.0 * SCALE))
		stage.add_child(visual)
		visual.call("refresh_appearance")
		if _has_sprites(visual):
			_shown = {"kind": "character", "source": "sprite", "preset": preset_id, "top": top_color, "bottom": bottom_color}
			return
		stage.queue_free()
		_clear()
	_shown = {"kind": "character", "source": "swatch", "preset": preset_id, "skin": skin_color, "top": top_color, "bottom": bottom_color}
	_rect(Rect2(4, 0, 8, 9), skin_color)
	_rect(Rect2(2, 9, 12, 11), top_color)
	_rect(Rect2(3, 20, 10, 12), bottom_color)


## Draws the puppy: the sprites of the chosen fur (`fur_id`). `fur_color` is only the swatch fallback's.
func show_puppy(fur_id: String, fur_color: String = "#808080") -> void:
	_clear()
	var entry: Dictionary = DogVisual.resolve_entry("fur", fur_id)
	var sheets: Dictionary = {}
	for pose: String in (entry if art_available else {}):
		if pose == "label":
			continue
		var texture: Texture2D = Visual.load_texture(str(entry[pose]))
		if texture != null:
			sheets[pose] = texture
	if sheets.has("idle"):
		var visual: Node2D = Visual.new()
		visual.set("frame_size", Vector2i(16, 16))
		visual.set("anchor", Vector2i(-8, -8))
		var stage: Node2D = _stage(Vector2(CONTENT.x * 0.5, roundf(SIZE.y * 0.62)))
		stage.add_child(visual)
		visual.call("add_layer", "dog", sheets)
		_shown = {"kind": "puppy", "source": "sprite", "fur_id": fur_id}
		return
	_shown = {"kind": "puppy", "source": "swatch", "fur_id": fur_id, "fur": fur_color}
	_rect(Rect2(1, 20, 14, 10), fur_color)
	_rect(Rect2(10, 14, 6, 8), fur_color)
	_rect(Rect2(12, 12, 2, 3), Color.html(fur_color).darkened(0.3).to_html(false) if Color.html_is_valid(fur_color) else fur_color)


## What was last drawn: {"kind", "source" ("sprite" or "swatch"), ...}, or {} before the first draw.
func get_shown() -> Dictionary:
	return _shown.duplicate()


## The art visual on screen (a Node2D under the stage), or null when a swatch is drawn. For tests.
func get_visual() -> Node2D:
	for stage: Node in _holder.get_children():
		if stage is Node2D:
			for child: Node in stage.get_children():
				if child is Visual:
					return child as Node2D
	return null


func _stage(origin: Vector2) -> Node2D:
	var stage := Node2D.new()
	stage.name = "Stage"
	stage.position = origin
	stage.scale = Vector2(SCALE, SCALE)
	_holder.add_child(stage)
	return stage


## True when the visual got at least one layer with a texture (the art was imported).
func _has_sprites(visual: Node) -> bool:
	for id: String in visual.call("get_layer_ids"):
		var sprite: Sprite2D = visual.call("get_layer", id)
		if sprite != null and sprite.texture != null:
			return true
	return false


func _clear() -> void:
	for child: Node in _holder.get_children():
		_holder.remove_child(child)
		child.queue_free()


func _rect(area: Rect2, color: String) -> void:
	var swatch := ColorRect.new()
	swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	swatch.color = Color.html(color) if Color.html_is_valid(color) else Color.MAGENTA
	swatch.position = area.position * SCALE + Vector2((CONTENT.x - 16.0 * SCALE) * 0.5, CONTENT.y - 32.0 * SCALE)
	swatch.size = area.size * SCALE
	_holder.add_child(swatch)

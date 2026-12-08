## The dog's emote balloon (art-pass-1 T11). A `Node2D` named `EmoteIcon`, a sibling of the `Emote` label.
## It MIRRORS the label and changes nothing about it: the label keeps its text, its `visible` flag and
## `get_emote_text()` exactly as `dog_controller.gd` sets them (the label itself is drawn fully transparent
## in the scene). While the label is visible with a text:
##   - a text listed in `assets/emotes/emotes.json` shows the 12x12 balloon (hand-drawn for this project, art-completion T7, OQ-D24);
##   - any other text shows the text itself (a small outlined label), so nothing is ever lost.
## The icon rises with the hidden `Body` (the dog's hop), slides with the dog picture's sideways peek (art-completion, OQ-D31) and
## is whole-pixel placed.
## The balloons carry no temperament: they repeat the glyph the label shows.
extends Node2D

const Visual := preload("res://assets/actors/visual.gd")
const UiFont := preload("res://assets/ui/ui_font.gd")

const MAP_PATH: String = "res://assets/emotes/emotes.json"
## Top-left of the 12x12 balloon relative to the actor origin: above the head, tail pointing down, the tail tip where the
## 16x16 balloon's was (6 px above the origin), centred on the dog.
const BALLOON_POS: Vector2 = Vector2(-6, -18)
## The fallback text sits where the original 24x12 label was.
const TEXT_RECT: Rect2 = Rect2(-12, -24, 24, 13)

static var _map: Dictionary = {}

var _balloon: Sprite2D = null
var _text: Label = null
var _body: Control = null
var _body_rest: Vector2 = Vector2.ZERO


func _ready() -> void:
	_balloon = Sprite2D.new()
	_balloon.name = "Balloon"
	_balloon.centered = false
	_balloon.position = BALLOON_POS
	_balloon.visible = false
	add_child(_balloon)
	_text = Label.new()
	_text.name = "Text"
	_text.position = TEXT_RECT.position
	_text.size = TEXT_RECT.size
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var font_theme: Theme = UiFont.theme()  # Monogram (T16); null before the import step
	if font_theme != null:
		_text.theme = font_theme
	_text.add_theme_font_size_override("font_size", UiFont.SIZE)
	_text.add_theme_color_override("font_outline_color", Color(0.1, 0.07, 0.05, 1.0))
	_text.add_theme_constant_override("outline_size", 3)
	_text.visible = false
	add_child(_text)
	var actor: Node = get_parent()
	_body = actor.get_node_or_null("Body") as Control if actor != null else null
	if _body != null:
		_body_rest = _body.position
	sync()


func _process(_delta: float) -> void:
	sync()


## text -> balloon texture path from `emotes.json` (loaded once).
static func balloon_map() -> Dictionary:
	if _map.is_empty():
		_map = Visual.read_json(MAP_PATH).get("balloons", {})
	return _map


## Brings the icon in line with the label (every frame in play; tests call it directly).
func sync() -> void:
	var actor: Node = get_parent()
	var label: Label = actor.get_node_or_null("Emote") as Label if actor != null else null
	var text: String = label.text if label != null and label.visible else ""
	var texture: Texture2D = null
	if not text.is_empty() and balloon_map().has(text):
		texture = Visual.load_texture(str(balloon_map()[text]))
	_balloon.visible = texture != null
	if texture != null:
		_balloon.texture = texture
	_text.visible = not text.is_empty() and texture == null
	if _text.visible:
		_text.text = text
	var raised: Vector2 = (_body.position - _body_rest).round() if is_instance_valid(_body) else Vector2.ZERO
	position = raised + Vector2(_peek_offset(), 0)


## The sideways peek of the dog's picture (art-completion, OQ-D31: `DogVisual.get_peek_offset()`), so the balloon stays over the
## dog's head while its picture slides out from behind a person; 0 without a sibling `Visual` that peeks.
func _peek_offset() -> int:
	var actor: Node = get_parent()
	var visual: Node = actor.get_node_or_null("Visual") if actor != null else null
	return int(visual.call("get_peek_offset")) if visual != null and visual.has_method("get_peek_offset") else 0


## "" when nothing shows, else the label text this icon is showing (as a balloon or as text).
func get_shown_text() -> String:
	if _balloon.visible or _text.visible:
		var actor: Node = get_parent()
		return (actor.get_node("Emote") as Label).text
	return ""


func is_balloon_shown() -> bool:
	return _balloon.visible


func is_text_shown() -> bool:
	return _text.visible


## The balloon's texture path while a balloon shows, else "".
func get_balloon_path() -> String:
	return _balloon.texture.resource_path if _balloon.visible and _balloon.texture != null else ""

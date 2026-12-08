## The E cue (art-pass-1 follow-up after owner playtest 2; a listed core contract change, D-074).
## A Node2D child named `InteractCue` of the player (scenes/actors/player/player.tscn). It shows a small
## "[E] Interact" (or "[E] Talk" for a person) label above the player's head and a thin outline on the
## faced cell, but ONLY while pressing E would act: it asks the player's get_interact_target(), the same
## lookup try_interact() does (input unlocked, the mover idle and on a grid, an Interactable or interact
## door on the cell in front), so the cue never shows where E does nothing and never hides where it works.
## It reads state and changes none: no input, no lock, no emission. The interaction rules stay the agreed
## ones (face the adjacent cell, press E); only the discoverability is new.
##
## Hidden as well when the target
##  - is busy (`is_busy()`: its dialogue is running), or
##  - belongs to an actor that is under control (`is_controlled()`, the encounter lane's take_control):
##    Emma during the encounter's staging and observing does not answer E, so the cue stays off.
## "Talk" is shown for a target whose `follow_owner_cell` is true (an NPC), "Interact" for everything else
## (props, discoveries, doors).
##
## API: `enabled` (default true; false hides it and stops the polling), `get_target() -> Node`,
## `is_showing() -> bool`, `get_text() -> String`, `refresh()` (called every _process; tests call it),
## static `text_for(target) -> String`. The look is the UI's bubble look (ui.gd colors, the Monogram UI font
## at its FONT_SIZE), drawn above the world (z 100).
## Reference it as `const InteractCue := preload("res://scripts/core/interact_cue.gd")` (D-017).
extends Node2D

const UIScript := preload("res://scripts/core/ui.gd")
const UiFont := preload("res://assets/ui/ui_font.gd")

const NAME: String = "InteractCue"
const TEXT_INTERACT: String = "[E] Interact"
const TEXT_TALK: String = "[E] Talk"
## Gap between the top of the 16x32 body (y -24) and the bottom of the label.
const GAP: float = 3.0
const BODY_TOP: float = -24.0
const CELL: float = 16.0
const OUTLINE_COLOR: Color = Color(1.0, 0.93, 0.55, 0.95)
const MARGIN_X: float = 5.0
const MARGIN_TOP: float = 1.0
const MARGIN_BOTTOM: float = 2.0
const Z: int = 100
## Screen px kept clear at the view's left and right edge.
const SCREEN_MARGIN: float = 2.0

## false = hidden and not polling.
var enabled: bool = true:
	set(value):
		enabled = value
		if not enabled:
			_set_target(null)
		set_process(enabled)

var _target: Node = null
var _panel: PanelContainer = null
var _label: Label = null
var _style: StyleBoxFlat = null
var _text: String = ""
var _facing: Vector2i = Vector2i.ZERO


func _ready() -> void:
	z_as_relative = false
	z_index = Z
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style = StyleBoxFlat.new()
	_style.bg_color = UIScript.BUBBLE_COLOR
	_style.border_color = UIScript.BUBBLE_TEXT_COLOR
	_style.set_border_width_all(1)
	_style.set_corner_radius_all(3)
	_style.anti_aliasing = false
	_style.content_margin_left = MARGIN_X
	_style.content_margin_right = MARGIN_X
	_style.content_margin_top = MARGIN_TOP
	_style.content_margin_bottom = MARGIN_BOTTOM
	_panel.add_theme_stylebox_override("panel", _style)
	_label = Label.new()
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var font: Font = UiFont.font()
	if font != null:
		_label.add_theme_font_override("font", font)
	_label.add_theme_font_size_override("font_size", UIScript.FONT_SIZE)
	_label.add_theme_color_override("font_color", UIScript.BUBBLE_TEXT_COLOR)
	_panel.add_child(_label)
	add_child(_panel)
	_panel.visible = false
	set_process(enabled)


func _process(_delta: float) -> void:
	refresh()
	_place()


## Centres the label over the player's head, then slides it sideways so it stays inside the visible view
## (beside a room's side wall the camera stops following, and a centred label would run off the screen).
func _place() -> void:
	if _panel == null or not _panel.visible:
		return
	var x: float = -_panel.size.x * 0.5
	var view: Viewport = get_viewport()
	if view != null:
		var rect: Rect2 = view.get_visible_rect()
		var to_local: Transform2D = get_global_transform_with_canvas().affine_inverse()
		var left: float = (to_local * Vector2(rect.position.x + SCREEN_MARGIN, 0.0)).x
		var right: float = (to_local * Vector2(rect.end.x - SCREEN_MARGIN, 0.0)).x
		x = minf(x, right - _panel.size.x)
		x = maxf(x, left)
	_panel.position = Vector2(roundf(x), BODY_TOP - GAP - _panel.size.y)


## Re-reads what E would act on and updates the label and the outline.
func refresh() -> void:
	var target: Node = _read_target()
	var facing: Vector2i = _player_facing()
	if target == _target and facing == _facing:
		return
	_facing = facing
	_set_target(target)


func get_target() -> Node:
	return _target


func is_showing() -> bool:
	return _target != null and _panel != null and _panel.visible


func get_text() -> String:
	return _text if is_showing() else ""


## "[E] Talk" for a person (follow_owner_cell), else "[E] Interact".
static func text_for(target: Node) -> String:
	if target != null and target.get("follow_owner_cell") == true:
		return TEXT_TALK
	return TEXT_INTERACT


func _read_target() -> Node:
	if not enabled:
		return null
	var player: Node = get_parent()
	if player == null or not player.has_method("get_interact_target"):
		return null
	var target: Node = player.call("get_interact_target")
	if target == null or not is_instance_valid(target):
		return null
	if target.has_method("is_busy") and target.call("is_busy"):
		return null
	var actor: Node = target.get_parent()
	if actor != null and actor.has_method("is_controlled") and actor.call("is_controlled"):
		return null
	return target


func _player_facing() -> Vector2i:
	var player: Node = get_parent()
	if player == null or not player.has_method("get_mover"):
		return Vector2i.ZERO
	var mover: Object = player.call("get_mover")
	return mover.get("facing") if mover != null else Vector2i.ZERO


func _set_target(target: Node) -> void:
	_target = target
	if _panel == null:
		return
	if target == null:
		_panel.visible = false
		_text = ""
		queue_redraw()
		return
	_text = text_for(target)
	_label.text = _text
	var font: Font = _label.get_theme_font("font")
	var size_px: Vector2 = font.get_string_size(_text, HORIZONTAL_ALIGNMENT_LEFT, -1, UIScript.FONT_SIZE)
	var width: float = ceilf(size_px.x) + MARGIN_X * 2.0
	var height: float = ceilf(font.get_height(UIScript.FONT_SIZE)) + MARGIN_TOP + MARGIN_BOTTOM
	_panel.size = Vector2(width, height)
	_panel.visible = true
	_place()
	queue_redraw()


func _draw() -> void:
	if _target == null:
		return
	var center: Vector2 = Vector2(_facing) * CELL
	draw_rect(Rect2(center - Vector2(CELL, CELL) * 0.5, Vector2(CELL, CELL)), OUTLINE_COLOR, false, 1.0)

## F3 debug overlay (foundation T12, DECISIONS D-026). A CanvasLayer (layer LAYER: above the UI
## facade's 10, below SceneRouter's fade at 100, D-025) that main.gd creates. Hidden at start;
## the `debug_overlay` action (F3) toggles it in `_unhandled_input` and marks the event handled.
## The UI facade only consumes its own keys in `_input`, so F3 also works during a dialogue.
##
## Shows (top-left, small text on a semi-transparent panel, never blocks the mouse): scene id
## (and whether a transition runs), player cell + facing, input-lock reasons ("none" when
## empty), dialogue/choice state, the puppy's name, breed, fur and temperament ids, its five
## stats + health, and its cell. Refreshed every frame while visible (cheap, and nothing to
## miss); nothing runs while hidden.
##
## Data comes from snapshot() (reads the router, GameState, the puppy node and the UI facade);
## the text from the pure `build_text(snapshot)`, which tests call directly.
## `router` / `puppy` / `ui` are injected by main (or a test). null router / ui = the autoloads.
## Reference it as `const DebugOverlay := preload("res://scripts/core/debug_overlay.gd")` (D-017).
extends CanvasLayer

const SceneRouterScript := preload("res://scripts/core/scene_router.gd")
const PuppyState := preload("res://scripts/core/puppy_state.gd")

const LAYER: int = 50
const FONT_SIZE: int = 8
const MARGIN: float = 4.0
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const TEXT_COLOR: Color = Color(0.92, 0.95, 0.88, 1.0)
const TOGGLE_ACTION: StringName = &"debug_overlay"
const NONE: String = "-"

## The router whose scene and player are shown. null = the SceneRouter autoload.
var router: SceneRouterScript = null
## The puppy node whose cell is shown (stats come from GameState.puppy). May be null.
var puppy: Node2D = null
## The UI facade whose dialogue state is shown. null = the UI autoload.
var ui: Node = null

var _panel: PanelContainer = null
var _label: Label = null


func _init() -> void:
	layer = LAYER
	visible = false
	_panel = PanelContainer.new()
	_panel.name = "Panel"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.position = Vector2(MARGIN, MARGIN)
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL_COLOR
	style.set_content_margin_all(3.0)
	_panel.add_theme_stylebox_override("panel", style)
	_label = Label.new()
	_label.name = "Text"
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", FONT_SIZE)
	_label.add_theme_color_override("font_color", TEXT_COLOR)
	_panel.add_child(_label)
	add_child(_panel)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(TOGGLE_ACTION, false):
		toggle()
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if visible:
		refresh()


## Shows or hides the overlay (refreshing it when shown). Returns the new visibility.
func toggle() -> bool:
	visible = not visible
	if visible:
		refresh()
	return visible


## Rebuilds the text from a fresh snapshot.
func refresh() -> void:
	_label.text = build_text(snapshot())


## The text currently shown (also while hidden: the last refresh).
func get_text() -> String:
	return _label.text


## The current state as plain data (see build_text for the keys).
func snapshot() -> Dictionary:
	var r: SceneRouterScript = router if router != null else SceneRouter
	var facade: Node = ui if ui != null and is_instance_valid(ui) else UI
	var snap: Dictionary = {
		"scene_id": r.get_current_scene_id(),
		"transitioning": r.is_transitioning(),
		"lock_reasons": GameState.get_input_lock_reasons(),
		"dialogue_open": facade.call("is_dialogue_open"),
		"choice_open": facade.call("is_choice_open"),
		"puppy": GameState.puppy.to_dict(),
	}
	if r.get_world() != null:  # get_player() would create a player before the first swap
		var mover: Node = r.get_player().call("get_mover")
		snap["player_cell"] = mover.get("cell")
		snap["player_facing"] = mover.get("facing")
	if is_instance_valid(puppy) and puppy.is_inside_tree():
		snap["puppy_cell"] = puppy.call("get_mover").get("cell")
	return snap


## The overlay text for `snap`: scene_id, transitioning, player_cell, player_facing,
## lock_reasons, dialogue_open, choice_open, puppy (a PuppyState.to_dict()), puppy_cell. Every
## key is optional; a missing value shows as "-", no lock reasons as "none".
static func build_text(snap: Dictionary) -> String:
	var lines: PackedStringArray = []
	var scene_id: String = str(snap.get("scene_id", ""))
	lines.append("scene: %s%s" % [scene_id if not scene_id.is_empty() else NONE,
			" (transition)" if snap.get("transitioning", false) else ""])
	lines.append("player: %s facing %s" % [_cell_text(snap.get("player_cell")),
			facing_name(snap.get("player_facing", Vector2i.ZERO))])
	var reasons: PackedStringArray = PackedStringArray(snap.get("lock_reasons", PackedStringArray()))
	lines.append("locks: %s" % (", ".join(reasons) if not reasons.is_empty() else "none"))
	lines.append("dialogue: %s  choice: %s" % [_on_off(snap.get("dialogue_open", false)),
			_on_off(snap.get("choice_open", false))])
	var p: Dictionary = snap.get("puppy", {})
	lines.append("puppy: %s  %s / %s  %s" % [_or_none(p.get("name")), _or_none(p.get("breed_id")),
			_or_none(p.get("fur_id")), _or_none(p.get("temperament_id"))])
	var stats: Dictionary = p.get("stats", {})
	var parts: PackedStringArray = []
	for stat: String in PuppyState.STATS:
		parts.append("%s %s" % [stat, ("%.1f" % stats[stat]) if stats.has(stat) else NONE])
	lines.append("  " + "  ".join(parts.slice(0, 3)))
	lines.append("  " + "  ".join(parts.slice(3)) + "  health %s" % _or_none(p.get("health")))
	lines.append("  cell %s" % _cell_text(snap.get("puppy_cell")))
	return "\n".join(lines)


## "up" / "down" / "left" / "right", or "-" for anything else.
static func facing_name(dir: Variant) -> String:
	match dir:
		Vector2i.UP:
			return "up"
		Vector2i.DOWN:
			return "down"
		Vector2i.LEFT:
			return "left"
		Vector2i.RIGHT:
			return "right"
	return NONE


static func _cell_text(cell: Variant) -> String:
	return "(%d, %d)" % [cell.x, cell.y] if cell is Vector2i else NONE


static func _on_off(value: Variant) -> String:
	return "open" if value == true else "closed"


static func _or_none(value: Variant) -> String:
	var text: String = str(value) if value != null else ""
	return text if not text.is_empty() else NONE

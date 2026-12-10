## HomeGuide (home-actions T10, design 5.6): a small low-contrast checklist in the corner of the house, so a player who has not found the three
## preparation actions yet can see them: say hello to the puppy, breakfast, the leash. It says they can be done in ANY order, ticks each one from the
## `HomeProgress` flags (the same rules the front door uses) and shows "Ready: the front door" once nothing is missing.
## It only READS: no input, no flag write, no lock, no gate change; the interact cue and the door hints are untouched (AC-3). RefCounted logic lives in
## `lines_for` (static, testable); the node only shows the result.
##
## Visible only when ALL of these hold: the flow marked the game active (after the opening intro; cleared on a return to the title), the current scene
## is the house, no dialogue or choice menu is open, no input lock is held (a home action run, the pause menu, Credits, Settings, the opening and goal
## lines and scene fades all hold one), and the tree is not paused. No animation, no tween.
## Reference it as `const HomeGuide := preload("res://scripts/menus/home_guide.gd")` (D-017).
extends Node

const MenuStyle := preload("res://scripts/menus/menu_style.gd")
const HomeProgress := preload("res://scripts/menus/home_progress.gd")

const HOUSE_SCENE: String = "house"
## Below the dialogue UI (layer 10), so a panel always covers it.
const GUIDE_LAYER: int = 9
const MARGIN: Vector2 = Vector2(6.0, 4.0)
## Low contrast: the menu body color slightly transparent on a faint plum backing, so it reads on the wall and the floor without competing with the room.
const TEXT_COLOR: Color = Color(0.96, 0.94, 0.9, 0.82)
const BACKING_ALPHA: float = 0.5
const HEADER: String = "Before the walk (any order):"
const READY_LINE: String = "Ready: the front door"
const ITEM_TEXT: Dictionary = {
	HomeProgress.MEET: "Say hello to {puppy}",
	HomeProgress.FOOD: "Give {puppy} breakfast",
	HomeProgress.LEASH: "Get the leash",
}

var router: Node = null
var ui: Node = null

var _layer: CanvasLayer = null
var _label: Label = null
var _panel: PanelContainer = null
var _active: bool = false
var _shown_text: String = ""


## The lines of the checklist for `state` (GameState when null) and the puppy `name`: the header, one line per item in ORDER ("[x]" done, "[ ]" not),
## and the ready line when nothing is missing. Pure: reads flags only.
static func lines_for(puppy_name: String, state: Object = null) -> PackedStringArray:
	var out: PackedStringArray = [HEADER]
	var missing: Array[String] = HomeProgress.missing(state)
	for item: String in HomeProgress.ORDER:
		out.append("%s %s" % ["[ ]" if item in missing else "[x]", str(ITEM_TEXT[item]).replace("{puppy}", puppy_name)])
	if missing.is_empty():
		out.append(READY_LINE)
	return out


func _ready() -> void:
	name = "HomeGuide"
	process_mode = Node.PROCESS_MODE_ALWAYS  # so a paused tree hides it instead of leaving it up
	var made: Dictionary = MenuStyle.make_layer("GuideLayer")
	_layer = made["layer"]
	_layer.layer = GUIDE_LAYER
	_panel = PanelContainer.new()
	_panel.name = "Backing"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box: StyleBoxFlat = MenuStyle.panel_style()
	box.bg_color = Color(box.bg_color.r, box.bg_color.g, box.bg_color.b, BACKING_ALPHA)
	box.border_color = Color(box.border_color.r, box.border_color.g, box.border_color.b, 0.0)
	box.content_margin_left = 4.0
	box.content_margin_right = 4.0
	box.content_margin_top = 2.0
	box.content_margin_bottom = 2.0
	_panel.add_theme_stylebox_override("panel", box)
	_panel.position = MARGIN
	_panel.visible = false
	_label = Label.new()
	_label.name = "Checklist"
	MenuStyle.style_label(_label, TEXT_COLOR)
	_panel.add_child(_label)
	(made["root"] as Control).add_child(_panel)
	add_child(_layer)


## The flow turns the guide on after the opening intro and off on a return to the title.
func set_active(value: bool) -> void:
	_active = value
	_refresh()


func is_active() -> bool:
	return _active


## True while the checklist is on screen.
func is_showing() -> bool:
	return is_instance_valid(_panel) and _panel.visible


func get_text() -> String:
	return _label.text if is_instance_valid(_label) else ""


func _process(_delta: float) -> void:
	_refresh()


func _should_show() -> bool:
	if not _active or not is_inside_tree() or get_tree().paused:
		return false
	if GameState.get_flag("day1.walk_started", false) == true:
		return false  # the walk began (DayFlow): this is the pre-walk checklist, it never comes back after the outing
	if not is_instance_valid(router) or str(router.call("get_current_scene_id")) != HOUSE_SCENE:
		return false
	if is_instance_valid(ui) and (bool(ui.call("is_dialogue_open")) or bool(ui.call("is_choice_open"))):
		return false
	return GameState.get_input_lock_reasons().is_empty()


func _refresh() -> void:
	if not is_instance_valid(_label) or not is_instance_valid(_panel):
		return
	var show: bool = _should_show()
	if show:
		var puppy_name: String = str(GameState.puppy.name) if GameState.puppy != null else "your puppy"
		var text: String = "\n".join(lines_for(puppy_name))
		if text != _shown_text:
			_shown_text = text
			_label.text = text
	_panel.visible = show

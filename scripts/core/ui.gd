## UI autoload: the UI facade (foundation T11, DECISIONS D-025). One of the four autoloads (D-004).
## A stable API the dialogue lane upgrades; callers never touch the nodes behind it.
##
## API (all safe to call from any lane):
##  - `await say(speaker, text, id := "")`: queues one line on the bottom panel and returns when
##    THAT line is dismissed. Lines said while a dialogue is open join its queue, so
##    `await say(a); await say(b)` is one dialogue. The first line opens it:
##    push_input_lock("dialogue") (D-018), then Events.dialogue_started(id). `interact` or
##    `confirm` dismisses the current line. When the last queued line is dismissed (after its
##    awaiters ran, so they can queue more) the panel closes: pop the lock, then
##    Events.dialogue_ended(id). The id of a dialogue is the id of the line that opened it.
##  - `await say_lines(speaker, lines, id := "")`: queues all lines, returns after the last.
##  - `await choose(options, allow_cancel := false) -> int`: lists options and returns the
##    chosen 0-based index. `choice_1`..`choice_4` pick options 1-4 directly (a number with no
##    option is ignored), `move_up`/`move_down` move the cursor (wrapping), `confirm` or
##    `interact` picks the cursor's option. `cancel` returns -1 only when `allow_cancel`;
##    otherwise it is ignored and not consumed (a pause menu may use it). More than 4 options:
##    allowed, but only 1-4 have number keys; arrows reach every option. Empty options: warning,
##    returns -1 at once. A second choose() while one is open: warning, returns -1. Lock
##    "choice" while open. A choice takes input before an open dialogue line.
##  - `bubble(node, text, secs := 2.0)`: a speech bubble above `node` for `secs`. Non-blocking:
##    no lock, no input. It is a CHILD of `node` (z_index BUBBLE_Z, not relative), so it moves
##    with the node every frame, stays in world space under the camera, draws above y-sorted
##    actors, travels with the node across scene swaps, and is freed with the node (no errors).
##    A second bubble on the same node replaces the first. Keep bubble text short (one line).
##    NPC-initiated greetings use bubbles (spec 03 §7).
##  - `toast(text, secs := 2.0)`: a short message at the top of the screen. Non-blocking.
##  - `await play_dialogue(dialogue_id, speaker, lines, fallback_id := "", source := null)`:
##    what Interactable calls (the dialogue-lane SEAM). If `dialogue_id` is set and a handler is
##    registered with `set_dialogue_handler(callable)`, it runs
##    `await handler.call(dialogue_id, source)`; a `true` result means it ran the dialogue. Any
##    other result, no handler, or no dialogue_id: the placeholder `lines` play with say_lines()
##    (id = dialogue_id, else fallback_id). One handler at a time; the dialogue lane registers it.
##  - Queries: is_dialogue_open(), is_choice_open(), get_current_line(), get_dialogue_id(),
##    get_queue_size(), get_choice_options(), get_choice_cursor(), is_toast_visible(),
##    get_toast_text(), get_bubble(node), get_dialogue_box(), is_built().
##
## Input (play-breaking if wrong): the facade reads input EVENTS in `_input` (never polling),
## only while a dialogue or choice is open, and marks every event it uses as handled (echoes of
## its keys, from a held key, are consumed but do nothing). `_input` runs before GUI and before
## every node's `_unhandled_input`, whatever the tree order, so: a number key that picks a
## choice reaches no `_unhandled_input` anywhere; the press that dismisses the last line never
## reaches the player controller (which handles `interact` in `_unhandled_input`), so closing
## never re-triggers the Interactable; and the press that opens a dialogue has already passed
## `_input` when the controller emits, so it can't also advance it (the controller marks it
## handled too). Safety net: a dialogue or choice ignores (but consumes) advance/pick input in
## the process frame it opened.
##
## Lazy: nothing is created at boot. On first use it builds a CanvasLayer (layer UI_LAYER: above
## the world, below SceneRouter's fade at 100) holding the dialogue box
## (scenes/ui/dialogue_box.tscn, presentation only) and the toast. Bubbles live on their nodes.
## Leaving the tree pops any lock it holds. Pure logic is in DialogueQueue and ChoiceState
## (testable without rendering). Tests may `preload(...).new()` a fresh instance.
extends Node

const UiFont := preload("res://assets/ui/ui_font.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

const DIALOGUE_BOX_PATH: String = "res://scenes/ui/dialogue_box.tscn"
## Above the world (layer 0) and below SceneRouter.FADE_LAYER (100).
const UI_LAYER: int = 10
const LOCK_DIALOGUE: String = "dialogue"
const LOCK_CHOICE: String = "choice"
## Actions that dismiss the current line.
const ADVANCE_ACTIONS: Array[StringName] = [&"interact", &"confirm"]
## Every action the facade reads, in match order.
const INPUT_ACTIONS: Array[StringName] = [
	&"choice_1", &"choice_2", &"choice_3", &"choice_4",
	&"move_up", &"move_down", &"confirm", &"interact", &"cancel",
]
## Bubble bottom edge, relative to the node origin (a 16x32 actor's head top is at -24). The default, used for a
## node with no `Visual` child (art-pass-1 T16: a node that has one is placed by its own picture, see bubble_bottom_of).
const BUBBLE_BOTTOM: float = -27.0
## Gap between the top of an actor's picture and the bottom of its bubble (BUBBLE_BOTTOM is a 16x32 picture's -24 minus this).
const BUBBLE_GAP: float = 3.0
## Widest a bubble gets, margins included (art-pass-1 T16): longer text wraps to more lines, so a bubble stays well
## inside the 480 px view (Emma's 39-character greeting is 246 px on one line with Monogram 16, T15).
const BUBBLE_MAX_WIDTH: float = 176.0
## Widest the toast gets, margins included (art-pass-1 QA): the encounter's observe toast is one long line (up to
## about 820 px in Monogram 16 on a 480 px view), so it wraps inside the view.
const TOAST_MAX_WIDTH: float = 440.0
const BUBBLE_Z: int = 100
const BUBBLE_NAME: String = "UIBubble"
const PANEL_COLOR: Color = Color(0.16, 0.12, 0.2, 0.94)
const BORDER_COLOR: Color = Color(0.93, 0.86, 0.74, 1.0)
const TEXT_COLOR: Color = Color(0.96, 0.94, 0.9, 1.0)
const BUBBLE_COLOR: Color = Color(0.98, 0.96, 0.9, 1.0)
const BUBBLE_TEXT_COLOR: Color = Color(0.2, 0.16, 0.22, 1.0)
## UI text size (art-pass-1 T16, the Monogram 16 trial; was 10 with the engine's default font). Also the size of
## the dialogue box's labels (scenes/ui/dialogue_box.tscn, scripts/dialogue/dialogue_box.gd).
const FONT_SIZE: int = 16
## Shortest timer the bubble/toast accept (Timer needs a positive time).
const MIN_SECS: float = 0.01


## Pure line queue: lines in order, each with a unique token its say() waits for.
class DialogueQueue extends RefCounted:
	var _lines: Array[Dictionary] = []
	var _next_token: int = 1

	## Appends a line. Returns its token (unique per queue, increasing).
	func push(speaker: String, text: String, id: String = "") -> int:
		var token: int = _next_token
		_next_token += 1
		_lines.append({"speaker": speaker, "text": text, "id": id, "token": token})
		return token

	## The line on screen ({speaker, text, id, token}), or {} when empty.
	func current() -> Dictionary:
		return _lines[0].duplicate() if not _lines.is_empty() else {}

	## Removes and returns the current line, or {} when empty.
	func advance() -> Dictionary:
		return _lines.pop_front() if not _lines.is_empty() else {}

	func has(token: int) -> bool:
		for line: Dictionary in _lines:
			if line["token"] == token:
				return true
		return false

	func size() -> int:
		return _lines.size()

	func is_empty() -> bool:
		return _lines.is_empty()

	func clear() -> void:
		_lines.clear()


## Pure choice state: options, cursor, and the action -> result mapping.
class ChoiceState extends RefCounted:
	## apply() result: nothing chosen yet (the cursor may have moved).
	const PENDING: int = -2
	const CANCELLED: int = -1
	const NUMBER_ACTIONS: Array[StringName] = [&"choice_1", &"choice_2", &"choice_3", &"choice_4"]

	var options: PackedStringArray = PackedStringArray()
	var cursor: int = 0
	var allow_cancel: bool = false

	func _init(choice_options: PackedStringArray = PackedStringArray(), cancel_allowed: bool = false) -> void:
		options = choice_options.duplicate()
		allow_cancel = cancel_allowed

	## The option index a number action picks (choice_1 -> 0), or -1 if it isn't a number
	## action or that option doesn't exist.
	static func number_index(action: StringName, option_count: int) -> int:
		var i: int = NUMBER_ACTIONS.find(action)
		return i if i >= 0 and i < option_count else -1

	## The cursor after moving by `delta` (wraps around). 0 when there are no options.
	static func move_cursor(at: int, delta: int, option_count: int) -> int:
		return posmod(at + delta, option_count) if option_count > 0 else 0

	## True if the facade consumes `action` while this choice is open.
	func handles(action: StringName) -> bool:
		if action == &"cancel":
			return allow_cancel
		return action in NUMBER_ACTIONS or action in [&"move_up", &"move_down", &"confirm", &"interact"]

	## Applies one action: the chosen index, CANCELLED, or PENDING.
	func apply(action: StringName) -> int:
		if action in NUMBER_ACTIONS:
			var picked: int = number_index(action, options.size())
			return picked if picked >= 0 else PENDING
		if action == &"move_up":
			cursor = move_cursor(cursor, -1, options.size())
		elif action == &"move_down":
			cursor = move_cursor(cursor, 1, options.size())
		elif action == &"confirm" or action == &"interact":
			return cursor
		elif action == &"cancel" and allow_cancel:
			return CANCELLED
		return PENDING


## A line was dismissed (its say() returns). Internal; listen to Events for dialogue state.
signal line_dismissed(token: int)
## The open choice closed with `index` (-1 = cancelled). Internal; choose() returns it.
signal choice_closed(index: int)

## The PD-1 trial's dialogue placement (art-pass-1 T19, docs/lanes/art.md): while true (the current scene has a camera
## `zoom` above 1, set from the router's registry on every scene change), a dialogue opened through play_dialogue
## whose target stands in the lower half of the view is shown at the TOP of the screen. Default false: bottom, as before.
var top_anchor_enabled: bool = false

## How many play_dialogue calls hold the box at the top right now, and which "generation" of holds is current: a hold from
## before a reset (a scene change, leaving the tree) is stale and its release does nothing, so overlapping calls can never
## leave the box stuck at the top or pull it down under a dialogue that still needs it.
var _top_holders: int = 0
var _top_generation: int = 0
var _queue: DialogueQueue = DialogueQueue.new()
var _dialogue_open: bool = false
var _dialogue_id: String = ""
var _dialogue_frame: int = -1
var _choice: ChoiceState = null
var _choice_frame: int = -1
var _dialogue_handler: Callable = Callable()
var _layer: CanvasLayer = null
var _box: Control = null  # dialogue_box.gd
var _toast: PanelContainer = null
var _toast_label: Label = null
var _toast_timer: Timer = null
var _bubbles: Dictionary = {}  # node instance id -> bubble Control (a child of that node)


func _enter_tree() -> void:
	if not Events.scene_changed.is_connected(_on_scene_changed):
		Events.scene_changed.connect(_on_scene_changed)


## The switch follows the zoom the game's router (the SceneRouter autoload) gives the scene just entered. A dialogue
## that is already open at the top when the switch goes off goes back to the bottom at once.
func _on_scene_changed(scene_id: String) -> void:
	top_anchor_enabled = SceneRouter.get_scene_zoom(scene_id) > 1
	if not top_anchor_enabled:
		_reset_top_placement()


## True when a dialogue about a target `target_y` px from the top of a view `view_height` px tall belongs at the top of the
## screen: the switch is on and the target is in the lower half of the view (the bottom panel would cover it).
static func dialogue_anchors_top(enabled: bool, target_y: float, view_height: float) -> bool:
	return enabled and view_height > 0.0 and target_y > view_height * 0.5


func _exit_tree() -> void:
	if Events.scene_changed.is_connected(_on_scene_changed):
		Events.scene_changed.disconnect(_on_scene_changed)
	_reset_top_placement()  # a box left at the top would stay there when the UI comes back
	# Never leave the player locked behind a UI that is gone.
	if _dialogue_open:
		_dialogue_open = false
		_queue.clear()
		GameState.pop_input_lock(LOCK_DIALOGUE)
	if _choice != null:
		_choice = null
		GameState.pop_input_lock(LOCK_CHOICE)


func _input(event: InputEvent) -> void:
	if not _dialogue_open and _choice == null:
		return
	var action: StringName = action_for_event(event, true)
	if action == &"":
		return
	# A key echo (held key) of an action the UI owns is consumed but does nothing.
	var used: bool = wants_action(action) if event.is_echo() else handle_action(action)
	if used:
		get_viewport().set_input_as_handled()


## The first of INPUT_ACTIONS that `event` presses, or &"". Echoes only with `allow_echo`.
static func action_for_event(event: InputEvent, allow_echo: bool = false) -> StringName:
	for action: StringName in INPUT_ACTIONS:
		if event.is_action_pressed(action, allow_echo):
			return action
	return &""


## True if the facade consumes `action` now (an open choice's keys, else an open dialogue's
## advance keys).
func wants_action(action: StringName) -> bool:
	if _choice != null:
		return _choice.handles(action)
	return _dialogue_open and action in ADVANCE_ACTIONS


## Applies one input action to the open choice, else the open dialogue. Returns true if the
## facade used (consumed) it. _input calls it; tests may call it directly.
func handle_action(action: StringName) -> bool:
	if not wants_action(action):
		return false
	var frame: int = Engine.get_process_frames()
	if _choice != null:
		if frame == _choice_frame:
			return true  # the press that opened it
		var result: int = _choice.apply(action)
		if result == ChoiceState.PENDING:
			_box.call("set_cursor", _choice.cursor)
		else:
			_finish_choice(result)
		return true
	if frame != _dialogue_frame:
		advance()
	return true


# --- Dialogue ---

## Queues one line and returns when it is dismissed (see the header).
func say(speaker: String, text: String, id: String = "") -> void:
	var token: int = _queue_line(speaker, text, id)
	await _wait_line(token)


## Queues every line of `lines` and returns when the last is dismissed.
func say_lines(speaker: String, lines: PackedStringArray, id: String = "") -> void:
	if lines.is_empty():
		push_warning("UI.say_lines: no lines to say")
		return
	var last: int = -1
	for text: String in lines:
		last = _queue_line(speaker, text, id)
	await _wait_line(last)


## Dismisses the current line, as interact/confirm do. Returns false if no dialogue is open.
func advance() -> bool:
	if not _dialogue_open or _queue.is_empty():
		return false
	var line: Dictionary = _queue.advance()
	line_dismissed.emit(line["token"])  # awaiters resume now and may queue more lines
	if not _dialogue_open:
		return true
	if _queue.is_empty():
		_close_dialogue()
	else:
		_show_current_line()
	return true


## The dialogue-lane seam (see the header). Interactable calls this.
func play_dialogue(dialogue_id: String, speaker: String, lines: PackedStringArray,
		fallback_id: String = "", source: Node = null) -> void:
	var hold: int = _place_dialogue(source)
	if not dialogue_id.is_empty() and _dialogue_handler.is_valid():
		var handled: Variant = await _dialogue_handler.call(dialogue_id, source)
		if handled is bool and handled:
			_release_top(hold)
			return
	await say_lines(speaker, lines, dialogue_id if not dialogue_id.is_empty() else fallback_id)
	_release_top(hold)


## Where the screen y of `source` (an Interactable with cells, or a Node2D) is, in view pixels, or -1 when unknown.
func _target_screen_y(source: Node) -> float:
	var world_pos: Variant = null
	if source != null and source.has_method("get_cells"):
		var cells: Array = source.call("get_cells")
		if not cells.is_empty():
			world_pos = WorldGrid.cell_to_world(cells[0])
	elif source is Node2D:
		world_pos = (source as Node2D).global_position
	var vp: Viewport = get_viewport()
	if world_pos == null or vp == null:
		return -1.0
	return (vp.get_canvas_transform() * (world_pos as Vector2)).y


## Puts the dialogue box at the top for a dialogue about `source` when the PD-1 trial rule says so (the switch is on and the
## target is in the lower half of the view). Returns the hold to give back to `_release_top` when the dialogue ends: the
## generation of this hold, or -1 when this dialogue did not ask for the top (it then neither moves nor frees the box).
## Builds nothing while the switch is off.
func _place_dialogue(source: Node) -> int:
	if not top_anchor_enabled:
		return -1
	var vp: Viewport = get_viewport()
	if vp == null or not dialogue_anchors_top(true, _target_screen_y(source), vp.get_visible_rect().size.y):
		return -1
	_ensure_built()
	if not _box.has_method("set_top_anchored"):
		return -1
	_box.call("set_top_anchored", true)
	_top_holders += 1
	return _top_generation


## Gives back one hold. The box returns to the bottom when the last hold of the current generation is given back; a stale
## hold (from before a reset) and a -1 do nothing.
func _release_top(hold: int) -> void:
	if hold < 0 or hold != _top_generation:
		return
	_top_holders = maxi(_top_holders - 1, 0)
	if _top_holders == 0:
		_reset_top_placement()


## The box to the bottom now, every outstanding hold stale.
func _reset_top_placement() -> void:
	if _top_holders == 0 and not (is_instance_valid(_box) and _box.has_method("is_top_anchored") and _box.call("is_top_anchored")):
		return
	_top_holders = 0
	_top_generation += 1
	if is_instance_valid(_box) and _box.has_method("set_top_anchored"):
		_box.call("set_top_anchored", false)


## Registers the dialogue lane's handler: func(dialogue_id: String, source: Node) -> bool
## (may be a coroutine). Replaces any previous one.
func set_dialogue_handler(handler: Callable) -> void:
	_dialogue_handler = handler


func clear_dialogue_handler() -> void:
	_dialogue_handler = Callable()


func has_dialogue_handler() -> bool:
	return _dialogue_handler.is_valid()


# --- Choice ---

## Lists `options` and returns the chosen index, or -1 (see the header).
func choose(options: PackedStringArray, allow_cancel: bool = false) -> int:
	if options.is_empty():
		push_warning("UI.choose: no options; returning -1")
		return -1
	if _choice != null:
		push_warning("UI.choose: a choice is already open; returning -1")
		return -1
	_ensure_built()
	_choice = ChoiceState.new(options, allow_cancel)
	_choice_frame = Engine.get_process_frames()
	GameState.push_input_lock(LOCK_CHOICE)
	_box.call("show_choices", options, _choice.cursor)
	var index: int = await choice_closed
	return index


# --- Bubbles and toasts ---

## The bubble's bottom edge above `node`, relative to its origin: BUBBLE_GAP above the top of its `Visual` picture
## (the art lane's actor node, its `anchor` is the picture's top-left at rest) so a 16x16 dog's bubble sits just above its
## head and a 16x32 person's stays at -27 as before; BUBBLE_BOTTOM for a node with no `Visual`.
static func bubble_bottom_of(node: Node) -> float:
	var visual: Node = node.get_node_or_null("Visual") if node != null else null
	if visual != null:
		var anchor: Variant = visual.get("anchor")
		if anchor is Vector2i:
			return float((anchor as Vector2i).y) - BUBBLE_GAP
	return BUBBLE_BOTTOM


## Shows `text` in a bubble above `node` for `secs` (see the header). Non-blocking.
func bubble(node: Node2D, text: String, secs: float = 2.0) -> void:
	if node == null or not is_instance_valid(node):
		push_warning("UI.bubble: needs a valid Node2D")
		return
	_prune_bubbles()
	var old: Control = get_bubble(node)
	if old != null:
		node.remove_child(old)
		old.queue_free()
	var b: PanelContainer = _make_panel(BUBBLE_COLOR, BUBBLE_TEXT_COLOR, text, BUBBLE_MAX_WIDTH)
	b.name = BUBBLE_NAME
	b.z_as_relative = false
	b.z_index = BUBBLE_Z
	var timer := Timer.new()
	timer.one_shot = true
	timer.wait_time = maxf(secs, MIN_SECS)
	timer.autostart = true
	timer.timeout.connect(b.queue_free)
	b.add_child(timer)
	node.add_child(b)
	# Measured after it is in the tree, where the label's wrapped height and the panel margins are final.
	var size: Vector2 = b.get_combined_minimum_size()
	b.size = size
	b.position = Vector2(-size.x * 0.5, bubble_bottom_of(node) - size.y).round()
	_bubbles[node.get_instance_id()] = b


## The bubble currently shown on `node`, or null.
func get_bubble(node: Node2D) -> Control:
	var b: Variant = _bubbles.get(node.get_instance_id())
	if b == null or not is_instance_valid(b) or (b as Node).is_queued_for_deletion() \
			or (b as Node).get_parent() != node:
		return null
	return b


## Shows `text` at the top of the screen for `secs`. Non-blocking. Replaces any toast.
func toast(text: String, secs: float = 2.0) -> void:
	_ensure_built()
	_toast_label.text = text
	_fit_label(_toast_label, text, TOAST_MAX_WIDTH - 10.0)  # 10 = the panel's side margins
	var size: Vector2 = _toast.get_combined_minimum_size()
	_toast.offset_left = -roundf(size.x * 0.5)
	_toast.offset_right = _toast.offset_left + size.x
	_toast.offset_bottom = _toast.offset_top + size.y
	_toast.visible = true
	_toast_timer.start(maxf(secs, MIN_SECS))


# --- Queries ---

func is_dialogue_open() -> bool:
	return _dialogue_open


func is_choice_open() -> bool:
	return _choice != null


## The line on screen: {speaker, text, id}, or {} when no dialogue is open.
func get_current_line() -> Dictionary:
	if not _dialogue_open or _queue.is_empty():
		return {}
	var line: Dictionary = _queue.current()
	line.erase("token")
	return line


## The id of the open dialogue, or "".
func get_dialogue_id() -> String:
	return _dialogue_id


## Lines waiting, including the one on screen.
func get_queue_size() -> int:
	return _queue.size()


func get_choice_options() -> PackedStringArray:
	return _choice.options.duplicate() if _choice != null else PackedStringArray()


## The highlighted option, or -1 when no choice is open.
func get_choice_cursor() -> int:
	return _choice.cursor if _choice != null else -1


func is_toast_visible() -> bool:
	return is_instance_valid(_toast) and _toast.visible


func get_toast_text() -> String:
	return _toast_label.text if is_toast_visible() else ""


## The dialogue box view (dialogue_box.gd), or null before first use.
func get_dialogue_box() -> Control:
	return _box if is_instance_valid(_box) else null


## True once the CanvasLayer exists (first say/choose/toast).
func is_built() -> bool:
	return is_instance_valid(_layer)


# --- Internals ---

func _queue_line(speaker: String, text: String, id: String) -> int:
	var token: int = _queue.push(speaker, text, id)
	if not _dialogue_open:
		_open_dialogue(id)
	return token


func _wait_line(token: int) -> void:
	while _queue.has(token):
		await line_dismissed


func _open_dialogue(id: String) -> void:
	_ensure_built()
	_dialogue_open = true
	_dialogue_id = id
	_dialogue_frame = Engine.get_process_frames()
	GameState.push_input_lock(LOCK_DIALOGUE)
	_show_current_line()
	Events.dialogue_started.emit(id)


func _show_current_line() -> void:
	var line: Dictionary = _queue.current()
	_box.call("show_line", line["speaker"], line["text"])


func _close_dialogue() -> void:
	var id: String = _dialogue_id
	_dialogue_open = false
	_dialogue_id = ""
	_box.call("hide_line")
	GameState.pop_input_lock(LOCK_DIALOGUE)  # before the signal, so a listener may reopen
	Events.dialogue_ended.emit(id)


func _finish_choice(index: int) -> void:
	_choice = null
	_box.call("hide_choices")
	GameState.pop_input_lock(LOCK_CHOICE)
	choice_closed.emit(index)


func _ensure_built() -> void:
	if is_instance_valid(_layer):
		return
	_layer = CanvasLayer.new()
	_layer.name = "UILayer"
	_layer.layer = UI_LAYER
	add_child(_layer)
	_box = (load(DIALOGUE_BOX_PATH) as PackedScene).instantiate() as Control
	var font_theme: Theme = UiFont.theme()  # Monogram (T16); null before the import step, then the default font stays
	if font_theme != null:
		_box.theme = font_theme
	_layer.add_child(_box)
	_toast = _make_panel(PANEL_COLOR, TEXT_COLOR, "")
	_toast.name = "Toast"
	_toast.visible = false
	_toast.anchor_left = 0.5
	_toast.anchor_right = 0.5
	_toast.offset_top = 6.0
	_toast_label = _toast.get_child(0) as Label
	_layer.add_child(_toast)
	_toast_timer = Timer.new()
	_toast_timer.name = "ToastTimer"
	_toast_timer.one_shot = true
	_toast_timer.timeout.connect(func() -> void: _toast.visible = false)
	_layer.add_child(_toast_timer)


## A PanelContainer with a 1 px bordered rounded StyleBoxFlat and one Label child.
## `max_width` > 0 wraps the text so the whole panel is at most that wide (a bubble; the toast has no limit).
func _make_panel(bg: Color, fg: Color, text: String, max_width: float = 0.0) -> PanelContainer:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = BORDER_COLOR if bg == PANEL_COLOR else BUBBLE_TEXT_COLOR
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	style.anti_aliasing = false
	style.content_margin_left = 5
	style.content_margin_right = 5
	style.content_margin_top = 1
	style.content_margin_bottom = 2
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", style)
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var font: Font = UiFont.font()
	if font != null:
		# A font override on the label itself, not a theme on the panel: a bubble is measured before it enters
		# the tree, and an inherited theme is not seen until then (it would be sized with the engine's default font).
		label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", FONT_SIZE)
	label.add_theme_color_override("font_color", fg)
	if max_width > 0.0:
		_fit_label(label, text, max_width - style.content_margin_left - style.content_margin_right)
	# Outside the tree a Label does not refresh its theme cache when an override is set, so its minimum size
	# (read right after, to place a bubble) would still be the default font's. Refresh it by hand.
	label.notification(Control.NOTIFICATION_THEME_CHANGED)
	panel.add_child(label)
	panel.notification(Control.NOTIFICATION_THEME_CHANGED)  # the same for the panel's stylebox margins
	return panel


## Wraps `label` to `inner` px when `text` is wider than that (it needs the UI font to measure), else puts it back on one
## line (a toast label is reused for every message).
func _fit_label(label: Label, text: String, inner: float) -> void:
	var font: Font = UiFont.font()
	if font != null and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x > inner:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x = inner
		label.size.x = inner
	else:
		label.autowrap_mode = TextServer.AUTOWRAP_OFF
		label.custom_minimum_size.x = 0.0


func _prune_bubbles() -> void:
	for id: int in _bubbles.keys():
		if not is_instance_valid(_bubbles[id]):
			_bubbles.erase(id)

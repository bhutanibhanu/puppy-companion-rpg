## Dialogue director (design dialogue-m1 §5, DECISIONS D-030): the presenter that plays a
## DialogueRunner's walk through the UI facade, on the dialogue-lane seam (ui.gd
## `set_dialogue_handler` / `play_dialogue`). A thin Node: the walk, conditions and effects live
## in DialogueRunner / DialogueRules. Reference it as
## `const DialogueDirector := preload("res://scripts/dialogue/dialogue_director.gd")` (D-017).
##
## Injectable before `_enter_tree` (all optional):
##   ui     the UI facade (a ui.gd instance). null = the `UI` autoload, resolved on enter.
##   db     a DialogueDB. null = DialogueDB.load_default(), loaded lazily on first get_db()
##          (the first handle()), so boot never reads dialogue files. The DB push_errors its own
##          load errors (D-027).
##   state  the state the runner reads and writes (see dialogue_runner.gd). null = GameState.
##
## Handler registration: `_enter_tree` calls `ui.set_dialogue_handler(handle)` and records its
## own instance id in the ui's meta HANDLER_META. ui.gd has no getter for the current handler,
## so that meta is how `_exit_tree` knows the handler is still its own: it clears the handler
## (and the meta) only when the meta still holds its id. A director registered later on the same
## ui overwrites the meta, so an older director leaving never clears the newer one's handler.
##
## API:
##   await handle(dialogue_id, source) -> bool   The handler. While a conversation runs: warning,
##       returns true, nothing else (no second conversation). An id the DB lacks (or no valid
##       ui): returns false at once without touching the UI, so play_dialogue plays its
##       placeholder lines. Otherwise runs the whole conversation and returns true when it ends
##       (finished, cancelled or interrupted). `source` is unused for now (an extension point).
##   is_running() -> bool, get_db().
##
## Presentation (design §5 "Presentation detail"). The conversation is ONE UI dialogue: one
## Events.dialogue_started / dialogue_ended pair (id = dialogue_id, every line is said with it),
## and the "dialogue" lock is never dropped mid-talk. ui.gd closes the dialogue right after the
## awaiters of the last queued line ran, so the next line must be queued in that same call stack.
## Hence every line is queued with an un-awaited say() wrapped in a small lambda that, when the
## line is dismissed, marks its state dict done and emits `_line_done`; the presenter coroutine
## awaits `_line_done` and so resumes synchronously inside ui.advance() and queues what comes next
## before the UI checks its queue. (No frame polling: a frame's delay would close the dialogue.)
##   - Line node, panels t1..tn: each panel is shown and waited for in turn. When tn is dismissed
##     the runner advances (so the next node's effects apply only after the player read the line)
##     and the next node's first line is queued at once.
##   - Choice node: its panels except the last are shown and waited for. The prompt (its last
##     panel; for a node with no text, the line on screen before it) is queued and HELD (not
##     waited for), then `ui.choose(options, cancel_allowed)` opens the menu over it (a choice
##     takes input before the line). After a pick (runner.choose) or a cancel (runner.cancel),
##     the next line is queued first and only then the prompt is dismissed with ui.advance().
##     If the next node is again a choice with no text, the prompt simply stays. When the walk
##     ends, ui.advance() dismisses the prompt and the dialogue closes.
##     A line node followed by a text-less choice node: its last panel was already dismissed,
##     so the same speaker and text are queued again in that call stack (the box shows the same
##     line without a gap) and held as the prompt. A text-less choice with no line before it
##     opens the menu alone.
##   - choose() returning -1 when the node has no cancel_next (not normally reachable) ends the
##     conversation.
##   - When the walk ends on a dismissed line, the UI closes the dialogue right after the
##     presenter returns from that call stack, so the presenter waits one process frame first:
##     handle() returns with the dialogue closed and no lock held.
##
## Interruption: every resume checks a conversation serial, so stale resumes do nothing.
##   - The ui leaves the tree (or is freed) mid-conversation: the conversation ends at once
##     (handle returns true) without touching the ui; the UI pops its own locks on exit.
##   - The director leaves the tree (or is freed) mid-conversation: it closes what it opened on a
##     live ui (its open menu via `handle_action(&"choice_1")`, whose pick is ignored, then its
##     queued lines via ui.advance()), so no lock stays held, and handle returns true. If the
##     menu opened in that same process frame, the UI's same-frame guard keeps it open and the
##     player closes it (nothing applies).
##   - The player cancels a menu that allows it: the runner follows cancel_next (often the end).
##   Effects already applied stay applied; nothing more applies after an interruption. A later
##   handle() starts cleanly.
extends Node

const DialogueDB := preload("res://scripts/dialogue/dialogue_db.gd")
const DialogueRunner := preload("res://scripts/dialogue/dialogue_runner.gd")
const UIScript := preload("res://scripts/core/ui.gd")

## Meta key on the ui holding the instance id of the director whose handler is registered.
const HANDLER_META: StringName = &"dialogue_director"

## Emitted when one of this director's queued lines is dismissed. Internal.
signal _line_done
## Emitted when the running conversation ends (finished or interrupted). Internal.
signal _ended

var ui: Node = null
var db: DialogueDB = null
var state: Object = null

var _running: bool = false
## Bumped on every start and end, so resumes from an older conversation do nothing.
var _conv: int = 0
var _runner: DialogueRunner = null
var _active_ui: UIScript = null
var _dialogue_id: String = ""
## State dicts ({"done": bool}) of the lines this conversation queued.
var _lines: Array[Dictionary] = []
var _choice_open: bool = false


func _enter_tree() -> void:
	if ui == null:
		ui = UI
	var u: UIScript = _ui()
	if u == null:
		push_warning("DialogueDirector: no valid ui; handler not registered")
		return
	u.set_dialogue_handler(handle)
	u.set_meta(HANDLER_META, get_instance_id())
	if not u.tree_exiting.is_connected(_on_ui_exiting):
		u.tree_exiting.connect(_on_ui_exiting)


func _exit_tree() -> void:
	_abort(true)
	var u: UIScript = _ui()
	if u == null:
		return
	if u.tree_exiting.is_connected(_on_ui_exiting):
		u.tree_exiting.disconnect(_on_ui_exiting)
	if u.get_meta(HANDLER_META, 0) == get_instance_id():
		u.clear_dialogue_handler()
		u.remove_meta(HANDLER_META)


func _notification(what: int) -> void:
	# Script PREDELETE runs before the node leaves the tree (and also when freed out of it):
	# end the conversation here so a waiting handle() returns while this instance still exists.
	if what == NOTIFICATION_PREDELETE:
		_abort(true)


## The dialogue-lane handler (see the header). A coroutine.
func handle(dialogue_id: String, _source: Node = null) -> bool:
	if _running:
		push_warning("DialogueDirector: '%s' requested while '%s' is running; ignored" % [
			dialogue_id, _dialogue_id])
		return true
	var the_db: DialogueDB = get_db()
	if the_db == null or not the_db.has(dialogue_id):
		return false
	var u: UIScript = _ui()
	if u == null:
		return false
	var runner: DialogueRunner = DialogueRunner.new(the_db, state)
	if not runner.start(dialogue_id):
		return false
	_conv += 1
	var conv: int = _conv
	_running = true
	_runner = runner
	_active_ui = u
	_dialogue_id = dialogue_id
	_lines.clear()
	_choice_open = false
	_present(conv)
	if _running and conv == _conv:
		await _ended
	return true


func is_running() -> bool:
	return _running


## The dialogue DB (loads the default one on first call when none was injected).
func get_db() -> DialogueDB:
	if db == null:
		db = DialogueDB.load_default()
	return db


# --- Presentation ---

func _present(conv: int) -> void:
	var u: UIScript = _active_ui
	var id: String = _dialogue_id
	var held: Dictionary = {}  # the prompt line kept on screen while a menu is open
	var last: Dictionary = {}  # {"speaker", "text"} of the last line shown
	while _alive(conv) and not _runner.is_finished():
		var view: Dictionary = _runner.current()
		var speaker: String = view["speaker"]
		var panels: PackedStringArray = view["text"]
		var is_choice: bool = _runner.is_choice()
		var waited: int = panels.size() - 1 if is_choice else panels.size()
		for i: int in maxi(waited, 0):
			var st: Dictionary = _show(u, speaker, panels[i], id, conv, held)
			held = {}
			last = {"speaker": speaker, "text": panels[i]}
			await _wait(st, conv)
			if not _alive(conv):
				return
		if not is_choice:
			_runner.advance()
			continue
		if not panels.is_empty():
			last = {"speaker": speaker, "text": panels[panels.size() - 1]}
			held = _show(u, speaker, last["text"], id, conv, held)
		elif held.is_empty() and not last.is_empty():
			held = _show(u, last["speaker"], last["text"], id, conv, {})
		var options: PackedStringArray = []
		for choice: Dictionary in view["choices"]:
			options.append(choice["text"])
		_choice_open = true
		var picked: int = await u.choose(options, view["cancel_allowed"])
		if not _alive(conv):
			return
		_choice_open = false
		var moved: bool = _runner.choose(picked) if picked >= 0 else _runner.cancel()
		if not moved:
			break
	if not _alive(conv):
		return
	_release(u, held)
	# Ended inside the dismissal of the last line: the UI closes right after this call stack.
	if is_inside_tree() and is_instance_valid(u) and u.is_dialogue_open() \
			and u.get_dialogue_id() == id and u.get_queue_size() == 0:
		await get_tree().process_frame
		if not _alive(conv):
			return
	_finish(conv)


## Queues a line, then dismisses `held` (so the dialogue never empties). Returns the line's state.
func _show(u: UIScript, speaker: String, text: String, id: String, conv: int,
		held: Dictionary) -> Dictionary:
	var st: Dictionary = {"done": false}
	_lines.append(st)
	var run := func() -> void:
		await u.say(speaker, text, id)
		st["done"] = true
		if conv == _conv:
			_line_done.emit()
	run.call()
	_release(u, held)
	return st


## Dismisses a held line that is still on screen.
func _release(u: UIScript, held: Dictionary) -> void:
	if not held.is_empty() and not held["done"] and is_instance_valid(u):
		u.advance()


## Waits until the line `st` is dismissed (or the conversation ends).
func _wait(st: Dictionary, conv: int) -> void:
	while not st["done"] and _alive(conv):
		await _line_done


func _alive(conv: int) -> bool:
	return _running and conv == _conv


func _finish(conv: int) -> void:
	if not _alive(conv):
		return
	_end()


## Ends a running conversation early. With `touch_ui`, closes the menu and lines it opened on a
## ui that is still in the tree.
func _abort(touch_ui: bool) -> void:
	if not _running:
		return
	var u: UIScript = _active_ui
	var id: String = _dialogue_id
	var choice_open: bool = _choice_open
	var lines: Array[Dictionary] = _lines.duplicate()
	_conv += 1  # every resume from here on is stale
	if touch_ui and is_instance_valid(u) and u.is_inside_tree():
		if choice_open and u.is_choice_open():
			u.handle_action(&"choice_1")
		for st: Dictionary in lines:
			if not st["done"] and u.is_dialogue_open() and u.get_dialogue_id() == id \
					and u.get_queue_size() > 0:
				u.advance()
	_end()


func _end() -> void:
	_conv += 1
	_running = false
	_runner = null
	_active_ui = null
	_lines.clear()
	_choice_open = false
	_ended.emit()


func _on_ui_exiting() -> void:
	if _running and _active_ui == _ui():
		_abort(false)


func _ui() -> UIScript:
	if ui == null or not is_instance_valid(ui):
		return null
	return ui as UIScript

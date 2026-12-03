## Emma's talk presenter (encounter-emma-cooper T10; design §3, §5.1, §6.4; DECISIONS D-027, D-030).
## Loads the encounter's dialogue data (data/encounters/emma_cooper/dialogue.json) with the
## dialogue lane's DialogueDB and plays one dialogue of it through the UI facade, the way the
## dialogue lane's DialogueDirector does, but on demand and with the visited node ids as the
## result. A RefCounted, not an autoload (D-004). Reference it as
## `const EncounterTalk := preload("res://scripts/encounter/encounter_talk.gd")` (D-017).
##
## API (both static):
##   load_default_db(rules = null) -> DialogueDB   Loads DEFAULT_PATH with DialogueDB.load_files.
##       Never crashes: a missing or broken file or dialogue is push_error'ed by the DB and kept
##       in db.get_errors(); the other dialogues still load. `rules` is passed on (null = fresh).
##   await play(ui, db, dialogue_id, state = null) -> Array[String]   A coroutine. Walks a
##       DialogueRunner over `db` from `dialogue_id` and presents it on `ui` (a ui.gd instance):
##       `ui.say(speaker, text, dialogue_id)` for every line panel and `ui.choose(options,
##       cancel_allowed)` for every menu. Returns the visited node ids in order
##       (runner.get_trail()), so the caller reads a decision from the LAST id (decide_decline,
##       decide_watch, decide_greet, watch_here, goodbye). `state` supplies {puppy} and {player}
##       (null = the GameState autoload; tests pass a fresh game_state.gd instance). An unknown
##       dialogue id, a null db or an invalid ui: push_warning and returns [], never crashes.
##
## Nothing is written to GameState: this presenter sets no flag and applies no effect itself, and
## the shipped file has no `effects` at all (stat changes happen in code at resolution, §6.4).
## There is no word filter on the text.
##
## Presentation (mirrors DialogueDirector._present, so the box behaves the same):
##   - The conversation is ONE UI dialogue (every line is said with `dialogue_id`). ui.gd closes
##     the dialogue right after the awaiters of the last queued line ran, so each next line is
##     queued in that same call stack: lines are queued un-awaited by a small lambda that marks a
##     state dict done and emits `_line_done`, and the presenter resumes synchronously from it.
##   - Line node, panels t1..tn: each panel is shown and waited for in turn, then the runner
##     advances.
##   - Choice node: every panel but the last is shown and waited for. The last panel is the
##     prompt: queued and HELD (not waited for) while `ui.choose` is open over it. A node with no
##     text keeps the line on screen before it. After a pick (runner.choose) or a cancel (-1,
##     runner.cancel, only when the node declares `cancel_next`), the next line is queued first and
##     only then the prompt is dismissed. A -1 on a node without `cancel_next` ends the talk.
##   - When the walk ends on a dismissed line, play waits one process frame so it returns with the
##     UI dialogue closed and no lock held.
## If the ui leaves the tree mid-talk, the talk ends at once, without touching the ui (the UI pops
## its own locks on exit) and `play` returns the trail so far.
extends RefCounted

const Self := preload("res://scripts/encounter/encounter_talk.gd")
const DialogueDB := preload("res://scripts/dialogue/dialogue_db.gd")
const DialogueRules := preload("res://scripts/dialogue/dialogue_rules.gd")
const DialogueRunner := preload("res://scripts/dialogue/dialogue_runner.gd")
const UIScript := preload("res://scripts/core/ui.gd")

const DEFAULT_PATH: String = "res://data/encounters/emma_cooper/dialogue.json"
## Most closing presses an abort makes on the UI (a conversation has a handful of lines).
const ABORT_CLOSE_TRIES: int = 16


## Loads the shipped encounter dialogue (see the header).
static func load_default_db(rules: DialogueRules = null) -> DialogueDB:
	return DialogueDB.load_files(PackedStringArray([DEFAULT_PATH]), rules)


## Plays `dialogue_id` on `ui` and returns the visited node ids (see the header). A coroutine.
static func play(ui: Node, db: DialogueDB, dialogue_id: String, state: Object = null,
		holder: Dictionary = {}) -> Array[String]:
	var none: Array[String] = []
	var u: UIScript = ui as UIScript if ui != null and is_instance_valid(ui) else null
	if u == null:
		push_warning("EncounterTalk.play: no valid ui for '%s'" % dialogue_id)
		return none
	if db == null or not db.has(dialogue_id):
		push_warning("EncounterTalk.play: unknown dialogue '%s'" % dialogue_id)
		return none
	var runner: DialogueRunner = DialogueRunner.new(db, state)
	if not runner.start(dialogue_id):
		push_warning("EncounterTalk.play: could not start '%s'" % dialogue_id)
		return none
	var session: Session = Session.new()
	holder["session"] = session
	var trail: Array[String] = await session.run(u, runner, dialogue_id)
	holder.erase("session")
	return trail


## Presses through what an aborted talk left open on `u`. It acts ONLY on what `session` itself put on the
## UI, never on a conversation that opened after it:
##   - an open menu is the session's own while its `choose` call is still pending (the UI shows one menu at a
##     time, so no later menu can be open before that one closed);
##   - a line is the session's own while one of its queued lines is not dismissed yet (the UI queue is
##     first in, first out, so a later conversation's lines wait behind them).
## As soon as neither holds it stops, so it can never dismiss, confirm or pick anything of a newer talk. It
## starts synchronously (the usual case closes everything inside the teardown call); a press the UI ignores
## (it ignores a menu press in the frame the menu opened) is repeated once per process frame, bounded.
## Static on purpose: a coroutine of the Session would be dropped with it.
static func _close_ui(u: UIScript, session: Session) -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	for i: int in ABORT_CLOSE_TRIES:
		if u == null or not is_instance_valid(u) or tree == null:
			return
		var before: int = session.pending_lines() + (1 if session.choice_pending() else 0)
		if session.choice_pending() and u.is_choice_open():
			u.handle_action(&"confirm")  # the aborted talk ignores the pick
		elif session.pending_lines() > 0 and u.is_dialogue_open():
			u.advance()
		else:
			return
		if session.pending_lines() + (1 if session.choice_pending() else 0) < before:
			continue  # it moved: carry on in the same call stack
		await tree.process_frame  # ignored this frame: try again next frame


## Closes a menu that the caller opened with `ui.choose` itself (the checkpoint menus) when the caller ends.
## `holder["pending"]` must be true exactly while the caller's own `choose` call has not returned. The open
## menu is then the caller's (the UI shows one menu at a time), it is answered with its cursor (the caller
## ignores the pick after its teardown), and nothing is pressed once the call returned, so a menu that opened
## later is never touched. Repeats once per frame when the UI ignores the press (bounded).
static func abort_menu(ui: Node, holder: Dictionary) -> void:
	var u: UIScript = ui as UIScript if ui != null and is_instance_valid(ui) else null
	if u != null:
		_close_menu(u, holder)


static func _close_menu(u: UIScript, holder: Dictionary) -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	for i: int in ABORT_CLOSE_TRIES:
		if u == null or not is_instance_valid(u) or tree == null:
			return
		if not holder.get("pending", false) or not u.is_choice_open():
			return
		u.handle_action(&"confirm")
		if not holder.get("pending", false):
			return
		await tree.process_frame


## Aborts the talk that `play` registered in `holder` (a no-op when none runs): `play` returns the trail
## so far at once, nothing more is presented, and what THIS talk left on the UI is closed (its open menu is
## answered with its cursor, which the aborted talk ignores, and its lines are dismissed; see _close_ui: it
## never acts on a talk that opened later) so no dialogue or lock is left behind. Safe to call from inside a
## teardown.
static func abort(holder: Dictionary) -> void:
	var session: Variant = holder.get("session")
	if session is Session:
		(session as Session).abort()


## One running talk: the presentation loop. Internal.
class Session extends RefCounted:
	## Emitted when one of the queued lines is dismissed (or the talk is aborted).
	signal _line_done
	## Emitted when the talk ends (finished or aborted).
	signal _ended

	var _ui: UIScript = null
	var _runner: DialogueRunner = null
	var _id: String = ""
	var _running: bool = false
	var _lines: Array[Dictionary] = []  # the state of every line this talk queued ({"done": bool})
	var _choice_pending: bool = false  # this talk's `choose` call has not returned yet

	## Lines this talk queued that are not dismissed yet.
	func pending_lines() -> int:
		var n: int = 0
		for st: Dictionary in _lines:
			if not st["done"]:
				n += 1
		return n

	## True while this talk's own menu is open.
	func choice_pending() -> bool:
		return _choice_pending

	func run(u: UIScript, runner: DialogueRunner, id: String) -> Array[String]:
		_ui = u
		_runner = runner
		_id = id
		_running = true
		var exiting: Callable = _on_ui_exiting
		u.tree_exiting.connect(exiting)
		_present()
		if _running:
			await _ended
		if is_instance_valid(u) and u.tree_exiting.is_connected(exiting):
			u.tree_exiting.disconnect(exiting)
		var trail: Array[String] = []
		for node_id: String in runner.get_trail():
			trail.append(node_id)
		return trail

	func _present() -> void:
		var u: UIScript = _ui
		var held: Dictionary = {}  # the prompt line kept on screen while a menu is open
		var last: Dictionary = {}  # {"speaker", "text"} of the last line shown
		while _running and not _runner.is_finished():
			var view: Dictionary = _runner.current()
			var speaker: String = view["speaker"]
			var panels: PackedStringArray = view["text"]
			var is_choice: bool = _runner.is_choice()
			var waited: int = panels.size() - 1 if is_choice else panels.size()
			for i: int in maxi(waited, 0):
				var st: Dictionary = _show(u, speaker, panels[i], held)
				held = {}
				last = {"speaker": speaker, "text": panels[i]}
				await _wait(st)
				if not _running:
					return
			if not is_choice:
				_runner.advance()
				continue
			if not panels.is_empty():
				last = {"speaker": speaker, "text": panels[panels.size() - 1]}
				held = _show(u, speaker, last["text"], held)
			elif held.is_empty() and not last.is_empty():
				held = _show(u, last["speaker"], last["text"], {})
			var options: PackedStringArray = []
			for choice: Dictionary in view["choices"]:
				options.append(choice["text"])
			_choice_pending = true
			var picked: int = await u.choose(options, view["cancel_allowed"])
			_choice_pending = false
			if not _running:
				return
			var moved: bool = _runner.choose(picked) if picked >= 0 else _runner.cancel()
			if not moved:
				break
		if not _running:
			return
		_release(u, held)
		# Ended inside the dismissal of the last line: the UI closes right after this call stack.
		if is_instance_valid(u) and u.is_dialogue_open() and u.get_dialogue_id() == _id \
				and u.get_queue_size() == 0:
			var tree: SceneTree = Engine.get_main_loop() as SceneTree
			if tree != null:
				await tree.process_frame
			if not _running:
				return
		_end()

	## Queues a line, then dismisses `held` (so the dialogue never empties). Returns the line's state.
	func _show(u: UIScript, speaker: String, text: String, held: Dictionary) -> Dictionary:
		var st: Dictionary = {"done": false}
		_lines.append(st)
		var id: String = _id
		var run := func() -> void:
			await u.say(speaker, text, id)
			st["done"] = true
			_line_done.emit()
		run.call()
		_release(u, held)
		return st

	## Dismisses a held line that is still on screen.
	func _release(u: UIScript, held: Dictionary) -> void:
		if not held.is_empty() and not held["done"] and is_instance_valid(u):
			u.advance()

	## Waits until the line `st` is dismissed (or the talk is aborted).
	func _wait(st: Dictionary) -> void:
		while not st["done"] and _running:
			await _line_done

	func _end() -> void:
		_running = false
		_line_done.emit()
		_ended.emit()

	func _on_ui_exiting() -> void:
		if _running:
			_end()

	## Stops the talk (see EncounterTalk.abort) and closes what it left on the UI.
	func abort() -> void:
		if not _running:
			return
		_end()  # play() returns, and whoever awaits it, before the UI is closed below
		Self._close_ui(_ui, self)  # a coroutine, not awaited (static: it outlives this Session's own frames)

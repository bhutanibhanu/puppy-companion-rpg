## The NPC conversation gate (npc-m5 T2, D-191, D-192; design.md §3.2; published to other lanes in docs/lanes/npc.md). A
## RefCounted, no node, no autoload state of its own, no RNG, deterministic. One per NpcDirector. It answers one question for
## every NPC: may this NPC's ambient greeting bubble begin RIGHT NOW? The answer is a synchronous claim made at the instant the
## greeting would be emitted. There are no cached permits, so nothing can expire, go stale or survive another NPC's greeting.
## Reference it as `const NpcConversationGate := preload("res://scripts/npc/npc_conversation_gate.gd")` (D-017).
##
## setup(ui, npcs_provider, locks_reader = Callable(), grace_s = 1.5, spacing_s = 3.0) -> bool
##   ui              the UI facade the NPCs use (any Object with is_dialogue_open() and is_choice_open(); null = the `UI` autoload).
##   npcs_provider   a Callable() -> Array of the live NPC actors. The gate only uses the duck-typed `greeting_snapshot()` of each
##                   (see below); freed entries are skipped, and an actor whose snapshot is {} (not placed, not in a tree) does not
##                   exist for the gate.
##   locks_reader    a Callable() -> PackedStringArray of the held input-lock reasons (invalid = GameState.get_input_lock_reasons()).
##   grace_s         the pause after a conversation ends before anyone may greet. spacing_s: the pause after a greeting begins
##                   during which nobody else may greet. A negative, non-finite or non-number value falls back to the default with
##                   a warning (A-125: provisional implementation assumptions awaiting observation).
## An NPC's `greeting_snapshot()` is a Dictionary {id: String, near: bool, dist: int, candidate: bool, busy: bool}: near = the player is
## inside its notice radius; dist = the Manhattan distance to the player; candidate = it would ask for a greeting right now (the actor
## builds it from NpcRoutine.wants_greeting plus "not moving, not controlled, not in a talk"); busy = its Interactable runs a dialogue or
## it is encounter-controlled. A malformed snapshot is skipped.
##
## What counts as a conversation, is_conversation_active(), read LIVE on every call:
##   1. ui.is_dialogue_open() OR ui.is_choice_open();
##   2. a held input-lock reason in CONVERSATION_LOCKS ("dialogue", "choice", "encounter"); "scene_transition", "returning" and
##      pause are not conversations;
##   3. any live NPC whose snapshot is busy (a talk, or the whole encounter);
##   4. an external hold: hold(owner) / release(owner), a set of owner strings (D-018 style: holding twice is one hold, one release
##      frees it, releasing an unheld owner warns and changes nothing, an empty owner warns and is ignored).
## Phases (get_phase(), live): BLOCKED while active; GRACE while grace_left > 0; SPACING while spacing_left > 0; else OPEN.
##
## claim(npc_id) -> NpcRoutine.Greet. The whole decision, in one synchronous call:
##   1. refresh() (below). 2. Active, or grace_left > 0: HOLD. 3. The requester is unknown to the gate (not in the provider's live,
##   valid snapshots: freed, off-grid, not in a tree) or not a candidate: HOLD, never a grant. 4. The requester is `spent` (its approach
##   was discarded) or spacing_left > 0: FORFEIT, and it is marked spent. 5. The winner is the nearest candidate that is not spent in
##   a coherent snapshot taken INSIDE this call (ties: the lower id): requester != winner: HOLD (nothing is stored; the winner
##   claims on its own tick this frame or the next). 6. Requester == winner: GRANT. spacing_left = spacing_s, the requester is the
##   greeter, and EVERY other NPC near the player in any state (moving, ineligible, noticing, on cooldown, not only candidates)
##   becomes `spent`, so it cannot greet later from this same approach.
##   HOLD never consumes anything (no cooldown, no spacing, no spent). FORFEIT is only for discarded competing approaches.
## confirm(npc_id) -> bool: a LIVE recheck the actor makes immediately before it shows the bubble: true when no conversation is active now
##   and the actor still exists for the gate. A signal callback that opened a conversation or a hold between claim and emission makes it
##   false; the actor then drops the bubble, revokes the routine's notice and calls revoke(npc_id).
## revoke(npc_id) -> bool: undoes that actor's last GRANT in the gate (spacing, greeter and the spent entries that grant added), true
##   when it did; anything else does nothing.
## refresh(): evaluates the conversation sources now (the edge false -> true emits `conversation_began` once, after the state is
##   updated; while active grace_left is set to grace_s), takes a snapshot, drops `spent` entries of NPCs that are not near (exactly when
##   the routine can re-arm), and, while spacing_left > 0, marks every near NPC except the greeter as spent.
## tick(dt): refresh(), then the timers: grace_left runs down only while no conversation is active; spacing_left always. The director
##   calls it once per frame. It never grants anything.
## reset(): clears holds, timers, spent, the greeter and the undo record (the director calls it on every scene change, and a return to
##   the title or a new game reaches it through the director's own teardown). Safe at any time.
## Queries: is_conversation_active(), get_phase(), get_holds(), has_spent(id), get_grace_left(), get_spacing_left(), get_greeter().
## Signal conversation_began: the first moment a conversation is seen active (the director hushes visible greeting bubbles on it).
extends RefCounted

const Self := preload("res://scripts/npc/npc_conversation_gate.gd")
const NpcRoutine := preload("res://scripts/npc/npc_routine.gd")

enum Phase { OPEN, BLOCKED, GRACE, SPACING }

const DEFAULT_GRACE_S: float = 1.5
const DEFAULT_SPACING_S: float = 3.0
const CONVERSATION_LOCKS: Array[String] = ["dialogue", "choice", "encounter"]

## Emitted once when a conversation is first seen active (false -> true).
signal conversation_began

var _ui: Object = null
var _npcs_provider: Callable = Callable()
var _locks_reader: Callable = Callable()
var _grace_s: float = DEFAULT_GRACE_S
var _spacing_s: float = DEFAULT_SPACING_S

var _holds: Dictionary = {}  # owner -> true
var _grace_left: float = 0.0
var _spacing_left: float = 0.0
var _greeter: String = ""
var _spent: Dictionary = {}  # npc id -> true
var _was_active: bool = false
# The last GRANT, for revoke(): {id, spacing, greeter, added: Array[String]} or {}.
var _undo: Dictionary = {}


## Replaces the UI facade the gate reads (the director forwards its own `ui` here whenever it is set; null = the `UI` autoload).
func set_ui(ui: Object) -> void:
	_ui = ui


## Configures the gate (see the header). Always true; a bad time value falls back with a warning.
func setup(ui: Object, npcs_provider: Callable, locks_reader: Callable = Callable(),
		grace_s: Variant = DEFAULT_GRACE_S, spacing_s: Variant = DEFAULT_SPACING_S) -> bool:
	_ui = ui
	_npcs_provider = npcs_provider
	_locks_reader = locks_reader
	_grace_s = _checked_time(grace_s, DEFAULT_GRACE_S, "grace_s")
	_spacing_s = _checked_time(spacing_s, DEFAULT_SPACING_S, "spacing_s")
	return true


# --- External holds ------------------------------------------------------------------------------------------------

## Holds the gate for `owner` (a set: twice is one). Takes effect at once.
func hold(owner: String) -> void:
	if owner.is_empty():
		push_warning("NpcConversationGate.hold: empty owner ignored")
		return
	_holds[owner] = true
	refresh()


## Releases `owner`'s hold. An unheld owner warns and changes nothing.
func release(owner: String) -> void:
	if not _holds.has(owner):
		push_warning("NpcConversationGate.release: owner \"%s\" holds nothing" % owner)
		return
	_holds.erase(owner)
	refresh()


func get_holds() -> PackedStringArray:
	return PackedStringArray(_holds.keys())


# --- Live queries --------------------------------------------------------------------------------------------------

## True while any conversation source is on (see the header). Live.
func is_conversation_active() -> bool:
	return _active_now(_snapshots())


func get_phase() -> int:
	if is_conversation_active():
		return Phase.BLOCKED
	if _grace_left > 0.0:
		return Phase.GRACE
	if _spacing_left > 0.0:
		return Phase.SPACING
	return Phase.OPEN


func has_spent(npc_id: String) -> bool:
	return _spent.has(npc_id)


func get_grace_left() -> float:
	return _grace_left


func get_spacing_left() -> float:
	return _spacing_left


func get_greeter() -> String:
	return _greeter


# --- The decision --------------------------------------------------------------------------------------------------

## The synchronous greeting claim (see the header).
func claim(npc_id: String) -> int:
	var snaps: Array[Dictionary] = refresh()
	if _was_active or _grace_left > 0.0:
		return NpcRoutine.Greet.HOLD
	var me: Dictionary = _find(snaps, npc_id)
	if me.is_empty() or not me["candidate"]:
		return NpcRoutine.Greet.HOLD  # unknown, freed, off-grid or ineligible: never a grant
	if _spent.has(npc_id) or _spacing_left > 0.0:
		_spent[npc_id] = true
		return NpcRoutine.Greet.FORFEIT
	var winner: Dictionary = {}
	for s: Dictionary in snaps:
		if not s["candidate"] or _spent.has(s["id"]):
			continue
		if winner.is_empty() or int(s["dist"]) < int(winner["dist"]) \
				or (int(s["dist"]) == int(winner["dist"]) and str(s["id"]) < str(winner["id"])):
			winner = s
	if winner.is_empty() or winner["id"] != npc_id:
		return NpcRoutine.Greet.HOLD
	_undo = {"id": npc_id, "spacing": _spacing_left, "greeter": _greeter, "added": []}
	_spacing_left = _spacing_s
	_greeter = npc_id
	for s: Dictionary in snaps:
		if s["id"] != npc_id and s["near"] and not _spent.has(s["id"]):
			_spent[s["id"]] = true
			(_undo["added"] as Array).append(s["id"])
	return NpcRoutine.Greet.GRANT


## The live recheck an actor makes right before it shows its bubble (see the header).
func confirm(npc_id: String) -> bool:
	var snaps: Array[Dictionary] = refresh()
	if _was_active or _grace_left > 0.0:
		return false  # a conversation began (and may already have ended) since the claim: the grace window applies
	return not _find(snaps, npc_id).is_empty()


## Undoes `npc_id`'s last grant in the gate (see the header).
func revoke(npc_id: String) -> bool:
	if _undo.is_empty() or _undo["id"] != npc_id:
		return false
	_spacing_left = float(_undo["spacing"])
	_greeter = str(_undo["greeter"])
	for id: Variant in _undo["added"]:
		_spent.erase(id)
	_undo = {}
	return true


## Evaluates the sources now and keeps the approach bookkeeping current (see the header). Returns the snapshot it took.
func refresh() -> Array[Dictionary]:
	var snaps: Array[Dictionary] = _snapshots()
	var active: bool = _active_now(snaps)
	var began: bool = active and not _was_active
	_was_active = active
	if active:
		_grace_left = _grace_s
	for s: Dictionary in snaps:
		if not s["near"]:
			_spent.erase(s["id"])
		elif _spacing_left > 0.0 and s["id"] != _greeter:
			_spent[s["id"]] = true
	if began:
		conversation_began.emit()  # after the state is updated: a listener may call back in
	return snaps


## Advances the timers by `dt` (see the header). Never grants.
func tick(dt: float) -> void:
	refresh()
	var step: float = maxf(dt, 0.0) if is_finite(dt) else 0.0
	if not _was_active:
		_grace_left = maxf(_grace_left - step, 0.0)
	_spacing_left = maxf(_spacing_left - step, 0.0)


## Clears holds, timers, approaches and the greeter.
func reset() -> void:
	_holds.clear()
	_grace_left = 0.0
	_spacing_left = 0.0
	_greeter = ""
	_spent.clear()
	_was_active = false
	_undo = {}


# --- Internals -----------------------------------------------------------------------------------------------------

func _active_now(snaps: Array[Dictionary]) -> bool:
	if not _holds.is_empty():
		return true
	var ui: Object = _ui if _ui != null and is_instance_valid(_ui) else UI
	if ui != null:
		if ui.has_method("is_dialogue_open") and ui.call("is_dialogue_open") == true:
			return true
		if ui.has_method("is_choice_open") and ui.call("is_choice_open") == true:
			return true
	for reason: String in _locks():
		if reason in CONVERSATION_LOCKS:
			return true
	for s: Dictionary in snaps:
		if s["busy"]:
			return true
	return false


func _locks() -> PackedStringArray:
	if _locks_reader.is_valid():
		var read: Variant = _locks_reader.call()
		if read is PackedStringArray:
			return read
		if read is Array:
			return PackedStringArray(read)
		return PackedStringArray()
	return GameState.get_input_lock_reasons()


## One coherent snapshot of every live NPC, read now. Malformed or empty snapshots are skipped.
func _snapshots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not _npcs_provider.is_valid():
		return out
	var list: Variant = _npcs_provider.call()
	if not list is Array:
		return out
	for npc: Variant in list:
		if not is_instance_valid(npc) or not npc is Object or not (npc as Object).has_method("greeting_snapshot"):
			continue
		var raw: Variant = (npc as Object).call("greeting_snapshot")
		if raw is Dictionary and _well_formed(raw):
			out.append(raw)
	return out


static func _well_formed(s: Dictionary) -> bool:
	return s.get("id") is String and not (s["id"] as String).is_empty() and s.get("near") is bool \
			and s.get("dist") is int and s.get("candidate") is bool and s.get("busy") is bool


static func _find(snaps: Array[Dictionary], npc_id: String) -> Dictionary:
	for s: Dictionary in snaps:
		if s["id"] == npc_id:
			return s
	return {}


static func _checked_time(value: Variant, fallback: float, label: String) -> float:
	if (value is float or value is int) and is_finite(float(value)) and float(value) >= 0.0:
		return float(value)
	push_warning("NpcConversationGate: %s %s is not a finite number >= 0; using %s" % [label, str(value), fallback])
	return fallback

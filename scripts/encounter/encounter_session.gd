## The Emma and Cooper encounter as a pure state machine (encounter-emma-cooper T6; design §5.7,
## §6.2, §6.3; spec 02 §4 plus SETUP and OBSERVING). A RefCounted: no node, no autoload, no
## GameState, no UI, no RNG, deterministic. The controller (T11 to T14) feeds it EVENTS
## (Dictionaries with a "type") through `handle(event)` and carries out the COMMANDS it returns
## (Dictionaries with a "type"). The session decides everything that is a rule (which state is
## next, what the menu offers, pressure, the outcome and tags); the controller does everything that
## touches the world (walking Emma, input locks, dialogue, the record and stat write).
## Reference it as `const EncounterSession := preload("res://scripts/encounter/encounter_session.gd")` (D-017).
##
## An event that is not legal in the current state is ignored: `handle` returns [] and nothing
## changes (state, history, pressure, Cooper, menu). That covers a missing or unknown "type", a
## missing field, an unknown choice or id, and every event once RESOLUTION has been entered.
##
## STATES (constants, ints; `state_name(s)` gives the name):
##  AVAILABLE         Emma is on her route, nothing started. Q may be used.
##  CONVERSATION      Emma is talking: the two optional questions, then the decision.
##  SETUP             The player chose watch or greet. The controller walks Emma to a stage
##                    (command "stage"), and answers "staged" or "no_stage". After "no_stage" the
##                    session stays here with the NO_STAGE menu open (watch_here, goodbye).
##  OBSERVING         Free movement from the distance. Zone events produce reactions only. Space
##                    opens a menu.
##  GREETING          Free movement for the gradual greeting. Entering the approach or close zone
##                    opens a checkpoint, and Space opens the menu.
##  CONTEXT_DECISION  A menu is open (a checkpoint, the Space menu in GREETING, or the RECOVERY
##                    menu). Zone events are ignored here. Only an "action" (or walked_away or
##                    cancel) leaves it.
##  RESOLUTION        The outcome is decided and the "resolve" command was returned (once). The
##                    controller writes the record and the stats, then sends "completed".
##  COMPLETE          Over. Everything is ignored. Also where "cancel" ends (nothing resolved).
##
## EVENTS (what the controller sends) and the COMMANDS each one returns, in order. "has_room_behind"
## is the controller's check that Emma has free cells behind her, and it only matters for the menu.
##  {type:"observed"}                  AVAILABLE or CONVERSATION and no decision yet: sets
##                                     history.observed_before_decision. Returns [] (also when it
##                                     is ignored).
##  {type:"talk_started"}              AVAILABLE -> CONVERSATION. [{type:"run_talk"}].
##  {type:"asked", which}              CONVERSATION. which is "experience" or "excited": sets
##                                     history.asked_experience or asked_excited. Returns [].
##  {type:"decision", choice}          CONVERSATION. choice "decline": history.decision = "decline"
##                                     and the encounter resolves (see below). "watch" or "greet":
##                                     history.decision is set, -> SETUP, [{type:"stage", mode:choice}].
##  {type:"staged"}                    SETUP. history.staged = true. -> OBSERVING (decision watch)
##                                     or GREETING (decision greet). [{type:"movement_free"}].
##  {type:"no_stage"}                  SETUP. Stays in SETUP, history.staged stays false.
##                                     [{type:"show_menu", phase:"NO_STAGE", actions:["watch_here",
##                                     "goodbye"]}] (from EncounterRules.menu, never a contact).
##  {type:"zone", zone, stats, has_room_behind}
##                                     Only in OBSERVING or GREETING, and only when `zone`
##                                     ("observation", "approach" or "close") differs from
##                                     get_last_zone(), so it fires once per entry and again after
##                                     leaving and re-entering. The controller may send the
##                                     current zone every tick. `stats` is the puppy's stats, read
##                                     only the first time the approach or close zone is entered
##                                     (the tier is then fixed for the whole encounter, even when
##                                     that first entry was in OBSERVING).
##                                     On entering approach or close, Cooper CALM -> EXCITED.
##                                     OBSERVING returns [{type:"react", zone, tier, cooper_state,
##                                     reaction:{emote,move}}] with no pause and no checkpoint. The
##                                     reaction is the tier's puppy_reaction for approach and
##                                     close, and the neutral {emote:"", move:"none"} for
##                                     observation (tier is -1 while still unread).
##                                     GREETING, approach or close: unease_shown = tier >= 1,
##                                     -> CONTEXT_DECISION, [{type:"checkpoint", zone, tier,
##                                     unease_shown, cooper_state, reaction, actions}] where
##                                     actions is EncounterRules.menu with checkpoint true.
##                                     GREETING, observation: [{type:"zone_changed", zone}], no
##                                     pause.
##  {type:"menu_requested", has_room_behind}
##                                     Space. OBSERVING: [{type:"show_menu", phase:"OBSERVING",
##                                     actions}], state stays. GREETING: -> CONTEXT_DECISION,
##                                     [{type:"show_menu", phase:"GREETING", actions}] with
##                                     checkpoint false (so "continue" is absent).
##  {type:"action", id, has_room_behind, contact_possible}
##                                     SETUP (NO_STAGE menu), OBSERVING or CONTEXT_DECISION, and
##                                     only an id that is in the last menu shown (the menu is
##                                     consumed by the action). has_room_behind is used for the
##                                     RECOVERY menu. contact_possible (bool, the controller's dry
##                                     run; a missing key counts as true) gates "continue"'s
##                                     contact. Ids:
##   "continue"      (checkpoint) -> GREETING. When tier >= 1 and Cooper is EXCITED or PULLING:
##                   pressure + continue_pressure, history.continued_while_uneasy = true, Cooper
##                   EXCITED -> PULLING. When pressure >= overwhelm_limit(tier): history.limit_reached,
##                   -> CONTEXT_DECISION, is_recovering, [{type:"overwhelmed", pressure},
##                   {type:"show_menu", phase:"RECOVERY", actions}] (Cooper's state is not changed
##                   here, the controller's Emma steps in by herself). Otherwise, at the CLOSE
##                   checkpoint with contact allowed (tier 0, or tier 1 with pressure 0 and Cooper
##                   SETTLED) and contact_possible: history.contact, Cooper -> GREETING,
##                   [{type:"contact"}, resolve command]. Otherwise [{type:"movement_free"}] (tier 2,
##                   tier 1 not settled, or the puppy could not physically meet Cooper, gets no contact
##                   at the close checkpoint, and Cooper stays as he is).
##   "give_room"     history.gave_room, pressure - give_room_relief (never below 0), Cooper ->
##                   SETTLED when legal. Then the shared step below. -> GREETING.
##                   [{type:"give_room"}, {type:"movement_free"}].
##   "ask_owner"     history.asked_owner, Cooper -> SETTLED when legal, pressure -
##                   ask_owner_relief. Shared step. -> GREETING. [{type:"ask_owner"},
##                   {type:"movement_free"}].
##   "end"           history.ended, shared step, then the encounter resolves.
##   The shared step (give_room, ask_owner, end): when unease_shown and not limit_reached,
##   history.acted_before_limit = true. When is_recovering: history.recovered = true, recovering
##   ends, pressure resets to 0. (history.recovered stays true for the rest of the encounter.)
##   "keep_watching" OBSERVING. [{type:"movement_free"}].
##   "say_hi"        OBSERVING, only when staged. history.decision stays "watch"; -> GREETING (and
##                   last_zone is cleared, so the current zone is sent and handled again as a
##                   fresh entry). [{type:"movement_free"}].
##   "watch_here"    NO_STAGE menu. history.watch_only = true, -> OBSERVING. [{type:"movement_free"}].
##   "goodbye"       NO_STAGE menu. history.ended, resolves.
##  {type:"walked_away"}               SETUP, OBSERVING, GREETING or CONTEXT_DECISION (the
##                                     player left beyond leave_radius). history.walked_away,
##                                     resolves from whatever state was reached.
##  {type:"contact_failed"}            RESOLUTION, and only while that RESOLUTION came from a contact
##                                     that has not been completed yet: the controller's contact beat
##                                     could not bring the dogs together (a step was refused), so the
##                                     contact did not happen. Reverts exactly that resolution:
##                                     history.contact = false, Cooper back to the state he had before
##                                     the contact, outcome, tags and is_resolved cleared, -> GREETING
##                                     (checkpoint zone kept). [{type:"movement_free"}]. Ignored
##                                     (returns []) in every other state, after "completed" and for a
##                                     resolution that did not come from a contact.
##  {type:"completed"}                 RESOLUTION -> COMPLETE, after the controller wrote the
##                                     record. Returns [].
##  {type:"cancel"}                    Any state before RESOLUTION -> COMPLETE with NOTHING
##                                     resolved (no outcome, is_resolved() false, no tags).
##                                     [{type:"teardown", reason:"cancelled"}]. Ignored in
##                                     RESOLUTION and COMPLETE.
##
## RESOLUTION: a resolving event (decision decline, action end, action goodbye, walked_away) moves
## to RESOLUTION once and the commands end with [{type:"resolve", outcome, tags, recovered,
## history}]. outcome = EncounterRules.decide_outcome(history), tags =
## EncounterRules.derive_tags(history, vocabulary), recovered = the player answered the recovery
## menu after the limit (the key EncounterRules.consequences wants), history = a copy equal to
## get_history(). Any later resolving event is ignored and returns [].
##
## Functions: setup(tuning, tags_vocabulary, consequences_cfg, temperament_id) -> bool (false with
## a push_error when `tuning` lacks "tiers", "pressure" or "puppy_tiers"; "zones" is accepted and
## unused, the controller measures zones with EncounterRules.zone_of; a session that was not set up
## ignores every event), handle(event) -> Array[Dictionary], state_name(s) -> String and the getters
## get_state(), get_history() (a copy), get_pressure(), get_cooper_state(), get_tier() (-1 until
## read), get_last_zone() ("" until the first zone event), get_outcome() ("" until resolved),
## get_tags(), get_menu() (the actions of the menu now open, [] when none), is_recovering(),
## is_resolved(), get_consequences() (EncounterRules.consequences for the decided outcome, {} before).
## Every number comes from `tuning` (EncounterDB.get_tuning(...) sections merged by the caller).
extends RefCounted

const Self := preload("res://scripts/encounter/encounter_session.gd")
const EncounterRules := preload("res://scripts/encounter/encounter_rules.gd")

const AVAILABLE: int = 0
const CONVERSATION: int = 1
const SETUP: int = 2
const OBSERVING: int = 3
const GREETING: int = 4
const CONTEXT_DECISION: int = 5
const RESOLUTION: int = 6
const COMPLETE: int = 7

const STATE_NAMES: Array[String] = ["AVAILABLE", "CONVERSATION", "SETUP", "OBSERVING", "GREETING",
		"CONTEXT_DECISION", "RESOLUTION", "COMPLETE"]

var _configured: bool = false
var _tiers_cfg: Dictionary = {}
var _pressure_cfg: Dictionary = {}
var _puppy_tiers: Dictionary = {}
var _vocabulary: Array = []
var _consequences_cfg: Dictionary = {}
var _temperament: String = ""

var _state: int = AVAILABLE
var _history: Dictionary = {}
var _pressure: int = 0
var _cooper: String = EncounterRules.COOPER_CALM
var _tier: int = -1
var _last_zone: String = ""
var _checkpoint_zone: String = ""
var _recovering: bool = false
var _resolved: bool = false
var _outcome: String = ""
var _tags: Array[String] = []
var _recovered_for_record: bool = false
var _contact_pending: bool = false  # RESOLUTION came from a contact that "completed" has not closed
var _cooper_before_contact: String = ""  # Cooper's state to restore on "contact_failed"
var _menu_actions: Array[String] = []


static func state_name(state: int) -> String:
	if state < 0 or state >= STATE_NAMES.size():
		return "UNKNOWN"
	return STATE_NAMES[state]


func setup(tuning: Dictionary, tags_vocabulary: Array, consequences_cfg: Dictionary,
		temperament_id: String) -> bool:
	_configured = false
	for key: String in ["tiers", "pressure", "puppy_tiers"]:
		if not (tuning.get(key) is Dictionary):
			push_error("EncounterSession.setup: tuning has no \"%s\" section" % key)
			return false
	_tiers_cfg = tuning["tiers"].duplicate(true)
	_pressure_cfg = tuning["pressure"].duplicate(true)
	_puppy_tiers = tuning["puppy_tiers"].duplicate(true)
	_vocabulary = tags_vocabulary.duplicate()
	_consequences_cfg = consequences_cfg.duplicate(true)
	_temperament = temperament_id
	_state = AVAILABLE
	_history = {
		"decision": "",
		"asked_experience": false,
		"asked_excited": false,
		"observed_before_decision": false,
		"watch_only": false,
		"staged": false,
		"unease_shown": false,
		"continued_while_uneasy": false,
		"gave_room": false,
		"asked_owner": false,
		"ended": false,
		"contact": false,
		"limit_reached": false,
		"recovered": false,
		"acted_before_limit": false,
		"walked_away": false,
	}
	_pressure = 0
	_cooper = EncounterRules.COOPER_CALM
	_tier = -1
	_last_zone = ""
	_checkpoint_zone = ""
	_recovering = false
	_resolved = false
	_outcome = ""
	_tags = []
	_recovered_for_record = false
	_contact_pending = false
	_cooper_before_contact = EncounterRules.COOPER_CALM
	_menu_actions = []
	_configured = true
	return true


# --- Getters ---

func get_state() -> int:
	return _state


func get_history() -> Dictionary:
	return _history.duplicate(true)


func get_pressure() -> int:
	return _pressure


func get_cooper_state() -> String:
	return _cooper


func get_tier() -> int:
	return _tier


func get_last_zone() -> String:
	return _last_zone


func get_outcome() -> String:
	return _outcome


func get_tags() -> Array[String]:
	return _tags.duplicate()


func get_menu() -> Array[String]:
	return _menu_actions.duplicate()


func is_recovering() -> bool:
	return _recovering


func is_resolved() -> bool:
	return _resolved


func get_consequences() -> Dictionary:
	if not _resolved:
		return {}
	return EncounterRules.consequences(_outcome, _recovered_for_record, _consequences_cfg)


# --- Events ---

func handle(event: Dictionary) -> Array[Dictionary]:
	if not _configured or not (event.get("type") is String):
		return _none()
	var type: String = event["type"]
	if _state == RESOLUTION:
		if type == "completed":
			_contact_pending = false
			_set_state(COMPLETE)
		elif type == "contact_failed" and _contact_pending:
			return _revert_contact()
		return _none()
	if _state == COMPLETE:
		return _none()
	match type:
		"observed":
			return _on_observed()
		"talk_started":
			return _on_talk_started()
		"asked":
			return _on_asked(event)
		"decision":
			return _on_decision(event)
		"staged":
			return _on_staged()
		"no_stage":
			return _on_no_stage()
		"zone":
			return _on_zone(event)
		"menu_requested":
			return _on_menu_requested(event)
		"action":
			return _on_action(event)
		"walked_away":
			return _on_walked_away()
		"cancel":
			_set_state(COMPLETE)
			return [{"type": "teardown", "reason": "cancelled"}]
	return _none()


func _on_observed() -> Array[Dictionary]:
	if (_state == AVAILABLE or _state == CONVERSATION) and _history["decision"] == "":
		_history["observed_before_decision"] = true
	return _none()


func _on_talk_started() -> Array[Dictionary]:
	if _state != AVAILABLE:
		return _none()
	_set_state(CONVERSATION)
	return [{"type": "run_talk"}]


func _on_asked(event: Dictionary) -> Array[Dictionary]:
	if _state != CONVERSATION:
		return _none()
	match str(event.get("which", "")):
		"experience":
			_history["asked_experience"] = true
		"excited":
			_history["asked_excited"] = true
	return _none()


func _on_decision(event: Dictionary) -> Array[Dictionary]:
	if _state != CONVERSATION:
		return _none()
	var choice: String = str(event.get("choice", ""))
	match choice:
		"decline":
			_history["decision"] = choice
			return _resolve()
		"watch", "greet":
			_history["decision"] = choice
			_set_state(SETUP)
			return [{"type": "stage", "mode": choice}]
	return _none()


func _on_staged() -> Array[Dictionary]:
	if _state != SETUP:
		return _none()
	_history["staged"] = true
	_set_state(GREETING if _history["decision"] == "greet" else OBSERVING)
	return [{"type": "movement_free"}]


func _on_no_stage() -> Array[Dictionary]:
	if _state != SETUP:
		return _none()
	return [_open_menu(EncounterRules.PHASE_NO_STAGE, false, false)]


func _on_zone(event: Dictionary) -> Array[Dictionary]:
	if _state != OBSERVING and _state != GREETING:
		return _none()
	var zone: String = str(event.get("zone", ""))
	if zone != EncounterRules.ZONE_OBSERVATION and zone != EncounterRules.ZONE_APPROACH \
			and zone != EncounterRules.ZONE_CLOSE:
		return _none()
	if zone == _last_zone:
		return _none()
	_last_zone = zone
	if zone == EncounterRules.ZONE_OBSERVATION:
		if _state == OBSERVING:
			return [{"type": "react", "zone": zone, "tier": _tier, "cooper_state": _cooper,
					"reaction": {"emote": "", "move": "none"}}]
		return [{"type": "zone_changed", "zone": zone}]
	# Approach or close: the tier is read once, Cooper notices the puppy.
	if _tier < 0:
		var stats: Variant = event.get("stats", {})
		_tier = EncounterRules.tier_of(stats if stats is Dictionary else {}, _tiers_cfg)
	_cooper = EncounterRules.cooper_next(_cooper, EncounterRules.EV_PUPPY_IN_APPROACH)
	var reaction: Dictionary = EncounterRules.puppy_reaction(_tier, _temperament, _puppy_tiers)
	if _state == OBSERVING:
		return [{"type": "react", "zone": zone, "tier": _tier, "cooper_state": _cooper,
				"reaction": reaction}]
	_history["unease_shown"] = _tier >= 1
	_checkpoint_zone = zone
	var has_room: bool = event.get("has_room_behind", false) == true
	var menu_cmd: Dictionary = _open_menu(EncounterRules.PHASE_GREETING, has_room, true)
	_set_state_keep_menu(CONTEXT_DECISION)
	return [{"type": "checkpoint", "zone": zone, "tier": _tier,
			"unease_shown": _history["unease_shown"], "cooper_state": _cooper,
			"reaction": reaction, "actions": menu_cmd["actions"]}]


func _on_menu_requested(event: Dictionary) -> Array[Dictionary]:
	var has_room: bool = event.get("has_room_behind", false) == true
	if _state == OBSERVING:
		return [_open_menu(EncounterRules.PHASE_OBSERVING, has_room, false)]
	if _state == GREETING:
		var cmd: Dictionary = _open_menu(EncounterRules.PHASE_GREETING, has_room, false)
		_checkpoint_zone = ""
		_set_state_keep_menu(CONTEXT_DECISION)
		return [cmd]
	return _none()


func _on_action(event: Dictionary) -> Array[Dictionary]:
	if _state != SETUP and _state != OBSERVING and _state != CONTEXT_DECISION:
		return _none()
	var id: String = str(event.get("id", ""))
	if not _menu_actions.has(id):
		return _none()
	var has_room: bool = event.get("has_room_behind", false) == true
	var contact_possible: bool = event.get("contact_possible", true) != false  # missing = possible
	_menu_actions = []
	match id:
		"continue":
			return _action_continue(has_room, contact_possible)
		"give_room":
			_history["gave_room"] = true
			_cooper = EncounterRules.cooper_next(_cooper, EncounterRules.EV_GIVE_ROOM)
			_relieve("give_room_relief")
			_after_relief_action()
			_set_state(GREETING)
			return [{"type": "give_room"}, {"type": "movement_free"}]
		"ask_owner":
			_history["asked_owner"] = true
			_cooper = EncounterRules.cooper_next(_cooper, EncounterRules.EV_ASK_OWNER)
			_relieve("ask_owner_relief")
			_after_relief_action()
			_set_state(GREETING)
			return [{"type": "ask_owner"}, {"type": "movement_free"}]
		"end", "goodbye":
			_history["ended"] = true
			if id == "end":
				_after_relief_action()
			return _resolve()
		"keep_watching":
			return [{"type": "movement_free"}]
		"say_hi":
			_last_zone = ""
			_set_state(GREETING)
			return [{"type": "movement_free"}]
		"watch_here":
			_history["watch_only"] = true
			_set_state(OBSERVING)
			return [{"type": "movement_free"}]
	return _none()


func _action_continue(has_room: bool, contact_possible: bool = true) -> Array[Dictionary]:
	var at_zone: String = _checkpoint_zone
	_set_state(GREETING)
	if _tier >= 1 and (_cooper == EncounterRules.COOPER_EXCITED
			or _cooper == EncounterRules.COOPER_PULLING):
		_pressure = EncounterRules.add_pressure(_pressure, int(_pressure_cfg["continue_pressure"]))
		_history["continued_while_uneasy"] = true
		_cooper = EncounterRules.cooper_next(_cooper, EncounterRules.EV_PLAYER_CONTINUES)
	if _pressure >= EncounterRules.overwhelm_limit(_tier, _pressure_cfg):
		_history["limit_reached"] = true
		_recovering = true
		var cmd: Dictionary = _open_menu(EncounterRules.PHASE_RECOVERY, has_room, false)
		_set_state_keep_menu(CONTEXT_DECISION)
		return [{"type": "overwhelmed", "pressure": _pressure}, cmd]
	if at_zone == EncounterRules.ZONE_CLOSE and _contact_allowed() and contact_possible:
		_history["contact"] = true
		_contact_pending = true
		_cooper_before_contact = _cooper
		_cooper =EncounterRules.cooper_next(_cooper, EncounterRules.EV_CONTACT)
		var out: Array[Dictionary] = [{"type": "contact"}]
		out.append_array(_resolve())
		return out
	return [{"type": "movement_free"}]


## "contact_failed": undoes the contact resolution (see the header). Only called while _contact_pending.
func _revert_contact() -> Array[Dictionary]:
	_contact_pending = false
	_history["contact"] = false
	_cooper = _cooper_before_contact
	_resolved = false
	_outcome = ""
	_tags = []
	_recovered_for_record = false
	_set_state(GREETING)
	return [{"type": "movement_free"}]


## Contact: tier 0, or tier 1 with no pressure and Cooper settled. Tier 2 never (design §6.2).
func _contact_allowed() -> bool:
	if _tier <= 0:
		return true
	return _tier == 1 and _pressure == 0 and _cooper == EncounterRules.COOPER_SETTLED


func _relieve(key: String) -> void:
	_pressure = EncounterRules.add_pressure(_pressure, -int(_pressure_cfg[key]))


## Shared by give_room, ask_owner and end (see the header).
func _after_relief_action() -> void:
	if _history["unease_shown"] == true and _history["limit_reached"] != true:
		_history["acted_before_limit"] = true
	if _recovering:
		_history["recovered"] = true
		_recovering = false
		_pressure = 0


func _on_walked_away() -> Array[Dictionary]:
	if _state != SETUP and _state != OBSERVING and _state != GREETING \
			and _state != CONTEXT_DECISION:
		return _none()
	_history["walked_away"] = true
	return _resolve()


# --- Helpers ---

func _none() -> Array[Dictionary]:
	var empty: Array[Dictionary] = []
	return empty


## Moves to a state and closes any menu. Entering a state that is not CONTEXT_DECISION or the
## state a menu belongs to always starts with no menu open.
func _set_state(state: int) -> void:
	_state = state
	_menu_actions = []


## Moves to a state without touching the menu that was just opened.
func _set_state_keep_menu(state: int) -> void:
	_state = state


## Builds the show_menu command for a phase and remembers its actions as the valid ids.
func _open_menu(phase: String, has_room: bool, checkpoint: bool) -> Dictionary:
	var actions: Array[String] = EncounterRules.menu({
		"phase": phase,
		"cooper_state": _cooper,
		"has_room_behind": has_room,
		"staged": _history["staged"],
		"checkpoint": checkpoint,
	})
	_menu_actions = actions.duplicate()
	return {"type": "show_menu", "phase": phase, "actions": actions}


func _resolve() -> Array[Dictionary]:
	if _resolved:
		return _none()
	_resolved = true
	_outcome = EncounterRules.decide_outcome(_history)
	_tags = EncounterRules.derive_tags(_history, _vocabulary)
	_recovered_for_record = _history["recovered"] == true and _history["limit_reached"] == true
	_recovering = false
	_set_state(RESOLUTION)
	return [{"type": "resolve", "outcome": _outcome, "tags": _tags.duplicate(),
			"recovered": _recovered_for_record, "history": _history.duplicate(true)}]

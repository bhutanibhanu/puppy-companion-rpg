## The production wiring of NPC memory (npc-m3 T7; design §5.1, §5.2; DECISIONS D-112). A thin Node that
## NpcDirector creates as its child (named NODE_NAME) in its `_ready`, so Main needs no edit. Not an autoload
## (D-004). Reference it as `const NpcMemoryWiring := preload("res://scripts/npc/npc_memory_wiring.gd")` (D-017).
## The logic is in NpcDialogueRules, NpcEncounterMemory and NpcMemory; this node only connects them.
##
## Injectable before `_enter_tree` (all optional; null = look it up, see "Safe lookups"):
##   memory               the NpcMemory (null = NpcMemory.new(state), i.e. the GameState and Events autoloads)
##   state                what the encounter's result is read from and the memory is built on (null = GameState)
##   dialogue_director    the DialogueDirector whose DB it fills (null = Main's, through get_dialogue_director())
##   encounter_director   the EncounterDirector it follows (null = Main's, through get_encounter_director())
##   npc_db               the NpcDB of known NPCs (null = the NpcDirector's get_db())
##
## What it does:
##  1. Rules and DB. build_db() makes one DialogueRules, registers the `npc` condition and `npc_event` effect on it
##     once (NpcDialogueRules.register), and loads one DialogueDB from every `data/dialogue/*.json` plus every
##     `data/npcs/dialogue/*.json` (each folder in sorted order) with those rules. On `_enter_tree` it assigns that
##     DB to the dialogue director while the director's `db` is still null, so the director's own lazy default
##     load (which would not know the `npc` forms) never runs. A director that already has a DB (injected, or
##     loaded earlier) is left alone and the wiring does not even load the files.
##  2. `met`. Events.dialogue_ended(id) with id "npc.<npc_id>" for an NPC the NpcDB knows: memory.record_met. That
##     covers the data dialogue and the placeholder lines alike. Never for "house.*", "puppy.*", "emma_cooper.*"
##     (the encounter's own conversation) or an unknown NPC. After the encounter it is a no-op (met is already set).
##  3. S7. On a scene change of the NpcDirector's router it finds the encounter director (lazily: it is installed
##     after the NpcDirector), connects its `encounter_completed` once, and calls sync. The signal calls sync too, so
##     Emma's very next line is right; both paths are idempotent (NpcEncounterMemory.sync).
##  4. The short "Hi again!" bubble. D-074 stays: the encounter silences Emma's notice bubble (it runs after this node on
##     the same scene_changed, and the controller silences her when it completes). One process frame after a scene change
##     or after `encounter_completed`, when the encounter is completed, the NPC's
##     notice bubble is set to her def's `repeat_notice_bubble` through NpcActor.set_notice_bubble, so it wins over the
##     silence. The first-meeting invitation never replays. No such key in the def = no bubble. The cooldown, notice
##     radius and the contextual E cue are untouched.
##
## Safe lookups (item 0 of the design): a standalone or injected NpcDirector (parent is the scene root or null, no
## get_dialogue_director on Main, a freed director) never errors, and nothing is overwritten. Every connection
## (Events.dialogue_ended, Events.scene_changed, the encounter director's encounter_completed and tree_exiting) is
## made once and disconnected in `_exit_tree`; a connection on an encounter director that leaves the tree or is
## freed is dropped, and the next scene change finds it again.
##
##  5. Petting scenes (npc-m4, D-160, D-161). build_db() also loads NpcPetting (data/npcs/petting/) and registers its
##     `npc_petting` effect on the same rules, before the DB loads, with this node's presenter: when a petting choice is
##     recorded for the first time, the presenter calls react(emote) on the player's puppy (Main.get_puppy(), or the
##     injected `puppy`; nothing when there is none or the emote is "") and gives that NPC her `repeat_notice_bubble`
##     at once. One process frame after a scene change, every NPC whose petting event is in her memory's `completed`
##     gets her `repeat_notice_bubble` too (no key = no change). Emma's encounter path (items 3-4) is unchanged.
##     Extra injectables: `petting` (an NpcPetting; null = NpcPetting.load_default()) and `puppy` (a DogController).
##
## Queries: get_memory() -> NpcMemory, get_db() -> DialogueDB (built on first use), get_petting() -> NpcPetting,
## get_errors() -> PackedStringArray (the dialogue DB's and the petting rules' load errors).
extends Node

const Self := preload("res://scripts/npc/npc_memory_wiring.gd")
const NpcMemory := preload("res://scripts/npc/npc_memory.gd")
const NpcDialogueRules := preload("res://scripts/npc/npc_dialogue_rules.gd")
const NpcEncounterMemory := preload("res://scripts/npc/npc_encounter_memory.gd")
const NpcPetting := preload("res://scripts/npc/npc_petting.gd")
const DialogueRules := preload("res://scripts/dialogue/dialogue_rules.gd")
const DialogueDB := preload("res://scripts/dialogue/dialogue_db.gd")

const NODE_NAME: String = "NpcMemoryWiring"
## The dialogue folders loaded into the one DB, in this order (each in sorted file order).
const DIALOGUE_DIRS: Array[String] = ["res://data/dialogue/", "res://data/npcs/dialogue/"]
const NPC_DIALOGUE_PREFIX: String = "npc."

var memory: NpcMemory = null
var state: Object = null
var dialogue_director: Node = null
var encounter_director: Node = null
var npc_db: Object = null
var petting: NpcPetting = null
var puppy: Node = null

var _rules: DialogueRules = null
var _db: DialogueDB = null
var _encounter: Node = null  # the encounter director whose signal we are connected to
var _serial: int = 0  # bumped on each scene change; a stale bubble resume does nothing


## Creates the wiring as a child of `director` (idempotent: returns the one that exists).
static func attach(director: Node) -> Node:
	var existing: Node = director.get_node_or_null(NODE_NAME)
	if existing != null:
		return existing
	var wiring: Node = Self.new()
	wiring.name = NODE_NAME
	director.add_child(wiring)
	return wiring


func _enter_tree() -> void:
	if not Events.dialogue_ended.is_connected(_on_dialogue_ended):
		Events.dialogue_ended.connect(_on_dialogue_ended)
	if not Events.scene_changed.is_connected(_on_scene_changed):
		Events.scene_changed.connect(_on_scene_changed)
	_install_db()


func _exit_tree() -> void:
	_serial += 1
	if Events.dialogue_ended.is_connected(_on_dialogue_ended):
		Events.dialogue_ended.disconnect(_on_dialogue_ended)
	if Events.scene_changed.is_connected(_on_scene_changed):
		Events.scene_changed.disconnect(_on_scene_changed)
	_disconnect_encounter()


## The NpcMemory in use: the injected one, else one on `state` (null = the autoloads).
func get_memory() -> NpcMemory:
	if memory == null:
		memory = NpcMemory.new(_state() if state != null else null)
	return memory


## The DialogueDB with the `npc` forms registered, built on first use (see the header, item 1).
func get_db() -> DialogueDB:
	if _db == null:
		_rules = DialogueRules.new()
		NpcDialogueRules.register(_rules, get_memory())
		NpcPetting.register(_rules, get_memory(), get_petting(), _present_petting)
		_db = DialogueDB.load_files(_dialogue_files(), _rules)
	return _db


## The petting rules (data/npcs/petting/), loaded on first use.
func get_petting() -> NpcPetting:
	if petting == null:
		petting = NpcPetting.load_default()
	return petting


## The dialogue DB's and the petting rules' load errors (empty before they load). Both push_error them (D-027).
func get_errors() -> PackedStringArray:
	var out: PackedStringArray = _db.get_errors() if _db != null else PackedStringArray()
	if petting != null:
		out.append_array(petting.get_errors())
	return out


# --- Item 1: rules and DB ------------------------------------------------------------------------------------

func _install_db() -> void:
	var director: Node = _dialogue_director()
	if director == null or director.get("db") != null:
		return  # nobody to fill, or someone else's DB: leave it
	director.set("db", get_db())


func _dialogue_files() -> PackedStringArray:
	var files: PackedStringArray = PackedStringArray()
	for dir: String in DIALOGUE_DIRS:
		if not DirAccess.dir_exists_absolute(dir):
			continue  # a missing folder is just no files (the DB reports a missing FILE, not a folder we guessed)
		var names: Array[String] = []
		for file_name: String in DirAccess.get_files_at(dir):
			if file_name.ends_with(".json"):
				names.append(file_name)
		names.sort()
		for file_name: String in names:
			files.append(dir.path_join(file_name))
	return files


# --- Item 2: met ------------------------------------------------------------------------------------------------

func _on_dialogue_ended(id: String) -> void:
	if not id.begins_with(NPC_DIALOGUE_PREFIX):
		return  # house.*, puppy.*, emma_cooper.* and the rest are not an NPC's own conversation
	var npc_id: String = id.substr(NPC_DIALOGUE_PREFIX.length())
	var known: Object = _npc_db()
	if known == null or not known.call("has", npc_id):
		return
	get_memory().record_met(npc_id)


# --- Items 3 and 4: the encounter and the bubble --------------------------------------------------------------

func _on_scene_changed(_scene_id: String) -> void:
	var director: Node = _npc_director()
	if director == null:
		return
	var router: Node = director.call("get_router")
	if router == null or not router.call("is_transitioning"):
		return  # another router's swap
	_connect_encounter()
	_sync()
	_serial += 1
	_apply_repeat_bubble_later(_serial)


func _on_encounter_completed(_encounter_id: String, _outcome: String, _tags: PackedStringArray) -> void:
	_sync()
	# The controller silenced her bubble just before emitting this (D-074), and her state is already stored: the
	# short repeat bubble goes on one frame later, so coming near her again in this same visit says "Hi again!".
	_apply_repeat_bubble_later(_serial)


## Records the finished encounter, once (NpcEncounterMemory.sync is idempotent). True when it wrote.
func _sync() -> bool:
	var ids: Dictionary = _encounter_ids()
	if ids.is_empty():
		return false
	return NpcEncounterMemory.sync(get_memory(), _state(), ids["npc"], ids["encounter"])


## One process frame after a scene change: a completed encounter's NPC gets her short repeat bubble, over the
## silence the encounter director applied during the same scene change.
func _apply_repeat_bubble_later(serial: int) -> void:
	if not is_inside_tree():
		return
	# A one-shot connection, not an await: it is dropped with this node, so freeing the wiring (or its director)
	# while it waits can never resume a dead instance.
	get_tree().process_frame.connect(_apply_repeat_bubble.bind(serial), CONNECT_ONE_SHOT)


func _apply_repeat_bubble(serial: int) -> void:
	if serial != _serial or not is_inside_tree():
		return
	_apply_petting_bubbles()
	var ids: Dictionary = _encounter_ids()
	var director: Node = _npc_director()
	var known: Object = _npc_db()
	if ids.is_empty() or director == null or known == null:
		return
	if not _state().call("is_encounter_completed", ids["encounter"]) or not known.call("has", ids["npc"]):
		return
	var bubble: String = str(known.call("get_def", ids["npc"]).get("repeat_notice_bubble", ""))
	if bubble.is_empty():
		return
	var npc: Variant = director.call("get_npc", ids["npc"])
	if is_instance_valid(npc) and npc is Node and not (npc as Node).is_queued_for_deletion() \
			and (npc as Node).has_method("set_notice_bubble"):
		(npc as Node).call("set_notice_bubble", bubble)


# --- Item 5: petting scenes -------------------------------------------------------------------------------------

## The presenter NpcPetting calls once, right after a NEW petting record: the puppy's emote, then her repeat bubble.
func _present_petting(result: Dictionary) -> void:
	var emote: String = str(result.get("emote", ""))
	var dog: Node = _puppy()
	if dog != null and not emote.is_empty() and dog.has_method("react"):
		dog.call("react", emote)
	_apply_petting_bubbles()


## Every NPC whose petting event is completed shows her repeat_notice_bubble (if her def has one).
func _apply_petting_bubbles() -> void:
	var director: Node = _npc_director()
	var known: Object = _npc_db()
	if director == null or known == null:
		return
	for npc_id: String in get_petting().list_ids():
		if not known.call("has", npc_id):
			continue
		var completed: Array = get_memory().get_record(npc_id).get("completed", [])
		if not get_petting().get_event_id(npc_id) in completed:
			continue
		var bubble: String = str(known.call("get_def", npc_id).get("repeat_notice_bubble", ""))
		var npc: Variant = director.call("get_npc", npc_id)
		if bubble.is_empty() or not is_instance_valid(npc) or not npc is Node or (npc as Node).is_queued_for_deletion() \
				or not (npc as Node).has_method("set_notice_bubble"):
			continue
		(npc as Node).call("set_notice_bubble", bubble)


## The player's puppy: the injected one, else Main's, else null.
func _puppy() -> Node:
	if puppy != null:
		return puppy if is_instance_valid(puppy) else null
	var main: Node = _main()
	if main == null or not main.has_method("get_puppy"):
		return null
	var found: Variant = main.call("get_puppy")
	return found if found is Node and is_instance_valid(found) else null


## {encounter, npc} from the encounter director's data, or {} when there is no encounter director or it cannot
## say (its data failed to load).
func _encounter_ids() -> Dictionary:
	var director: Node = _encounter_director()
	if director == null or not director.has_method("get_db"):
		return {}
	var data: Object = director.call("get_db")
	if data == null or not data.has_method("get_encounter_id") or not data.has_method("get_npc_id"):
		return {}
	var encounter_id: String = str(data.call("get_encounter_id"))
	var npc_id: String = str(data.call("get_npc_id"))
	if encounter_id.is_empty() or npc_id.is_empty():
		return {}
	return {"encounter": encounter_id, "npc": npc_id}


func _connect_encounter() -> void:
	var director: Node = _encounter_director()
	if director == null or director == _encounter or not director.has_signal("encounter_completed"):
		return
	_disconnect_encounter()
	_encounter = director
	if not director.is_connected("encounter_completed", _on_encounter_completed):
		director.connect("encounter_completed", _on_encounter_completed)
	if not director.is_connected("tree_exiting", _on_encounter_exiting):
		director.connect("tree_exiting", _on_encounter_exiting)


func _on_encounter_exiting() -> void:
	_disconnect_encounter()


func _disconnect_encounter() -> void:
	var director: Node = _encounter
	_encounter = null
	if director == null or not is_instance_valid(director):
		return
	if director.is_connected("encounter_completed", _on_encounter_completed):
		director.disconnect("encounter_completed", _on_encounter_completed)
	if director.is_connected("tree_exiting", _on_encounter_exiting):
		director.disconnect("tree_exiting", _on_encounter_exiting)


# --- Safe lookups -----------------------------------------------------------------------------------------------

func _state() -> Object:
	return state if state != null and is_instance_valid(state) else GameState


## The NpcDirector this node is a child of (anything with get_router), or null.
func _npc_director() -> Node:
	var parent: Node = get_parent()
	return parent if parent != null and parent.has_method("get_router") and parent.has_method("get_npc") else null


## The node above the NpcDirector (Main in production), or null.
func _main() -> Node:
	var director: Node = _npc_director()
	return director.get_parent() if director != null else null


func _dialogue_director() -> Node:
	if dialogue_director != null:
		return dialogue_director if is_instance_valid(dialogue_director) else null
	var main: Node = _main()
	if main == null or not main.has_method("get_dialogue_director"):
		return null
	var found: Variant = main.call("get_dialogue_director")
	return found if found is Node and is_instance_valid(found) else null


func _encounter_director() -> Node:
	if encounter_director != null:
		return encounter_director if is_instance_valid(encounter_director) else null
	var main: Node = _main()
	if main == null or not main.has_method("get_encounter_director"):
		return null
	var found: Variant = main.call("get_encounter_director")
	return found if found is Node and is_instance_valid(found) else null


func _npc_db() -> Object:
	if npc_db != null:
		return npc_db if is_instance_valid(npc_db) else null
	var director: Node = _npc_director()
	return director.call("get_db") if director != null else null

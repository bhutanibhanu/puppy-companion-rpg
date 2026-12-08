## NPC memory (npc-m2 T1-T6; design.md §3, §4, §5; spec 03 §4; DECISIONS D-014, D-017, D-027).
## One record per NPC in `GameState.npcs[npc_id]`, owned by the npc lane (lanes.md §3). This
## script is the reader (T1) and the write path with its writers `record_met` (T2),
## `raise_familiarity` (T3), `record_interaction` (T4, with the concern rules of T5) and
## `acknowledge` (T5), plus the variant picker `select_variant` (T6, a pure read).
## A RefCounted, not an autoload (D-004). Reference it as
## `const NpcMemory := preload("res://scripts/npc/npc_memory.gd")` (D-017). Deterministic: no
## RNG, no nodes (D-014).
##
## Construction: `NpcMemory.new(state = GameState, events = Events)`. `state` is anything with a
## `npcs: Dictionary`, `events` anything with the `Events` signals. A null argument means the
## autoload of that name. Tests inject fresh instances
## (`preload("res://scripts/core/game_state.gd").new()`, `.../events.gd`) and never touch the
## autoloads' state.
##
## Record shape (design §3), what get_record returns:
##   {met: bool,                  # the player has spoken with this NPC
##    interactions: int,          # distinct recorded interactions (0 .. MAX_INTERACTIONS)
##    completed: Array[String],   # event ids already recorded (the dedupe guard)
##    relationship: String,       # "stranger" | "acquaintance" | "familiar" | "friendly"
##    tags: Array[String],        # unique, first-seen order
##    last_outcome: Dictionary,   # {} or {id: String, tone: String}
##    concerns: Dictionary,       # concern id -> {status: "open"|"resolved", acknowledged: bool}
##    familiarity: Dictionary}    # subject id -> "unfamiliar"|"met"|"comfortable" (the PUPPY's)
## "familiar" and "friendly" are reserved names with no rules: they are readable when stored and
## nothing writes them. An ABSENT record means "never met"; a read never creates one.
## Learned names are knowledge, not data (owner decision 3): memory holds only the tags
## `learned_puppy_name` / `learned_player_name`, never the names themselves.
##
## Reads (all take an NPC id matching ID_PATTERN; unknown NPC -> the default shown):
##   get_record(id)                 normalized DEEP COPY; the default record for an unknown NPC
##   has_met(id)                    false
##   get_relationship(id)           "stranger"
##   has_tag(id, tag)               false
##   knows_puppy_name(id)           false   (has_tag TAG_LEARNED_PUPPY_NAME)
##   knows_player_name(id)          false   (has_tag TAG_LEARNED_PLAYER_NAME)
##   get_last_outcome(id)           {}      (a copy)
##   get_concerns(id)               {}      (a copy)
##   get_familiarity(id, subject)   "unfamiliar"
##   select_variant(id)             {variant: "first_meeting"} (see "Variants" below)
##   get_errors()                   messages for rejected calls, in order
##
## Writes (T2). Every write validates first, builds the new record on a normalized COPY of the
## stored one (so unknown extra keys are kept), and stores it with ONE assignment
## `state.npcs[id] = record` (D-027: never half-applied). Only after that assignment does it emit
## `events.npc_event_recorded(id, tag)`, once per newly added tag, in the order added. A
## rejected or no-op call stores nothing and emits nothing; a tag already on the record is never
## emitted again. A write stores the normalized form of the record.
##   record_met(id) -> bool         true when it recorded the first meeting: met = true, tag
##                                  "met_player" added, relationship "stranger" -> "acquaintance"
##                                  (a stored "familiar"/"friendly" is never touched),
##                                  interactions stays as it was (0 for a new NPC). Emits
##                                  npc_event_recorded(id, "met_player") once. False, with no
##                                  change and no signal, when the NPC is already met (a repeat
##                                  call, or met another way). A bad id returns false and records
##                                  an error in get_errors().
##   raise_familiarity(id, subject, level) -> bool
##                                  the PUPPY's familiarity with `subject` (a person or dog id,
##                                  e.g. "emma", "cooper"), raise-only. Levels in order:
##                                  unfamiliar < met < comfortable; an absent subject counts as
##                                  "unfamiliar". A level above the stored one is stored and
##                                  returns true, other subjects untouched. A level equal to or
##                                  below it returns false and changes nothing (no error: that is
##                                  the raise-only rule; this includes "unfamiliar" for an absent
##                                  subject, which creates nothing). An invalid NPC id, subject or
##                                  level returns false, writes nothing, and records an error
##                                  naming the field ("id", "subject" or "level"). It changes only
##                                  `familiarity` (never met, relationship, tags or interactions;
##                                  an NPC with no entry gets the default record plus the
##                                  familiarity) and emits no signal. T4's `record_interaction`
##                                  applies each of its `familiarity` entries with the same rule
##                                  through the static helper `raise_familiarity_in`.
##
##   record_interaction(id, interaction) -> bool
##                                  records one finished interaction (the S7 entry point).
##                                  `interaction` is a Dictionary with exactly these keys, any
##                                  other key rejects the call whole:
##                                    event_id: String, required, non-empty (the dedupe key)
##                                    outcome: String, required, non-empty
##                                    tone: String, required, "positive" | "calm" | "stressful"
##                                    tags: Array of snake_case Strings (ID_PATTERN), optional,
##                                      default []
##                                    familiarity: Dictionary {subject id: level}, optional,
##                                      default {}; ids and levels as for raise_familiarity
##                                    resolves: Array of snake_case Strings, optional (npc-m3, D-111). Concern
##                                      ids this SAME interaction closes, recorded atomically with it: each is
##                                      stored as {resolved, acknowledged false} in the one store, so the
##                                      recovery line is due once. Each id must be this interaction's own
##                                      `concern` (opened and closed together: a stressful encounter the
##                                      player already recovered from) or a concern that is open on the record
##                                      right now; any other id (unknown, already resolved) rejects the whole
##                                      call, writing nothing. Concerns that are not named are never touched
##                                      (unlike a calm or positive tone, which resolves every open one).
##                                      The outcome and tone are recorded as sent, and the interaction counts
##                                      once. Omitted or [] changes nothing: a call without it behaves as in
##                                      npc-m2.
##                                    concern: String, optional. Omitted or "" means "no
##                                      concern" and is valid (owner clarification); any other
##                                      value that is not a snake_case String is rejected. A
##                                      non-empty concern is also rejected when `tone` is not
##                                      "stressful", and when it is itself a BOUNDARY_TAGS id
##                                      (a boundary is never a concern). See "Concerns" below.
##                                  Validation runs first and a bad call (invalid NPC id, a bad
##                                  or missing field, an unknown key) returns false, writes
##                                  nothing, emits nothing, and records an error naming the
##                                  field (the key, for an unknown one). Then, when `event_id`
##                                  is already in the record's `completed`, it returns false and
##                                  changes nothing (a replay is not an error and does not even
##                                  raise familiarity). Otherwise it sets met = true, appends
##                                  `event_id` to `completed`, adds 1 to `interactions` (saturating
##                                  at MAX_INTERACTIONS, so it never wraps negative), sets
##                                  `last_outcome` = {id: outcome, tone: tone}, appends the new
##                                  tags (unique, first-seen order; "met_player" first when the
##                                  NPC was not met yet and lacks the tag), moves "stranger" to
##                                  "acquaintance" (nothing ever lowers a relationship; a
##                                  stored "familiar"/"friendly" is untouched), applies each
##                                  familiarity entry raise-only (an equal or lower level is a
##                                  no-op, not an error), stores the record once, and returns
##                                  true. It emits npc_event_recorded(id, tag) once per newly
##                                  added tag, in stored order, after the record is stored;
##                                  never for a tag already present, and a tag listed twice in
##                                  one interaction is stored and emitted once. Concern effects
##                                  are applied in the same single store (see "Concerns").
##
##   acknowledge(id, concern_id) -> bool
##                                  marks a concern's line as delivered. On an open or a resolved
##                                  concern that is not yet acknowledged it sets
##                                  `acknowledged = true` (status unchanged), stores the record
##                                  once and returns true. It returns false, changes nothing and
##                                  records "npc '<id>': concern: <reason>" in get_errors() (and
##                                  push_error) when the concern is unknown (including an NPC
##                                  with no entry, which is NOT created) or already acknowledged.
##                                  An invalid NPC id or concern id is rejected the same way. It
##                                  touches only that one concern's `acknowledged` (never met,
##                                  relationship, tags, interactions, completed or last_outcome)
##                                  and emits nothing (no tags).
##
## Concerns (design §4, §5; owner decision 2). A concern comes ONLY from an explicit `concern`
## id sent with tone "stressful". Tags never open a concern, and nothing lowers a relationship.
## BOUNDARY_TAGS ("greeting_declined_politely", "requested_more_space") are ordinary tags: a
## decline alone opens nothing and costs nothing. For a valid, new interaction:
##  - tone "stressful" + non-empty concern X: concerns[X] = {open, acknowledged false}. This also
##    resets a resolved or acknowledged X; other concerns are untouched.
##  - tone "positive" or "calm": EVERY open concern becomes {resolved, acknowledged false};
##    concerns already resolved stay exactly as they are (acknowledged kept).
##  - tone "stressful" with no concern: records outcome and tags, resolves nothing.
##  - Mixed case, valid: {tone "stressful", concern "puppy_overwhelmed", tags
##    ["puppy_became_overwhelmed", "requested_more_space"]} stores the open concern AND both tags,
##    emits both signals in tag order, and keeps or sets "acquaintance".
##
## Variants (T6; design §5; spec 06 §2.5). `select_variant(id) -> Dictionary` returns the FIRST
## variant that applies, always as a Dictionary with a `variant` key (one of VARIANTS):
##   1. "concern_open"      some concern is open and not acknowledged (the check-in line).
##                          Also `concern: <concern id>`.
##   2. "concern_resolved"  some concern is resolved and not acknowledged (the recovery line,
##                          due once). Also `concern: <concern id>`.
##   3. "outcome"           `last_outcome` is non-empty. Also `outcome: <outcome id>` and
##                          `tone: <its tone>` (the latest interaction's).
##   4. "met"               met, and no outcome recorded.
##   5. "first_meeting"     otherwise (never met, or an unknown NPC).
## When several concerns qualify at the same level, the lowest id in sorted order is returned.
## An invalid NPC id returns {variant: "first_meeting"} and records the usual get_errors()
## message. The call is deterministic, built on get_record's normalized copy, and never writes
## and never emits. The dialogue rules (a later task) reuse VARIANTS.
##
## Every returned collection is a copy: mutating it never changes `state.npcs`, and later
## changes to `state.npcs` never change a copy already returned.
##
## Normalization (static normalize_record(raw) -> Dictionary, reused by the write path): the raw
## value is never trusted, since a JSON round trip turns every number into a float and a hand
## edited or older save can hold anything. A non-Dictionary raw gives the default record.
##  - met: a bool, else false.
##  - interactions: an int, or an integral float (3.0 -> 3), and >= 0, else 0. A value above
##    MAX_INTERACTIONS (1,000,000) reads as MAX_INTERACTIONS: a float is clamped BEFORE it is
##    converted to an int (1e30 is never converted unchecked), so a stored 9223372036854775807
##    reads as MAX_INTERACTIONS. A negative, non-integral, non-finite or non-number value reads 0.
##  - completed: an Array; keeps its non-empty Strings in order, drops the rest.
##  - relationship: one of RELATIONSHIPS, else "stranger".
##  - tags: an Array; keeps non-empty Strings, unique, first-seen order.
##  - last_outcome: {id, tone} when it is a Dictionary with a non-empty String id and a tone in
##    TONES, else {}. Other keys in it are dropped.
##  - concerns: keeps an entry only when the key is a valid id and the value is a Dictionary with
##    status in CONCERN_STATUSES and a bool `acknowledged`; the entry is rebuilt as exactly
##    {status, acknowledged}.
##  - familiarity: keeps an entry only when the subject is a valid id and the level is in
##    FAMILIARITY_LEVELS.
##  - Any other key is kept as is (a deep copy), for forward compatibility. A field that is
##    wrong-typed or missing falls back to its default.
##
## Errors (D-027): a bad NPC id (empty, or not matching ID_PATTERN) or a bad subject returns the
## defaults, is push_error'ed, and is recorded in get_errors() as
## "npc '<id>': <field>: <problem>". Nothing is ever stored by a read.
extends RefCounted

const Self := preload("res://scripts/npc/npc_memory.gd")

## NPC ids, subject ids, concern ids: snake_case. (Checked by hand in is_valid_id so a trailing
## newline can't slip through the regex `$`.)
const ID_PATTERN: String = "^[a-z][a-z0-9_]*$"
## The most `interactions` a record can hold. A larger stored value reads as this, and recording
## an interaction on a record at this count leaves it here (the count saturates, never wraps).
const MAX_INTERACTIONS: int = 1000000
const TAG_LEARNED_PUPPY_NAME: String = "learned_puppy_name"
const TAG_LEARNED_PLAYER_NAME: String = "learned_player_name"
const TAG_MET_PLAYER: String = "met_player"

## The variant names select_variant can return, in priority order (highest first).
const VARIANT_CONCERN_OPEN: String = "concern_open"
const VARIANT_CONCERN_RESOLVED: String = "concern_resolved"
const VARIANT_OUTCOME: String = "outcome"
const VARIANT_MET: String = "met"
const VARIANT_FIRST_MEETING: String = "first_meeting"
const VARIANTS: Array[String] = [
	"concern_open", "concern_resolved", "outcome", "met", "first_meeting"]

const RELATIONSHIP_STRANGER: String = "stranger"
const RELATIONSHIP_ACQUAINTANCE: String = "acquaintance"
## Reserved: readable when stored, never written, no rules.
const RELATIONSHIP_FAMILIAR: String = "familiar"
const RELATIONSHIP_FRIENDLY: String = "friendly"
const RELATIONSHIPS: Array[String] = ["stranger", "acquaintance", "familiar", "friendly"]

const TONE_POSITIVE: String = "positive"
const TONE_CALM: String = "calm"
const TONE_STRESSFUL: String = "stressful"
const TONES: Array[String] = ["positive", "calm", "stressful"]

const CONCERN_OPEN: String = "open"
const CONCERN_RESOLVED: String = "resolved"
const CONCERN_STATUSES: Array[String] = ["open", "resolved"]

## Tags for a player's boundary (a polite decline, a request for space). They are never a
## concern, never a penalty: a concern id may not be one of these (T5).
const BOUNDARY_TAGS: Array[String] = ["greeting_declined_politely", "requested_more_space"]

## In order, lowest first.
const FAMILIARITY_UNFAMILIAR: String = "unfamiliar"
const FAMILIARITY_MET: String = "met"
const FAMILIARITY_COMFORTABLE: String = "comfortable"
const FAMILIARITY_LEVELS: Array[String] = ["unfamiliar", "met", "comfortable"]

## The keys record_interaction accepts; any other key rejects the call.
const INTERACTION_KEYS: Array[String] = [
	"event_id", "outcome", "tone", "tags", "concern", "familiarity", "resolves"]

var _state: Object = null
var _events: Object = null
var _errors: PackedStringArray = []


func _init(state: Object = null, events: Object = null) -> void:
	_state = state if state != null else GameState
	_events = events if events != null else Events


# --- Reads ---

## The normalized record for `id` as a deep copy: the defaults for an unknown NPC (which is not
## stored). A bad id returns the defaults and records an error.
func get_record(id: String) -> Dictionary:
	if not _check_id(id, "id"):
		return default_record()
	var raw: Variant = _state.npcs.get(id)
	return Self.normalize_record(raw)


func has_met(id: String) -> bool:
	return get_record(id)["met"]


func get_relationship(id: String) -> String:
	return get_record(id)["relationship"]


func has_tag(id: String, tag: String) -> bool:
	return tag in get_record(id)["tags"]


func knows_puppy_name(id: String) -> bool:
	return has_tag(id, TAG_LEARNED_PUPPY_NAME)


func knows_player_name(id: String) -> bool:
	return has_tag(id, TAG_LEARNED_PLAYER_NAME)


## {} or {id, tone}.
func get_last_outcome(id: String) -> Dictionary:
	return get_record(id)["last_outcome"]


## concern id -> {status, acknowledged}.
func get_concerns(id: String) -> Dictionary:
	return get_record(id)["concerns"]


## The PUPPY's familiarity with `subject` (a person or dog id, such as "emma" or "cooper"),
## "unfamiliar" when nothing is stored. A bad `subject` returns "unfamiliar" and records an
## error.
func get_familiarity(id: String, subject: String) -> String:
	var record: Dictionary = get_record(id)
	if not _check_id(subject, "subject", id):
		return FAMILIARITY_UNFAMILIAR
	return record["familiarity"].get(subject, FAMILIARITY_UNFAMILIAR)


## The conversation variant for `id`: the first that applies of concern_open, concern_resolved,
## outcome, met, first_meeting (see "Variants" in the header). Never writes, never emits. A bad
## id returns {variant: "first_meeting"} and records an error.
func select_variant(id: String) -> Dictionary:
	if not _check_id(id, "id"):
		return {"variant": VARIANT_FIRST_MEETING}
	var record: Dictionary = get_record(id)
	var concerns: Dictionary = record["concerns"]
	var concern_ids: Array = concerns.keys()
	concern_ids.sort()
	for status: String in [CONCERN_OPEN, CONCERN_RESOLVED]:
		for concern_id: String in concern_ids:
			var entry: Dictionary = concerns[concern_id]
			if entry["status"] == status and not entry["acknowledged"]:
				var variant: String = VARIANT_CONCERN_OPEN if status == CONCERN_OPEN \
						else VARIANT_CONCERN_RESOLVED
				return {"variant": variant, "concern": concern_id}
	var last: Dictionary = record["last_outcome"]
	if not last.is_empty():
		return {"variant": VARIANT_OUTCOME, "outcome": last["id"], "tone": last["tone"]}
	if record["met"]:
		return {"variant": VARIANT_MET}
	return {"variant": VARIANT_FIRST_MEETING}


## Every message recorded for a rejected call, in order. Empty when nothing was rejected.
func get_errors() -> PackedStringArray:
	return _errors.duplicate()


# --- Writes ---

## Records the first meeting. Returns true only when it changed the record (see the header).
func record_met(id: String) -> bool:
	if not _check_id(id, "id"):
		return false
	var record: Dictionary = get_record(id)
	if record["met"]:
		return false
	record["met"] = true
	var added: Array[String] = []
	if not TAG_MET_PLAYER in record["tags"]:
		record["tags"].append(TAG_MET_PLAYER)
		added.append(TAG_MET_PLAYER)
	if record["relationship"] == RELATIONSHIP_STRANGER:
		record["relationship"] = RELATIONSHIP_ACQUAINTANCE
	_commit(id, record, added)
	return true


## Raises the puppy's familiarity with `subject` (see the header). Returns true only when it
## changed the record.
func raise_familiarity(id: String, subject: String, level: String) -> bool:
	if not _check_id(id, "id"):
		return false
	if not _check_id(subject, "subject", id):
		return false
	if not _check_level(level, id):
		return false
	var record: Dictionary = get_record(id)
	if not Self.raise_familiarity_in(record, subject, level):
		return false
	_commit(id, record, [] as Array[String])
	return true


## Records one interaction (see the header). Returns true only when it changed the record.
func record_interaction(id: String, interaction: Dictionary) -> bool:
	if not _check_id(id, "id"):
		return false
	if not _validate_interaction(id, interaction):
		return false
	var event_id: String = interaction["event_id"]
	var record: Dictionary = get_record(id)
	if event_id in record["completed"]:
		return false
	var added: Array[String] = []
	if not record["met"] and not TAG_MET_PLAYER in record["tags"]:
		added.append(TAG_MET_PLAYER)
	for tag: String in interaction.get("tags", []):
		if not tag in record["tags"] and not tag in added:
			added.append(tag)
	record["met"] = true
	record["completed"].append(event_id)
	record["interactions"] = mini(record["interactions"] + 1, MAX_INTERACTIONS)
	record["last_outcome"] = {"id": interaction["outcome"], "tone": interaction["tone"]}
	record["tags"].append_array(added)
	if record["relationship"] == RELATIONSHIP_STRANGER:
		record["relationship"] = RELATIONSHIP_ACQUAINTANCE
	var familiarity: Dictionary = interaction.get("familiarity", {})
	for subject: String in familiarity:
		Self.raise_familiarity_in(record, subject, familiarity[subject])
	var own_concern: String = interaction.get("concern", "")
	var resolves: Array = interaction.get("resolves", [])
	var problem: String = Self.check_resolves(record, own_concern, resolves)
	if not problem.is_empty():
		_reject(id, "resolves", problem)  # nothing is stored yet: the record is a copy
		return false
	Self.apply_concern_rules(record, interaction["tone"], own_concern)
	Self.apply_resolves(record, resolves)
	_commit(id, record, added)
	return true


## Marks a concern's line as delivered (see the header). Returns true only when it changed the
## record.
func acknowledge(id: String, concern_id: String) -> bool:
	if not _check_id(id, "id"):
		return false
	if not _check_id(concern_id, "concern", id):
		return false
	var record: Dictionary = get_record(id)
	var concerns: Dictionary = record["concerns"]
	if not concerns.has(concern_id):
		_reject(id, "concern", "unknown concern '%s'" % concern_id)
		return false
	if concerns[concern_id]["acknowledged"]:
		_reject(id, "concern", "concern '%s' is already acknowledged" % concern_id)
		return false
	concerns[concern_id]["acknowledged"] = true
	_commit(id, record, [] as Array[String])
	return true


# --- Record shape (static, reusable by the write path) ---

## The raise-only rule on a record being built (a normalized copy, never the stored one).
## `subject` and `level` must already be validated. Stores `level` in `record["familiarity"]`
## and returns true only when it is above the current level (absent counts as "unfamiliar");
## an equal or lower level changes nothing and returns false. Touches nothing else, and emits
## nothing. `record_interaction` (T4) calls this once per `familiarity` entry.
static func raise_familiarity_in(record: Dictionary, subject: String, level: String) -> bool:
	var familiarity: Dictionary = record["familiarity"]
	var current: String = familiarity.get(subject, FAMILIARITY_UNFAMILIAR)
	if FAMILIARITY_LEVELS.find(level) <= FAMILIARITY_LEVELS.find(current):
		return false
	familiarity[subject] = level
	return true


## The concern life cycle on a record being built (a normalized copy, never the stored one).
## `tone` and `concern` must already be validated (stressful-only, never a boundary tag).
## Stressful + non-empty `concern`: that concern becomes {open, acknowledged false} (resetting an
## old one, other concerns untouched). Positive or calm: every open concern becomes
## {resolved, acknowledged false}; resolved ones are left exactly as they are. Stressful with no
## concern: nothing. Touches only `record["concerns"]`.
static func apply_concern_rules(record: Dictionary, tone: String, concern: String) -> void:
	var concerns: Dictionary = record["concerns"]
	if tone == TONE_STRESSFUL:
		if not concern.is_empty():
			concerns[concern] = {"status": CONCERN_OPEN, "acknowledged": false}
		return
	for key: String in concerns:
		if concerns[key]["status"] == CONCERN_OPEN:
			concerns[key] = {"status": CONCERN_RESOLVED, "acknowledged": false}


## The reason a `resolves` list cannot be applied to `record` (BEFORE apply_concern_rules), or "" when
## it can. Each id must be `own_concern` (opened by the same interaction) or currently open on the record.
static func check_resolves(record: Dictionary, own_concern: String, resolves: Array) -> String:
	var concerns: Dictionary = record["concerns"]
	for concern: Variant in resolves:
		var key: String = str(concern)
		if key == own_concern and not own_concern.is_empty():
			continue
		if concerns.has(key) and concerns[key]["status"] == CONCERN_OPEN:
			continue
		return "concern '%s' is neither opened by this interaction nor open now" % key
	return ""


## Closes the named concerns on a record being built (after apply_concern_rules): each becomes
## {resolved, acknowledged false}. The caller already ran check_resolves. Touches only `concerns`.
static func apply_resolves(record: Dictionary, resolves: Array) -> void:
	var concerns: Dictionary = record["concerns"]
	for concern: Variant in resolves:
		concerns[str(concern)] = {"status": CONCERN_RESOLVED, "acknowledged": false}


## A fresh default record (what an unknown NPC reads as).
static func default_record() -> Dictionary:
	return {
		"met": false,
		"interactions": 0,
		"completed": [] as Array[String],
		"relationship": RELATIONSHIP_STRANGER,
		"tags": [] as Array[String],
		"last_outcome": {},
		"concerns": {},
		"familiarity": {},
	}


## True for a String matching ID_PATTERN (snake_case, starts with a letter).
static func is_valid_id(value: Variant) -> bool:
	if not value is String or value.is_empty():
		return false
	var text: String = value
	for i in text.length():
		var code: int = text.unicode_at(i)
		var is_lower: bool = code >= 97 and code <= 122
		var is_digit: bool = code >= 48 and code <= 57
		if i == 0:
			if not is_lower:
				return false
		elif not (is_lower or is_digit or code == 95):
			return false
	return true


## The normalized form of `raw` (see the header). Always a new Dictionary that shares nothing
## with `raw`. A non-Dictionary `raw` gives the default record.
static func normalize_record(raw: Variant) -> Dictionary:
	if not raw is Dictionary:
		return default_record()
	var d: Dictionary = raw
	var out: Dictionary = d.duplicate(true)  # unknown keys survive, as copies
	out["met"] = d.get("met") if d.get("met") is bool else false
	out["interactions"] = _normalize_count(d.get("interactions"))
	out["completed"] = _normalize_strings(d.get("completed"), false)
	out["relationship"] = _normalize_relationship(d.get("relationship"))
	out["tags"] = _normalize_strings(d.get("tags"), true)
	out["last_outcome"] = _normalize_outcome(d.get("last_outcome"))
	out["concerns"] = _normalize_concerns(d.get("concerns"))
	out["familiarity"] = _normalize_familiarity(d.get("familiarity"))
	return out


# --- Normalization pieces ---

## An int in 0 .. MAX_INTERACTIONS from an int or an integral float, else 0. Anything above the
## bound reads as the bound; a float is clamped before the int conversion.
static func _normalize_count(value: Variant) -> int:
	if value is int:
		return clampi(value, 0, MAX_INTERACTIONS)
	if value is float and is_finite(value) and value == floorf(value):
		return int(clampf(value, 0.0, float(MAX_INTERACTIONS)))
	return 0


static func _normalize_strings(value: Variant, unique: bool) -> Array[String]:
	var out: Array[String] = []
	if not value is Array:
		return out
	for item: Variant in value:
		if item is String and not item.is_empty() and not (unique and item in out):
			out.append(item)
	return out


static func _normalize_relationship(value: Variant) -> String:
	if value is String and value in RELATIONSHIPS:
		return value
	return RELATIONSHIP_STRANGER


static func _normalize_outcome(value: Variant) -> Dictionary:
	if not value is Dictionary:
		return {}
	var outcome_id: Variant = value.get("id")
	var tone: Variant = value.get("tone")
	if outcome_id is String and not outcome_id.is_empty() and tone is String and tone in TONES:
		return {"id": outcome_id, "tone": tone}
	return {}


static func _normalize_concerns(value: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not value is Dictionary:
		return out
	for key: Variant in value:
		var entry: Variant = value[key]
		if not is_valid_id(key) or not entry is Dictionary:
			continue
		var status: Variant = entry.get("status")
		var acknowledged: Variant = entry.get("acknowledged")
		if status is String and status in CONCERN_STATUSES and acknowledged is bool:
			out[key] = {"status": status, "acknowledged": acknowledged}
	return out


static func _normalize_familiarity(value: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not value is Dictionary:
		return out
	for key: Variant in value:
		var level: Variant = value[key]
		if is_valid_id(key) and level is String and level in FAMILIARITY_LEVELS:
			out[key] = level
	return out


# --- Write helper ---

## The one place a record is stored. `id` is already validated, `record` is a fully built NEW
## record (made from get_record's copy), `added_tags` the tags this write newly added, in order.
## Stores with a single assignment, and only afterwards emits one npc_event_recorded per tag.
func _commit(id: String, record: Dictionary, added_tags: Array[String]) -> void:
	_state.npcs[id] = record
	for tag: String in added_tags:
		_events.npc_event_recorded.emit(id, tag)


# --- Errors ---

## True when `value` is a valid id. Otherwise records "npc '<npc>': <field>: <problem>" and
## returns false. `npc` defaults to `value` (the NPC id check itself).
func _check_id(value: String, field: String, npc: String = "") -> bool:
	if is_valid_id(value):
		return true
	var who: String = value if npc.is_empty() and field == "id" else npc
	var problem: String
	if value.is_empty():
		problem = "must not be empty"
	else:
		problem = "must match %s, got \"%s\"" % [ID_PATTERN, value]
	var message: String = "npc '%s': %s: %s" % [who, field, problem]
	_errors.append(message)
	push_error("NpcMemory: " + message)
	return false


## True when `level` is one of FAMILIARITY_LEVELS. Otherwise records
## "npc '<npc>': level: <problem>" and returns false.
func _check_level(level: String, npc: String) -> bool:
	if level in FAMILIARITY_LEVELS:
		return true
	var message: String = "npc '%s': level: must be one of %s, got \"%s\"" % [
			npc, ", ".join(FAMILIARITY_LEVELS), level]
	_errors.append(message)
	push_error("NpcMemory: " + message)
	return false


## True when `interaction` is well formed (see the header). Otherwise records the first problem
## found as "npc '<id>': <field>: <problem>" and returns false. Checks only shape; nothing is
## stored. `id` is already validated.
func _validate_interaction(id: String, interaction: Dictionary) -> bool:
	for key: Variant in interaction:
		if not key is String or not key in INTERACTION_KEYS:
			return _reject(id, str(key), "unknown key (allowed: %s)" % ", ".join(INTERACTION_KEYS))
	for field: String in ["event_id", "outcome"]:
		var value: Variant = interaction.get(field)
		if not value is String or value.is_empty():
			return _reject(id, field, "must be a non-empty String, got %s" % _show(value))
	var tone: Variant = interaction.get("tone")
	if not tone is String or not tone in TONES:
		return _reject(id, "tone", "must be one of %s, got %s" % [", ".join(TONES), _show(tone)])
	if interaction.has("tags"):
		var tags: Variant = interaction["tags"]
		if not tags is Array:
			return _reject(id, "tags", "must be an Array of snake_case Strings, got %s" % _show(tags))
		for tag: Variant in tags:
			if not is_valid_id(tag):
				return _reject(id, "tags", "each tag must match %s, got %s" % [ID_PATTERN, _show(tag)])
	if interaction.has("familiarity"):
		var familiarity: Variant = interaction["familiarity"]
		if not familiarity is Dictionary:
			return _reject(id, "familiarity",
					"must be a Dictionary of subject id -> level, got %s" % _show(familiarity))
		for subject: Variant in familiarity:
			if not is_valid_id(subject):
				return _reject(id, "familiarity",
						"subject must match %s, got %s" % [ID_PATTERN, _show(subject)])
			var level: Variant = familiarity[subject]
			if not level is String or not level in FAMILIARITY_LEVELS:
				return _reject(id, "familiarity", "level for '%s' must be one of %s, got %s" % [
						subject, ", ".join(FAMILIARITY_LEVELS), _show(level)])
	if interaction.has("resolves"):
		var resolves: Variant = interaction["resolves"]
		if not resolves is Array:
			return _reject(id, "resolves", "must be an Array of snake_case concern ids, got %s" % _show(resolves))
		for concern_id: Variant in resolves:
			if not is_valid_id(concern_id):
				return _reject(id, "resolves", "each concern id must match %s, got %s" % [
						ID_PATTERN, _show(concern_id)])
	if interaction.has("concern"):
		var concern: Variant = interaction["concern"]
		# Omitted or "" means "no concern" (owner clarification); anything else must be an id.
		if not (concern is String and concern.is_empty()) and not is_valid_id(concern):
			return _reject(id, "concern",
					"must be omitted, \"\" or match %s, got %s" % [ID_PATTERN, _show(concern)])
		if concern is String and not concern.is_empty():
			if tone != TONE_STRESSFUL:
				return _reject(id, "concern",
						"needs tone \"%s\" (only genuine distress opens a concern), got \"%s\"" % [
						TONE_STRESSFUL, tone])
			if concern in BOUNDARY_TAGS:
				return _reject(id, "concern",
						"'%s' is a boundary tag and a boundary is never a concern (%s)" % [
						concern, ", ".join(BOUNDARY_TAGS)])
	return true


## Records "npc '<npc>': <field>: <problem>", push_errors it, and returns false.
func _reject(npc: String, field: String, problem: String) -> bool:
	var message: String = "npc '%s': %s: %s" % [npc, field, problem]
	_errors.append(message)
	push_error("NpcMemory: " + message)
	return false


## A short printable form of any value for an error message.
static func _show(value: Variant) -> String:
	return var_to_str(value).replace("\n", " ")

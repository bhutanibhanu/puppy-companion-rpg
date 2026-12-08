## S7: a finished encounter becomes ONE memory record for the NPC (npc-m3 T6; design §4; DECISIONS D-111;
## spec 03 §4, §14; docs/lanes/encounter.md "the 13 tags"). Static helper class, nothing to instance, deterministic,
## no autoload access. Reference it as
## `const NpcEncounterMemory := preload("res://scripts/npc/npc_encounter_memory.gd")` (D-017).
##
## It reads what the encounter lane stored (the outcome in `state.get_encounter(id)` and the tag list in the flag
## `encounter.<id>.tags`, written by EncounterRules.complete) and writes only through npc-m2's public API
## (`NpcMemory.record_interaction`). It never writes GameState.encounters, flags or any puppy stat, and never reads
## encounter internals (S2).
##
## interaction_for(encounter_id, outcome, tags, npc_id) -> Dictionary
##   The `record_interaction` body for one encounter, or {} for an unknown outcome (push_error, nothing to record).
##   event_id = the encounter id, so a replay is a rejected no-op in npc-m2. Per outcome:
##     POSITIVE_GREETING        tone positive, no concern, familiarity {npc: comfortable, cooper: comfortable}
##     CALM_OBSERVATION         tone calm,     no concern, familiarity {npc: met, cooper: met}
##     SUCCESSFUL_INTERVENTION  tone calm,     no concern, familiarity {npc: met, cooper: met}
##     DECLINED                 tone calm,     NEVER a concern, familiarity {} (a boundary: no progress, no penalty)
##     OVERWHELMED              tone stressful, concern puppy_overwhelmed, familiarity {npc: met, cooper: met} (never
##                              comfortable, A-020). With the tag `recovered` the SAME interaction also carries
##                              `resolves: [puppy_overwhelmed]`: one record, interactions +1, the actual outcome and
##                              tone kept, and the recovery line is due once (NOT a second calm record).
##   Tags: the encounter's tags that are valid memory tags (snake_case), in order, without duplicates, plus the two
##   boundary tags of spec 03 §4: `greeting_declined_politely` when the tags hold `declined_politely`, and
##   `requested_more_space` when they hold `stepped_back` (the player asked Emma to give them room).
##
## sync(memory, state, npc_id, encounter_id) -> bool
##   The one entry point, called from the encounter's completion signal and again on every scene entry. When the
##   encounter is completed in `state` and the NPC's record does not list `encounter_id` in `completed`, it records
##   interaction_for(stored outcome, stored tags) and returns true. Otherwise it returns false and changes nothing
##   (not completed, already recorded, a replay, a state restored by from_dict or JSON). Both paths give the same
##   result, so a duplicate signal or a re-entry cannot record twice. `memory` is an NpcMemory, `state` anything with
##   get_encounter / is_encounter_completed / get_flag (GameState or a fresh instance).
extends RefCounted

const Self := preload("res://scripts/npc/npc_encounter_memory.gd")
const NpcMemory := preload("res://scripts/npc/npc_memory.gd")

const OUTCOME_POSITIVE_GREETING: String = "POSITIVE_GREETING"
const OUTCOME_CALM_OBSERVATION: String = "CALM_OBSERVATION"
const OUTCOME_SUCCESSFUL_INTERVENTION: String = "SUCCESSFUL_INTERVENTION"
const OUTCOME_DECLINED: String = "DECLINED"
const OUTCOME_OVERWHELMED: String = "OVERWHELMED"

const CONCERN_PUPPY_OVERWHELMED: String = "puppy_overwhelmed"
## The puppy's familiarity subject for Emma's dog.
const SUBJECT_COOPER: String = "cooper"
const TAG_RECOVERED: String = "recovered"
const TAG_DECLINED_POLITELY: String = "declined_politely"
const TAG_STEPPED_BACK: String = "stepped_back"
const TAG_GREETING_DECLINED_POLITELY: String = "greeting_declined_politely"
const TAG_REQUESTED_MORE_SPACE: String = "requested_more_space"


## The flag the encounter lane stores its tags in (EncounterController.TAGS_FLAG for the one encounter).
static func tags_flag(encounter_id: String) -> String:
	return "encounter.%s.tags" % encounter_id


## The record_interaction body for one encounter (see the header), or {} for an unknown outcome.
static func interaction_for(encounter_id: String, outcome: String, tags: Array, npc_id: String) -> Dictionary:
	var tone: String = ""
	var familiarity: Dictionary = {}
	var concern: String = ""
	match outcome:
		OUTCOME_POSITIVE_GREETING:
			tone = NpcMemory.TONE_POSITIVE
			familiarity = {npc_id: "comfortable", SUBJECT_COOPER: "comfortable"}
		OUTCOME_CALM_OBSERVATION, OUTCOME_SUCCESSFUL_INTERVENTION:
			tone = NpcMemory.TONE_CALM
			familiarity = {npc_id: "met", SUBJECT_COOPER: "met"}
		OUTCOME_DECLINED:
			tone = NpcMemory.TONE_CALM  # a boundary, never a concern (A-025)
		OUTCOME_OVERWHELMED:
			tone = NpcMemory.TONE_STRESSFUL
			concern = CONCERN_PUPPY_OVERWHELMED
			familiarity = {npc_id: "met", SUBJECT_COOPER: "met"}
		_:
			push_error("NpcEncounterMemory: encounter '%s' has an unknown outcome '%s'; nothing recorded" % [encounter_id, outcome])
			return {}
	var memory_tags: Array = _memory_tags(tags)
	var interaction: Dictionary = {
		"event_id": encounter_id,
		"outcome": outcome,
		"tone": tone,
		"tags": memory_tags,
		"familiarity": familiarity,
	}
	if not concern.is_empty():
		interaction["concern"] = concern
		if memory_tags.has(TAG_RECOVERED):
			interaction["resolves"] = [concern]
	return interaction


## Records the stored encounter once (see the header). True only when it wrote the record.
static func sync(memory: NpcMemory, state: Object, npc_id: String, encounter_id: String) -> bool:
	if memory == null or state == null or not is_instance_valid(state):
		return false
	if not state.is_encounter_completed(encounter_id):
		return false
	var completed: Variant = memory.get_record(npc_id).get("completed", [])
	if completed is Array and (completed as Array).has(encounter_id):
		return false
	var stored: Dictionary = state.get_encounter(encounter_id)
	var flag: Variant = state.get_flag(tags_flag(encounter_id), [])
	var tags: Array = flag if flag is Array else []
	var interaction: Dictionary = interaction_for(encounter_id, str(stored.get("outcome", "")), tags, npc_id)
	if interaction.is_empty():
		return false
	return memory.record_interaction(npc_id, interaction)


## The encounter's tags that are valid memory tags (snake_case strings), in order, without duplicates, plus
## the two boundary tags.
static func _memory_tags(tags: Array) -> Array:
	var regex: RegEx = RegEx.new()
	regex.compile(NpcMemory.ID_PATTERN)
	var out: Array = []
	for entry: Variant in tags:
		if not entry is String:
			continue
		var tag: String = entry
		if regex.search(tag) != null and not out.has(tag):
			out.append(tag)
	if out.has(TAG_DECLINED_POLITELY) and not out.has(TAG_GREETING_DECLINED_POLITELY):
		out.append(TAG_GREETING_DECLINED_POLITELY)
	if out.has(TAG_STEPPED_BACK) and not out.has(TAG_REQUESTED_MORE_SPACE):
		out.append(TAG_REQUESTED_MORE_SPACE)
	return out

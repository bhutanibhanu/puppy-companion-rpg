## npc-m2 T14: serialization round trips (owner decision 07 §1). The player-facing save is
## deferred (D-042); these tests prove NPC memory, flags, the world phase and encounter records
## WOULD survive `GameState.to_dict()` / `from_dict()`, both directly and through
## `JSON.stringify` + `JSON.parse_string` (where every number becomes a float).
##
## For each source state `_trips` makes four restored worlds, each a FRESH GameState: a direct
## trip, a JSON trip, the direct trip repeated, and the JSON trip repeated. Every restored world
## is checked against the source (records through `NpcMemory.get_record`, flags, world_phase,
## `select_variant`), and the cases then keep USING the restored memory next to the original to
## prove it behaves the same. Everything uses fresh GameState / Events instances, never the
## autoloads. Fixture ids only (never the real encounter id or code). Some error-path calls
## (acknowledging twice, an invalid world phase) push_error / push_warning on purpose: those
## lines are expected output.
extends "res://tests/test_case.gd"

const NpcMemory := preload("res://scripts/npc/npc_memory.gd")
const WorldPhase := preload("res://scripts/npc/world_phase.gd")
const GameStateScript := preload("res://scripts/core/game_state.gd")
const EventsScript := preload("res://scripts/core/events.gd")

const EMMA := "fixture_emma"
const COOPER := "fixture_cooper"
const CONCERN := "puppy_overwhelmed"
const TAG_OVERWHELMED := "puppy_became_overwhelmed"
const TAG_SPACE := "requested_more_space"

## The fresh Nodes this test made. They are never in the tree, so they are freed with the test.
var _nodes: Array[Node] = []


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for node: Node in _nodes:
			if is_instance_valid(node):
				node.free()


## A fresh Node the test owns: freed with the test (see _notification).
func _node(script: GDScript) -> Node:
	var node: Node = script.new()
	_nodes.append(node)
	return node


## A fresh world over a fresh GameState and Events: {state, events, memory, phase}.
func _world() -> Dictionary:
	var state: Node = _node(GameStateScript)
	return _wrap(state)


func _wrap(state: Node) -> Dictionary:
	var events: Node = _node(EventsScript)
	return {
		"state": state,
		"events": events,
		"memory": NpcMemory.new(state, events),
		"phase": WorldPhase.new(state, events),
	}


## The save dictionary of `src`, optionally sent through JSON text (every number a float).
func _dict_of(src: Dictionary, via_json: bool) -> Dictionary:
	var data: Dictionary = src["state"].to_dict()
	if via_json:
		var parsed: Variant = JSON.parse_string(JSON.stringify(data))
		assert_true(parsed is Dictionary, "the JSON text parses back to a Dictionary")
		if parsed is Dictionary:
			data = parsed
	return data


## A restored world: a fresh GameState loaded from `data`.
func _restore(data: Dictionary) -> Dictionary:
	var state: Node = _node(GameStateScript)
	state.from_dict(data)
	return _wrap(state)


## `value` as JSON would carry it (every number a float).
func _floated(value: Variant) -> Variant:
	return JSON.parse_string(JSON.stringify(value))


## Asserts `restored` matches `src` for every id in `ids`: equal records (ints as ints), equal
## flags and world_phase, the same select_variant. `label` names the trip in messages.
func _assert_same(src: Dictionary, restored: Dictionary, ids: Array, label: String) -> void:
	for id: String in ids:
		var want: Dictionary = src["memory"].get_record(id)
		var got: Dictionary = restored["memory"].get_record(id)
		if label.begins_with("json"):
			# JSON has no ints: an UNKNOWN key's numbers come back as floats (known fields are
			# normalized to ints, checked below), so compare the JSON-floated forms.
			assert_eq(_floated(got), _floated(want), "%s: record of %s" % [label, id])
		else:
			assert_eq(got, want, "%s: record of %s" % [label, id])
		assert_eq(typeof(got["interactions"]), TYPE_INT, "%s: interactions of %s is an int" % [label, id])
		assert_eq(
			restored["memory"].select_variant(id),
			src["memory"].select_variant(id),
			"%s: variant of %s" % [label, id]
		)
	assert_eq(restored["state"].flags, src["state"].flags, "%s: flags" % label)
	assert_eq(restored["state"].world_phase, src["state"].world_phase, "%s: world_phase" % label)
	assert_eq(restored["state"].encounters, src["state"].encounters, "%s: encounters" % label)


## Makes the four restored worlds of `src` (direct, JSON, direct repeated, JSON repeated), checks
## each against `src`, and returns them as [{label, world}, ...].
func _trips(src: Dictionary, ids: Array) -> Array:
	var out: Array = []
	var direct := _restore(_dict_of(src, false))
	var json := _restore(_dict_of(src, true))
	var direct_twice := _restore(_dict_of(direct, false))
	var json_twice := _restore(_dict_of(json, true))
	out.append({"label": "direct", "world": direct})
	out.append({"label": "json", "world": json})
	out.append({"label": "direct x2", "world": direct_twice})
	out.append({"label": "json x2", "world": json_twice})
	for trip: Dictionary in out:
		_assert_same(src, trip["world"], ids, trip["label"])
	return out


## An interaction dictionary with the required keys.
func _ix(event_id: String, tone: String, tags: Array = [], concern: String = "", familiarity: Dictionary = {}) -> Dictionary:
	var ix := {"event_id": event_id, "outcome": "out_" + event_id, "tone": tone}
	if not tags.is_empty():
		ix["tags"] = tags
	if not concern.is_empty():
		ix["concern"] = concern
	if not familiarity.is_empty():
		ix["familiarity"] = familiarity
	return ix


# --- The trip helpers themselves: JSON really floats the numbers ---

func test_json_trip_really_turns_stored_numbers_into_floats() -> void:
	var src := _world()
	assert_true(src["memory"].record_interaction(EMMA, _ix("e1", "calm")), "record")
	assert_eq(typeof(src["state"].npcs[EMMA]["interactions"]), TYPE_INT, "source stores an int")
	var json := _restore(_dict_of(src, true))
	assert_eq(typeof(json["state"].npcs[EMMA]["interactions"]), TYPE_FLOAT, "JSON stored it as a float")
	assert_eq(typeof(json["memory"].get_record(EMMA)["interactions"]), TYPE_INT, "get_record reads it back as an int")
	assert_eq(json["memory"].get_record(EMMA), src["memory"].get_record(EMMA), "same record")


# --- Meetings ---

func test_first_meeting_has_no_record_before_and_after_the_trip() -> void:
	var src := _world()
	assert_eq(src["memory"].select_variant(EMMA), {"variant": "first_meeting"}, "source variant")
	assert_eq(src["state"].npcs, {}, "a read created no entry")
	for trip: Dictionary in _trips(src, [EMMA, COOPER]):
		var w: Dictionary = trip["world"]
		var label: String = trip["label"]
		assert_eq(w["state"].npcs, {}, "%s: still no entry" % label)
		assert_eq(w["memory"].select_variant(EMMA), {"variant": "first_meeting"}, "%s: first_meeting" % label)
		assert_eq(w["memory"].get_record(EMMA), NpcMemory.default_record(), "%s: default record" % label)
		assert_eq(w["state"].npcs, {}, "%s: reads created no entry" % label)
		# The restored memory then works like the original: the first meeting records.
		assert_true(w["memory"].record_met(EMMA), "%s: record_met on the restored memory" % label)
		assert_eq(w["memory"].select_variant(EMMA), {"variant": "met"}, "%s: met" % label)
	assert_true(src["memory"].record_met(EMMA), "original records the same")
	assert_eq(src["memory"].select_variant(EMMA), {"variant": "met"}, "original: met")


func test_repeat_meeting_after_record_met() -> void:
	var src := _world()
	assert_true(src["memory"].record_met(EMMA), "record_met")
	assert_eq(src["memory"].select_variant(EMMA), {"variant": "met"}, "source variant")
	for trip: Dictionary in _trips(src, [EMMA]):
		var w: Dictionary = trip["world"]
		var label: String = trip["label"]
		var record: Dictionary = w["memory"].get_record(EMMA)
		assert_eq(record["met"], true, "%s: met" % label)
		assert_eq(record["relationship"], "acquaintance", "%s: acquaintance" % label)
		assert_eq(record["tags"], ["met_player"] as Array[String], "%s: met_player tag" % label)
		assert_eq(record["interactions"], 0, "%s: no interactions" % label)
		assert_eq(w["memory"].select_variant(EMMA), {"variant": "met"}, "%s: variant met" % label)
		assert_false(w["memory"].record_met(EMMA), "%s: a repeat record_met is a no-op" % label)
		# Using it: the next interaction records on top of the restored meeting.
		assert_true(w["memory"].record_interaction(EMMA, _ix("e1", "positive")), "%s: interaction" % label)
		assert_eq(w["memory"].get_record(EMMA)["interactions"], 1, "%s: one interaction" % label)
		assert_eq(w["memory"].select_variant(EMMA)["variant"], "outcome", "%s: outcome variant" % label)


# --- Remembered outcomes ---

func test_each_remembered_outcome_survives_without_concern() -> void:
	for tone: String in ["positive", "calm", "stressful"]:
		var src := _world()
		assert_true(src["memory"].record_interaction(EMMA, _ix("walk_a", tone, ["tag_one", "tag_two"])), "%s: record" % tone)
		var want_variant := {"variant": "outcome", "outcome": "out_walk_a", "tone": tone}
		assert_eq(src["memory"].select_variant(EMMA), want_variant, "%s: source variant" % tone)
		assert_eq(src["memory"].get_concerns(EMMA), {}, "%s: a stressful outcome without a concern opens none" % tone)
		for trip: Dictionary in _trips(src, [EMMA]):
			var w: Dictionary = trip["world"]
			var label: String = "%s %s" % [tone, trip["label"]]
			var record: Dictionary = w["memory"].get_record(EMMA)
			assert_eq(record["last_outcome"], {"id": "out_walk_a", "tone": tone}, "%s: last_outcome" % label)
			assert_eq(record["interactions"], 1, "%s: interactions" % label)
			assert_eq(record["completed"], ["walk_a"] as Array[String], "%s: completed" % label)
			assert_eq(record["tags"], ["met_player", "tag_one", "tag_two"] as Array[String], "%s: tags" % label)
			assert_eq(record["concerns"], {}, "%s: no concern" % label)
			assert_eq(w["memory"].select_variant(EMMA), want_variant, "%s: outcome variant" % label)
			# Using it: a second, different event adds to the restored record.
			assert_true(w["memory"].record_interaction(EMMA, _ix("walk_b", "calm", ["tag_three"])), "%s: second" % label)
			assert_eq(w["memory"].get_record(EMMA)["interactions"], 2, "%s: two interactions" % label)
			assert_eq(w["memory"].get_record(EMMA)["completed"], ["walk_a", "walk_b"] as Array[String], "%s: completed grows" % label)


# --- Concerns ---

func test_open_concern_survives_the_trip_then_resolves_on_the_restored_memory() -> void:
	var src := _world()
	assert_true(src["memory"].record_interaction(EMMA, _ix("walk_a", "stressful", [], CONCERN)), "open the concern")
	assert_eq(src["memory"].select_variant(EMMA), {"variant": "concern_open", "concern": CONCERN}, "source: concern_open")
	for trip: Dictionary in _trips(src, [EMMA]):
		var w: Dictionary = trip["world"]
		var label: String = trip["label"]
		assert_eq(w["memory"].get_concerns(EMMA), {CONCERN: {"status": "open", "acknowledged": false}}, "%s: concern open" % label)
		assert_eq(w["memory"].select_variant(EMMA), {"variant": "concern_open", "concern": CONCERN}, "%s: concern_open" % label)
		# A calm interaction on the RESTORED memory resolves it, as on the original.
		assert_true(w["memory"].record_interaction(EMMA, _ix("walk_b", "calm")), "%s: calm interaction" % label)
		assert_eq(w["memory"].get_concerns(EMMA), {CONCERN: {"status": "resolved", "acknowledged": false}}, "%s: resolved" % label)
		assert_eq(w["memory"].select_variant(EMMA), {"variant": "concern_resolved", "concern": CONCERN}, "%s: concern_resolved" % label)
	assert_true(src["memory"].record_interaction(EMMA, _ix("walk_b", "calm")), "original resolves it too")
	for trip: Dictionary in _trips(src, [EMMA]):
		# The resolved-but-unacknowledged state also survives a trip, still due once.
		assert_eq(trip["world"]["memory"].select_variant(EMMA), {"variant": "concern_resolved", "concern": CONCERN}, "%s: resolved survives" % trip["label"])
	# And the restored copies equal the original after the same actions.
	var again := _restore(_dict_of(src, true))
	assert_eq(again["memory"].get_record(EMMA), src["memory"].get_record(EMMA), "original and restored agree after resolving")


func test_acknowledged_open_concern_stays_acknowledged() -> void:
	var src := _world()
	assert_true(src["memory"].record_interaction(EMMA, _ix("walk_a", "stressful", [], CONCERN)), "open")
	assert_true(src["memory"].acknowledge(EMMA, CONCERN), "acknowledge")
	assert_eq(src["memory"].select_variant(EMMA)["variant"], "outcome", "source: outcome after acknowledging")
	for trip: Dictionary in _trips(src, [EMMA]):
		var w: Dictionary = trip["world"]
		var label: String = trip["label"]
		assert_eq(w["memory"].get_concerns(EMMA), {CONCERN: {"status": "open", "acknowledged": true}}, "%s: still open, acknowledged" % label)
		assert_eq(w["memory"].select_variant(EMMA)["variant"], "outcome", "%s: variant outcome" % label)
		var before: Dictionary = w["memory"].get_record(EMMA)
		assert_false(w["memory"].acknowledge(EMMA, CONCERN), "%s: acknowledging again returns false" % label)
		assert_eq(w["memory"].get_record(EMMA), before, "%s: and changes nothing" % label)


func test_resolved_and_acknowledged_concern_stays_done() -> void:
	var src := _world()
	assert_true(src["memory"].record_interaction(EMMA, _ix("walk_a", "stressful", [], CONCERN)), "open")
	assert_true(src["memory"].record_interaction(EMMA, _ix("walk_b", "positive")), "resolve")
	assert_true(src["memory"].acknowledge(EMMA, CONCERN), "acknowledge the recovery line")
	assert_eq(src["memory"].get_concerns(EMMA), {CONCERN: {"status": "resolved", "acknowledged": true}}, "source state")
	for trip: Dictionary in _trips(src, [EMMA]):
		var w: Dictionary = trip["world"]
		var label: String = trip["label"]
		assert_eq(w["memory"].get_concerns(EMMA), {CONCERN: {"status": "resolved", "acknowledged": true}}, "%s: stays done" % label)
		assert_eq(w["memory"].select_variant(EMMA)["variant"], "outcome", "%s: variant outcome" % label)
		assert_false(w["memory"].acknowledge(EMMA, CONCERN), "%s: acknowledge again returns false" % label)
		# Another calm interaction leaves a resolved concern exactly as it was.
		assert_true(w["memory"].record_interaction(EMMA, _ix("walk_c", "calm")), "%s: calm interaction" % label)
		assert_eq(w["memory"].get_concerns(EMMA), {CONCERN: {"status": "resolved", "acknowledged": true}}, "%s: still done" % label)
		assert_eq(w["memory"].select_variant(EMMA)["variant"], "outcome", "%s: still outcome" % label)


func test_mixed_distress_plus_space_case() -> void:
	var src := _world()
	var ix := _ix("walk_a", "stressful", [TAG_OVERWHELMED, TAG_SPACE], CONCERN)
	assert_true(src["memory"].record_interaction(EMMA, ix), "record the mixed case")
	for trip: Dictionary in _trips(src, [EMMA]):
		var w: Dictionary = trip["world"]
		var label: String = trip["label"]
		var record: Dictionary = w["memory"].get_record(EMMA)
		assert_eq(record["concerns"], {CONCERN: {"status": "open", "acknowledged": false}}, "%s: open concern" % label)
		assert_has(record["tags"], TAG_OVERWHELMED, "%s: overwhelmed tag" % label)
		assert_has(record["tags"], TAG_SPACE, "%s: space tag" % label)
		assert_eq(record["relationship"], "acquaintance", "%s: acquaintance" % label)
		assert_eq(record["last_outcome"], {"id": "out_walk_a", "tone": "stressful"}, "%s: last_outcome" % label)
		assert_eq(w["memory"].select_variant(EMMA), {"variant": "concern_open", "concern": CONCERN}, "%s: concern_open" % label)
		# Replaying the same event changes nothing; a new tag still adds once.
		assert_false(w["memory"].record_interaction(EMMA, ix), "%s: replay blocked" % label)
		assert_true(w["memory"].acknowledge(EMMA, CONCERN), "%s: acknowledge on the restored memory" % label)
		assert_eq(w["memory"].select_variant(EMMA)["variant"], "outcome", "%s: outcome after acknowledging" % label)


# --- Familiarity ---

func test_familiarity_for_a_person_and_a_dog_and_raise_only_after_the_trip() -> void:
	var src := _world()
	assert_true(src["memory"].record_met(EMMA), "meet emma")
	assert_true(src["memory"].raise_familiarity(EMMA, "emma", "met"), "emma met")
	assert_true(src["memory"].raise_familiarity(EMMA, "cooper", "comfortable"), "cooper comfortable")
	for trip: Dictionary in _trips(src, [EMMA]):
		var w: Dictionary = trip["world"]
		var label: String = trip["label"]
		var memory: NpcMemory = w["memory"]
		assert_eq(memory.get_familiarity(EMMA, "emma"), "met", "%s: person met" % label)
		assert_eq(memory.get_familiarity(EMMA, "cooper"), "comfortable", "%s: dog comfortable" % label)
		assert_eq(memory.get_familiarity(EMMA, "unknown_dog"), "unfamiliar", "%s: absent subject" % label)
		var before: Dictionary = memory.get_record(EMMA)
		# Raise-only still holds on the restored memory.
		assert_false(memory.raise_familiarity(EMMA, "cooper", "met"), "%s: no lowering" % label)
		assert_false(memory.raise_familiarity(EMMA, "cooper", "comfortable"), "%s: no equal write" % label)
		assert_false(memory.raise_familiarity(EMMA, "emma", "unfamiliar"), "%s: no lowering to unfamiliar" % label)
		assert_eq(memory.get_record(EMMA), before, "%s: nothing changed" % label)
		assert_true(memory.raise_familiarity(EMMA, "emma", "comfortable"), "%s: raising still works" % label)
		assert_eq(memory.get_familiarity(EMMA, "emma"), "comfortable", "%s: emma raised" % label)
		assert_eq(memory.get_familiarity(EMMA, "cooper"), "comfortable", "%s: cooper untouched" % label)
		# An interaction's familiarity entries are raise-only too.
		assert_true(memory.record_interaction(EMMA, _ix("e1", "calm", [], "", {"emma": "met", "new_dog": "met"})), "%s: interaction" % label)
		assert_eq(memory.get_familiarity(EMMA, "emma"), "comfortable", "%s: emma not lowered by the interaction" % label)
		assert_eq(memory.get_familiarity(EMMA, "new_dog"), "met", "%s: a new subject is added" % label)


# --- Learned names ---

func test_learned_name_tags_survive_and_no_name_string_is_stored() -> void:
	var src := _world()
	var puppy_name := "Zorbawoofle"
	var player_name := "Quillanthropy"
	src["state"].puppy.name = puppy_name
	src["state"].player.name = player_name
	var tags := [NpcMemory.TAG_LEARNED_PUPPY_NAME, NpcMemory.TAG_LEARNED_PLAYER_NAME]
	assert_true(src["memory"].record_interaction(EMMA, _ix("intro", "positive", tags)), "record the intro")
	assert_true(src["memory"].knows_puppy_name(EMMA), "source knows the puppy name")
	assert_true(src["memory"].knows_player_name(EMMA), "source knows the player name")
	# The NPC section holds the tags only: neither name appears in it, as a dictionary or as JSON.
	for via_json: bool in [false, true]:
		var data := _dict_of(src, via_json)
		var npcs_text: String = var_to_str(data["npcs"]) + JSON.stringify(data["npcs"])
		assert_false(npcs_text.contains(puppy_name), "puppy name not in npcs (json=%s)" % via_json)
		assert_false(npcs_text.contains(player_name), "player name not in npcs (json=%s)" % via_json)
		assert_has(npcs_text, NpcMemory.TAG_LEARNED_PUPPY_NAME, "the tag is stored (json=%s)" % via_json)
	for trip: Dictionary in _trips(src, [EMMA]):
		var w: Dictionary = trip["world"]
		var label: String = trip["label"]
		assert_true(w["memory"].knows_puppy_name(EMMA), "%s: knows the puppy name" % label)
		assert_true(w["memory"].knows_player_name(EMMA), "%s: knows the player name" % label)
		assert_true(w["memory"].has_tag(EMMA, NpcMemory.TAG_LEARNED_PUPPY_NAME), "%s: has_tag" % label)
		assert_false(w["memory"].knows_puppy_name(COOPER), "%s: another NPC still does not" % label)
		var npcs_text: String = var_to_str(w["state"].npcs)
		assert_false(npcs_text.contains(puppy_name) or npcs_text.contains(player_name), "%s: restored npcs hold no name" % label)


# --- World phase ---

func test_non_default_world_phase_is_restored() -> void:
	for target: String in ["EXPLORING", "LATER_WALK", "RETURN_HOME"]:
		var src := _world()
		assert_true(src["phase"].set_phase(target), "set %s on the source" % target)
		assert_true(src["memory"].record_met(EMMA), "some memory too")
		for trip: Dictionary in _trips(src, [EMMA]):
			var w: Dictionary = trip["world"]
			assert_eq(w["state"].world_phase, target, "%s %s: restored phase" % [target, trip["label"]])
			# The restored phase is live: the setter on the restored state moves it and emits.
			var seen: Array = []
			w["events"].world_phase_changed.connect(func(p: String) -> void: seen.append(p))
			assert_false(w["phase"].set_phase(target), "%s: setting the same phase is a no-op" % trip["label"])
			assert_true(w["phase"].set_phase("FIRST_EXIT"), "%s: moves on from the restored phase" % trip["label"])
			assert_eq(seen, ["FIRST_EXIT"], "%s: one signal" % trip["label"])


func test_default_phase_round_trips_and_a_missing_one_uses_the_default() -> void:
	var src := _world()
	for trip: Dictionary in _trips(src, []):
		assert_eq(trip["world"]["state"].world_phase, GameStateScript.DEFAULT_WORLD_PHASE, "%s: default" % trip["label"])
	var data := _dict_of(src, false)
	data.erase("world_phase")
	var restored := _restore(data)
	assert_eq(restored["state"].world_phase, GameStateScript.DEFAULT_WORLD_PHASE, "a missing phase uses the default")


func test_an_invalid_stored_world_phase_falls_back_to_the_default() -> void:
	# GameState.from_dict documents: an unknown world_phase logs a warning and uses the default.
	var src := _world()
	assert_true(src["phase"].set_phase("EXPLORING"), "source phase")
	for bad: Variant in ["NOT_A_PHASE", "exploring", "", 3, null]:
		for via_json: bool in [false, true]:
			var data := _dict_of(src, via_json)
			data["world_phase"] = bad
			var restored := _restore(data)
			assert_eq(
				restored["state"].world_phase,
				GameStateScript.DEFAULT_WORLD_PHASE,
				"invalid phase %s (json=%s) -> default" % [var_to_str(bad), via_json]
			)


# --- The completed guard ---

func test_a_completed_event_still_blocks_a_replay_after_the_trip() -> void:
	var src := _world()
	var ix := _ix("walk_a", "positive", ["tag_one"], "", {"emma": "met"})
	assert_true(src["memory"].record_interaction(EMMA, ix), "first record")
	for trip: Dictionary in _trips(src, [EMMA]):
		var w: Dictionary = trip["world"]
		var label: String = trip["label"]
		var signals: Array = []
		w["events"].npc_event_recorded.connect(func(id: String, tag: String) -> void: signals.append([id, tag]))
		var before: Dictionary = w["memory"].get_record(EMMA)
		var stored_before: String = var_to_str(w["state"].npcs)
		# The same event id, with different content that would otherwise change the record.
		var replay := _ix("walk_a", "stressful", ["tag_two"], CONCERN, {"emma": "comfortable"})
		assert_false(w["memory"].record_interaction(EMMA, replay), "%s: replay returns false" % label)
		assert_eq(w["memory"].get_record(EMMA), before, "%s: record unchanged" % label)
		assert_eq(var_to_str(w["state"].npcs), stored_before, "%s: stored data untouched" % label)
		assert_eq(signals, [], "%s: no signal" % label)
		# A different event id is still accepted and signals its new tag.
		assert_true(w["memory"].record_interaction(EMMA, _ix("walk_b", "calm", ["tag_two"])), "%s: a new event records" % label)
		assert_eq(signals, [[EMMA, "tag_two"]], "%s: the new tag signalled once" % label)


# --- Junk fields ---

func test_a_record_with_junk_fields_is_normalized_on_read_and_unknown_keys_are_kept() -> void:
	var junk := {
		"met": "yes",
		"interactions": 2.0,
		"completed": ["old_a", 5, "", "old_b"],
		"relationship": "best_friend",
		"tags": ["kept", "kept", 7, "", "other"],
		"last_outcome": {"id": "o", "tone": "loud"},
		"concerns": {
			"fine_concern": {"status": "open", "acknowledged": false},
			"Bad Id": {"status": "open", "acknowledged": false},
			"bad_value": "open",
			"bad_status": {"status": "weird", "acknowledged": false},
		},
		"familiarity": {"emma": "met", "cooper": "bestest", "Bad Subject": "met"},
		"future_field": {"nested": ["one", "two"], "flag": true},
		"future_count": 4,
	}
	var expected := {
		"met": false,
		"interactions": 2,
		"completed": ["old_a", "old_b"] as Array[String],
		"relationship": "stranger",
		"tags": ["kept", "other"] as Array[String],
		"last_outcome": {},
		"concerns": {"fine_concern": {"status": "open", "acknowledged": false}},
		"familiarity": {"emma": "met"},
		"future_field": {"nested": ["one", "two"], "flag": true},
		"future_count": 4,
	}
	var src := _world()
	src["state"].npcs["junk_npc"] = junk.duplicate(true)
	assert_eq(src["memory"].get_record("junk_npc"), expected, "source normalizes on read")
	assert_eq(typeof(src["memory"].get_record("junk_npc")["future_count"]), TYPE_INT, "an unknown key keeps its type on the source")
	assert_eq(src["state"].npcs["junk_npc"], junk, "a read never rewrites the stored junk")
	for trip: Dictionary in _trips(src, ["junk_npc"]):
		var w: Dictionary = trip["world"]
		var label: String = trip["label"]
		var record: Dictionary = w["memory"].get_record("junk_npc")
		# An unknown key's number is not a known field, so a JSON trip leaves it a float (4.0):
		# JSON has no ints. Compare it by value, and everything else strictly.
		assert_eq(float(record["future_count"]), 4.0, "%s: unknown numeric key preserved by value" % label)
		var comparable: Dictionary = record.duplicate(true)
		comparable["future_count"] = expected["future_count"]
		assert_eq(comparable, expected, "%s: normalized the same" % label)
		assert_eq(record["future_field"], junk["future_field"], "%s: unknown key preserved" % label)
		assert_eq(w["memory"].select_variant("junk_npc"), {"variant": "concern_open", "concern": "fine_concern"}, "%s: variant from the junk" % label)
		assert_eq(w["memory"].get_errors(), PackedStringArray(), "%s: no errors from reading junk" % label)
		# The memory keeps working on it: a write stores the normalized record, keeping unknown keys.
		assert_true(w["memory"].record_interaction("junk_npc", _ix("fresh", "calm", ["new_tag"])), "%s: write onto junk" % label)
		var after: Dictionary = w["memory"].get_record("junk_npc")
		assert_eq(after["met"], true, "%s: met" % label)
		assert_eq(after["interactions"], 3, "%s: interactions counted from the normalized 2" % label)
		assert_eq(after["completed"], ["old_a", "old_b", "fresh"] as Array[String], "%s: completed" % label)
		assert_eq(after["relationship"], "acquaintance", "%s: relationship" % label)
		assert_eq(after["concerns"], {"fine_concern": {"status": "resolved", "acknowledged": false}}, "%s: concern resolved" % label)
		assert_eq(after["future_field"], junk["future_field"], "%s: unknown key survives a write" % label)
		assert_eq(float(after["future_count"]), 4.0, "%s: unknown numeric key survives a write" % label)
		assert_eq(typeof(after["interactions"]), TYPE_INT, "%s: int after a write" % label)


func test_junk_in_the_raw_save_does_not_crash_the_restore() -> void:
	# Whole-record junk: a non-Dictionary record and an odd npcs shape.
	var src := _world()
	src["state"].npcs["not_a_dict"] = "garbage"
	src["state"].npcs["empty_record"] = {}
	for trip: Dictionary in _trips(src, ["not_a_dict", "empty_record"]):
		var w: Dictionary = trip["world"]
		assert_eq(w["memory"].get_record("not_a_dict"), NpcMemory.default_record(), "%s: garbage reads as default" % trip["label"])
		assert_eq(w["memory"].select_variant("empty_record"), {"variant": "first_meeting"}, "%s: empty record is first_meeting" % trip["label"])
		assert_true(w["memory"].record_met("not_a_dict"), "%s: record_met repairs it" % trip["label"])
		assert_eq(w["memory"].get_record("not_a_dict")["met"], true, "%s: met after repair" % trip["label"])


# --- Flags ---

func test_flags_round_trip_equal() -> void:
	var src := _world()
	src["state"].set_flag("walk.discovered.fixture_spot", true)
	src["state"].set_flag("walk.discovered.fixture_other", true)
	src["state"].set_flag("day1.fixture_step_done", true)
	src["state"].set_flag("fixture.text_flag", "some text")
	src["state"].set_flag("fixture.off_flag", false)
	assert_true(src["memory"].record_met(EMMA), "memory alongside the flags")
	for trip: Dictionary in _trips(src, [EMMA]):
		var w: Dictionary = trip["world"]
		var label: String = trip["label"]
		assert_eq(w["state"].get_flag("walk.discovered.fixture_spot"), true, "%s: walk flag" % label)
		assert_eq(w["state"].get_flag("day1.fixture_step_done"), true, "%s: day1 flag" % label)
		assert_eq(w["state"].get_flag("fixture.text_flag"), "some text", "%s: text flag" % label)
		assert_eq(w["state"].get_flag("fixture.off_flag"), false, "%s: false flag" % label)
		assert_eq(w["state"].get_flag("fixture.absent", "dflt"), "dflt", "%s: absent flag" % label)
		assert_eq(w["state"].flags.size(), 5, "%s: five flags" % label)


# --- Encounter records ---

func test_an_encounter_record_is_restored_by_both_trips() -> void:
	var src := _world()
	assert_true(src["state"].record_encounter("fixture_encounter", "fixture_outcome"), "record")
	assert_true(src["memory"].record_met(EMMA), "memory alongside")
	for trip: Dictionary in _trips(src, [EMMA]):
		var w: Dictionary = trip["world"]
		var label: String = trip["label"]
		assert_true(w["state"].is_encounter_completed("fixture_encounter"), "%s: completed" % label)
		assert_eq(w["state"].get_encounter("fixture_encounter"), {"outcome": "fixture_outcome", "completed": true}, "%s: record" % label)
		assert_eq(w["state"].get_encounter("fixture_encounter"), src["state"].get_encounter("fixture_encounter"), "%s: equals the source" % label)
		assert_false(w["state"].is_encounter_completed("fixture_other"), "%s: another id is not completed" % label)
		assert_false(w["state"].record_encounter("fixture_encounter", "other_outcome"), "%s: no replay" % label)
		assert_eq(w["state"].get_encounter("fixture_encounter")["outcome"], "fixture_outcome", "%s: outcome kept" % label)


func test_memory_writers_never_write_the_encounters_slot() -> void:
	# A state that already holds an encounter: every writer leaves `encounters` byte-identical.
	var src := _world()
	assert_true(src["state"].record_encounter("fixture_encounter", "fixture_outcome"), "record")
	var worlds: Array = [src]
	for trip: Dictionary in _trips(src, [EMMA]):
		worlds.append(trip["world"])
	var index := 0
	for w: Dictionary in worlds:
		var memory: NpcMemory = w["memory"]
		var before: String = var_to_str(w["state"].encounters)
		var tag: String = "w%d" % index
		index += 1
		assert_true(memory.record_met(EMMA), "%s: record_met" % tag)
		assert_true(memory.raise_familiarity(EMMA, "cooper", "met"), "%s: raise_familiarity" % tag)
		assert_true(memory.record_interaction(EMMA, _ix("e1", "stressful", [TAG_OVERWHELMED, TAG_SPACE], CONCERN, {"emma": "met"})), "%s: record_interaction" % tag)
		assert_false(memory.record_interaction(EMMA, _ix("e1", "calm")), "%s: a replay" % tag)
		assert_true(memory.acknowledge(EMMA, CONCERN), "%s: acknowledge" % tag)
		assert_true(memory.record_interaction(EMMA, _ix("e2", "calm")), "%s: a resolving interaction" % tag)
		assert_false(memory.record_met(EMMA), "%s: a repeat record_met" % tag)
		assert_true(w["phase"].set_phase("EXPLORING"), "%s: world phase" % tag)
		assert_eq(var_to_str(w["state"].encounters), before, "%s: encounters byte-identical" % tag)
		assert_eq(w["state"].encounters.keys(), ["fixture_encounter"], "%s: no added key" % tag)
		assert_true(w["state"].is_encounter_completed("fixture_encounter"), "%s: still completed" % tag)
	# A fresh state with no encounter stays empty after memory writes, and through the trips.
	var fresh := _world()
	assert_true(fresh["memory"].record_met(EMMA), "fresh: record_met")
	assert_true(fresh["memory"].raise_familiarity(COOPER, "emma", "comfortable"), "fresh: raise_familiarity")
	assert_true(fresh["memory"].record_interaction(EMMA, _ix("e1", "stressful", [], CONCERN)), "fresh: record_interaction")
	assert_true(fresh["memory"].acknowledge(EMMA, CONCERN), "fresh: acknowledge")
	assert_eq(fresh["state"].encounters, {}, "fresh: encounters empty after memory writes")
	for trip: Dictionary in _trips(fresh, [EMMA, COOPER]):
		assert_eq(trip["world"]["state"].encounters, {}, "%s: still empty after the trip" % trip["label"])
		assert_true(trip["world"]["memory"].record_interaction(EMMA, _ix("e9", "calm")), "%s: write on restored" % trip["label"])
		assert_eq(trip["world"]["state"].encounters, {}, "%s: still empty after a restored write" % trip["label"])


# --- A rich record is not lossy ---

func test_a_rich_record_is_not_lossy_through_a_json_trip() -> void:
	var src := _world()
	var memory: NpcMemory = src["memory"]
	assert_true(memory.record_interaction(EMMA, _ix("walk_a", "stressful", ["tag_a", "tag_b", TAG_SPACE], CONCERN, {"emma": "met"})), "1: open the first concern")
	assert_true(memory.record_interaction(EMMA, _ix("walk_b", "calm", ["tag_c"], "", {"cooper": "comfortable"})), "2: resolve it")
	assert_true(memory.acknowledge(EMMA, CONCERN), "acknowledge it")
	assert_true(memory.record_interaction(EMMA, _ix("walk_c", "stressful", [TAG_OVERWHELMED, NpcMemory.TAG_LEARNED_PUPPY_NAME], "puppy_tired")), "3: open a second concern")
	var rich: Dictionary = memory.get_record(EMMA)
	# Every field is populated, and the two concerns are in different states.
	assert_eq(rich["met"], true, "met")
	assert_eq(rich["interactions"], 3, "three interactions")
	assert_eq(rich["completed"].size(), 3, "three completed ids")
	assert_eq(rich["relationship"], "acquaintance", "relationship")
	assert_true(rich["tags"].size() >= 5, "several tags")
	assert_eq(rich["last_outcome"], {"id": "out_walk_c", "tone": "stressful"}, "last_outcome")
	assert_eq(rich["concerns"], {
		CONCERN: {"status": "resolved", "acknowledged": true},
		"puppy_tired": {"status": "open", "acknowledged": false},
	}, "two concerns in different states")
	assert_eq(rich["familiarity"], {"emma": "met", "cooper": "comfortable"}, "two familiarity subjects")
	for trip: Dictionary in _trips(src, [EMMA]):
		var w: Dictionary = trip["world"]
		assert_eq(w["memory"].get_record(EMMA), rich, "%s: deep equal to the original record" % trip["label"])
		assert_eq(var_to_str(w["memory"].get_record(EMMA)), var_to_str(rich), "%s: byte-identical serialized form" % trip["label"])
		assert_eq(w["memory"].select_variant(EMMA), {"variant": "concern_open", "concern": "puppy_tired"}, "%s: variant" % trip["label"])
	# Stored keys: the JSON trip kept the same keys on the stored record, none lost or added.
	var json := _restore(_dict_of(src, true))
	var want_keys: Array = src["state"].npcs[EMMA].keys()
	var got_keys: Array = json["state"].npcs[EMMA].keys()
	want_keys.sort()
	got_keys.sort()
	assert_eq(got_keys, want_keys, "same stored keys")

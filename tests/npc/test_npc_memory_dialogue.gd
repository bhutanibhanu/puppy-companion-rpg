## npc-m2 T13: fixture-dialogue proof of the memory seam, end to end through the UI-free
## DialogueRunner (design §6, spec 03 §14, OQ-D2). A fresh DialogueRules with the T12 forms
## registered builds a DialogueDB from tests/fixtures/npc/memory_dialogue.json, and a fresh
## NpcMemory drives which variant plays: first meeting, repeat meeting, each remembered outcome,
## the concern check-in and recovery, and the learned-name gate. Everything uses fresh instances
## (never the autoloads' state), and no production dialogue data.
extends "res://tests/test_case.gd"

const NpcDialogueRules := preload("res://scripts/npc/npc_dialogue_rules.gd")
const NpcMemory := preload("res://scripts/npc/npc_memory.gd")
const DialogueRules := preload("res://scripts/dialogue/dialogue_rules.gd")
const DialogueDB := preload("res://scripts/dialogue/dialogue_db.gd")
const DialogueRunner := preload("res://scripts/dialogue/dialogue_runner.gd")
const GameStateScript := preload("res://scripts/core/game_state.gd")
const EventsScript := preload("res://scripts/core/events.gd")

const FIXTURE := "res://tests/fixtures/npc/memory_dialogue.json"
const EMMA := "fixture.emma"
const EMMA_NAME := "fixture.emma_name"
const EMMA_PLAYER := "fixture.emma_player"

const LINE_FIRST := "FIRST: Hi, I don't think we've met."
const LINE_MET := "MET: Good to see you again."
const LINE_POSITIVE := "POSITIVE: That was such a happy hello last time."
const LINE_CALM := "CALM: Nice and easy, like last time."
const LINE_STRESSFUL := "STRESSFUL: I hope today goes smoother than last time."
const LINE_CHECK_IN := "CHECK-IN: Was the little one all right after that?"
const LINE_RECOVERY := "RECOVERY: Oh good, you both look much calmer now."

const CONCERN := "puppy_overwhelmed"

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


## A fresh world: {memory, rules, db, state (the runner's GameState), mem_state}. The DB loads the
## fixture file, or `data` (a parsed {"dialogues": [...]}) when given.
func _world(data: Dictionary = {}) -> Dictionary:
	var mem_state: Node = _node(GameStateScript)
	var events: Node = _node(EventsScript)
	var state: Node = _node(GameStateScript)
	var memory := NpcMemory.new(mem_state, events)
	var rules := DialogueRules.new()
	assert_true(NpcDialogueRules.register(rules, memory), "register on a fresh rules")
	var db: DialogueDB
	if data.is_empty():
		db = DialogueDB.load_files(PackedStringArray([FIXTURE]), rules)
	else:
		db = DialogueDB.from_data(data, "memory_dialogue (variants reordered)", rules)
	assert_eq(db.get_errors(), PackedStringArray(), "the fixture dialogue validates")
	return {"memory": memory, "rules": rules, "db": db, "state": state, "mem_state": mem_state}


## Runs `id` on a fresh runner over the world's db and state to its end. Returns the text of the
## first node (the line that played), joined by newlines for a multi-panel node.
func _play(world: Dictionary, id: String) -> String:
	var runner := DialogueRunner.new(world["db"], world["state"])
	assert_true(runner.start(id), "start %s" % id)
	var view: Dictionary = runner.current()
	var line: String = "\n".join(view.get("text", PackedStringArray()))
	var guard := 0
	while not runner.is_finished() and guard < 10:
		runner.advance()
		guard += 1
	assert_true(runner.is_finished(), "%s finishes" % id)
	return line


func _interaction(event_id: String, outcome: String, tone: String, extra: Dictionary = {}) -> Dictionary:
	var data: Dictionary = {"event_id": event_id, "outcome": outcome, "tone": tone}
	data.merge(extra)
	return data


func _set_names(world: Dictionary, puppy_name: String, player_name: String) -> void:
	var state: Node = world["state"]
	state.puppy.name = puppy_name
	state.player.name = player_name


func _fixture_data() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE))
	assert_true(parsed is Dictionary, "the fixture file parses")
	return parsed if parsed is Dictionary else {}


## The parsed fixture with `fixture.emma`'s variants in the order given by `indices`.
func _reordered(indices: Array) -> Dictionary:
	var data := _fixture_data()
	var dialogue: Dictionary = data["dialogues"][0]
	assert_eq(dialogue["id"], EMMA)
	var original: Array = dialogue["variants"]
	assert_eq(original.size(), 6, "six variants in the fixture")
	var reordered: Array = []
	for i: int in indices:
		reordered.append(original[i])
	dialogue["variants"] = reordered
	return data


# --- First meeting, repeat meeting, remembered outcomes ---

func test_fixture_loads_with_the_registered_forms() -> void:
	var world := _world()
	var db: DialogueDB = world["db"]
	assert_eq(db.list_ids(), PackedStringArray([EMMA, EMMA_NAME, EMMA_PLAYER]))


func test_first_meeting_plays_the_default_start() -> void:
	var world := _world()
	assert_eq(_play(world, EMMA), LINE_FIRST)
	# Playing a line records nothing: a read never creates a record.
	var memory: NpcMemory = world["memory"]
	assert_false(memory.has_met("emma"))
	assert_eq(_play(world, EMMA), LINE_FIRST, "still the first meeting")


func test_repeat_meeting_plays_the_met_line_after_record_met() -> void:
	var world := _world()
	var memory: NpcMemory = world["memory"]
	assert_eq(_play(world, EMMA), LINE_FIRST)
	assert_true(memory.record_met("emma"))
	assert_eq(_play(world, EMMA), LINE_MET)
	assert_eq(_play(world, EMMA), LINE_MET, "met stays until something newer happens")


func test_each_outcome_plays_its_matching_line() -> void:
	var cases: Array = [
		["positive", "petting", LINE_POSITIVE],
		["calm", "calm_walk", LINE_CALM],
		["stressful", "loud_noise", LINE_STRESSFUL],
	]
	for case: Array in cases:
		var world := _world()
		var memory: NpcMemory = world["memory"]
		assert_true(memory.record_interaction("emma", _interaction("e1", case[1], case[0])),
				"record %s" % case[0])
		assert_eq(memory.select_variant("emma").get("variant"), "outcome", "case %s" % case[0])
		assert_eq(_play(world, EMMA), case[2], "outcome %s" % case[0])


func test_outcome_lines_follow_the_latest_interaction_in_one_world() -> void:
	var world := _world()
	var memory: NpcMemory = world["memory"]
	memory.record_interaction("emma", _interaction("e1", "petting", "positive"))
	assert_eq(_play(world, EMMA), LINE_POSITIVE)
	memory.record_interaction("emma", _interaction("e2", "calm_walk", "calm"))
	assert_eq(_play(world, EMMA), LINE_CALM)
	memory.record_interaction("emma", _interaction("e3", "loud_noise", "stressful"))
	assert_eq(_play(world, EMMA), LINE_STRESSFUL)
	assert_eq(memory.get_errors().size(), 0)


func test_stressful_without_a_concern_never_plays_the_check_in() -> void:
	var world := _world()
	var memory: NpcMemory = world["memory"]
	memory.record_interaction("emma", _interaction("e1", "loud_noise", "stressful"))
	assert_eq(memory.get_concerns("emma"), {})
	assert_eq(_play(world, EMMA), LINE_STRESSFUL)


# --- The check-in and recovery sequence ---

func test_check_in_then_stressful_outcome_then_recovery_once_then_calm_outcome() -> void:
	var world := _world()
	var memory: NpcMemory = world["memory"]
	assert_eq(_play(world, EMMA), LINE_FIRST, "1. first meeting")

	assert_true(memory.record_interaction("emma", _interaction("e1", "overwhelmed", "stressful",
			{"concern": CONCERN})))
	assert_eq(memory.get_concerns("emma")[CONCERN], {"status": "open", "acknowledged": false})

	# 2. The check-in plays, and entering its node acknowledged the concern.
	assert_eq(_play(world, EMMA), LINE_CHECK_IN, "2. check-in")
	assert_eq(memory.get_concerns("emma")[CONCERN], {"status": "open", "acknowledged": true},
			"the check-in node's effect marked it")

	# 3. The next run is the stressful outcome, and it stays that way.
	assert_eq(_play(world, EMMA), LINE_STRESSFUL, "3. stressful outcome")
	assert_eq(_play(world, EMMA), LINE_STRESSFUL, "3. still the stressful outcome")

	# 4. A calm interaction resolves the concern: the recovery plays once, and acknowledges.
	assert_true(memory.record_interaction("emma", _interaction("e2", "calm_walk", "calm")))
	assert_eq(memory.get_concerns("emma")[CONCERN], {"status": "resolved", "acknowledged": false})
	assert_eq(_play(world, EMMA), LINE_RECOVERY, "4. recovery")
	assert_eq(memory.get_concerns("emma")[CONCERN], {"status": "resolved", "acknowledged": true},
			"the recovery node's effect marked it")

	# 5. The run after the recovery is the calm outcome, and recovery never repeats.
	assert_eq(_play(world, EMMA), LINE_CALM, "5. calm outcome")
	assert_eq(_play(world, EMMA), LINE_CALM, "5. recovery is not repeated")
	assert_eq(memory.get_errors().size(), 0, "no failed acknowledge along the way")


func test_check_in_is_the_trail_node_that_carries_the_effect() -> void:
	var world := _world()
	var memory: NpcMemory = world["memory"]
	memory.record_interaction("emma", _interaction("e1", "overwhelmed", "stressful",
			{"concern": CONCERN}))
	var runner := DialogueRunner.new(world["db"], world["state"])
	assert_true(runner.start(EMMA))
	assert_eq(runner.get_trail(), PackedStringArray(["check_in"]))
	assert_eq(runner.current()["speaker"], "Emma")
	assert_true(memory.get_concerns("emma")[CONCERN]["acknowledged"], "applied on entering the node")


func test_mixed_distress_and_space_selects_the_check_in() -> void:
	var world := _world()
	var memory: NpcMemory = world["memory"]
	assert_true(memory.record_interaction("emma", _interaction("e1", "overwhelmed", "stressful", {
		"concern": CONCERN,
		"tags": ["puppy_became_overwhelmed", "requested_more_space"],
	})))
	assert_true(memory.has_tag("emma", "puppy_became_overwhelmed"))
	assert_true(memory.has_tag("emma", "requested_more_space"))
	assert_eq(_play(world, EMMA), LINE_CHECK_IN, "the concern wins over the boundary tag")
	assert_true(memory.get_concerns("emma")[CONCERN]["acknowledged"])
	assert_eq(_play(world, EMMA), LINE_STRESSFUL, "then the stressful outcome")


func test_a_boundary_alone_never_plays_the_check_in() -> void:
	var world := _world()
	var memory: NpcMemory = world["memory"]
	memory.record_interaction("emma", _interaction("e1", "declined", "calm",
			{"tags": ["greeting_declined_politely", "requested_more_space"]}))
	assert_eq(_play(world, EMMA), LINE_CALM)


# --- Learned-name gate ---

func test_puppy_name_line_is_gated_on_the_tag() -> void:
	var world := _world()
	var memory: NpcMemory = world["memory"]
	_set_names(world, "Biscuit", "Riley")

	# Not learned: the plain line, which has neither the name nor a token.
	var plain := _play(world, EMMA_NAME)
	assert_eq(plain, "ASKS: Oh, is that your puppy?")
	assert_false("Biscuit" in plain)
	assert_false("{puppy}" in plain)

	# Met and a calm outcome without the tag: still not learned.
	memory.record_met("emma")
	memory.record_interaction("emma", _interaction("e1", "calm_walk", "calm"))
	assert_false(memory.knows_puppy_name("emma"))
	assert_eq(_play(world, EMMA_NAME), "ASKS: Oh, is that your puppy?")

	# Learned: the line uses {puppy} and the runner substitutes the state's name.
	assert_true(memory.record_interaction("emma", _interaction("e2", "intro", "positive",
			{"tags": ["learned_puppy_name"]})))
	assert_true(memory.knows_puppy_name("emma"))
	assert_eq(_play(world, EMMA_NAME), "KNOWS: There's Biscuit!")


func test_the_name_is_read_from_the_runners_state_at_play_time() -> void:
	var world := _world()
	var memory: NpcMemory = world["memory"]
	memory.record_interaction("emma", _interaction("e1", "intro", "positive",
			{"tags": ["learned_puppy_name"]}))
	_set_names(world, "Biscuit", "Riley")
	assert_eq(_play(world, EMMA_NAME), "KNOWS: There's Biscuit!")
	_set_names(world, "Pepper", "Riley")
	assert_eq(_play(world, EMMA_NAME), "KNOWS: There's Pepper!", "follows the state's puppy")
	# An unnamed puppy falls back to the runner's own wording: the line still plays.
	_set_names(world, "", "Riley")
	assert_eq(_play(world, EMMA_NAME), "KNOWS: There's your puppy!")


func test_memory_holds_no_name_string() -> void:
	var world := _world()
	var memory: NpcMemory = world["memory"]
	var mem_state: Node = world["mem_state"]
	_set_names(world, "Biscuit", "Riley")
	memory.record_interaction("emma", _interaction("e1", "intro", "positive",
			{"tags": ["learned_puppy_name", "learned_player_name"]}))
	_play(world, EMMA_NAME)
	_play(world, EMMA_PLAYER)
	_set_names(world, "Pepper", "Sam")
	_play(world, EMMA_NAME)
	_play(world, EMMA_PLAYER)
	for text: String in [var_to_str(memory.get_record("emma")), var_to_str(mem_state.npcs),
			var_to_str(mem_state.to_dict())]:
		for forbidden: String in ["Biscuit", "Pepper", "Riley", "Sam"]:
			assert_false(forbidden in text, "no %s in the stored memory" % forbidden)
	assert_true(memory.has_tag("emma", "learned_puppy_name"), "only the fact is stored")
	assert_true(memory.has_tag("emma", "learned_player_name"))


func test_player_name_line_is_gated_on_its_own_tag() -> void:
	var world := _world()
	var memory: NpcMemory = world["memory"]
	_set_names(world, "Biscuit", "Riley")
	var plain := _play(world, EMMA_PLAYER)
	assert_eq(plain, "ASKS-YOU: Hello, and you are?")
	assert_false("Riley" in plain)

	# The puppy's name being learned does not teach the player's.
	memory.record_interaction("emma", _interaction("e1", "intro", "positive",
			{"tags": ["learned_puppy_name"]}))
	assert_eq(_play(world, EMMA_PLAYER), "ASKS-YOU: Hello, and you are?")
	assert_eq(_play(world, EMMA_NAME), "KNOWS: There's Biscuit!")

	memory.record_interaction("emma", _interaction("e2", "intro_2", "positive",
			{"tags": ["learned_player_name"]}))
	assert_eq(_play(world, EMMA_PLAYER), "KNOWS-YOU: Hello, Riley!")
	_set_names(world, "Biscuit", "Sam")
	assert_eq(_play(world, EMMA_PLAYER), "KNOWS-YOU: Hello, Sam!")


# --- Order independence ---

## The memory states every case below is checked in: [name, expected line, driver Callable].
func _states() -> Array:
	return [
		["first_meeting", LINE_FIRST, func(_m: NpcMemory) -> void: pass],
		["met", LINE_MET, func(m: NpcMemory) -> void: m.record_met("emma")],
		["positive", LINE_POSITIVE, func(m: NpcMemory) -> void:
			m.record_interaction("emma", _interaction("e1", "petting", "positive"))],
		["calm", LINE_CALM, func(m: NpcMemory) -> void:
			m.record_interaction("emma", _interaction("e1", "calm_walk", "calm"))],
		["stressful", LINE_STRESSFUL, func(m: NpcMemory) -> void:
			m.record_interaction("emma", _interaction("e1", "loud_noise", "stressful"))],
		["concern_open", LINE_CHECK_IN, func(m: NpcMemory) -> void:
			m.record_interaction("emma", _interaction("e1", "overwhelmed", "stressful",
					{"concern": CONCERN}))],
		["concern_resolved", LINE_RECOVERY, func(m: NpcMemory) -> void:
			m.record_interaction("emma", _interaction("e1", "overwhelmed", "stressful",
					{"concern": CONCERN}))
			m.acknowledge("emma", CONCERN)
			m.record_interaction("emma", _interaction("e2", "calm_walk", "calm"))],
	]


func test_variant_order_does_not_change_which_line_plays() -> void:
	var orders: Array = [
		[0, 1, 2, 3, 4, 5],
		[5, 4, 3, 2, 1, 0],
		[3, 0, 5, 2, 4, 1],
		[2, 4, 1, 5, 0, 3],
		[5, 3, 1, 0, 2, 4],
	]
	for order: Array in orders:
		for entry: Array in _states():
			var world := _world(_reordered(order))
			var drive: Callable = entry[2]
			drive.call(world["memory"])
			assert_eq(_play(world, EMMA), entry[1], "order %s, state %s" % [order, entry[0]])


func test_reordered_variants_give_the_same_check_in_sequence() -> void:
	var world := _world(_reordered([5, 4, 3, 2, 1, 0]))
	var memory: NpcMemory = world["memory"]
	memory.record_interaction("emma", _interaction("e1", "overwhelmed", "stressful",
			{"concern": CONCERN, "tags": ["puppy_became_overwhelmed", "requested_more_space"]}))
	assert_eq(_play(world, EMMA), LINE_CHECK_IN)
	assert_eq(_play(world, EMMA), LINE_STRESSFUL)
	memory.record_interaction("emma", _interaction("e2", "calm_walk", "calm"))
	assert_eq(_play(world, EMMA), LINE_RECOVERY)
	assert_eq(_play(world, EMMA), LINE_CALM)
	assert_eq(memory.get_errors().size(), 0)


func test_exactly_one_fixture_variant_matches_in_each_state() -> void:
	for entry: Array in _states():
		var world := _world()
		var drive: Callable = entry[2]
		drive.call(world["memory"])
		var rules: DialogueRules = world["rules"]
		var matching := 0
		for variant: Dictionary in world["db"].get_dialogue(EMMA)["variants"]:
			if rules.evaluate(variant["if"], world["state"]):
				matching += 1
		if entry[0] == "first_meeting":
			assert_eq(matching, 0, "first meeting: none match, so the default start plays")
		else:
			assert_eq(matching, 1, "state %s: exactly one variant matches" % entry[0])


# --- Hygiene ---

func test_the_autoload_state_is_never_touched() -> void:
	var before: Dictionary = GameState.npcs.duplicate(true)
	var world := _world()
	var memory: NpcMemory = world["memory"]
	memory.record_interaction("emma", _interaction("e1", "overwhelmed", "stressful",
			{"concern": CONCERN, "tags": ["learned_puppy_name"]}))
	_play(world, EMMA)
	_play(world, EMMA_NAME)
	assert_eq(GameState.npcs, before, "the GameState autoload's npcs are untouched")

## World M2 T4: the seven walk dialogues in data/dialogue/walk.json (design §5). A dev draft for the
## design team's review. Loads the real folder with DialogueDB.load_default and drives a
## DialogueRunner on a fresh game_state.gd instance (never the GameState autoload), freed at the end.
extends "res://tests/test_case.gd"

const DialogueDB := preload("res://scripts/dialogue/dialogue_db.gd")
const DialogueRunner := preload("res://scripts/dialogue/dialogue_runner.gd")
const GameStateScript := preload("res://scripts/core/game_state.gd")

const WALK_PATH: String = "res://data/dialogue/walk.json"
const OLD_FILES: Array[String] = [
	"res://data/dialogue/house.json",
	"res://data/dialogue/neighborhood.json",
	"res://data/dialogue/puppy.json",
]
const DISCOVERIES: Array[String] = ["hedgehog", "cat", "duckling", "frog", "bunny"]
const SIGN_ID: String = "neighborhood.park_sign"
const ARRIVAL_ID: String = "neighborhood.park_arrival"
## A panel must fit the 464x72 dialogue panel.
const MAX_PANEL_CHARS: int = 110
## What the puppy does. None of these may appear in a discovery text (substring match, lowercase).
const PUPPY_VERBS: Array[String] = [
	"sniff", "bound", "trot", "watch", "approach", "investigate", "perk", "bark", "tail", "wag",
]
const RATING_WORDS: Array[String] = ["score", "point", "rating", "level", "safe", "dangerous"]


# --- Helpers ---

func _id(animal: String) -> String:
	return "neighborhood.discovery.%s" % animal


func _walk_ids() -> Array[String]:
	var ids: Array[String] = [SIGN_ID, ARRIVAL_ID]
	for animal: String in DISCOVERIES:
		ids.append(_id(animal))
	return ids


func _db() -> DialogueDB:
	var db: DialogueDB = DialogueDB.load_default()
	assert_eq(db.get_errors(), PackedStringArray(), "data/dialogue loads with no errors")
	return db


func _read_json(path: String) -> Dictionary:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert_true(data is Dictionary, "%s parses" % path)
	return data if data is Dictionary else {}


## Every raw panel of a dialogue (all nodes), as authored (tokens unreplaced).
func _panels(db: DialogueDB, id: String) -> PackedStringArray:
	var out: PackedStringArray = []
	var nodes: Dictionary = db.get_dialogue(id).get("nodes", {})
	for node_id: String in nodes:
		var text: Variant = nodes[node_id].get("text", [])
		var panels: Array = [text] if text is String else text
		for panel: String in panels:
			out.append(panel)
	return out


## Everything a player could read in a dialogue, lowercased, joined.
func _blob(db: DialogueDB, id: String) -> String:
	var parts: PackedStringArray = _panels(db, id)
	var nodes: Dictionary = db.get_dialogue(id).get("nodes", {})
	for node_id: String in nodes:
		if nodes[node_id].has("speaker"):
			parts.append(String(nodes[node_id]["speaker"]))
	return "\n".join(parts).to_lower()


func _has_digit(text: String) -> bool:
	for i: int in text.length():
		if text[i] >= "0" and text[i] <= "9":
			return true
	return false


func _fresh_state() -> Node:
	var gs: Node = GameStateScript.new()
	gs.puppy.name = "Biscuit"
	gs.player.name = "Sam"
	return gs


## Starts `id` and walks to the end, collecting each node's text lines. Fails on a choice.
func _play(r: DialogueRunner, id: String) -> Array:
	assert_true(r.start(id), "start %s" % id)
	var shown: Array = []
	var guard: int = 0
	while not r.is_finished() and guard < 16:
		assert_false(r.is_choice(), "%s has no choices" % id)
		shown.append(r.current()["text"])
		assert_true(r.advance())
		guard += 1
	assert_true(r.is_finished(), "%s finishes" % id)
	return shown


# --- Loading ---

func test_walk_file_is_marked_provisional_and_a_draft() -> void:
	var data: Dictionary = _read_json(WALK_PATH)
	assert_eq(data.get("_provisional"), true)
	var note: String = String(data.get("_note", ""))
	assert_true("draft" in note and "design team" in note and "01 §8" in note, "the note says draft for review")


func test_all_seven_ids_load_from_walk_json() -> void:
	var db: DialogueDB = _db()
	assert_eq(_walk_ids().size(), 7)
	for id: String in _walk_ids():
		assert_true(db.has(id), "has %s" % id)
		assert_eq(db.get_source(id), WALK_PATH, "%s comes from walk.json" % id)


func test_load_dir_with_fresh_rules_reads_walk_with_no_errors() -> void:
	var db: DialogueDB = DialogueDB.load_dir("res://data/dialogue")
	assert_eq(db.get_errors(), PackedStringArray())
	for id: String in _walk_ids():
		assert_true(db.has(id), "has %s" % id)


func test_every_pre_existing_id_is_still_present() -> void:
	var db: DialogueDB = _db()
	var seen: int = 0
	for path: String in OLD_FILES:
		var data: Dictionary = _read_json(path)
		for entry: Dictionary in data.get("dialogues", []):
			var id: String = String(entry["id"])
			assert_true(db.has(id), "%s still present" % id)
			assert_eq(db.get_source(id), path, "%s still comes from %s" % [id, path])
			seen += 1
	assert_true(seen > 0, "the old files were read")
	# opening-flow T11 added data/dialogue/opening.json (owner-approved, additive): its ids are not world's to count.
	var counted: int = 0
	for id: String in db.list_ids():
		if db.get_source(id) != "res://data/dialogue/opening.json":
			counted += 1
	assert_eq(counted, seen + 7, "no other id appeared or vanished")


# --- Discoveries ---

func test_each_discovery_has_a_variant_on_its_flag_with_a_one_line_repeat() -> void:
	var db: DialogueDB = _db()
	for animal: String in DISCOVERIES:
		var d: Dictionary = db.get_dialogue(_id(animal))
		var variants: Array = d.get("variants", [])
		assert_eq(variants.size(), 1, "%s has one variant" % animal)
		assert_eq(variants[0]["if"], {"flag": "walk.discovered.%s" % animal})
		var repeat_node: Dictionary = d["nodes"][variants[0]["start"]]
		assert_true(repeat_node["text"] is String, "%s repeat is one line" % animal)
		assert_false(repeat_node.has("choices"), "%s repeat has no choices" % animal)
		assert_false(repeat_node.has("effects"), "%s repeat has no effects" % animal)


func test_discovery_first_visit_is_two_panels_with_no_effects_or_choices() -> void:
	var db: DialogueDB = _db()
	for animal: String in DISCOVERIES:
		var d: Dictionary = db.get_dialogue(_id(animal))
		var first: Dictionary = d["nodes"][d["start"]]
		assert_true(first["text"] is Array and first["text"].size() == 2, "%s first visit has two panels" % animal)
		for node_id: String in d["nodes"]:
			assert_false(d["nodes"][node_id].has("effects"), "%s/%s has no effects" % [animal, node_id])
			assert_false(d["nodes"][node_id].has("choices"), "%s/%s has no choices" % [animal, node_id])


func test_runner_plays_first_visit_then_repeat_and_leaves_the_flag_alone() -> void:
	var db: DialogueDB = _db()
	for animal: String in DISCOVERIES:
		var flag: String = "walk.discovered.%s" % animal
		var gs: Node = _fresh_state()
		var r := DialogueRunner.new(db, gs)
		var flags_before: Dictionary = gs.flags.duplicate(true)

		var first: Array = _play(r, _id(animal))
		assert_eq(first.size(), 1, "%s first visit is one node" % animal)
		assert_eq(first[0].size(), 2, "%s first visit shows 2 lines" % animal)
		assert_false(gs.flags.has(flag), "%s: the runner leaves the flag unset" % animal)
		assert_eq(gs.flags, flags_before, "%s: first visit changes no flag" % animal)

		gs.set_flag(flag, true)
		var flags_set: Dictionary = gs.flags.duplicate(true)
		var again: Array = _play(r, _id(animal))
		assert_eq(again.size(), 1)
		assert_eq(again[0].size(), 1, "%s repeat shows 1 line" % animal)
		assert_true(again[0][0] != first[0][0], "%s repeat differs from the first panel" % animal)
		assert_eq(gs.get_flag(flag), true, "%s: the flag is unchanged by the repeat" % animal)
		assert_eq(gs.flags, flags_set, "%s: the repeat changes no flag" % animal)
		gs.free()


func test_discovery_text_has_no_puppy_verb_token_or_digit() -> void:
	var db: DialogueDB = _db()
	for animal: String in DISCOVERIES:
		var text: String = _blob(db, _id(animal))
		assert_true(text.length() > 0)
		for verb: String in PUPPY_VERBS:
			assert_false(verb in text, "%s text has no '%s'" % [animal, verb])
		assert_false("{puppy}" in text, "%s text has no {puppy}" % animal)
		assert_false("{player}" in text, "%s text has no {player}" % animal)
		assert_false(_has_digit(text), "%s text has no digit" % animal)


# --- Sign and arrival ---

func test_park_sign_has_a_speaker_and_names_the_way() -> void:
	var db: DialogueDB = _db()
	var d: Dictionary = db.get_dialogue(SIGN_ID)
	var node: Dictionary = d["nodes"][d["start"]]
	assert_true(node.has("speaker") and String(node["speaker"]) != "", "the sign has a speaker")
	assert_false(d.has("variants"), "the sign has no variants")
	assert_false(node.has("effects"), "the sign sets no flag")
	var text: String = String(node["text"]).to_lower()
	assert_true("park" in text and "gate" in text, "it names the goal and the way")


func test_park_arrival_is_two_neutral_panels() -> void:
	var db: DialogueDB = _db()
	var d: Dictionary = db.get_dialogue(ARRIVAL_ID)
	assert_eq(d["nodes"].size(), 1)
	assert_eq(_panels(db, ARRIVAL_ID).size(), 2, "exactly two panels")
	var text: String = _blob(db, ARRIVAL_ID)
	assert_false("{puppy}" in text, "no {puppy}")
	assert_false("emma" in text, "no mention of Emma")
	var node: Dictionary = d["nodes"][d["start"]]
	assert_false(node.has("effects") or node.has("choices"), "no effects, no choices")
	var gs: Node = _fresh_state()
	var flags_before: Dictionary = gs.flags.duplicate(true)
	var shown: Array = _play(DialogueRunner.new(db, gs), ARRIVAL_ID)
	assert_eq(shown[0].size(), 2)
	assert_eq(gs.flags, flags_before, "the arrival sets no flag")
	gs.free()


# --- Whole set ---

func test_no_digit_rating_word_or_safety_label_in_any_of_the_seven() -> void:
	var db: DialogueDB = _db()
	for id: String in _walk_ids():
		var text: String = _blob(db, id)
		assert_false(_has_digit(text), "%s has no digit" % id)
		for word: String in RATING_WORDS:
			assert_false(word in text, "%s has no '%s'" % [id, word])


func test_every_panel_fits_the_box() -> void:
	var db: DialogueDB = _db()
	for id: String in _walk_ids():
		for panel: String in _panels(db, id):
			assert_true(panel.length() <= MAX_PANEL_CHARS, "%s panel is %d chars: %s" % [id, panel.length(), panel])

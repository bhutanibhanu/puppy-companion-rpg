## home-actions T11 (design 5.7): the outdoor narration says only what the sprites show, and NOTHING else outdoors changed. Mrs. Wilson's petting scene shows only the puppy's
## emote (npc_memory_wiring.gd calls react(emote) and nothing moves), so the eight temperament narration lines now name that emote. Every rule, outcome, tag, reward, memory
## and cooldown file, Emma's and Cooper's data and tuning, and every other node of the dialogue file are pinned byte-identical (hashes of the untouched files, and the edited file
## compared with a copy of it from before the edit once the eight lines are blanked).
extends "res://tests/test_case.gd"


const DIALOGUE: String = "res://data/npcs/dialogue/mrs_wilson.json"
const BEFORE: String = "res://tests/fixtures/opening/mrs_wilson_dialogue_before.json"
const PETTING: String = "res://data/npcs/petting/mrs_wilson.json"
const LINES: Array[String] = ["enjoy_curious", "enjoy_cautious", "enjoy_playful", "enjoy_default", "avoid_curious", "avoid_cautious", "avoid_playful", "avoid_default"]
## sha256 of every outdoor data file this task must not touch (taken before the edit).
const UNTOUCHED: Dictionary = {
	"res://data/encounters/emma_cooper/dialogue.json": "7334a5e99b99a233c96efe63ab965ad1aecddbf0160d0e762ce684166b74c79d",
	"res://data/encounters/emma_cooper/encounter.json": "0afe7e2ee86500798d4417b957843a8503a64355dac5057153c2f75479f0f031",
	"res://data/encounters/emma_cooper/tuning.json": "3c70afb5acc0c5b1a66b54eb683b3cc216673721652b9984d7d62d2ae55e89ac",
	"res://data/npcs/emma.json": "b2758482ecc9a9a961d9fb30f8c652c0158f3eaccfdbabd8fd3e22b5e71c9b79",
	"res://data/npcs/mrs_wilson.json": "5ddf4e16af94d009c490816f665a878826a3dc235d1a31b51bb7d23e2d82c5ef",
	"res://data/npcs/dialogue/emma.json": "a4943586fd257ec16cb3720bbb807ea3d76f403ff2b8e751ea2206d0a067e6f3",
	"res://data/npcs/petting/mrs_wilson.json": "0b883dfa1cd8b9f3aed2fd73adf3352c9f1d4bf797787327ffb736ac8277cc15",
}
## Actions the petting scene never draws (the puppy does not move there).
const NOT_SHOWN: Array[String] = ["sniff", "sniffs", "leans", "lean", "wiggles", "wagging", "tail", "nudges", "shrinks", "skips", "scratch", "steps", "step", "behind"]


func _json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _words(text: String) -> PackedStringArray:
	return text.to_lower().replace(",", " ").replace(".", " ").split(" ", false)


func test_the_untouched_outdoor_data_files_are_byte_identical() -> void:
	for path: String in UNTOUCHED:
		assert_eq(FileAccess.get_sha256(path), UNTOUCHED[path], "%s is unchanged" % path)


func test_every_other_node_of_the_petting_dialogue_file_is_unchanged() -> void:
	var now: Dictionary = _json(DIALOGUE)
	var before: Dictionary = _json(BEFORE)
	for data: Dictionary in [now, before]:
		var nodes: Dictionary = (data["dialogues"] as Array)[0]["nodes"]
		for id: String in LINES:
			assert_true(nodes.has(id), "%s exists" % id)
			nodes[id]["text"] = ""
	assert_eq(JSON.stringify(now, "\t", true), JSON.stringify(before, "\t", true), "only the eight narration texts differ from before the edit")


func test_each_narration_line_names_the_emote_the_scene_shows_and_no_action_it_does_not() -> void:
	var nodes: Dictionary = (_json(DIALOGUE)["dialogues"] as Array)[0]["nodes"]
	var emotes: Dictionary = _json(PETTING)["emotes"]
	for id: String in LINES:
		var parts: PackedStringArray = id.split("_")
		var comfortable: bool = parts[0] == "enjoy"
		var set: Dictionary = emotes["comfortable" if comfortable else "uneasy"]
		var temperament: String = parts[1]
		var emote: String = str(set.get(temperament, set["default"]))
		var words: PackedStringArray = _words(str(nodes[id]["text"]))
		assert_true(emote in words, "%s names the emote it shows (%s): %s" % [id, emote, words])
		for word: String in NOT_SHOWN:
			assert_false(word in words, "%s doesn't claim \"%s\" (nothing is drawn for it)" % [id, word])
		assert_true("puppy" in words, "%s still talks about the puppy" % id)


func test_the_outcome_each_line_reports_is_the_one_the_rules_decided() -> void:
	# comfortable: petted; uneasy: it would rather not be touched or stays out of reach. The lines say so without a drawn action.
	var nodes: Dictionary = (_json(DIALOGUE)["dialogues"] as Array)[0]["nodes"]
	for id: String in LINES:
		var text: String = str(nodes[id]["text"]).to_lower()
		if id.begins_with("enjoy"):
			assert_true("pet" in text, "%s reports a gentle pet" % id)
		else:
			assert_true("uneasy" in text, "%s reports it was uneasy" % id)

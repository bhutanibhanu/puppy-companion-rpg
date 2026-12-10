## T11: data/dialogue/opening.json (new) and the house.leash wording (spec 09: the leash clips on at once).
extends "res://tests/test_case.gd"

const DialogueDB := preload("res://scripts/dialogue/dialogue_db.gd")
const DialogueRunner := preload("res://scripts/dialogue/dialogue_runner.gd")

const OTHER_ENTRIES: String = "res://tests/fixtures/opening/house_other_entries.json"
## The dialogue panel holds about 3 lines of 60 characters; the dialogue lane's own content tests use 110.
const MAX_PANEL_CHARS: int = 110
const LONG_NAME: String = "ABCDEFGHIJKL"  # 12 characters, the longest name the screens accept
const NEW_IDS: Array[String] = ["opening.intro", "opening.front_door.meet_first", "opening.goal"]


func _db() -> DialogueDB:
	return DialogueDB.load_default()


func _json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _panels(node: Dictionary) -> Array:
	var text: Variant = node.get("text", "")
	return text if text is Array else [text]


func test_the_new_dialogues_load_with_no_error_and_no_duplicate_id() -> void:
	var db: DialogueDB = _db()
	assert_eq(db.get_errors(), PackedStringArray(), "the whole data/dialogue folder loads clean")
	for id: String in NEW_IDS:
		assert_true(db.has(id), "%s exists" % id)
		assert_eq(db.get_source(id), "res://data/dialogue/opening.json", "%s comes from opening.json" % id)
	var seen: Dictionary = {}
	for file: String in DirAccess.get_files_at("res://data/dialogue"):
		if not file.ends_with(".json"):
			continue
		for entry: Dictionary in _json("res://data/dialogue/" + file)["dialogues"]:
			assert_false(seen.has(entry["id"]), "%s is defined once (also in %s)" % [entry["id"], seen.get(entry["id"], "")])
			seen[entry["id"]] = file


func test_the_intro_has_three_panels_and_the_goal_two_and_the_goal_names_the_park() -> void:
	var data: Dictionary = _json("res://data/dialogue/opening.json")
	var by_id: Dictionary = {}
	for entry: Dictionary in data["dialogues"]:
		by_id[entry["id"]] = entry
	assert_eq(_panels(by_id["opening.intro"]["nodes"]["arrive"]).size(), 3, "three panels")
	assert_eq(_panels(by_id["opening.goal"]["nodes"]["goal"]).size(), 2, "two panels")
	var goal_text: String = " ".join(_panels(by_id["opening.goal"]["nodes"]["goal"]))
	assert_has(goal_text.to_lower(), "park", "the goal line names the walk's purpose (AC-4)")
	assert_has(_panels(by_id["opening.intro"]["nodes"]["arrive"])[2], "say hello", "the intro ends by pointing at the puppy")


func test_every_new_and_changed_panel_fits_the_box_with_twelve_character_names() -> void:
	var checked: int = 0
	var entries: Array = []
	entries.append_array(_json("res://data/dialogue/opening.json")["dialogues"])
	for entry: Dictionary in _json("res://data/dialogue/house.json")["dialogues"]:
		if entry["id"] == "house.leash":
			entries.append(entry)
	for entry: Dictionary in entries:
		for node_id: String in entry["nodes"]:
			for panel: String in _panels(entry["nodes"][node_id]):
				var shown: String = panel.replace("{puppy}", LONG_NAME).replace("{player}", LONG_NAME)
				assert_true(shown.length() <= MAX_PANEL_CHARS, "%s/%s is %d chars with long names: %s" % [entry["id"], node_id, shown.length(), shown])
				checked += 1
	assert_true(checked >= 10, "panels were actually checked (%d)" % checked)


func test_the_leash_says_it_clips_on_and_keeps_its_flag_and_reactions() -> void:
	var house: Dictionary = _json("res://data/dialogue/house.json")
	var leash: Dictionary = {}
	for entry: Dictionary in house["dialogues"]:
		if entry["id"] == "house.leash":
			leash = entry
	assert_false(leash.is_empty())
	var take: Dictionary = leash["nodes"]["take"]
	assert_has(take["text"], "clip it onto {puppy}'s collar", "the clip-on wording (spec 09)")
	assert_eq(take["effects"], [{"set_flag": "day1.has_leash"}], "the flag and nothing else (no stats)")
	assert_has(leash["nodes"]["already_have"]["text"], "already clipped on")
	assert_eq(leash["variants"], [{"if": {"flag": "day1.has_leash"}, "start": "already_have"}], "repeat visits unchanged")
	assert_eq(leash["start"], "take")
	var fixture: Dictionary = _json(OTHER_ENTRIES)
	for reaction_id: String in fixture["leash_reactions"]:
		assert_eq(leash["nodes"][reaction_id], fixture["leash_reactions"][reaction_id], "%s unchanged" % reaction_id)
	assert_eq(take["next"].size(), 4, "three temperament reactions plus the default")


func test_no_other_house_dialogue_changed() -> void:
	var fixture: Dictionary = _json(OTHER_ENTRIES)
	var now: Array = []
	## house.food_bowl is the ask of the breakfast action since home-actions T5 and house.food_bowl_ate its result (new); both are pinned by
	## tests/dialogue/test_content_house.gd and tests/opening/test_home_feeding.gd. Every other entry must still equal main.
	var changed_by_home_actions: Array[String] = ["house.leash", "house.food_bowl", "house.food_bowl_ate"]
	for entry: Dictionary in _json("res://data/dialogue/house.json")["dialogues"]:
		if not changed_by_home_actions.has(entry["id"]):
			now.append(entry)
	var expected: Array = fixture["entries"].filter(func(e: Dictionary) -> bool: return not changed_by_home_actions.has(e["id"]))
	assert_eq(now.size(), expected.size())
	for i: int in now.size():
		assert_eq(JSON.stringify(now[i], "\t", true), JSON.stringify(expected[i], "\t", true),
				"%s is unchanged from main" % now[i]["id"])


func test_the_leash_dialogue_runs_to_the_clip_on_line_and_sets_the_flag() -> void:
	var gs: Node = preload("res://scripts/core/game_state.gd").new()
	var runner := DialogueRunner.new(_db(), gs)
	assert_true(runner.start("house.leash"))
	var first: Dictionary = runner.current()
	assert_has(" ".join(first["text"]), "clip it onto")
	assert_eq(gs.get_flag("day1.has_leash"), true, "the flag is set on entering the node (A-008)")
	gs.free()


func test_the_notes_mark_the_wording_provisional() -> void:
	assert_eq(_json("res://data/dialogue/opening.json")["_provisional"], true)
	assert_has(String(_json("res://data/dialogue/opening.json")["_note"]).to_lower(), "provisional")

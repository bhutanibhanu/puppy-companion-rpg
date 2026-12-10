## dialogue-m1 T7: the first puppy meeting (data/dialogue/puppy.json, 01 §3 step 5, A-011) and the
## neighborhood sign (data/dialogue/neighborhood.json). Every test loads the real data with
## DialogueDB.load_default() and walks it on a fresh game_state.gd instance (never the GameState
## autoload), freed at the end. Stats are set to 50 first so no provisional delta is clamped.
extends "res://tests/test_case.gd"

const DialogueDB := preload("res://scripts/dialogue/dialogue_db.gd")
const DialogueRunner := preload("res://scripts/dialogue/dialogue_runner.gd")
const GameStateScript := preload("res://scripts/core/game_state.gd")
const PuppyState := preload("res://scripts/core/puppy_state.gd")
const HomeCommit := preload("res://tests/opening/home_commit.gd")

const PUPPY_PATH: String = "res://data/dialogue/puppy.json"
const HOOD_PATH: String = "res://data/dialogue/neighborhood.json"
const MEET: String = "puppy.first_meeting"
const SIGN: String = "neighborhood.sign"
const MET: String = "day1.met_puppy"
const TEMPERAMENTS: Array[String] = ["curious", "cautious", "playful"]
## Menu order: the visible choice index of each option.
const OPTIONS: Array[String] = ["kneel", "call", "space"]
const OPTION_TEXT: Array[String] = ["Stay still", "Call Biscuit over", "Give Biscuit some space"]
## home-actions T7: the ask only records the request; the RESULT dialogue (one per option) holds the flag, the stats and the two facts.
const RESULTS: Dictionary = {"kneel": "puppy.first_meeting_kneel", "call": "puppy.first_meeting_call", "space": "puppy.first_meeting_space"}
const RESULT_FACTS: Dictionary = {
	"kneel": {"curious": "came_over", "cautious": "hesitated_then_came", "playful": "came_over_with_hop", "": "came_over"},
	"call": {"curious": "came_over", "cautious": "came_over_slowly", "playful": "came_over_with_hop", "": "came_over"},
	"space": {"curious": "explored_then_came", "cautious": "came_over_slowly", "playful": "explored_then_came", "": "came_over"},
}
## Words the result texts must not use (design 5.1): touch and acts no sprite performs.
const DROPPED_WORDS: Array[String] = ["lap", "lick", "licks", "palm", "bound", "bounds", "race", "races", "racing", "play-bow", "sock", "curl", "curls",
		"tumble", "tumbles", "creep", "creeps", "zoom", "zooms", "sniff", "sniffs", "nose", "pads"]
## The provisional first-meeting effects (A-011): option -> temperament -> stat deltas.
const EXPECTED: Dictionary = {
	"kneel": {
		"curious": {"bond": 3.0},
		"cautious": {"bond": 2.0, "stress": -1.0},
		"playful": {"bond": 2.0},
		"": {"bond": 2.0},
	},
	"call": {
		"curious": {"bond": 2.0},
		"cautious": {"bond": 1.0, "confidence": 1.0},
		"playful": {"bond": 3.0},
		"": {"bond": 2.0},
	},
	"space": {
		"curious": {"bond": 1.0, "confidence": 2.0},
		"cautious": {"bond": 3.0, "stress": -1.0},
		"playful": {"bond": 1.0, "confidence": 1.0},
		"": {"bond": 2.0},
	},
}
## A panel must fit the 480x270 dialogue box (about 3 lines of 60 characters).
const MAX_PANEL_CHARS: int = 110


# --- Helpers ---

func _db() -> DialogueDB:
	var db: DialogueDB = DialogueDB.load_default()
	assert_eq(db.get_errors(), PackedStringArray(), "data/dialogue loads with no errors")
	return db


func _state(temperament: String = "") -> Node:
	var gs: Node = GameStateScript.new()
	gs.puppy.name = "Biscuit"
	gs.player.name = "Sam"
	gs.puppy.temperament_id = temperament
	for stat: String in PuppyState.STATS:
		gs.puppy.set_stat(stat, 50.0)
	return gs


func _stats(gs: Node) -> Dictionary:
	var out: Dictionary = {}
	for stat: String in PuppyState.STATS:
		out[stat] = gs.puppy.get_stat(stat)
	return out


func _snapshot(gs: Node) -> Dictionary:
	return {"flags": gs.flags.duplicate(true), "stats": _stats(gs)}


func _gain(before: Dictionary, after: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for stat: String in before:
		if after[stat] != before[stat]:
			out[stat] = after[stat] - before[stat]
	return out


## Starts `id`, takes the visible choice at `pick` on every menu, and walks to the end. Returns
## every text panel seen (joined), the last panel, and the node trail.
func _walk(r: DialogueRunner, id: String, pick: int = 0) -> Dictionary:
	assert_true(r.start(id), "start %s" % id)
	var text: PackedStringArray = []
	var guard: int = 0
	while not r.is_finished() and guard < 64:
		var view: Dictionary = r.current()
		text.append_array(view["text"])
		if r.is_choice():
			assert_true(r.choose(pick), "%s: choose %d at %s" % [id, pick, view["node"]])
		else:
			assert_true(r.advance())
		guard += 1
	assert_true(r.is_finished(), "%s finishes" % id)
	return {"text": "\n".join(text), "last": text[text.size() - 1] if text.size() > 0 else "",
			"trail": r.get_trail()}


## Walks the first meeting with option `pick` for `temperament` on a fresh state: the ask, then (as HomeActions does after the shown sequence) the matching
## result dialogue. Returns the ask trail and text, the result trail and text, the stat gain, the met flag, the request and the two published facts.
func _meet(db: DialogueDB, temperament: String, pick: int) -> Dictionary:
	var gs: Node = _state(temperament)
	var before: Dictionary = _stats(gs)
	var ask: Dictionary = _walk(DialogueRunner.new(db, gs), MEET, pick)
	var walk: Dictionary = {"ask_trail": ask["trail"], "ask_text": ask["text"], "request": gs.get_flag("home.request"),
			"met_after_ask": gs.get_flag(MET), "gain_after_ask": _gain(before, _stats(gs))}
	var result: Dictionary = _walk(DialogueRunner.new(db, gs), RESULTS[OPTIONS[pick]], 0)
	walk["trail"] = result["trail"]
	walk["text"] = result["text"]
	walk["last"] = result["last"]
	# Round 3: the result text writes nothing; the commit block's effects (data/opening/home_actions.json) carry the flag, the numbers and the facts.
	walk["met_after_result_text"] = gs.get_flag(MET)
	walk["gain_after_result_text"] = _gain(before, _stats(gs))
	assert_true(HomeCommit.apply(gs, "meet_" + OPTIONS[pick]), "the commit block's effects")
	walk["gain"] = _gain(before, _stats(gs))
	walk["met"] = gs.get_flag(MET)
	walk["choice_fact"] = gs.get_flag("home.first_meeting.choice")
	walk["result_fact"] = gs.get_flag("home.first_meeting.result")
	gs.free()
	return walk


func _panels(db: DialogueDB, id: String) -> Array[String]:
	var out: Array[String] = []
	var nodes: Dictionary = db.get_dialogue(id)["nodes"]
	for node_id: String in nodes:
		var text: Variant = nodes[node_id].get("text", [])
		for panel: String in ([text] if text is String else text):
			out.append(panel)
	return out


# --- Loading ---

func test_both_ids_load_from_their_files() -> void:
	var db: DialogueDB = _db()
	assert_true(db.has(MEET))
	assert_true(db.has(SIGN))
	assert_eq(db.get_source(MEET), PUPPY_PATH)
	assert_eq(db.get_source(SIGN), HOOD_PATH)


func test_files_are_marked_provisional() -> void:
	for path: String in [PUPPY_PATH, HOOD_PATH]:
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		assert_true(data is Dictionary, "%s parses" % path)
		assert_eq(data.get("_provisional"), true, "%s is provisional" % path)
		assert_true(data.get("_note") is String and "01 §8" in data["_note"], "%s note cites 01 §8" % path)


func test_every_panel_fits_the_box() -> void:
	var db: DialogueDB = _db()
	for id: String in [MEET, SIGN] + RESULTS.values():
		for panel: String in _panels(db, id):
			assert_true(panel.length() <= MAX_PANEL_CHARS, "%s panel is %d chars: %s" % [id, panel.length(), panel])


# --- First meeting ---

func test_intro_then_a_three_option_menu_without_esc() -> void:
	var gs: Node = _state("curious")
	var r := DialogueRunner.new(_db(), gs)
	var before: Dictionary = _snapshot(gs)
	assert_true(r.start(MEET))
	assert_eq(r.current()["node"], "intro")
	assert_has(r.current()["text"][0], "Biscuit sits in front of you", "true now: the player stands next to the sitting puppy")
	assert_true(r.advance())
	assert_true(r.is_choice())
	assert_eq(r.current()["choices"].map(func(c: Dictionary) -> String: return c["text"]), OPTION_TEXT)
	assert_false(r.current()["cancel_allowed"], "the opening moment has no Esc")
	assert_false(r.cancel())
	assert_true(r.is_choice(), "still on the menu")
	assert_eq(_snapshot(gs), before, "nothing applies before a choice")
	gs.free()


## The 3x3 matrix: every option for every temperament records its request on the ask (nothing else), and its result sets the flag, applies exactly the data's
## effects, publishes the choice and the result facts and shows a temperament-specific reaction.
func test_matrix_flag_effects_and_reactions() -> void:
	var db: DialogueDB = _db()
	for pick: int in OPTIONS.size():
		var option: String = OPTIONS[pick]
		var reactions: Dictionary = {}
		for temperament: String in TEMPERAMENTS:
			var label: String = "%s/%s" % [option, temperament]
			var walk: Dictionary = _meet(db, temperament, pick)
			assert_eq(walk["ask_trail"], PackedStringArray(["intro", "ask", option]), label)
			assert_eq(walk["request"], "meet_" + option, "%s: the ask records the request" % label)
			assert_eq(walk["met_after_ask"], null, "%s: the ask alone does not meet" % label)
			assert_eq(walk["gain_after_ask"], {}, "%s: the ask alone gives no stat" % label)
			assert_eq(walk["trail"], PackedStringArray([temperament]), label)
			assert_eq(walk["met_after_result_text"], null, "%s: the result text alone writes no flag (round 3)" % label)
			assert_eq(walk["gain_after_result_text"], {}, "%s: the result text alone gives no stat" % label)
			assert_eq(walk["met"], true, "%s sets %s" % [label, MET])
			assert_eq(walk["gain"], EXPECTED[option][temperament], "%s effects" % label)
			assert_eq(walk["choice_fact"], option, "%s: the choice fact" % label)
			assert_eq(walk["result_fact"], RESULT_FACTS[option][temperament], "%s: the result fact" % label)
			assert_false("{puppy}" in walk["text"], "%s: names substituted" % label)
			assert_has(walk["last"], "Biscuit", "%s: the reaction names the puppy" % label)
			reactions[walk["last"]] = temperament
		assert_eq(reactions.size(), 3, "%s: three temperaments, three different reactions" % option)


func test_default_temperament_takes_the_default_reaction() -> void:
	var db: DialogueDB = _db()
	var reactions: Dictionary = {}
	for pick: int in OPTIONS.size():
		var option: String = OPTIONS[pick]
		var walk: Dictionary = _meet(db, "", pick)
		assert_eq(walk["ask_trail"], PackedStringArray(["intro", "ask", option]))
		assert_eq(walk["trail"], PackedStringArray(["default"]))
		assert_eq(walk["met"], true)
		assert_eq(walk["gain"], {"bond": 2.0}, "%s with no temperament: bond +2" % option)
		assert_eq(walk["result_fact"], RESULT_FACTS[option][""])
		reactions[walk["last"]] = true
	assert_eq(reactions.size(), 3, "a different default line per option")


## The result texts say only what the sprites show (design 5.1): proximity and a friendly response, never touch, and none of the dropped words.
func test_result_texts_say_only_what_the_sprites_show() -> void:
	var db: DialogueDB = _db()
	for option: String in OPTIONS:
		var nodes: Dictionary = db.get_dialogue(RESULTS[option])["nodes"]
		for node_id: String in nodes:
			var words: PackedStringArray = str(nodes[node_id].get("text", "")).to_lower().replace(",", " ").replace(".", " ").split(" ", false)
			for word: String in DROPPED_WORDS:
				assert_false(word in words, "%s/%s doesn't say \"%s\"" % [RESULTS[option], node_id, word])


## No right or wrong answer (01 §3 step 5, §7): each option is the single biggest bond gain for
## some temperament, so none is best for all three. Computed from the walked stat changes.
func test_no_option_is_best_for_every_temperament() -> void:
	var db: DialogueDB = _db()
	var best_for: Dictionary = {}  # option -> [temperaments where it is the strict max bond gain]
	for option: String in OPTIONS:
		best_for[option] = []
	for temperament: String in TEMPERAMENTS:
		var bonds: Array[float] = []
		for pick: int in OPTIONS.size():
			bonds.append(float(_meet(db, temperament, pick)["gain"].get("bond", 0.0)))
		var top: float = bonds.max()
		var winners: Array[int] = []
		for pick: int in bonds.size():
			if bonds[pick] == top:
				winners.append(pick)
		assert_eq(winners.size(), 1, "%s: one option gains the most bond" % temperament)
		best_for[OPTIONS[winners[0]]].append(temperament)
	for option: String in OPTIONS:
		assert_true(best_for[option].size() < TEMPERAMENTS.size(), "%s is not best for every temperament" % option)
		assert_eq(best_for[option].size(), 1, "%s is the best for exactly one temperament" % option)


## Never punish a choice (01 §7): every branch gains bond, and nothing lowers bond, confidence or
## social comfort or raises stress.
func test_every_branch_ends_warmly() -> void:
	var db: DialogueDB = _db()
	for pick: int in OPTIONS.size():
		for temperament: String in TEMPERAMENTS + [""]:
			var label: String = "%s/%s" % [OPTIONS[pick], temperament]
			var gain: Dictionary = _meet(db, temperament, pick)["gain"]
			assert_true(gain.get("bond", 0.0) > 0.0, "%s gains bond" % label)
			for stat: String in ["bond", "confidence", "social_comfort"]:
				assert_true(gain.get(stat, 0.0) >= 0.0, "%s doesn't lower %s" % [label, stat])
			assert_true(gain.get("stress", 0.0) <= 0.0, "%s doesn't raise stress" % label)
			for stat: String in gain:
				assert_true(absf(gain[stat]) <= 3.0, "%s: %s change is small" % [label, stat])


func test_repeat_run_takes_the_again_variant_with_no_effects() -> void:
	var db: DialogueDB = _db()
	for temperament: String in TEMPERAMENTS + [""]:
		var gs: Node = _state(temperament)
		var r := DialogueRunner.new(db, gs)
		_walk(r, MEET, 2)
		_walk(DialogueRunner.new(db, gs), RESULTS["space"], 0)  # the result text after the shown sequence
		HomeCommit.apply(gs, "meet_space")  # and what the commit block writes
		var before: Dictionary = _snapshot(gs)
		var walk: Dictionary = _walk(r, MEET, 0)
		assert_eq(walk["trail"], PackedStringArray(["again"]), "%s: repeat variant" % temperament)
		assert_has(walk["text"], "Biscuit looks up at you")
		assert_eq(_snapshot(gs), before, "%s: the repeat changes no stat or flag" % temperament)
		gs.free()


func test_met_flag_set_elsewhere_skips_the_meeting() -> void:
	var gs: Node = _state("playful")
	gs.set_flag(MET)
	var before: Dictionary = _snapshot(gs)
	var walk: Dictionary = _walk(DialogueRunner.new(_db(), gs), MEET)
	assert_eq(walk["trail"], PackedStringArray(["again"]))
	assert_eq(_snapshot(gs), before)
	gs.free()


# --- Neighborhood sign ---

func test_sign_plays_lines_with_no_effects() -> void:
	var db: DialogueDB = _db()
	var gs: Node = _state("curious")
	var before: Dictionary = _snapshot(gs)
	var r := DialogueRunner.new(db, gs)
	var walk: Dictionary = _walk(r, SIGN)
	assert_eq(walk["trail"], PackedStringArray(["read"]))
	assert_eq(walk["text"], "A small sign on a post: PLEASE KEEP DOGS ON A LEASH. THANK YOU, NEIGHBORS!\n"
			+ "Someone has drawn a little paw print in the corner.")
	assert_eq(r.current(), {}, "finished")
	assert_eq(_snapshot(gs), before, "the sign changes nothing")
	var nodes: Dictionary = db.get_dialogue(SIGN)["nodes"]
	for node_id: String in nodes:
		assert_false(nodes[node_id].has("effects"), "no effects on %s" % node_id)
		assert_false(nodes[node_id].has("choices"), "no menu on %s" % node_id)
	gs.free()

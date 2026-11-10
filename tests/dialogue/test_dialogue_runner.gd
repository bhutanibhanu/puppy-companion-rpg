## dialogue-m1 T3: DialogueRunner walks validated dialogues (from_data fixtures) deterministically.
## Every test uses a fresh game_state.gd instance (never the GameState autoload) and frees it.
extends "res://tests/test_case.gd"

const DialogueDB := preload("res://scripts/dialogue/dialogue_db.gd")
const DialogueRunner := preload("res://scripts/dialogue/dialogue_runner.gd")
const GameStateScript := preload("res://scripts/core/game_state.gd")


# --- Helpers ---

## A DB holding `dialogues`, asserting they all validated.
func _db(dialogues: Array) -> DialogueDB:
	var db: DialogueDB = DialogueDB.from_data({"dialogues": dialogues}, "runner_fixture.json")
	assert_eq(db.get_errors(), PackedStringArray(), "fixture validates")
	return db


func _runner(dialogues: Array, gs: Node) -> DialogueRunner:
	return DialogueRunner.new(_db(dialogues), gs)


func _choice_texts(view: Dictionary) -> Array:
	var out: Array = []
	for c: Dictionary in view.get("choices", []):
		out.append(c["text"])
	return out


func _menu_dialogue() -> Dictionary:
	return {
		"id": "t.menu",
		"start": "menu",
		"nodes": {
			"menu": {"text": "Pick one.", "choices": [
				{"text": "Red", "next": "red"},
				{"text": "Green", "next": "green"},
				{"text": "Blue", "next": "blue"},
			]},
			"red": {"text": "Red it is."},
			"green": {"text": "Green it is.", "next": null},
			"blue": {"text": "Blue it is.", "next": "after"},
			"after": {"text": "Nice."},
		},
	}


# --- Tests ---

func test_linear_walk() -> void:
	var gs: Node = GameStateScript.new()
	var r: DialogueRunner = _runner([{
		"id": "t.linear",
		"start": "a",
		"nodes": {
			"a": {"speaker": "Mom", "text": "Hi.", "next": "b"},
			"b": {"text": ["One.", "Two."], "next": "c"},
			"c": {"text": "Bye.", "next": null},
		},
	}], gs)
	assert_true(r.is_finished(), "a new runner is finished")
	assert_eq(r.current(), {}, "nothing to show before start")
	assert_true(r.start("t.linear"))
	assert_false(r.is_finished())
	assert_false(r.is_choice())
	assert_eq(r.get_dialogue_id(), "t.linear")
	assert_eq(r.current(), {
		"speaker": "Mom",
		"text": PackedStringArray(["Hi."]),
		"choices": [],
		"cancel_allowed": false,
		"node": "a",
	})
	assert_true(r.advance())
	assert_eq(r.current()["speaker"], "", "no speaker = empty name row")
	assert_eq(r.current()["text"], PackedStringArray(["One.", "Two."]), "a text list is one entry per panel")
	assert_true(r.advance())
	assert_eq(r.current()["node"], "c")
	assert_true(r.advance(), "advancing into the end still counts")
	assert_true(r.is_finished())
	assert_eq(r.current(), {})
	assert_false(r.advance(), "advance when finished")
	assert_eq(r.get_dialogue_id(), "t.linear", "id kept after the end")
	assert_eq(r.get_trail(), PackedStringArray(["a", "b", "c"]))
	gs.free()


func test_branching_per_choice() -> void:
	var gs: Node = GameStateScript.new()
	var r: DialogueRunner = _runner([_menu_dialogue()], gs)
	var expected_trails: Array = [["menu", "red"], ["menu", "green"], ["menu", "blue", "after"]]
	for i in 3:
		assert_true(r.start("t.menu"))
		assert_true(r.is_choice())
		var view: Dictionary = r.current()
		assert_eq(_choice_texts(view), ["Red", "Green", "Blue"])
		assert_eq(view["choices"][i]["index"], i)
		assert_eq(view["text"], PackedStringArray(["Pick one."]), "the prompt line shows with the menu")
		assert_true(r.choose(i), "choose %d" % i)
		while not r.is_finished():
			assert_true(r.advance())
		assert_eq(r.get_trail(), PackedStringArray(expected_trails[i]), "branch %d" % i)
	gs.free()


func test_conditional_next_by_temperament() -> void:
	var gs: Node = GameStateScript.new()
	var r: DialogueRunner = _runner([{
		"id": "t.temper",
		"start": "eat",
		"nodes": {
			"eat": {"text": "{puppy} eats.", "next": [
				{"if": {"temperament": "playful"}, "to": "spin"},
				{"if": {"temperament": ["curious", "cautious"]}, "to": "sniff"},
				{"to": "plain"},
			]},
			"spin": {"text": "Spins!"},
			"sniff": {"text": "Sniffs first."},
			"plain": {"text": "Eats quietly."},
			"gate": {"text": "Only the bold.", "next": [{"if": {"temperament": "playful"}, "to": "spin"}]},
		},
		"variants": [{"if": {"flag": "t.gate"}, "start": "gate"}],
	}], gs)
	var cases: Dictionary = {"playful": "spin", "curious": "sniff", "cautious": "sniff", "": "plain"}
	for temperament: String in cases:
		gs.puppy.temperament_id = temperament
		r.start("t.temper")
		assert_true(r.advance())
		assert_eq(r.current().get("node"), cases[temperament], "temperament '%s'" % temperament)

	gs.set_flag("t.gate")
	gs.puppy.temperament_id = "cautious"
	r.start("t.temper")
	assert_true(r.advance(), "a list with no match still advances")
	assert_true(r.is_finished(), "no matching entry ends the dialogue")
	assert_eq(r.get_trail(), PackedStringArray(["gate"]))
	gs.free()


func test_variant_order_first_match_wins() -> void:
	var gs: Node = GameStateScript.new()
	var r: DialogueRunner = _runner([{
		"id": "t.variants",
		"variants": [
			{"if": {"flag": "t.a"}, "start": "va"},
			{"if": {"flag": "t.b"}, "start": "vb"},
		],
		"start": "s",
		"nodes": {"s": {"text": "Start."}, "va": {"text": "A."}, "vb": {"text": "B."}},
	}], gs)
	r.start("t.variants")
	assert_eq(r.current()["node"], "s", "no variant holds: fallback start")
	gs.set_flag("t.b")
	r.start("t.variants")
	assert_eq(r.current()["node"], "vb", "only b holds")
	gs.set_flag("t.a")
	r.start("t.variants")
	assert_eq(r.current()["node"], "va", "both hold: first in authored order wins")
	gs.set_flag("t.b", false)
	r.start("t.variants")
	assert_eq(r.current()["node"], "va", "only a holds")
	assert_eq(r.get_trail(), PackedStringArray(["va"]), "the trail starts at the variant node")
	gs.free()


func test_hidden_if_choices_map_visible_indices() -> void:
	var gs: Node = GameStateScript.new()
	var r: DialogueRunner = _runner([{
		"id": "t.hidden",
		"start": "menu",
		"nodes": {
			"menu": {"text": "What now?", "choices": [
				{"text": "Hug", "next": "hug", "if": {"stat": "bond", "gte": 60}},
				{"text": "Wave", "next": "wave"},
				{"text": "Secret", "next": "secret", "if": {"flag": "t.secret"}},
			]},
			"hug": {"text": "Hug."},
			"wave": {"text": "Wave."},
			"secret": {"text": "Secret."},
		},
	}], gs)
	r.start("t.hidden")
	var view: Dictionary = r.current()
	assert_eq(view["choices"], [{"text": "Wave", "index": 0}], "bond 50 and no flag: only Wave shows")
	assert_true(r.choose(0))
	assert_eq(r.current()["node"], "wave", "visible index 0 maps to the authored Wave")

	gs.puppy.bond = 70.0
	gs.set_flag("t.secret")
	r.start("t.hidden")
	assert_eq(_choice_texts(r.current()), ["Hug", "Wave", "Secret"])
	assert_true(r.choose(2))
	assert_eq(r.current()["node"], "secret")
	gs.free()


func test_once_choices_loop_back_to_menu() -> void:
	var gs: Node = GameStateScript.new()
	var r: DialogueRunner = _runner([{
		"id": "t.questions",
		"start": "menu",
		"nodes": {
			"menu": {"text": "Any questions?", "choices": [
				{"text": "Name?", "next": "name", "once": true},
				{"text": "Age?", "next": "age", "once": true},
				{"text": "That's all.", "next": null},
			]},
			"name": {"text": "Biscuit.", "next": "menu"},
			"age": {"text": "Ten weeks.", "next": "menu"},
		},
	}], gs)
	r.start("t.questions")
	assert_eq(_choice_texts(r.current()), ["Name?", "Age?", "That's all."])
	assert_true(r.choose(0))
	assert_true(r.advance(), "back to the menu")
	assert_eq(r.current()["choices"], [{"text": "Age?", "index": 0}, {"text": "That's all.", "index": 1}],
		"the asked question is hidden and indices are renumbered")
	assert_true(r.choose(0))
	assert_true(r.advance())
	assert_eq(_choice_texts(r.current()), ["That's all."])
	assert_true(r.choose(0))
	assert_true(r.is_finished())
	assert_eq(r.get_trail(), PackedStringArray(["menu", "name", "menu", "age", "menu"]))

	r.start("t.questions")
	assert_eq(_choice_texts(r.current()), ["Name?", "Age?", "That's all."], "once resets on a new run")
	gs.free()


func test_cancel_with_cancel_next() -> void:
	var gs: Node = GameStateScript.new()
	var r: DialogueRunner = _runner([{
		"id": "t.cancel",
		"start": "menu",
		"nodes": {
			"menu": {"text": "Go?", "cancel_next": "bye", "choices": [
				{"text": "Yes", "next": null, "effects": [{"set_flag": "t.went"}]},
			]},
			"bye": {"text": "Maybe later."},
		},
	}, {
		"id": "t.cancel_end",
		"start": "menu",
		"nodes": {"menu": {"text": "Go?", "cancel_next": null, "choices": [{"text": "Yes", "next": null}]}},
	}], gs)
	r.start("t.cancel")
	assert_true(r.current()["cancel_allowed"])
	assert_true(r.cancel())
	assert_eq(r.current()["node"], "bye")
	assert_eq(gs.get_flag("t.went"), null, "cancel applies no choice effects")
	assert_false(r.cancel(), "cancel on a line node")

	r.start("t.cancel")
	assert_true(r.choose(-1), "choose(-1) is cancel")
	assert_eq(r.current()["node"], "bye")

	r.start("t.cancel_end")
	assert_true(r.current()["cancel_allowed"])
	assert_true(r.cancel())
	assert_true(r.is_finished(), "cancel_next null ends the dialogue")
	gs.free()


func test_cancel_without_cancel_next_is_ignored() -> void:
	var gs: Node = GameStateScript.new()
	var r: DialogueRunner = _runner([_menu_dialogue()], gs)
	r.start("t.menu")
	var before: Dictionary = r.current()
	assert_false(before["cancel_allowed"])
	assert_false(r.cancel())
	assert_false(r.choose(-1))
	assert_eq(r.current(), before, "nothing changed")
	assert_eq(r.get_trail(), PackedStringArray(["menu"]))
	r.choose(0)
	r.advance()
	assert_false(r.cancel(), "cancel when finished")
	gs.free()


func test_node_and_choice_effects() -> void:
	var gs: Node = GameStateScript.new()
	var r: DialogueRunner = _runner([{
		"id": "t.effects",
		"start": "fill",
		"nodes": {
			"fill": {
				"text": "You fill the bowl.",
				"effects": [{"set_flag": "t.fed"}, {"stats": {"energy": 10, "bond": 2}}],
				"next": "ask",
			},
			"ask": {"text": "Pet?", "choices": [
				{"text": "Pet", "next": null, "effects": [{"stats": {"stress": -5, "bond": 3}}, {"set_flag": "t.pet", "value": "yes"}]},
				{"text": "No", "next": null},
			]},
		},
	}], gs)
	r.start("t.effects")
	assert_eq(gs.get_flag("t.fed"), true, "node effects apply on entry")
	assert_eq(gs.puppy.bond, 52.0)
	assert_eq(gs.puppy.energy, 100.0, "energy clamped at its max")
	r.current()
	r.current()
	assert_eq(gs.puppy.bond, 52.0, "current() never re-applies")
	assert_false(r.choose(5), "out of range")
	assert_true(r.advance())
	assert_eq(gs.puppy.bond, 52.0, "leaving the node applies nothing")
	assert_eq(gs.get_flag("t.pet"), null, "choice effects wait for the pick")
	assert_true(r.choose(0))
	assert_eq(gs.puppy.bond, 55.0)
	assert_eq(gs.puppy.stress, 0.0, "stress clamped at its min")
	assert_eq(gs.get_flag("t.pet"), "yes")
	assert_true(r.is_finished())
	gs.free()


## A node re-entered through a loop applies its effects again (design §4.2). The loader warns
## about this one (a stats node that reaches itself); the warning is expected.
func test_loop_reentry_reapplies_node_effects() -> void:
	var gs: Node = GameStateScript.new()
	var r: DialogueRunner = _runner([{
		"id": "t.loop",
		"start": "menu",
		"nodes": {
			"menu": {"text": "Again?", "choices": [
				{"text": "Pet", "next": "pet"},
				{"text": "Stop", "next": null},
			]},
			"pet": {"text": "Pat pat.", "effects": [{"stats": {"bond": 1}}], "next": "menu"},
		},
	}], gs)
	r.start("t.loop")
	r.choose(0)
	r.advance()
	r.choose(0)
	r.advance()
	r.choose(1)
	assert_eq(gs.puppy.bond, 52.0, "pet entered twice: +1 twice")
	assert_eq(r.get_trail(), PackedStringArray(["menu", "pet", "menu", "pet", "menu"]))
	gs.free()


func test_token_substitution() -> void:
	var gs: Node = GameStateScript.new()
	var r: DialogueRunner = _runner([{
		"id": "t.tokens",
		"start": "a",
		"nodes": {"a": {"speaker": "{puppy}", "text": ["{puppy} looks at {player}.", "{player}{player}"],
			"choices": [{"text": "Pet {puppy}", "next": null}, {"text": "{unknown} stays", "next": null}]}},
	}], gs)
	gs.puppy.name = "Biscuit"
	gs.player.name = "Sam"
	r.start("t.tokens")
	var view: Dictionary = r.current()
	assert_eq(view["speaker"], "Biscuit")
	assert_eq(view["text"], PackedStringArray(["Biscuit looks at Sam.", "SamSam"]))
	assert_eq(_choice_texts(view), ["Pet Biscuit", "{unknown} stays"], "only the two tokens are replaced")

	gs.puppy.name = ""
	gs.player.name = ""
	view = r.current()
	assert_eq(view["speaker"], "your puppy", "empty puppy name falls back")
	assert_eq(view["text"][0], "your puppy looks at you.", "empty player name falls back")

	gs.puppy.name = "{player}"
	gs.player.name = "{puppy}"
	assert_eq(r.current()["text"][0], "{player} looks at {puppy}.", "single pass: names are not re-substituted")
	gs.free()


func test_unknown_id() -> void:
	var gs: Node = GameStateScript.new()
	var r: DialogueRunner = _runner([_menu_dialogue()], gs)
	assert_false(r.start("t.nope"))
	assert_true(r.is_finished())
	assert_eq(r.current(), {})
	assert_eq(r.get_dialogue_id(), "")
	assert_eq(r.get_trail(), PackedStringArray())

	r.start("t.menu")
	assert_false(r.start("t.nope"), "an unknown id after a run")
	assert_true(r.is_finished(), "the previous run is reset")
	assert_eq(r.get_dialogue_id(), "")
	assert_eq(r.get_trail(), PackedStringArray())
	assert_false(r.advance())
	assert_false(r.choose(0))

	var no_db: DialogueRunner = DialogueRunner.new(null, gs)
	assert_false(no_db.start("t.menu"), "a null db never crashes")
	assert_true(no_db.is_finished())
	gs.free()


func test_advance_on_choice_node_does_nothing() -> void:
	var gs: Node = GameStateScript.new()
	var r: DialogueRunner = _runner([_menu_dialogue()], gs)
	r.start("t.menu")
	var before: Dictionary = r.current()
	assert_false(r.advance())
	assert_eq(r.current(), before)
	assert_eq(r.get_trail(), PackedStringArray(["menu"]))
	gs.free()


func test_choose_out_of_range_is_ignored() -> void:
	var gs: Node = GameStateScript.new()
	var r: DialogueRunner = _runner([_menu_dialogue()], gs)
	r.start("t.menu")
	var before: Dictionary = r.current()
	assert_false(r.choose(3))
	assert_false(r.choose(-2))
	assert_eq(r.current(), before)
	r.choose(2)
	assert_false(r.choose(0), "choose on a line node")
	assert_eq(r.current()["node"], "blue")
	assert_eq(r.get_trail(), PackedStringArray(["menu", "blue"]))
	gs.free()


func test_all_choices_hidden() -> void:
	var gs: Node = GameStateScript.new()
	var hidden: Array = [
		{"text": "A", "next": null, "if": {"flag": "t.never"}},
		{"text": "B", "next": null, "if": {"stat": "bond", "gt": 99}},
	]
	var r: DialogueRunner = _runner([{
		"id": "t.empty_menu_cancel",
		"start": "menu",
		"nodes": {"menu": {"text": "Hmm.", "cancel_next": "bye", "choices": hidden}, "bye": {"text": "Nothing to do."}},
	}, {
		"id": "t.empty_menu",
		"start": "menu",
		"nodes": {"menu": {"text": "Hmm.", "choices": hidden.duplicate(true)}},
	}], gs)
	assert_true(r.start("t.empty_menu_cancel"))
	assert_eq(r.current()["node"], "bye", "every choice hidden: follow cancel_next")
	assert_eq(r.get_trail(), PackedStringArray(["menu", "bye"]))
	assert_true(r.start("t.empty_menu"), "a known id still starts")
	assert_true(r.is_finished(), "every choice hidden and no cancel_next: finished")
	assert_eq(r.get_trail(), PackedStringArray(["menu"]))
	gs.free()


func test_pass_through_nodes() -> void:
	var gs: Node = GameStateScript.new()
	var r: DialogueRunner = _runner([{
		"id": "t.pass",
		"start": "hello",
		"nodes": {
			"hello": {"text": "Hello.", "next": "mark"},
			"mark": {"effects": [{"set_flag": "t.seen"}], "next": "branch"},
			"branch": {"next": [{"if": {"flag": "t.seen"}, "to": "seen"}, {"to": "unseen"}]},
			"seen": {"text": "Seen."},
			"unseen": {"text": "Unseen."},
		},
	}, {
		"id": "t.end_effect",
		"start": "end_mark",
		"nodes": {"end_mark": {"effects": [{"set_flag": "t.ended"}]}},
	}], gs)
	r.start("t.pass")
	assert_eq(gs.get_flag("t.seen"), null)
	assert_true(r.advance())
	assert_eq(r.current()["node"], "seen", "effect and branch nodes pass through to the next line")
	assert_eq(gs.get_flag("t.seen"), true)
	assert_eq(r.get_trail(), PackedStringArray(["hello", "mark", "branch", "seen"]))

	assert_true(r.start("t.end_effect"))
	assert_true(r.is_finished(), "an effect-only end node applies and finishes")
	assert_eq(gs.get_flag("t.ended"), true)
	gs.free()


func test_pass_through_loop_is_capped() -> void:
	var gs: Node = GameStateScript.new()
	var r: DialogueRunner = _runner([{
		"id": "t.spin",
		"start": "a",
		"nodes": {
			"a": {"effects": [{"set_flag": "t.a"}], "next": "b"},
			"b": {"effects": [{"set_flag": "t.b"}], "next": "a"},
		},
	}], gs)
	assert_true(r.start("t.spin"))
	assert_true(r.is_finished(), "the runaway loop ends (a warning is expected)")
	assert_eq(r.get_trail().size(), DialogueRunner.MAX_AUTO_STEPS + 1)
	gs.free()


func test_start_while_running_restarts() -> void:
	var gs: Node = GameStateScript.new()
	var r: DialogueRunner = _runner([_menu_dialogue(), {
		"id": "t.other", "start": "x", "nodes": {"x": {"text": "X."}},
	}], gs)
	r.start("t.menu")
	r.choose(2)
	assert_eq(r.get_trail(), PackedStringArray(["menu", "blue"]))
	assert_true(r.start("t.menu"))
	assert_eq(r.get_trail(), PackedStringArray(["menu"]), "trail reset")
	assert_true(r.is_choice())
	assert_true(r.start("t.other"))
	assert_eq(r.get_dialogue_id(), "t.other")
	assert_eq(r.get_trail(), PackedStringArray(["x"]))
	var trail: PackedStringArray = r.get_trail()
	trail.append("y")
	assert_eq(r.get_trail(), PackedStringArray(["x"]), "get_trail returns a copy")
	gs.free()


## Repeat interaction: the first run sets a flag, the second takes the flag's variant, and no stat
## reward applies again.
func test_repeat_interaction_takes_variant_without_rewards() -> void:
	var gs: Node = GameStateScript.new()
	var db: DialogueDB = _db([{
		"id": "t.bowl",
		"variants": [{"if": {"flag": "t.fed"}, "start": "already"}],
		"start": "ask",
		"nodes": {
			"ask": {"text": "Fill the bowl?", "choices": [
				{"text": "Fill", "next": "fill"},
				{"text": "Not yet", "next": null},
			]},
			"fill": {"text": "Kibble!", "effects": [{"set_flag": "t.fed"}, {"stats": {"bond": 2, "stress": 4}}]},
			"already": {"text": "The bowl is already full."},
		},
	}])
	var r: DialogueRunner = DialogueRunner.new(db, gs)
	r.start("t.bowl")
	r.choose(1)
	assert_eq(gs.get_flag("t.fed"), null, "not yet changes nothing")
	assert_eq(gs.puppy.bond, 50.0)

	r.start("t.bowl")
	r.choose(0)
	r.advance()
	assert_eq(gs.puppy.bond, 52.0)
	assert_eq(gs.puppy.stress, 4.0)
	var after_first: Dictionary = gs.puppy.to_dict()

	for runner: DialogueRunner in [r, DialogueRunner.new(db, gs)]:
		assert_true(runner.start("t.bowl"))
		assert_eq(runner.current()["node"], "already", "the repeat takes the fed variant")
		while not runner.is_finished():
			runner.advance()
		assert_eq(runner.get_trail(), PackedStringArray(["already"]))
		assert_eq(gs.puppy.to_dict(), after_first, "no stat change on a repeat")
	gs.free()

## reflection-m2 T9: the PAGED end card on a COMPLETE outing through the real `Main`, UI, DayFlow and EndCard, for five outcomes
## that mean different things (design §8, R9d2 conditions 2, 3 and 4). Same real game as tests/day/test_complete_outing.gd (MENU
## start, the opening with real keys, real held-key walking, Main's own EncounterController with the real UI and real key events,
## the real end-of-walk prompt and "Yes"), then the card's pages are walked with REAL Enter presses (`tick()` stands in for the
## time between presses, exactly as in tests/day/test_return_cycle.gd) and what the player would read is taken from the card's own
## labels (title and line labels), not from the data.
## Outcomes (one game each; all names are the real game's):
##   1. comfortable greeting (curious): Home, Emma and Cooper, Looking back.
##   2. giving space with Mrs. Wilson avoided (cautious): Emma declined, then Mrs. Wilson's real conversation, "Sure. Please go
##      slowly." at a puppy with stress 70 / confidence 20: Home, Emma, Along the way (with "fine with that"), Looking back.
##   3. overwhelm then a recovery step (cautious): the give-room recovery; no calm and no "settled" claim.
##   4. decline plus a chat with Mrs. Wilson (playful): Esc at her question is only a chat, no result line, no familiarity.
##   5. a quiet outing (cautious): Home plus Looking back only, no list of absences.
## Test-setup shortcuts, each named where used (as in test_complete_outing.gd): Emma's routine is parked
## (DayEnv.prepare_neighborhood); Mrs. Wilson is addressed with the request her Interactable receives
## (`Events.interaction_requested`, the same call as `DayEnv.press_e_on_emma`) rather than walked to; the avoided branch sets the
## puppy's Stress 70 / Confidence 20 before that talk (the wilson-path test's values); the overwhelm sets Stress to 60 (the helpers'
## TIER_1). Her conversation, the choices, the petting rules, the records and the card are all real. Nothing is written by hand.
extends "res://tests/test_case.gd"

const DayEnv := preload("res://tests/day/day_env.gd")
const Flow := preload("res://tests/encounter/encounter_flow.gd")
const EndCard := preload("res://scripts/day/end_card.gd")
const NpcActor := preload("res://scripts/npc/npc_actor.gd")

const TEMPERAMENTS: Array[String] = ["curious", "cautious", "playful"]
const SLOW: String = "Sure. Please go slowly."
const BANNED: Array[String] = ["stress", "confidence", "social comfort", "temperament", "bond", "score", "points", "xp", "reward"]
const TITLES: Array[String] = ["Before the walk", "Emma and Cooper", "Along the way", "Looking back"]


func _begin(pick: int, label: String) -> DayEnv:
	var d := DayEnv.new()
	assert_true(await d.start(pick), label + ": the game started")
	assert_eq(GameState.puppy.temperament_id, TEMPERAMENTS[pick], label + ": the temperament of pick %d" % pick)
	assert_true(await d.play_opening(), label + ": the opening ran")
	assert_true(await d.leave_house(), label + ": out of the door with a held key")
	d.prepare_neighborhood()
	return d


## Mrs. Wilson's real conversation through the real UI: the request her Interactable gets, then `picks` with real keys.
func _talk_to_wilson(d: DayEnv, picks: Array[String], label: String) -> void:
	var wilson: NpcActor = d.env.main.get_npc_director().get_npc("mrs_wilson") as NpcActor
	assert_true(wilson != null, label + ": Mrs. Wilson is in the neighborhood")
	if wilson == null:
		return
	Events.interaction_requested.emit(wilson.get_interactable())
	var started: bool = await d.env.wait_until(func() -> bool: return d.env.ui.is_dialogue_open() or d.env.ui.is_choice_open())
	assert_true(started, label + ": her conversation opened")
	var left: Array[String] = await d.drive_ui(picks, func() -> bool: return not d.env.ui.is_dialogue_open() and not d.env.ui.is_choice_open())
	if picks.is_empty() and d.env.ui.is_choice_open():
		await d.env.press(KEY_ESCAPE)  # Esc at her question: no answer yet, only a chat
		await d.drive_ui([] as Array[String], func() -> bool: return not d.env.ui.is_dialogue_open() and not d.env.ui.is_choice_open())
	assert_eq(left, [] as Array[String], label + ": every pick was made")
	await d.env.frames(3)
	assert_false(d.env.ui.is_dialogue_open(), label + ": the conversation is over")


## Walks the paged card with real Enter presses and returns what each page showed: [{title, lines, dots}]. Ends on Thanks (beat 2).
func _walk_pages(d: DayEnv, label: String) -> Array[Dictionary]:
	var shown: Array[Dictionary] = []
	var card: EndCard = d.card()
	assert_true(card != null and card.is_paged() and card.get_beat() == 1, label + ": the real flow handed the card its pages (beat 1, paged)")
	if card == null:
		return shown
	var presses: int = 0
	while card.get_beat() == 1 and presses < 20:
		card.tick(2.0)  # the page is fully revealed and the debounce is over
		var lines: Array[String] = []
		for l: Label in card.get_line_labels():
			lines.append(l.text)
		shown.append({"title": card.get_title_label().text, "lines": lines, "dots": card.get_dots_label().text, "index": card.get_page()})
		presses += 1
		await d.env.press_real(KEY_ENTER)
	assert_eq(card.get_beat(), 2, label + ": the walk of the pages ended on the thanks beat")
	assert_eq(presses, shown.size(), label + ": one real press per page")
	card.tick(0.5)
	assert_eq(card.get_list().get_current_id(), "back", label + ": Thanks is usable once its guard is over (the cursor is on Back to the menu)")
	return shown


## Rules every outcome obeys: at most four content pages in order, no raw stat, no number, no reward, titles are the real ones.
func _assert_pages_shape(shown: Array[Dictionary], label: String, name: String) -> void:
	assert_true(shown.size() >= 2 and shown.size() <= 4, label + ": between two and four content pages: %d" % shown.size())
	assert_eq(str(shown[shown.size() - 1]["title"]), "Looking back", label + ": the last page is Looking back")
	assert_eq(str(shown[0]["title"]), "Before the walk", label + ": the first page is Before the walk")
	var last_index: int = -1
	for page: Dictionary in shown:
		assert_eq(page["index"], last_index + 1, label + ": the pages come in order")
		last_index = int(page["index"])
		assert_true(str(page["title"]) in TITLES, label + ": a known title: " + str(page["title"]))
		assert_true(page["lines"].size() >= 1 and page["lines"].size() <= 4, label + ": one to four lines on " + str(page["title"]))
		assert_eq(str(page["dots"]).count(EndCard.DOT_ON), 1, label + ": the dots mark one page")
		for line: String in page["lines"]:
			assert_true(line.strip_edges() != "", label + ": a non-empty line on " + str(page["title"]))
			var lower: String = line.to_lower().replace(name.to_lower(), "")
			for word: String in BANNED:
				assert_false(lower.contains(word), label + ": no '%s' on a page: %s" % [word, line])
			for i: int in line.length():
				assert_false(line[i] >= "0" and line[i] <= "9" and not name.contains(line[i]), label + ": no digit on a page: " + line)


func _all_text(shown: Array[Dictionary]) -> String:
	var out: PackedStringArray = []
	for page: Dictionary in shown:
		out.append("\n".join(PackedStringArray(page["lines"])))
	return "\n".join(out)


func _titles(shown: Array[Dictionary]) -> Array:
	return shown.map(func(p: Dictionary) -> String: return str(p["title"]))


## Closes the run: a card on Thanks holds its lock, Back is the way out; no error, nothing quit.
func _end(d: DayEnv, label: String) -> void:
	assert_has(GameState.get_input_lock_reasons(), "day_end", label + ": the card holds its one lock while it is up")
	assert_eq(d.errors.errors, [] as Array[String], label + ": no push_error and no SCRIPT ERROR")
	assert_eq(d.quit_calls, 0, label + ": nothing quit")
	assert_eq(d.cards.size(), 1, label + ": exactly one card")
	await d.finish()


func test_comfortable_greeting() -> void:
	var label: String = "comfortable greeting (curious)"
	var d: DayEnv = await _begin(0, label)
	assert_true(await d.walk_to_cell(Vector2i(8, 16)), label + ": the player walked to open ground")  # setup shortcut as in test_complete_outing.gd
	await d.env.wait_until(func() -> bool: return not d.puppy().get_mover().is_moving())
	assert_true(d.puppy().get_mover().place(Vector2i(7, 16)), label + ": the puppy stands behind")
	d.puppy().follow.reset()
	await d.env.frames(3)
	var f: Dictionary = d.fixture()
	var c: Node = d.controller()
	await Flow.start(self, f, c, Flow.GREET, "GREETING")
	await Flow.greet_to_contact(self, f, c)
	assert_eq(GameState.get_encounter(Flow.ID).get("outcome", ""), "POSITIVE_GREETING", label + ": the recorded outcome")
	var out: Dictionary = await d.complete_walk(self, label)
	assert_true(out["ok"], label + ": the walk ended")
	var shown: Array[Dictionary] = await _walk_pages(d, label)
	_assert_pages_shape(shown, label, "Biscuit")
	assert_eq(_titles(shown), ["Before the walk", "Emma and Cooper", "Along the way", "Looking back"], label + ": the walk to the park (where Emma is) gets its page")
	var text: String = _all_text(shown)
	assert_true(text.contains("said hello, and it went well"), label + ": the greeting is told as recorded")
	assert_true(text.contains("You walked Biscuit all the way to the park."), label + ": the park arrival is told")
	assert_true(text.contains("Another time, you could say hello to Mrs. Wilson."), label + ": a never-met Mrs. Wilson is only a neutral suggestion")
	for word: String in ["chat", "petted", "familiar", "knows Mrs. Wilson", "sniff"]:
		assert_false(text.contains(word), label + ": no claim about Mrs. Wilson she was never met (%s)" % word)
	await _end(d, label)


func test_giving_space_with_mrs_wilson_avoided() -> void:
	var label: String = "decline then Mrs. Wilson avoided (cautious)"
	var d: DayEnv = await _begin(1, label)
	assert_true(await d.walk_to_emma(), label + ": at Emma, facing her")
	var c: Node = d.controller()
	var left: Array[String] = await d.talk_to_emma([Flow.DECLINE] as Array[String], func() -> bool: return c.is_torn_down())
	assert_eq(left, [] as Array[String], label + ": the decline was picked")
	assert_eq(GameState.get_encounter(Flow.ID).get("outcome", ""), "DECLINED", label + ": the recorded outcome")
	GameState.puppy.set_stat("stress", 70.0)  # setup shortcut (see the header)
	GameState.puppy.set_stat("confidence", 20.0)
	await _talk_to_wilson(d, [SLOW] as Array[String], label)
	var out: Dictionary = await d.complete_walk(self, label)
	assert_true(out["ok"], label + ": the walk ended")
	var shown: Array[Dictionary] = await _walk_pages(d, label)
	_assert_pages_shape(shown, label, "Biscuit")
	assert_eq(_titles(shown), ["Before the walk", "Emma and Cooper", "Along the way", "Looking back"], label + ": four content pages")
	var text: String = _all_text(shown)
	assert_true(text.contains("give Biscuit some space from Cooper") or text.contains("some space from Cooper"), label + ": giving space is told")
	assert_true(text.contains("You asked Mrs. Wilson to go slowly."), label + ": the choice is told")
	assert_true(text.contains("held back from being petted, and Mrs. Wilson was fine with that"), label + ": the avoided touch, with her real wave behind the clause")
	assert_false(text.contains("enjoyed being petted") or text.contains("familiar face"), label + ": no enjoyment or familiar-face claim after an avoided touch")
	await _end(d, label)


func test_overwhelmed_then_a_recovery_step() -> void:
	var label: String = "overwhelmed and recovered (cautious)"
	var d: DayEnv = await _begin(1, label)
	GameState.puppy.set_stat("stress", 60.0)  # setup shortcut (the helpers' TIER_1)
	assert_true(await d.walk_to_emma(), label + ": at Emma, facing her")
	var f: Dictionary = d.fixture()
	var c: Node = d.controller()
	await d.env.press(KEY_E)
	var left: Array[String] = await d.drive_ui([Flow.GREET] as Array[String], Flow.phase_is(c, "GREETING"))
	assert_eq(left, [] as Array[String], label + ": the greeting was picked")
	assert_true(await Flow.overwhelm(self, f, c, 3), label + ": the recovery menu opened")
	assert_true(await Flow.pick(self, f, Flow.GIVE_ROOM), label + ": Give them more room")
	await Flow.dismiss_until_free(self, f, c)
	assert_true(await Flow.resumed(self, f, c), label + ": movement resumed")
	await Flow.finish(self, f, c)
	assert_eq(GameState.get_encounter(Flow.ID).get("outcome", ""), "OVERWHELMED", label + ": the recorded outcome")
	var out: Dictionary = await d.complete_walk(self, label)
	assert_true(out["ok"], label + ": the walk ended")
	var shown: Array[Dictionary] = await _walk_pages(d, label)
	_assert_pages_shape(shown, label, "Biscuit")
	var text: String = _all_text(shown)
	assert_true(text.contains("showed signs of unease"), label + ": the continue after unease is told")
	assert_true(text.contains("stepped in to help it recover"), label + ": the recovery step is told as a step, not an outcome")
	assert_false(text.contains("settled") or text.contains("calm"), label + ": no invented recovery and no calm claim")
	assert_false(text.contains("went well") or text.contains("comfortable with Emma"), label + ": no comfort claim after an overwhelm")
	await _end(d, label)


func test_decline_plus_a_chat_with_mrs_wilson() -> void:
	var label: String = "decline plus a chat (playful)"
	var d: DayEnv = await _begin(2, label)
	assert_true(await d.walk_to_emma(), label + ": at Emma, facing her")
	var c: Node = d.controller()
	var left: Array[String] = await d.talk_to_emma([Flow.DECLINE] as Array[String], func() -> bool: return c.is_torn_down())
	assert_eq(left, [] as Array[String], label + ": the decline was picked")
	await _talk_to_wilson(d, [] as Array[String], label)  # Esc at her question: only a chat
	var out: Dictionary = await d.complete_walk(self, label)
	assert_true(out["ok"], label + ": the walk ended")
	var shown: Array[Dictionary] = await _walk_pages(d, label)
	_assert_pages_shape(shown, label, "Biscuit")
	var text: String = _all_text(shown)
	assert_true(text.contains("You stopped to chat with Mrs. Wilson."), label + ": the chat is told")
	assert_false(text.contains("petted") or text.contains("familiar") or text.contains("knows Mrs. Wilson"), label + ": a chat makes no petting or familiarity claim")
	assert_true(text.contains("some space from Cooper"), label + ": the decline is still told")
	await _end(d, label)


func test_a_quiet_outing_is_two_pages() -> void:
	var label: String = "quiet outing (cautious)"
	var d: DayEnv = await _begin(1, label)
	var out: Dictionary = await d.complete_walk(self, label)
	assert_true(out["ok"], label + ": the walk ended")
	var shown: Array[Dictionary] = await _walk_pages(d, label)
	_assert_pages_shape(shown, label, "Biscuit")
	assert_eq(_titles(shown), ["Before the walk", "Looking back"], label + ": Home plus Looking back only")
	var text: String = _all_text(shown)
	for word: String in ["didn't", "did not", "missed", "never"]:
		assert_false(text.contains(word), label + ": no list of absences (%s)" % word)
	assert_true(text.contains("fed it") and text.contains("clipped the leash on it"), label + ": the home page names the home actions that really completed")
	await _end(d, label)

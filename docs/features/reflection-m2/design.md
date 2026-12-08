# Design: reflection-m2 (the day lane, consequence-based ending)

Plan alignment: mvp-plan @ 88919da · serves AC-10 (the reflection names what the player actually did; a peaceful or "leave" walk ends satisfyingly), AC-9 (the homecoming line stays the verified one) · beats 4, 5 (return home, reflect) · pending: none that blocks the build. Owner authority for this lane: `docs/specs/11-owner-polish-pass-2026-12-08.md` §5 (polish lane 5), approved at scope level (R8 condition 7) and revised after the plan review R9d (conditions 1 to 6, answered point by point in the status file). The home section's completed-action facts come from L4 `home-actions` and are a **closing gate** (§6).

**Status:** PLAN_READY, revision 2 (R9d). Nothing is built. Branch `feat/reflection-m2`, worktree `../puppy-companion-rpg-reflection-m2`, from `main` at `16255dc`. Ids reserved for this lane: D-220..D-229, A-140..A-144, OQ-D140..OQ-D144, OQ-G68..OQ-G70.

## 1. Goal and hard rules

**Goal.** Replace the four-line, first-match ending with a short, warm, per-scene reflection built only from facts the game already recorded: what the player's puppy experienced, what the player chose, how it ended, what changed since the first outdoor exit, and one or two optional things to try. It distinguishes a comfortable greeting, hesitation, being overwhelmed, recovery, observation, giving space and declining; keeps respectful boundaries as valid choices; and never turns a quiet outing into a list of absences.

**Hard rules (spec 11 §5, R8 condition 7, R9d).**
1. **Proof to wording.** A sentence says only what its recorded fact proves (table §3.1). Where the fact proves less than the natural sentence, the sentence is weaker.
2. **Scene vs. since-the-first-exit.** A stat delta since the first exit belongs only to the "Looking back" comparison ("compared with when you set out"). It never appears in a scene's lines and never says one named scene caused it (A-143).
3. No raw stat, number or temperament shown. No emotion, contact, familiarity or recovery without its record. A missing or malformed source gives a neutral, proof-free line (never "it stayed calm").
4. The player's puppy is `{puppy}`; Emma's dog is Cooper (`{cooper}`). No state or emotion is ever attached to Cooper. Legal owner-entered names (any letters or digits, up to 12 characters, such as "Cooper", "Bond", "Calm", "R2D2", "Stress") are preserved exactly (§7).
5. Home preparation is described from recorded home facts only; the first-exit snapshot separates it from the walk.
6. Familiar / comfortable / knows claims need that NPC's own recorded puppy familiarity (R6), independent of the player's `met`, the option chosen, or the final outcome alone.
7. Finite: at most four content pages plus the existing Thanks beat. Four is a ceiling, not a target: scenes not visited are skipped or folded into one invitation line. At most two "try next" lines are shown (the data cap is 2, validation ceiling 3).
8. Respectful choices (decline, giving space, observing, ending early) never read as failures: a phrase ban list is enforced (§7). No currency, progression or reward economy.

**Not in this lane.** Stats, rewards, encounter rules, NPC record meaning (read-only); the home choreography and its dialogue (L4); art (L3); `scripts/core/`; `docs/GAME_DESIGN.md` (design-team owned); `docs/mvp-plan.md`.

## 2. What is recorded today (verified in the code, 2026-12-08)

| Fact | Where it is written | What it proves (and does not) |
|---|---|---|
| `day1.met_puppy`, `day1.fed_puppy`, `day1.has_leash`, `day1.played_with_puppy`, `day1.puppy_rested` | dialogue effects, `data/dialogue/puppy.json:25,51,77`, `house.json:26,53,89,106,143` | The player took that action (the effect ran). Not which first-meeting option or toy; not that the puppy ate, played or rested; and **`has_leash` is "collected" only** (`leash.gd` header): it does not prove the leash was successfully attached. `leash.attached` is cleared by the finish sequence before the card is built, so it is not a source. |
| `day1.outing_snapshot` | `DayFlow` at the first exit | The five stats then. Deltas against it are "measured since the first exit", never a per-scene effect; home effects are inside the snapshot. |
| Encounter outcome and flag `encounter.emma_cooper.tags` (completed only) | `EncounterRules.complete` | One of five outcomes, a subset of 13 tags (derivation read in `encounter_rules.gd:227`). Precisely, from the real `EncounterSession`: `pushed_past_discomfort` = the limit was reached, which is only built by **choosing Continue** at a checkpoint while the puppy's tier is 1 or more (`_action_continue`, `encounter_session.gd:476-489`). It does **not** prove further physical movement. `recovered` = `_after_relief_action` ran while recovering, i.e. the player chose give room, ask Emma, or end at the recovery menu (`:526-532`): a player intervention, not which one (the other tags may belong to an earlier moment), and not that anything settled. The tag stays true if the puppy is overwhelmed again later. `noticed_discomfort` = unease shown and a relief action before the limit. `stepped_back` = the player gave them more room. `greeted` = contact, and with `OVERWHELMED` it can only have happened after the limit. `ended_early` = ended and no contact (it also appears after an overwhelm that ended). |
| Emma's record | `NpcEncounterMemory.sync` | `last_outcome`, her tags, puppy familiarity `emma` and `cooper` (`comfortable` after `POSITIVE_GREETING`, `met` after the other non-declined outcomes, none after `DECLINED`). |
| Mrs. Wilson's record | `NpcPetting.perform` | `met` (a conversation ended, Esc included: it proves only that), and once answered: `last_outcome.id` (`petted_slowly`, `petted_after_sniff`, `puppy_avoided_petting`, `declined_politely`), tags (`puppy_enjoyed_petting`, `puppy_avoided_petting`, `asked_to_go_slowly`, `let_puppy_sniff_first`, `petting_declined_politely`), familiarity. Tone only `positive` or `calm`. Recorded once. |
| `walk.discovered.<id>`, `walk.arrived_park` | world | Found / arrived. |
| The verified homecoming (`bed` / `beside` / `sit` / `none`) | `DayFlow._verify_home` | Where the puppy actually ended up. |

**Unused today:** the home flags, stress and energy deltas, all Mrs. Wilson tags and ids, `relationship` (adds nothing), `play_seconds`. **Dead rules:** `day.json:62` (Emma-only boundary tags under `mrs_wilson`) and `:63` (`stressful` tone she can never get). **Not recorded and never claimed:** an Esc'd or cancelled encounter (it reads as "not completed" and nothing more), unease that was never acted on, the first-meeting option, the toy kind, whether anything settled after a recovery step.

## 3. The consequence model

### 3.1 Proof-to-wording rules (the corrected claims)

| Wording | Needs (the `when` must carry it) | Never says |
|---|---|---|
| "It became too much for {puppy}." | outcome `OVERWHELMED` | that it "came away more on edge" (that is a since-exit delta, page 4 only) |
| "You chose to continue the greeting after {puppy} showed signs of unease." | tag `pushed_past_discomfort` (A-140, pinned against the real session) | "kept moving closer" (movement is not recorded) |
| "…and you stepped in to help it recover." | tag `recovered` (A-140b, pinned) | which action; that it settled; instant recovery. With `greeted`: "Later, {puppy} and Cooper did say hello." (contact after the limit is the only way) |
| "You stepped in early when {puppy} looked uneasy" | `noticed_discomfort` | any "it stayed manageable" when the outcome is `OVERWHELMED` (earlier relief followed by a later overwhelm must read as overwhelmed) |
| "When {puppy} looked uneasy, you gave Emma and Cooper more room, and it didn't become too much." | `noticed_discomfort` + `stepped_back` + outcome `SUCCESSFUL_INTERVENTION` | that the player moved backward |
| "…and it went well." | outcome `POSITIVE_GREETING` | familiarity (separate sentence) |
| "{puppy} feels comfortable with Emma and Cooper now." | Emma's record familiarity `emma` and `cooper` both `comfortable` | an inference from the outcome name alone |
| "{puppy} knows Emma and Cooper a little now." / "…Mrs. Wilson a little now." | that NPC's familiarity at least `met` | anything from `met` alone, `DECLINED`, Esc |
| "{puppy} enjoyed being petted" / "held back from being petted" | `puppy_enjoyed_petting` / `puppy_avoided_petting` | which temperament line was shown |
| "…and Mrs. Wilson was fine with that." | `puppy_avoided_petting` **and** the real dialogue path test (§7): the mapped branch ends on her "That's quite all right … I'll just wave from here". If that test fails after L4 or any dialogue change, the clause is dropped and the line says only "held back". | |
| "You stopped to chat with Mrs. Wilson." | `met`, no answered outcome | that she was refused, or that petting was offered and ignored |
| "Another time, you could say hello to {unvisited}." | encounter not completed / Mrs. Wilson `met` false | a reason, a cancellation, "didn't meet", "didn't finish" |
| home: "said hello", "filled its bowl", "played with it", "let it nap", "took the leash" | the matching flag | that it ate, played, rested, or that the leash was attached |
| "Compared with when you set out, …" | measured delta words against a present snapshot | scene attribution; with no snapshot it falls back to the neutral "That was your first walk together." |

### 3.2 Pages and the twelve line ids (the one authoritative schema)

`DayData.PAGES` (code) lists exactly these; the data file, the tests and this table use no other ids. A page is shown only when at least one of its lines has text. A line list may be **optional** (its last rule has empty text and `"optional": true`).

| Page (title) | Line ids | Shown when |
|---|---|---|
| 1 Before the walk | `home_did`, `home_next` (optional) | any home fact recorded |
| 2 Emma and Cooper | `emma_chose`, `emma_result`, `emma_next` (optional) | the encounter is completed |
| 3 Along the way | `wilson_chose`, `wilson_result`, `wilson_next` (optional), `walk` | Mrs. Wilson `met`, or the park or a discovery recorded |
| 4 Looking back | `changed`, `still_out` (optional), `home_end` | always |

That is 12 ids (2 + 3 + 4 + 3). The "try next" candidates are `emma_next`, `wilson_next`, `still_out`, `home_next`; `next_max` (data, default 2, validated 1..3) keeps the first two **in that priority order** that have text. `walk` carries a hint to a missing discovery as part of its sentence (an existing game mechanic, not an assignment) and is not counted. `still_out` is the only mention of unvisited scenes: one line naming them together ("Emma and Cooper and Mrs. Wilson"), never a list of "you didn't".

### 3.3 Emma and Cooper (fact → claim → consequence → next)

Rules inside each list are first-match, ordered so that **outcome precedence cannot invent the final result**: overwhelm rules come before relief rules, and `greeted` is only ever a trailing "later" clause under `OVERWHELMED`.

| Recorded | `emma_chose` | `emma_result` | `emma_next` |
|---|---|---|---|
| `POSITIVE_GREETING`, `greeted`, `approached_gradually` | "…let {puppy} close the distance one step at a time." | "{puppy} and {cooper} said hello, and it went well." + comfortable familiarity sentence if recorded | only an untried step (Q to watch first; ask Emma) |
| `POSITIVE_GREETING`, `watched_from_distance`, `greeted` (observation, then greeting) | "You watched from a distance for a while, then went to say hello after all." | same | same |
| `SUCCESSFUL_INTERVENTION`, `noticed_discomfort` + `stepped_back` / `asked_owner` / `ended_early` | "You watched … / let {puppy} close the distance …" (from `approached_gradually`, `observed_first`) | "When {puppy} looked uneasy, you gave Emma and Cooper more room (or: asked Emma to hold {cooper} / ended the meeting), and it didn't become too much." + "knows … a little now" | "If {puppy} seems ready another time, it could get a little closer." |
| `CALM_OBSERVATION`, `watched_from_distance` | "You and {puppy} watched from a distance." | "It stayed calm, and nothing was pushed." + "knows … a little now" if `met` | "If {puppy} seems ready another time, you could go say hi after watching." |
| `CALM_OBSERVATION`, `ended_early`, no `greeted` | "You said goodbye to {emma_and_cooper} before {puppy} and {cooper} met." | "Nothing was pushed." | none |
| `CALM_OBSERVATION`, `walked_away` | "You and {puppy} walked away before the meeting finished." | "Nothing was pushed." | none |
| `DECLINED`, `declined_politely` | "You (asked Emma about {cooper}, then) chose to give {puppy} some space from {cooper} for now." | "That is a fair choice: nothing was pushed." (no familiarity: none recorded) | "Another day, you could watch from a distance first with Q and see how {puppy} feels." |
| `OVERWHELMED`, `pushed_past_discomfort`, no `recovered` | "You chose to continue the greeting after {puppy} showed signs of unease." (with `noticed_discomfort`: "You stepped in early when {puppy} looked uneasy, then later chose to continue …") | "It became too much for {puppy}." | "Next time, giving {puppy} room as soon as it looks uneasy can keep a meeting comfortable." |
| `OVERWHELMED`, `pushed_past_discomfort`, `recovered` (by any action; also with `ended_early`) | same | "It became too much for {puppy} at one point, and you stepped in to help it recover." (+ "Later, {puppy} and {cooper} did say hello." only with `greeted`) | same |
| encounter not completed (Esc, never started) | page skipped | page skipped | `still_out` names Emma and Cooper |

`{emma_and_cooper}` and `{cooper}` are slots (§5): "Emma and Cooper" / "Cooper", or "Emma and her dog" / "Emma's dog" when the puppy's name is Cooper. Templates use no pronoun for Cooper. The optional lead-in slot `{checked}` ("asked Emma about {cooper} and watched for a while") is filled from `asked_questions` / `observed_first`; a rule using it is skipped when it is empty.

### 3.4 Mrs. Wilson and the walk

| Her record | `wilson_chose` | `wilson_result` | `wilson_next` |
|---|---|---|---|
| `petted_slowly` | "You asked Mrs. Wilson to go slowly." | "{puppy} enjoyed being petted, and Mrs. Wilson is a familiar face now." (familiarity ≥ `met`, R6) | "Letting it sniff her hand first is another way to say hello." |
| `petted_after_sniff` | "You let {puppy} sniff Mrs. Wilson's hand first." | same | "Asking her to go slowly is another way." |
| `puppy_avoided_petting` (+ either option tag) | the option from its tag | "{puppy} held back from being petted, and Mrs. Wilson was fine with that." + "knows her a little now" | with `asked_to_go_slowly`: "Letting it sniff her hand first may make it easier, and waving hello is fine too." (basis: the sniff-first petting rule is the more forgiving one, A-101); with `let_puppy_sniff_first`: "Going at its own pace is fine; you could wave hello." |
| `declined_politely` | "You told Mrs. Wilson that {puppy} wasn't ready for pets today." | "That was a fair choice, and nothing was pushed." (no familiarity) | "Whenever {puppy} seems at ease, you could let it sniff her hand first." |
| `met` only | "You stopped to chat with Mrs. Wilson." | (none) | "If you talk again, you can answer her question about petting {puppy}: yes, let it sniff first, or not today." |
| not met | page part skipped | | `still_out` |

`walk`: found / park lines as today with the corrected "there are more surprises out there" (the old "One more surprise" fired for any `some`). Empty when nothing was found and the park was not reached.

### 3.5 Home and "Looking back"

`home_did`: `{prep}` joins what the flags prove: "You said hello to {puppy}, filled its bowl, played with it, let it nap and took the leash." (any subset, natural join). `home_next` offers one untaken option ("The toy basket and a nap are there for another time."). **No home consequence claim today** (A-144): the puppy's response at home is not recorded.

`changed`, ranked: social and confidence up → "a little easier around other dogs and a little bolder with new things"; stress up with confidence or social comfort down → "more on edge and less sure around other dogs"; stress up alone → "a little more on edge"; bond up → "a little closer to you" (with stress down: "and calmer"); all five the same → "much the same as when you set out, which is a fine start". Each starts "Compared with when you set out,". Energy is never mentioned (walking costs it every step). No snapshot → "That was your first walk together." `home_end`: the verified homecoming ("Back home, {puppy} rested at its bed." / "curled up near you." / "sat down beside you." / "{puppy} was home with you.").

## 4. Presentation, reveal and input

Pages as in §3.2; the title; a navigation marker of dots ("● ○ ○ ○", never digits); the lines. Lines are *logical*: one line may wrap to several rows at the card's 464-wide panel.

**Reveal (exact).** Line *n* (from 0) starts fading in at *n* × 0.40 s and takes 0.20 s, so a page of 4 lines is complete after 1.40 s and a page of 2 after 0.60 s. A `reveal_seconds = 0` option (tests, and the default for a card without a tween) shows everything at once.

**Input (exact).** The Continue entry is the only control. While a page is revealing, the first activation completes that page (it does not advance). A later, separate activation advances. A key's echo events are already consumed by `MenuList` (`menu_list.gd:134`), so a held key repeats nothing; additionally two accepted activations less than 0.15 s apart count once, and on entering the Thanks beat activations are ignored for 0.40 s so mashing cannot choose "Back to the menu" or "Quit" by accident. No activation is ever required to *wait* for a reveal. Esc is swallowed on every page and beat, as today. The reveal tween belongs to the card and is freed by `close()`, tree exit and free; a page change kills it.

**Real interaction counts.** Content pages P ≤ 4. Patient player: P advances + 1 (Back or Quit) = at most 5, as few as 3 (quiet outing: Home + Looking back). Fastest player who skips every reveal: P skips + P advances + 1 = at most 9, as few as 5. Showing every page is never required for the card to be complete.

**Layout.** Production font (`MenuStyle.font_theme`) at the 464×270 layer. A test builds the longest supported page (max names of 12 wide characters such as "WWWWWWWWWWWW", a puppy named "Cooper", the longest rule for each line id, all four pages' maximum line count) and asserts the panel's combined minimum height fits the 270-pixel layer with the menu and a margin; a page that does not fit is shortened in the data, never clipped or scrolled. A logical line is measured by its wrapped height, not counted as one row.

## 5. Interface migration (explicit; additive, bounded legacy preserved)

Consumers found by search (`grep` of `scripts/` and `tests/`): `DayFlow.show_card` / `end_card_requested`, `Main._show_end_card` and its `EndCard.show(title, lines, options)` (`scripts/core/main.gd:350`), `ReflectionRules.build`, `DayData.LINES` and `get_rules`, and the tests `tests/day/day_env.gd`, `test_end_card.gd`, `test_main_install.gd`, `test_day_flow_finish.gd`, `test_day_content.gd`, `test_day_data.gd`, `test_reflection_rules.gd`, `test_reflection_sources.gd`, `test_reflection_mrs_wilson.gd`, `test_complete_outing.gd`, `test_return_cycle.gd`, and `tests/core/test_return_to_title.gd` (it builds its own `EndCard` through `show_card`).

| Contract | Today | After (migration) |
|---|---|---|
| `DayFlow.show_card(title, lines)` and `end_card_requested(title, lines)` | title plus **four** lines | **Unchanged**: still a title and exactly four non-empty Strings, now a bounded *summary* built from the new lines (`did` = first of `emma_chose`, `wilson_chose`, `home_did`; `responded` = first of `emma_result`, `wilson_result`, `home_end`; `changed`; `next` = first shown next line or the neutral "Next time, take {puppy} out again and see what the walk brings."). Each is one logical line, length-bounded (test). `Main._show_end_card` and `scripts/core/main.gd` stay untouched. |
| `ReflectionRules.build(sources, data) -> Array[String]` | four lines in `DayData.LINES` order | **Kept** as a compatibility wrapper with the same signature and result shape (the summary above). New: `build_pages(sources, data, explain := false) -> Array[Dictionary]` `[{id, title, lines: Array[String]}]` (with `explain`, each line also carries its producing rule index, for the linter). |
| `DayData.LINES` / `get_rules(line)` | the four legacy ids | `LINES` becomes the twelve ids of §3.2 (the one schema); `LEGACY_LINES` names the four summary slots (not data lists). `get_rules(<legacy id>)` warns and returns `[]`. |
| `day.json` `reflection` | four lists | twelve lists, plus `card.pages` titles, `home_items`, `next_max`. Old rules are not kept in parallel; each old rule is mapped to a new rule or retired in `verification.md`'s migration table. |
| `EndCard.show(title, lines, options)` | builds beat 1 from `lines` (no pages) | **Unchanged**, and a card with no pages shows the (≤ four) lines exactly as today, so it is never an overflowing panel. |
| `EndCard.set_pages(pages, options := {}) -> bool` | n/a | New, additive. Returns true only while the card is open, on beat 1, and not yet paged, with valid pages (non-empty array, each title String and 1 to 4 non-empty lines); otherwise false and the legacy lines stay. It swaps beat 1's content in place in the same frame (nothing renders between `show` and `set_pages`). It pushes **no** lock (`day_end` stays pushed once by `show`, popped once on every path, tested), emits **no** `beat_changed` (still 1 on show and 2 on Thanks; `get_beat()` is 1 on every page) and emits the new `page_changed(index, count)` (0-based). |
| `DayFlow` | one card hand-off | After `show_card` returns a card with `set_pages`, DayFlow calls it with the pages (a card without it is left on the summary) and emits the additive `end_card_pages_requested(title, pages)` after `end_card_requested`. |

Tests that used the old shape are adapted, not deleted: every existing test in the files above is mapped in the migration table (kept as is, adapted with its original assertion intent, or superseded by a named new test); the R6 familiar-face tests (`test_reflection_mrs_wilson.gd`, the `test_day_content.gd` familiarity cases) survive with the same inputs and expectations. (The request cites "R6/R6b"; the repository has only the R6 commit `c4f56be` and its tests, and I preserve those.)

Engine additions (day lane only): `when` keys `home_fact` and, inside `npc.<id>`, `outcome_id`, `tags_all`, `tags_none`, `familiarity` (that NPC's own record); slots `{prep}`, `{checked}`, `{cooper}`, `{emma_and_cooper}`, `{unvisited}`; optional lists; `next_max`. `ReflectionSources` gains `home_facts` (through `HomeFacts`, one file that names home flags), Emma's record fields, `last_outcome.id`, per-NPC familiarity; still read-only, never raising, no temperament key.

## 6. The L4 seam and the closing gate

T1 to T9 build against the five existing flags with the qualified wording of §3.1. The facts L4 must publish (proposal, published now in `docs/lanes/day.md` for the coordinator to relay; L4's own names win and are consumed as agreed, OQ-D144): each written **only when the sequence completed** (cancelled, blocked or repeated sequences write nothing or the same value once), as `set_flag` with a value: `home.first_meeting.choice` (`kneel`/`call`/`space`) and `home.first_meeting.result`; `home.fed.result` (the bowl eaten from); `home.toy.choice` (`tug`/`ball`) and `home.toy.result`; `home.rest.result`; `home.leash.result` (clipped, which is what may later license "clipped on the leash", replacing the "took the leash" wording).

**Closing gate.** T10 consumes the actual published names. This lane is **not shipped as the completed home-consequence reflection** until the integration is verified with cancelled, blocked and repeated home actions (tests plus a labelled fixture capture). If L4 has not published when T10 is reached, I checkpoint and end with `NEEDS_DECISION`; whether to wait or to ship a clearly labelled partial PR is the coordinator's call, not mine. The optional portrait does not block this lane (OQ-D142, off by default).

## 7. Truth guarantees and tests

1. **Linter scoped to authored templates** (`tests/day/claim_lint.gd`). *Static layer:* runs on the unexpanded templates in `day.json`, where names are slots and cannot be mistaken for text; each semantic claim family (the left column of §3.1, as regexes) must find its proof in that rule's `when`. *Dynamic layer:* renders coherent histories and checks each rendered line against the facts through the rule that produced it (`explain` mode), never by regexing a name. It is a regression aid, not a proof that all language is true: the golden file and the coordinator's wording review remain the language gate.
2. **Coherent histories from the real rules.** `reflection_fixtures.gd` drives the real `EncounterSession` through scripted action sequences (observation then greeting; relief then later overwhelm; overwhelm then recovery by each action including `end`; recovery then a second overwhelm; ended early, no contact; give room then greet; walked away; decline), derives outcome and tags with the real `EncounterRules`, writes records through the real `NpcEncounterMemory`, `NpcMemory` and `NpcPetting`, and reads them through the real sources. Arbitrary impossible tag combinations are used only for the "never claims what is not proven" mutation checks.
3. **Mutation checks independent of the golden output**: for each claim family, remove its proof from otherwise coherent sources and assert the phrase is gone (familiarity, "became too much", "enjoyed", "held back", "stepped in", "gave … room", "more on edge", the Mrs. Wilson "fine with that" clause). Run against the current data first to show the linter catches today's known problems.
4. **Names**: puppy names `Cooper`, `Bond`, `Calm`, `R2D2`, `Stress`, a 12-character name and a non-Latin name produce valid, unambiguous cards with the name preserved; a puppy named Cooper never reads as Emma's dog.
5. **Forbidden content** (templates): no digit (so the navigation marker uses dots), no stat name, no temperament word, no pronoun for Cooper, no emotion word in a sentence about Cooper, no "stepped back" about the player, and the **respect list** across every line: "should have", "mistake", "failed", "wrong", "bad choice", "didn't manage", "too slow", "too timid". Decline, space, observe and end-early fixtures are asserted to carry none of them.
6. **Real session pins**: A-140 (`pushed_past_discomfort` ⇒ a Continue at tier ≥ 1; no claim of movement), A-140b (`recovered` ⇒ give_room, ask_owner or end while recovering; the tag survives a second overwhelm), A-141 (`noticed_discomfort` ⇒ unease and an action before the limit).
7. **Mrs. Wilson's production path**: the real DialogueDB and runner with her real dialogue and petting rules for the avoided branch must reach "That's quite all right … I'll just wave from here" (re-run at T10 and before merge, after L4 and L2).
8. **Distinctness over meaning, not noise**: the matrix compares cards only across a *meaning key* (encounter outcome and decision class, Mrs. Wilson outcome id, the since-exit comparison word, visited scenes). Irrelevant flags and sub-threshold numeric differences are not required to change the prose.
9. **Real-path integration** through the real Main, UI, DayFlow and EndCard for distinct outcomes, Back to the menu and a second New Game with clean state, and an interaction-count test for the card (§4).

## 8. Fixture matrix and corrected sample texts

Puppy "Biscuit". Home items S = said hello, B = bowl, P = play, N = nap, L = leash. Wording is the proposal for review; the golden file is generated from the real engine and compared by a test.

**F1 Comfortable greeting** (S B P N L; `POSITIVE_GREETING`, asked_questions, observed_first, approached_gradually, greeted; Emma comfortable; Mrs. Wilson `petted_after_sniff`; discoveries hedgehog and cat; social and confidence up; home bed) — 4 pages
1. "You said hello to Biscuit, filled its bowl, played with it, let it nap and took the leash."
2. "You asked Emma about Cooper and watched for a while before deciding, then let Biscuit close the distance one step at a time. Biscuit and Cooper said hello, and it went well. Biscuit feels comfortable with Emma and Cooper now."
3. "You let Biscuit sniff Mrs. Wilson's hand first. Biscuit enjoyed being petted, and Mrs. Wilson is a familiar face now. Asking her to go slowly is another way to say hello. You also found a hedgehog and a cat, and there are more surprises out there. Something is paddling on the east side of the pond."
4. "Compared with when you set out, Biscuit is a little easier around other dogs and a little bolder with new things. Back home, Biscuit rested at its bed."

**F2 Hesitation, giving space** (S B L; `SUCCESSFUL_INTERVENTION`, observed_first, approached_gradually, noticed_discomfort, stepped_back; Emma met; Mrs. Wilson `puppy_avoided_petting` after "go slowly"; bond up, stress down; home beside) — 4 pages
1. "You said hello to Biscuit, filled its bowl and took the leash."
2. "You watched for a while before deciding, then let Biscuit close the distance one step at a time. When Biscuit looked uneasy, you gave Emma and Cooper more room, and it didn't become too much. Biscuit knows Emma and Cooper a little now. If Biscuit seems ready another time, it could get a little closer."
3. "You asked Mrs. Wilson to go slowly. Biscuit held back from being petted, and Mrs. Wilson was fine with that. Biscuit knows her a little now. Letting it sniff her hand first may make it easier, and waving hello is fine too."
4. "Compared with when you set out, Biscuit feels a little closer to you and is calmer. Back home, Biscuit curled up near you."

**F3 Overwhelmed, not recovered** (S B L; `OVERWHELMED`, pushed_past_discomfort; Mrs. Wilson not met; nothing found; stress up, confidence and social down; home bed) — 3 pages (page 3 skipped)
1. "You said hello to Biscuit, filled its bowl and took the leash."
2. "You chose to continue the greeting after Biscuit showed signs of unease. It became too much for Biscuit. Next time, giving Biscuit room as soon as it looks uneasy can keep a meeting comfortable."
3. (Looking back) "Compared with when you set out, Biscuit is more on edge and less sure around other dogs. Back home, Biscuit rested at its bed. Another time, you could say hello to Mrs. Wilson."

**F4 Overwhelm, then a recovery step** (`OVERWHELMED`, pushed_past_discomfort, recovered, asked_owner; Mrs. Wilson `petted_slowly`; stress a little up; home beside)
2. "You chose to continue the greeting after Biscuit showed signs of unease. It became too much for Biscuit at one point, and you stepped in to help it recover. Next time, giving Biscuit room as soon as it looks uneasy can keep a meeting comfortable."
3. "You asked Mrs. Wilson to go slowly. Biscuit enjoyed being petted, and Mrs. Wilson is a familiar face now. Letting it sniff her hand first is another way to say hello."  *(two "next" lines shown: Emma's and hers; the home one drops out by priority)*
4. "Compared with when you set out, Biscuit is a little more on edge. Back home, Biscuit curled up near you."

**F5 Observation, declined Mrs. Wilson** (`CALM_OBSERVATION`, observed_first, watched_from_distance; Emma met; Mrs. Wilson `declined_politely`; all deltas small; home sit)
2. "You and Biscuit watched from a distance. It stayed calm, and nothing was pushed. Biscuit knows Emma and Cooper a little now. If Biscuit seems ready another time, you could go say hi after watching."
3. "You told Mrs. Wilson that Biscuit wasn't ready for pets today. That was a fair choice, and nothing was pushed. Whenever Biscuit seems at ease, you could let it sniff her hand first."
4. "Biscuit is much the same as when you set out, which is a fine start. Back home, Biscuit sat down beside you."

**F6 Declined the dogs; Mrs. Wilson only chatted** (`DECLINED`, asked_questions, declined_politely; no familiarity; Mrs. Wilson `met` only)
2. "You asked Emma about Cooper, then chose to give Biscuit some space from Cooper for now. That is a fair choice: nothing was pushed. Another day, you could watch from a distance first with Q and see how Biscuit feels."
3. "You stopped to chat with Mrs. Wilson. If you talk again, you can answer her question about petting Biscuit: yes, let it sniff first, or not today."  *(no familiarity and no refusal claim)*

**F7 Quiet outing, nothing visited** (S B L; encounter not completed, Mrs. Wilson not met, nothing found; snapshot present, all same) — **2 pages**, no list of absences
1. "You said hello to Biscuit, filled its bowl and took the leash. The toy basket and a nap are there for another time."
2. "Biscuit is much the same as when you set out, which is a fine start. Back home, Biscuit rested at its bed. Another time, you could say hello to Emma and Cooper and Mrs. Wilson."

Other fixtures in the matrix (golden text generated): **F8** observation then greeting (`POSITIVE_GREETING`, watched_from_distance, greeted: "You watched from a distance for a while, then went to say hello after all."); **F9** ended early, no contact ("You said goodbye to Emma and Cooper before Biscuit and Cooper met."); **F10** overwhelm, recovery step, then greeting (outcome `OVERWHELMED`: "…Later, Biscuit and Cooper did say hello."); **F11** earlier relief, later unrecovered overwhelm ("You stepped in early when Biscuit looked uneasy, then later chose to continue the greeting after Biscuit showed signs of unease. It became too much for Biscuit."); **F12** overwhelm recovered by ending; **F13** walked away; **F14** puppy named Cooper ("You chose to continue the greeting after Cooper showed signs of unease. It became too much for Cooper." with Emma's dog named "her dog" / "Emma's dog" only); **F15** Mrs. Wilson only (no encounter); **F16** no snapshot ("That was your first walk together."); **F17** name hazards (Bond, R2D2, Calm, 12 wide characters, non-Latin).

## 9. Contracts, ownership, cross-lane

- Day paths only (`scripts/day/`, `data/day/`, `tests/day/`, `docs/lanes/day.md`, `docs/features/reflection-m2/`) plus my sync-doc rows. `scripts/core/main.gd` is untouched. The day lane's own interfaces change **additively** as §5 lists, and are recorded under "Contract changes" in `docs/lanes/day.md` and the PR; the data-file shape is the day lane's own contract.
- **No cross-lane record change planned.** Not built, NEEDS_DECISION first if ever wanted: recording a cancelled encounter (OQ-D140), recording unacted unease (OQ-D141): both would change the encounter lane's vocabulary or records.
- Plan deviation recorded: AC-10 says "four lines"; spec 11 §5 supersedes the shape (D-220, OQ-G68). The legacy four-line summary is kept for the shared hand-off.
- Test groups: the day group is about 65 s now. If it passes about 90 s I split it, listing every touched integrator path: `docs/workflow/export-check.sh` (`GROUPS_LIST`), the CLAUDE.md Commands row, `tests/core/test_export_presets.gd`, and any doc that restates the groups, keeping exact method coverage, documented commands and the 120-second bound.
- Final acceptance for this lane: both independent reviewers, the shared heavy lease for every Godot run, labelled fixture-branch captures (real frames, `frame_check`) and a separately labelled normal production outing.

## 10. Decisions, assumptions, open questions (reserved ids)

D-220 paged per-scene ending with a bounded legacy four-line summary (AC-10 reading); D-221 engine additions and the one twelve-id schema; D-222 the scoped claim linter plus real-history fixtures as the truth gate; D-223 `HomeFacts` seam and the L4 closing gate; D-224 Mrs. Wilson mapping from real tags (dead rules removed); D-225 additive `set_pages` / `build_pages` / `page_changed` hand-off, no `main.gd` change; D-226 name slots (`{cooper}`, `{emma_and_cooper}`); D-227 since-exit wording confined to page 4, no energy; D-228 reveal timing, debounce and Thanks guard; D-229 spare.
A-140 `pushed_past_discomfort` proves a choice to continue (and A-140b `recovered` a player recovery action), pinned against the real session; A-141 hesitation is claimable only through `noticed_discomfort`; A-142 an Esc'd or cancelled encounter reads as "not completed" with no extra claim; A-143 a measured delta is a comparison with the start, never a per-scene effect; A-144 until L4 publishes, home claims are only what the five flags prove (and "took the leash" is not an attachment claim).
OQ-D140 record a cancelled encounter? (default no); OQ-D141 record unacted unease? (default no); OQ-D142 puppy portrait on the card (default off, does not block); OQ-D143 day test group split if over budget; OQ-D144 L4's published names for the home facts.
OQ-G68 up to five presses (four pages plus Thanks) instead of two, and the AC-10 "four lines" reading; OQ-G69 whether at most two optional "try next" lines is the right amount; OQ-G70 every line of wording is provisional, for design-team review.

# Design: reflection-m2 (the day lane, consequence-based ending)

Plan alignment: mvp-plan @ 88919da · serves AC-10 (the reflection names what the player actually did; a peaceful or "leave" walk ends satisfyingly), AC-9 (the homecoming line stays the verified one) · beats 4, 5 (return home, reflect) · pending: none that blocks the build. Owner authority for this lane: `docs/specs/11-owner-polish-pass-2026-12-08.md` §5 (polish lane 5), approved at scope level by the coordination reviewer (R8, condition 7). The home section integrates L4 `home-actions`' published facts before this lane closes (R8 condition 1, §6).

**Status:** PLAN_READY (gate 1). Nothing is built. Branch `feat/reflection-m2`, worktree `../puppy-companion-rpg-reflection-m2`, branched from `main` at `16255dc` (the npc-m5 merge). Ids reserved for this lane: D-220..D-229, A-140..A-144, OQ-D140..OQ-D144, OQ-G68..OQ-G70.

## 1. Goal and non-goals

**Goal.** Replace the four-line, first-match ending with a short, readable, per-scene reflection built only from facts the game already recorded: what the player's puppy experienced, what the player chose, how the puppy responded, what changed since the first outdoor exit, and what to try next. Three scenes (getting ready at home, Emma and Cooper, Mrs. Wilson with the neighborhood) plus a closing page. It distinguishes a comfortable greeting, hesitation, being overwhelmed, recovery, observation, giving space and declining, makes helpful and unhelpful choices understandable through their recorded consequences, and keeps respectful boundaries as valid choices.

**Hard rules (spec 11 §5, R8 condition 7).**
1. Every sentence is licensed by a recorded fact (a flag, an encounter outcome or tag, an NPC record field, a measured stat delta since the first exit). No fact, no claim: never an invented emotion, contact, familiarity or recovery.
2. Raw stats and temperament never appear. No digit, no stat name, no temperament word on the card. Stat *deltas* are read only to pick a plain-language comparison with "when you set out".
3. The player's puppy is `{puppy}`; Emma's dog is Cooper. No emotion or state is ever attached to Cooper. A puppy named "Cooper" does not make the card ambiguous (§5).
4. Home preparation is described from recorded home facts only. Changes "since the first outdoor exit" are the deltas against the snapshot taken at that exit. The two are never mixed.
5. The R6 familiarity guard stays: "knows / familiar / comfortable with" about anyone needs that NPC's recorded puppy familiarity (not the player's `met`).
6. Finite and readable: four pages of at most four short lines, then the existing "Thanks for playing" beat. No event dump. No currency, progression or reward economy.

**Not in this lane.** Any stat, reward, encounter rule or NPC record meaning (read-only), the home action choreography and its dialogue (L4), the art (L3), `scripts/core/` (no change planned, §9), `docs/GAME_DESIGN.md` (design-team owned), `docs/mvp-plan.md`.

## 2. What is recorded today (verified in the code, 2026-12-08)

| Fact | Where it is written | What it proves (and does not) |
|---|---|---|
| `day1.met_puppy`, `day1.fed_puppy`, `day1.has_leash`, `day1.played_with_puppy`, `day1.puppy_rested` | `data/dialogue/puppy.json:25,51,77`, `house.json:26,53,89,106,143` (dialogue effects, set only on the rewarding path) | The action happened (the effect ran). They do **not** say which first-meeting option (kneel / call / space) or which toy (tug / ball) was chosen: `met_puppy` is set by all three, `played_with_puppy` by both. Today's card reads none of them. |
| `day1.outing_snapshot` | `DayFlow` at the first scene change away from the house (`outing.gd`) | The five stats at the first outdoor exit. Deltas against it are "changes measured since the first exit". Home effects are inside the snapshot, never in a delta. |
| Encounter record `emma_cooper.outcome` and flag `encounter.emma_cooper.tags` (only once completed) | `EncounterRules.complete` | One of five outcomes and a subset of 13 tags. `EncounterRules.derive_tags` (read, `encounter_rules.gd:227`): `noticed_discomfort` = unease shown **and** the player acted before the limit; `pushed_past_discomfort` = the limit was reached (which the session only builds by choosing to continue while uneasy); `recovered` = limit reached **and** a recovery action; `stepped_back` = the player gave them more room (Emma led Cooper back; the player never moved); `greeted` = contact happened. |
| Emma's NPC record (`GameState.npcs["emma"]`) | `NpcEncounterMemory.sync` | `last_outcome {id, tone}`, the tags plus `greeting_declined_politely` / `requested_more_space` (Emma only), puppy familiarity `emma` and `cooper`: `comfortable` after `POSITIVE_GREETING`, `met` after the other three non-declined outcomes, none after `DECLINED`. |
| Mrs. Wilson's NPC record | `NpcPetting.perform` (`data/npcs/petting/mrs_wilson.json`) | `met` (the player talked with her, Esc included), `last_outcome.id` one of `petted_slowly`, `petted_after_sniff`, `puppy_avoided_petting`, `declined_politely`; tags `puppy_enjoyed_petting` / `puppy_avoided_petting` + `asked_to_go_slowly` / `let_puppy_sniff_first`, or `petting_declined_politely`; puppy familiarity `comfortable` / `met` / none. Tone is only `positive` or `calm`, never `stressful`. The event is recorded once: the first answer is the recorded one. Esc records nothing beyond `met`. |
| `walk.discovered.<id>`, `walk.arrived_park` | world lane | Found / arrived. |
| The verified homecoming (`bed` / `beside` / `sit` / `none`) | `DayFlow._verify_home` | Where the puppy actually ended up after `play_homecoming`. |

**Unused today (code map, re-checked):** the home flags, energy and stress deltas, every Mrs. Wilson tag and `last_outcome.id`, the NPC `relationship` (always `stranger` / `acquaintance`, adds nothing) and `play_seconds` (no story value). **Dead rules:** `day.json:62` (`tags_any` `greeting_declined_politely` / `requested_more_space` under `mrs_wilson`: those two tags are Emma-only, Mrs. Wilson writes `petting_declined_politely`) and `:63` (`tone: stressful` for Mrs. Wilson: her petting rules refuse that tone, spec 03 §5). **Not recorded, and not claimed:** an Esc'd or cancelled encounter (nothing is written, so it reads exactly as "not completed"), a puppy that showed unease and was never helped before a contact (no tag; §3, A-141), the first-meeting option, the toy kind.

## 3. The consequence model

### 3.1 Shape of the card

Four pages, each a title and one to four short lines. Every line comes from its own rule list (first match inside the list), so one list can never hide another scene. A list may be **optional** (its last rule has no text): nothing is shown when nothing true is worth saying.

| Page | Title | Lines |
|---|---|---|
| 1 | Before the walk | `home_did`, `home_next` (optional) |
| 2 | Emma and Cooper | `emma_chose`, `emma_result`, `emma_next` (optional) |
| 3 | Mrs. Wilson and the neighborhood | `wilson_chose`, `wilson_result`, `wilson_next` (optional), `walk` |
| 4 | Looking back | `changed`, `home_end` |

"Experienced / chose / responded / changed / next" map as: *chose* = `*_chose` (what the player decided, from the tags and flags); *experienced and responded* = `*_result` (what happened to {puppy} and how it ended, from the outcome and record); *changed* = `changed` (measured since the first exit, plus recorded familiarity, kept on page 4 so it is never read as a home effect); *next* = the `*_next` lines, which only offer an option not yet taken and never a requirement. At most three "next" lines can appear on one card (a test asserts it and the total of twelve lines).

### 3.2 Fact → claim → consequence → next (Emma and Cooper)

`{puppy}` is the player's puppy. "Cooper" is the dog. Proof column = the `when` the rule must carry (the claim linter, §7, enforces it).

| Situation (recorded) | Chose (claim, proof) | Result and consequence (claim, proof) | Next (option) |
|---|---|---|---|
| **Comfortable greeting**: `POSITIVE_GREETING`, `greeted`, `approached_gradually` | "let {puppy} close the distance to Cooper one step at a time" (`approached_gradually`) | "said hello, and it went well; {puppy} feels comfortable with Emma and Cooper now" (outcome + Emma familiarity `comfortable`) | Only a step not yet tried: Q to watch first, or asking Emma (tags `observed_first`, `asked_questions` absent); else none |
| Greeting without a gradual approach: `POSITIVE_GREETING`, `greeted`, no `approached_gradually` | "went to say hello" (`greeted`; "after watching" only with `watched_from_distance`) | "{puppy} and Cooper said hello" (outcome); comfortable familiarity only if recorded | Same rule |
| **Hesitation + giving space**: `SUCCESSFUL_INTERVENTION`, `noticed_discomfort` + `stepped_back` | "gave it more room" (`stepped_back`; never "stepped back") | "when {puppy} grew uneasy ... things stayed manageable" (`noticed_discomfort`, outcome is not `OVERWHELMED`); "knows Emma and Cooper a little now" (familiarity `met`) | "If {puppy} seems ready, you could let it get a little closer" |
| Hesitation + asked Emma to hold Cooper: `noticed_discomfort` + `asked_owner` | "asked Emma to hold Cooper" (`asked_owner`) | same | same |
| Hesitation + ended: `noticed_discomfort` + `ended_early` | "ended the meeting" (`ended_early`) | same | same |
| **Observation**: `CALM_OBSERVATION`, `watched_from_distance`, `observed_first` | "watched ... from a distance and let {puppy} take it in" (`watched_from_distance`) | "nothing was pushed, and the meeting stayed calm" (outcome + `calm` tone); "knows Emma and Cooper a little" (familiarity `met`) | "if {puppy} seems ready another time, you could go say hi after watching" |
| Said goodbye early: `CALM_OBSERVATION`, `ended_early`, no `greeted` | "said goodbye ... before {puppy} met Cooper" (`ended_early`) | "nothing was pushed" | "look for a calm moment to say hello" |
| Walked away: `walked_away` | "walked away before the meeting finished" (`walked_away`) | "nothing was pushed" | same |
| **Declining**: `DECLINED`, `declined_politely` | "chose to give {puppy} some space from Cooper for now" (`declined_politely`; "asked Emma about Cooper" only with `asked_questions`) | "that is a valid choice: nothing was pushed" (outcome); **no familiarity claim** (none recorded) | "another day, you could watch from a distance first with Q" |
| **Overwhelmed, not recovered**: `OVERWHELMED`, `pushed_past_discomfort`, no `recovered` | "kept moving closer to Cooper after {puppy} showed signs of unease" (`pushed_past_discomfort`, A-140) | "it became too much for {puppy}" (outcome); "and it came away more on edge" only when the measured stress delta is up | "watch for the early signs of unease and give {puppy} room before it gets that far" |
| **Recovery**: `OVERWHELMED`, `pushed_past_discomfort`, `recovered` | same | "it became too much for {puppy}, then you stepped in and gave it a chance to recover" (`recovered`; never names which action, because earlier tags may belong to a different moment) | "you can step in earlier next time: give {puppy} room as soon as it looks uneasy" |
| **Not completed** (Esc, never started, walked on) | — | "{puppy} didn't meet Cooper this time" (encounter not completed; no more is claimed) | "look for Emma and Cooper and say hello" |

The optional lead-in "asked Emma about Cooper and watched for a while before deciding" is a slot filled from `asked_questions` and `observed_first`, and a rule that uses it is skipped when neither tag is present.

### 3.3 Mrs. Wilson (real tags and outcomes; resolves the two dead rules)

| Recorded (her record) | Chose | Result and consequence | Next |
|---|---|---|---|
| `last_outcome.id` `petted_slowly` (`asked_to_go_slowly`, `puppy_enjoyed_petting`) | "asked Mrs. Wilson to go slowly" | "{puppy} enjoyed being petted, and Mrs. Wilson is a familiar face now" (`puppy_enjoyed_petting`; familiarity ≥ `met`, R6 guard) | "letting it sniff her hand first is another way to say hello" |
| `petted_after_sniff` (`let_puppy_sniff_first`) | "let {puppy} sniff her hand first" | same | "asking her to go slowly is another way" |
| `puppy_avoided_petting` + `asked_to_go_slowly` | "asked Mrs. Wilson to go slowly" | "{puppy} held back from being petted, and Mrs. Wilson respected that"; "knows her a little" (familiarity `met`) | "letting it sniff her hand first may make it easier, and waving hello is fine too" (rule basis: sniff-first is the more forgiving petting rule, A-101) |
| `puppy_avoided_petting` + `let_puppy_sniff_first` | "let {puppy} sniff her hand first" | same | "going at its pace is fine; try again another day, or just wave" |
| `declined_politely` (`petting_declined_politely`) | "told Mrs. Wilson that {puppy} wasn't ready for pets today" | "a fair choice: nothing was pushed"; **no familiarity claim** | "whenever {puppy} seems at ease, you could let it sniff her hand first" |
| `met` only (Esc, no answer) | "stopped to chat with Mrs. Wilson" | "she didn't get to pet {puppy} this time" (no petting event recorded); no familiarity claim (R6) | "when she asks, you can say yes, let it sniff first, or say not today" |
| not met | — | "you didn't stop to talk with Mrs. Wilson this time" (`met` false) | "say hello to Mrs. Wilson" |

Every claim about "the puppy enjoyed / held back" rests on `puppy_enjoyed_petting` / `puppy_avoided_petting`, never on which temperament line the player saw. The two dead rules are deleted and replaced by these.

### 3.4 Home preparation (today's facts) and the page-4 changes

*Home (page 1).* `{prep}` is the natural join of what the recorded flags prove: said hello to {puppy} (`met_puppy`), gave it breakfast (`fed_puppy`), played together (`played_with_puppy`), let it nap (`puppy_rested`), clipped on the leash (`has_leash`). `home_next` offers one option not taken (the toy basket, the nap), or nothing when all were done. **No consequence claim at home today**: home effects are inside the snapshot and not separately measured, and the puppy's response at home is not recorded. Which first-meeting option or toy was chosen, and what the puppy visibly did, are exactly the facts L4 publishes (§6); until then the page says only what the flags prove.

*Changes (page 4, `changed`).* Plain words from `delta` against the snapshot, with "compared with when you set out" so it is never read as a home or a per-scene effect, ranked so the most informative true sentence wins: social comfort and confidence up ("a little easier around other dogs", "a little bolder with new things"); stress up with confidence or social comfort down ("more on edge, less sure around other dogs", with the true suggestion that a calmer meeting can rebuild it); stress up alone ("a little more on edge"); bond up ("a little closer to you"); stress down ("calmer than when you set out"); everything the same ("much the same as when you set out, which is a fine start"). Energy is not mentioned (walking costs energy per step, so it says nothing about a choice). With no snapshot, delta rules never match and the line falls back to the neutral "A calm first walk is a fine start." (the existing guard). The existing "One more surprise is still out there" is wrong whenever more than one is missing (it fires for any `some`), so the `walk` line says "there are more surprises out there" unless exactly one is missing or all are found. `home_end` is the verified homecoming ("Back home, {puppy} rested at its bed").

## 4. Presentation (the ending as a conclusion)

`end_card.gd` is code-built on a 480×270 layer. Four content pages plus the existing "Thanks for playing" beat is five Continue presses (was two). Justification: three scenes at three to four lines cannot fit one 464-wide panel at the project font size, and a scrolled wall of text is the event dump the owner called generic. Each page: the title, a small "1 of 4" marker, the lines revealed one after another (short fade, a few tenths of a second, skipped instantly by Continue and disabled by an option so tests are deterministic). "Continue" moves on; the last content page leads to the unchanged beat 2 ("Thanks for playing", "Back to the menu", "Quit"). Esc stays inert; the `day_end` lock, return-to-title and Quit behave exactly as today. A pause-aware reveal uses a `Tween` that the card frees on `close()`.

Hand-off without touching `scripts/core/main.gd`: `DayFlow` still calls `show_card(title, lines)` (the flat sentences, so the signal and any older caller work) and, when the returned card has `set_pages(pages)`, hands it the pages right after (same frame). A card that lacks the method simply shows the flat lines as today. **Optional, not planned:** a puppy portrait on the card. The puppy art is in flux (L3) and its `Body` is a graybox `ColorRect` today; revisit only after L3 merges and only through a stable reader (OQ-D142).

## 5. Engine and data changes (day lane only)

- `data/day/day.json`: `reflection` is replaced by named line lists (above), `card.pages` titles, `home_items` (flag, phrase) like `discoveries`. Rules keep the existing DSL, validated by `DayData` (D-027, never half-applied, built-in neutral fallbacks).
- `DayData`: `LINES` becomes the twelve line ids; `PAGES` (page id, title key, line ids) is a constant (structure is engine, wording is data). A rule may carry `"optional": true` with empty text (the list's silent fallback); non-optional lists still must end with a non-empty empty-`when` rule.
- `ReflectionRules` `when` additions (all ANDed, validated): `home_fact` (`{fed: bool, played: bool, rested: bool, leash: bool, met: bool}` from the home facts), `npc.<id>` gains `outcome_id` (String or list, `last_outcome.id`), `tags_all`, `tags_none`, `familiarity` (that NPC's own record; the existing global `familiarity` key stays for the R6 tests). Slots: `{prep}`, `{checked}` (from `asked_questions` / `observed_first`; skipped when empty, like `{found}`), `{cooper}`: "Cooper", or "Emma's dog" when the puppy's name is "Cooper" (D-226).
- `ReflectionSources`: reads home facts through a new `HomeFacts` reader (one file, §6); the shape gains `home_facts`, Emma's record fields, `last_outcome.id`, per-NPC familiarity. Still read-only and never raising on malformed input; still no temperament key.
- `DayFlow`: builds pages from the same sources, passes them to the card; the four-line `ReflectionRules.build` becomes `build_pages` (the old `build` stays for the existing callers until the tests move over, then goes).

## 6. The L4 seam (home facts)

`scripts/day/home_facts.gd` is the one place that knows home flag names. Today it maps the five existing flags. When L4 publishes, only this file and the `home_items` data change. **Requested of L4 (proposal, names open, OQ-D144):** flags committed only when the sequence *completed* (cancelled or blocked sequences write nothing, so a flag still proves the action was performed); the first-meeting option as a recorded value (kneel / call / space); the toy kind (tug / ball); and, if the sequences show it, one recorded result per action ("came over", "ate", "chased the ball") so the card can say what happened instead of inferring it from the option. I write no flag, dialogue effect or record for home (L4 owns `data/dialogue/` and the choreography). If L4 has not published when I reach T10, I checkpoint and report; I do not invent home facts.

## 7. Truth guarantees and tests

1. **Claim linter** (`tests/day/claim_lint.gd`): a table of claim phrases → the proof the producing rule must carry (for example "comfortable with" → Emma/Mrs. Wilson `familiarity`; "more on edge" → `delta.stress up`; "gave it more room" → `stepped_back`; "asked Emma to hold" → `asked_owner`; "enjoyed" → `puppy_enjoyed_petting`). It runs two ways: over `day.json` (every rule's `when` must prove its text) and over rendered cards for a deterministic sample of tag subsets × outcomes × deltas × Mrs. Wilson records × home flags (a sample of about 1500, sized to stay inside the group's time).
2. **Forbidden content**: no digit, no stat name (bond, confidence, stress, energy, social comfort), no temperament word, no "Cooper" in a sentence that has an emotion word without `{puppy}` as its subject, no "stepped back" about the player (encounter.md), no "familiar/knows/comfortable" without a familiarity condition.
3. **Truth against the real encounter** (A-140, A-141): drive the real `EncounterSession` to confirm `pushed_past_discomfort` implies unease shown and a continue, and `noticed_discomfort` implies unease shown and an action before the limit, so the two sentences built on them are provable.
4. **Fixture matrix** (§8) with golden texts in `docs/features/reflection-m2/matrix.md` (a test regenerates them and compares) and a "distinctness" test: every pair of fixtures with different recorded facts renders a different card.
5. **Real-path integration**: a complete outing through the real Main, DayFlow and EndCard (extending `day_env.gd`) for four distinct outcomes, then Back to the menu and a second New Game with a clean state (no stale pages, flags, locks).
6. Mutation checks on the three riskiest rules (familiarity, "more on edge", "enjoyed"), as R6 did.

## 8. Fixture matrix and sample card texts

Puppy "Biscuit", Emma's dog Cooper. Home items: S = said hello, B = breakfast, P = played, N = nap, L = leash. These are the proposed wording for the coordinator's review; the build keeps them in `day.json`, the golden file is generated from the real engine.

**F1 Comfortable greeting, full preparation** (S B P N L; `POSITIVE_GREETING`, tags asked_questions, observed_first, approached_gradually, greeted; Emma `comfortable`; Mrs. Wilson `petted_after_sniff`; social and confidence up; found a hedgehog and a cat; home bed)
- Before the walk: "Before the walk, you said hello to Biscuit, gave it breakfast, played together, let it nap and clipped on the leash."
- Emma and Cooper: "You asked Emma about Cooper and watched for a while before deciding, then let Biscuit close the distance one step at a time. Biscuit and Cooper said hello, and it went well: Biscuit feels comfortable with Emma and Cooper now."
- Mrs. Wilson and the neighborhood: "You let Biscuit sniff Mrs. Wilson's hand first. Biscuit enjoyed being petted, and Mrs. Wilson is a familiar face now. You found a hedgehog and a cat along the way, and there are more surprises out there. Something is paddling on the east side of the pond."
- Looking back: "Compared with when you set out, Biscuit is a little easier around other dogs and a little bolder with new things. Back home, Biscuit rested at its bed."

**F2 Hesitation, giving space** (S B L; `SUCCESSFUL_INTERVENTION`, observed_first, approached_gradually, noticed_discomfort, stepped_back; Emma `met`; Mrs. Wilson `puppy_avoided_petting` after "go slowly"; bond up, stress down; home beside)
- Before the walk: "Before the walk, you said hello to Biscuit, gave it breakfast and clipped on the leash. Next time, the toy basket is worth a visit before you go."
- Emma and Cooper: "You watched for a while before deciding, then let Biscuit close the distance one step at a time. When Biscuit grew uneasy, you gave it more room, and things stayed manageable. Biscuit knows Emma and Cooper a little now. Next time, if Biscuit seems ready, you could let it get a little closer."
- Mrs. Wilson: "You asked Mrs. Wilson to go slowly. Biscuit held back from being petted, and Mrs. Wilson respected that. Biscuit knows her a little now. Letting it sniff her hand first may make it easier, and waving hello is fine too."
- Looking back: "Compared with when you set out, Biscuit feels a little closer to you and is calmer. Back home, Biscuit curled up near you."

**F3 Overwhelmed, not recovered** (S B L; `OVERWHELMED`, pushed_past_discomfort; Emma `met`; Mrs. Wilson not met; stress up, confidence and social down; nothing found; home bed)
- Emma and Cooper: "You kept moving closer to Cooper after Biscuit showed signs of unease. It became too much for Biscuit, and it came away more on edge. Next time, watch for the early signs of unease and give Biscuit room before it gets that far."
- Mrs. Wilson and the neighborhood: "You didn't stop to talk with Mrs. Wilson this time. Next time, say hello to Mrs. Wilson. You didn't find any of the neighborhood's surprises yet, so look around closely. Someone is watching the street from the crosswalk."
- Looking back: "Compared with when you set out, Biscuit is more on edge and less sure around other dogs. A calmer meeting next time can help it rebuild. Back home, Biscuit rested at its bed."

**F4 Overwhelmed, then recovery** (`OVERWHELMED`, pushed_past_discomfort, recovered, asked_owner; Mrs. Wilson `petted_slowly`; stress a little up)
- Emma and Cooper: "You kept moving closer to Cooper after Biscuit showed signs of unease. It became too much for Biscuit, then you stepped in and gave it a chance to recover. You can step in earlier next time: give Biscuit room as soon as it looks uneasy."
- Looking back: "Compared with when you set out, Biscuit is a little more on edge. A calmer stretch can settle that."

**F5 Observation, declined Mrs. Wilson** (`CALM_OBSERVATION`, observed_first, watched_from_distance; Emma `met`; Mrs. Wilson `declined_politely`; deltas all small)
- Emma and Cooper: "You watched Cooper for a while, then stayed at a distance and let Biscuit take it in. Nothing was pushed, and the meeting stayed calm. Biscuit knows Emma and Cooper a little now. If Biscuit seems ready another time, you could go say hi after watching."
- Mrs. Wilson: "You told Mrs. Wilson that Biscuit wasn't ready for pets today. That was a fair choice: nothing was pushed. Whenever Biscuit seems at ease, you could let it sniff her hand first."
- Looking back: "Biscuit is much the same as when you set out, which is a fine start."

**F6 Declined the dogs, Mrs. Wilson answered nothing** (`DECLINED`, asked_questions, declined_politely; no familiarity; Mrs. Wilson `met` only)
- Emma and Cooper: "You asked Emma about Cooper, then chose to give Biscuit some space from him for now. That is a valid choice: nothing was pushed. Another day, you could watch from a distance first with Q."
- Mrs. Wilson: "You stopped to chat with Mrs. Wilson. She didn't get to pet Biscuit this time. When she asks, you can say yes, let it sniff first, or say not today." *(no familiarity claim: R6)*

**F7 Said goodbye early** (`CALM_OBSERVATION`, ended_early) · **F8 Walked away** (`walked_away`) · **F9 Greeting via "say hi after watching"** (`POSITIVE_GREETING`, watched_from_distance, greeted: no "slowly" claim) · **F10 Nothing met** (encounter not completed, Mrs. Wilson not met: "Biscuit didn't meet Cooper this time. Next time, look for Emma and Cooper and say hello." and the neutral closing "A calm first walk is a fine start.") · **F11 Puppy named Cooper** ("You kept moving closer to Emma's dog after Cooper showed signs of unease.") · **F12 No snapshot** (a debug or odd state: delta lines never match, neutral closing) · **F13 Mrs. Wilson only** (no encounter, `petted_slowly`).

## 9. Contracts, ownership, cross-lane

- **No contract change planned.** Day paths only (`scripts/day/`, `data/day/`, `tests/day/`, `docs/lanes/day.md`, `docs/features/reflection-m2/`), plus my rows in `DECISIONS.md`, `OPEN_QUESTIONS.md`, `DEV_STATUS.md`. `scripts/core/main.gd` is untouched (§4 hand-off). MenuStyle/MenuList are read, never edited. `GameState` and NPC memory are read only through their APIs (lanes.md §11 S9); `WorldPhase` is not touched.
- **No cross-lane record change planned.** Candidates, each left as an open question and *not* built (NEEDS_DECISION first if ever wanted): recording an Esc'd or cancelled encounter (encounter lane, OQ-D140), recording unease that was never acted on (a new tag changes the encounter's 13-tag vocabulary, OQ-D141).
- **Plan deviation to record:** AC-10 says "four lines"; spec 11 §5 supersedes the shape (paged, per scene). AC-10's intent (names what the player really did, peaceful endings satisfy) is kept and tested. Recorded as D-220 and flagged in OQ-G68 for the design team.
- **Group time:** the day group is about 65 s now. If the new tests push it past about 90 s I split it (`GROUPS_LIST` in `docs/workflow/export-check.sh`, the CLAUDE.md row and `tests/core/test_export_presets.gd` together, R8 condition 8), as a listed integrator change.

## 10. Decisions, assumptions, open questions (reserved ids)

D-220 paged per-scene ending replaces the four-line card (AC-10 reading); D-221 `when`/slot/optional-list engine additions; D-222 the claim linter as the truth gate; D-223 `HomeFacts` seam and the L4 request; D-224 Mrs. Wilson mapping from real tags (dead rules removed); D-225 `set_pages` hand-off, no `main.gd` change; D-226 `{cooper}` slot for a puppy named Cooper; D-227 delta wording, "when you set out", no energy; D-228 reveal behavior and page count; D-229 spare.
A-140 `pushed_past_discomfort` proves unease shown and a continue (truth-tested against the real session); A-141 hesitation is claimable only through `noticed_discomfort`; A-142 an Esc'd encounter reads as "not completed" with no extra claim; A-143 a measured delta is stated as a comparison with the start, never as caused by one named event unless the outcome or tag also proves that event; A-144 until L4 publishes, the home page claims only what the five flags prove.
OQ-D140 record a cancelled encounter? (default no); OQ-D141 record unease without action? (default no); OQ-D142 puppy portrait on the card (default off until L3 merges); OQ-D143 day test group split if over the time budget; OQ-D144 L4's published names for the home facts.
OQ-G68 five presses instead of two (four pages plus Thanks) and the AC-10 "four lines" reading; OQ-G69 whether one "next time" per scene is the right amount of advice; OQ-G70 the wording of every line is provisional, for design-team review.

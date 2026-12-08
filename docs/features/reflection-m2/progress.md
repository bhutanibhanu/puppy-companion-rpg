# Progress: reflection-m2

Design: [design.md](design.md) (consequence model §3, sample texts §8). Gate 1 (PLAN_READY) is where this file stops until the coordination reviewer answers. One verified commit per task. Every Godot run goes through the heavy-job lease; focused tests while implementing, the name-verified bounded suite plus the boot smoke before each commit CLAUDE.md requires them for and at /ship. Ids: D-220..D-229, A-140..A-144, OQ-D140..OQ-D144, OQ-G68..OQ-G70.

Status legend: [ ] todo · [x] done · [~] blocked.

## Tasks

- [ ] **T1 Facts layer and the home seam.** `scripts/day/home_facts.gd` (reads `met_puppy`, `fed_puppy`, `played_with_puppy`, `puppy_rested`, `has_leash` through `get_flag`, Bool true only; the one file that names home flags). `ReflectionSources` gains `home_facts`, Emma's record fields, `last_outcome.id`, per-NPC familiarity, `puppy.name`; stays read-only, never raises on malformed input, never writes or creates a record, no temperament key.
  - Accept: a malformed or missing source reads as the safe default (same discipline as today); the five flags map to the booleans; a String "true" or int 1 is not true; `ReflectionSources.collect` output for the old keys is unchanged.
  - Tests/evidence: `tests/day/test_home_facts.gd` (new), extended `test_reflection_sources.gd` (names, malformed, no write).
- [ ] **T2 Engine: optional lists, new `when` keys, slots, pages.** `DayData`: the twelve line ids, `PAGES`, `home_items`, `card.pages` titles, optional rules (empty text only in a rule marked `"optional": true`, last in its list). `ReflectionRules`: `when` keys `home_fact`, `npc.<id>.outcome_id/tags_all/tags_none/familiarity`; slots `{prep}`, `{checked}`, `{cooper}` (with the puppy-named-Cooper rule); safety guard for the new slots; `build_pages(sources, data)` returning `[{id, title, lines[]}]` (no empty line, no empty page title); the old `build` kept until T11.
  - Accept: every new key validated with file/list/index errors and a skip of only the bad rule (D-027); a list without a closing empty-`when` rule still gets the built-in fallback; an unknown key never matches; `{checked}`/`{prep}` never reach a card empty; a puppy named "Cooper" gives "Emma's dog".
  - Tests: extend `test_day_data.gd` and `test_reflection_rules.gd`; the existing 75 + 32 tests stay green with the old shapes until T4 to T6 replace them.
- [ ] **T3 The claim linter and the forbidden-content gate** (before any new wording). `tests/day/claim_lint.gd` (not a test file): claim phrase → required proof; `tests/day/test_claim_lint.gd`. Gate 1: every rule's `when` proves its text. Gate 2: rendered cards over a deterministic sample (about 1500 combinations of tag subsets × five outcomes × delta patterns × Mrs. Wilson records × home flags) never contain a claim without its fact, a digit, a stat name, a temperament word, a "Cooper" sentence with an emotion word and no `{puppy}` subject, or a player "stepped back".
  - Accept: the linter run against the CURRENT `day.json` flags the known problems (the dead Mrs. Wilson rules, "both dogs" meaning the puppy and Cooper, "One more surprise" with several missing); it passes a hand-built truthful card and fails four hand-built lying cards (one per rule family).
  - Evidence: the failing output on the current data is pasted into `verification.md`.
- [ ] **T4 Emma and Cooper page** (`emma_chose`, `emma_result`, `emma_next`): the table of design §3.2, the `{checked}` lead-in, the R6 familiarity guard (Emma's own record), the "stress up" qualifier. Old `did`/`responded` Emma rules removed.
  - Accept: each row of §3.2 renders its sample text from §8 (F1 to F9); `DECLINED` and `ended_early` make no familiarity claim; `pushed_past_discomfort` never claims a recovery; `recovered` never names a recovery action; Cooper never carries a puppy emotion.
  - Tests: `tests/day/test_reflection_emma.gd` (new; one test per row, real `EncounterRules`-derived tags where possible), linter green.
- [ ] **T5 Mrs. Wilson page and the walk line** (`wilson_*`, `walk`): design §3.3 from her real record, built through the real `NpcMemory` and `NpcPetting` as `test_reflection_mrs_wilson.gd` does; the two dead rules deleted; `walk` fixed for several missing surprises.
  - Accept: all seven rows of §3.3 render; Esc (`met` only) and decline make no familiarity claim (the R6 tests stay green); avoided petting claims "held back", never an emotion or a temperament line; not met says so.
  - Tests: extended `test_reflection_mrs_wilson.gd`, `test_day_content.gd` (the dead-rule assertions replaced), linter green.
- [ ] **T6 Home page and the closing page** (`home_did`, `home_next`, `changed`, `home_end`): `{prep}` from the five home flags; delta wording from "when you set out"; the neutral fallback with no snapshot; the verified homecoming line.
  - Accept: home claims name only what the flags prove; no home consequence claim (A-144); no delta rule matches without a snapshot; `changed` for F1 to F6 renders the §8 texts; at most three "next" lines and twelve lines per card.
  - Tests: `tests/day/test_reflection_home_and_changes.gd` (new), linter green.
- [ ] **T7 Fixture matrix, golden texts, truth tests against the real encounter.** `tests/day/reflection_fixtures.gd` (F1 to F13 built through the real `NpcMemory`, `NpcPetting`, `NpcEncounterMemory`, `EncounterRules`); `docs/features/reflection-m2/matrix.md` golden file regenerated and compared by a test; a distinctness test (different facts → different card); `EncounterSession`-driven proof of A-140 and A-141.
  - Accept: 13 fixtures, each page at most four lines, each card at most twelve lines and three "next" lines; every pair of fixtures with different recorded facts differs; the golden file matches. Coordinator reviews `matrix.md` here.
  - Tests: `test_reflection_matrix.gd`, `test_reflection_truth.gd`.
- [ ] **T8 Paged EndCard and the DayFlow hand-off.** `set_pages(pages, options)`, the title, the "n of N" marker, line reveal (Tween, instant skip on Continue, off by option), Continue per page, then the unchanged beat 2. DayFlow passes the flat lines to `show_card` as today and the pages to the card through `set_pages` when present; `end_card_requested` unchanged.
  - Accept: `day_end` lock pushed once and popped once on every path (Continue through, Back, Quit, close, tree exit, free during reveal); Esc inert on every page; a card without `set_pages` still shows the flat lines; the reveal never blocks input and never survives `close()`; layout fits 464×270 for the longest fixture (measured, no clipped label); `scripts/core/main.gd` unchanged.
  - Tests: extended `test_end_card.gd`, `test_day_flow_finish.gd`.
- [ ] **T9 Real-path integration and captures.** A complete outing with the real Main, UI, DayFlow, EndCard for four distinct outcomes (comfortable greeting, give-space, overwhelmed then recovery, decline plus Mrs. Wilson avoided), Continue through all pages, Back to the menu, and a second New Game with clean state (no stale page, flag, lock, tween). Real captures (`docs/workflow/seeing-the-game.md`, `capture_probe.gd`, `frame_check.gd`, not headless) of every page for at least F1, F2, F3, F6, frames inspected by eye and checked, in `docs/features/reflection-m2/captures/`.
  - Accept: tests green through the lease; frame_check passes; no black/stale frame is used as evidence; two captures-tries rule respected.
  - Tests: `tests/day/test_reflection_outing.gd`, `test_return_cycle.gd` extended.
- [ ] **T10 Integrate L4's published home facts** (R8 condition 1). Map L4's completion facts (first-meeting option, toy kind, performed results) in `home_facts.gd` and `home_items`; add the home consequence rows to design §3.4 and the golden file; the linter learns the new claims.
  - Accept: a cancelled or blocked sequence yields no claim; no home fact is invented. If L4 has not published its facts when this task is reached, checkpoint, set the status file to the exact missing fact names and end with `NEEDS_DECISION`; do not guess.
  - Tests: extended `test_home_facts.gd`, `test_reflection_home_and_changes.gd`, matrix.
- [ ] **T11 Docs, cleanup, bounded groups.** `docs/lanes/day.md` (published reflection facts and the contract-change list, empty), `DECISIONS.md` (D-220..D-229 planned), `OPEN_QUESTIONS.md`, `DEV_STATUS.md`, `docs/technical-design.md` module rows; the old four-line `build` and the `tests/day` cases it alone covered removed; day group time measured and the group split proposed only if over about 90 s (then `GROUPS_LIST`, CLAUDE.md and `test_export_presets.gd` together).
  - Accept: `docs/workflow/export-check.sh --check-groups-only` passes; all five groups `N passed, 0 failed` with the leased runs; boot smoke exit 0 with zero ERROR lines; `git diff --stat main...HEAD` touches only day paths plus listed sync docs.

## Not planned (recorded so nobody builds them by accident)

A puppy portrait on the card (OQ-D142, after L3), recording a cancelled encounter (OQ-D140), recording unacted unease (OQ-D141), any currency, progression, new reward or stat change, any change in `scripts/core/`, `scripts/encounter/`, `scripts/npc/`.

## Phase boundaries

After the plan answer: merge `origin/main` into the branch before T1, again before T8 (L4 and L3 may merge), and before /ship; re-run the suite groups after each merge. QA after T11: one whole-lane review by both reviewers, targeted verification after fixes, at most two fix rounds.

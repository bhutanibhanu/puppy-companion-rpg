# QA: reflection-m2 (the partial lane PR #23 merged earlier; T10, the L4 completed home facts, is PR #26 and completes the lane)

## T10 (PR #26): whole-T10 review at bc8f6ca, both reviewers told what T10 is (diff `origin/main..HEAD`)

### Sonnet verifier: SHIP (no blockers)
Compared all 25 (sequence, variant) pairs in `data/opening/home_actions.json` and the 15 meeting variants against the wording: correct. `collect_details` read-only and per-action gated; first phrase names the puppy; protected paths untouched; groups list equals `GROUPS_LIST`.
- Non-blocking, fixed in the fix round: the loader docstring said the detail's own action must be the item's action but did not check it; a variant without `{puppy}` and without `first` was accepted; the static linter did not run the stronger-words check on variants. Doc wording ("real MENU opening" is a QUICK boot; the consumer test list) corrected.
- Non-blocking, not changed: `test_complete_outing.gd` asserts only "Biscuit", "fed it" and "clipped the leash on it" (the meeting wording is covered by the data-driven tests and F18 to F22); real-path coverage is feeding only (stated in verification.md).

### Codex (gpt-6-sol): NO_SHIP
- Blocker 1: "watched" (meeting and rest variants) is not proven by the facts; for `space` the player turns aside. **Not changed: the coordinator reviewed and approved this wording as written at 6f7d822 (WORDING_REVIEW, 2026-12-10).** Flagged to the owner in the PR as a one-line data change if they prefer otherwise (A-148, the strings are data in `data/day/day.json`).
- Blocker 2: the loader did not check that a variant's `when` details belong to its item's action. **Fixed** (`day_data.gd`, error "belongs to the ... action"); test case added.
- Blocker 3: a variant without `first` and without `{puppy}` was accepted (the accessor copies `phrase` to `first`). **Fixed** (error "needs a first text"); test case added.
- Non-blocking: the linter had no stronger-word check on variants (**fixed**, with a mutation test); the dynamic exemption for "clipped" is global in the line once a leash detail is proven (kept as a follow-up: the exemption applies to the rendered home line only, `clipped` is the only published leash value and the static layer already pins which variant may say it); verification.md overstated real-path coverage (**corrected**).
- Suggested tests not added: real-path meeting, toy, rest and leash completions and cap or scene-change interruptions (L4's own suites cover those paths; this lane's data-driven tests read every published fact), a stats and reward comparison on repeat (the card writes none, `HomeFacts` is read-only).

### Fix rounds (two of two used) and targeted verification
- Round 1 (`10d935e`): loader checks the action of each `when` detail and requires a first text; linter stronger-words check on variants. Codex, reading only that diff: **NO_SHIP** with one remaining blocker: the `first` check accepted a `first` that did not name {puppy} (`phrase: "fed it", first: "fed it"`).
- Round 2 (`4ad26b3`): the check looks at `first` when given, else the phrase, after the type checks; two loader cases added. Codex, reading only that diff: **SHIP**, no blockers, no non-blocking issues.
- Groups 6 and 7 after each fix: 174 and 371 passed, 0 failed. The Sonnet verifier's findings were non-blocking and are all addressed or recorded above.
- Blocker 1 ("watched") is the coordinator-approved wording (6f7d822), left as written and flagged for the owner in the PR.
- `docs/workflow/export-check.sh` on the pushed head `f5ec9fa` (fresh clone, under the heavy lease, 508 s): **PASS**: import, 7 groups name-verified (1988, 62, 357, 137, 134, 174, 371 = 3223 passed = 3223 discovered), boot smoke, macOS and Web exports, packed-file probes, exported-app boot (0 ERROR lines) and the scripted play check.
- Verdict: **SHIP** from the verifier; **SHIP** from Codex after the two fix rounds, apart from the approved "watched" wording that Codex first called unsupported.

Newest round on top. Both reviewers were told the lane is deliberately partial and T10 is out of scope.

## Round 1 targeted verification (fix commit 5820014, each reviewer reading only its own fix diff)

- Codex on the mixed-stress `changed` rules: **SHIP**, no blockers (non-blocking: a test comment overclaimed, fixed).
- Sonnet verifier on the marker glyph fix: **SHIP**, no blockers (parsed the TTF cmap: "O", "o", space present; "●", "○" absent; the font-coverage test checks the real production font; no other non-ASCII glyph drawn by the card).
- Verdict after round 1: SHIP (one fix round used of two).

## Round 1 (whole lane diff at 067880b), fixes in the next commit

### Codex (gpt-6-sol): NO_SHIP
- Blocker: `data/day/day.json` `changed` rules: first-match stress rules dropped a simultaneous confidence or social-comfort change (for example stress up + social up + confidence down omitted the confidence loss). **Fixed**: three stress-up three-stat rules plus an all-combinations test.
- Non-blocking: `tests/day/test_end_card_pages.gd` mashing test, last assertion vacuous (kept: the preceding assertion proves the same).
- Suggested test (added): stress up combined with each pair of confidence and social changes keeps both.
- Reasoning given: group 5 passed (527), the handoff matches the diff, `scripts/core/` and `main.gd` untouched, paging, guards and second-game reset have meaningful coverage.

### Sonnet verifier: NO_SHIP
- Blocker: `EndCard.DOT_ON` / `DOT_OFF` ("●" / "○") are not in the production font (`allow_system_fallback=true`; a Web build has no system font). Confirmed with `Font.has_char`. **Fixed**: marker "O o o o" and a font-coverage test.
- Non-blocking (all recorded in verification.md, QA round 1): group 5 at about 93 s (OQ-D143); Mrs. Wilson "You let ... sniff" beside the avoided branch (wording call); "knows ... a little now" after contactless outcomes (wording call); NPC-named puppies other than Cooper; a possible `_is_current` re-check after `show_card`; doc drift (fixed: design status, §3.3 variant, T11 tick, capture note); normal-outing capture not done; `emma_next` for OVERWHELMED always the same tip.
- Coverage gaps noted: glyph coverage (added), puppy names equal to an NPC name, a large first-frame `tick` delta, `set_pages` after a stale `show_card`, paused tree during the reveal.

# QA: reflection-m2 (the partial lane PR #23 merged earlier; T10, the L4 completed home facts, is PR #26: implementation complete, acceptance open until R10c)

## T10 round 3 (owner-authorized fix round after coordination review R10g): the `space` wording, head 24f70ca

**Why a round 3.** The earlier "watched" decision was wrong for the five `space` phrases: `data/dialogue/puppy.json` says "You turn aside and give {puppy} room." and every `meet_space` variant in `data/opening/home_actions.json` faces the player `away_from_dog`. Codex's original whole-T10 finding (blocker 1 below) was correct for `space`; the coordinator's 6f7d822 approval, which this record earlier said was the reason to leave it, was wrong for those five phrases. The coordinator's review R10g (`reply-coord-R10g-premerge-pr26-1937.json`) revised the PR; the owner authorized one more fix round, scoped only to the five phrases.

**What changed (data only):** the five `space` variants in `data/day/day.json` read "gave {puppy} some room as it came over" plus the result suffix. `kneel`, `call` and the rest variant keep "watched". No change to home-actions, fact gating, fallbacks, the loader or the result vocabulary. Tests compare exact sentences (15 pairs, the five `space` combinations, a combined sentence, four names, no `space` variant contains "watch"); the linter's "come over" families match both tenses; `card-samples.md` and `matrix.md` regenerated.

**Reviews (both read only the round-3 diff, `git diff d224fdd..HEAD -- data/day/day.json tests/day`, plus the records):**
- **Codex (gpt-6-sol): SHIP**, no blockers. Disposition of its original whole-T10 "watched" finding: **RESOLVED** for all five `space` phrases; it maintains no objection to "watched" in `kneel`, `call` or the rest variant (the player faces the puppy; the rest sequence is shown on screen).
- **Sonnet verifier: SHIP**, no blockers. Non-blocking: the two-item sentence "You gave Biscuit some room as it came over and fed it." can briefly read as "it came over and fed it" (not wrong or unproven; the three-item sentence reads cleanly; kept); a `lanes/day.md` result-column wording (fixed); this round-3 entry (this section).

**Accurate scope of the earlier SHIPs.** The Codex SHIP in the fix-round section below covered only the loader fix diffs (rounds 1 and 2), not the whole-T10 wording objection; that objection was disposed of only by this round. The earlier export-check PASS on `f5ec9fa` and the groups run there do **not** apply to the changed runtime data.

**Verification at the round-3 head `24f70ca`:** all 7 groups name-verified through the lease, 0 failed (1988, 62, 357, 137, 134, 174, 372 = 3224 = discovered); boot smoke exit 0, zero ERROR lines; `docs/workflow/export-check.sh` **PASS** on the pushed head `24f70ca` (fresh clone, heavy lease, 509 s): import, 7 groups 3224 passed = 3224 discovered, boot smoke, macOS and Web exports, packed-file probes, exported-app boot, scripted play check.

**Round limit.** Fix rounds used: 3 (rounds 1 and 2 loader hardening, round 3 owner-authorized wording). No round 4.

**Acceptance stays OPEN.** This is implementation completion only. The reflection lane is not accepted until the normal-pace, non-headless MENU outing capture required by R10c (real input, both NPC routines running, completed home preparation, the outing and return, every card page, Back to the menu and a clean second New Game), which the coordinator runs after merge. `test_reflection_home_real.gd` runs on a QUICK boot at 4x tick scale and the F18 and F22 captures are FIXTURES; neither is that capture.

## T10 (PR #26): whole-T10 review at bc8f6ca, both reviewers told what T10 is (diff `origin/main..HEAD`)

### Sonnet verifier: SHIP (no blockers)
Compared all 25 (sequence, variant) pairs in `data/opening/home_actions.json` and the 15 meeting variants against the wording: correct. `collect_details` read-only and per-action gated; first phrase names the puppy; protected paths untouched; groups list equals `GROUPS_LIST`.
- Non-blocking, fixed in the fix round: the loader docstring said the detail's own action must be the item's action but did not check it; a variant without `{puppy}` and without `first` was accepted; the static linter did not run the stronger-words check on variants. Doc wording ("real MENU opening" is a QUICK boot; the consumer test list) corrected.
- Non-blocking, not changed: `test_complete_outing.gd` asserts only "Biscuit", "fed it" and "clipped the leash on it" (the meeting wording is covered by the data-driven tests and F18 to F22); real-path coverage is feeding only (stated in verification.md).

### Codex (gpt-6-sol): NO_SHIP
- Blocker 1: "watched" (meeting and rest variants) is not proven by the facts; for `space` the player turns aside. **Not changed at this point on the strength of the coordinator's 6f7d822 approval; that approval was wrong for the `space` phrases (see the round-3 section above, which supersedes this).** `kneel`, `call` and the rest variant keep "watched" (Codex's round-3 disposition: no objection).
- Blocker 2: the loader did not check that a variant's `when` details belong to its item's action. **Fixed** (`day_data.gd`, error "belongs to the ... action"); test case added.
- Blocker 3: a variant without `first` and without `{puppy}` was accepted (the accessor copies `phrase` to `first`). **Fixed** (error "needs a first text"); test case added.
- Non-blocking: the linter had no stronger-word check on variants (**fixed**, with a mutation test); the dynamic exemption for "clipped" is global in the line once a leash detail is proven (kept as a follow-up: the exemption applies to the rendered home line only, `clipped` is the only published leash value and the static layer already pins which variant may say it); verification.md overstated real-path coverage (**corrected**).
- Suggested tests not added: real-path meeting, toy, rest and leash completions and cap or scene-change interruptions (L4's own suites cover those paths; this lane's data-driven tests read every published fact), a stats and reward comparison on repeat (the card writes none, `HomeFacts` is read-only).

### Fix rounds (two of two used) and targeted verification
- Round 1 (`10d935e`): loader checks the action of each `when` detail and requires a first text; linter stronger-words check on variants. Codex, reading only that diff: **NO_SHIP** with one remaining blocker: the `first` check accepted a `first` that did not name {puppy} (`phrase: "fed it", first: "fed it"`).
- Round 2 (`4ad26b3`): the check looks at `first` when given, else the phrase, after the type checks; two loader cases added. Codex, reading only that diff: **SHIP**, no blockers, no non-blocking issues.
- Groups 6 and 7 after each fix: 174 and 371 passed, 0 failed. The Sonnet verifier's findings were non-blocking and are all addressed or recorded above.
- Blocker 1 ("watched") was NOT addressed in these two rounds; it was corrected for the `space` phrases in round 3 (above).
- `docs/workflow/export-check.sh` on the pushed head `f5ec9fa` (fresh clone, under the heavy lease, 508 s): **PASS**: import, 7 groups name-verified (1988, 62, 357, 137, 134, 174, 371 = 3223 passed = 3223 discovered), boot smoke, macOS and Web exports, packed-file probes, exported-app boot (0 ERROR lines) and the scripted play check.
- Verdict after rounds 1 and 2: verifier SHIP; Codex SHIP **on the loader fix diffs only**; its "watched" objection was still open and is disposed of in round 3.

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

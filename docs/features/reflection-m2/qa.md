# QA: reflection-m2 (deliberately PARTIAL lane: T10 deferred, home lines choice level)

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

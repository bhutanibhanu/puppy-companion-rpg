# QA: npc-m3

## Round 2 (fix 6097e95, targeted)
- Codex re-read only the fix diff: Blockers none, Non-blocking none, **SHIP**.
- Tests after the fix: puppy 487, encounter 412, npc 496, core and the rest 916 (with audio), all 0 failed; boot smoke exit 0, 0 ERROR lines.
- Export check (fresh clone of the branch before the fix; the fix touches only `npc_memory_wiring.gd` and its test): PASS, 245 s.

## Round 1 (whole lane diff, both reviewers in parallel)
### Verifier (Sonnet): SHIP
Blockers none. Non-blocking: possible resume of a freed instance after an await (fixed in round 2 with a one-shot connection); retry noise
for an unrecordable encounter (a `push_error` on each scene entry; left, data error only); the debug scene's F8 restart does not clear
Emma's `completed` (debug only; left); a calm tone resolves all open concerns (npc-m2 rule, noted under OQ-G25); `tests/npc/test_companion_keeper.gd`
not created (keeper covered by `tests/encounter/test_rollback.gd`); stale DEV_STATUS line (fixed); the check-in question wording (open in the handoff).
### Codex (gpt-6-sol): NO_SHIP
Blocker: the completion signal did not set "Hi again!", so after completing in the same visit she stayed silent until a scene re-entry. **Fixed in 6097e95**
(test added). Non-blocking: movement uses `try_move`, not `move_*` key events (handoff reworded); `concern_open` always acknowledges `puppy_overwhelmed`
(only that concern exists in production; left).

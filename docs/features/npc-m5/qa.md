# QA: npc-m5 (newest round on top)

Reviewers: **Verifier** = Agent subagent (`model: sonnet`), review only. **Codex** = `codex exec -m gpt-6-sol` (gpt-6-sol), review only.
Semgrep MCP was unavailable (connection closed): no static-analysis pass.

## Round 1 fix verification (targeted, fix commit `5c73525`, diff `1db9c43..5c73525`)

Both reviewers raised the re-entrancy issue, so both read only the fix diff. Tests run for the fix: the four new tests, then the five bounded groups
(1914, 62, 357, 159, 374 passed, 0 failed, name-verified), boot smoke 0 `ERROR` lines, `--check-groups-only` OK (2866 methods). A temporary mutation (the
`hush` fix disabled) made the three new integration tests fail (16 passed, 3 failed); the fix was restored.

**Verifier: SHIP.** No blockers. Checked: no stuck `_greeting_pending` (cleared on `_show_greeting` entry and at the end of `tick`; never set without a gate), the
double revoke is a no-op, the normal path is unaffected (a grant is only made outside grace, so the new `confirm` grace check cannot reject it), hold-and-release
inside the callback ends in the grace window as tested, the speaker and busy NPCs are untouched. Non-blocking: dialogue test does not check a re-greet after
closing; no test with a second near NPC during the re-entrant start.

**Codex: NO_SHIP, one doc blocker, fixed in the follow-up commit.** `design.md:42` still said "about 30 s per lap" for Mrs. Wilson (shipped: 29 s of dwells plus
at least 18.6 s of walking). Corrected to "about 48 s or more per lap". Non-blocking: `hush()` and `_show_greeting()` both attempt a revoke (idempotent, no state
effect); left as is, because `_show_greeting` must still revoke for the conversation-began-and-ended case. Wording-only fix, no code changed, so no further reviewer round.

## Round 1 (initial review, both reviewers in parallel, base `9ffe1c5`..`1db9c43`)

### Verifier (Sonnet): SHIP
- Blockers: none.
- Non-blocking: re-entrant conversation inside the greeting tick leaves the cooldown consumed once the director's hush wiring is connected (`npc_director.gd` hush,
  `npc_actor.gd`, `npc_routine.gd` `revoke_greeting` needs NOTICING) and the gate wiring test used a standalone gate without the listener; a suppressed greeting fires
  after the grace window if the player is still near (by design, D-192; mention in the OQ-G62 feel check); `design.md` §3.1 lists the four-stop route while the data is
  a ten-entry route (explained in D-190, DEV_STATUS and the data note; the PR body must call it out); `progress.md` said existing encounter tests pass unmodified while
  `test_post_encounter_notice.gd::_run` was edited (disclosed elsewhere); on a revoked greeting the NPC has already turned; `returned_to_title` is connected only in `_ready`
  (not reconnected if a director were re-added; Main does not); a director comment said "both signals"; `spent` entries of empty-snapshot NPCs persist until `reset()`.
- Coverage gaps: the director-wired re-entrant case; Mrs. Wilson inside a real encounter and the grace after release; pause lock and tree re-entry; a UI double missing
  `is_dialogue_open`/`is_choice_open`; non-conversation locks through the director signal path; hush with an empty notice bubble.

### Codex (gpt-6-sol): NO_SHIP
- Blockers: (1) a hold or dialogue starting in a `facing_changed` callback triggers the hush before the bubble exists; `hush()` ends the notice so the later revoke cannot
  restore the cooldown (`npc_actor.gd` hush/`_show_greeting`); (2) if that conversation starts and ends in the callback, `confirm()` allows the bubble inside the new
  grace window (`npc_conversation_gate.gd` confirm); (3) Mrs. Wilson's shipped ten-entry route differs from the four-stop route in `design.md` §3.1.
- Non-blocking: handoff "4 cells" does not make the ten-entry route clear; several gate unit tests inspect internal phase/spent state (the real-UI integration tests are the
  behavioral coverage); no new persistent data or security risk.
- Suggested tests: hold/dialogue started from `facing_changed` with the real director; the same with start and end in the callback; a hold starting while `UI.bubble` adds its Control.

### Disposition
| Finding | Raised by | Disposition |
|---|---|---|
| Re-entrant conversation consumes the cooldown | both | Fixed (`5c73525`): `_greeting_pending` makes `hush` undo the grant; 3 real-Main tests |
| `confirm` ignores grace | Codex | Fixed (`5c73525`): `confirm` refuses while grace runs; 1 gate unit test |
| Route differs from design §3.1 | both | Fixed in docs: design "As built" note (`5c73525`), lap length corrected (follow-up); PR body calls it out |
| Comment "both signals" | Verifier | Fixed (`5c73525`) |
| Greeting after grace if the player stays | Verifier | By design (D-192); listed under OQ-G62 for the owner |
| Turn without a bubble on a revoked greeting | Verifier | Accepted, noted in `docs/lanes/npc.md` |
| `returned_to_title` not reconnected on tree re-entry | Verifier | Not changed (Main never re-adds the director); follow-up |
| Remaining coverage gaps (second near NPC during re-entrancy, real encounter with Wilson in range, pause lock, tree re-entry, UI double) | Verifier | Follow-ups, not blockers |

## Coordinator integration round (2026-12-08, after the worker's last entry)
- **Codex targeted re-verification of the lap-length wording fix** (`e21d154`, diff of design.md only), run by the coordinator because the
  worker recorded no further round: **SHIP** ("the earlier wording blocker is resolved; no blocker remains"). So both reviewers' latest
  verdicts are SHIP. Record: coordination folder `polish/evidence-npc-m5/codex-docfix.md` and `docfix.diff`.
- **Exact-head canonical chain** with the candidate's own `export-check.sh`: PASS 400 s (run2). The coordinator's first attempt (run1) failed
  at the groups check only because it ran main's script, whose GROUPS_LIST lacked the new encounter test; not a candidate defect.
- Coordination pre-merge approval R10a; merged as PR #21 `16255dc` (tree `df5634ef`, equal to the approved head). Merged main verified
  from a fresh clone: import, groups 1914/62/357/159/374 name-verified, boot 0 ERROR.
- Limitation kept: Semgrep MCP unavailable (no static-analysis pass). OQ-G62 (feel of routes, grace and spacing) stays open for the owner.

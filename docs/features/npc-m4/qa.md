# QA: npc-m4

Newest round on top. Plan alignment: mvp-plan @ e38cbf6 · serves AC-10 · beats 2 · pending: none.

## Round 1 (whole lane diff, both reviewers in parallel, nothing run: read-only)

Reviewed at `e6a2623` (HEAD after the handoff). `origin/main` was still `81e9322`. Suites before review: puppy 487, encounter 412, npc 530, core
and the rest 916, all 0 failed; boot smoke clean.

**Verdict: both SHIP, no blockers. No fix round was needed.**

### Sonnet verifier (Agent tool, `model: sonnet`)

- **Blockers:** none. Checked the exactly-once record and reward (`npc_petting.gd:167-183`: the reward and presenter run only when
  `record_interaction` returned true), the reward limits (loader allows only bond and confidence in (0, 1], only comfortable outcomes carry
  it), no concern (tone limited to positive or calm), temperament not an input to comfort, Esc and retry, the wiring pass order, the scope
  (no core, `main.gd`, `project.godot`, encounter or map edits; no `class_name`, no new autoload) and ADR-0001 to ADR-0004.
- **Non-blocking:**
  1. Two state sources: the record goes to the wiring's memory, the reward and comfort read the runner's `state.puppy`. Both are `GameState` in
     production; nothing enforces it for injected states (tests only).
  2. A slow or sniff answer while the puppy is stressed is a completed, final `puppy_avoided_petting` and the player cannot see Stress
     beforehand (matches "no re-asking"; worth a line in OQ-G60).
  3. The temperament emote is short-lived (the recognition heart, already in the handoff and visual check) and can expire during the narration.
  4. `emotes.get(temperament, default)`: a temperament literally named `default` would hit the default key; emote keys are not checked against
     known temperaments.
  5. `state.get("puppy")` yields a null puppy silently (record written, reward skipped) if a state has no puppy; a `push_warning` would help.
  6. `design.md` §7 named `test_npc_petting_effect.gd`, which is in `test_npc_petting.gd`. **Fixed in this round (doc only).**
  7. The one edited assertion in `tests/core/test_main_boot.gd` is outside the lane's paths (listed in the handoff and PR).
- **Coverage gaps (suggested, not required):** a `to_dict` / `from_dict` round trip after a completed petting and `new_game()` making it available
  again; the petting rules failing to load with the wiring degrading safely; a different choice after a completed one through `perform`
  directly; a reward at a stat ceiling with the emote still shown; a puppy freed mid-dialogue; a talk while she is in a blocked-retry state
  at the shared waypoint.

### Codex (`codex exec -m gpt-6-sol`, `< /dev/null`)

- **Blockers:** none. **Verdict: SHIP.**
- **Non-blocking:** (1) the handoff said temperament "only changes the emote", but the narration line also varies by temperament (style only; the
  design says so): wording to clarify. (2) The handoff understates that the shared `NpcMemoryWiring` post-scene-change path now calls
  `_apply_petting_bubbles()` before Emma's logic: safe with current data, a shared-path regression point (the existing wiring and encounter
  tests pass).
- **Suggested tests:** duplicate confirm input through the live choice UI (one record, one reward, one response); the NPC fallback conversation
  and input release when the petting rules or dialogue file fail to load.

### Disposition

No blocker, so no fix task. The doc drift (item 6) is fixed. Everything else is a follow-up and none changes shared behavior: the two-state-source
note, the stress-hint note for OQ-G60, the `push_warning` for a state with no puppy, and the three suggested test additions (save round trip,
failed load, duplicate confirm). The handoff wording (temperament changes the emote and the narration style; the wiring's bubble pass runs
first) is recorded here because `handoff.md` is gitignored.

# Progress: npc-m4

_Plan written 2026-12-08 from design.md (approved under the overnight owner authorization, within coordination R3 and its reviewer
conditions) · 8 tasks · milestone mode: build runs uninterrupted to the PR, which is opened and not merged (the coordinator merges)._

Run before each commit: the four suite groups (CLAUDE.md Commands; the encounter group alone, after `pgrep` shows no other heavy
Godot run), and the boot smoke when scenes, boot or data that boot reads change. One commit per task, one progress line per task.
Guard-check before each task. Merge `origin/main` at each phase boundary.

## Task list
- [x] T1 (6a6ffd0) — Mrs. Wilson's NPC def and its real-map checks
- [x] T2 (e2fb486, with T3) — `npc_petting.gd`: rules loader and pure `resolve`, and her rule file
- [x] T3 (e2fb486) — `perform` (record once, reward only if recorded) and the `npc_petting` dialogue effect
- [x] T4 (4c61e25) — Wiring: register the effect, the puppy presenter, the repeat bubble
- [ ] T5 — Her dialogue `npc.mrs_wilson` and its content and path tests
- [ ] T6 — Integration in the real boot path with real keys (all choices, temperaments, round trip, retry, coexistence)
- [ ] T7 — Movie-mode capture and `visual-check.md`
- [ ] T8 — Docs: npc lane notes (published record shape for day-flow), lanes.md, technical-design, DECISIONS, OPEN_QUESTIONS, DEV_STATUS

Legend: `[ ]` todo · `[>]` in progress · `[x]` done (short sha) · `[!]` blocked

## Tasks

### T1 — Mrs. Wilson's NPC def and its real-map checks
- **Goal:** she exists in the neighborhood with her routine (design §6), using existing systems and art.
- **Depends on:** none
- **Files:** new `data/npcs/mrs_wilson.json`, new `tests/npc/test_mrs_wilson_def.gd`; fix-ups only in `tests/npc/` if an npc test
  assumed Emma is the only NPC.
- **Acceptance:** NpcDB loads her with no error (id, name, scene, `dialogue_id` `npc.mrs_wilson`, `step_time_s` 0.30, notice and
  repeat bubbles); the route resolves on the real neighborhood to (14,7) and (12,12); `assets/characters/npcs.json` maps her id;
  NpcDirector spawns her (and Emma with Cooper) on the real map; the four suite groups and the boot smoke pass. If a test outside
  `tests/npc/` breaks because a second NPC exists, stop and ask (another lane's paths).

### T2 — `npc_petting.gd`: rules loader and pure `resolve`, and her rule file
- **Goal:** the deterministic rule table of design §4.1-§4.3.
- **Depends on:** none
- **Files:** new `scripts/npc/npc_petting.gd`, new `data/npcs/petting/mrs_wilson.json`, new `tests/npc/test_npc_petting.gd`
- **Acceptance:** D-027 loader (validate before storing, push_error naming file and field, file skipped whole, `get_errors()`);
  reward limited to `bond` / `confidence` in (0, 1]; emotes validated against `BehaviorData.DOG_EMOTE_KINDS`; `resolve` returns
  the §4.2 record for each choice at comfortable and uneasy states, boundaries exact, same outcome for all temperaments, emote by
  temperament with a default; no RNG; tests for each branch.

### T3 — `perform` and the `npc_petting` dialogue effect
- **Goal:** exactly-once recording and reward (design §4.4) and the dialogue form.
- **Depends on:** T2
- **Files:** `scripts/npc/npc_petting.gd`, new `tests/npc/test_npc_petting_effect.gd`
- **Acceptance:** `perform` records one interaction, applies the reward once only when recorded, never for decline or uneasy, never a
  concern; a second call or replay changes nothing; the presenter is called once with the emote only on a new record. `register`
  is atomic and validates the effect body (npc id, known choice); the applier returns a description.

### T4 — Wiring: register the effect, the puppy presenter, the repeat bubble
- **Goal:** the production path needs no Main edit (design §3).
- **Depends on:** T3
- **Files:** `scripts/npc/npc_memory_wiring.gd`, `tests/npc/test_npc_memory_wiring.gd` or a new `tests/npc/test_npc_petting_wiring.gd`
- **Acceptance:** the wiring's DB has `npc_petting`; the presenter calls `react(kind)` on Main's puppy (injectable `puppy`), and does
  nothing without one; after a new record and one frame after a scene change an NPC whose petting event is completed shows its
  `repeat_notice_bubble`; Emma's behavior and existing wiring tests unchanged.

### T5 — Her dialogue and its tests
- **Goal:** design §5 as data.
- **Depends on:** T4
- **Files:** new `data/npcs/dialogue/mrs_wilson.json`, new `tests/npc/test_mrs_wilson_dialogue.gd`
- **Acceptance:** loads in the wiring's DB with no error; every choice x {comfortable, uneasy} x three temperaments plays to the end
  with the expected lines; Esc records nothing and leads to `ask_again`; each outcome's repeat line has no choices and changes nothing;
  no tokens; marked `_provisional`; Emma's dialogue still loads.

### T6 — Integration in the real boot path
- **Goal:** the acceptance list of the approved scope, end to end.
- **Depends on:** T5
- **Files:** new `tests/npc/test_mrs_wilson_integration.gd` (helpers in `tests/npc/` only)
- **Acceptance:** real Main, real keys: each of the three choices plays to a clean end (dialogue closed, no input lock, the expected
  puppy emote for curious, cautious and playful, comfortable and uneasy states); her routine resumes; a second talk gives the
  remembered line and records nothing; stats change once; house round trip keeps the record and shows the repeat bubble; Esc then
  retry; Emma and Cooper present; the park gate and the house door are reachable with her at either waypoint.

### T7 — Movie-mode capture
- **Goal:** real gameplay frames of the scene.
- **Depends on:** T6
- **Files:** new `docs/features/npc-m4/visual-check.md` (probe and frames in a scratch folder outside the repo)
- **Acceptance:** follows `docs/workflow/seeing-the-game.md` (template probe, no `--headless`, first 20 frames ignored); frame_check
  OK; frames show her at her route, the question, the puppy's emote and the remembered line; reported as scripted evidence.

### T8 — Docs
- **Goal:** sync docs and the day-flow publication.
- **Depends on:** T7
- **Files:** `docs/lanes/npc.md`, `docs/workflow/lanes.md` (NPC table row), `docs/technical-design.md`, `docs/DECISIONS.md`,
  `docs/OPEN_QUESTIONS.md`, `docs/DEV_STATUS.md`
- **Acceptance:** D-160..D-162 `planned (npc-m4)`, A-100..A-104, OQ-D100, OQ-G60, OQ-G61 recorded; her record shape published.

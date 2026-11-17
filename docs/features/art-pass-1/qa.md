# QA: art-pass-1 PR 1 (import proof)

## Round 1 (2026-11-17): Sonnet verifier + Codex, in parallel, on `0ae9dc6`+1 (docs and tests only)

**Verdicts: verifier SHIP, Codex SHIP. No blockers from either.**

### Verifier (Sonnet subagent)
- **Blockers:** none. Art tests ran 8 passed; no Godot process left behind. Credit hashes match the package checksums; authors and URLs match the package CREDITS.md.
- **Non-blocking:**
  - Clone counts differed between `docs/lanes/art.md` and D-055. *Fixed: art.md lists each clone and sandbox state.*
  - "Any editor-mode launch" / "GUI editor" generalised beyond what was observed. *Fixed: D-055 and art.md say `--import` and `--editor` were observed, the rest inferred.*
  - "launchd restarts them" stated as fact next to an unverified fix. *Fixed: "expected to restart".*
  - "Headless import hangs" remains in OQ-D8 and `docs/technical-design.md` §8. *Fixed: OQ-D8 marked superseded; technical-design added to the integrator's paste list in art.md.*
  - `.uid` files for `tests/art/` are committed while `main` tracks none. *Kept, disclosed (integrator decision).*
  - `state.json` carries an absolute worktree path. *Same as the other features' tracked state.json files.*
- **Coverage gaps:** multi-file missing-set check; vacuous passes of the gated tests when the import is missing (documented as `600 passed, 1 failed`); the font `.import` params are asserted through the loaded `FontFile`, not the `.import` text; `valid=false` imports. *Follow-ups, not blockers.*

### Codex (gpt-6-sol)
- **Blockers:** none. Codex re-derived `601 passed, 0 failed` with the import and, in a fresh scratch checkout without it, `600 passed, 1 failed` with the stated message and no script error.
- **Non-blocking:**
  - `state.json` commits an absolute path containing a username. *Same as the other features' tracked state.json; no secret.*
  - D-055 timings and the stack finding cannot be re-derived from the diff. *The procedure and commands are in `docs/lanes/art.md`; the stack frames are quoted there. Logs stay in the scratchpad, outside the repo.*
  - The visible-pixel assertion was skipped when `get_image()` returned nothing. *Fixed: the test now reads the source PNG, so the check always runs.*
- **Suggested tests:** make the pixel check unconditional (done); remove one imported cache file and confirm one clear failure (the missing-import path is already unit-tested on a stale `.import`).

### Fix round (doc wording and one test; no behavior change)
Touched `docs/lanes/art.md`, `docs/DECISIONS.md`, `docs/OPEN_QUESTIONS.md`, `tests/art/test_import_proof.gd`. Art tests 8 passed after the change; full suite rerun before commit. Per the QA rule, only the reviewers' own points were re-checked; no shared behavior changed.

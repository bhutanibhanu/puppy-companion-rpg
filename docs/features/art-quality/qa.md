# art-quality QA (Phase A, merged as is after the owner stopped the lane)

## Round 1 (2026-12-10, run by the polish-pass coordinator; the lane worker was stopped by the owner)

Scope: the whole lane diff `origin/main...HEAD`. Phase A only: the preview fix (D-200), the two-step walk cadence (D-201), `male_light` (D-202), the Beagle (D-203), tests, docs and evidence. Art taste was out of scope: the owner judged it and stopped the lane (OQ-D130).

- **Sonnet verifier: SHIP, no blockers.** Checked:
  - contract: scripts/core and project.godot untouched, no class_name, .uid and .import files present;
  - sheet geometry: the 5 male_light layers are 128×128 walk and 64×128 idle, Beagle walk is 96×64 and idle 128×64;
  - cadence math: older 4-frame walks keep step_time/2, and the phase lock stays within the frame range for any frame count;
  - the step_finished guard against grid_mover's ordering;
  - preset and pose switches reset the column, so holds never index out of range.
  Notes, non-blocking:
  - The handoff's cadence sentence was wrong (fixed in eba87c2).
  - A dead line in `advance()`.
  - An optional clamp of `_col`.
  - A trailing-Cooper test is worth keeping.
  - The repo gains about 200 evidence PNGs.
- **Codex (gpt-6-sol): SHIP, no blockers.** It ran an import, 389 focused tests, the boot smoke and both exports, and checked the .import/.uid sidecars and the export filters. It did not run the full suite or the fresh-clone check; the coordinator runs those on the exact PR head.

Not claimed: the owner's taste sign-off (declined, OQ-D130); native window or fullscreen look (OQ-D131).

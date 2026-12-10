# art-quality handoff (lane stopped by the owner, 2026-12-10)

The owner stopped the art lane on 2026-12-10. In their words, they "don't see much improvement in art" and think Claude Code "is not the best way to move forward for the artwork". They will look for a different way to make the art. They asked that whatever is done be used and merged, with no more tokens spent on artwork. This file records what exists, where it is, and what a future art effort can reuse.

## What this branch merges (Phase A, the approved sample)

| Item | Where | Decision |
|---|---|---|
| Diagnosis of the art complaint: there was no blur, the creation preview clipped the figure, the walk cadence was wrong, and human edges had low contrast | `findings.md` | D-200 |
| The creation preview places the figure inside the panel's content area (no clipping) | `scripts/menus/preview.gd`, `tests/art/test_preview_framing.gd` | D-200 |
| One walk cycle spans two grid steps at any frame count, with per-frame holds. A re-entrant step keeps walking. Contacts alternate at step starts | `assets/actors/visual.gd`, `player_visual.gd`, tests in `tests/art/` | D-201 |
| The human standard, applied to `male_light` only: 8-frame walk, 4-frame idle with a blink, a selective darker outline, and side rows that face the way they walk (every earlier human sheet had left and right swapped, findings §5) | `assets/characters/player_male_light_*`, `players.json`, `tools/humans.py` | D-202 |
| The dog standard, applied to the Beagle (tricolor and lemon) walk and idle only: longer stride, and a rear view with ears, saddle and tail tip | `assets/dogs/beagle_*`, `sheets.json`, `tools/dogs.py` | D-203 |
| The pose and prop set offered to home-actions. **A proposal only, not approved** | `docs/lanes/art.md` "For home-actions" | D-204 |
| The standard written down | `standard.md` | – |
| Before and after sheets, captures, and the owner preview page | `sample/`, `captures/`, `sample-preview.html` | – |

Frame sizes are unchanged: humans 16×32 and dogs 16×16, with rows down, left, right, up. The cast now mixes styles. The `male_light` player and the Beagle use the new standard, and every other preset, NPC and breed keeps its earlier sheets. Those older sheets play under the new two-step walk timing (D-201): a walk frame lasts 2 × step_time / frame count. Older 4-frame human and NPC walks keep their previous timing (step_time / 2). The 6-frame dog walks now complete one cycle in two steps instead of three, so they move a little faster. The sample review disclosed this effect using the Corgi evidence.

Reviews:
- The coordination reviewer approved the sample as a delegated standard in R11b on 2026-12-09.
- The owner has not given taste sign-off and declined further art work (OQ-D130).

## Stored, not merged

- **`wip/art-quality-phase-b`** (pushed, commit `3bb7c4c`) holds the Phase B cast rollout as it stood when the owner stopped the lane: 47 files, mostly `assets/characters/`. It is **unverified**: the suite was never run on it. Use it only as a starting point.

## Reusable for a future art effort

- `docs/features/art-quality/tools/humans.py` and `tools/dogs.py` generate the sheets reproducibly from the CC0 sources in `source/cyanowl/`. That folder's README has the licences.
- `tests/art/test_sprite_standard.gd` and the sheet tests pin frame sizes, rows, mirroring, anchors and layer sync. Any replacement art must pass them or change them deliberately.
- The engine contract (`docs/visual-direction.md`, spec 05) is unchanged. Any new art that keeps the frame sizes and row layout drops in without code changes.

## Open

- OQ-D130: the owner's taste sign-off. The owner was not satisfied and paused art work.
- OQ-D131: native window and fullscreen coverage. Not done.

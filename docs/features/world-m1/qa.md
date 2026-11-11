# QA: world-m1

## Round 1 (2026-11-10): verifier SHIP, Codex SHIP

Both reviewers ran on `f867bb2` (pre-QA handoff). No blockers. Docs-only follow-up applied after QA:
the stale D-034 sentence, the technical-design marker list, design.md's cross-lane list (now including
`tests/core/test_scene_router.gd`), and the handoff file list. Non-blocking code items are recorded as
follow-ups in `docs/lanes/world.md` and weren't changed after review.

### Verifier (Agent subagent, model sonnet)

## Blockers
- None. Suite confirmed `453 passed, 0 failed`, exit 0. Full diff read; both maps hand-checked against the design; `camera_focus.gd` and `camera_framing.gd` read line by line.

## Non-blocking issues
- `scripts/world/camera_focus.gd:201-209`, `:85`: Node2D targets are checked with `is_instance_valid` only, not `is_inside_tree()`. A valid but detached target is read through `global_position` every frame (an error per frame). Treat "not in tree" like freed.
- `camera_focus.gd:102-106`, `:129-130`: two helpers at once restore the wrong zoom. The second saves the first's anchor and zoom 2 as its original. Document one helper at a time, or skip saving when the camera's parent is a `CameraFocusAnchor`.
- `camera_focus.gd:186-197`: the anchor copies target positions in `_process`, before GridMover's tween: the one-frame lag D-023 describes. A bounding-box center halves it (at most 1–2 px). Note it in D-036, or check visually.
- `camera_framing.gd` / `camera_focus.gd:83-84`: NaN/INF `Vector2` targets are accepted. Reject non-finite points.
- `camera_focus.gd:180-183`: `_exit_tree` → `release()` reparents during whole-tree shutdown. Possibly harmless warnings; not exercised.
- Stale docs: D-034 "Existing maps are unchanged"; `technical-design.md:135-138` "Only the food bowl and the sign have Interactables" and no `waypoint:` markers; `lanes.md:318` prefix list without `waypoint:` (integrator-owned, note only).
- Ownership: `tests/core/test_scene_router.gd` changed but wasn't in design.md's approved cross-lane list. It's documented in `docs/lanes/world.md` and is a mechanical consequence of the 48×28 map. Flag it in the PR and add it to design.md. `docs/visual-direction.md` edit describes the world lane's tileset (reasonable; art owns the doc).
- Conventions, security, ADRs 0002–0004: no issue. Hand-verified pinned cells, gate, loop corners, bench, porch plants, sidewalk, encounter rect, 29 tiles / 464 px PNG, the world.md camera-limit figures.

## Coverage gaps
- A valid Node2D target detached from the tree.
- Two helpers focused at once (zoom restore order).
- `go_to` rollback (no `scene_changed`) while focused.
- The player or camera freed mid-focus (`_process` release branch).
- Release when the saved follow target was freed (`_usable` fallback).
- Non-finite `Vector2` targets.
- Paused tree / `process_mode`.

## Verdict
SHIP

### Codex (codex exec -m gpt-6-sol)

## Blockers
- None.

## Non-blocking issues
- [DECISIONS.md:49](/Users/ray/dev/puppy-companion-rpg-world-m1/docs/DECISIONS.md:49) says existing maps are unchanged, but both map files change in this diff. The handoff’s file list also omits [handoff.md](/Users/ray/dev/puppy-companion-rpg-world-m1/docs/features/world-m1/handoff.md:9) itself.

## Suggested tests
- After npc-m1 merges, validate its routine data against these eight waypoint names on the shipped map.
- Test a failed scene swap while camera focus is active; detaching the old world currently triggers the helper’s release.

## Verdict
SHIP

## Reasoning
The implementation matches the approved design, and the new tests exercise map reachability, interactions, door travel, and camera behavior through real scenes. I reran the suite (453 passed, 0 failed) and boot smoke (exit 0, no errors); I found no ship blocking security, data handling, or rendering issue.

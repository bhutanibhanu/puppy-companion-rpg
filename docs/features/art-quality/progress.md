# art-quality: progress

Design: `docs/features/art-quality/design.md`. Branch `feat/art-quality`, worktree `../puppy-companion-rpg-art-quality`, base `main` `9ffe1c5`.
Rules for every task: check `pwd` and the branch before writing; every Godot run goes through
`/Users/ray/dev/puppy-companion-coordination/heavy-lease.sh art-quality:<what> -- perl -e 'alarm 120; exec @ARGV' ...`; guard-check before
each task; one verified commit per task; the bounded suite (the five groups) before a commit that changes code, sheets or tests, plus the boot
smoke when a scene or boot path changes; captures follow `docs/workflow/seeing-the-game.md` (movie mode, real window, a new folder per
attempt, `frame_check` OK, frames looked at, never frames 0–20). Scratch lives in `~/dev/puppy-companion-art-work/art-quality/`; anything Phase B
needs (generators, source frames, probes as `.txt` templates) is committed under `docs/features/art-quality/`.

Gates: **G1 PLAN_READY** (this file) → coordination plan answer → Phase A → **G2 SAMPLE_READY** → coordination sample answer → Phase B
(Sonnet high) → QA → `/ship`.

**R9c (2026-12-08): plan approved for Phase A T1–T7 only**, with the binding clarifications in design §0 (conditions 1–7). The per-task
notes marked "R9c" below apply them. No cast-wide rollout before the sample answer.

## Phase A (Opus high): diagnosis, rendering fix, sample

### T1. Separate rendering causes from source-art causes, with "before" captures — [x] (findings.md; capture before5)
- **Do:** (a) A capture probe (from `capture_probe.gd`; it calls `change_scene_to_file` on the main scene so Main runs in MENU mode) that
  drives title → New Game → character screen (`male_light`, default colours) → puppy screen (Beagle, tricolor) → the first meeting → the
  house → the neighborhood with real `InputEventAction` / `action_press` input, walking each direction and stopping in each facing,
  indoors and outdoors. (b) A probe log per frame: camera zoom, the player's and puppy's `Visual` global positions (whole pixels?), every
  layer sprite's `texture_filter` (inherited Nearest), the root viewport's stretch settings and size. (c) The owner screenshots checked for
  block uniformity (each art pixel a uniform N×N block, N = 6 outdoors, 12 indoors). (d) The creation preview's picture rect against its
  frame's content rect, measured in the running menu (the crop of 11.02.09). (e) The edge-contrast table (`tools/edges.py`) for every human
  and dog walk/idle sheet on the five surfaces.
- **R9c 2, 3:** each item ends "confirmed", "qualified" or "not confirmed"; the four causes (coarse source art, preview clipping, animation
  cadence, actual image blur) are kept apart. The probe logs the actual viewport size, zoom and stretch settings; the motion run is captured at
  60 fps with logged times (R9c 4). The menu path parks no routine and replaces no production UI.
- **Accept:** `docs/features/art-quality/findings.md` with each claim tied to a measurement or a capture path; the "before" capture folders
  pass `frame_check` and the frames used were looked at; the preview crop is reproduced with numbers (px past the frame) or, if not
  reproduced, that is stated; the rendering checks list pass/fail per item. Commit: findings + a small set of before frames
  (`captures/before/`) + the committed tools (`tools/`).
- **Tests:** none new (evidence task); the suite is untouched.

### T2. Fix the creation-preview framing (rendering fault) — [x] (D-200; `tests/art/test_preview_framing.gd`; capture `captures/t2/`, real menus, frame_check OK)
- **Do:** `scripts/menus/preview.gd` (opening, listed change): place the stage at the centre of the frame's content area (or keep the
  holder full-rect and offset by the stylebox margins) so the 4× character and dog are fully inside the frame, feet on the same baseline as
  today. No API change. `docs/lanes/art.md` and `docs/lanes/opening.md`-style note in the art notes listing the change for opening.
- **R9c 2:** only the stage origin changes; no other opening/menu change. Baseline, tints, appearance selection and fallback preserved.
- **Accept:** for all four presets and all six furs the picture's rect (from the Visual's layer sprites, global) lies inside the frame's
  content rect with at least 0 px margin; measured as the ACTUAL non-transparent pixel extents of every frame of the animated
  idle (every preset, every fur) against the LAID-OUT panel content rect (R9c 2); a capture of the real character and puppy screens shows the whole figure (hair and both hands).
- **Tests:** new `tests/art/test_preview_framing.gd` (every preset and fur, plus the swatch fallback still inside); `tests/opening/` groups
  pass unchanged.

### T3. Publish the pose and prop proposal for home-actions — [x] (`docs/lanes/art.md` "For home-actions"; awaiting L4)
- **Do:** `docs/lanes/art.md` section "For home-actions (art-quality proposal, 2026-12-08)" with design §6's finite set: per pose the
  facings, frame count, timing, sheet name, the state that would show it, which already exists; per prop the states and both delivery forms
  (atlas piece + standalone PNG). Status line: "proposal, awaiting L4's agreement; final sheet format published after it".
- **R9c 6:** name the drawing owner (L3) and the display owner (L4) per item; propose names, facings, timing, anchors (foot, collar, bowl,
  hand), completion/loop/hold behaviour and the minimal request/release path; state that no pose is enabled for every preset until all its
  layers exist, that L3 never changes `step_time` (L4 owns choreography speed, restore, cancel) and that PoseCue/state stay gameplay-owned.
- **Accept:** the section exists, every pose and prop has an owner (L3 draws, L4 shows), nothing in it requires an `assets/` edit by L4;
  status file names it for the coordinator to relay.
- **Tests:** none (doc).

### T4. The walk cycle rule and per-frame holds in `visual.gd` — [x] (D-201; also the scene-change signal-order fix found in T1: the walk stops only when the mover is not moving)
- **Do:** replace `FRAMES_PER_STEP` with "one walk cycle spans two steps" (`frame_s = 2 * step_time / frame_count`, read at each
  `step_started` as now); allow `frame_times[pose]` to be an Array of per-frame seconds; header comment and `docs/visual-direction.md` §3 updated.
  D-201 row (`planned (art-quality)`).
- **R9c 4, 5:** this changes the timing of EVERY six-frame dog walk (all breeds, both furs, Cooper, the fallback): documented in D-201 and
  `visual-direction.md`, and Cooper and an untouched breed are checked in the T7 motion captures. Holds: finite positive values only; an empty
  or malformed array falls back to the default seconds; a large `dt` advances deterministically (bounded loop); no zero-duration loop.
  `set_pose`/`clear_pose`/hop/peek unchanged. Mover and gameplay speed untouched.
- **Accept:** a 4-frame sheet's cadence is exactly today's (`step_time / 2`); 8 frames → `step_time / 4`; 6 frames → `step_time / 3`; Emma
  (0.30 s) scales; chained steps keep the cycle; per-frame holds advance correctly and a plain float still works.
- **Tests:** `tests/art/test_visual.gd` (existing cadence tests kept for 4 frames; new: 6, 8 frames, per-frame holds, a chained step with
  8 frames), `test_npc_visual.gd` cadence tests still pass; groups 1–5 pass.

### T5. Human sample: `male_light` to the standard — [x] (D-202; humans.py; side views now face the way they walk, findings §5)
- **Built:** groups 1–5 name-verified 2897/0 on the branch merged with main 37a3805 (camera-fix), boot smoke 0 ERROR. Doc image folders
  `captures/`, `sample/`, `source/` carry an empty `.gdignore` (the day-flow precedent), so Godot generates no `.import` files for them.
- **Do:** a committed generator (`docs/features/art-quality/tools/humans.py`) that reads the cyanowl CC0 source frames (the needed source
  files copied to `docs/features/art-quality/source/cyanowl/`, credited) and writes the five `player_male_light_*_{walk,idle}.png` layers:
  re-fit 34 → 32 px at the neck and shin, the 8-frame walk (down and up from the 8-frame cycles, sides from the smooth side strip, right =
  mirrored left), the 4-frame idle (breath, blink), the selective dark outline, the face rules. Tinted layers stay grey ramps. Composite
  check against the default colours. `CREDITS.md`, `assets/credits/credits.txt` changes line for the player. D-202 row.
- **R9c 1, 5, 7:** all five layers regenerated together (same frame counts, anchors, sizes, one clock; tint ramps correct; no limb mismatch);
  keep skin, hair and clothing identity and palette warmth; contrast numbers are aids, judged with the enlarged frames; generator and
  source path-independent (repo-relative), excluded from exports by the existing policy; CC0 notice kept.
- **Accept:** walk 128×128 and idle 64×128 per layer; feet on the bottom row in every frame; right row mirrors left; edge-contrast rule met
  on all five surfaces for the composite with each of the 6 clothing palette colours; looked at enlarged in all four facings (enlargement
  committed under `sample/`); the other presets, Emma and Mrs. Wilson unchanged (their tests pass).
- **Tests:** `test_player_visual.gd` (sizes from each sheet's own frame count; the composite test against the new baked reference in
  `tests/fixtures/art/`), new `tests/art/test_sprite_standard.gd` (outline, contrast, walk frames differ, blink frame, feet line) for the
  sample sheets; groups 1–5 pass; boot smoke 0 ERROR.

### T6. Puppy sample: Beagle to the standard (walk, idle) — [x] (D-203; dogs.py; sample/dog_beagle_*)
- **Do:** a committed generator (`tools/dogs.py`, from the art-completion body plan of the Beagle, copied and credited as project art) that
  redraws `beagle_tricolor` and `beagle_lemon` walk (6, diagonal leg pairs, 1 px bob, ear and tail follow-through) and idle (8, breath, tail
  beat, blink) in four facings, keeping the Beagle mask identity (long hanging ears, small square muzzle, upright white-tipped tail), the
  cream regions and the two furs sharing one region map. The other four poses are unchanged in Phase A. D-203 row.
- **R9c 1, 7:** keep cream markings and the breed silhouette; the Beagle is a representative chosen sample; credits stay accurate.
- **Accept:** `test_breed_sheets.gd` unchanged thresholds pass (masks shared, silhouettes differ from Corgi, Retriever, Cooper); the up row
  shows ears, saddle, tail tip and moving legs; edge-contrast rule met; enlargements committed under `sample/`.
- **Tests:** `test_breed_sheets.gd`, `test_dog_visual.gd`, `test_dog_peek.gd` (the peek still clears ≥ 0.70 beside every person),
  `test_sprite_standard.gd` extended to the Beagle; groups 1–5 pass.

### T7. Sample captures, standard, owner preview → SAMPLE_READY — [x] (standard.md, sample-preview.html, captures/{after,after-corgi,ba,motion}; two timing fixes, D-201)
- **Built (2026-12-09):** final runs on f43833e: `after5` (Beagle, the T1 timeline, events identical frame for frame,
  player position and camera centre equal in every frame) and `after6-corgi` (`--aq-rights=1`), 60 fps, `frame_check: OK`, frames
  looked at. Found while measuring: the walk cycle drifted against the steps (fixed: phase lock, b2414cf), and Cooper repeated one
  diagonal pair (fixed: STEP_MEMORY_S, f43833e); findings §6. Not feasible in movie mode: a production-window or fullscreen
  capture (OQ-D131, carried to final acceptance). All 14 sample sheets regenerate pixel-identical from `humans.py` and `dogs.py`.
- **Do:** run T1's probe timeline on the sample (after), compose before/after side by side per scene (house 2×, neighborhood 1×), facing and
  state (standing, walking) as native 480×270 logical frames, a 3× "1440×810 pixel-scale illustration" and 6× "pixel-scale illustration"
  detail crops (not window or fullscreen captures, R9c 3), plus a production-window view where feasible; 60 fps motion sequences with
  logged times (contacts, turns, stops, chained steps, idle breath and blink; Cooper and an untouched breed under the new dog cadence, R9c 4); the creation screens
  after the T2 fix; flipbooks of each sheet at the true cadence. Write `standard.md` (complete: palette, outline, silhouette, face, direction,
  frame counts and timings, the generator commands, the checks, the cast list for Phase B with per-character notes), `sample-preview.html`
  (self-contained, relative images, JS flipbook, a "delegated sample approval vs owner taste sign-off" note, OQ-D130), DECISIONS / OPEN_QUESTIONS
  rows. Status file and `state.json` updated.
- **Accept:** every capture folder used passes `frame_check`; the frames used were looked at (no black, stale or menu frames passed as
  gameplay); both actors, all four facings, standing and walking, indoors and outdoors, before and after; the page opens from the repo
  path with every image present (checked by a link check script); suite groups 1–5 pass; boot smoke 0 ERROR.
- **R9c 7 deliverables at the stop:** exact head and tree, paths to the real before/after frames and motion sequences, the standard, the
  generated sheets, the reproducible commands, the owner preview page; no claim of approved rendering or taste.
- **Stop:** `END_STATE: NEEDS_DECISION SAMPLE_READY <head sha>`.

## Phase B (Sonnet high, after the sample answer; refined from that answer before it starts)

### T8. Players: the other three presets — [ ]
- Generator over `male_dark`, `female_light`, `female_dark` (shoulder-length female hair from the package's cut, 05 §4.3); same checks as T5
  for every preset × 6 clothing colours. Tests: `test_player_visual.gd`, `test_sprite_standard.gd` for every preset.

### T9. NPCs: Emma, Mrs. Wilson, the grey placeholder — [ ]
- Same rules; Mrs. Wilson's grey hair and grey top get the outline and a value split so she reads on grass and road (the worst case
  measured in T1). Tests: `test_npc_visual.gd`, `test_sprite_standard.gd`.

### T10. Dogs: every breed and fur, every pose; Cooper — [ ]
- Retriever (keep the G3-approved design and the rear sleep loaf), Corgi, Beagle (happy, sit, sleep, uneasy), Cooper (adult proportions,
  `z_index` untouched) to the dog standard; fallback stays the labelled placeholder. Tests: `test_breed_sheets.gd`,
  `test_retriever_sheets.gd`, `test_dog_visual.gd`, `test_dog_peek.gd`, `test_sprite_standard.gd` for every sheet.

### T11. The agreed L4 poses and prop states; final sheet format — [ ]
- Only the set agreed with home-actions (T3 + the coordinator's relay). Sheets, `sheets.json` / `players.json` pose keys, the prop
  pictures (atlas pieces and standalone PNGs); the final format published in `docs/lanes/art.md` and `visual-direction.md`. D-204 row.
  Tests: sheet contract per pose, props test.

### T12. Credits and docs — [ ]
- `CREDITS.md`, `credits.txt` (true changes line for every derivative), `visual-direction.md`, `docs/lanes/art.md` "art-quality as built",
  DECISIONS (D-200..D-204 planned), OPEN_QUESTIONS. Tests: `test_credits_panel.gd`, `test_assets_credits.gd`.

### T13. Cast-wide captures and checks — [ ]
- The four presets, Emma, Mrs. Wilson, every breed and fur and Cooper beside the player on the five surfaces; silhouette comparison;
  standing and walking in four facings in the running game; frame_check; the preview page extended (cast section). Fresh-clone import,
  boot smoke and an export run (mvp-plan §9 art row).

### T14. Verify + QA + ship — [ ]
- handoff.md; Sonnet verifier and Codex in parallel (one initial whole-lane review), at most two fix rounds; DEV_STATUS; merge origin/main
  and re-run the checks; `/ship` opens the PR; `END_STATE: PR_OPENED`.

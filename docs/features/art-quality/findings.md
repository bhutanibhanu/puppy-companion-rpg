# art-quality T1 findings: rendering causes versus source-art causes (2026-12-08)

Base: `feat/art-quality` = `main` 9ffe1c5 art (no art changed yet). Each claim ends **confirmed**, **qualified** or **not confirmed**
(R9c condition 2). The four causes are kept apart: actual image blur, preview clipping, animation cadence, coarse source art.

## How it was measured

- **Normal-menu-path capture** `aq_capture_probe.gd` (in `tools/`; the template recipe of `docs/workflow/seeing-the-game.md`): Main loaded with
  `change_scene_to_file`, so it is the current scene and starts in MENU mode. Real input only: Enter on the title, the character screen
  (`male_light`, default colours, held 2 s), the puppy screen (Right ×2 = Beagle, Tricolor, held 2 s), the house intro, the first meeting
  (E on the puppy, first choice), breakfast (the bowl), the leash (the hook), a walk square in the house, the front door, a walk square
  outdoors. Routines run (Emma, Mrs. Wilson and Cooper are in the street frames); no UI replaced; nothing written to game state by the probe.
  Movie mode, real window, `--fixed-fps 60 --max-fps 60`, 2612 frames (43.5 s). Attempts 1–4 were probe bugs (phase logic, a held puppy,
  walker overshoot, menu keys): fixed in the probe and rerun into new folders; attempt 5 is the evidence (`frame_check: OK`, frames looked at).
- Per-frame log (`captures/before/log.jsonl.gz`): window, root and visible size, stretch mode/aspect/scale, default filter, snap flags,
  camera zoom and centre, each actor's cell, facing, moving, step time, Visual pose/row/col/frame count, layer filters and the screen-space
  sprite origin. Preview log (`preview.jsonl`): the creation picture's non-transparent pixel extents against the laid-out content rect.
- Logged capture environment (R9c condition 3): **window 1440×810, root 1440×810, visible 480×270** (movie mode skips WindowFit),
  content scale mode viewport (2), aspect expand (4), stretch integer (1), default canvas filter Nearest (0), 2D transform and vertex snap
  on; camera zoom 2 in the house, 1 in the neighborhood. Every layer sprite's `texture_filter` is 0 (inherit), so Nearest applies.

## 1. Actual image blur: **not confirmed** (the game view is crisp)

| Check | Result |
|---|---|
| Owner screenshots at the owner's display scale 6 (`crisp.py blocks`) | 11.03.34 (house, 2× zoom): 5577 colour runs, **100.0%** multiples of 12; 11.06.52 (street): 15533 runs, **100.0%** multiples of 6; 11.02.09 (creation): 4184 runs, 100.0% multiples of 6. A blurred or fractional scale would break this |
| Rendered sprites against their sheets (`crisp.py frame`) | Puppy outdoors (zoom 1): **138/138 opaque pixels identical** to the sheet frame. Player outdoors: 98% within 3/255 (the tints' rounding; 4 px differ where the leash line crosses). Player indoors (zoom 2, each art pixel a 2×2 block): **1184/1184 within 1/255**. Puppy indoors: 95% exact, the rest one idle frame of offset between log and movie frame. No intermediate colours |
| Import flags | All 92 character and dog `.import` files: lossless, no mipmaps, no size limit |
| Node filters | No node in `scripts/`, `scenes/`, `assets/` sets `texture_filter` |

Sprite origins are whole pixels when standing; during tweened steps the logical position is fractional and the engine's 2D snap places
it (the drawn pixels stay exact, as above).

## 2. Preview clipping: **confirmed** (a rendering fault, fixed in T2)

Measured in the running creation screens (`captures/before/preview.jsonl`, frames 141 onward):
- Character (`male_light`): content rect x 80..144, y 68..201 (the 80×145 panel minus the 8 px stylebox margins); the picture's opaque
  pixels x 92..152, y 84..204 → **8 px past the right of the content area (its right edge on the frame's outer border) and 3 px past the
  bottom**. This is the owner's 11.02.09 / 11.02.31 crop.
- Puppy (Beagle tricolor): **4 px past the right**; Retriever golden: touching the right edge.
- Cause (reading of `scripts/menus/preview.gd` checked against the numbers): the stage is placed at `SIZE.x * 0.5` and
  `SIZE.y - 8 - 8 * SCALE` in the holder's coordinates, but the holder starts at the content margin, so the picture's centre is 8 px right
  of the content centre (112 → 120) and the feet 3 px below the content bottom.

## 3. Animation cadence: **confirmed**, plus a new motion bug

| Finding | Evidence (`cadence.py`, the log) | Verdict |
|---|---|---|
| **Outdoors the player glides in the standing pose.** After the house → street scene change, every chained step shows the idle picture: **130 of 166 moving frames outdoors are `idle`** (indoors 225/225 are `walk`). Strip `captures/before/strip_out_right_4x.png` shows the same stance sliding right | Cause (code reading, consistent with the log): `Visual` stops the walk in its `step_finished` handler. After a scene change the Visual rebinds in `_enter_tree` and is now connected AFTER the player controller, whose `step_finished` handler starts the next step first, so the Visual sees "step started while walking" (kept) and then its own `step_finished` (stop). Indoors its connection comes first, so it works | **confirmed** (art-owned `visual.gd`; T4 fixes it) |
| Dog walk cycle does not line up with steps: 6 frames at 2 frames per step, so the frame at each step start runs 0, 2, 4, 0… (a cycle spans 3 steps) | puppy, every walk segment | confirmed |
| Human walk shows 4 frames per 2 steps (contacts 0 and 2 at step starts indoors) | player indoors | confirmed (works as designed) |
| Human idle: the picture flips every **0.5 s** between the stand and a copy with one waist row removed (head, arms and torso jump 1 px; at 2× indoors that is 2 screen px per half second) | player stand segments, holds 0.5 s; the package's MODIFICATIONS.md "Synthesised, not original art" | confirmed |
| Dog idle: 8 frames at 0.2 s | puppy stand segments | confirmed (fine) |

## 4. Coarse source art: **confirmed, qualified per character**

Edge contrast against the game's surfaces (`captures/before/contrast_before.md`, colours sampled from the logical movie frames; an
engineering aid, R9c condition 1). Median ratio / share of edge pixels under 1.5:1:

| Sheet | honey wood | rug | grass | sidewalk | road |
|---|---|---|---|---|---|
| player male_light | 3.31 / **24%** | 3.39 / **24%** | 4.67 / **26%** | 7.11 / 2% | 4.06 / **26%** |
| player female_light | 2.41 / **17%** | 2.35 / **17%** | 1.71 / **19%** | 1.70 / **35%** | 1.96 / **19%** |
| player male_dark, female_dark | 5.1–5.3 / 0% | 5.2–5.4 / 0% | 7.2–7.4 / 0% | 11 / 0% | 6.3–6.5 / 0% |
| Emma | 2.95 / **17%** | 3.03 / **17%** | 4.17 / **19%** | 6.35 / 2% | 3.63 / **19%** |
| Mrs. Wilson | 1.74 / **17%** | 1.70 / **17%** | 1.23 / **52%** | 1.70 / **35%** | 1.42 / **51%** |
| every dog sheet (dark ink outline) | 4.96 / 0–5% | 5.08 / 0–2% | 7.00 / 0–2% | 10.67 / 0–4% | 6.10 / 0–2% |

- **Humans have no dark outline (qualified):** the cyanowl figures are edged in a darker tone of the material. On the light-skinned
  presets, Emma, the blonde `female_light` and above all the grey-haired, grey-topped Mrs. Wilson, that edge sits close to the floor,
  grass, paving and road, so the silhouette softens into the ground (half of Mrs. Wilson's edge on grass and road is under 1.5:1). The
  dark-skinned presets already separate well. The dogs' dark ink outline separates everywhere. This is the most likely reason the owner
  read the people as "blurry" while the pixels are exact.
- **The figures were squashed to fit (confirmed from the record):** the package fit removed 2 evenly spaced rows from 34 px source figures
  and columns from wide hair (`package/MODIFICATIONS.md`, `fit_report.json`): uneven torsos and legs, hair touching both frame edges
  (8× views of the composited sheet).
- **Half the walk is missing (confirmed from the record):** the cyanowl source has 8-frame walks (down, up) and an 8-frame smooth side
  walk; the shipped sheets keep 4 (every second frame). Strip `captures/before/strip_house_down_4x.png`: the legs barely change.
- **Faces (qualified, by eye at 8×):** humans have large 2×3 eyes and no mouth or blink; dogs 1 px eyes, no blink; the back views (up row)
  of humans and dogs carry little shape (the Beagle's up row is a rounded blob with no visible legs).
- **Dog walks (confirmed by eye at 8×):** the legs move about 1 px between frames; no body bob or ear follow-through.

## Conclusions for the plan

1. The game view is not blurred: nearest, integer, exact pixels. Nothing to fix in the display path.
2. Fix the creation preview framing (T2).
3. Fix the outdoor walk-pose bug and tie walk cycles to strides (T4, art-owned `visual.gd`), with a test that connects a listener before
   the Visual and starts the next step inside `step_finished` (the real order after a scene change).
4. Improve the source art (T5, T6): the outline matters most for the light presets, Emma and Mrs. Wilson; the re-fit, 8-frame walk,
   a real idle (breath and blink) and readable faces and back views matter for everyone.

## 5. Found while building the sample (T5): the human side views face backwards — **confirmed**

cyanowl's side figure faces right: the eye and the nose bump sit in the front half of the head, and in the smooth
side strip the fists swing ahead on the right. The package fit took the four right-facing side frames as the "left"
row and mirrored them into the "right" row. So in the shipped sheets a person walking left faces right, and the
reverse. Measured on the eye pixels of each walk sheet's side rows (frame 0, top 16 rows). The left row's eye is in
the right half (x 7–10 of 16) for `female_light`, Emma and Mrs. Wilson. The dark presets use other eye colours and
come from the same pipeline. The before capture shows it too: `captures/before/strip_out_right_4x.png` walks right
with the face on the left. The sample `male_light` now has the right row facing right and the left row as its mirror
(`tests/art/test_sprite_standard.gd` checks the eye side). The other presets and the NPCs keep the swap until
Phase B, which applies the same rule.

## 6. Found while capturing the sample (T7): the walk cycle drifted against the steps — **confirmed, fixed**

The T7 "after" log (`captures/after/log.jsonl.gz`, `tools/cadence.py`) showed the walk frame at each step start running
0, 4, 0, 5, 1, 6, 2 for the 8-frame player walk and 0, 3, 0, 4, 1 for the 6-frame dog walk, instead of 0, 4, 0, 4 and
0, 3, 0, 3. Cause (the same log): a chained 0.15 s step lasts 10 rendered frames at 60 fps (cell changes every 10 frames),
because the next step starts one frame after the last finishes; the T4 cycle was timed from `step_time` only, so it ran
ahead by about one frame every two steps and the foot contacts slid off the step starts. Fix (`visual.gd`, D-201 "phase
lock"): every chained step restarts the frame clock at its half of the cycle. Tests: `tests/art/test_visual.gd`
`test_the_walk_cycle_is_phase_locked_to_each_step_start_when_real_steps_run_long` and
`test_a_step_started_inside_step_finished_also_locks_the_phase` (both fail on the T4 code). The final "after" captures
are taken with the lock.

Also found in the same log: **Cooper repeated one diagonal pair** — confirmed, fixed. Trailing Emma he takes a 0.15 s step
every ~0.32 s (19 rendered frames), so each step was a new walk and restarted at frame 0: frames 0–3, the stand, frames 0–3
again, the other pair never shown (true before T4 as well). A walk that resumes within 0.4 s of a stop now counts on to the
other half of the cycle (`STEP_MEMORY_S`, D-201); the stand still shows during his pauses, because he really stands still
then. Test: `test_a_walk_that_resumes_after_a_short_pause_uses_the_other_foot`.

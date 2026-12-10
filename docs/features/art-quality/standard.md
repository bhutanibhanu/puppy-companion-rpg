# The art-quality standard (sample: `male_light` and the Beagle), 2026-12-09

Status: **proposed with the sample (SAMPLE_READY), not approved.** The coordination reviewer's answer would be a delegated
sample approval. The owner's own taste sign-off is a separate decision (OQ-D130). Phase B applies this standard to the whole
cast only after that answer, and refines it from the answer first. Decisions: D-200 (rendering), D-201 (walk timing),
D-202 (humans), D-203 (dogs). Evidence and the owner preview: `sample-preview.html`, `findings.md`.

## 1. What stays (contracts and owner reservations)

- Frame sizes: humans **16×32** (feet on the frame's bottom row), dogs **16×16** (feet on row 13, the outline row under the
  paws). Rows **down, left, right, up**. **The right row is the exact horizontal mirror of the left row.** One transparent
  lossless PNG per actor, pose and layer, frames left to right, no gutters. 480×270 base, integer scaling, Nearest
  (spec 05 §2). A sprite-size change or a major style change is an owner decision: stop and ask.
- Identity: the cyanowl figures' skin, hair and clothing; the palette's warmth (spec 05 §1.4); the dogs' cream markings, breed
  silhouettes (spec 05 §4.1) and the owner-approved Retriever (G3, including its rear sleep loaf). Both furs of a breed are
  one drawing (one letter map or mask) in two colour sets.
- Player layers: body, bottom (tinted), shoes, top (tinted), hair. All five layers of a pose have the same width, frame
  count and anchors, and they are always regenerated together. Tinted layers stay grey or blue ramps (the game multiplies
  them by `top_color` and `bottom_color`).
- Mover speed and `step_time` are gameplay's. Art never changes them.

## 2. Palette and outline

- **Humans, selective outline (A-130, reversible):** every pixel on the figure's outer edge (a transparent 4-neighbour)
  takes its material's outline colour. No pixel is added, so the footprint stays the same. Colours (`humans.py` `OUTLINE`):
  skin `#60382e`, hair the hair's darkest (male red `#481a1c`), jeans `#2c2b4a` and hoodie `#464442` (dark enough that
  every palette tint stays dark), shoes `#241c17`. An outline is never lighter than its material. Inner lines stay as
  the source draws them.
- **Dogs:** the existing ink family (`O #3a1c22`, eyes `E #1e1218`, nose `N #0e080c`, tongue `P #d8796a`). Every part
  drawn on top (legs, tail) is outlined where it meets transparency. In the front and back views the underbody between
  the legs ends in ink. In the side view the white belly band stays as drawn (the breed's marking, and the leg-height
  check in `test_breed_sheets.gd` measures the gap under it).
- Materials keep at most three shades plus the outline, lit from the upper left. Far legs (side view) are one shade
  darker than near legs (`X` for white, `t` for tan).

## 3. Silhouette and proportions

- Humans are fitted from cyanowl's 34-row figures by removing **one neck row and one shin row**, not rows through the torso.
- Dogs keep their breed's body plan: the Beagle has long hanging ears, a small square muzzle, a compact body on medium legs
  and an upright white-tipped tail.
- Breeds stay apart in a same-colour silhouette comparison: frame 0 of idle and walk differs by at least 8% of the frame on
  every row between every pair of breeds and Cooper (the Beagle sample: at least 12%). Leg rows rank Corgi < Beagle ≤ Cooper.

## 4. Faces and expression

- Humans (down): cyanowl's large warm eyes with their catch-light, kept. The **blink** closes the eyes to a 1 px line for
  one short frame. Side: one eye in the **front** half of the head, facing the way the figure walks (every pre-sample human
  sheet had the side rows swapped, findings §5). Up: hair shape, no eyes.
- Dogs (down): two eyes, each with a 1 px warm catch-light (`B`) beside it, the dark nose, the white muzzle. Side: the eye
  with its catch-light, the nose tip at the front. The **blink** turns each eye into the lid colour (`t`) for one frame.
  Up: both ears, the back marking, the tail with the breed's tip, and visible legs.

## 5. Direction

All four facings are views of the same figure: the same height, feet line and proportions. The up view carries as much
shape as the down view. For the Beagle that means both ears hanging clear of the body, the saddle, the tail held up as a
thin ringed stalk with its white tip, and two hind legs with white socks. A side view's nose or eye is on the side it
walks toward (tested).

## 6. Motion: frame counts and timing

| Sheet | Frames | Content | Timing |
|---|---|---|---|
| Human walk | 8 | cyanowl's 8-frame cycles (down, up); the 8-frame smooth side strip (sides), dressed by body band | one cycle = two steps: `2 × step_time / 8` (0.0375 s at 0.15 s) |
| Human idle | 4 | stand, breathe (hoodie shoulders up 1 px, head and feet still), stand, blink | holds `[0.8, 0.6, 0.8, 0.12]` s (`players.json` `frame_times`) |
| Dog walk | 6 | per step: contact (legs spread), pass (the swinging diagonal pair lifted, body and head up 1 px, the ear lags 1 px), reach (the pair forward, still off the ground); front and back: alternating lifted paws | one cycle = two steps: `2 × step_time / 6` (0.05 s) |
| Dog idle | 8 | breath on frames 2, 3, 6 (side: the back line up 1 px; front and back: the chest 1 px wider), tail beat on 2 and 4, blink on 5 (none in the up view) | 0.2 s per frame (as before) |
| Dog happy, sit, sleep, uneasy | 6, 6, 12, 4 | unchanged in Phase A; Phase B redraws them to these face, palette and direction rules | as before |

**Phase lock (D-201):** the first step of a walk starts at frame 0. Every following step restarts the frame clock at its
half of the cycle (frame 0, then `frames / 2`, then 0, …) when it starts within 0.4 s (`STEP_MEMORY_S`) of the last step
finishing. A foot contact therefore lands on every step start, even though a real chained 0.15 s step lasts 10 rendered
frames at 60 fps. A follower that pauses between steps (Cooper trailing Emma) alternates its legs. After a longer pause the
walk starts on the first foot again. Hops still come only from `Body.position`.

## 7. Generators (reproducible, pure Python, repo-relative; run from anywhere, then the Godot import step)

| What | Command | Writes |
|---|---|---|
| Human sample | `python3 -I docs/features/art-quality/tools/humans.py` | `assets/characters/player_male_light_{body,bottom,shoes,top,hair}_{walk,idle}.png`, `sample/humans_report.json` |
| Beagle sample | `python3 -I docs/features/art-quality/tools/dogs.py [--view <dir>]` | `assets/dogs/beagle_{tricolor,lemon}_{walk,idle}.png` |
| Sheet views | `python3 -I docs/features/art-quality/tools/sample_sheets.py <before chars> assets/characters sample --dog beagle_tricolor <before dogs> assets/dogs` | `sample/human_*`, `sample/dog_*` (1× and 8× on honey wood) |
| Capture (60 fps, normal menu path) | `heavy-lease.sh art-quality:cap -- caffeinate -d -u perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --path . -s docs/features/art-quality/tools/aq_capture_probe.gd --write-movie <out>/f.png --fixed-fps 60 --max-fps 60 --quit-after 9000 -- --aq-out=<out> [--aq-rights=0\|1\|2]` | frames, `log.jsonl`, `events.txt`, `preview.jsonl` |
| Cadence | `python3 -I docs/features/art-quality/tools/cadence.py <capture>` | walk frame at each step start and idle holds per actor (player, puppy, Cooper) |
| Evidence | `python3 -I docs/features/art-quality/tools/sample_evidence.py <before cap> <after cap> <corgi cap>` | `captures/after*/`, `captures/ba/`, `captures/motion/` |
| Page check | `python3 -I docs/features/art-quality/tools/check_page.py` | every image and data file the preview page uses exists |

The CC0 inputs are copied in `source/cyanowl/` (README there). The dog generator draws from its own letter templates
(original project art). Every `docs/features/art-quality/{captures,sample,source}/` folder holds a `.gdignore`, and the
exports exclude `docs/*`.

## 8. Checks

- `tests/art/test_sprite_standard.gd`: human sizes (8 walk, 4 idle per layer), feet on the bottom row, the right row is the
  mirror of the left, side rows face their walk, every walk frame differs from the next, the breath moves only the
  shoulders and chest, the blink only the face. Beagle: sizes, side rows face their walk, legs move in every facing, the
  bob on the pass frames, the breath keeps the legs still, the blink changes only the head. The edge-contrast aid for both.
- **Edge-contrast aid (R9c 1: an engineering aid reviewed with the enlarged frames, not an aesthetic rule):** at most 5% of
  outer-edge pixels under 1.5:1 and a median of at least 3:1 against each walkable surface (honey wood, dark honey wood,
  rug, grass, sidewalk, path, road), for every clothing colour. Sample results: humans 0% and medians of at least 3.88:1;
  Beagle at most 4.7% (sidewalk) and medians of at least 4.14:1.
- `tests/art/test_breed_sheets.gd` (unchanged thresholds), `test_player_visual.gd` (sizes from each sheet, the composite
  against `tests/fixtures/art/`), `test_visual.gd` (cycle rule, holds, phase lock, step memory), `test_dog_visual.gd`,
  `test_dog_peek.gd`, `test_preview_framing.gd`.
- Running-game evidence for every redrawn actor: the probe path at 60 fps (both actors, four facings, standing and walking,
  house 2× and street 1×), `frame_check` OK, frames looked at, before/after at identical framing. Passing tests never stand
  in for that look.

## 9. Cast list for Phase B (after the sample answer)

| Actor | Sheets | Notes |
|---|---|---|
| Player `male_dark` | 5 layers × walk, idle | cyanowl body tone 2, dark short hair; already separates well (0% low-contrast edges before), so the outline matters less than the walk, idle and side fix |
| Player `female_light` | 5 layers × walk, idle | blond shoulder-length hair (spec 05 §4.3); the weakest preset before (17–35% low-contrast edges): the hair needs its darkest shade as outline |
| Player `female_dark` | 5 layers × walk, idle | black shoulder-length hair |
| Emma | walk, idle (+ any pose L4 needs) | her 0.30 s steps: the walk is `0.075 s` per frame at 8 frames; keep her look |
| Mrs. Wilson | walk, idle | grey hair and grey top: before, half her edge pixels on grass and road were under 1.5:1. Outline plus a value split |
| Grey NPC placeholder | walk, idle | stays a labelled placeholder; side swap fixed |
| Retriever (golden, cream) | all six poses | keep the G3-approved design and the rear sleep loaf; legs, bob, back view and idle to §6 |
| Corgi (red, tricolor) | all six poses | long low body, short legs (leg rows stay below the Beagle's) |
| Beagle (tricolor, lemon) | happy, sit, sleep, uneasy | walk and idle are the sample |
| Cooper | all six poses | adult proportions, `z_index` untouched; he already alternates legs (phase lock) |
| Fallback | none | stays the labelled Frakassets placeholder |
| L4 poses and props | per the agreed set | only what home-actions agrees (`docs/lanes/art.md` "For home-actions", D-204) |

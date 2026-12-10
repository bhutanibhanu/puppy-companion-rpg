# art-quality: character and animation quality (spec 11 lane 3)

Plan alignment: mvp-plan @ 9ffe1c5 · serves AC-2, AC-6, AC-12 (owner authority for this polish lane: spec 11 §3 and lane 3) · beats 1–5 (creation, home, neighborhood, Emma & Cooper, Mrs. Wilson, homecoming) · pending: none (sprite sizes and any major style change stay owner-reserved, spec 05 §2.5, spec 11)

**Status:** Gate 1 (PLAN_READY), written 2026-12-08 by the headless art-quality worker (claude-opus-5-5, effort high). **R-plan answer
(R9c, 2026-12-08 ~14:25): approved for Phase A T1–T7 only**, with seven binding clarifications recorded in §0 below; Phase B stays gated
by the separate sample answer. Lane: art. Lane: art. Branch `feat/art-quality`, worktree
`../puppy-companion-rpg-art-quality`, branched from `main` `9ffe1c5`. Reserved ids: D-200..D-209, A-130..A-134, OQ-D130..OQ-D134,
OQ-G71..OQ-G73.

Read for this design: CLAUDE.md; spec 11 (all); R8 request and reply (conditions 1, 2, 5, 8); the polish code map; specs 05 (all), 06,
07, 08, 09, 10; mvp-plan §0, §6, §9, §10, §11; lanes.md §3, §4, §6; GAME_DESIGN §17; `docs/lanes/art.md` (all); `docs/visual-direction.md`;
`docs/workflow/seeing-the-game.md`; `assets/actors/visual.gd`, `dog_visual.gd`, `player_visual.gd`, `npc_visual.gd`; `scripts/menus/preview.gd`;
the art package's `MODIFICATIONS.md` and fit report; the cyanowl source sheets; the owner's screenshots 11.02.09, 11.02.31, 11.03.34,
11.05.58, 11.06.52.

## 0. R9c binding clarifications (coordination reviewer, plan approval; they override anything below that disagrees)

Source: `/Users/ray/dev/puppy-companion-coordination/reply-coord-R9c-plan-art-quality-1425.json` (approve, plan head 060dcac).

1. **Outline and judgement.** The selective darker human outline is an acceptable *reversible sample refinement* within the existing
   direction; not a wholesale style change and not a claim that the owner approves the result. The sample is judged on recognisable,
   appealing characters and clear, fluid motion in the running game (four facings, indoors/outdoors, standing/walking). Contrast
   thresholds, more frames, nearest filtering and passing tests are **engineering aids reviewed alongside the sample, not an aesthetic rule
   and not a substitute for visible improvement**; light highlights are not all to become dark ink. Keep skin, hair and clothing identity,
   palette warmth, cream markings, breed silhouettes and the approved Retriever. Size or major style change → stop for the owner.
2. **T1 confirms or qualifies every hypothesis before a causal conclusion.** It distinguishes coarse source art, preview clipping,
   animation cadence and actual image blur. §2 below is a set of hypotheses until T1's findings. The preview crop is reproduced and
   measured before its targeted fix; the fix's test measures the **actual non-transparent pixel extents** for every preset, every animated
   idle frame and every fur against the **laid-out panel content rect** (not a nominal frame bound), and keeps the baseline, tints,
   appearance selection and fallback. No other opening/menu change is approved.
3. **Display and evidence labels.** A 3× enlargement of a 480×270 movie frame is a *1440×810 pixel-scale illustration*, not "the default
   window" (WindowFit picks a larger window on this Mac, and is skipped in movie mode). A 6× enlargement is a *pixel-scale illustration*,
   not a fullscreen capture (the owner's recording shows an expanded picture of about 480×301 at 6×; exact engine values are the camera
   lane's to measure). Every capture logs the actual viewport size, zoom and stretch settings; before and after use identical framing,
   palette, scale and movement. Deliver native-size logical views, enlarged details, and a production-window view where feasible; native
   fullscreen/display coverage is carried honestly to the final acceptance pass, never claimed from an enlargement. The normal-menu-path
   sample parks no routine and replaces no production UI.
4. **Motion.** Motion is shown as running-game sequences at a measured capture rate (e.g. 60 fps with logged timings), not only contact
   sheets and the HTML flipbook; foot contacts, direction changes, stops, chained steps and idle breaths/blinks are inspected. Corrected
   risk: 0.0375 s per frame is about 26.7 animation frames per second, so a 30 fps capture does not necessarily skip frames; faster playback
   alone is not smoother animation. **T4 changes the timing of every existing six-frame dog walk** (all breeds, both furs, Cooper, the
   fallback), not only the Beagle: that global effect is documented and Cooper and the untouched breeds are checked too. L3 never changes
   mover or gameplay speed.
5. **Layer and pose consistency.** All five player layers of a pose keep matching frame counts, anchors, dimensions and one animation
   clock; tint ramps stay correct; no off-sheet sampling or limb mismatch while sample and old sheets coexist (a preset's layers are
   always regenerated together). Named tests change only for the intentional frame-count and cadence contracts; appearance-composition
   and gameplay-cadence checks stay. A baked reference fixture or generator-output test does not prove aesthetic quality. Per-frame holds:
   finite positive values only, a safe fallback for malformed or empty arrays, deterministic advancement under a large `dt`, no
   zero-duration loop. `set_pose`, `clear_pose`, hop and peek semantics stay until a listed L4 interface changes them.
6. **L4 pose/prop proposal.** Published early with both the drawing owner (L3) and the display owner (L4) named; names, facings, timing,
   foot/collar/bowl/hand anchors, completion/loop/hold behaviour and the minimal request/release path are agreed before the final format.
   `players.json` declares pose names globally, so no pose is enabled for every preset until all its layers and sheets exist (or a tested
   safe mapping exists). The run sheet does not let L3 change `step_time`; L4 owns temporary choreography speed, restoration and cancellation.
   If L4 is not ready when the cast work reaches the pose task, independent tasks continue and the dependency is checkpointed; missing
   required action art is never shipped as complete. Raw `dog_controller` PoseCue/state behaviour stays gameplay-owned.
7. **Reproducible, licensed, honest.** Generators, source frames and probes are reproducible and path-independent; CC0 notices kept;
   Frakassets-derived assets attributed with accurate modification notes; no new sourcing and no unlabeled placeholder for a selectable
   breed. Review, source and tool artifacts are excluded from runtime exports under the existing export policy; the credits panel agreement
   holds. Suite before every commit (focused checks only aid iteration), leased bounded Godot work, an import after asset changes,
   exact-method verification, boot, the art fresh-clone/export checks and independent QA before `/ship`. No claim of approved game-view
   rendering or taste before evidence and sample review. **At SAMPLE_READY:** exact head and tree, paths to real before/after frames and
   motion sequences, the written standard, the generated sheets, reproducible commands and the owner preview page.

Also from the reviewer's notes: the **Beagle is a representative sample chosen for this lane**, not established as "the owner's playtest
puppy" (an owner screenshot shows a Corgi selected on the puppy screen; the house screenshots show a Beagle). Wherever this design says
"the owner's playtest puppy", read "a representative, currently chosen breed".

## 1. Goal

Better human and puppy artwork AND walk/idle animation (silhouettes, readable faces and expressions, directional consistency, movement),
preserving the existing designs, the approved direction (spec 05) and the size contracts (16×32 humans, 16×16 dogs, rows down/left/right/up,
480×270 base, integer scaling). No enlargement, no new broad sourcing: everything derives from the licensed sources and drafts already in
hand (cyanowl CC0 humans, the project's own dog sheets, the Frakassets-derived Retriever), and every derivative is credited.

Two phases with a hard gate between them (R8 condition 5, spec 11 §3):
- **Phase A (this worker, Opus):** separate rendering causes from source-art causes with evidence, fix the rendering faults, then build
  **one representative sample** (the player preset `male_light` and the Beagle `beagle_tricolor`, a representative currently chosen breed, R9c), capture it
  in the running game and stop at **SAMPLE_READY** with a written standard, before/after captures and an owner preview page.
- **Phase B (after the sample is approved; resumed on Sonnet high from the committed checkpoint):** apply the written standard to the whole
  cast, produce the poses and prop states agreed with home-actions (L4), publish the final sheet format.

## 2. What the evidence says so far (code reading plus measurements; T1 confirms in the running game)

### 2.1 Rendering (engine path): no fault found in the game view; one fault in the creation preview

| Check | Finding | Source |
|---|---|---|
| Texture filter | Project default Nearest; no node in `scripts/`, `scenes/`, `assets/` sets `texture_filter` | `project.godot:98`, grep |
| Import flags | All 92 character and dog `.import` files: lossless (`compress/mode=0`), no mipmaps, no size limit | `assets/**/*.import` |
| Scaling | Stretch `viewport`, aspect `expand`, scale mode `integer`; 2D transform and vertex snap on | `project.godot:27-33, 100-101` |
| Indoor 2× | Camera zoom 2 (integer) in the house (PD-1); sprites draw at exactly 2×2 viewport pixels per art pixel | `data/scenes.json`, D-073 |
| Owner screenshots | The in-game pixels are sharp square blocks (6 px per art pixel outdoors, 12 indoors at the 3024×1964 fullscreen scale 6) | 11.03.34, 11.06.52 (T1 measures block uniformity) |
| **Creation preview** | **The picture is cut off on the right** (hair and hand, screenshots 11.02.09 and 11.02.31). Reading: `preview.gd` centres the 4× stage at `SIZE.x * 0.5` of the holder, but the holder sits inside the `PanelContainer`'s content margin, so the 64 px wide picture is shifted right by the margin and runs past the frame. T1 reproduces and measures it in the running menu before T2 fixes it | `scripts/menus/preview.gd:58, 113-118` |

So "blurry" in the game view is not filtering: the display path is nearest and integer. The preview crop is a real rendering fault (fixed in T2).

### 2.2 Source art: the main cause of "blurry, coarse, not expressive"

| Finding | Measured | Consequence |
|---|---|---|
| **Humans have no dark outline.** The cyanowl figures are outlined in a darker skin or cloth tone, close to the honey wood floor, sidewalk, grass and road | Share of edge pixels under 1.5:1 contrast: `male_light` 0–29% (honey wood 27%, grass 29%, road 29%), Emma up to 20%, **Mrs. Wilson 18–51%** (grass 51%, road 50%; median 1.36:1 on grass). The dogs' dark ink outline: 0–5% on the same surfaces | The silhouette dissolves into the ground: soft, "blurry" edges at 1× and 2× |
| **Figures were squashed to fit.** The source figures are 34 px tall; the package fit removed 2 evenly spaced rows between 40% and 85% of the height, and hair wider than 16 px lost columns | `package/MODIFICATIONS.md`, `adapted/humans/fit_report.json` | Uneven limb and torso shapes, a stepped hairline, hair touching both frame edges |
| **Half the walk is missing.** The source walk is 8 frames (down, up) and an 8-frame smooth side walk exists in the same CC0 pack; the fit kept every second frame (4) | `cyanowl_dl/human_sprites_0.png`, `Human_Sprites_Smooth_SideWalking_strip8_0.png` | Choppy legs; side views jump between poses |
| **The human idle is synthetic:** frame 2 is frame 1 with one waist row removed, so the whole head and torso jump 1 px every 0.5 s | `MODIFICATIONS.md` ("Synthesised, not original art"), `visual.gd` `frame_times` idle 0.5 | A twitch, not a breath; no blink, no life in the face |
| **Dog walks barely move the legs;** the back view is a blob | Enlarged Beagle and Corgi walk sheets: legs alternate by 1 px; the up row shows no legs or tail motion | Weak motion and direction reading |
| **Walk cadence is not tied to strides.** `Visual` shows 2 frames per step whatever the sheet holds, so the dogs' 6-frame walk takes 3 steps per cycle (a stride lands mid-step) | `visual.gd` `FRAMES_PER_STEP` | Foot contacts drift against the tile steps |
| Faces | Humans: 2×3 eyes, no mouth or expression change; dogs: 1 px eyes, no blink | Little expression at 1× |

**Conclusion for the plan:** the rendering path needs one fix (the preview); the quality problem is in the sheets and the animation timing,
which this lane owns.

## 3. Scope

In scope (art lane paths, lanes.md §3):
- `assets/characters/` (player layer sheets, Emma, Mrs. Wilson, the grey NPC placeholder), `assets/dogs/` (all breeds, Cooper; the fallback
  stays a labelled placeholder), `assets/actors/visual.gd`, `player_visual.gd`, `npc_visual.gd`, `dog_visual.gd` (cadence and frame holds;
  no gameplay reads added), `assets/props/` for the agreed prop states, `tests/art/`, `tests/fixtures/art/`, `CREDITS.md`,
  `assets/credits/credits.txt`, `docs/visual-direction.md`, `docs/lanes/art.md`, `docs/features/art-quality/`.
- **Listed change outside art (opening lane):** `scripts/menus/preview.gd`, only the stage origin so the 4× picture is centred inside the
  frame's content area (T2). Its test goes in `tests/art/test_preview_framing.gd` (art-owned), so `tests/opening/` is not edited.
- Sync docs (`DECISIONS.md`, `OPEN_QUESTIONS.md`, `DEV_STATUS.md`) rows in the reserved id ranges.

Out of scope: any sprite-size, frame-size, row-order, base-viewport or scaling change (owner-reserved; if one ever seems necessary the
worker stops with NEEDS_DECISION); new sourcing; choreography and action logic (L4 home-actions owns `dog_controller.gd`, dialogue and the
action runner; L3 only supplies the frames and prop pictures L4 asks for); `scripts/core/`; tiles and furniture other than the agreed
prop states; the camera (L1); NPC routes (L2); the reflection card (L5); audio.

## 4. The standard (draft; T7 publishes it complete as `docs/features/art-quality/standard.md`)

Phase B applies this without the Phase-A worker, so every rule is concrete and checked by a test or a tool where possible.

**Sizes and layout (unchanged contract):** humans 16×32, feet on the frame's bottom row; dogs 16×16; rows down, left, right, up; the right
row is the exact mirror of the left row (declared and tested, as today); transparent PNG, frames left to right, no gutters.

**Palette:**
- Outline ink: people and dogs both get a dark outline (one outline treatment, visual-direction §7). Humans darken toward the dark ink
  `#2B3038` (spec 05 palette); the dogs keep their existing `#3a1c22` / `#1e1218` ink family (so the approved Retriever and the breeds keep
  their look). A human outline pixel is the material's own colour
  darkened toward the ink (selective outline: hair outline is dark hair, skin outline is dark warm brown, cloth outline is the cloth's
  darkest shade), never a lighter tone than the material.
- Each material has at most 3 shades plus its outline (light from the upper left, spec 05 §1.4). Tinted clothing layers stay grey ramps
  so `modulate` recolouring keeps working (players.json tints); the outline pixel of a tinted layer is dark enough that every palette colour
  multiplied onto it stays at least 3:1 against honey wood.
- Fur and cream regions: each breed keeps its fur mask and its cream/white regions (blaze, chest, feet, tail tip) exactly as a region map
  shared by its two furs; a fur differs only in colour (tested, as today).

**Silhouette:**
- The outline sits on the existing outer pixels (no growth): the figure keeps its footprint, nothing gets bigger.
- Re-fit humans from the 34 px source by removing rows at the neck and the shin (not evenly through the torso), so heads, torsos and legs
  keep their proportions; hair keeps 1 px of transparency at each frame edge unless the source shape needs it.
- Edge contrast aid (R9c 1: an engineering aid reviewed alongside the sample, not an aesthetic rule), measured by `tools/edges.py` against the five game surfaces (honey wood, rug, grass, sidewalk/paving, road): **at
  most 5% of edge pixels under 1.5:1 and a median of at least 3:1 on every surface**, for every human and dog frame (the dogs meet it today).
- Breeds stay distinguishable in a same-colour silhouette comparison (spec 05 §8.3; the existing `test_breed_sheets` thresholds stay).

**Face and expression:**
- Humans (down view): two eyes of 2×2 with a 1 px catch-light, kept in the cyanowl style (large, warm); a 1 px mouth or cheek tone; side view:
  one eye and a nose bump; the up view shows the hair shape and ears. Idle blinks (eyes closed to a 1 px line for one short frame).
- Dogs (down view): two 1 px eyes with a 1 px brow or highlight pixel where the breed's colours allow, nose 1 px darkest ink, muzzle region
  kept; side view: eye, nose tip, ear shape that carries the breed; up view: ears, back marking and tail with the breed's tip, legs visible.
  Idle: a blink frame and a tail beat; the happy pose may open the mouth (tongue `#d8796a`, already in the palette).

**Direction:** every pose has all four facings drawn as views of the same figure: same height, same feet line, same proportions; the up view
has as much shape information as the down view (hair or ears, back of clothing, legs moving, tail).

**Motion (frame counts and timing):**
| Sheet | Frames | Timing |
|---|---|---|
| Human walk | **8** (contact, down, pass, up, for each foot; from the cyanowl 8-frame cycles and the smooth side strip) | One cycle = **two steps**: `2 × step_time / 8` per frame (0.0375 s at the player's 0.15 s, 0.075 s at Emma's 0.30 s) |
| Human idle | **4** (stand, breathe, stand, blink) | Per-frame holds, e.g. 0.6 / 0.6 / 0.6 / 0.12 s; the breath moves the shoulders and chest 1 px, never the whole head and feet |
| Dog walk | **6** (3 per step: contact, pass, extend), legs in diagonal pairs moving 1–2 px, body bob 1 px on the pass frame, ear and tail follow-through | One cycle = **two steps** |
| Dog idle | 8 (as now): breath, tail beat, one blink | 0.2 s per frame (as now) |
| Dog happy, sit, sleep, uneasy | as now (6, 6, 12, 4) | as now; redrawn in Phase B to the same face, palette and direction rules |

The **walk cycle rule** ("a walk cycle spans two steps") replaces `FRAMES_PER_STEP = 2` in `visual.gd`; a 4-frame sheet keeps exactly
today's timing, so any sheet not yet redrawn is unchanged. `frame_times` may give a pose an array of per-frame holds. Frame 0 of a walk is
the first contact, so a stride shows from the first step. Hops still come from `Body.position` only.

## 5. The representative sample (Gate 2, SAMPLE_READY)

- **Who:** the player preset `male_light` (the default preset, default colours; all five layers) and the puppy `beagle_tricolor` (a
  representative, currently chosen breed (R9c note); `beagle_lemon` is generated from the same mask so the two furs keep sharing one region map, as the breed test requires).
- **What:** walk and idle in all four facings, to the standard above. The Beagle's other poses (happy, sit, sleep, uneasy) and the rest
  of the cast keep today's sheets until Phase B; the sample commit says so.
- **Where it is shown:** the normal running game, **driven through the title, New Game and the creation screens with real input**
  (so the fixed creation preview is in the capture too), then the house at 2× and the neighborhood at 1×: walking in each of the four
  directions and standing in each facing, for both the player and the puppy following on the leash. Captured in movie mode
  (`docs/workflow/capture_probe.gd` recipe, a real window), every folder checked with `frame_check.gd` and looked at.
- **Scale labels (R9c 3):** movie frames are the 480×270 logical viewport (the probe logs the actual viewport size, zoom and stretch). Shown as
  native-size logical views, a 3× nearest enlargement labelled "1440×810 pixel-scale illustration" and 6× crops labelled "6× pixel-scale
  illustration" (neither is a window or fullscreen capture), plus a production-window view where feasible. Native fullscreen coverage is
  carried to the final acceptance pass.
- **Before/after:** the same probe timeline run on the base sheets (T1, before any art change) and on the sample (T7), composed side by side
  per scene, facing and state, plus 8× sheet views and animated flipbooks.
- **Deliverables** (committed under `docs/features/art-quality/`): `sample/` (the sample sheets as enlargements and the raw sheets'
  paths), `captures/` (selected before/after frames and side-by-side sheets), `standard.md`, `sample-preview.html` (self-contained page
  with relative images and a small JavaScript flipbook for the walk/idle loops), and a findings note. The preview page states plainly that
  the coordination reviewer's approval is a **delegated sample approval** and that the owner's own **taste sign-off** is separate
  (OQ-D130).
- **Approval is not "tests pass":** the reviewer judges the captures; tests only guard the contract and the measurable rules.

## 6. Poses and prop states for home-actions (L4): the finite set (proposal)

Published in `docs/lanes/art.md`, section "For home-actions", in T3 (before the sample, so the coordinator can relay it to L4 early). L3
owns every frame and prop picture in the set; L4 owns when they show and never edits `assets/`. The final sheet format is published only
after L4 agrees (R8 condition 5).

Proposed set (each in four facings unless noted; same 16×32 / 16×16 frames):
- **Player:** `kneel` (crouch, 2 frames: going down, down with a hand out), `reach` (hand forward or down, 2 frames: take the leash from the
  hook, set the bowl down, clip the leash), `throw` (an underarm roll, 2 frames), `carry` (holding the leash or the bowl at the waist,
  shares the walk timing; optional, only if L4 shows carrying).
- **Puppy (every breed and fur):** `eat` (head down at the bowl, 4 frames, a chewing nod), `play` (a play bow, 2 frames), `run` (the walk
  drawn longer-legged for a chase, 6 frames; L4 sets a faster step time), `sniff` (nose down, 2 frames; spec 05 §5 optional, cheap and used
  by hesitation and approach), `spin` (no new sheet: L4 turns the facing through the four rows with `happy` frames), and the existing
  `sit`, `sleep` (rest and lie down), `happy`, `uneasy`.
- **Props:** bowl full, bowl half (optional), bowl empty (`prop_draft_bowl_full.png` and the empty bowl exist as drafts); leash hook with and
  without the leash (`prop_draft_hook_empty.png` exists); a ball as an 8×8 actor-level picture (`prop_draft_ball` exists, redrawn to the
  standard); the bed stays a tile. How a prop state is shown (a world tile swap or a small sprite node) is L4's or world's seam; art supplies
  both a props-atlas piece and a standalone PNG so either works.
- Anything outside this list needs a new request through `docs/lanes/art.md`.

## 7. Phase B (after approval): cast-wide application

Resumed on `claude-sonnet-5-5` effort high from the committed checkpoint (R8 condition 2), following `standard.md` and the approved sample
sheets as the reference, with the generators in `docs/features/art-quality/tools/` (committed, so nothing depends on this worker's scratch):
the three other player presets (five layers each), Emma, Mrs. Wilson and the grey NPC placeholder; the Retriever (both furs, keeping its
owner-approved G3 design including the rear sleep loaf), the Corgi and Beagle (all six poses), Cooper (keeping `z_index` and his adult
proportions); the agreed L4 poses and props; credits; the cast-wide captures (silhouettes, surfaces, the four presets, both NPCs and every
breed beside the player, standing and walking); the sync docs; QA; `/ship`. Phase B tasks are listed in `progress.md` and refined from the
reviewer's sample answer before they start.

## 8. Tests and evidence

- Kept and updated (art-owned): `tests/art/test_visual.gd` (the cycle rule: 4-frame sheets keep today's cadence, 8-frame sheets take
  `2 × step_time / 8`, 6-frame dog sheets `2 × step_time / 6`; per-frame holds; chained steps), `test_player_visual.gd` and `test_npc_visual.gd`
  (sheet sizes from the frame counts each sheet declares, feet line, mirror rule; the composite test compares with a committed baked
  reference in `tests/fixtures/art/` instead of the package's old baked sheet, which stays as the import proof), `test_breed_sheets.gd`
  (masks, regions, silhouettes, unchanged thresholds).
- New: `tests/art/test_preview_framing.gd` (the picture inside the frame's content rect for every preset and fur), `tests/art/test_sprite_standard.gd`
  (edge-contrast rule against the five surface colours, outline darker than its material, 1 px edge clearance where required, walk
  frames differ, idle holds, blink frame present) applied to the redrawn sheets (the sample in Phase A, every sheet in Phase B).
- Evidence: movie-mode captures with `frame_check` OK, enlarged frames, side-by-side sheets, the preview page. Every Godot run (import,
  suite group, boot smoke, capture, frame_check) goes through the shared heavy lease (R8 condition 8).
- Per CLAUDE.md: the five bounded groups before each commit that needs them; the boot smoke when scenes or boot code change; the art row of
  mvp-plan §9 (fresh-clone import, boot smoke, an export run) before `/ship`.

## 9. Contract changes (lanes.md §6) and other lanes

| Change | Owner | Kind |
|---|---|---|
| `scripts/menus/preview.gd`: the stage origin computed from the content area (centre of the frame's inner rect) | opening | listed, presentation only; no API change; the opening tests are not edited |
| `assets/actors/visual.gd`: walk cycle = two steps; optional per-frame holds | art | art-owned; documented in `visual-direction.md` §3 (its frame counts were "provisional, art lane decides") |
| Sheet widths of redrawn sheets (8-frame human walk, 4-frame human idle) | art | art-owned sheet format; no code outside `assets/actors/` reads frame counts (grep: only `tests/art/`) |
| The pose and prop set for L4 | art + home-actions | published interface in `docs/lanes/art.md` once L4 agrees |

No `scripts/core/`, `project.godot`, scene-structure, node-name, `breeds.json` or `presets.json` change.

## 10. Risks

- **Taste:** scripted pixel work judged by eye. Mitigation: the sample gate with the owner preview page; the outline and face changes are
  shown side by side with the originals. If the reviewer or owner prefers the softer look, the outline is one generator setting (A-130).
- **Style creep:** the darker outline is a refinement inside spec 05 (strong silhouettes at native size, 05 §1.2; one outline treatment for
  people and dogs, visual-direction §7), not a new style. If the reviewer judges it a major style change, it goes to the owner (stop).
- **Tween and frame rate (corrected, R9c 4):** an 8-frame walk at 0.0375 s per frame is about 26.7 animation frames per second, so a 30 fps
  capture does not necessarily skip frames; motion is captured at 60 fps with logged timings and inspected for contacts, turns, stops,
  chained steps and idle breaths and blinks. Faster playback alone is not smoother animation.
- **Mixed cast during Phase A:** only the sample is redrawn; Emma, Mrs. Wilson, the other presets and breeds keep today's sheets until Phase B.
- **Tests in other lanes:** none reads sheet sizes or frame counts (grep); `tests/opening/test_preview.gd` checks sprites and tints, which
  T2 keeps.
- **Heavy-lease waits** may slow captures; never a reason to skip one.

## 11. Ids used by this lane

- **D-200** cause separation and the preview framing fix; **D-201** the walk cycle rule and per-frame holds; **D-202** the human sheet
  standard (outline, re-fit, 8-frame walk, 4-frame idle); **D-203** the dog sheet standard; **D-204** the L4 pose and prop set (when agreed).
  All `planned (art-quality)` until the merge.
- **A-130** the darker selective outline counts as a refinement within spec 05, reversible by one generator setting.
- **OQ-D130** owner taste sign-off on the sample, distinct from the delegated coordination approval.
- OQ-D131..134, OQ-G71..73, A-131..134, D-205..209 reserved for findings during the build.

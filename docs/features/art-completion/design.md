# art-completion: the art follow-ups to art-pass-1 (OQ-D31, OQ-D25, OQ-D23, OQ-D24)

Plan alignment: mvp-plan @ 71c9166 · serves AC-11, AC-12 · beats 1–5 (the puppy, Cooper, the home, the emotes) · pending: none (PD-2 unaffected)

**Status:** written 2026-12-08 by the headless art-completion worker. The owner pre-approved this design and the task plan for the
overnight run (opener, "Owner authorization"); the coordinator's reviewer conditions R1-B apply (below).

Lane: art. Slug `art-completion`, branch `feat/art-completion`, worktree `../puppy-companion-rpg-art-completion`, branched from `main` `71c9166`.
Read: CLAUDE.md, mvp-plan (all), specs 05 (all), 06, 07, 08, 09, 10, `docs/lanes/art.md` (T11–T14, T16, T18, PR 2 summary, owner
playtest 2 follow-up), `docs/features/art-pass-1/handoff.md`, `docs/visual-direction.md`, `docs/lanes/puppy.md`, `docs/lanes/opening.md`,
`docs/features/opening-flow/visual-check.md`, OQ-D22–D25, OQ-D31, `~/dev/puppy-companion-art-work/RESUME.md`, `docs/workflow/seeing-the-game.md`.
Reserved ids (lane-prompts.md, 2026-12-08): D-140–D-159, A-080–A-099, OQ-D80–OQ-D99.

## 1. Goal

Finish the art the first outing still lacks, without changing how the game plays: the following puppy stays visible when the player
walks down (OQ-D31), the Corgi, the Beagle and Cooper get their own drawings (OQ-D25), the two tables get a visible top (OQ-D23) and
the emote balloons shrink to a hand-drawn 12×12 set (OQ-D24). Existing assets and the approved direction only: no new sourcing, no
gameplay feature, no sprite-size change (05 §2.5), no change to movement, collision, grid occupancy or following.

## 2. Constraints that hold for every task

- **Paths:** `assets/`, `tests/art/`, `CREDITS.md`, the visual children of actor scenes, and this lane's docs. No edit to
  `scripts/puppy/`, `scripts/npc/`, `scripts/encounter/`, `scripts/core/` or another lane's tests unless a task lists it (none is planned).
  npc-m3 (Emma, Cooper as an NPC, memory) and day-flow (homecoming, end card) are active: their paths are not touched.
- **Interfaces kept** (art-pass-1 handoff): Emma's pace; `NpcActor.get_body()` `ColorRect`; the control and talk-override API; Cooper's
  `z_index` 1 (set by the encounter's spawner); the encounter test scene; the emote ids and `EmoteIcon`; the pose table and sheet names
  (`walk`, `idle`, `sit`, `happy`, `sleep`, `uneasy`, and `set_pose("lie")`); `DogVisual`'s lookup by fur id through
  `assets/dogs/sheets.json`; `play_homecoming()`'s pose ids (day-flow) keep their names and meanings. `breeds.json` gains no field (OQ-D12).
- **Contracts that stay** (05 §2): 16×16 dog frames, rows down, left, right, up, the right row a declared mirror of the left; 16×32 humans;
  nearest filtering; every `.import` committed; the frame counts of the Retriever (walk 6, idle 8, happy 6, sleep 12, sit 6, uneasy 4).
- **Evidence** comes from the running game in movie mode (`docs/workflow/seeing-the-game.md`: the template probe, `frame_check.gd`, a new
  folder per attempt, frames 0–20 ignored). Captures stay outside the repo in `~/dev/puppy-companion-art-work/art-completion/`.
- **Reviewer conditions (R1-B):** the puppy's visibility is validated in real movement **and** in the encounter and homecoming contexts;
  the sprite-size, pose and data contracts stay; if no visual-only OQ-D31 fix passes, puppy code is not edited: the evidence and the
  smallest puppy-lane change are recorded, the other three tasks are finished, and the lane ends with `NEEDS_DECISION`.

## 3. OQ-D31: the puppy hidden behind a player who walks down

**Cause (from opening-flow's visual check, re-measured here):** `TrailFollow` puts the puppy on the cell the player just left. Walking
down, that is the cell directly above the player's feet cell. The player's 16×32 picture covers that cell (its top half), and the
`Actors` node is y-sorted, so the puppy (smaller y) is drawn first and the player covers it, its leash line with it.

**Candidates (measured, not decided in advance):**

| | Candidate | Where | Risk |
|---|---|---|---|
| C0 | Baseline (today) | — | the puppy disappears |
| C1 | **Sideways peek:** while a dog is drawn under a taller actor's picture that covers it (a human below it in the y-sort, or a human with a higher `z_index`), its picture slides a few whole pixels to one side, eased over a few frames, and slides back when the cover ends | `assets/actors/dog_visual.gd` (art), the dog's own layer sprite only (like the existing bed-rest nudge) | the picture leaves its cell by a few pixels; never the grid |
| C2 | **Draw order:** a covered dog's picture draws above the human | `dog_visual.gd` (`z_index` of the dog's `Visual` only) | a dog painted over the player's head reads as "in front" of them, wrong depth |
| C3 | C1 plus C2 (peek and draw above while peeking) | `dog_visual.gd` | covers the edge of the human |
| C4 | A leash-line cue (the line from the peeked picture) | `LeashLine` is the puppy lane's: art may restyle it or switch it off, not move it | needs a puppy-lane change to move its start; not pursued unless C1–C3 fail |

**Measure:** a scratch probe drives the real game (Main in QUICK mode, real `move_*` input) and, on every frame of a walk down, counts the
puppy's opaque picture pixels that no human picture covers, computed from the actual sprites, regions, positions and draw order. The same
walks are captured in movie mode at actual size on honey wood and rug (house), grass, paving and the road (neighborhood), down, up, left and
right, and looked at. **Pass:** the puppy is identifiable on every frame of a walk down (at least half of its opaque pixels uncovered on every
frame, and by eye in the frames), with no regression sideways or up; the rule holds for Cooper (`z_index` 1 already draws him above Emma, so
the rule must leave him alone) and in the encounter staging and the homecoming (captured). A test in `tests/art/` pins the rule.

**Rule details (C1, the expected winner):** the dog's `Visual` finds the tall actor pictures among its actor's siblings (any sibling with a
`Visual` whose `frame_size.y` is larger than the dog's), and treats one as covering when that sibling draws after the dog (higher effective
`z_index`, or the same `z_index` and a larger y in the y-sort) and its picture rectangle overlaps the dog's by more than a threshold. The peek
side is away from the human's centre (the dog's own side when it is offset; a fixed side when it is exactly centred). The offset is whole
pixels, applied to the layer sprite only (`Visual.position`, `get_rect()` (the bubble anchor), `Body`, the grid, occupancy, facing and the
trail are untouched). It eases at a fixed rate in pixels per second, so it never pops. It combines with the bed-rest nudge. If C1 fails the
pass bar, C3 is tried; if both fail, the fallback below applies.

**Fallback (only if no visual candidate passes):** no puppy code is edited. The evidence and the smallest puppy-lane change (a `trail_follow.gd`
/ `dog_controller.gd` side-cell preference when the leader walks down, a listed cross-lane change, lanes.md §6) are recorded in
`docs/lanes/art.md` and the PR, the other tasks finish, and the lane ends with `NEEDS_DECISION`.

## 4. OQ-D25: Corgi, Beagle and Cooper drawings

Same method as the Retriever (G3-approved, T12): drawn by script on the 16×16 frame grid, the right row the declared mirror of the left row,
six pose sheets per fur with the Retriever's frame counts, pre-baked per fur and looked up by fur id in `sheets.json`. The art-pass-1 Retriever
scripts are gone with their scratchpad, so a new scratch generator (outside the repo, `~/dev/puppy-companion-art-work/art-completion/tools/`)
draws each breed from per-breed parts in the Retriever's outline and shading style.

- **Corgi** (`corgi_red`, `corgi_tricolor`): large upright pointed ears, a long low body, very short legs, a fox-like muzzle, a white blaze,
  chest and feet, a short tail stub. Red and white: red-orange fur. Tricolor: black saddle, tan cheeks and legs, white blaze and chest.
- **Beagle** (`beagle_tricolor`, `beagle_lemon`): long hanging ears (longer and lower than the Retriever's), a smaller, squarer muzzle, a
  compact body on medium legs, an upright tail with a **white tip**. Tricolor: black saddle, tan head and ears, white muzzle, chest, legs
  and tail tip. Lemon and white: pale lemon patches on white.
- **Cooper** (`npc_cooper_*`, not a puppy breed): an adult, leggier dog in his placeholder's dark brown with a white chest, half-folded
  ears and a longer muzzle, 16×16 (D2), so he reads as an older, bigger-boned dog beside the puppy.
- **Fallback** stays the labelled Shiba placeholder (never shown in normal play: only an unknown fur id or an unlisted NPC dog). Whether a
  release may keep it is the owner's 06 §2.8 call, recorded as an open question (OQ-D80).

**Checks:** the same-colour silhouette comparison of the three breeds and each fur against its breed (05 §8.3); the pose sheet and the
walk at actual size; the puppy on honey wood, rug, grass, paving and the road at actual size (05 §6.2); Cooper beside each breed.
Tests (`tests/art/`): every breed and Cooper sheet has the contract size, four rows and no empty frame, right = mirror(left), feet on one line
in walk and idle, sleep wider than tall, two furs share one silhouette, the three breeds' silhouettes differ from each other and from the
Shiba, and no puppy fur or Cooper uses a `PLACEHOLDER` file. `test_retriever_sheets.gd`'s "still placeholders" test is narrowed to the
fallback. `CREDITS.md` and `assets/credits/credits.txt` say what was redrawn (05 §6.3); the credits tests pass.

## 5. OQ-D23: the two tables

Both tables (the one on the rug and the dining table) draw as plain tan blocks. First choice: a Kenney Roguelike Indoor piece with a visible
top (the kit is already imported as `assets/tiles/roguelike_indoor.png`). If none works with the room, project-owned art in the draft props'
palette, credited as such. Ids, cells, markers and solidity stay exactly (`tests/art/test_props.gd`, `test_tile_variants.gd`). Reviewed with
the whole room at 2× (05 §4 D6).

## 6. OQ-D24: a 12×12 emote balloon set

Six glyphs (`...`, `!`, heart, music note, `?`, sleep `z`) hand-drawn at 12×12 (option B, the owner's agreed follow-up), white balloon with
the same dark outline and a short tail, not a nearest-neighbour shrink. Same file names and the same `emotes.json` ids, so `EmoteIcon`'s
interface is unchanged; only its balloon position constant follows the new size. Checked at actual size in the 3× window and at the
largest integer scale the screen allows, beside the dog and a person, and with a dog's bubble and balloon together. `CREDITS.md`'s Kenney
Emotes row says the glyphs were redrawn at 12×12 after Kenney's designs.

## 7. Files

Art-owned: `assets/actors/dog_visual.gd`, `assets/actors/emote_icon.gd`, `assets/dogs/*`, `assets/emotes/*`, `assets/tiles/*` (table
pieces) or `assets/props/*`, `assets/credits/credits.txt`, `CREDITS.md`, `tests/art/*`. Docs: `docs/lanes/art.md`, `docs/DECISIONS.md`
(D-140 onward, `planned (art-completion)`), `docs/OPEN_QUESTIONS.md`, `docs/DEV_STATUS.md`, `docs/visual-direction.md`, this folder.
No shared seam changes are planned; any that becomes necessary is listed in `docs/lanes/art.md` and the PR with a paste-ready lanes.md §10 line.

## 8. Risks

- Scripted pixel art judged by eye at 16×16: the breeds read mostly from ears, tail and body length in the side views; the front and back
  views carry less. The silhouette test and the comparison image are the evidence, the owner's eye is the judge.
- The peek moves a picture by a few pixels outside its cell: beside a wall it may overlap the wall's edge for the duration of the cover.
- Movie-mode captures need a real window on the owner's screen (they open and close by themselves).

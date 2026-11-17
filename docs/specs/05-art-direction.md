# Puppy Companion RPG: Art Direction (2026-11-16)

> Source of truth from the project owner (approved 2026-11-16 after the art package review). Extends
> `01-technical-handoff.md` (section 2D and section 6 Task C), `06-owner-decisions-2026-11-16.md` and
> `07-owner-decisions-2026-11-16.md`. It governs art only and does not override unrelated requirements (`docs/mvp-plan.md`
> section 0). Do not edit. Record deviations in `docs/DECISIONS.md` and open points in `docs/OPEN_QUESTIONS.md`. Summarized in
> `docs/GAME_DESIGN.md`. Source material: the owner's art-direction brief and art package v1.1.

## 1. Direction

1. **Hybrid, warm, cozy.** Use Pokemon FireRed/LeafGreen as the reference for clear routes, entrances, facing and landmarks. Use Stardew
   Valley as the reference for warm materials, a lived-in home and expressive animals. Build an original identity around ordinary walks,
   care routines and recognizable neighbors.
2. **Visual hierarchy.** (1) Navigation: a continuous surface to the next doorway, turn or landmark, with the visible threshold,
   approach tile and collision agreeing. (2) Actors: strong silhouettes at native size, with high local contrast and animation reserved
   for actors, interaction cues and important props. (3) Place: the richest texture in textiles, furniture, gardens and landmarks, with
   paths, sidewalks and the encounter clearing in broad quiet color.
3. **Home richer than the neighborhood**, same grid, same character style, one palette family.
4. **Palette starting values** (proposals the art lane may refine): cream `#F2E6D2`, honey wood `#C9915A`, walnut `#684A37`, sage
   `#80A66A`, dusty teal `#5B8D90`, soft coral `#D8796A`, dark ink `#2B3038`. Light from the upper left. Quiet mid tones on walkable
   surfaces.

## 2. Contracts that stay

1. Tile 16x16. Human frame 16x32 with feet on the cell's bottom edge. Dog frame 16x16. One row per facing in the order **down, left,
   right, up** (the right row may mirror the left). One transparent lossless PNG per actor and animation set, frames packed left to
   right with no gutters.
2. Base viewport 480x270 with integer scaling and aspect expand (D-037). Nearest filtering, 2D pixel snapping, mipmaps off, the
   Compatibility renderer.
3. Real PNGs and fonts are imported through the editor and every `.import` file is committed (OQ-D6, D-022).
4. Node names that code looks up (`GridMover`, `Actors`, `Tiles`, `Body`) stay. A new fur palette field in `breeds.json` is a contract
   change (OQ-D12), so furs are pre-baked sheets (one per breed and fur), looked up by fur id.
5. **Any sprite-size change, and any release with placeholder art, needs the owner's approval** (06 section 2.8).

## 3. Approved kit (art package v1.1)

| role | source | licence |
|---|---|---|
| Home and street tiles, houses, fence, pond | Kenney Roguelike pack, Roguelike Indoor pack, Roguelike Modern City pack | CC0 |
| Humans | cyanowl "32 pixel human sprites" | CC0 |
| Puppy and dog motion base, discovery animals | Frakassets "Free Pets Pack" (Shiba and nine other animals) | CC BY 4.0, credit "Frakassets" |
| Font | Monogram (extended), size 16 | CC0 |
| Emotes, key prompts, UI cursor | Kenney Emotes Pack (style 1), Input Prompts Pixel 16x, Pixel UI pack | CC0 |
| Care props, doormat | Draft original art (project-owned) | n/a |

Assets must be free, under CC0 or under CC BY with full attribution. No paid, non-commercial, personal-use-only, ripped or unclear
licences. Every imported file is recorded (asset, author, source, licence, version, files, changes, where credited), including CC0 files.

## 4. Approved decisions

1. **Dogs (D1).** Adapt one Retriever first in art-pass-1 and review its silhouette and animation before expanding to Corgi and Beagle.
   The three breeds must be distinguishable in a same-color silhouette comparison: Retriever soft rounded body, floppy ears, sweeping
   tail; Corgi upright ears, long low body, short legs; Beagle long hanging ears, smaller muzzle, upright tail with a distinct tip.
   Breed appearance and temperament behavior stay independent. Labelled placeholder dogs (recolored Shiba) are acceptable in
   development builds. Final breed silhouettes are required for release.
2. **Cooper (D2).** Cooper stays 16x16 for the first slice. His proportions are reviewed beside the finished puppy.
3. **People (D3).** Shoulder-length hair. Characters stay distinct through hair shapes, clothing and colors. Clothing colors are
   recolorable.
4. **House framing (D4, PD-1).** Trial 2x integer zoom indoors with a designed backdrop and wall frame, and a dialogue placement that
   anchors to the top when the interaction target is in the lower half of the view. Final acceptance requires an in-game check of
   movement, scrolling, doors and interactions in window and fullscreen, and **stays pending** until that check. The camera-shake
   investigation (REMINDERS R3) stays deferred unless it recurs (07 section 2).
5. **Font (D5).** Monogram at size 16 for the integration trial (antialiasing off, hinting off, subpixel positioning off, integer
   sizes). Verify longer dialogue, choices, speech bubbles and emotes in-game.
6. **Props (D6).** The draft care props are the base. Finish the sofa and the care props and review them together in the home.
7. **Credits (D7).** The game has an accessible Credits menu holding the required attribution, source, licence link and modification
   notes. The art lane supplies the credits panel and the attribution text. The menu entries (main menu and pause menu) belong to
   opening-flow, with which the art lane coordinates; the art lane does not build the main or pause menus. The entry must be reachable
   by keyboard alone and the panel closes with Esc, in the dialogue panel style at Monogram 16. An end-card credits panel is optional.
   The modification line must stay true to the shipped assets (section 6.3).

## 5. Art needs for the first outing

Home and neighborhood tiles with discovery props; the four player presets with recolorable clothing; Emma and Mrs. Wilson; dogs (three
breed silhouettes in two furs each, plus Cooper); emotes; the pixel font; the dialogue box style; the house backdrop.

**Required dog poses for the first outing** (`docs/mvp-plan.md` section 6): walk, idle, sit, lie down, excited and uneasy, in four
directions. In the placeholders, excited maps to the happy frames and lie down to the sleep frames. Sit and uneasy do not exist yet.

**Optional or later dog animations** (from the owner's brief, not required for the first outing): sniff (nose-down), a distinct playful
lift or cautious lowered stance beyond excited and uneasy, a happy tail flourish, stressed or overwhelmed, rest variants and richer
bonding looks. The existing behavior runs on the walk and idle frames until these exist.

Daniel, Maya, Alex, Bruno, Luna and background residents are future scope.

**Outstanding original artwork** (nothing qualifying was found in the packs evaluated):
- Required: distinct Retriever, Corgi and Beagle silhouettes in four directions (Retriever first; about 24 frames per breed at walk 4
  and idle 2) together with the required poses; the sit and uneasy poses; a sofa (16x32); finished versions of the draft care props.
- Needed if opening-flow shows the first interaction's kneel visually: the player's kneel pose (text-only is the fallback).
- Optional or later: the optional dog animations above, a rope toy, long female hair, grey-bun hair, bench-sitting, watering and phone
  poses.

## 6. Dogs, animation and visibility

1. Priorities follow section 5: the required poses first, then the optional animations. Walk has alternating paws and tail movement;
   idle has a gentle blink, breath or tail beat.
2. The puppy must stay visible on honey wood, rugs, grass, paving and the road, judged at actual size (3x in the default window, larger
   in fullscreen). Contrast measurements are supporting evidence and do not replace that check.
3. **Outlines.** The delivered recolored Shiba placeholders keep the source outline exactly. Distinct breed silhouettes may require
   redrawing outlines. Adapted frames must keep strong visibility, and the modification credits must be updated to say what was
   redrawn (for example: ears, tail and body redrawn on the Shiba frames, fur recolored, rows reordered).
4. Poses map to existing behavior signals and states. Visual hops never change grid occupancy.

## 7. UI

1. Dialogue panel 464x72, 8 px side margins, 6 px bottom margin, dark plum `#291F33` at 94%, 1 px border `#EDDBBD`, 3 px radius,
   body `#F5F0E6`, speaker `#FFD673`. Choices align at the right above the dialogue, with a visible cursor and keyboard selection.
2. Emotes are 16x16 balloons over the actor's head. Key prompts use the Kenney tiles.
3. UI anchors to viewport edges so it follows the viewport as it grows (D-037).

## 8. Acceptance

1. **Import proof first.** A tile sheet, a human sheet and the Monogram font are loaded through actual Godot scene resources from a
   fresh clone: an art-owned scene references them as resources and a test instantiates it (not `Image.load_from_file`). Then the
   suite passes and the boot smoke exits 0 with no `ERROR` lines.
2. A reviewer identifies the home exit, the park approach and walkable versus solid surfaces without a debug overlay.
3. The three breeds are distinguishable in a same-color silhouette comparison, and each fur keeps its breed's silhouette. Retriever
   first, then Corgi and Beagle after its review.
4. Native-size clips show all four facings with grounded feet or paws and stable anchors; hops leave occupancy unchanged. The required
   dog poses (walk, idle, sit, lie down, excited, uneasy) read at actual size.
5. Sheets and tiles: row order, frame sizes, transparency, whole-pixel offsets, no seams or bleed.
6. Text and emotes are legible in window and fullscreen (AC-12). The release build runs from a fresh clone (AC-13).
7. The credits panel shows the Frakassets attribution, source, licence link and a modification line true to the shipped assets,
   verified on its own. Once opening-flow's menus exist, the entry is reachable by keyboard from the main menu and the pause menu
   (an opening-flow check).
8. The D4 trial passes the in-game check, or the owner decides to keep 1x with the backdrop.

## 9. Open items

- House framing final acceptance (D4). Camera shake deferred (07 section 2).
- Corgi and Beagle after the Retriever review. The optional dog animations, long female hair and the ambient poses are outside the
  first slice.

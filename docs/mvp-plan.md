# First-outing plan (authoritative)

_Rewritten 2026-11-16 from the planning chat. Owner decisions: [spec 06](specs/06-owner-decisions-2026-11-16.md),
[spec 07](specs/07-owner-decisions-2026-11-16.md) (follow-up, 2026-11-16). Art direction: [spec 05](specs/05-art-direction.md)
(approved 2026-11-16, with art package v1.1).
Status of each lane lives in [`DEV_STATUS.md`](DEV_STATUS.md), not here._

**This is the authoritative implementation plan** (06 §4.1): the game's goal, approved scope,
player experience, implementation order, dependencies and quality expectations. Every lane reads
it before scoping, planning or building (§11).

**Labels used below**

- **[06]** / **[07]** / **[08]** / **[09]** / **[10]**: approved by the owner (spec 06, 07, 08, 09 or 10, or specs 01–04 and 05 where noted).
- **[plan]**: working plan. A development recommendation adopted to make the approved direction
  buildable. It's reversible. The owner approves it per lane at that lane's `design.md`
  checkpoint. A lane that needs to change it says so in its design.
- **[pending]**: needs an owner decision (§0). Don't build it as if decided.

**Precedence when documents disagree** (06 §4.3):

1. **Specs** (`docs/specs/`). A newer approved spec supersedes an older requirement **only where
   it explicitly amends it**. An art spec (05) governs art and doesn't override unrelated
   gameplay requirements.
2. **This plan**, for scope, order, dependencies and quality.
3. [`docs/workflow/lanes.md`](workflow/lanes.md), for path ownership, contracts and the shared
   interface (§11 there).
4. [`DECISIONS.md`](DECISIONS.md) and [`OPEN_QUESTIONS.md`](OPEN_QUESTIONS.md).
5. Lane notes (`docs/lanes/`), feature folders (`docs/features/<slug>/`), handoffs, reminders and
   older notes.

If this plan contradicts a spec, the spec wins, and the plan is corrected in a planning chat.
Only a planning chat changes this file, on `main`, with the owner's approval. Lanes never edit it.

---

## 0. Pending owner decisions

| ID | Decision | Recommendation | Needed before |
|---|---|---|---|
| **PD-2** | **Fallback cut order** if the schedule slips | Cut in this order: (1) the recognition emote, (2) discoveries reduced to 3, (3) kneel to reassure (stepping back and resting at home stay as recovery), (4) Emma's repeat meeting reduced to one line. Never cut: the encounter, the reflection, art, audio, the camera fixes. | The first cut |

When the owner settles one, the planning chat records it in a new owner-decisions spec and
updates this table.

**Settled:**

- **PD-5** (2026-12-03, merged with npc-m2, PR #7): Emma's greeting cooldown is **8 seconds from the greeting bubble**
  (option (a), the owner's choice at the npc-m2 checkpoint). Ending the notice does not restart it. She greets once per
  approach and re-arms only when the 8 s are over and the player has left her notice radius (2). A closed conversation
  starts a fresh full 8 s, and so does the end of the encounter's control of her. Her pace is 0.30 s per tile (half the
  player's), provisional and still judged in play. Recorded in D-046, A-016 and A-021.
- **PD-4** (2026-12-07, [spec 09](specs/09-owner-decisions-2026-12-07.md)): **Option A.** The leash clips on when collected. The flag
  `leash.attached` is written only by the puppy lane's helper (`Leash.attach()` / `detach()` / `is_attached()`, D-068, merged with
  puppy-m2). opening-flow calls `attach()` after collection (its last task). day-flow calls `detach()` when the outing is confirmed
  finished and calls the puppy's `play_homecoming()`. `day1.has_leash` keeps meaning "collected" and is never cleared on Day 1. A leash
  line shows outdoors, and following is unchanged.
- **PD-6** (2026-11-16): the art package v1.1 is **approved**, with owner decisions D1–D7 recorded in
  [spec 05](specs/05-art-direction.md) §4. Package: `/Users/ray/dev/puppy-companion-art-work/package/`
  (zip `puppy-rpg-art-package-v1.1.zip`); its handoff is `package/docs/ART_PASS_1_HANDOFF.md`. It sits
  outside the repo, and lanes copy only what they import into `assets/`. Any sprite-size change, or
  any release with placeholder art, still needs the owner's approval (06 §2.8). **art-pass-1 can start.**
- **PD-1** (2026-12-07, [spec 10](specs/10-owner-decisions-2026-12-07.md)): the **2× integer indoor framing is accepted** from the owner's
  in-game playtest of art PR 2 (PR #12); it stays on (`house.zoom`). **Real 16:10 and fullscreen verification is still pending** (a check, tracked
  as OQ-D26 and REMINDERS R7; no real 16:10 frame exists yet).
- **PD-3** (07 §1): player-facing save/load and Continue are deferred for this build, as an
  explicit scope reduction against 03 §14. Memory persists across scene changes, and the
  serialization tests stay.
- **camera-fix deferred** (07 §2): REMINDERS R3 (the southern camera shake) stays open. Reopen
  the lane if the shake happens again in playtesting.

---

## 1. Goal and success [06]

- **Build:** the puppy's first outing as a complete, enjoyable and presentable game. About ten
  minutes is fine. It ends after coming home and reflecting, and should make the player want
  another walk (06 §1).
- **Success:** someone plays the whole outing, enjoys being with the puppy, understands the
  effects of their choices, and reaches a satisfying ending.
- **Player goal:** help a newly adopted puppy become a companion who can comfortably share more
  experiences with you (06 §3). What's fun: reading a small personality, making judgment calls
  in a social situation, watching the puppy respond, and being recognized for it later.
- **Deadline:** early December 2026. Dates below are targets (06 §2.1).

## 2. Scope

**In the December build [06]:** the five-beat outing (§3), the quality priorities (06 §1), one
main encounter (Emma & Cooper), a brief neighbor interaction, environmental discoveries, puppy
reactions, the homecoming and the reflection, a modest free audio package with volume control,
and the owner's manual feedback items.

**Explicit amendments [06]:** about ten minutes instead of 15–20 (01 §1). One main encounter
instead of three (01 §3 step 8). The build ends after the reflection.

**Future (not this build):** unlocking places and activities together (06 §3), choosing an
outing intention, multi-day play and relationships beyond Acquaintance, the Daniel & Bruno and
Maya & Luna encounters (OQ-G5), Alex, background residents (spec 03 M5), off-leash play
(OQ-G15), player-facing save/load and Continue (deferred, 07 §1), cosmetic rewards, more routes, injuries
(OQ-G3), encounter camera zoom (OQ-D7).

## 3. The playable outing

| Beat | What the player experiences | Stats in play | Lanes |
|---|---|---|---|
| **1. Prepare at home** [06] | Main menu → character (4 presets, name, clothing colors) → puppy (3 breeds with distinct silhouettes × 2 fur colors, name) → a short, natural "just adopted" intro → first interaction (kneel / call / give space; 01 §3 step 5) whose response shows the temperament → feed → collect the leash (PD-4) → the door hints if anything is missing (04 §3) | Bond | opening-flow, puppy-m2 |
| **2. Explore** [06] | A goal through dialogue: "let's visit the park" [plan]. A readable route with **4–6 small discoveries** [plan], each with a puppy reaction. **Mrs. Wilson's** brief scene: she asks to pet the puppy, and you can say yes, ask her to let it sniff first, or politely decline [plan]. Reaching the park plays a small arrival moment [plan]. | Confidence, Stress, Energy | world-m2, npc-m4, puppy-m2 |
| **3. Emma & Cooper** [06] | Spec 02 in full: natural intro, two optional questions, Q to observe, decline / watch from a distance / gradual greeting, grid movement, Cooper's excitement checkpoint, Step Back, Ask Owner, End. Pushing too far leads to the puppy being overwhelmed, with a chance to recover. A later meeting with Emma remembers how it went. | Social Comfort, Confidence, Stress, Bond | encounter-emma-cooper, npc-m2, npc-m3 |
| **4. Return home** [06] | Entering the house after the walk asks "Done with the walk for today? Yes / Not yet". The puppy's home behavior reflects its current needs first (high Stress: curls up near you; low Energy: sleeps in its bed; otherwise content or curious by temperament) [plan order]. | Stress, Energy | day-flow, puppy-m2 |
| **5. Reflect** [06] | A short card with four specific lines: **what you did · how the puppy responded · what changed or became familiar · something to try next time** → "Thanks for playing" → back to the menu | all five, in words | day-flow |

**Reflection rules [plan, from 06 §1]:** name the player's real actions (for example "You gave
Biscuit time to watch, noticed when it got uneasy, and stepped back"). Peaceful observation and
leaving read as good outcomes. Pushing too far is described kindly, with the recovery
acknowledged. The "try next time" tip comes from something the player didn't do. No scores or
numbers (02 §12).

**Opening length [06 §2.9]:** before decisions start, the only required steps are creation, the
first interaction, feeding and the leash. Everything else at home is optional (04 §4). Don't pad
the opening to reach a duration.

## 4. Minimum systems

| System | December scope | Lane |
|---|---|---|
| Opening | Menu (New Game, Settings, Credits, Quit; the Credits entry opens the art lane's panel, spec 05 §4.7), creation, intro, first interaction, feeding, leash, door gate, the outing-goal line | opening-flow |
| Leash [09] | PD-4 settled, Option A (spec 09) | puppy-m2 (helper, line: merged), opening-flow (`attach()`), day-flow (`detach()` and `play_homecoming()`) |
| Walk content | Discoveries as Interactables with dialogue and a puppy reaction, flags `walk.discovered.<id>`, a park-arrival marker, a readable route [plan] | world-m2 |
| Encounter | Spec 02 §14 in full, plus stat-dependent reactions, pushing too far and recovering, stats applied once, and **behavior tags** for the reflection (lanes.md §11 S9) [plan] | encounter-emma-cooper |
| NPC memory | One memory record per NPC. Line priority [plan, from 06 §2.5]: (1) open concern not yet acknowledged → check-in line; (2) concern just resolved → recovery line, once; (3) latest meaningful outcome; (4) met before; (5) first meeting. A later calm or positive interaction with that NPC resolves an open concern. Setting a boundary is never a concern (03 §5). Relationships go Stranger → Acquaintance only, never down. Familiar and Friendly stay reserved names with no rules [06]. Puppy familiarity per person or dog: unfamiliar / met / comfortable. Also the world-phase setter, Emma's speed as per-NPC data, and checking the cooldown (PD-5). Saving [07 §1]: no player-facing save. Memory persists across scene changes, and the serialization tests stay. | npc-m2 |
| Emma & Cooper integration | Cooper moves into Emma's NPC data, the encounter outcome and tags feed her memory, the repeat meeting (lanes.md §11 S6–S7) | npc-m3 |
| Neighbor | Mrs. Wilson's scene on the shared memory system (03 §9, §14) | npc-m4 |
| Puppy behavior, only what the outing needs [06] | Stress (stays close, `...`) and Energy (lies down when idle) outside encounters; Confidence at discoveries; **kneel to reassure** (E on your puppy lowers Stress, has a cooldown, gives no Bond; PD-2 item 3); a recognition emote for familiar people and dogs (PD-2 item 1); the homecoming poses | puppy-m2 |
| Return and reflection | The end-of-walk prompt, saving the puppy's stats on leaving home, choosing the homecoming pose, the four-line reflection from authored templates, the end card, world phases (03 §12) | day-flow |
| Camera and display [06, 07, 05] | House framing (PD-1 settled, spec 10: the 2× indoor framing is accepted; the real 16:10 check is pending). The southern-edge shake (REMINDERS R3) is **deferred** (07 §2): if it recurs in playtesting, camera-fix reopens. | art-pass-1 and/or a camera change, per PD-1 |
| Audio [06] | 2 music loops (home, outside), about 8–10 sound effects, separate Music and SFX buses, volume sliders in Settings and an Esc pause menu. No fifth autoload: the player node sits under Main through a listed `main.gd` change [plan]. | audio-m1 |
| Builds [06 §2.7] | E1 after Slice A; E2 after real art imports | exports-e1, art-pass-1 |

## 5. Stats in this build

Numbers stay provisional (A-002, 04 §5). No meters on screen [plan]. **Owner direction [08]:** raw stats
and temperament controls are **debug-only** (never in the normal game). The puppy starts with **balanced
starting stats that evolve through play** (exact values provisional). **Temperament is drawn at random once per
puppy, independent of breed, and discovered through behavior**, never shown as a label.
*Implementation notes [plan]:* the draw happens once when the puppy is created (opening-flow owns it), is
stored in `GameState.puppy` and never re-drawn on load or scene change. Core logic stays deterministic (D-014),
so the random source is injected (tests pass a fixed value) rather than called inside the rules. Debug tools,
like the encounter test scene's F6/F7 keys, stay out of the normal boot. The current data/balance numbers
(bond 50, confidence 50, social comfort 50, energy 100, stress 0) are the provisional balanced start unless a
lane records a reversible assumption. The puppy-selection UI never offers a temperament choice. Players read the stats
through behavior, through Q on their own puppy (`describe()`), and in the reflection [06].
**Temperament decides the style of a reaction, and stats decide how readily it happens.**
Temperament never decides success (01 §2C, 02 §11).

| Stat [06 §3 role] | What the player sees or does differently [plan] | Lanes |
|---|---|---|
| **Stress**: space and reassurance | High: stays close, shows `...`, explores less while idle, gets overwhelmed sooner in the encounter. Lowered by stepping back, reassuring, resting at home. Homecoming: curls up near you. | puppy-m2, encounter, day-flow |
| **Energy**: activity and rest | Drops during the walk and the greeting. Low: lies down sooner when idle, yawns, tires faster, gets over-excited less. Homecoming: sleeps in its bed. | puppy-m2, encounter, day-flow |
| **Confidence**: the unfamiliar | How willingly it investigates discoveries (a curious puppy goes out to sniff, a cautious one watches before going), and its hesitation at approach range | puppy-m2, encounter |
| **Social Comfort**: other dogs | Its reaction to Cooper at approach range (relaxed interest, or uneasy leaning away), which changes the checkpoint you face | encounter |
| **Bond**: trust and cooperation | How quickly it comes back to you after Step Back, and how fast reassurance works. Raised by the first interaction, feeding, and respecting its pace in the encounter. | encounter, puppy-m2, opening-flow |

**No farming [06]:** a completed encounter applies its consequences once (`record_encounter`).
Repeat conversations change no stats. Reassuring only lowers Stress.

## 6. Art, dialogue and audio

- **Art (art-pass-1, from [spec 05](specs/05-art-direction.md), PD-6 settled) [06, 05]:** home and
  neighborhood tiles plus discovery props, the 4 player presets with recolorable clothing, Emma and
  Mrs. Wilson, dogs (3 breed silhouettes × 2 furs, plus Cooper) with the **required poses: walk,
  idle, sit, lie down, excited, uneasy**, emotes, a pixel font, the dialogue box style, and the
  house backdrop (PD-1). Sniff and the other extra dog animations (playful or cautious variants, a
  happy tail flourish, stressed, rest variants) are **optional or later** (05 §5). The player's kneel
  pose is needed only if opening-flow shows the kneel visually (text-only is the fallback). Dogs
  start with **one Retriever, then an owner review** before Corgi and Beagle (05 §4.1); labelled
  Shiba placeholders are fine in development builds. **Credits (05 §4.7):** the art lane supplies the
  credits panel and attribution text; **opening-flow owns the Credits entries** in the main and pause
  menus, and the art lane builds no menus. Its first task is the image-import proof (05 §8.1,
  OQ-D6): a tile sheet, a human sheet and the Monogram font loaded through actual Godot scene
  resources from a fresh clone, using an art-owned scene (proposed `assets/proof/import_proof.tscn`)
  and a test under `tests/art/`. The current sprite sizes and sheet
  layout stay (`visual-direction.md` §2–§3). Changes need owner approval (06 §2.8). A per-fur
  palette change to `breeds.json` is a contract change (OQ-D12).
- **Dialogue [06, 04 §1–2]:** handcrafted, with personality, clear choices and follow-up. The
  lanes draft it as data, and the owner reviews it in each PR (01 §8 reserves NPC personality and
  dialogue). Content: intro, the first-interaction lines per temperament, home objects, door
  hints (OQ-G13), the goal line, discoveries, Mrs. Wilson, Emma's encounter, Emma's repeat
  meeting, the reflection templates and the "try next time" tips.
- **Audio [06]:** a free package (CC0, or CC-BY with credits in `CREDITS.md`), chosen in audio-m1.

## 7. Lane queue, dependencies and checkpoints

A **rolling queue with at most three lane chats at once**. When a slot frees up, the
planning chat opens the next lane whose "Needs" have all merged to `main`, and gives the owner
its opening prompt (`docs/workflow/lane-prompts.md`). **art-pass-1 jumps the queue: PD-6 is settled
(2026-11-16), so it can start now.**

| # | Slug | Lane | Delivers | Needs (merged) | Serves |
|---|---|---|---|---|---|
| 0 | (planning) | — | This plan, spec 06, lanes.md §11 | — | — |
| 1 | `encounter-emma-cooper` | encounter | Slice A on the **current graybox** (07 §4): §4 Encounter, the temporary Cooper (S5), taking control of Emma (S3–S4) | step 0 | AC-5, AC-6, AC-7 |
| 2 | `npc-m2` | npc | §4 NPC memory, Emma's speed, cooldown check (PD-5), serialization tests (07 §1) | step 0 | AC-8, AC-11 |
| ★ | `art-pass-1` | art | §6 art per spec 05, the house backdrop and the 2× indoor trial per PD-1, E2. **Delivered** (PR #8 import proof, PR #12 art integration, merged 2026-12-07). Follow-ups tracked, not blocking: Corgi and Beagle silhouettes (OQ-D25), the table visuals (OQ-D23), the balloon size (OQ-D24), the real 16:10 check (OQ-D26) and the export check (exports-e1). | PD-6 and PD-1 settled. | AC-11, AC-12, AC-13 |
| ★★ | `art-completion` | art | The art follow-ups, one lane, in this order: **OQ-D31** (the following puppy hidden behind a player who walks down, visual solution first, no change to movement, collision or following), the remaining required breeds (Corgi, Beagle, Cooper silhouettes and furs, OQ-D25), the table visuals (OQ-D23), the balloon size (OQ-D24, the 12×12 set). Existing assets and approved direction only. Added 2026-12-08 on the owner's instruction; it runs under the three-lane limit beside npc-m3 and day-flow, so `npc-m4` waits for npc-m3 to merge. | art-pass-1 (merged) | AC-11, AC-12 |
| — | `camera-fix` | integrator | **Deferred** (07 §2). Reopens only if the southern shake (R3) recurs in playtesting. | the shake recurs | AC-11 |
| 4 | `exports-e1` | integrator | Export templates installed, `export_presets.cfg` (macOS + single-threaded web, OQ-D3), a Slice A build. **Delivered** (PR #14): E1 and E2 pass as development builds. The final build is re-verified after the remaining gameplay lanes merge (R8); signing and the bundle id are OQ-D40; CI is deferred (OQ-D5). | Slice A | AC-13 |
| 5 | `puppy-m2` | puppy | §4 Puppy behavior, the leash helper (PD-4, settled) | npc-m2 (familiarity); PD-4 at design | AC-2, AC-9 |
| 6 | `opening-flow` | opening | Beat 1. Leash `attach()` is its last task. Draws the temperament once (spec 08) and addresses the hidden-puppy first spawn (OQ-D22). **Ready**: puppy-m2 is merged and PD-4 is settled. | puppy-m2 (merged) | AC-1, AC-2, AC-3, AC-4 |
| 7 | `npc-m3` | npc | Emma & Cooper integration (S6–S7) | encounter, npc-m2 | AC-8 |
| 8 | `world-m2` | world | Discoveries, park arrival, a readable route | — (graybox props are fine before art) | AC-2, AC-4 |
| 9 | `npc-m4` | npc | Mrs. Wilson | npc-m3 | AC-10 |
| 10 | `day-flow` | day (new) | Beats 4–5, world phases, `detach()` | opening-flow, npc-m3, encounter tags (S9) | AC-9, AC-10, AC-14 |
| 11 | `audio-m1` | audio (new) | §4 Audio | opening-flow (menus) | AC-12 |

**Checkpoints (targets, re-baselined 2026-11-16):**

| Checkpoint | Contents | Target |
|---|---|---|
| Slice A | The full encounter in the quick-start build. Playtest with the 06 §3 questions. | ~Nov 20 |
| E1 | A runnable exported build of Slice A | ~Nov 21 |
| Slice B | Home → walk → Emma (remembered) → home, graybox | ~Nov 25 |
| E2 | Fresh clone → editor import → suite → boot smoke → export → run | with art-pass-1 |
| Complete outing | All five beats with art and audio. **Measure natural playtime** with 2–3 timed players and log it in DEV_STATUS (06 §2.9). | ~Nov 30 |
| Freeze | Feature freeze, then the playtest and polish week, and final builds | ~Dec 2 |

If a checkpoint slips by more than about two days, the planning chat brings the owner the PD-2
cut order.

## 8. Shared interface

The encounter / npc / day-flow seam (S1–S9, including who owns Cooper's temporary placement and
his routine integration, 06 §2.1) is in [`lanes.md` §11](workflow/lanes.md). The encounter and
npc-m2 design docs confirm the exact names at their owner checkpoints.

## 9. Quality expectations [06 §2.2]

- **Review:** one initial review per lane (the Sonnet verifier and Codex in parallel, once).
  After fixes, **targeted verification only**: the tests covering each fix, plus the reviewer
  who raised it, reading just the fix diff.
- **Broader re-review** (both reviewers, the whole lane diff) when a fix affects shared
  behavior: `scripts/core/`, a lanes.md §4 or §11 seam, saved or memory data, or another lane's
  paths. At most 2 fix rounds, then stop and ask.
- **Blockers:** crashes or errors · wrong behavior a player would hit · **state corruption**
  (invalid or half-applied `GameState`, a lossy round trip, an actor wrongly on or off the grid)
  · **duplicate rewards** (stats applied twice, an encounter or memory event recorded twice,
  farming) · **broken import or build paths** (fresh clone, boot smoke, export) · spec or
  contract violations · new logic without tests. Doc wording, stale counts and style are
  follow-ups, not blockers.
- **Testing matched to the change:**

  | Change | Tests |
  |---|---|
  | data | loader validation and the suite |
  | logic | unit tests for each branch |
  | seams or core | integration tests and the boot smoke |
  | scenes or boot | boot smoke and a short movie-mode capture |
  | art or import | fresh-clone import, boot smoke and an export run |

  The suite runs before every commit (CLAUDE.md).

## 10. Acceptance checks for the complete outing

Lanes cite these IDs in their plan alignment line (§11).

- **AC-1:** A first-time player goes from New Game to the end card without help or debug
  shortcuts.
- **AC-2:** Each of the three temperaments responds visibly differently in the first
  interaction and at discoveries.
- **AC-3:** The door gate hints correctly for food missing, leash missing, or both.
- **AC-4:** The player can say what the walk's goal was, and arriving at the park has a moment.
- **AC-5:** Every Emma branch is reachable and gives an understandable puppy response: decline,
  watch, gradual greeting, step back, end, overwhelmed then recovered.
- **AC-6:** Q observations match what the dogs are visibly doing (02 §7).
- **AC-7:** Encounter consequences apply exactly once. Nothing can be farmed.
- **AC-8:** A later meeting with Emma reflects the earlier one, following the §4 priority.
- **AC-9:** The homecoming behavior matches the puppy's current Stress and Energy.
- **AC-10:** The reflection's four lines name what the player actually did, and a peaceful or
  "leave" playthrough ends satisfyingly.
- **AC-11:** The southern camera shake doesn't recur in playtesting (if it does, camera-fix
  reopens, 07 §2). The house is framed well in fullscreen (PD-1). Emma walks at a comfortable
  pace, the notice distance is unchanged, and the greeting cooldown behaves as explained (PD-5).
- **AC-12:** Text is readable in window and fullscreen. Volume controls work. Art and audio are
  free and credited.
- **AC-13:** The release build runs from a fresh clone. The suite and boot smoke pass.
- **AC-14:** Natural playtime is measured and logged, whatever it is.

## 11. Coordination: how every chat stays on this plan

**Before planning or building, every new lane reads:**

1. `CLAUDE.md` (loaded automatically).
2. **This file**: all of it, especially its own lane row (§7), §0 and the ACs it serves (§10).
3. The owner-decision specs [`06`](specs/06-owner-decisions-2026-11-16.md) and
   [`07`](specs/07-owner-decisions-2026-11-16.md), [`08`](specs/08-owner-decisions-2026-12-03.md), [`09`](specs/09-owner-decisions-2026-12-07.md) and [`10`](specs/10-owner-decisions-2026-12-07.md), the art-direction spec [`05`](specs/05-art-direction.md) (for anything visual, and for the art lane's whole scope), and the other specs its lane row and §3 cite (01 and 04 always).
4. [`workflow/lanes.md`](workflow/lanes.md): ownership (§3), contracts (§4, §6), and the shared
   interface (§11) if it touches it.
5. [`GAME_DESIGN.md`](GAME_DESIGN.md), plus the [`DECISIONS.md`](DECISIONS.md) and
   [`OPEN_QUESTIONS.md`](OPEN_QUESTIONS.md) rows it cites.
6. `docs/lanes/<lane>.md` for its own lane, and the notes of the lanes it builds on.

**Plan alignment line (06 §4.5).** The first line under the title of every
`docs/features/<slug>/design.md`:

```
Plan alignment: mvp-plan @ <sha> · serves AC-n, AC-m · beats <n> · pending: PD-x (or none)
```

`<sha>` is the newest commit that touched the planning docs when the lane read them:
`git log -1 --format=%h origin/main -- docs/mvp-plan.md docs/specs docs/workflow/lanes.md CLAUDE.md`.
The PR description repeats the line.

**At every phase boundary** (before plan, before build, before QA, before ship) (06 §4.4):

1. `git fetch origin`, then
   `git diff --stat <sha> origin/main -- docs/mvp-plan.md docs/specs docs/workflow/lanes.md CLAUDE.md docs/GAME_DESIGN.md`.
2. If that shows changes, reread them and update the alignment line's `<sha>`.
3. Merge `origin/main` into the lane when the changes affect the lane, when integration needs it
   (a dependency merged, a seam changed), and always before `/ship`. Then run the appropriate
   checks (suite; boot smoke when scenes or boot change).
4. **Escalate** (stop and ask the owner) when the changes conflict materially with the lane's
   approved scope or a contract it relies on.

**Keeping progress, dependencies and decisions in step:**

- **Progress:** each lane's `state.json` and `progress.md`. Cross-lane status is in
  `DEV_STATUS.md`, updated before `/ship` and at each merge (the post-merge docs commit). This
  plan holds no status.
- **Dependencies:** the §7 "Needs" column is the only dependency list. The planning chat checks
  it against `main` before handing out a lane prompt.
- **Decisions:** `DECISIONS.md` rows `planned (<slug>)` on the branch, flipped to `active` at merge.
  Ids are claimed on commit, and whoever merges second renumbers (lanes.md §7). Gameplay
  questions go to `OPEN_QUESTIONS.md` with a reversible assumption. Owner decisions go into a
  spec (never edited) and this plan's labels.
- **Cross-lane requests:** in `docs/lanes/<lane>.md`. A change to a §11 seam is a contract change
  (lanes.md §6) and is listed in both lanes' notes.
- **Changing this plan:** only a planning chat changes it, on `main`, with the owner's approval.
  Lanes propose changes by stopping and asking.

## 12. Done so far (details in DEV_STATUS)

foundation (PR #1), dialogue-m1 (PR #2), puppy-m1 (PR #3), world-m1 (PR #4), npc-m1 (PR #5),
display-fill (PR #6), npc-m2 (PR #7), art-pass-1 PR 1, the import proof (PR #8), encounter-emma-cooper (PR #9,
Slice A), world-m2 (PR #10), puppy-m2 (PR #11), art-pass-1 PR 2, the art integration (PR #12) and exports-e1 (PR #14, the
E1 and E2 development-build checks) are merged. opening-flow (PR #15) is in review. Before 2026-11-16 this file held a 15-milestone list for a
15–20-minute first day. §7 replaces it. npc-m5 (background residents) is future work.

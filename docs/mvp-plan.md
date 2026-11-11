# MVP implementation plan

_Last updated: 2026-11-11. Spec 01 §9 deliverable 3._

**MVP target:** one complete first day, about 15–20 minutes of play (01 §1), due **early
December 2026**. Opening → home → walk with dog-owner encounters → return home (01 §3).
Solo developer, parallel Claude lane chats, one `/pipeline` feature per milestone on
`feat/<slug>` in its own worktree (D-005). Status per milestone lives in
[`DEV_STATUS.md`](DEV_STATUS.md). Ownership details live in `docs/workflow/lanes.md`
(foundation T14).

## Order and dependencies

```
foundation
  ├─► world-m1 ───────────┐
  ├─► puppy-m1 ───────────┤
  └─► dialogue-m1 ──┬─────┤
                    ▼     │
             npc-m1 → npc-m2
                    │     │
                    ▼     ▼
           encounter-emma-cooper   (needs puppy-m1, dialogue-m1, npc-m2)
                    │
                    ▼
             npc-m3 → npc-m4 → npc-m5
  opening-flow  (after world-m1, puppy-m1, dialogue-m1; parallel with encounter / npc)
  art-pass-1    (sourcing can start after foundation; integration after world-m1)
                    ▼
           day-flow integration → exports → playtest
```

- **At most three lanes in parallel** (design §5 risk 2).
- **npc lane milestones follow spec 03 §13 order (M1–M5).** M1–M2 come before the encounter
  (D-016). Spec 03 M3 says Emma's "first conversation and greeting use the existing encounter
  system", so npc-m3 follows `encounter-emma-cooper`. M4 and M5 follow M3.
- Gameplay that isn't specified yet stays a placeholder behind a reversible assumption. See
  [`OPEN_QUESTIONS.md`](OPEN_QUESTIONS.md).

## Milestones

### 1. foundation (done, merged to `main` in PR #1, 2026-11-09)
- **Goal:** the shared spine: project config, four autoloads, core contracts, data models,
  graybox house ↔ neighborhood, headless tests, docs (01 §6 Tasks A–E).
- **Owns:** `project.godot`, `scripts/core/`, `tests/run_tests.gd`, `tests/test_case.gd`,
  initial `scripts/world/`, `scripts/puppy/`, `scripts/dialogue/`, `data/`, `scenes/`, `docs/`.
- **Depends on:** nothing.
- **Done:** suite + boot smoke green. Manual play checklist passes (DEV_STATUS). Docs + ADRs
  + lanes/prompts written. Merged to `main` by the owner.

### 2. world-m1 (done, merged to `main` in PR #4, 2026-11-11)
- **Goal:** the first real layouts of the home and neighborhood (01 §2D), routine locations
  for spec 03 (bench, park entrance, porch with plants, walking-path loop, 03 §2) as map
  markers, interactable markers for the toy basket, bed and leash, and a camera focus/zoom
  helper for encounters (02 §2).
- **Owns:** `scripts/world/`, `data/maps/`, `data/scenes.json`, `scenes/world/`, `tests/world/`.
- **Depends on:** foundation.
- **Done:** maps validate and every spawn reaches every walkable cell (existing map tests).
  Markers are named for the npc and encounter lanes. Camera helper tested.
- **Merged:** a cozy 14×10 home with all four props as Interactables (`dialogue_id =
  interaction_id`), a 48×28 neighborhood with a park and `area:encounter` Rect2i(28,15,18,10),
  the 8 `waypoint:` markers agreed with npc-m1 (D-035), per-prop tiles (D-034) and the encounter
  camera focus helper (D-036). The owner approved the layouts as the initial playable version;
  their visual feel is reviewed in playtesting and refined in art-pass-1. Contracts and cells:
  `docs/lanes/world.md`.

### 3. puppy-m1 (done, merged to `main` in PR #3, 2026-11-10)
- **Goal:** a lightweight puppy FSM with Follow and Idle and one or two simple context
  reactions (01 §5). Temperament shows through behavior, not success odds (01 §2C, 02 §11).
  Externally drivable dogs (NPC dogs reuse the same movers and trail-follow).
- **Owns:** `scripts/puppy/`, `scenes/actors/dog/`, `data/puppy/temperaments.json` (flavor),
  the `follow` section of `data/balance/puppy.json`, `tests/puppy/`.
- **Depends on:** foundation.
- **Done:** FSM transitions unit-tested, puppy idles when the player stops, no change to
  `PuppyState`'s contract without the protocol.

### 4. dialogue-m1 (done, merged to `main` in PR #2, 2026-11-10)
- **Goal:** data-driven, handcrafted, branching, personality-driven dialogue (01 §4, 04 §1–2):
  natural lines, optional questions, contextual observations, conditions on puppy state and
  flags, and effects through `PuppyState.apply` / `GameState.set_flag`. No LLM. Ready for
  spec 03 memory-aware variants. Authors the Day 1 gate content: the food bowl and leash set
  `day1.fed_puppy` / `day1.has_leash`, plus the front-door hint lines (04 §3, A-008). It plugs in
  through `UI.set_dialogue_handler`, and Interactables get `dialogue_id`s. Presentation stays
  separate from logic. Optional restyle of the dialogue box.
- **Owns:** `scripts/dialogue/`, `scenes/ui/`, `data/dialogue/`, `tests/dialogue/`.
- **Depends on:** foundation.
- **Done:** a branching sample plays from data. Conditions and effects are unit-tested. The
  food bowl and sign use real dialogue ids. The leash and door-hint dialogue exist as data
  (wired when world-m1 / opening-flow add their Interactables). No LLM.
- **Merged with one owner-approved deviation:** the food bowl and sign keep an empty
  `dialogue_id` on `main`. world-m1 sets the ids, because world scenes are that lane's paths.
  Tests cover the real scenes with the id set. Requests: `docs/lanes/dialogue.md`.

### 5. npc-m1: NPC routines with one NPC (03 §13 M1) (done, merged to `main` in PR #5, 2026-11-11)
- **Goal:** one NPC with a short waypoint route, idle and walking states, collision handling
  (pause/retry, never push), and pause/resume when approached (03 §6, §7).
- **Owns:** `scripts/npc/`, `data/npcs/`, `tests/npc/`.
- **Depends on:** dialogue-m1 (D-016). Uses world-m1's `waypoint:` markers (on `main` since
  PR #4, D-035).
- **Done:** the NPC walks its route without visible teleporting or getting stuck, stops while
  talking, and resumes. Routine FSM unit-tested.
- **Merged:** Emma on world-m1's markers, spawned by an `NpcDirector` that Main installs (D-039),
  re-registering after a failed transition (D-038). Lane notes: `docs/lanes/npc.md`.

### 6. npc-m2: persistent NPC memory + conditional repeat dialogue (03 §13 M2)
- **Goal:** stable NPC ids, event recording into `GameState.npcs` (emitting
  `Events.npc_event_recorded`), a world-phase setter (`Events.world_phase_changed`),
  save/load integration as far as OQ-G6 allows, and memory-aware dialogue variants with
  fallbacks (03 §4, §8).
- **Owns:** `scripts/npc/`, `data/npcs/`, and memory conditions in `data/dialogue/`
  (coordinate with the dialogue lane).
- **Depends on:** npc-m1.
- **Done:** a second meeting uses a different line, and memory survives scene changes and a
  `to_dict()/from_dict()` round trip. A repeatable test method exists for first vs repeat
  meetings (03 §14, OQ-D2).

### 7. encounter-emma-cooper (spec 02)
- **Goal:** the reusable encounter state machine (AVAILABLE → … → COMPLETE, 02 §4), distance
  zones (02 §5, metric per OQ-D1), contextual actions (Space, 02 §6), observation (Q, 02 §7),
  and the full Emma & Cooper encounter as data (02 §8–§13), recorded once with
  `record_encounter`.
- **Owns:** `scripts/encounter/`, `data/encounters/`, `tests/encounter/`.
- **Depends on:** puppy-m1, dialogue-m1, npc-m2.
- **Done:** all 12 items of 02 §14. Each outcome branch is testable without replaying the
  game (debug shortcut or test scene). No farming.

### 8. npc-m3: Emma + Cooper integration (03 §13 M3)
- **Goal:** Emma and Cooper move together (Cooper on a leash through `TrailFollow`), the
  first conversation uses the encounter system, the outcome is recorded, Emma resumes or
  changes routine, and **a second interaction references the first** (03 §12 validation
  scenario).
- **Depends on:** encounter-emma-cooper.
- **Done:** the 03 §12 Emma repeat scenario plays end to end for each remembered outcome.

### 9. npc-m4: Mrs. Wilson pedestrian, Alex if time (03 §13 M4)
- **Goal:** a pedestrian with no dog, on the shared interaction and memory systems (03 §9).
- **Depends on:** npc-m3.
- **Done:** at least one dog-less pedestrian interaction that remembers its outcome (03 §14).

### 10. npc-m5: background residents (03 §13 M5)
- **Goal:** about 4–6 lightweight residents with short routes and occasional bubbles that
  don't block critical paths (03 §2).
- **Depends on:** npc-m4.
- **Done:** residents never block a door, spawn or encounter area. Any interactable resident
  has a stable id.

### 11. opening-flow
- **Goal:** the main menu, character creation (presets, name, clothing colors), puppy
  selection (breed, fur, name), arrival, first puppy interaction, home exploration with
  required feeding, and the leash → walk (01 §3 steps 1–7). It replaces `main.gd`'s
  debug quick-start `_ready()`, keeping its startup order: `WindowFit.fit(get_window())` first
  (display-fill, D-037), then `_install_dialogue()` (D-031) and `_install_npcs()` (D-039) before
  the first scene transition.
- **Owns:** `scripts/menus/`, `scenes/main/` (main.gd's `_ready`), `data/player/`.
- **Depends on:** world-m1, puppy-m1, dialogue-m1.
- **Done:** New Game reaches the neighborhood through the opening steps. Choices land in
  `GameState.player` / `GameState.puppy`. Day 1 soft gate (04 §3, A-008): the front door
  opens only once `day1.fed_puppy` and `day1.has_leash` are set, and otherwise plays the hint
  dialogue. Other home activities stay optional (04 §4).

### 12. art-pass-1
- **Goal:** first free-art pass that follows [`visual-direction.md`](visual-direction.md):
  tiles for home and neighborhood, 16×32 characters for the four presets, a 16×16 dog base
  with fur palette swaps, and a UI font. Imported through the editor.
- **Owns:** `assets/`, the replacement for `scripts/world/placeholder_tileset.gd`, actor
  visuals.
- **Depends on:** foundation (contract). Integration needs world-m1.
- **Done:** maps render with real tiles, sprites animate in four directions, credits are
  recorded, and the suite and boot smoke still pass from a fresh clone (OQ-D6).

### 13. day-flow integration
- **Goal:** one coherent first day: world phases (03 §12), encounters you can skip, return
  home, and the puppy's end-of-day reaction (01 §3 step 9, OQ-G4).
- **Owns:** integrator (cross-lane wiring).
- **Depends on:** opening-flow, npc-m3 (at least), encounter-emma-cooper. Later npc
  milestones and art as available.
- **Done:** a full playthrough of about 15–20 min with no debug shortcuts.

### 14. exports
- **Goal:** export presets for web (single-threaded) and macOS/Windows (OQ-D3).
- **Owns:** `export_presets.cfg` (integrator). Never commit export credentials (CLAUDE.md).
- **Depends on:** day-flow integration. Export templates must be installed first.
- **Done:** a web build and one desktop build run the full day.

### 15. playtest
- **Goal:** class playtest of the MVP build. Collect feel and readability feedback (OQ-D7,
  OQ-D8, OQ-D9) and gameplay questions for the design team.
- **Depends on:** exports.
- **Done:** feedback logged into OPEN_QUESTIONS / DECISIONS.

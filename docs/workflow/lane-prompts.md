# Lane prompts

_Written by foundation T14, 2026-11-06, from the approved lane plan, updated for what the
foundation built and for spec 03 (v2)._

Copy-paste openers for lane chats. Start each chat in the main checkout,
`~/dev/puppy-companion-rpg`, and paste **the shared preamble plus one lane prompt**. Use a
fresh chat per milestone (`lanes.md` §1). Ownership, contracts and conventions are in
[`lanes.md`](lanes.md), which every prompt relies on. Milestone order and dependencies:
[`mvp-plan.md`](../mvp-plan.md) and `lanes.md` §2.

Before opening a lane chat, check that its dependencies are merged to `main`
([`DEV_STATUS.md`](../DEV_STATUS.md) milestone table) and that no more than three lane chats
are running.

## Opening paragraph for every new implementation chat (first-outing plan, 2026-11-16)

**Use this paragraph.** It replaces the shared preamble plus lane prompt below for new lanes.
Paste it into a new chat in the main checkout, with `<slug>` and `<lane>` filled in from
[`mvp-plan.md` §7](../mvp-plan.md). The older prompts below are background reference, and the
plan wins wherever they differ.

```
This chat implements one lane of Puppy Companion RPG: <slug> (<lane> lane). We're in the main checkout ~/dev/puppy-companion-rpg on main. Before scoping, read CLAUDE.md's North star and everything docs/mvp-plan.md §11 lists: the whole plan (your row in §7, the pending decisions in §0, the acceptance checks you serve in §10), the owner-decision specs docs/specs/06-owner-decisions-2026-11-16.md and docs/specs/07-owner-decisions-2026-11-16.md plus the specs your row cites, docs/workflow/lanes.md (ownership §3, contracts §4/§6, shared interface §11), docs/GAME_DESIGN.md and docs/lanes/<lane>.md. Start design.md with the plan alignment line (Plan alignment: mvp-plan @ <sha> · serves AC-… · beats … · pending: …) and repeat it in the PR. Build only your lane's paths and your row's scope. Treat [pending] items as undecided. At every phase boundary, check origin/main as §11 says. Stop and ask on any material scope or contract conflict. I approve design.md and progress.md, and after that you run uninterrupted per CLAUDE.md, with QA per mvp-plan §9. Now run /pipeline <slug>.
```

## Shared preamble (prefix to every lane prompt)

```
Project: Puppy Companion RPG, Godot 4.7.2, GDScript only. Repo: ~/dev/puppy-companion-rpg
(main checkout). Run `/pipeline <slug>` from there with the slug below. It creates the
worktree ../puppy-companion-rpg-<slug> on branch feat/<slug> and moves this chat into it
(CLAUDE.md "Pipeline in this project"). Work only in that worktree. Never create a second one.
Godot binary: /Applications/Godot.app/Contents/MacOS/Godot

Before anything, read: CLAUDE.md, docs/mvp-plan.md (authoritative, §11 lists the reading),
docs/specs/06- and 07-owner-decisions-2026-11-16.md, docs/workflow/lanes.md, docs/GAME_DESIGN.md,
docs/DECISIONS.md, docs/OPEN_QUESTIONS.md, docs/technical-design.md (§3 module map), the specs
named in your lane prompt (always docs/specs/01-technical-handoff.md and
docs/specs/04-owner-decisions-2026-11-09.md), and
docs/lanes/<lane>.md if it exists (notes from earlier milestones in your lane).

Rules:
- Own only your paths (lanes.md §3). Never edit project.godot or add an autoload.
  scripts/core/ and the cross-lane seams in lanes.md §4 change only through the
  contract-change protocol (lanes.md §6): the smallest additive change, with tests, listed
  under "Contract changes" in docs/lanes/<lane>.md and in the PR description.
- Conventions (CLAUDE.md, lanes.md §8): no class_name (preload consts), logic in RefCounted
  classes and thin nodes, deterministic (no RNG in core logic), loaders validate before side
  effects and report through get_errors(). Tests live in tests/<lane>/test_*.gd, extend
  tests/test_case.gd, put a frame/time budget on every await, inject a fresh SceneRouter/UI
  for anything that loads a world with Interactables, and restore GameState.
- Run the suite before asking to commit, and the boot smoke when scenes or boot change:
    perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . -s tests/run_tests.gd
    perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . --quit-after 300
- Sync docs (CLAUDE.md "Sync docs"): add DECISIONS.md rows on your branch in the same task as
  the decision (status `planned (<slug>)`), add OPEN_QUESTIONS.md entries when a question
  comes up, and update DEV_STATUS.md before /ship. docs/GAME_DESIGN.md is owned by the design
  team: never change it. Don't finalize gameplay that spec 01 §8 reserves for the design team.
  Make a reversible assumption, record it in DECISIONS.md, and put the question in
  OPEN_QUESTIONS.md.
- Keep running notes in docs/lanes/<lane>.md: assumptions, contract changes, requests to other
  lanes (map markers, dialogue ids). They feed DECISIONS.md at merge.
- Art: placeholders only (the art lane excepted). Anything real must be strictly free (CC0
  preferred, CC-BY credited) and follow the sprite-sheet contract in docs/visual-direction.md.
- Milestone mode (CLAUDE.md "Pipeline in this project"): I approve the design and then the
  plan. After that, commit each verified task without asking, run QA per mvp-plan §9, and
  /ship opens the PR when both say SHIP. Stop on the listed stop conditions. I review the PR
  and merge it.
```

## 1. World lane

```
<preamble>
Lane: world. Slug: world-m1. Specs: 01 (§2D, §3), 02 (§2, §5), 03 (§2 routine locations).
Owns: scenes/world/, scripts/world/, data/maps/, data/scenes.json,
tools/make_placeholder_tiles.gd, assets/tiles/placeholder_tiles.png, tests/world/,
tests/fixtures/maps/.
Goal: the first real layouts on the foundation's ASCII-map setup (data/maps/*.json +
world_map.gd + the runtime tile table in placeholder_tileset.gd, D-022).
- Home: one room, warmer and denser than outside. Interactable nodes for the food bowl (exists),
  toy basket, bed and the leash by the front door, on their object:* markers. Each sets
  dialogue_id = its interaction_id (house.food_bowl, ...) and keeps short placeholder lines.
  No care logic here: the dialogue lane supplies the dialogue (lanes.md §5).
- Neighborhood: sidewalks, road, 3–4 houses, trees, a small park, and the open area marked
  area:encounter (document its cells for the encounter lane). Add spec 03 §2 routine
  locations as named markers: park bench, park entrance, a porch with plants, a walking-path
  loop. Name them for the npc and encounter lanes and list them in docs/lanes/world.md.
- Doors both ways through data/scenes.json and SceneRouter spawns (D-023). A new area = scene +
  map + registry entry.
- Camera: a focus/release helper in scripts/world/ for encounters (frame a few points, optional
  zoom). It drives the core FollowCamera: call refresh() after any zoom change, and follow() the
  player again on release. Integer zoom only unless OQ-D7 says otherwise.
- New tile ids go in the TILES table. Regenerate the reference PNG with
  tools/make_placeholder_tiles.gd (a test fails while it is stale).
Watch out: tests/core/test_interactable.gd (exactly one graybox Interactable per scene, with
no dialogue_id, bowl at (10,1)) and tests/core/test_main_boot.gd (hand-written walk
coordinates) pin the graybox layout. Update them on your branch and list that under
"Contract changes".
Done when: both maps validate, every spawn reaches every walkable cell (existing tests in
tests/world/test_ascii_map.gd), collisions are correct, transitions work both ways, markers
are named and documented, the camera helper is tested, and the suite and boot smoke pass.
Depends on: foundation. Relevant: D-020, D-022, D-023, D-025, A-006, OQ-D7, OQ-G12.
```

## 2. Puppy lane

```
<preamble>
Lane: puppy. Slug: puppy-m1. Specs: 01 (§2B, §2C, §5), 02 (§9, §11), 03 (§10, §14), 04 (§5:
exact stat balancing stays provisional).
Owns: scripts/puppy/, scenes/actors/dog/, data/puppy/ (breeds.json, temperaments.json),
data/balance/puppy.json (the `follow` section; `stats` numbers only on design-team input),
tests/puppy/.
Goal: replace the foundation's placeholder follower with a dog controller + small FSM (Follow,
Idle, one or two context reactions) driven by GameState.puppy.
- Follow reuses TrailFollow (scripts/puppy/trail_follow.gd, D-024): trail the leader's
  previous cells, never more than leash_max (follow.leash_max, provisional), never into the
  leader's cell. Keep its public API stable: the npc lane binds NPC dogs to their owners with
  it (lanes.md §4).
- Idle flavors per temperament from temperaments.json `flavor` (curious wanders 1 tile and
  sniffs, cautious stays adjacent, playful hops). Temperament changes flavor, never success
  (01 §2C, 02 §11).
- Placeholder emotes ("?", "!", "...") above the sprite (UI.bubble or your own node).
- describe() -> String: a short behavior observation that matches the current state (for the
  encounter lane's Q observe).
- Externally drivable: the same controller must run an NPC dog (Cooper) with behaviors driven
  by code. Expose approach / hold / retreat / react(kind) as hooks, but don't build them out.
  Anything bigger goes into a later puppy milestone the integrator adds to mvp-plan.md first.
- Main boots the puppy with attach_to_player(router) and refresh_color(db). Keep those (or
  update main.gd's call as a listed contract change).
- breeds.json is yours (D-028). Its keys are validated by ContentDB (core, D-019), so a shape
  change such as the art lane's per-fur palette ramp (OQ-D12) is a contract change.
Done when: FSM transitions are unit-tested, the puppy idles when the player stops and follows
through both maps and doors, no PuppyState contract change without the protocol, and the suite
and boot smoke pass.
Depends on: foundation. Relevant: D-012, D-014, D-019, D-024, A-002, A-007, OQ-D9, OQ-D10,
OQ-D12, OQ-G1, OQ-G8, OQ-G14 (leash carried or attached).
```

## 3. Dialogue lane

```
<preamble>
Lane: dialogue. Slug: dialogue-m1. Specs: 01 (§3 steps 4–7, §4), 02 (§3, §12), 03 (§8), 04.
Owns: scripts/dialogue/, scenes/ui/, data/dialogue/, tests/dialogue/.
Goal: a data-driven, handcrafted, branching, personality-driven dialogue system. No LLM
(spec 04 §1). Natural lines with optional questions, contextual observations, and room for
future NPC memory (04 §2).
- JSON dialogue graphs in data/dialogue/: nodes with speaker, text, choices, conditions on
  GameState (puppy stats, flags) and effects (PuppyState.apply, GameState.set_flag). Loader
  follows D-027 (validate first, get_errors()).
- A DialogueRunner as RefCounted, with no UI dependency, unit-tested.
- Plug in through the seam: UI.set_dialogue_handler(func(dialogue_id, source) -> bool). Return
  true when you ran the dialogue. Otherwise the Interactable's placeholder lines play. Present
  through UI.say / say_lines / choose (choices via 1–4 or arrows + Enter). ui.gd is core: change
  it only through the protocol.
- Presentation stays separate (01 §4). You may restyle scenes/ui/dialogue_box.tscn but keep
  the dialogue_box.gd method set ui.gd calls (show_line, hide_line, show_choices, set_cursor,
  hide_choices). Readability and font: OQ-D8.
- Content: placeholder dialogue for the home objects (feeding required and applies provisional
  effects; play, rest and everything else optional, 04 §4). Day 1 soft gate (04 §3, A-008):
  the food bowl sets flag `day1.fed_puppy` and the leash sets `day1.has_leash` (effects via
  GameState.set_flag), and the front-door hint dialogue `house.front_door.hint` has variants
  for food missing, leash missing and both missing (wording open, OQ-G13). The gate itself is
  opening-flow's. keyed by the world Interactables' ids (house.food_bowl,
  ...). You never edit world scenes: the world lane sets dialogue_id = interaction_id (lanes.md
  §5). List any ids you need in docs/lanes/dialogue.md. Also the first puppy interaction (kneel
  / call / give space, slight temperament variation).
- Leave room for memory-aware variants (03 §8, the npc lane adds them in npc-m2). The variant
  priority order is open (OQ-G9): don't hard-code one.
- NPCs (actors, proximity bubbles) belong to the npc lane, not this one.
Done when: runner tests cover branching, conditions, effects and flags; a branching sample plays
from data; the food bowl and sign (the Interactables already on main) talk through the handler;
the leash, other home objects and door hints exist as data, keyed by ids listed in
docs/lanes/dialogue.md for world-m1 / opening-flow to wire; the suite and boot smoke pass.
Depends on: foundation. Relevant: D-003, D-025, D-027, A-005, A-008, OQ-D8, OQ-G9, OQ-G13,
OQ-G14.
```

## 4. NPC lane

```
<preamble>
Lane: npc. Slugs, one chat each, in order: npc-m1, npc-m2, then (after encounter-emma-cooper
merges) npc-m3, npc-m4, npc-m5. Spec: docs/specs/03-npc-memory-routines.md (all of it), plus
01 §4 and 02 for Emma & Cooper.
Owns: scripts/npc/, data/npcs/, scenes/actors/npc/ (new), tests/npc/.
Out of scope (spec 03 §15), never build: LLM-generated NPC dialogue, complex long-term NPC
planning, full day/night simulation, procedural personalities, advanced social network
simulation, NPC-to-NPC relationships, fully autonomous animal AI, dynamic quest generation.
Build on these foundation contracts (lanes.md §10, D-012), no new autoloads (D-004):
- GameState.npcs (npc_id -> memory record; you own the record shape: met, learned names,
  interaction count, last outcome, event tags, relationship, puppy familiarity) and
  GameState.world_phase (one of GameState.WORLD_PHASES, default FIRST_EXIT). Both serialize
  through to_dict()/from_dict() and reset in new_game().
- Events.npc_event_recorded(npc_id, tag) and Events.world_phase_changed(phase) are declared but
  never emitted (A-001). Your writers emit them. Put them in a RefCounted helper in scripts/npc/.
  A setter on GameState itself is an additive contract change (lanes.md §6).
- Movement: each NPC actor has a GridMover driven by try_step(dir). It ignores player input
  locks, and a blocked step only turns (pause/retry, never push, 03 §6).
- A dog on a leash: a second actor bound with TrailFollow.bind(owner_mover, dog_mover). The
  dog controller comes from the puppy lane.
- Talking: an Interactable child with follow_owner_cell = true, so the player finds a moving NPC
  at its current cell (03 §7). Dialogue goes through UI.play_dialogue, which calls the dialogue
  lane's UI.set_dialogue_handler handler; memory-aware variants are data and conditions you
  coordinate with the dialogue lane (03 §8).
- NPC-initiated greetings: UI.bubble(node, text) tracks the node and never locks input.
- Routes and spots: map markers from the world lane (data/maps/, request new ones in
  docs/lanes/npc.md). NPC definitions are JSON in data/npcs/ (D-003), loaded per D-027.
Milestones (mvp-plan.md, D-016):
- npc-m1 (03 §13 M1): one NPC, short waypoint route, idle and walking states, collision
  handling, pause/resume when approached. Done: walks without teleporting or getting stuck,
  stops while talking, resumes; routine FSM unit-tested.
- npc-m2 (M2): stable NPC ids, event recording, world-phase setter, save/load as far as OQ-G6
  allows (to_dict/from_dict, A-004), conditional repeat dialogue. Done: a second meeting uses a
  different line, memory survives scene changes and a to_dict()/from_dict() round trip, and a
  repeatable test method exists for first vs repeat meetings (03 §14, OQ-D2 is yours).
- npc-m3 (M3, after encounter-emma-cooper): Emma and Cooper move together, the first
  conversation uses the encounter system, the outcome is recorded, Emma resumes or changes
  routine, a second interaction references the first (03 §12). Done: the 03 §12 repeat scenario
  plays end to end for each remembered outcome.
- npc-m4 (M4): Mrs. Wilson, a pedestrian with no dog, on the shared systems (Alex if time).
- npc-m5 (M5): about 4–6 lightweight background residents that never block a door, spawn or
  encounter area.
Gameplay that is open stays a reversible assumption: relationship formula (OQ-G7), puppy
familiarity (OQ-G8), dialogue-variant priority (OQ-G9), NPC dialogue and personalities (01 §8).
Depends on: dialogue-m1 (npc-m1); see the milestone list for the rest. Relevant: D-003, D-004,
D-012, D-016, D-024, D-025, D-027, A-001, A-004, OQ-G5–G10, OQ-D2.
```

## 5. Encounter lane

```
<preamble>
Lane: encounter. Slug: encounter-emma-cooper. Specs: docs/specs/02-encounter-spec-v1.md (all),
01 (§3 step 8, §5), 03 (§4, §12, §14 for what npc-m3 builds on top).
Owns: scripts/encounter/, data/encounters/, scenes/debug/encounter_test.tscn (new),
tests/encounter/.
Goal: implement spec 02 fully.
- A reusable EncounterMachine as RefCounted with explicit states AVAILABLE, CONVERSATION,
  GREETING, CONTEXT_DECISION, RESOLUTION, COMPLETE, unit-tested.
- Zones from dog-to-dog grid distance, thresholds in data (A-003). The metric is your call
  (OQ-D1): WorldGrid.manhattan or WorldGrid.chebyshev. Record it in DECISIONS.md.
- Observe (Q): emit Events.observe_requested and show the puppy's describe() (puppy lane) as an
  observation (UI.toast or dialogue). Contextual actions (Space): a menu (UI.choose) showing
  only valid actions. Handle the observe/actions keys in your own node's _unhandled_input; the
  UI facade keeps _input.
- Outcomes POSITIVE_GREETING / CALM_OBSERVATION / SUCCESSFUL_INTERVENTION / OVERWHELMED,
  applied once through GameState.record_encounter (it refuses a completed id: no farming) and
  PuppyState.apply with provisional numbers.
- Emma & Cooper are pure data in data/encounters/emma_cooper.json. Spawn cells come from the
  world lane's area:encounter and markers, not from nodes in world scenes. Cooper is an NPC dog
  on a leash (npc lane actors, TrailFollow, the puppy lane's controller).
- Use your own input-lock reason (e.g. "encounter") and pop exactly what you push (D-018).
  Camera focus through the world lane's helper. Zoom needs FollowCamera.refresh() (OQ-D7).
- Deterministic, no randomness. scenes/debug/encounter_test.tscn plus debug keys to start each
  branch with a chosen puppy temperament and stats, so every branch is testable without
  replaying the game (02 §14).
- Boundaries (02 §15): no LLM dialogue, combat, aggression meters, timed reaction challenges
  or complicated physics.
Done when: all 12 items of 02 §14 hold, each outcome branch is reachable from the test scene,
no farming, and the suite and boot smoke pass.
Depends on: puppy-m1, dialogue-m1, npc-m2. Relevant: D-012, D-014, D-018, D-020, A-003, A-007,
OQ-D1, OQ-D7, OQ-D10, OQ-G1, OQ-G5.
```

## 6. Opening lane

```
<preamble>
Lane: opening. Slug: opening-flow. Specs: 01 (§2A, §2B, §3 steps 1–7, §6 Task E), 04 (§3–4).
Owns: scripts/menus/, scenes/menus/ (new), scenes/main/, the _ready() boot body of
scripts/core/main.gd, data/player/, tests/opening/.
Goal: replace main.gd's debug quick-start _ready() (D-026) with the opening sequence.
- Main menu: New Game, Continue (disabled until save/load is in scope, OQ-G6), Settings stub,
  Quit.
- Credits (spec 05 §4.7): add a Credits entry to the main menu and to the pause menu, reachable by
  keyboard alone. It opens the art lane's credits panel (the art lane supplies the panel and the
  attribution text and builds no menus). Coordinate through `docs/lanes/art.md`.
- Character creation: 4 presets, name, clothing colors (placeholder recolor now; the art lane's
  palette swap later). Puppy selection: breed, fur color and name (01 §3 step 3), read through
  ContentDB (breeds.json is the puppy lane's, D-028; ask there for content changes).
  Temperament is assigned independently of breed and appearance (01 §2C). The spec doesn't say
  how, so make a reversible assumption and raise it in OPEN_QUESTIONS.md.
- Write GameState.new_game(profile, puppy), then SceneRouter.go_to into the home arrival, then
  arrival, the first puppy interaction and home exploration with feeding and leash (01 §3 steps
  4–7) using the dialogue lane's data.
- Leaving home, Day 1 soft story gating (spec 04 §3, A-008): the front door opens only once
  `day1.fed_puppy` and `day1.has_leash` are set. Otherwise it plays the dialogue lane's
  `house.front_door.hint` instead of `go_to`. Other home activities stay optional (04 §4).
- Keep Main thin, and keep its injectable router and the booted signal, or update
  tests/core/test_main_boot.gd on your branch and list it under "Contract changes". Keep a
  quick way for tests and debugging to start straight in the house.
- Keep main.gd's startup order when you replace _ready(): WindowFit.fit(get_window()) stays
  the first call (display-fill, D-037; the -- --no-window-fit opt-out keeps working), and
  _install_dialogue() (D-031) and _install_npcs() (D-039) both run before the first
  SceneRouter.go_to, so the dialogue handler and the NPC spawner exist when the first world
  loads. tests/core/test_main_boot.gd checks both installs.
Done when: New Game reaches the neighborhood through the opening steps, choices land in
GameState.player / GameState.puppy, the menus are tested headless, and the suite and boot
smoke pass.
Depends on: world-m1, puppy-m1, dialogue-m1. Relevant: D-008, D-013, D-019, D-026, D-028,
D-031, D-037, D-039, A-006, A-008, OQ-G4, OQ-G6, OQ-G13, OQ-G14.
```

## 7. Art lane

**Current prompt (2026-11-16, spec 05 and art package v1.1 approved, PD-6 settled).** Start the
chat in the main checkout with `/pipeline art-pass-1`. The same text lives outside the repo in
`/Users/ray/dev/puppy-companion-art-work/docs/ART_PASS_1_OPENER.txt`. It replaces the 2026-11-06
art prompt (a first free-art pass; superseded by spec 05 and the package).

```
You are the art lane (slug: art-pass-1) for Puppy Companion RPG. Start in the main checkout (~/dev/puppy-companion-rpg, on main) with /pipeline art-pass-1. One chat for this lane, start to finish. Never write or commit lane files in the main checkout: after the worktree is created, switch into it.

READ FIRST, in this order:
1. CLAUDE.md (north star, commands, pipeline rules, QA rule).
2. docs/mvp-plan.md (section 0, section 6, section 9, section 11, the art-pass-1 row, AC-11/12/13). Your design.md must start with the Plan alignment line.
3. docs/specs/05-art-direction.md. If it is not on main yet, STOP and tell the owner; the content is /Users/ray/dev/puppy-companion-art-work/docs/05-art-direction-DRAFT.md. Then specs 06 and 07.
4. docs/workflow/lanes.md (art row, section 4 contracts, section 6 contract-change protocol), docs/visual-direction.md, docs/lanes/*.md, OQ-D6, OQ-D8, OQ-D11, OQ-D12.

THE ART PACKAGE (version 1.1, verified, outside the repo; do not edit it):
/Users/ray/dev/puppy-companion-art-work/package/   (zip: /Users/ray/dev/puppy-companion-art-work/puppy-rpg-art-package-v1.1.zip)
Read package/docs/ART_PASS_1_HANDOFF.md first: approved decisions, readiness counts, outstanding original artwork, the shared-file change table and the acceptance checks. Then package/manifest/asset_manifest.csv (every item: source, licence, adaptation, readiness, delivered file), package/CREDITS.md, package/MODIFICATIONS.md, package/SOURCING_SCOPE.md. Copy only what you import into assets/ and record each file in CREDITS.md.

APPROVED BY THE OWNER (2026-11-16):
- D1 Adapt ONE Retriever first and stop for the owner's review of its silhouette and animation before Corgi and Beagle. The three breeds must be distinguishable in a same-color silhouette comparison. Labelled Shiba placeholders are fine in development builds; final breed silhouettes are required for release. Required dog poses for the first outing (plan section 6): walk, idle, sit, lie down, excited, uneasy. Sniff and other extra animations are optional or later.
- D2 Cooper stays 16x16 for the first slice; review him beside the finished puppy.
- D3 Shoulder-length hair; keep characters distinct through hair shapes, clothing and colors.
- D4 Trial 2x indoor framing with the designed backdrop and dialogue placement. Final acceptance is an in-game check of movement, scrolling, doors and interactions. Camera-shake investigation stays deferred unless it recurs.
- D5 Monogram 16 for the integration trial; verify longer dialogue, choices, bubbles and emotes in-game.
- D6 Draft props are the base; finish the sofa and care props and review them together in the home.
- D7 An accessible Credits menu with attribution, source, licence link and modification notes. You supply the credits panel and the attribution text; the main-menu and pause-menu entries belong to opening-flow, so coordinate with that lane in docs/lanes/art.md and do NOT build the main or pause menus. End-card credits panel optional.

FIRST TASK, before anything else: the image-import proof (OQ-D6). A tile sheet, a human sheet and the Monogram font must load through actual Godot scene resources from a fresh clone (an art-owned scene such as assets/proof/import_proof.tscn, instantiated by a test; not Image.load_from_file). Then the suite must pass and the boot smoke exit 0 with no ERROR lines. Headless --import hangs here (D-022): find, document and test the import step that works, record it as a decision, and resolve or update OQ-D6. If no reliable path exists, stop and ask; do not add a fallback loader on your own.

RULES:
- Edit only art-owned paths (assets/ with every .png.import, CREDITS.md, the placeholder_tileset.gd replacement, the Body and FacingIndicator child nodes, art sections of visual-direction.md). Everything else (ui.gd, dialogue_box.tscn, dog.tscn and dog_controller.gd, camera and scene data, actor scenes owned by others) goes through the contract-change protocol or a request in docs/lanes/art.md. The handoff lists each one.
- Keep the 16x16 tile, 16x32 human, 16x16 dog contracts and the row order down, left, right, up. Any sprite-size change needs the owner's approval. Do not change breeds.json's shape.
- Outlines: the delivered recolored Shiba placeholder sheets keep the source outline exactly. Distinct breed silhouettes may need redrawn outlines; keep strong visibility (check at actual size) and update the modification credits to say what was redrawn.
- tests/art/ is not in the lanes.md art row: ask the planning chat to register it before relying on it.
- Placeholder art: label it; a release with placeholder art needs the owner's approval.
- Contrast numbers support decisions but never replace checking at actual size.
- STOP AND ASK when: a task is ambiguous, tests stay red after 2 fix attempts, a change is needed outside the plan or another lane's paths, the gitleaks hook fires, QA is not SHIP after 2 fix rounds, or a free-licence question comes up. Never route around the permission layer (no scripted itch.io downloads; browser downloads only, and delete <repo>/.playwright-mcp/ afterwards).
- Commit each verified task. Run the suite before every commit and the boot smoke when scenes or boot code change. Wrap every headless Godot run in perl -e 'alarm 120; exec @ARGV'.
- Keep sourcing files and previews out of the repo.
```

## 8. Integrator (opened only to merge)

```
Project: Puppy Companion RPG, Godot 4.7.2, GDScript only. Repo: ~/dev/puppy-companion-rpg on
main. Godot binary: /Applications/Godot.app/Contents/MacOS/Godot
Read first: CLAUDE.md, docs/workflow/lanes.md, docs/DECISIONS.md, docs/DEV_STATUS.md,
docs/mvp-plan.md.
Role: integrator. You merge and keep main healthy. You never build features.
Branches to process (oldest first): <list of feat/<slug> with open PRs>.
Before the owner merges each PR:
- Ownership check: `git diff --stat main...feat/<slug>` touches only that lane's paths plus
  the contract changes listed in its docs/lanes/<lane>.md and its own sync-doc rows.
- Check each listed contract change against the other active lane branches. Report conflicts;
  contracts win; ask me on any real conflict.
After each merge (I merge on GitHub; `git pull` main first):
- Run the suite and the boot smoke on main:
    perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . -s tests/run_tests.gd
    perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . --quit-after 300
  Both must be green (suite exit 0, smoke exit 0 with zero ERROR lines). If not, stop and tell me.
- Fold docs/lanes/*.md into the sync docs: assumptions and decisions not yet in DECISIONS.md
  get rows, questions go to OPEN_QUESTIONS.md. Renumber colliding DECISIONS ids if needed.
- Flip that milestone's DECISIONS rows from `planned (...)` to `active`.
- Keep the DEV_STATUS.md milestone table (and "what works") current, plus mvp-plan.md if the
  order changed.
- Commit these doc updates on main with my approval and push main (never force-push).
Offer worktree cleanup (`git worktree remove`, `git branch -d`) and confirm before removing
anything.
```

## 2026-12-03 opening prompts: puppy-m2 and world-m2

Both start from the main checkout (`git pull --ff-only origin main` first). `/pipeline <slug>` creates the lane's own worktree
(`../puppy-companion-rpg-<slug>`, branch `feat/<slug>`); switch into it, run the import step once (CLAUDE.md Commands), and never
write lane files in the main checkout. Standard checkpoints: the owner approves `design.md`, then `progress.md`, then reviews and merges the PR.

### puppy-m2 (puppy lane)

```
This chat implements one lane of Puppy Companion RPG: puppy-m2 (puppy lane). We're in the main checkout ~/dev/puppy-companion-rpg on main. Run git pull --ff-only origin main, then /pipeline puppy-m2: it creates ../puppy-companion-rpg-puppy-m2 on feat/puppy-m2. Switch into it, run the import step once (CLAUDE.md Commands), and never write lane files in the main checkout.
Before scoping, read CLAUDE.md and everything docs/mvp-plan.md §11 lists: the whole plan (your row §7 #5, §4 "Puppy behavior" and "Leash", §5 stats, §0, AC-2 and AC-9), specs 06, 07, 08 and 05 (visuals), 01 §2C/§5, 02 §11, 03 §10, docs/workflow/lanes.md, docs/GAME_DESIGN.md, docs/lanes/puppy.md and npc.md (npc-m2's familiarity API). Start design.md with the plan alignment line and repeat it in the PR.
Scope, only what the outing needs: Stress (stays close, "...") and Energy (lies down when idle) outside encounters; Confidence at discoveries; kneel to reassure (E on your puppy lowers Stress, with a cooldown, no Bond); a recognition emote for familiar people and dogs (npc-m2 familiarity); the homecoming poses; and the leash helper (attach / detach / is_attached, a stored flag written only by the helper).
**PENDING, flag it in design.md: PD-4, leash attachment, is NOT decided.** Put it to me as an open decision at the design checkpoint: state the plan's recommendation (the leash clips on when collected, flag leash.attached, a leash line outdoors, following unchanged, day1.has_leash keeps meaning "collected"), the alternatives and what each costs. Build nothing leash-related until I answer.
Spec 08: raw stats and temperament controls stay debug-only (add no stat or temperament UI to the normal game); opening-flow draws the temperament once, not you; starting stats are balanced and evolve through play; values stay provisional. Art-pass-1 is replacing the dog's Body with sprites through a listed contract change: keep the node names, coordinate in docs/lanes/art.md.
I approve design.md and progress.md, then you run uninterrupted with QA per CLAUDE.md. Stop and ask as CLAUDE.md says. Now run /pipeline puppy-m2.
```

### world-m2 (world lane)

```
This chat implements one lane of Puppy Companion RPG: world-m2 (world lane). We're in the main checkout ~/dev/puppy-companion-rpg on main. Run git pull --ff-only origin main, then /pipeline world-m2: it creates ../puppy-companion-rpg-world-m2 on feat/world-m2. Switch into it, run the import step once (CLAUDE.md Commands), and never write lane files in the main checkout.
Before scoping, read CLAUDE.md and everything docs/mvp-plan.md §11 lists: the whole plan (your row §7 #8, §4 "Walk content", §3 beats 2–3, §0, AC-2 and AC-4), specs 06, 07, 08 and 05, 01 §2D, docs/workflow/lanes.md, docs/GAME_DESIGN.md, docs/lanes/world.md. Start design.md with the plan alignment line and repeat it in the PR.
Scope: discoveries as Interactables with dialogue and a puppy reaction (flags walk.discovered.<id>), a park-arrival marker with a moment, and a readable route to the park [plan]. Graybox props are fine: art-pass-1 (feat/art-pass-1b, running) is replacing the tiles through a tile resolver in world_map.gd, so do not touch tile rendering and merge main at every phase boundary. The nine discovery animals are in the art package, but art owns assets/: request any import in docs/lanes/art.md, never copy from the package.
Seams to put in design.md for my approval: the discovery dialogue lives in data/dialogue/ (the dialogue lane's paths, so a listed cross-lane change); the puppy's reaction goes through the puppy lane's react hooks; puppy-m2 (running in parallel) needs a discovery signal for its Confidence effect, so agree the interface with it in docs/lanes/ (lanes.md §11). Never edit the Emma and encounter code paths (npc, encounter).
I approve design.md and progress.md, then you run uninterrupted with QA per CLAUDE.md. Stop and ask as CLAUDE.md says. Now run /pipeline world-m2.
```

## 2026-12-07 opening prompt: opening-flow (refreshed against `main` at 3dd406e)

Unblocked by the merge of puppy-m2 (PR #11, `6b80934`): the leash helper exists and PD-4 is settled (Option A, [spec 09](../specs/09-owner-decisions-2026-12-07.md)). Starts from
the main checkout (`git pull --ff-only origin main` first). `/pipeline opening-flow` creates `../puppy-companion-rpg-opening-flow` on `feat/opening-flow`; switch into it, run the
import step once (CLAUDE.md Commands), and never write lane files in the main checkout. Standard checkpoints: the owner approves `design.md`, then `progress.md`, then reviews and
merges the PR. Art PR 2 (`feat/art-pass-1b`) is in QA and not on `main` yet: its Credits panel, player visuals and OQ-D22 arrive with it. Other lanes whose "Needs" are merged and that
the planning chat may open (at most three chats at once): `npc-m3` and `exports-e1`.

### opening-flow (opening lane)

```
This chat implements one lane of Puppy Companion RPG: opening-flow (opening lane). We're in the main checkout ~/dev/puppy-companion-rpg on main. Run git pull --ff-only origin main, then /pipeline opening-flow: it creates ../puppy-companion-rpg-opening-flow on feat/opening-flow. Switch into it, run the import step once (CLAUDE.md Commands), and never write lane files in the main checkout.
Before scoping, read CLAUDE.md and everything docs/mvp-plan.md §11 lists: the whole plan (your row §7 #6, §3 beat 1, §4 "Opening" and "Leash", §5 stats and the temperament note, §0, AC-1 to AC-4), specs 06, 07, 08, 09 and 05 (§4.7 credits), 01 §2A, §2B, §2C, §3 steps 1–7, 04 §3–4, docs/workflow/lanes.md (§11 and the leash paragraph), docs/GAME_DESIGN.md, docs/lanes/puppy.md (read "puppy-m2 as built" and the published interface), dialogue.md (house.json, puppy.json), art.md (the credits panel and "For opening-flow") and world.md. Start design.md with the plan alignment line and repeat it in the PR.
Scope (mvp-plan §4 "Opening"): main menu (New Game, Settings stub, Credits, Quit; Continue stays disabled, saving is deferred, 07 §1), character creation (4 presets, name, clothing colors), puppy selection (3 breeds x 2 furs, name), a short "just adopted" intro, the first interaction (`puppy.first_meeting`, which sets `day1.met_puppy`), feeding, collecting the leash, the door gate (A-008, hints for food, leash or both), and the outing-goal line. Credits entries in the main and pause menus open the art lane's panel (keyboard reachable). Do not pad the opening (06 §2.9).
**Leash, settled (PD-4 Option A, spec 09, D-068):** after the leash is collected (`day1.has_leash`, which keeps meaning "collected"), call `Leash.attach()` from scripts/puppy/leash.gd. It is refused unless `day1.has_leash` is Bool true. That call is your LAST task. Never write `leash.attached` yourself: leash.gd is the only writer and a test enforces it. day-flow calls `detach()` and the puppy's `play_homecoming()` when the outing is confirmed finished, not you. The outdoor leash line and everything else about the puppy is the puppy lane's.
**Temperament (spec 08, mvp-plan §5): you own the draw, once.** Draw it once when the puppy is created at the start of a new game (from `ContentDB.list_temperaments()`), independent of breed, fur and name, store it on the puppy in `GameState.puppy`, and never re-draw it on load, scene change or restart of the same game. Core logic stays deterministic (D-014): inject the random source and let tests pass a fixed value, including a test that a second call or a reload keeps the first draw. Starting stats are the balanced values already in data/balance/puppy.json (unchanged, provisional). The puppy-selection UI never offers or shows a temperament, no stat UI exists in the normal game, and debug controls stay out of the normal boot.
**First spawn requirement (OQ-D22, tracked as R5):** the player's 16x32 picture covers the cell above their feet, so a puppy placed on `player_cell + UP` is hidden at the start of the first outing. Place the puppy's first cell east, west or below the player, never on the player's cell or the cell above it, and test it. The Credits panel (art PR 2): `assets/credits/credits_panel.tscn` with `open()`, `close()`, signal `closed` and input lock reason "credits"; if it is not on main when you reach the entries, merge main at that phase boundary or stop and ask.
Interfaces to keep: main.gd's `_ready()` boot order (`WindowFit.fit`, `_install_dialogue()`, `_install_npcs()`, `_install_encounters()`, then the first go_to), its injectable `router` and `booted` signal (update tests/core/test_main_boot.gd on your branch and list it under Contract changes if you change them), and a quick way for tests and debugging to start straight in the house. Emma, Cooper, the discoveries and the park arrival are other lanes' code: do not edit them. The kneel to reassure (puppy-m2) stays silent until `day1.met_puppy`, so it never collides with your first-meeting interaction. Art PR 2 changes the player's visuals and the 2x indoor framing is a trial behind `house.zoom`: build menus and creation on the existing node contracts and merge main at every phase boundary.
I approve design.md and progress.md, then you run uninterrupted with QA per CLAUDE.md. Stop and ask as CLAUDE.md says. Now run /pipeline opening-flow.
```

## 2026-12-08 opening prompts: npc-m3 and audio-m1

Both unblocked on `main` at `1d350fa` (npc-m3: encounter and npc-m2 merged; audio-m1: assets and buses now, the volume sliders last, after opening-flow's menus merge). Start from the main
checkout (`git pull --ff-only origin main` first); `/pipeline <slug>` creates the lane's worktree. Standard checkpoints: the owner approves `design.md`, then `progress.md`, then reviews and merges the PR.
Run the test suite in the bounded groups from CLAUDE.md. Put new tests in the lane's own `tests/<lane>/` (the encounter group is already near the alarm).

### npc-m3 (npc lane)

```
This chat implements one lane of Puppy Companion RPG: npc-m3 (npc lane). We're in the main checkout ~/dev/puppy-companion-rpg on main. Run git pull --ff-only origin main, then /pipeline npc-m3: it creates ../puppy-companion-rpg-npc-m3 on feat/npc-m3. Switch into it, run the import step once (CLAUDE.md Commands), and never write lane files in the main checkout.
Before scoping, read CLAUDE.md and everything docs/mvp-plan.md §11 lists: the whole plan (your row §7 #7, §4 "NPC memory" and "Emma & Cooper integration", §0, AC-8), specs 06, 07, 08, 09, 10, 03 (§5, §9–§12, §14) and 02 (§8–§11), docs/workflow/lanes.md §11 (S4, S6, S7, S9), docs/GAME_DESIGN.md, docs/lanes/npc.md ("npc-m2 published API" and "For npc-m3"), docs/lanes/encounter.md (what you inherit: the temporary Cooper spawner, CooperKeeper, the talk override, the 13 tags) and dialogue.md. Start design.md with the plan alignment line and repeat it in the PR.
Scope: (1) S6, Cooper permanent: Emma's data/npcs/emma.json gets a companion dog, the NpcDirector spawns and binds him, her actor exposes him, and you delete the encounter's temporary spawner and CooperKeeper as a listed change to encounter paths while keeping the rollback repair they provide. Cooper stays the labelled 16x16 placeholder (spec 05 D2); his routine is following Emma. (2) S7, outcome to memory: map the encounter outcome and the S9 tags into Emma's memory record through npc-m2's API (tone suggestion in npc.md and encounter.md; DECLINED is calm and never a concern). (3) Production dialogue wiring: register the `npc` condition and `npc_event` effect (scripts/npc/npc_dialogue_rules.gd) on the real DialogueRules, record `met` when an ordinary production conversation ends, and write Emma's first memory-aware lines including the repeat meeting (OQ-D27, replacing the placeholder "Lovely day for a walk"). Handcrafted wording; I review it in the PR.
Keep: the encounter's control and talk-override API, Emma's 0.30 s pace and notice radius 2, the 8 s cooldown from the greeting bubble, and D-074 (a completed encounter silences the invitation bubble; a short "Hi again" bubble is one set_notice_bubble call once the wording exists). You do not write the world phase (day-flow does, through WorldPhase) and you do not touch the puppy's temperament or stats.
PD-2: the only cut still available is item 4, Emma's repeat meeting reduced to one line. If the schedule looks tight, propose it in design.md; do not trim silently. opening-flow (PR #15) is finishing: do not edit menus, main.gd's boot or the leash; merge main at every phase boundary.
I approve design.md and progress.md, then you run uninterrupted with QA per CLAUDE.md. Stop and ask as CLAUDE.md says. Now run /pipeline npc-m3.
```

### audio-m1 (audio lane)

```
This chat implements one lane of Puppy Companion RPG: audio-m1 (audio lane). We're in the main checkout ~/dev/puppy-companion-rpg on main. Run git pull --ff-only origin main, then /pipeline audio-m1: it creates ../puppy-companion-rpg-audio-m1 on feat/audio-m1. Switch into it, run the import step once (CLAUDE.md Commands), and never write lane files in the main checkout.
Before scoping, read CLAUDE.md and everything docs/mvp-plan.md §11 lists: the whole plan (your row §7 #11, §4 "Audio", §6 "Audio", §0, AC-12 and AC-13), specs 06 (§2), 07, 08, 09, 10, docs/workflow/lanes.md (the audio row and §6), docs/workflow/exports.md, docs/lanes/art.md (the import step and CREDITS conventions) and docs/GAME_DESIGN.md. Start design.md with the plan alignment line and repeat it in the PR.
Scope: two music loops (home, outside), about 8–10 sound effects, separate Music and SFX buses (default_bus_layout.tres), and volume sliders in Settings and the Esc pause menu. Free assets only: CC0, or CC BY credited in CREDITS.md (a row for every file; the Credits panel text must stay true: a credits cross-check test exists). Pick one or two packs, verify each licence on its source page, and ask me before any download that needs a browser flow (never scripted itch.io requests; delete <repo>/.playwright-mcp/ afterwards). No fifth autoload (D-004): the player node is installed under Main through a listed main.gd change.
Order: assets, buses and the player node first; the volume sliders LAST, once opening-flow's menus (PR #15) are merged and you have merged main (the sliders go in its Settings and pause menu as a listed change). Exports: file types the game reads at runtime must be in include_filter in export_presets.cfg (tests/core/test_export_presets.gd pins it), and the Web build is single-threaded: check that audio plays there with docs/workflow/export-check.sh before you ship.
I approve design.md and progress.md, then you run uninterrupted with QA per CLAUDE.md. Stop and ask as CLAUDE.md says. Now run /pipeline audio-m1.
```

## 2026-12-08 after opening-flow merged (PR #15): facts the next prompts need

- **audio-m1** (prompt above, now unblocked on its dependency): the menus exist (`scripts/menus/`). Add Settings and the sliders to the title and the pause menu together; the pause menu really pauses the tree, so anything it opens must run `PROCESS_MODE_ALWAYS` (art's Credits panel does). Wait for `Main.game_started`, never `booted`. A test that needs a straight start sets `Main.StartMode.QUICK`. Add your own `tests/audio/` to `GROUPS_LIST` in `docs/workflow/export-check.sh`. Details: `docs/lanes/opening.md` "Status after merge".
- **day-flow** (prompt to be written once npc-m3 has merged): it needs `game_started`, the flags `day1.met_puppy`, `day1.fed_puppy`, `day1.has_leash`, `leash.attached`, `opening.goal_given`, and the integrator's return-to-title teardown for the end card's "back to the menu" (OQ-D29, not built).
- **Tracked before the final release:** OQ-D31, the following puppy hidden behind a player who walks down (puppy and art).
- **Running the suite:** `python3 -I docs/features/opening-flow/verify_groups.py [group ...]` accepts a group only when its passed count equals the discovered `func test_` count ("0 passed, 0 failed" is invalid).

## 2026-12-08 addendum and opening prompt: audio-m1 (menus now merged) and day-flow

opening-flow is merged (PR #15), so audio-m1's menus exist: the Settings entry and the volume sliders go on the title and the pause menu together as a listed change in `scripts/menus/` (OQ-D30), and code that
must run in both start modes waits for `game_started`, not `booted`. Send this addendum with the audio-m1 prompt above: `opening-flow is merged. Add the Settings entry and the volume sliders to the title and the pause menu as a listed change in scripts/menus/ (OQ-D30); wait for game_started, not booted; the pause menu holds the input lock "pause".`
day-flow starts from the main checkout like the others (`git pull --ff-only origin main` first); at most three lane chats at once (npc-m3, audio-m1, day-flow).

### day-flow (day lane)

```
This chat implements one lane of Puppy Companion RPG: day-flow (day lane). We're in the main checkout ~/dev/puppy-companion-rpg on main. Run git pull --ff-only origin main, then /pipeline day-flow: it creates ../puppy-companion-rpg-day-flow on feat/day-flow. Switch into it, run the import step once (CLAUDE.md Commands), and never write lane files in the main checkout.
Before scoping, read CLAUDE.md and everything docs/mvp-plan.md §11 lists: the whole plan (your row §7 #10, §3 beats 4 and 5, §4 "Return and reflection", §5, §0, AC-9, AC-10 and AC-14), specs 06, 07, 08, 09, 10, 03 (§12), docs/workflow/lanes.md (the day row, §11 S9 and the leash paragraph), docs/GAME_DESIGN.md, docs/lanes/opening.md (read "For day-flow"), puppy.md ("play_homecoming" and the leash), npc.md (the memory API, WorldPhase), encounter.md ("tags are neutral facts, not scores") and world.md (walk.discovered.* and walk.arrived_park). Start design.md with the plan alignment line and repeat it in the PR.
Scope (mvp-plan §3 beats 4 and 5, §4): the end-of-walk prompt when the player enters the house after the walk ("Done with the walk for today? Yes / Not yet"); when the outing is confirmed finished, call `Leash.detach()` and the puppy's `play_homecoming()` (spec 09), save the puppy's stats snapshot on leaving home, then show the end card: four specific lines from authored templates (what you did, how the puppy responded, what changed or became familiar, something to try next time), then "Thanks for playing". The world phase is written only through npc-m2's `WorldPhase.set_phase()` (03 §12). Build the reflection only from `GameState.encounters`, the flag `encounter.emma_cooper.tags`, NPC memory through its API, `walk.discovered.*` and `walk.arrived_park` flags, and your own stats snapshot: never from encounter internals. Tags are neutral facts, not scores (encounter.md). Handle a missing source gracefully (Mrs. Wilson, npc-m4, may not exist yet). Wording is handcrafted with personality and no stats shown; I review it in the PR. Measure natural playtime when the complete outing exists (06 §2.9).
Interfaces: wait for `game_started`, not `booted`. `day1.met_puppy`, `day1.fed_puppy`, `day1.has_leash`, `leash.attached` and `opening.goal_given` stay set for the whole outing, so do not clear them. The pause menu holds the lock "pause" and pauses the tree: nothing of yours runs through a pause. Never call `GameState.new_game()` while a dialogue or the pause menu is open. npc-m3 (running in parallel) changes Emma's data, her memory writes and her dialogue: read her through the npc API, build against fixtures where it has not merged, and merge main at every phase boundary; npc-m3 merges first.
**Return to the title (OQ-D29):** "back to the menu" needs a core teardown (the router's persistent player and camera, the persistent puppy, the directors' per-world state and `GameState`) that has no API yet. In design.md, propose it as a listed contract change to scene_router.gd and main.gd (lanes.md §6) for my approval, as your LAST task. If I do not approve it, the end card offers Quit only. Do not build it unapproved.
I approve design.md and progress.md, then you run uninterrupted with QA per CLAUDE.md. Stop and ask as CLAUDE.md says. Now run /pipeline day-flow.
```

**Addendum 2026-12-08 (owner instruction, planning chat): split the encounter test group.** Sent to the running day-flow chat; it is a listed integrator change inside day-flow's PR and shared review, not another lane or PR. day-flow already edits `docs/workflow/export-check.sh` (its `main.gd` and return-to-title work), so it owns this too:

```
Add one listed integrator change to your lane: split the tests/encounter group, which took 117 s of the 120 s alarm on merged main (96 s earlier). Requirements:
1. Split tests/encounter into smaller bounded Godot runs in GROUPS_LIST of docs/workflow/export-check.sh. Measure each run on your branch, not under heavy load only, and keep each well under the alarm.
2. Every discovered tests/**/test_*.gd file runs exactly once: no omissions and no overlapping filters. run_tests.gd filters by path substring (path.contains), so list full paths ending in .gd (tests/encounter/test_x.gd) or whole directories, never a bare prefix. The check must fail on an unassigned file, on a file matched by two groups, and on a listed file that no longer exists.
3. Require nonzero counts: every group must print "N passed, 0 failed" with N > 0. Compare the PASS lines (or per-file method counts) of all groups against one discovery of the test methods: each exactly once, the total equal to the discovered count.
4. Preserve failure and timeout exit codes: a failing group fails the check, and exit 142 (the alarm) is reported as a timeout, never as a pass.
5. Keep the 120 s alarm: the script's ALARM_SECONDS cap at 120 stays.
6. Update the documented commands to match in the same PR: the CLAUDE.md Commands row for the test suite (and its "about 100 s, run it alone" note), README.md Tests, docs/workflow/exports.md if it names the groups. The list in CLAUDE.md must equal GROUPS_LIST.
7. Coordinate with npc-m3 (#16): it moves tests/encounter/test_temp_cooper.gd to tests/npc/test_npc_companion.gd (rename), deletes its .uid, adds six more test files to tests/npc/, and edits eight files in tests/encounter (seven tests and the fixture). Merge order is npc-m3 first. Do not name test_temp_cooper.gd in a group. Rebase onto main after npc-m3 merges, re-discover, and re-measure: tests/encounter will have 23 test files and tests/npc 20 (counts from npc-m3's branch today; re-count after the merge).
List this in your PR's listed integrator changes and have both reviewers read it. Tell me the final group list and each group's measured seconds.
```

## 2026-12-08 opener: art-completion (art lane, a focused follow-up to art-pass-1)

Starts from the main checkout like the others. At most three implementation lanes at once: with npc-m3 and day-flow running this is the third, so **npc-m4 waits for npc-m3 to merge and close**, then takes the next slot. The encounter-test split stays inside day-flow. Reserved ids (planning, 2026-12-08, clear of audio D-100..109, npc-m3 D-106..119, day-flow D-120..139): decisions **D-140 to D-159**, assumptions **A-080 to A-099**, open questions **OQ-D80 to OQ-D99** and **OQ-G50 onward**. Whoever merges second renumbers (lanes.md §7).

```
This chat implements one lane of Puppy Companion RPG: art-completion (art lane, the follow-up to art-pass-1, PRs #8 and #12). We're in the main checkout ~/dev/puppy-companion-rpg on main. Run git pull --ff-only origin main, then /pipeline art-completion: it creates ../puppy-companion-rpg-art-completion on feat/art-completion. Run git worktree list and git show-ref --verify refs/heads/feat/art-completion first (no duplicate worktree). Switch into the worktree, run the import step once (CLAUDE.md Commands), and never write lane files in the main checkout.

Before scoping, read CLAUDE.md and everything docs/mvp-plan.md §11 lists, with these in particular: spec 05 (all of it: §2 contracts, §4 D1 to D3, §5 required poses, §6 dogs and visibility, §8 acceptance), specs 06 and 10, docs/lanes/art.md (read T11 to T13 for the dog sheets and the pose table, T14, T16 "Emote balloon review", T18, "PR 2 summary", "Owner playtest 2 follow-up"), docs/features/art-pass-1/handoff.md (the art handoff note at its end lists the interfaces to preserve), docs/visual-direction.md, docs/lanes/puppy.md and docs/lanes/opening.md (the OQ-D31 evidence), docs/OPEN_QUESTIONS.md (OQ-D23, D24, D25, D31) and ~/dev/puppy-companion-art-work/RESUME.md. Start design.md with the plan alignment line and repeat it in the PR.

Scope, in this priority order. Use existing assets and the approved direction only: no new sourcing, no gameplay features, no sprite-size change (spec 05 §2.5: needs the owner), no change to movement, collision, grid occupancy or following behavior.

1. OQ-D31, the following puppy disappears behind the player who walks down. The trail puts the puppy on the cell the player just left, which is directly above the player's feet, and the 16x32 player sprite covers the 16x16 puppy and its leash line. Investigate a VISUAL solution first, in art-owned code (assets/actors/ visuals, draw order, a purely visual offset that never changes grid occupancy, spec 05 §6.4), and measure each candidate in the real game with movie-mode captures (CLAUDE.md "Seeing the game") at actual size while walking down, up, left and right, on honey wood, rug, grass, paving and the road. Candidates, not decisions: a visual-only sideways peek when the dog is directly behind a taller sprite, a draw-order rule, a leash-line cue. It must hold for Cooper (z_index 1) and for the encounter staging. Pass criteria: the puppy is identifiable on every frame of a walk down; a test pins the rule. If NO visual-only solution passes, do not edit puppy code: record the measured evidence and the smallest puppy-lane change (a trail_follow.gd / dog_controller.gd side-cell preference when the leader walks down, a listed cross-lane change, lanes.md §6), keep the PR for the other tasks, and stop and ask the owner at that point.
2. The remaining required puppy art (OQ-D25, spec 05 §4 D1, §5, §8.3): Corgi (red and white, tricolor) and Beagle (tricolor, lemon and white) with their own silhouettes in two furs each, and Cooper, replacing the PLACEHOLDER Shiba files. The Retriever was approved at gate G3 and is the pattern: the same pose set (walk, idle, happy, sleep, sit, uneasy), four directions, 16x16 frames, the right row a declared mirror, pre-baked sheets looked up by fur id through assets/dogs/sheets.json (a palette field in breeds.json is a contract change, OQ-D12: do not add one). Silhouettes per spec 05: Corgi upright ears, long low body, short legs; Beagle long hanging ears, smaller muzzle, upright tail with a distinct tip. Produce the same-colour silhouette comparison of all three breeds and check each fur keeps its breed's silhouette (§8.3), and the puppy's visibility at actual size on each surface (§6.2). Update CREDITS.md and assets/credits/credits.txt so the modification line stays true to what was redrawn (§6.3); the credits tests must pass. The fallback sheet may stay a clearly labelled placeholder only if the owner's rule (06 §2.8) is recorded as open.
3. The tan tables (OQ-D23): the table on the rug and the dining table. Replace the plain tan blocks with tables that have a visible top, from the approved kit (the Kenney Roguelike Indoor pack in the package) or, if no piece works, project-owned art in the draft props' palette, credited as such. Keep ids, cells, markers and solidity exactly (tests/art/test_props.gd pins them) and review the whole room together (spec 05 §4 D6).
4. The oversized emote balloons (OQ-D24): the agreed option B, a hand-drawn 12x12 set of the six glyphs, not a nearest-neighbour shrink. Keep every emote id and the assets/actors/emote_icon.gd interface, keep the cues readable at actual size (3x window and fullscreen), check them beside the dog and a person, and the stacking of a dog's bubble and balloon. Update the Kenney Emotes credit line to say what was redrawn.

Interfaces to preserve (from the art handoff): Emma's pace, NpcActor get_body ColorRect, the control and talk-override API, Cooper z_index 1, the encounter test scene, the emote balloons, the pose table and sheet names (walk, idle, sit, happy, sleep, uneasy, and the set_pose("lie") entry point) and DogVisual's lookup by fur id. day-flow uses the puppy's play_homecoming() poses, so a pose id never changes name or meaning. Publish every shared interface you add or change in docs/lanes/art.md and the PR, and send the owner a paste-ready line for lanes.md §10 if a seam changes.

Coordination: npc-m3 (Emma, Cooper as a permanent NPC, memory) and day-flow (homecoming, end card, the encounter-test split in export-check.sh) are active. Do not edit their paths. Your files are assets/, tests/art/, CREDITS.md, the visual children of actor scenes, and the listed additive changes you publish. If a change must touch tests outside tests/art/ (a test that pins a balloon size or a puppy cell) or another lane's file, keep it minimal, list it in the PR as a listed change, and re-read origin/main before you edit it, because npc-m3 edits tests/encounter and tests/npc. Do not add a tests/ directory.

Owner authorization (carried forward, overnight): I approve design.md and progress.md as you write them, so after you document the design and the task plan you run uninterrupted: build task by task, capture real gameplay in movie mode, verify, run both QA reviewers per CLAUDE.md (one initial review, targeted verification after fixes, at most two fix rounds), and open the PR with /ship. DO NOT MERGE: only the owner merges. Stop and ask only as CLAUDE.md says (a contract or cross-lane change not listed, red tests after two fix attempts, a reserved gameplay decision, the OQ-D31 fallback above). Check origin/main for planning-doc changes at each phase boundary. Run the import step again after pulling new art. Run the suite in the bounded groups (CLAUDE.md Commands) and the boot smoke before every commit that touches scenes or assets.

Now run /pipeline art-completion.
```

## Changes from the approved plan

- **2026-11-16 (spec 05, art package v1.1 approved):** the art lane's prompt (§7) is replaced by the
  art-pass-1 opener. The opening prompt gains the Credits entries.
- **2026-11-16 (spec 06):** the first-outing plan in `mvp-plan.md` replaces the milestone list.
  New lanes start from the opening paragraph at the top of this file. It adds `puppy-m2`,
  `camera-fix`, `exports-e1`, `world-m2`, `day-flow` and `audio-m1`, and drops the encounter's
  dependency on npc-m2 (lanes.md §11). The bullets below describe the 2026-11-06 prompts.

The approved lane plan (2026-11-05) predates the foundation build and spec 03. These prompts
follow the code and `DECISIONS.md` where they differ:

- The planned `docs/decision-log.md` became four sync docs (D-010). Lane notes in
  `docs/lanes/<lane>.md` feed `DECISIONS.md`, and `GAME_DESIGN.md` is design-team-owned.
- Lanes run `/pipeline` through `/ship` (a PR), and the owner merges on GitHub (D-009), in
  place of "stop at `approved`, the integrator merges".
- New npc lane (D-016, spec 03), split around the encounter. The NPC base scene moved from
  the dialogue lane to the npc lane.
- Encounter is its own lane (it was "dialogue → encounter"), and it depends on `puppy-m1` plus
  `npc-m2` (per `mvp-plan.md`). There is no `puppy-m2`. Externally drivable dog hooks are part of
  `puppy-m1`.
- `assets/` belongs to the art lane (as in `mvp-plan.md`). The world lane keeps only the
  generated `placeholder_tiles.png` and its tool.
- Commands use the full binary path and the perl alarm wrapper. The world camera already has
  map limits (D-023), so world-m1 adds only the focus/zoom helper.

## 2026-12-08 overnight: npc-m4 (Mrs. Wilson), launched by the overnight coordinator

Scope and binding conditions approved in coordination review R3 (`/Users/ray/dev/puppy-companion-coordination/req-R3-npc-m4-scope.md`,
`reply-coord-R3-npc-m4-scope-0215.json`); the worker prompt is `/Users/ray/dev/puppy-companion-coordination/workers/npc-m4.prompt`.
Summary: Mrs. Wilson (`mrs_wilson`), a brief petting scene on the route (slow approach / sniff first / politely decline, declining is a
valid boundary), one completed introduction per outing under a stable event id, at most +1 Bond and +1 Confidence once for genuinely
comfortable petting, a remembered repeat line, her outcome ids published for day-flow's reflection, npc lane paths only. Reserved ids
D-160..D-179, A-100..A-119, OQ-D100..OQ-D119, OQ-G60 onward.

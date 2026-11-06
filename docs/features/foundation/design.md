# Design — `foundation` (the spine)

> Scope brief for the first pipeline feature. Primary sources: `docs/specs/01-technical-handoff.md`
> (Tasks A–E) and `docs/specs/02-encounter-spec-v1.md` (must not be blocked). Workflow
> rationale: parallel lanes (world / puppy / dialogue → encounter / opening / art) start only
> after this spine is merged to `main`.

## Section 1 — The basics

- **Pitch:** The shared Godot 4.7.2 base that every parallel lane builds on. It contains
  the project config, core contracts, data models, a playable graybox, headless tests, and docs.
- **Problem:** Without a shared spine, parallel worktrees each invent their own project
  file, player, grid, and UI. Merges then become rewrites, and `project.godot`/`.tscn`
  files merge badly.
- **User:** The solo developer (Ray) and the Claude lane chats that code against these contracts.
- **Success:** (1) Headless tests pass. (2) The game boots into a graybox house. Four-direction
  grid movement works and collision blocks walls. A placeholder puppy trail-follows. E on an
  object opens, advances, and closes a dialogue box. The door goes outside and back
  with correct spawn points. (3) Lane ownership and prompts are documented so three lane
  chats can start the same day.
- **Anti-goals:** No real art. No final dialogue system, puppy FSM, maps, or encounter
  logic (those belong to lanes). No menus or character creation (opening lane). No
  save files. No combat, inventory, or LLM.
- **Constraints:** Solo coder, MVP due early Dec 2026. Web + desktop export, so
  **GDScript only** (C# can't export to web in Godot 4). Strictly free art (later lane).

## Section 2 — Requirements

**Functional (ranked):**
1. `project.godot`: 480×270 base viewport, integer scaling, nearest filtering. Full input map
   for both specs (`move_up/down/left/right` = WASD + arrows, `interact` E, `observe` Q,
   `actions` Space, `cancel` Esc, `confirm` Enter, `choice_1..4`). Autoloads `Events`,
   `GameState`, `SceneRouter`, `UI`.
2. Core contracts in `scripts/core/`: `Events` signal bus, `GameState` (PlayerProfile,
   PuppyState, flags, encounter records, `to_dict/from_dict`), `PuppyState` (RefCounted;
   temperament, bond, confidence, social_comfort, energy, stress, health
   healthy/injured; `apply(effects)` with clamping; provisional numbers in
   `data/balance/puppy.json`), `WorldGrid` (16px cells, tile solidity via TileMapLayer
   custom data + actor occupancy registry), `GridMover`, `Interactable`.
3. Task E data models as JSON: `data/puppy/breeds.json` (Retriever, Corgi, Beagle × 2 fur
   colors, cosmetic only), `data/puppy/temperaments.json` (curious/cautious/playful),
   `data/player/presets.json` (4 presets + clothing color palette). Loaders validated by tests.
4. Graybox: `house` and `neighborhood` scenes built from generated colored placeholder
   tiles. Player controller. Trail-follow placeholder puppy (in `scripts/puppy/`). One
   Interactable per scene with placeholder dialogue via a minimal `UI` facade
   (`say`, `await choose`, `bubble`, `toast`; minimal impl in `scenes/ui/`). Door
   transition through `SceneRouter` with named spawn points. Camera follows the player.
   Debug quick-start with a default player/puppy.
5. Headless test runner `tests/run_tests.gd` (no addon) discovering `tests/**/test_*.gd`.
6. Docs: `docs/technical-design.md`, `docs/visual-direction.md` (incl. sprite-sheet
   contract: 16×16 tiles, 16×32 humans, 16×16 dogs, rows down/left/right/up),
   `docs/mvp-plan.md`, `docs/decision-log.md`, `docs/workflow/lanes.md` (ownership
   map + rules), `docs/workflow/lane-prompts.md`, repo `CLAUDE.md`.

**Non-functional:** 60 fps on a laptop is trivial at this scale. Deterministic logic
(no RNG in core). Readable at 1080p via 4× integer scale. Scale, security, auth, i18n,
and availability: N/A for a single-player offline class project. Accessibility: remappable
input via the input map, high-contrast placeholder palette.

**Future (must not block):** Spec 02 encounters need dog-to-dog grid distance (WorldGrid),
input locking during panels (Events/GameState), camera focus (world lane), externally
drivable NPC dogs (puppy lane), and data-driven placement (encounter JSON spawn cells).
Save/load comes later via `GameState.to_dict()`. More environments via `SceneRouter` registry.

## Section 3 — Architecture

- **Engine:** Godot 4.7.2 stable. It is built for 2D, with TileMapLayer, AnimationPlayer, and text scene
  files, and has a one-click web/desktop export. It has the lowest complexity for a solo student, and
  the handoff already prefers it. Phaser + TS: no editor, so tilemaps, animation, and UI would be
  hand-rolled through Tiled. Unity 2D: heavier, slower iteration, and weaker web builds for this scope.
- **Language:** GDScript with static typing where practical.
- **Structure:** Autoload singletons for cross-cutting state (`Events`, `GameState`,
  `SceneRouter`, `UI`). World scenes own TileMapLayers. Actors are `CharacterBody2D`-free
  `Node2D` grid movers (pure grid, tweened between cells, no physics). Gameplay logic lives
  in `RefCounted` classes so it can be tested headless.
- **Movement:** Discrete cell steps tweened over ~0.15 s. Input held = continuous walking.
  Facing turns without moving on a tap if blocked. Collision = `WorldGrid.is_blocked(cell)`
  (tile solid OR occupied).
- **Data model (top 5):** PlayerProfile (name, preset_id, clothing colors) · PuppyState
  (name, breed_id, fur_id, temperament_id, stats) · Breed/FurColor (cosmetic) ·
  Temperament (id, label, flavor params) · Flags/EncounterRecord (id → outcome, completed).
- **Data format:** JSON in `data/`, loaded by small typed loaders. Diffable and writer-friendly,
  and easy to feed to a future LLM layer without coupling.
- **API surface / auth / hosting:** none. Distribution via Godot export (web single-threaded
  + macOS/Windows), configured later.

## Section 4 — SDLC plan

- **Repo:** single repo `~/dev/puppy-companion-rpg`. Lanes = ownership areas. Each milestone =
  `/pipeline` feature with its own worktree `../puppy-companion-rpg-<slug>` on `feat/<slug>`.
- **Commits:** one per approved task (`/build`). Phase marker committed at each transition.
- **Testing:** headless unit tests for RefCounted logic (PuppyState, data loaders, WorldGrid,
  trail-follow math, SceneRouter spawn lookup). Boot smoke test
  `godot --headless --path . --quit-after 300`. Manual play check for feel. Rendering/feel
  is untested by automation (intentional).
- **CI:** none for now (no remote yet; deferred with the GitHub decision).
- **Observability:** `push_warning/push_error` + a debug overlay toggle (F3) showing cell,
  facing, and puppy stats.
- **Docs:** listed in Section 2 item 6. Lane assumptions go in `docs/lanes/<lane>.md` and get folded
  into the decision log by the integrator.
- **Release:** tagged builds at milestones. Export presets added before the first playtest.

## Section 5 — Risks & open questions

1. **Technical — contracts guessed wrong**, so lanes fight over `scripts/core/`. *Mitigation:*
   keep contracts tiny and additive. Lanes flag contract changes in handoffs. Spec 02 needs
   were checked against them up front.
2. **Operational — review bottleneck** with 3 parallel lanes plus per-task approvals.
   *Mitigation:* max 3 lanes, milestone-sized features, fresh chat per milestone.
3. **Product — art gap** (no free 4-direction multi-breed dogs). *Mitigation:* sprite-sheet
   contract and palette-swap approach. The art lane may hand-draw/edit one dog base.

**Open / deferred:**
- GitHub remote vs local merges. Decide before the first lane reaches `approved`.
- Godot install for other chats: user runs `brew install --cask godot` (4.7.2). Until
  then, this chat uses a scratchpad binary.
- All spec 01 §8 gameplay items (formulas, endings, encounter details) stay with the design team.

**ADRs to write:** 0001 engine (Godot 4.7.2, GDScript), 0002 pure-grid movement without
physics, 0003 JSON content data, 0004 lane ownership / worktree-per-milestone workflow.

## Section 6 — Roadmap

- **MVP (this feature):** Section 2 items 1–6.
- **Next (parallel lanes):** world-m1, puppy-m1, dialogue-m1 → encounter-emma-cooper,
  opening-flow, art-pass-1 → day-flow integration → exports → playtest.
- **First tasks (for /plan):** project config + folders + test runner → core contracts +
  data models → WorldGrid/GridMover/player → graybox scenes + SceneRouter + camera →
  placeholder puppy follow + Interactable + minimal UI dialogue → docs, ADRs, lanes,
  lane prompts, CLAUDE.md.

# Design: opening-flow (the opening lane, queue #6)

Plan alignment: mvp-plan @ c1d6593 · serves AC-1, AC-2, AC-3, AC-4 · beats 1 (and the goal line that opens beat 2) · pending: PD-1 (house framing, only affects how the house looks, not this lane's logic)

Branch `feat/opening-flow`, worktree `../puppy-companion-rpg-opening-flow`. Read before writing this: CLAUDE.md, mvp-plan (all), specs 01, 04, 05, 06, 07, 08, 09, lanes.md (§3, §4, §6, §10, §11), GAME_DESIGN, `docs/lanes/{puppy,dialogue,art,world}.md`, and the code it touches (`main.gd`, `interactable.gd`, `player_controller.gd`, `door.gd`, `scene_router.gd`, `dog_controller.gd`, `trail_follow.gd`, `puppy_state.gd`, `content_db.gd`, `game_state.gd`, `ui.gd`, `data/dialogue/{house,puppy}.json`, `data/maps/house.json`).

## 1. Goal

Replace the debug quick-start with the real beginning of the game, and carry the player to the front door with a puppy they have met, fed and clipped to a leash, knowing where they are going:

main menu → character creation → puppy selection → "just adopted" intro → first meeting → feeding → leash → door gate → outing-goal line → step outside.

No padding (06 §2.9). The only required steps are creation, the first interaction, feeding and the leash. Every other home object stays optional (04 §4).

**Not in this lane:** Emma, Cooper, the encounter, discoveries, the park arrival (other lanes' code, not touched), the homecoming and reflection (day-flow), any stat UI (spec 08), saving and Continue (07 §1), the interact cue (art's, see §3), the outdoor leash line and all other puppy behavior (puppy lane).

## 2. What exists today (verified in the code, 2026-12-07)

| Piece | Today | Source |
|---|---|---|
| Boot | `Main._ready()` is the debug quick-start: Sam and Biscuit, first preset, first breed and fur, temperament hard-coded `curious`, straight into `house`/`start`. | `scripts/core/main.gd` |
| Feeding | `House/FoodBowl` Interactable (`house.food_bowl`, cell (10,1)). The dialogue asks "Fill the bowl / Not yet". Fill sets `day1.fed_puppy`, applies `energy +10, bond +2`, and shows a temperament line. Nothing else reacts. | `data/dialogue/house.json`, `data/maps/house.json` |
| Leash | `House/Leash` Interactable (`house.leash`, `leash_hook` tile at (7,9), wall-hung beside the door). The dialogue **only sets `day1.has_leash`** ("You take the leash down from its hook. Ready for later.") and shows a temperament line. **Nothing attaches**: no code calls `Leash.attach()` anywhere in play (`puppy.md`, "Next calls"). The wording predates spec 09 and still leaves "carried or clipped on" open. | `house.json`, `scripts/puppy/leash.gd` |
| Door | `door:front` (6,9) is a `step` door from `data/scenes.json`: walking onto it leaves at once. **There is no gate.** `house.front_door.hint` exists as data (food / leash / both) and nothing plays it. | `door.gd`, `data/scenes.json` |
| First meeting | `puppy.first_meeting` exists as data (kneel / call / give space, sets `day1.met_puppy`). Nothing plays it. The puppy has no interaction target. | `data/dialogue/puppy.json` |
| Temperament | Hard-coded in `Main`. Nothing draws it. | `main.gd` |
| Puppy first cell | `DogController` places the puppy on the cell behind the player (the cell above `spawn:start`), which the 16×32 player picture covers (OQ-D22, R5). | `dog_controller.gd`, `trail_follow.gd` |
| Menus | None. `scripts/menus/` and `scenes/menus/` are empty or missing. | |
| Debug overlay | F3 overlay is always installed and **shows the puppy's temperament id and all five stats**. | `debug_overlay.gd`, `main.gd` |

The owner's normal-game playtest found the house furniture not identifiable and the leash not collectable. Identification is the art chat's generic "E — Interact/Talk" cue (§3). For collection I will not assume the cause: task 1 is a scripted reproduction (walk from `spawn:start` to (7,8), face down, E) so the fix targets the real fault. If the fault is in the map or another lane's code I stop and report instead of editing it.

## 3. The interact cue and the facing rule

- **I build no interact cue.** The art chat is adding one generic contextual "E — Interact/Talk" cue in the core Interactable/UI (a listed contract change on their side). When it is on `main`, I merge `main` at a phase boundary and rely on it: every Interactable I add (the puppy's first-meeting target) gets it for free, and the leash and bowl get it from the existing nodes.
- **The adjacent-facing rule stays.** The player interacts with the cell in front of them (`cell + facing`, `Interactable.find_at`). I add no proximity, range or auto-interact.
- **No edits** to Emma, the encounter, discoveries or the park arrival (the art chat is investigating an Emma repeat-greeting bug there).

## 4. Boot and flow

### 4.1 Start modes (a listed `main.gd` contract change)

`Main` gets `start_mode` (injectable, set before `add_child`): `AUTO` (default), `MENU`, `QUICK`.

- `QUICK` = today's behavior, unchanged: defaults, `new_game`, straight into the house, overlay installed, **no gates and no opening sequence**. Tests and debugging use it.
- `MENU` = the real game: title screen first; nothing else runs until New Game.
- `AUTO` = `MENU` when this `Main` is the tree's `current_scene` (the project's main scene, a real run) and the user arg `-- --quick-start` is absent, else `QUICK`. Test runners add `Main` under a runner node, so every existing test (`test_main_boot`, `test_puppy_m2_boot`, `encounter_fixture`) keeps getting `QUICK` without touching other lanes' files. **Task 1 proves `current_scene` is set before `_ready` in a real run and unset in the test runner.** If it is not, the fallback is an explicit `start_mode = QUICK` line in those three tests (the other two are another lane's files, so I would stop and ask first).

`_ready()` keeps its order exactly: `WindowFit.fit` → `_install_dialogue()` → `_install_npcs()` → `_install_encounters()` → first `go_to`. In `MENU` mode the first `go_to` is replaced by "show the title screen". `router`, `get_router()` and all getters are unchanged.

`booted(ok)`: in `QUICK` it fires after the first `go_to`, as today. In `MENU` it fires once the title screen is up (`ok = true`). A new signal `game_started(ok)` fires after a New Game's first `go_to` (both modes: `QUICK` fires it right after `booted`). New getter `get_opening()`.

The F3 debug overlay is installed only in `QUICK` mode or with `-- --debug-overlay`. It prints temperament and raw stats, which spec 08 §1 says never belong to the normal game. `get_overlay()` is null otherwise.

### 4.2 Sequence (`MENU` mode)

```
Title (New Game / Continue [disabled] / Settings / Credits / Quit)
  New Game → Character screen → Puppy screen
           → begin_game(profile, puppy):
               GameState.new_game(profile, puppy); puppy.refresh_color(db)
               await router.go_to("house", "start")
               place the puppy (§6), hold it
               play opening.intro, then give control
  walk to the puppy, face it, E → puppy.first_meeting → release the puppy
  bowl → house.food_bowl        (sets day1.fed_puppy)
  leash → house.leash           (sets day1.has_leash, then Leash.attach())
  all three done → opening.goal (once)
  step on the front door → gate (§7) → neighborhood
```

Steps after the intro can come in any order. Pure logic (`HomeProgress`: which of meet/food/leash are missing) is a `RefCounted`, tested without a scene.

### 4.3 Screens

All built in code under a `CanvasLayer` (layer 12: above the UI at 10, below the Credits panel at 20 and the fade at 100), keyboard only, in the dialogue panel's style from spec 05 §7 (plum `#291F33` at 94%, 1 px `#EDDBBD` border, body `#F5F0E6`, accent `#FFD673`). One `MenuStyle` helper holds the colors and picks up the art lane's `UiFont` theme if `res://assets/ui/ui_font.gd` exists, so the Monogram font arrives with a merge, not a rewrite. The layout reads the viewport size (D-037), never 480×270.

| Screen | Controls |
|---|---|
| Title | `MenuList`: up/down, Enter or E picks. **Continue is drawn greyed and skipped by the cursor** (07 §1). Settings opens the stub. Credits opens the art panel. Quit asks the tree to quit (injectable in tests). |
| Settings (stub) | One panel: "Nothing to adjust yet." plus Back. Volume sliders arrive with audio-m1 as a listed change in this same screen. |
| Character | Rows: **Character** (4 presets, left/right), **Top** and **Bottom** (8 palette colors, left/right), then **Name**. Up/down moves between rows, Enter on the last step confirms, Esc goes back. A preview swatch (skin, top, bottom colors) updates live. |
| Puppy | Rows: **Breed** (3), **Fur** (2 per breed), then **Name**. A fur-colored swatch previews it. **No temperament appears anywhere** (spec 08). |
| Pause (Esc in play, only while input is unlocked) | Resume, Settings (stub), Credits, Quit. Quit-to-title is not built (see Open question 3). |

Names: trimmed, 1 to 12 characters, letters, digits, space, apostrophe and hyphen only. Empty means the default suggestion ("Sam", "Biscuit"), shown as placeholder text. Long names are checked against the dialogue panel in the visual check, because `{puppy}` and `{player}` expand at run time (`dialogue.md` follow-up).

The preview is a swatch built from the same data the real actors use, so Art PR 2's new player visuals do not change the screens' contracts. If PR 2's sprites are on `main` by then, swapping the swatch for the sprite is one function.

### 4.4 Credits entries (spec 05 §4.7, an opening-flow check in 05 §8.7)

Title and pause menus each have a keyboard-reachable **Credits** entry that instances `assets/credits/credits_panel.tscn`, calls `open()`, and returns focus when `closed` fires. The panel is Art PR 2 (PR #12). It is **not on `main` yet**. That task is scheduled last-but-one: if the panel is still absent I merge `main`; if it is still absent after that I stop and ask.

## 5. Temperament: drawn once, here (spec 08, mvp-plan §5)

- `NewGame.create_puppy(db, breed_id, fur_id, name, picker)` is the **only** place a temperament is assigned. It builds `PuppyState.from_balance()` (balanced start, unchanged `data/balance/puppy.json`) and sets `temperament_id` from `db.list_temperaments()`.
- The random source is injected: `picker` is a `Callable(count: int) -> int`. The node layer passes a `RandomNumberGenerator`-backed one. Tests pass a fixed one. Core logic stays deterministic (D-014). A bad index (out of range) is reported with `push_error` and falls back to index 0, so a broken picker cannot crash a boot.
- Independent of breed, fur and name by construction: the picker never sees them.
- `NewGame.ensure_temperament(puppy, db, picker)` is idempotent: if the puppy already has a valid temperament it returns without calling the picker. A reload (`GameState.from_dict(to_dict())`), a scene change and a second call all keep the first draw. Tests: fixed pick 0, 1, 2 each land; a second call with a different picker changes nothing and never calls it; a round trip keeps it; creating a new game draws again (a new puppy is a new draw, which is allowed).
- The puppy screen offers and shows no temperament, and no stat UI exists in `MENU` mode. A test walks the screens' label texts and asserts no temperament id or label, and no stat name, appears.

## 6. First spawn (OQ-D22, R5)

After the first `go_to`, I read the player's cell and facing and re-place the puppy with `FirstSpawn.choose_cell(grid, player_cell, excluded, puppy)`, a pure static:

- Candidates in order: three cells east, three west, two below, then one east, one west, one below. Skips solid, occupied and door cells. **Never the player's cell and never `player_cell + UP`.**
- On the house start that is (8,5): "across the room", which matches the first meeting's own opening line ("sits across the room, watching you"). The player walks two cells and arrives facing it.
- Applied with the public `GridMover.place(cell, facing)` plus `follow.reset()`, with the puppy held. The puppy lane's placement code is not edited.
- Tests: for `spawn:start` the chosen cell is never the player's or the one above, is east/west/below, and is free; the same rule is asserted for all four facings on a synthetic grid; and the real `go_to("neighborhood", "from_house")` placement is asserted not to be the player's cell or the cell above (the cell above `from_house` is the door, which the puppy lane already excludes, so this is a regression guard, not a change).

## 7. Collecting the leash, feeding, the door gate (what changes)

### Feeding (stays, plus a guard)

The bowl dialogue, its flag and its small stat effects are unchanged. What I add: a scripted-walk test proving the bowl is reachable and fed-once (a second visit takes the `already_fed` variant and applies nothing again).

### Collecting the leash

**Today:** E on the hook sets `day1.has_leash` and shows text. Nothing attaches.
**After this lane:**
1. The text changes from "You take the leash down… Ready for later." to a clip-on line, because spec 09 settles that it clips on at once. This is an edit to `data/dialogue/house.json` (the `house.leash` entry only), which is the dialogue lane's file. The dialogue lane has no active milestone, so I list it as a cross-lane edit for the owner to approve here.
2. When the `house.leash` dialogue ends (`Events.dialogue_ended`) and `day1.has_leash` is Bool `true`, call **`Leash.attach()`** (puppy lane, D-068). I never write `leash.attached`. `day1.has_leash` keeps meaning "collected" and is never cleared. This call is the lane's **last task**.
3. A repeat visit says the leash is already clipped on and changes nothing (`attach()` on an attached leash returns false and writes nothing).

### The door gate (A-008, AC-3)

A `HomeGates` node, installed **only in `MENU` mode**, connects to `Events.player_moved` before the world's `Door` nodes exist, so it runs first in signal order. When the player finishes a step onto `door:front` in the `house` scene and something is missing:

1. It pushes the input lock `opening_gate` synchronously, so the `Door`'s own `can_fire()` sees a lock and does not leave.
2. It plays the hint: `house.front_door.hint` (existing: both / food / leash variants) when the puppy has been met, else `opening.front_door.meet_first` (new, §8).
3. It steps the player back one cell (`GridMover.try_step(UP)`, which ignores locks), waits for `step_finished`, then pops its lock. Without this the player would stand in the doorway and have to step off and on again.

If nothing is missing the gate does nothing and the door fires as before. `data/scenes.json` is not edited. Held direction keys chain into the next step in the same frame, so the lock being pushed synchronously is what stops that chain.

**Assumption A-032 (reversible):** the first meeting counts as required (mvp-plan §3 "the only required steps are creation, the first interaction, feeding and the leash") although spec 04 §3 names only food and leash. Leaving without it would leave the kneel silent for the whole outing (it waits for `day1.met_puppy`) and the held puppy stuck. The new hint is checked first, so AC-3's food / leash / both hints are unchanged once the player has said hello.

### First meeting

The puppy is **held** from the first placement until the meeting ends, so the player cannot swap into it (A-007) and "press toward it" only turns them to face it. A small `Interactable` child (`follow_owner_cell`, `dialogue_id puppy.first_meeting`) is added to the dog at runtime. When `puppy.first_meeting` ends I release the hold and free the target, which hands E-on-the-puppy back to the puppy lane's kneel (silent until `day1.met_puppy`, so they never collide). If the player somehow leaves the house first, a scene-change safety releases my hold. The puppy's reaction to the chosen hello is already authored per temperament (A-011) and is what AC-2 checks.

### Outing-goal line (AC-4)

When meet, food and leash are all done, `opening.goal` plays once (flag `opening.goal_given`), after the leash attaches: the puppy is staring at the door and the walk's purpose is the park.

## 8. Content (dev drafts, spec 01 §8 reserves wording for the design team)

A **new file** `data/dialogue/opening.json` (additive; no existing dialogue changes except the one `house.leash` entry above). Wording is provisional and marked as such in the file:

- `opening.intro` (3 panels): "You did it, {player}. {puppy} is officially yours." / "The car ride was long and everything here smells new." / "Walk over to {puppy} and say hello."
- `opening.front_door.meet_first`: "{puppy} is still waiting for a proper hello. Say hi before you head out."
- `opening.goal` (2 panels): "Bowl filled and leash clipped on. {puppy} is staring at the door." / "Let's take {puppy} to the park for its first walk."
- `house.leash` (edited): "You take the leash down and clip it onto {puppy}'s collar." then the existing per-temperament reactions. Already-have variant: "The leash is already clipped on. Ready whenever {puppy} is."

## 9. Contract changes (lanes.md §6; listed here, in `docs/lanes/opening.md` and in the PR)

| File | Change | Why | Lanes affected |
|---|---|---|---|
| `scripts/core/main.gd` (opening owns the `_ready()` body) | Adds `start_mode` (`AUTO`/`MENU`/`QUICK`), `--quick-start` and `--debug-overlay` user args, signal `game_started(ok)`, getter `get_opening()`. `booted` fires when the title is up in `MENU` mode. Install order, `router`, `get_router()`, all other getters and signals unchanged. | The real game starts at a menu. Tests and debugging keep a straight-into-the-house start. The overlay shows stats and temperament, which spec 08 keeps out of the normal game. | integrator (test), puppy and encounter (their boot tests keep `QUICK` through `AUTO`) |
| `tests/core/test_main_boot.gd` | New tests for the modes. The existing walkthrough stays, with `start_mode = QUICK` set explicitly. | Brief: update it on this branch when `main.gd` changes. | integrator |
| `data/dialogue/house.json` | `house.leash` wording only (§7). | Spec 09 settled OQ-G14. | dialogue |
| `data/dialogue/opening.json` | New file. | The intro, goal and gate hint for the meeting. | dialogue |
| `docs/workflow/lanes.md` §10 Main row, `docs/technical-design.md` §3 | API summary for the above. | Protocol step 4. | integrator |

Nothing else in `scripts/core/`, no `project.godot`, no new autoload, no `class_name`.

## 10. Files (all owned by this lane unless listed above)

`scripts/menus/` (new): `menu_style.gd`, `menu_list.gd`, `title_screen.gd`, `settings_stub.gd`, `creation_state.gd`, `character_screen.gd`, `puppy_screen.gd`, `new_game.gd`, `first_spawn.gd`, `home_progress.gd`, `home_gates.gd`, `opening_flow.gd`, `pause_menu.gd`. `data/dialogue/opening.json`. `tests/opening/` (new). `docs/lanes/opening.md` (new). Rows in `DECISIONS.md` (planned D-074 and up, A-032 and up), `OPEN_QUESTIONS.md`, `DEV_STATUS.md`. Each script gets its `.uid`.

## 11. Tests (scaled to the change, mvp-plan §9)

| Area | Tests |
|---|---|
| `NewGame` | Fixed picks hit each temperament. Bad index falls back and reports. Second call and a reload keep the first draw. Stats equal the balance start. A new game draws again. Name rules. |
| `CreationState`, `MenuList` | Row and cursor logic, disabled Continue skipped, clothing cycling wraps, fur list follows the breed. |
| `FirstSpawn` | Never the player's or the above cell, all four facings, blocked candidates, the real house and neighborhood spawns. |
| `HomeProgress` | Every missing/ready combination, AC-3 (food, leash, both) through the real dialogue text. |
| `HomeGates` | With a real `Main` in `MENU` mode and an injected router and UI: step on the door with each combination, the door does not fire, the hint id is right, the player ends on the cell above, the lock is released; with everything done the door fires. |
| Leash | Scripted walk to (7,8), face down, E: `day1.has_leash` true then `Leash.is_attached()` true. Repeat: unchanged. A source scan test that nothing in this lane's files writes `leash.attached`. |
| Flow | One integration test: New Game from the title to the door with fixed picks. Each temperament produces a different first-meeting reaction line (AC-2). |
| Boot | `AUTO` in a test runner is `QUICK`. `MENU` boots to the title without a world or a puppy in the tree, no overlay. Boot smoke: exit 0, zero `ERROR`. |
| Visual | A movie-mode capture of the title, both creation screens, the intro, the first meeting and the door gate hint (CLAUDE.md "Seeing the game"). |

Every `await` has a budget. Tests inject fresh `SceneRouter` and `UI` instances and restore `GameState` (lanes.md §8).

## 12. Build order (the plan in `progress.md` follows it)

1. Reproduce the leash and the start-mode proof. 2. `Main` start modes and the overlay switch. 3. `NewGame` and the temperament draw. 4. Menu widgets, title and settings stub. 5. Character and puppy screens. 6. `OpeningFlow`: `begin_game`, first spawn, intro, first meeting. 7. Door gate and `HomeProgress`. 8. Pause menu. 9. Merge `main` (cue and credits panel), then the Credits entries. 10. Docs and the full-flow test. 11. **`Leash.attach()` after collection (last task).**

Phase boundaries: `git fetch origin` and the §11 diff before plan, before build, before QA and before ship. The art PR 2 merge is the one I expect to need (Credits panel, the cue, new player visuals, the 2× indoor trial). Menus and screens use only the existing node contracts, so none of it changes this design.

## 13. Decisions and assumptions I will record (reversible)

- **D-074** start modes and the quick-start switch, the overlay rule. **D-075** the single temperament draw and its injected picker. **D-076** the door gate through `Events.player_moved` and an input lock, no edit to `scenes.json` or `door.gd`. **D-077** the first-meeting target and hold. **D-078** `Leash.attach()` on `dialogue_ended`, with no write of `leash.attached`. (Ids are claimed on commit and renumbered by whoever merges second, lanes.md §7.)
- **A-032** the first meeting is required to leave (above). **A-033** the dialogue wording in §8 and the menu copy are dev drafts. **A-034** name rules (1 to 12 characters).

## 14. Open questions for the owner at this checkpoint

Each has a default I will build unless you say otherwise.

1. **Is the first meeting required to leave?** Default yes (A-032). If no, the puppy is released on leaving and the kneel stays silent that outing.
2. **`AUTO` start mode via `current_scene`.** Default yes; task 1 verifies it before anything depends on it. The alternative is an explicit flag set in the three boot tests.
3. **Return to the title.** The end card's "back to the menu" (day-flow, beat 5) needs the world, router and puppy torn down, which the core has no API for. Default: not built here, pause menu has no "Quit to title", and I hand day-flow the finding. Tell me if you want me to build a teardown (a core change, so a bigger design).
4. **Edit to `house.leash` wording in the dialogue lane's file** (§7, §9). Default yes, wording only.
5. **Overlay off in the normal game** unless `-- --debug-overlay`. Default yes.
6. **Pause menu contents:** Resume, Settings (stub), Credits, Quit. Default as listed.

# Progress: opening-flow

_Plan generated 2026-12-07 from design.md (amended at checkpoint 1) · 23 tasks · milestone mode (the owner approves this plan once; verified tasks then commit without per-task approval)_

Plan alignment: mvp-plan @ 5efcb7c · serves AC-1, AC-2, AC-3, AC-4 · beats 1 · pending: none (PD-1 accepted, spec 10)

## How every task is verified

- **Suite.** One process no longer fits the 120 s alarm (OQ-D16), so run it as bounded groups, and report a timeout as a timeout, never a pass:
  `perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . -s tests/run_tests.gd -- tests/opening` (this lane, every task), then the other groups from `docs/lanes/puppy.md` "Status" (`tests/puppy`; `tests/encounter` plus `tests/npc`; `tests/core`, `tests/art`, `tests/dialogue`, `tests/world`, `tests/integration`) at tasks that touch shared code (T3, T11, T22) and before QA.
- **Boot smoke** (`--quit-after 300`: exit 0, zero `ERROR`) whenever scenes or boot code change (T3, T6, T12 and after).
- **Commit** once per verified task, `<type>(opening-flow): T<n> <title>`, with the new `.uid` files. The gitleaks hook is never bypassed.
- **Phase boundary** (before T1 now, before QA, before ship, and at T19): `git fetch origin`, the §11 diff, merge `origin/main` when the changes affect the lane.
- **Stop and ask** per CLAUDE.md. Specific stops named below: T2 (leash reproduction fails), T3 (`AUTO` rejected and a non-authorized fixture needs a change), T19 (art #12 not on `main`).

Legend: `[ ]` todo · `[>]` in progress · `[x]` done (short sha) · `[!]` blocked

## Checkpoint (2026-12-07, after T18)

**Done and committed:** T1 to T18 (HEAD `1097ec0` plus this note). Verified on the branch: `tests/opening` 129, the other groups (core, art, dialogue, world, integration) 449 together
= 578, `tests/puppy` 487, `tests/encounter` plus `tests/npc` 814: **1879 passed, 0 failed**; boot smoke exit 0, zero `ERROR`. (A group sometimes prints `0 passed, 0 failed` once and
passes on the rerun: a discovery glitch, not a failure of the code; read the count, not only the exit code.)

**Blocked:** T19 to T23 wait for art PR #12 (the Credits panel `assets/credits/credits_panel.tscn`, the generic E cue, the new player and puppy sprites and recolor surface, the 2x indoor
trial). PR #12 was OPEN when checked and `origin/main` had no change since c1d6593. Nothing else of this lane depends on it.

**To resume** (`cd ../puppy-companion-rpg-opening-flow && claude`, then `/pipeline`):
1. `git fetch origin`, run the planning-docs diff (mvp-plan §11), confirm art #12 is merged into `origin/main`. If it is not, stop again (this checkpoint stands).
2. T19: `git merge origin/main`, delete untracked `.uid` files that collide (`git clean -n -- '*.uid'`), re-run the import step, the suite groups and the boot smoke. Renumber D-/A-/OQ- ids if
   art or exports-e1 merged first (lanes.md §7). Confirm the cue on the bowl, the hook and the first-meeting target with a capture.
3. T20 Credits entries (title and pause; the panel needs `process_mode = ALWAYS` from outside so it works over the pause menu), T21 sprite previews in `scripts/menus/preview.gd`
   (the only file that draws them), T22 `Leash.attach()` in `OpeningFlow._on_dialogue_ended` for `house.leash` before `_check_goal()` (the LAST feature task), T23 the final
   keyboard-driven run in both leash orders, then QA (Verifier subagent plus Codex, once, per CLAUDE.md), `DEV_STATUS.md`, `/ship` (open the PR, do not merge).

## Task list

- [x] T1 — Reconcile ids and prove the `AUTO` start-mode detection
- [x] T2 — Reproduce the leash collection with a scripted walk
- [x] T3 — `Main` start modes, the overlay switch and `game_started`
- [x] T4 — `NewGame`: names, profile, puppy, the one temperament draw
- [x] T5 — `MenuStyle` and `MenuList`
- [x] T6 — Title screen and the `OpeningFlow` skeleton
- [x] T7 — `CreationState` (pure selection logic)
- [x] T8 — Character screen (swatch preview)
- [x] T9 — Puppy screen (swatch preview, no temperament)
- [x] T10 — `FirstSpawn` (the puppy's first cell)
- [x] T11 — `opening.json` and the `house.leash` wording
- [x] T12 — `begin_game`: new game, house, first spawn, intro, control
- [x] T13 — First meeting: target, owned hold, release, separation
- [x] T14 — `HomeProgress` and the outing-goal line
- [x] T15 — Door gate with real held movement
- [x] T16 — Pause menu (Resume, Credits seam, Quit)
- [x] T17 — Feeding guard, the full-flow test and the visual check
- [x] T18 — Lane notes, contract docs and sync docs
- [x] T19 — Merge art #12 and verify the interact cue (blocked until art #12 is on `main`)
- [x] T20 — Credits entries (title and pause)
- [x] T21 — Sprite previews replace the swatches
- [x] T22 — `Leash.attach()` after collection (the last feature task)
- [x] T23 — Final keyboard-driven opening on the integrated build (both leash orders)

## Tasks

### T1 — Reconcile ids and prove the `AUTO` start-mode detection
- **Goal:** Settle the two facts the rest depends on before any code relies on them.
- **Depends on:** none
- **Files (expected):** `docs/lanes/opening.md` (new, the findings), no code kept.
- **Acceptance:**
  - WHEN the branches and worktrees are re-read (`DECISIONS.md` and `OPEN_QUESTIONS.md` on `main`, `feat/art-pass-1b`, `feat/exports-e1`, and exports-e1's `design.md`), the claimed ids SHALL be recorded in `docs/lanes/opening.md`: D-083 onward, A-032 onward, OQ-D29 onward, OQ-G22 onward are still free, or the next free ones are named.
  - WHEN a temporary one-line print of `get_tree().current_scene` is added to `Main._ready()` and the project is run as a real main scene (`--path . --quit-after 60`, and `--headless`), the value at `_ready` SHALL be recorded (is it `Main` itself?). The same print under the test runner (`-s tests/run_tests.gd -- test_main_boot`) SHALL be recorded (is it null?). The temporary print is reverted and never committed.
  - The result SHALL be written as "AUTO keeps" or "AUTO rejected: explicit modes, QUICK in the boot fixtures", which decides T3.
- **Tests:** none, this is an investigation. The evidence (the exact commands and outputs) goes into `docs/lanes/opening.md`.
- **Status:** done (see `docs/lanes/opening.md`: AUTO keeps; ids D-083..D-089, A-032..A-039, OQ-D29..OQ-D39)

### T2 — Reproduce the leash collection with a scripted walk
- **Goal:** Find out whether the leash can be collected at all, so the fix targets the real fault, and relay what is found to art.
- **Depends on:** T1
- **Files (expected):** `tests/opening/test_leash_reachability.gd` (new), `docs/lanes/opening.md`.
- **Acceptance:**
  - WHEN a real `SceneRouter` (tiny fade) loads the house and the real `PlayerController` is walked from `spawn:start` to (7,8) and turned down, pressing `interact` SHALL emit `interaction_requested` for `house.leash` and set `day1.has_leash` to Bool `true`, with the real dialogue director and a fresh UI.
  - The same walk to the food bowl (stand at (9,1) facing right, or (10,2) facing up) SHALL set `day1.fed_puppy`, and a second visit SHALL apply no further stat change.
  - A passing scripted walk proves only that path. The task SHALL also reproduce the owner's experience before any conclusion: boot the real game (`MENU` mode once T3 exists, else `QUICK` with the real dog following), then try the leash from every walkable neighbor of the hook and from the doormat cells, with the real following puppy possibly standing on (7,8), by key events through the real input path, and by a movie-mode capture of the house with a person-eye look at what the hook looks like. Record the exact evidence: start cell, facing, key sequence, the puppy's cell, the result, and what the screen shows. (T2 runs before T3, so the `QUICK` boot is used; it is repeated in `MENU` mode in T17 and T23.)
  - The exact evidence SHALL be written under "For art" in `docs/lanes/opening.md` as reproduction steps art can run. No conclusion that identification is the only cause is drawn from the passing test alone.
  - IF the leash walk fails, THEN the cause SHALL be written in `docs/lanes/opening.md`, the task is marked `[!]`, and I stop and report. I do not edit the map, the world lane or art's cue.
  - WHEN the scripted path passes, the note says only "this path collects it" and lists which scenarios were and were not reproduced.
- **Tests:** the file above (this is the deliverable).
- **Status:** done (passes; evidence in `docs/lanes/opening.md` "For art"; owner experience not fully reproduced, stated there)

### T3 — `Main` start modes, the overlay switch and `game_started`
- **Goal:** `Main` can boot to a title (no world yet) or straight into the house, and publishes what `booted` and `game_started` mean.
- **Depends on:** T1
- **Files (expected):** `scripts/core/main.gd`, `tests/core/test_main_boot.gd`, and only if T1 says `AUTO` is rejected: `tests/puppy/test_puppy_m2_boot.gd`, `tests/encounter/encounter_fixture.gd` (one `start_mode = QUICK` line each, no other change).
- **Acceptance:**
  - WHEN `start_mode` is `QUICK`, `_ready()` SHALL behave exactly as before (same order `WindowFit.fit`, `_install_dialogue()`, `_install_npcs()`, `_install_encounters()`, `go_to`; overlay installed; `booted(ok)` after the first `go_to`) and `game_started(ok)` SHALL fire once right after `booted`.
  - WHEN `start_mode` is `MENU`, `_ready()` SHALL keep the same install order, SHALL NOT call `GameState.new_game`, `go_to` or create a world, SHALL NOT install the overlay (`get_overlay()` is null), and SHALL emit `booted(true)`. `get_opening()` is null until T6.
  - WHEN `start_mode` is `AUTO`, it SHALL resolve to `MENU` only when this node is the tree's `current_scene` and the user arg `--quick-start` is absent, else `QUICK` (kept only if T1 says so). `--debug-overlay` SHALL install the overlay in `MENU`.
  - Every existing check in `test_main_boot.gd`, `test_puppy_m2_boot.gd` and the encounter fixtures SHALL pass unchanged.
- **Tests:** mode resolution as a pure static function; `MENU` boot has no world, no overlay, no puppy in the tree; `QUICK` fires `game_started` once; the install order is unchanged. Suite groups `tests/core`, `tests/puppy`, `tests/encounter`, boot smoke.
- **Status:** done (12 opening tests; core/puppy/encounter/npc groups and boot smoke green)

### T4 — `NewGame`: names, profile, puppy, the one temperament draw
- **Goal:** One pure place builds the player profile and the puppy and assigns the temperament exactly once (spec 08).
- **Depends on:** T1
- **Files (expected):** `scripts/menus/new_game.gd` (+ `.uid`), `tests/opening/test_new_game.gd`.
- **Acceptance:**
  - WHEN `create_puppy(db, breed_id, fur_id, name, picker)` runs with a fixed picker returning 0, 1 or 2, the puppy SHALL get the matching temperament id from `db.list_temperaments()`, `breed_id` / `fur_id` / `name` as given, and stats equal to `PuppyState.from_balance()` (no change to `data/balance/puppy.json`).
  - The picker SHALL receive only the count, never the breed, fur or name.
  - WHEN the picker returns an out-of-range value, the puppy SHALL get index 0 and `get_errors()` and `push_error` SHALL name it, without a crash.
  - WHEN `ensure_temperament(puppy, db, picker)` runs on a puppy that already has a valid temperament, it SHALL return without calling the picker and change nothing. WHEN the puppy went through `GameState.to_dict()` / `from_dict()`, the temperament SHALL be the first draw.
  - Name rules (A-034): trimmed, 1 to 12 characters of letters, digits, space, apostrophe, hyphen; empty returns the default suggestion; anything else is rejected with a reason.
  - WHEN an unknown breed or fur is passed, no puppy SHALL be half-built: the call reports the problem and returns null.
  - The module SHALL contain no random call (a source-scan test; the randomness lives in the node layer's picker, T6).
- **Tests:** the bullets above, each as a test. Restores `GameState` where touched.
- **Status:** done (11 tests green)

### T5 — `MenuStyle` and `MenuList`
- **Goal:** The shared look and a keyboard list that supports disabled entries.
- **Depends on:** T1
- **Files (expected):** `scripts/menus/menu_style.gd`, `scripts/menus/menu_list.gd` (+ `.uid`s), `tests/opening/test_menu_list.gd`.
- **Acceptance:**
  - `MenuStyle` SHALL expose the spec 05 §7 colors (plum `#291F33` at 94%, border `#EDDBBD`, body `#F5F0E6`, accent `#FFD673`), a panel style builder, and an optional font theme that loads `res://assets/ui/ui_font.gd` only if it exists (no error when it does not).
  - WHEN `move_down` is pressed, `MenuList` SHALL move the cursor to the next enabled entry, wrapping, and SHALL skip a disabled entry. WHEN `confirm` or `interact` is pressed it SHALL emit `chosen(id)` for the enabled entry under the cursor. A disabled entry SHALL never be emitted. `cancel` SHALL emit `cancelled` only if enabled for that list.
  - Keys SHALL be read in `_input` and marked handled, so nothing underneath sees them; an echo of a held key SHALL do nothing.
  - An all-disabled list SHALL not crash and SHALL emit nothing.
- **Tests:** the cursor and emission logic through a pure inner state class; a node test with real `InputEvent`s.
- **Status:** done (10 tests green)

### T6 — Title screen and the `OpeningFlow` skeleton
- **Goal:** In `MENU` mode the player sees New Game, Continue (greyed), Credits, Quit.
- **Depends on:** T3, T5
- **Files (expected):** `scripts/menus/title_screen.gd`, `scripts/menus/opening_flow.gd` (+ `.uid`s), `scripts/core/main.gd` (installs the flow, `get_opening()`), `tests/opening/test_title_screen.gd`.
- **Acceptance:**
  - WHEN `Main` boots in `MENU` mode, a `CanvasLayer` (layer 12) with the title SHALL be visible on a plain background, and the entries SHALL be, in order, New Game, Continue (disabled), Credits, Quit. There SHALL be no Settings entry.
  - WHEN Quit is chosen, the injectable `quit` callable SHALL be called (the tests never quit the tree).
  - WHEN New Game is chosen, `OpeningFlow` SHALL emit `new_game_requested` (T12 consumes it). WHEN Credits is chosen, `credits_requested` SHALL fire (T20 wires it).
  - The node layer SHALL own the `RandomNumberGenerator`-backed picker `OpeningFlow.default_picker`, injectable for tests.
  - The title layout SHALL read the viewport size, never 480×270.
- **Tests:** entries and order, Continue skipped, Quit calls the callable, no `Settings` string anywhere in the menu scripts, boot smoke in `MENU` (headless `--quit-after` in a real run shows the title, zero `ERROR`).
- **Status:** done (7 title tests (40 opening total), boot smoke in MENU: exit 0, zero ERROR, capture checked)

### T7 — `CreationState` (pure selection logic)
- **Goal:** The character and puppy choices as plain data, testable without a screen.
- **Depends on:** T4
- **Files (expected):** `scripts/menus/creation_state.gd` (+ `.uid`), `tests/opening/test_creation_state.gd`.
- **Acceptance:**
  - WHEN built from a `ContentDB`, it SHALL start on the first preset, its default clothing colors, the first breed and its first fur.
  - WHEN the preset changes, the clothing colors SHALL reset to that preset's defaults. Cycling a palette color SHALL wrap in both directions over `get_clothing_palette()`. WHEN the breed changes, the fur SHALL reset to that breed's first fur and the fur list SHALL be that breed's two.
  - WHEN `build()` is called with valid names, it SHALL return a `PlayerProfile` and call `NewGame.create_puppy` through the injected picker exactly once per call.
  - It SHALL expose no temperament and no stat (the state has no such member; asserted).
- **Tests:** each bullet; the ContentDB is the shipped data and one fixture with a single breed.
- **Status:** done (8 tests green)

### T8 — Character screen (swatch preview)
- **Goal:** Character, clothing colors and name, keyboard only.
- **Depends on:** T6, T7
- **Files (expected):** `scripts/menus/character_screen.gd`, `scripts/menus/preview.gd` (+ `.uid`s), `tests/opening/test_character_screen.gd`.
- **Acceptance:**
  - WHEN the screen opens, up/down SHALL move between the Character, Top and Bottom rows, left/right SHALL cycle the row's choices (wrapping), and the swatch SHALL update to the preset's skin color and the chosen top and bottom colors.
  - WHEN the player moves past the last row, a name field SHALL take the keyboard (placeholder shows the default), and Enter SHALL confirm only a name that passes `NewGame` rules; a rejected name SHALL show its reason and stay put. Esc SHALL go back one step, and from the first step back to the title.
  - The preview SHALL be drawn only through `Preview` (one function), so T21 swaps it for the sprites. The swatch is marked a development placeholder in the file header (A-035).
  - Every control SHALL be reachable and operable with the keyboard alone.
- **Tests:** real key events through the node; the rows and the rejection reason text; Esc path.
- **Status:** done (8 tests, 56 opening total; swatch Preview is a labelled dev placeholder)

### T9 — Puppy screen (swatch preview, no temperament)
- **Goal:** Breed, fur and name, with nothing about temperament.
- **Depends on:** T8
- **Files (expected):** `scripts/menus/puppy_screen.gd` (+ `.uid`), `tests/opening/test_puppy_screen.gd`.
- **Acceptance:**
  - WHEN the screen opens, left/right on Breed SHALL cycle the three breeds, on Fur the breed's two furs, and the swatch SHALL show the fur color. The name step and Esc behave as in T8.
  - WHEN the name is confirmed, the screen SHALL emit `puppy_chosen` with the built state, drawn once through the picker.
  - No label, placeholder, preview text, tooltip or help line SHALL contain a temperament id or label (`curious`, `cautious`, `playful`, `Curious`, ...) or a stat name or number. A test walks every `Label`, `LineEdit` and `Button` text on both screens and on the title.
- **Tests:** keys, the no-temperament walk, the picker is called once per confirmed puppy (Esc and back do not draw).
- **Status:** done (6 tests, 62 opening total)

### T10 — `FirstSpawn` (the puppy's first cell)
- **Goal:** A pure rule that never hides the puppy behind the player (OQ-D22, R5).
- **Depends on:** T1
- **Files (expected):** `scripts/menus/first_spawn.gd` (+ `.uid`), `tests/opening/test_first_spawn.gd`.
- **Acceptance:**
  - WHEN `choose_cell(grid, player_cell, excluded, puppy)` runs, it SHALL try, in order, three east, three west, two below, then one east, one west, one below, and return the first walkable, unoccupied cell not in `excluded`. It SHALL never return the player's cell or `player_cell + UP`, for any facing, even when every other candidate is blocked (then `NO_CELL`).
  - On the real house at `spawn:start` the result SHALL be (8,5). On the real neighborhood at `spawn:from_house` the puppy lane's own placement SHALL be asserted (regression guard) not to be the player's cell or the cell above.
- **Tests:** a synthetic grid with all four facings and blocked neighbors; the two real maps.
- **Status:** done (7 tests; house start gives (8,5); neighborhood arrival not hidden)

### T11 — `opening.json` and the `house.leash` wording
- **Goal:** The authored lines (dev drafts) and the clip-on wording spec 09 requires.
- **Depends on:** T1
- **Files (expected):** `data/dialogue/opening.json` (new), `data/dialogue/house.json` (the `house.leash` entry only), `tests/opening/test_opening_dialogue.gd`, and any existing dialogue test that asserts the old leash text.
- **Acceptance:**
  - WHEN `DialogueDB.load_default()` loads, `opening.intro` (3 panels), `opening.front_door.meet_first` and `opening.goal` (2 panels) SHALL be present with no validation error, no id duplicated across files, and every panel within the dialogue panel's capacity with a 12-character `{player}` and `{puppy}` substituted.
  - `house.leash` SHALL say the leash is clipped onto `{puppy}`'s collar, keep its three temperament reaction lines, set `day1.has_leash` exactly as before, and its already-have variant SHALL say it is already clipped on. No other `house.json` entry changes (a test compares the other entries byte for byte against `main`).
  - The file `_note`s SHALL mark the wording provisional (A-033).
- **Tests:** the bullets; the full `tests/dialogue` group stays green.
- **Status:** done (7 tests; edits to two other lanes' tests (test_content_house leash wording, test_walk_content id count) recorded for the contract list; groups green (525))

### T12 — `begin_game`: new game, house, first spawn, intro, control
- **Goal:** From the title to the first moment of control in the house, with a stable puppy start.
- **Depends on:** T6, T9, T10, T11
- **Files (expected):** `scripts/menus/opening_flow.gd`, `tests/opening/test_begin_game.gd`.
- **Acceptance:**
  - WHEN the player confirms New Game, character and puppy, `OpeningFlow.begin_game(profile, puppy)` SHALL call `GameState.new_game(profile, puppy)`, `puppy.refresh_color(db)` on the dog, `await router.go_to("house", "start")`, then place the puppy with `FirstSpawn`, `hold()` it, play `opening.intro`, and only then release the input lock to the player. `Main.game_started(true)` SHALL fire after that `go_to`.
  - WHEN `begin_game` runs, the puppy's temperament SHALL be the one drawn at T9 (the flow never draws again). Calling `begin_game` again with the same puppy SHALL not change it.
  - WHEN a `go_to` fails, the flow SHALL report it, `game_started(false)` SHALL fire, and the title SHALL stay reachable (no stuck lock).
  - At the moment control returns, the puppy SHALL be on a free cell east of the player, adjacent cells and the cell above the player SHALL be unoccupied by it, and `get_input_lock_reasons()` SHALL be empty.
  - No debug overlay and no stat UI SHALL exist in `MENU` mode (asserted by tree scan).
- **Tests:** a real `Main` in `MENU` mode with injected router (tiny fade), fresh UI, fixed picker; per temperament (0, 1, 2).
- **Status:** done (6 tests, 82 opening total; boot smoke clean; game_started fires after the intro (player can act))

### T13 — First meeting: target, owned hold, release, separation
- **Goal:** The player walks to the held puppy, presses E, and the meeting completes and hands the puppy back.
- **Depends on:** T12
- **Files (expected):** `scripts/menus/first_meeting.gd` (+ `.uid`), `scripts/menus/opening_flow.gd`, `tests/opening/test_first_meeting.gd`.
- **Acceptance:**
  - WHEN `begin_game` finishes, an `Interactable` named `FirstMeeting` (`follow_owner_cell`, `interaction_id` and `dialogue_id` `puppy.first_meeting`) SHALL be a child of the dog and `dog.is_held()` SHALL be true with the hold owned externally.
  - WHEN the player walks east two cells and presses E (real `PlayerController` input), `puppy.first_meeting` SHALL play, pressing toward the held puppy SHALL only turn the player (never swap), and the puppy SHALL stay at least one cell from the player's cell and never on the cell above it.
  - WHEN the dialogue ends with `day1.met_puppy` true, the flow SHALL call `release()` exactly once, free the target, and leave `is_held()` false. The flow SHALL release only a hold it took itself (it records that it called `hold()` on an unheld dog) and only while the dog is still held, and SHALL do nothing otherwise. No claim is made about another caller's hold: the dog's API cannot tell the two apart.
  - WHEN E is pressed on the puppy afterward with nothing else in front, the puppy lane's kneel path SHALL be reachable (no target in front).
  - WHEN the meeting is interrupted (the player leaves the house first; a scene change; a failed swap that rolls back; the dialogue director freed; the target, the dog or `Main` freed mid-meeting), cleanup SHALL release the flow's own hold at most once, free the target, leave no listener connected to `Events` or the dog, and leave the lock set empty. Each case is a test.
  - Each of the three options with each of the three temperaments SHALL complete with its authored reaction line (AC-2 evidence: the nine lines differ by temperament for the same option).
- **Tests:** the bullets, with real input and a real dialogue director.
- **Status:** done (13 tests (95 opening total); ownership claim limited to what the flow recorded (stated in design §7 and the tests))

### T14 — `HomeProgress` and the outing-goal line
- **Goal:** Know what is missing (meet, food, leash) and say the walk's goal once.
- **Depends on:** T13
- **Files (expected):** `scripts/menus/home_progress.gd` (+ `.uid`), `scripts/menus/opening_flow.gd`, `tests/opening/test_home_progress.gd`.
- **Acceptance:**
  - `HomeProgress.missing(state)` SHALL return the missing items among `meet` (`day1.met_puppy`), `food` (`day1.fed_puppy`), `leash` (`day1.has_leash`), each only when the flag is not Bool `true`, for all 8 combinations, in that order.
  - WHEN `house.food_bowl` or `house.leash` or `puppy.first_meeting` ends, nothing is missing **and `Leash.is_attached()` is true**, `opening.goal` SHALL play once and set `opening.goal_given`. A second completion SHALL not replay it. It SHALL not play while anything is missing or the leash is not attached, so the goal line always follows a successful attachment. Until T22 wires `attach()` the goal cannot play in the real game; T14's tests call `Leash.attach()` on a test state to prove the rule, T22 adds the wiring and T23 the end-to-end proof, in both leash orders.
  - The goal line SHALL name the park (AC-4: the player can say what the walk is for).
- **Tests:** the 8 combinations; once-only; ordering after another dialogue's end (no overlap with an open dialogue).
- **Status:** done (7 tests; the goal needs the attached leash (tests call the puppy lane's Leash.attach() until T22))

### T15 — Door gate with real held movement
- **Goal:** Stepping on the front door before the prerequisites gives one hint, stays inside, and never sticks.
- **Depends on:** T14
- **Files (expected):** `scripts/menus/home_gates.gd` (+ `.uid`), `scripts/menus/opening_flow.gd` (installs it only in `MENU` mode), `tests/opening/test_home_gates.gd`.
- **Acceptance:** (all with a real `Main` in `MENU` mode, real `PlayerController`, real router, real `Door`, real input actions)
  - WHEN the player holds *down* from above the door with meet, food, leash, or any combination missing, there SHALL be no transition (`get_current_scene_id()` stays `house`), exactly one hint dialogue SHALL play (`opening.front_door.meet_first` when meeting is missing, else `house.front_door.hint` whose variant matches food, leash or both), the player SHALL end on the cell above the door, and the lock set SHALL be empty.
  - WHILE the key stays held after the hint, the gate SHALL block and step back silently with no second hint; WHEN the player moves to another cell or releases all keys, the gate SHALL re-arm and the next approach shows one hint again. Two hints SHALL never be open at once.
  - The lock SHALL be popped on every path: step back refused (the cell above blocked, the player is placed), dialogue returning without a result, a scene change mid-hint, `_exit_tree`. Each is a test asserting `get_input_lock_reasons()` is empty.
  - WHEN nothing is missing, the same held key SHALL leave through the door. WHEN the player walks back in and out again, there SHALL be no gate on arrival and the second exit SHALL leave.
  - In `QUICK` mode the gate SHALL not exist (the foundation walkthrough in `test_main_boot` still leaves freely).
  - `data/scenes.json` and `scripts/world/door.gd` SHALL be unchanged.
- **Tests:** the bullets; the AC-3 matrix (food, leash, both) through the real dialogue text.
- **Status:** done (13 tests with real held movement (stable over 3 runs); no transition before prerequisites, one hint per approach, no stuck lock, leave and re-enter)

### T16 — Pause menu (Resume, Credits seam, Quit)
- **Goal:** Esc in play opens a small pause menu.
- **Depends on:** T5, T12
- **Files (expected):** `scripts/menus/pause_menu.gd` (+ `.uid`), `scripts/menus/opening_flow.gd`, `tests/opening/test_pause_menu.gd`.
- **Acceptance:**
  - WHEN `cancel` is pressed in the world with no input lock held, the menu SHALL open with Resume, Credits, Quit (no Settings) and SHALL push the lock `pause`. WHEN `cancel` is pressed with any lock held (a dialogue, a choice, the gate, an encounter, the credits panel), the menu SHALL NOT open.
  - **Pause SHALL suspend gameplay, not only block input.** WHILE the menu is open, `SceneTree.paused` SHALL be true, the menu, the Credits panel and the dialogue-free UI SHALL keep running (`PROCESS_MODE_ALWAYS` on the menu and on the Credits panel instance, set from outside), and an NPC's route, the dog's brain and timers (kneel cooldown, needs ticks, Energy drain), tweens bound to paused nodes and any gameplay timer SHALL not advance (tests count NPC steps and `dog.tick` effects across a paused interval of real frames). WHEN the menu closes, the tree's pause state SHALL be restored to what it was when the menu opened (not blindly `false`), including after Credits opened from it, after Quit's callable returns, and after the menu node is freed while open.
  - WHEN Resume or Esc is pressed it SHALL close and pop `pause` exactly once, and never any other reason. Freed while open, it SHALL pop it.
  - WHEN Quit is chosen the injectable `quit` callable SHALL be called. WHEN Credits is chosen `credits_requested` SHALL fire (the seam T20 fills). Esc while a dialogue's choice is open SHALL still be left to the choice (UI `allow_cancel`).
  - Resume and Credits SHALL stay operable while paused (real key events reach them; the Credits `closed` signal returns to the menu with the tree still paused).
  - The menu SHALL exist only in `MENU` mode.
- **Tests:** the bullets with real key events and a real dialogue open/closed; a paused NPC and dog over many frames; pause state restored when it was already paused by something else before opening.
- **Status:** done (9 tests: real tree pause (NPC, puppy, player stop; cooldown frozen), pause state restored, Resume/Credits operable; Credits panel wiring is T20)

### T17 — Feeding guard, the full-flow test and the visual check (preliminary; T23 repeats it on the integrated build)
- **Goal:** Prove the whole opening works as the owner will play it, and look at it.
- **Depends on:** T15, T16
- **Files (expected):** `tests/opening/test_opening_flow.gd`, `docs/features/opening-flow/visual-check.md`.
- **Acceptance:**
  - WHEN a real `Main` in `MENU` mode is driven by key events from the title through New Game, character, puppy, the intro, the first meeting, the bowl, the leash and the door, the player SHALL arrive in the neighborhood with `day1.met_puppy`, `day1.fed_puppy` and `day1.has_leash` true, the puppy following (not held), and no stuck lock, for each temperament (picker 0, 1, 2) (AC-1 for the opening, AC-2).
  - Feeding SHALL apply its effects once: a second bowl visit changes no stat and the `already_fed` line plays.
  - A movie-mode capture (`--write-movie`, probe `SceneTree` script, `--max-fps`) SHALL be taken of the title, both creation screens, the intro, the first meeting, the bowl, the leash, the door hint and the step outside; findings (including the longest 12-character names in the dialogue panel, the puppy's visibility, and any following puppy that stands on the cell above a walking player) are written in `visual-check.md`. Findings that belong to art or to Emma are relayed in `docs/lanes/opening.md` "For art", with no fix here.
  - No Godot process SHALL be left running.
- **Tests:** the first bullet, as an integration test.
- **Status:** done (3 flow tests (129 opening total, stable x2), visual-check.md section 1; preliminary: T23 repeats it on the integrated build)

### T18 — Lane notes, contract docs and sync docs
- **Goal:** Everything another lane or the planning chat needs is on this branch.
- **Depends on:** T17
- **Files (expected):** `docs/lanes/opening.md`, `docs/workflow/lanes.md` §10 (the `Main` row), `docs/technical-design.md` §3, `docs/DECISIONS.md`, `docs/OPEN_QUESTIONS.md`, `docs/DEV_STATUS.md` (updated again before ship).
- **Acceptance:**
  - `docs/lanes/opening.md` SHALL list: the contract changes with file, exact API, why and affected lanes; the published `booted` / `game_started` meaning for day-flow and audio-m1; "Needs from other lanes": return-to-title teardown (owner: integrator, consumer: day-flow) and audio-m1's Settings entry and sliders; "For art": the leash reproduction and the visual-check relays; "For puppy": the follow-behind-the-player observation if it occurred; the as-built interface.
  - `DECISIONS.md` SHALL carry D-083 to D-087 and A-032 to A-035 as `planned (opening-flow)`; `OPEN_QUESTIONS.md` SHALL carry any new question, with the return-to-title dependency recorded as a development question.
  - The ids SHALL be re-checked against `origin/main` and the other branches just before this commit.
- **Tests:** none, docs. The `tests/core` group stays green (docs are not tests, but the lanes.md edit is checked by the suite's doc cross-checks if any).
- **Status:** done (docs: lane notes, DECISIONS D-083..D-089 and A-032..A-036 (planned), OQ-D29 and OQ-D30, lanes.md section 10, technical-design section 3; DEV_STATUS is updated before ship)

### T19 — Merge art #12 and verify the interact cue
- **Goal:** Bring in the Credits panel, the generic E cue and the new player visuals, and confirm nothing in this lane broke.
- **Depends on:** T18, and art #12 merged to `main` (phase boundary: `git fetch origin` and the §11 diff, then merge `origin/main`)
- **Files (expected):** none of this lane's own; merge conflicts only (`docs/lanes/art.md`, `CREDITS.md`, `docs/DECISIONS.md` ids renumbered if needed).
- **Acceptance:**
  - WHEN art #12 is not on `main`, this task is `[!]`, and I stop and ask (CLAUDE.md). I do not rewrite the order.
  - WHEN merged, the suite groups and the boot smoke SHALL pass after the import step.
  - The cue SHALL be confirmed (not built) by a capture: it shows on the house bowl, the leash and the first-meeting target when facing them. I add no cue code. If the cue does not appear on my runtime-added target, the finding is relayed to art in `docs/lanes/opening.md`, no competing fix.
  - The `house` framing (2× trial) SHALL not break the screens or the first spawn (the visual check is repeated for the house frames).
  - DECISIONS ids are renumbered if art or exports merged first (lanes.md §7).
- **Tests:** the suite groups and the boot smoke.
- **Status:** done (art #12 merged (370aadd); origin/main merged into the lane (docs conflicts resolved keeping both sides, my D-083..D-089 and OQ-D29..D30 untouched, art's D-074 and OQ-D27..D28 kept); import ran; all nine groups verified by discovery count: 2048 discovered = 2048 passed; the cue is confirmed by 3 tests, none of it built here; the 2x framing is checked in the T23 capture)

### T20 — Credits entries (title and pause)
- **Goal:** Credits opens the art panel from both menus, keyboard only.
- **Depends on:** T19
- **Files (expected):** `scripts/menus/opening_flow.gd`, `tests/opening/test_credits_entries.gd`.
- **Acceptance:**
  - WHEN Credits is chosen from the title or the pause menu, `assets/credits/credits_panel.tscn` SHALL be instanced once, `open()` called, and the menu SHALL hand focus back when `closed` fires, with the same cursor entry still selected.
  - The panel's lock reason `credits` SHALL be held while it is open and released on `closed` (nothing else popped). Opening Credits twice SHALL not stack panels. WHEN Esc closes the panel from the pause menu, the pause menu SHALL not also close or reopen.
  - Both entries SHALL be reachable by keyboard alone (spec 05 §8.7).
- **Tests:** the bullets with the real panel and real key events.
- **Status:** done (4 tests; title and pause entries open art's panel once, the panel runs over the paused tree, Esc returns to the menu with its cursor; opening group 136 discovered = 136 passed)

### T21 — Sprite previews replace the swatches
- **Goal:** The creation screens show the actual player and puppy sprites.
- **Depends on:** T19
- **Files (expected):** `scripts/menus/preview.gd`, `tests/opening/test_preview.gd`.
- **Acceptance:**
  - WHEN the character screen shows a preset with chosen top and bottom colors, `Preview` SHALL draw the same sprite and recolor the in-game player uses (through art's public surface, no copy of art's recolor code), and the puppy screen SHALL draw the chosen breed and fur from the dog's art.
  - IF art's public surface for either is missing, this task is `[!]`, the gap is relayed to art, and the swatch stays as a labelled placeholder (A-035) with the owner told it cannot ship that way (06 §2.8).
  - Texture-loading tests SHALL pass after the import step.
- **Tests:** the preview draws a non-empty frame at the right size for each preset and each breed and fur; no `Linear` texture filter.
- **Status:** done (5 preview tests + updated screen tests; PlayerVisual with injected profile and the fur sheets via DogVisual.resolve_entry, swatch only as the no-import fallback; opening 141 discovered = 141 passed)

### T22 — `Leash.attach()` after collection (the last task)
- **Goal:** Collecting the leash clips it on (spec 09, PD-4 Option A).
- **Depends on:** T20, T21 (the last feature task of this lane)
- **Files (expected):** `scripts/menus/opening_flow.gd`, `tests/opening/test_leash_attach.gd`, `docs/lanes/opening.md`, `docs/DEV_STATUS.md`.
- **Acceptance:**
  - WHEN `house.leash` ends (`Events.dialogue_ended`) and `day1.has_leash` is Bool `true`, the flow SHALL call `Leash.attach()` once and `Leash.is_attached()` SHALL be true. A repeat visit SHALL leave it attached and write nothing.
  - WHEN `day1.has_leash` is not Bool `true` (for example a string `"true"`, or unset), `attach()` SHALL be refused and nothing SHALL be written.
  - No file in this lane SHALL write `leash.attached` or clear `day1.has_leash` (the puppy lane's source scan test and a new scan of `scripts/menus/` both pass).
  - WHEN the player then leaves, the outdoor leash line SHALL be visible through the puppy lane's own code (this lane only observes it in the capture); following SHALL be unchanged.
  - The full-flow test (T17) SHALL be extended to assert `Leash.is_attached()` at the door and after the walk starts.
- **Tests:** the bullets; the full suite groups, boot smoke, and a last short capture.
- **Status:** done (6 tests + a type-safety fix found by them (a String flag raised a script error in two == true checks); attach called on the leash dialogue's end, goal after it in both orders; opening 148 discovered = 148 passed)

### T23 — Final keyboard-driven opening on the integrated build
- **Goal:** Prove the finished opening once everything is in: real sprites, the contextual cue, Credits and the attached leash.
- **Depends on:** T22
- **Files (expected):** `tests/opening/test_opening_flow.gd` (extended), `docs/features/opening-flow/visual-check.md` (second section), `docs/lanes/opening.md`.
- **Acceptance:**
  - WHEN a real `Main` in `MENU` mode is driven by key events only from the title to the step outside, in both orders (**leash collected last**: meet, feed, leash; **leash collected first**: leash, then meet and feed in either order), the player SHALL end outdoors with all three flags true, `Leash.is_attached()` true, the puppy following and not held, no stuck lock, and `opening.goal` played exactly once, **after** the attachment in every order (the goal never plays while `Leash.is_attached()` is false).
  - The run SHALL go through Credits from the title and from the pause menu and back (the panel's text readable, the lock released), and through a pause with NPC movement and the puppy's timers frozen and then resumed.
  - The movie-mode capture SHALL show the real player and puppy sprites on the creation screens, the contextual cue on the leash, the bowl and the puppy, and the outdoor leash line; findings are written in `visual-check.md`, art-owned ones relayed.
  - Each temperament (picker 0, 1, 2) SHALL complete the run.
  - No Godot process SHALL be left running.
- **Tests:** the run above as integration tests, plus the boot smoke.
- **Status:** done (2 final-run tests x 3 temperaments (150 opening tests); all nine groups verified by discovery count, 2069 discovered = 2069 passed; boot smoke clean; visual-check.md section 2)

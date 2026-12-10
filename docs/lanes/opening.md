# Opening lane notes (opening-flow)

Running notes for the opening lane (`scripts/menus/`, `scenes/menus/`, `scenes/main/`, the `_ready()` body of `scripts/core/main.gd`,
`data/player/`, `tests/opening/`). Append, don't rewrite (lanes.md §7). Design: `docs/features/opening-flow/design.md`. Plan and status:
`docs/features/opening-flow/progress.md`.

## Ids claimed (reconciled 2026-12-07, T1)

Read from `main`, `feat/art-pass-1b` (PR #12), `feat/exports-e1` (its design and progress).

| Kind | Others | Opening-flow claims |
|---|---|---|
| Decisions | `main` ends at D-072. art-pass-1b: D-061, D-062, D-069, D-073. exports-e1: **D-090 onward** (E-10) | **D-083 to D-089** |
| Assumptions | art: up to A-031. exports-e1: **A-040 onward** | **A-032 to A-039** |
| Open questions | art: OQ-D22 to OQ-D28 (OQ-D22 is the hidden puppy; PR #12 keeps OQ-D27 and OQ-D28). exports-e1: **OQ-D40 onward**. `main`/puppy: OQ-G21 | **OQ-D29 to OQ-D39**, **OQ-G22 onward** |

Whoever merges second renumbers (lanes.md §7). The design's older note that exports starts at D-074 is stale and was corrected.

## `Main` start-mode detection (T1 evidence)

A temporary one-line print of `get_tree().current_scene` at the top of `Main._ready()` (reverted, never committed), 2026-12-07, Godot 4.7.2:

| Run | Command | `current_scene == self` at `_ready` |
|---|---|---|
| Real main scene | `godot --headless --path . --quit-after 60` | **true** (`current_scene` is `Main`, parent is the root window) |
| Test runner | `godot --headless --path . -s tests/run_tests.gd -- test_main_boot test_puppy_m2_boot` (10 `Main` boots) | **false** (`current_scene` is null; `Main`'s parent is the root window too, so a parent check would not tell them apart) |

**Decision: `AUTO` keeps.** Boot fixtures that instantiate `main.tscn` under the runner resolve to `QUICK` without any edit to their files.

## For art: leash collection, what was and was not reproduced (T2, 2026-12-07)

Test: `tests/opening/test_leash_reachability.gd` (5 tests, all pass). Real `Main` in the quick-start boot, a fresh `SceneRouter` and UI, the real
`PlayerController` and real following puppy, the real `DialogueDirector` with the real `data/dialogue/house.json`, real movement
(`Input.action_press`) and real key events (`Viewport.push_input`). Graybox art (art #12 is not on `main`).

**Reproduced (this path works):** from `spawn:start` (5,5): hold down to (5,8), hold right to (7,8), arrive facing **right**, press down once
(the hook tile is solid, so the player only turns to face down), press E: dialogue `house.leash` opens, E advances it, it closes, `day1.has_leash` is
`true`, no lock left. Also works when the puppy is standing on (7,8): walking into it swaps places and the same steps follow.

**Reproduced (a player's likely failures, not bugs):**
- **E while still facing right** (the facing you arrive with): nothing happens. No cue, no message, no sound.
- **Pressing down from (6,8)** (the cell beside the hook, above the door): steps onto the door (6,9) and **leaves the house**, with no gate today
  (the gate is this lane's task, T15). The collected flag stays unset.
- **(7,8) is the only cell that faces the hook.** The hook's other neighbors are the door cell (6,9) (standing there fires the door) and walls.
  The player has to arrive at (7,8) and then press *down into a wall tile* to turn. Nothing says that.
- **What the screen shows** (movie-mode capture, `--write-movie`, frame 50 of a normal boot, 480×270): the hook is one orange tile in the bottom wall
  row, right of the teal door tile. It looks like part of the wall. The puppy is **not visible at all** at the start (it is on the cell above the
  player, behind the 16×32 player picture: OQ-D22 / R5, fixed by this lane's T10 and T12).

**Not reproduced, so no conclusion is drawn:** the owner's real keyboard and window (I used the physical key events the project maps: E = 69),
art #12's new house frames and the 2× indoor trial, and whatever route the owner actually took. **Please send me the owner's exact steps** (start,
keys, where they stood) if the leash still fails after the cue lands; I will rerun them as a test. Until then this note says only that the path
above collects the leash and which plausible paths do not.

## Coordination update (owner, 2026-12-07, during the build)

Art PR #12 keeps **OQ-D27 and OQ-D28**. opening-flow's development-question ids start at **OQ-D29** (up to OQ-D39), below exports-e1's OQ-D40
reservation. No `OPEN_QUESTIONS.md` row had been written yet, so only the notes in this file, `design.md` §13 and `progress.md` T1 were renumbered.
Decisions D-083 to D-089 and assumptions A-032 to A-039 are unchanged. The art worktree was not touched.

## opening-flow as built (T1 to T18; T19 to T23 follow the art merge)

Design: `docs/features/opening-flow/design.md`. Plan and status: `docs/features/opening-flow/progress.md`. Visual check:
`docs/features/opening-flow/visual-check.md`. Decisions D-083 to D-089, assumptions A-032 to A-036 (`docs/DECISIONS.md`, `planned (opening-flow)`).
OQ-D29 and OQ-D30 (`docs/OPEN_QUESTIONS.md`). The code is the truth: each script's header comment is its full contract.

### Contract changes (lanes.md §6)

| File | Exact change | Why | Lanes affected |
|---|---|---|---|
| `scripts/core/main.gd` (opening owns the `_ready()` body) | `enum StartMode { AUTO, MENU, QUICK }`, `start_mode`, `ui` (injectable), `user_args`, signal `game_started(ok)`, `get_opening()`, `_install_opening()`, static `resolve_mode` and `wants_overlay`, user args `--quick-start` and `--debug-overlay`. `Main` hands `ui` to the dialogue, npc and encounter directors. The install order (`WindowFit.fit`, `_install_dialogue()`, `_install_npcs()`, `_install_encounters()`, first `go_to`), `router`, `get_router()` and every other getter are unchanged. | The real game starts at a menu. The overlay prints temperament and raw stats (spec 08). | integrator, puppy, encounter (their boot tests resolve to QUICK through `AUTO`, no edit), day-flow and audio-m1 (read the next section) |
| `tests/core/test_main_boot.gd` | The walkthrough sets `start_mode = Main.StartMode.QUICK` explicitly. Nothing else. | The brief: update it when `main.gd` changes. | integrator |
| `data/dialogue/house.json` | `house.leash` wording only (the clip-on line and the already-clipped line, spec 09, OQ-G14). The flag, the stats (none) and the temperament reactions are unchanged; a test compares every other entry with `main`. | Spec 09 settled it. | dialogue |
| `data/dialogue/opening.json` | New file: `opening.intro`, `opening.front_door.meet_first`, `opening.goal`. | Intro, the meeting hint and the goal line. | dialogue |
| `tests/dialogue/test_content_house.gd` | `test_leash_wording_leaves_oq_g14_open` became `test_leash_wording_says_it_clips_on_spec_09`. | The old test pinned the open question. | dialogue |
| `tests/world/test_walk_content.gd` | The "no other id appeared" count ignores ids whose source is `opening.json`. | Three new ids exist. | world |
| `docs/workflow/lanes.md` §10, `docs/technical-design.md` §3 | The `Main` row and the `scripts/menus/` rows. | Protocol step 4. | integrator |
| `docs/workflow/export-check.sh` (integrator-owned) | One token: `tests/opening/` added to the last suite group of `GROUPS_LIST`. | `tests/core/test_export_presets.gd` (exports-e1, PR #14) fails for any `tests/<dir>/` that is in no suite group; `docs/lanes/integrator.md` says the lane adding the directory adds it. Triggers the whole-lane review rule (done: `qa.md`). | integrator |

### Published for other lanes: what `booted` and `game_started` mean now

- **`booted(ok)`** means "boot wiring done". In **QUICK** that is after the first `go_to` (as before). In **MENU** it is when the title is up: **no world, no
  player in the tree, no puppy in the tree, no scene id, `GameState` untouched.**
- **`game_started(ok)`** means "the first `go_to` of a game finished and the player can act". QUICK fires it right after `booted`. MENU fires it after a New Game:
  after the swap, the puppy's placement and the intro dialogue, with no input lock held (`ok` is false if the swap failed; the title comes back).
- **day-flow and audio-m1:** wait for `game_started`, not `booted`. Code that must run in both modes works with `game_started`.
- Tests that need a straight start use `Main.StartMode.QUICK` (or rely on `AUTO` under the runner, which resolves to QUICK because `current_scene` is null
  there; verified at T1). `-- --quick-start` forces it in a real run, `-- --debug-overlay` adds the F3 overlay to MENU.

### Needs from other lanes (dependencies published)

- **Return to the title (day-flow beat 5, "Thanks for playing, back to the menu").** Not built here and not buildable without core: it needs the loaded world,
  the router's persistent player and camera, the persistent puppy, the three directors' per-world state and `GameState` torn down, and neither
  `scene_router.gd` nor `main.gd` has an API for it. **Owner of the work: the integrator** (a contract change to `scene_router.gd` and `main.gd`, lanes.md §3 and
  §6). **Consumer: day-flow.** Until it exists the end card can offer Quit only. Recorded as OQ-D29. The title is built with `OpeningFlow.show_title()`
  so a teardown has a place to land.
- **audio-m1:** the Settings entry and the volume sliders go on the title and in the pause menu together, as a listed change in `scripts/menus/`
  (`title_screen.gd`, `pause_menu.gd`, `opening_flow.gd`). Neither menu lists Settings today (OQ-D30).
- **day-flow:** call `Leash.detach()` and the puppy's `play_homecoming()` as before. `day1.met_puppy`, `day1.fed_puppy`, `day1.has_leash`, `opening.goal_given`
  stay set for the whole outing. The pause menu holds the lock `pause` and pauses the tree while open; nothing in day-flow should run through a pause.

### How the opening works (as built)

`Main` (MENU) installs `OpeningFlow` after the three directors. Title (New Game, Continue greyed, Credits, Quit) -> `CharacterScreen` -> `PuppyScreen`
(the temperament is drawn once, by `NewGame.create_puppy`, when the name is confirmed) -> `begin_game`: `GameState.new_game`, the dog refreshed,
`go_to("house", "start")`, `FirstSpawn` places the puppy (never the player's cell or the one above; the house start gives (8,5)) and the flow holds it, a
`FirstMeeting` Interactable is added to it, `opening.intro` plays, the lock `opening` is released, `game_started(true)`. E on the puppy plays
`puppy.first_meeting`; when it ends the flow releases the hold it took and frees the target. `HomeGates` blocks the door while the meeting, the food or the leash
is missing. `opening.goal` plays once when all three are done and the leash is attached (T22 wires the attach).

### Hold ownership, stated plainly

The dog's API cannot tell the opening's hold from another caller's. The flow records only that it called `hold()` on a puppy that was not already held, and
it releases only then, only while the puppy is still held. It claims nothing about a hold anyone else takes later. Its cleanup runs on the meeting ending, on a
scene change away from the house, and when it leaves the tree (it does not release at tree exit: the world and the dog go with Main).

### Tests (`tests/opening/`)

`test_leash_reachability` (5), `test_start_modes` (7), `test_new_game` (11), `test_menu_list` (10), `test_title_screen` (7), `test_creation_state` (8),
`test_character_screen` (9), `test_puppy_screen` (7), `test_first_spawn` (7), `test_opening_dialogue` (7), `test_begin_game` (6), `test_first_meeting` (13),
`test_home_progress` (7), `test_home_gates` (13), `test_pause_menu` (9), `test_opening_flow` (3): 129 at T17 (the per-file counts are as of T17). The shared environment `opening_env.gd` boots the real
`Main` with a fresh router and UI, drives real held movement and real key events. Run the lane with
`godot --headless --path . -s tests/run_tests.gd -- tests/opening` (about 10 s). A failing test that aborts before `free_all()` can leave a Main behind and
make later tests fail oddly: read the first failure.

### Known limits and follow-ups

- The creation previews draw the real sprites (T21). A flat swatch is only the fallback for a checkout without the import step.
- The gate's quiet bumps repeat while a key stays held against the door (one hint per approach, then the player bumps and steps back).
- `HomeGates` and the goal line read the `GameState` autoload, so a test that wants a different state must set the autoload and restore it.
- The movie-mode capture used a scratch probe that is not committed (see `visual-check.md`).

## Final state after the art merge (T19 to T23)

- **T19:** art #12 merged (`370aadd`) and `origin/main` was merged into the lane (only docs conflicted; both sides kept; art took D-074 and OQ-D27, OQ-D28, this lane's
  D-083 to D-089, A-032 to A-036 and OQ-D29, OQ-D30 are unchanged). The generic E cue is art's and shows on the bowl, the hook and the first-meeting target (`test_cue_integration`).
- **T20:** Credits opens art's `CreditsPanel` from the title and the pause menu (`OpeningFlow.open_credits(source)`), once, `PROCESS_MODE_ALWAYS` so it works over the paused game.
- **T21:** the creation previews draw the actual sprites: `PlayerVisual` with an injected profile (the chosen tints) and the fur sheet from `DogVisual.resolve_entry`. The swatch remains only
  as the fallback for a checkout without the import step.
- **T22:** `OpeningFlow._attach_leash()` calls `Leash.attach()` when the `house.leash` dialogue ends and the leash really was collected (a Bool true; the check is type-safe, a String flag never
  errors), before the goal check. The opening never writes the attached flag or clears `day1.has_leash` (a source scan test).
- **T23:** the final keyboard-driven run (title, Credits, New Game, sprites, intro, pause, the meeting, bowl, leash, goal line, the gate, out the door) passes for every temperament with the leash
  collected last and collected first: the goal plays exactly once and only after the attachment. Visual check: `visual-check.md` section 2.

### Test runs: what "0 passed, 0 failed" was

Several group runs earlier in the lane printed `0 passed, 0 failed` (exit 1). **Root cause, found and reproduced:** my own shell loops, `for grp in "tests/a tests/b"; do ... -- $grp`, under **zsh**, which does not
split an unquoted variable into words, so the runner received one filter `"tests/a tests/b"` that matches no path. The runner already exits 1 for zero tests; it was never a Godot flake.
A zero count is an invalid run, never a pass. `docs/features/opening-flow/verify_groups.py` runs each directory group with a real argument list and accepts it only if the exit is 0, nothing failed and
**the passed count equals the number of `func test_` methods found in that group's files** (`python3 -I docs/features/opening-flow/verify_groups.py [group ...]`, about 3 minutes in all; the
encounter group alone takes about 95 s of the 120 s alarm). Another observed case: a test that really quits the tree makes the runner exit 0 with no summary line (found in T23); `opening_env.gd`
now replaces `quit` in every test, and the verifier would have flagged that run (no summary, count short).

## Verification pass after exports (2026-12-08): leak report, name field, relays

### Leak report (the `test_begin_game.gd` run: 8 passed, 0 failed, then "12 ObjectDB instances were leaked at exit" and "1 resources still in use")

- **Cause: the test fixture, not production code.** `tests/opening/opening_env.gd` stored a lambda in `_inject` that captured the `Env` itself (`func(...): inject_ui()`), so every `Env` (a RefCounted) and the
  script `opening_env.gd` it pins stayed alive in a reference cycle until exit. `--verbose` listed exactly RefCounted objects, one `GDScript` (ref count 4) and one `GDScriptNativeClass`, no Node; the count matched the number of `Env`s created per file (4 in `test_start_modes` gave 6 = 4 + the script + its native class; `test_title_screen` 7 gave 9; `test_pause_menu` 10 gave 12), and "Resource still in use: res://tests/opening/opening_env.gd" named it.
  The few extra instances in `test_begin_game` (12) and `test_first_meeting` (16) are the same cycle plus the `start_game` lambdas.
- **Fix:** `free_all()` sets `_inject = Callable()` after disconnecting it. Every affected file now ends with no warning, and no group run prints a leak line any more (before, a group printed 91).
- **Production lifecycle checked:** the real game played start to finish in movie mode and quit through `quit()` printed no leak warning, and the boot smoke is clean. No production code was changed for this.

### Relays

- **For puppy and art (not fixed here):** the following puppy is hidden behind a player who walks down (the trail puts it on the cell above the player's feet, covered by the 16×32 sprite, and the leash line with it). Evidence: `visual-check.md` section 3. Options for the owners: the follow cell prefers a side cell when the leader walks down (puppy), or dogs draw above an overlapping human (art). Not decided here.
- **For the integrator:** `docs/workflow/export-check.sh` `GROUPS_LIST` now includes `tests/opening/` (a one-token change, as `docs/lanes/integrator.md` prescribes for a lane that adds a test directory).

### Owner decision on the hidden following puppy (2026-12-08)

The owner accepted it as a **tracked dependency, not a blocker for merging opening-flow**. It must be fixed before the final release by the puppy and art lanes (OQ-D31). **This lane does not change puppy positioning or rendering.**

## Status after merge (2026-12-08)

**Merged to `main`: PR #15, merge commit `1442c36`** (the owner's explicit OK). Verified on merged `main` after the import step: the nine groups by discovery count, **2090 passed, 0 failed** (art 164, core 189, dialogue 107, encounter 420, integration 2, npc 400, opening 159, puppy 487, world 162), boot smoke exit 0 with no `ERROR` lines. D-083 to D-089 are `active`; A-032 to A-036 stand as recorded assumptions; OQ-D22 is resolved; OQ-D29, OQ-D30 and OQ-D31 are open.

**Next calls for other lanes**
- **audio-m1:** add the Settings entry and the volume sliders to `title_screen.gd`, `pause_menu.gd` and `opening_flow.gd` as a listed change (OQ-D30). Wait for `Main.game_started`, not `booted`. The pause menu holds the lock `pause` and pauses the tree while open; its Credits panel runs `PROCESS_MODE_ALWAYS` (a Settings screen opened from it must too).
- **day-flow:** `Leash.detach()` and `play_homecoming()` as before; return to the title needs the integrator's core teardown first (OQ-D29). `day1.met_puppy`, `day1.fed_puppy`, `day1.has_leash`, `leash.attached` and `opening.goal_given` stay set for the whole outing. Do not call `GameState.new_game()` while a dialogue or the pause menu is open.
- **puppy and art (before the final release):** OQ-D31, the following puppy hidden behind a player who walks down.
- **Anyone adding a `tests/<dir>/`:** put it in `GROUPS_LIST` in `docs/workflow/export-check.sh` (`tests/core/test_export_presets.gd` fails otherwise).
- **Anyone testing UI input:** send the key-up too, and use `Input.parse_input_event` for text fields (`tests/opening/opening_env.gd` `press` / `press_real` / `type_real`). A key-down-only test missed a real defect here.
- **Anyone running the suite:** use `python3 -I docs/features/opening-flow/verify_groups.py [group ...]`. It runs each directory group with a real argument list and accepts it only if the passed count equals the discovered `func test_` count. In zsh an unquoted `$var` does not split into words, which produced the "0 passed, 0 failed" runs seen during this lane.

QA follow-ups (non-blocking, not done): `qa.md`, "Whole-lane re-review".

## home-actions T11: outdoor social readability audit (2026-12-10, written BEFORE any edit)

Question (spec 11 lane 4, design 5.7): does what the outdoor narration says happens match what the sprites show? Only strings or timings already in data may change; rules,
outcomes, rewards, memory, cooldowns and staging stay byte-identical (a test pins this). Nothing here needs a rule or staging change.

**Exact data paths (the only files a T11 edit may touch):**
- Emma and Cooper, observation and spoken lines: `data/encounters/emma_cooper/encounter.json` (observation lines, `cooper_states`, `puppy_tiers`, `distance_phrases`),
  `data/encounters/emma_cooper/dialogue.json` (Emma's spoken lines and menus). Numbers and timings: `data/encounters/emma_cooper/tuning.json` (not edited).
- Emma outside the encounter: `data/npcs/emma.json`, `data/npcs/dialogue/emma.json` (spoken).
- Mrs. Wilson: `data/npcs/mrs_wilson.json` (route, notice bubbles), `data/npcs/dialogue/mrs_wilson.json` (the question, the temperament narration lines, her replies),
  `data/npcs/petting/mrs_wilson.json` (rules and the emote each outcome shows; not edited).
- Code that decides what is shown (read only): `scripts/encounter/stage.gd`, `encounter_director.gd`, `encounter_observe.gd`, `scripts/npc/npc_memory_wiring.gd` (the petting presenter),
  `scripts/npc/npc_petting.gd`.

| Beat | Narrated | What the sprites show | Verdict |
|---|---|---|---|
| Emma/Cooper observation lines (`encounter.json` `observations`) | "looks excited and stays put", "looks uneasy and takes a step back", "Cooper ... steps toward your puppy", "stands calmly", distance phrases | Exactly the cue each line is written for (emote kind and move); `encounter_observe.gd` compares each line's cue with the shown emote and move before it speaks (line 71) | readable by construction, no edit |
| Emma's spoken lines (`dialogue.json`: "Let's give them some room first. Come on, Cooper!", "Easy, Cooper.", "Let's take a step back", "Cooper and {puppy} are meeting") | Emma speaks and describes her own dog | Stage moves Cooper and Emma (give room, step back) and the two dogs stand next to each other in the greeting; Emma's lines are speech, not narration of the puppy | no edit |
| Emma closing lines (`closing.*`) | "Cooper loved meeting {puppy}", "that was a lot for {puppy}" | Speech about feelings, the outcome is the tier shown before it | no edit |
| Emma later visits (`data/npcs/dialogue/emma.json`) | speech ("He's been wagging since...") | n/a, speech | no edit |
| Mrs. Wilson walking, notice bubble (`data/npcs/mrs_wilson.json`) | "Oh! Hello there, little one." | A bubble over her; she turns | no edit |
| **Mrs. Wilson petting, comfortable** (`dialogue/mrs_wilson.json` `enjoy_curious|cautious|playful|default`) | "sniffs her hand all over, then leans in for a scratch behind the ears", "slowly leans in and lets her pet it", "wiggles up to her, tail wagging, and nudges her hand", "sniffs her hand, then leans in" | Only `react(emote)` on the puppy through `npc_memory_wiring.gd`: `?` (curious), `<3` (cautious, default), `!` (playful). The puppy does not move; no sniffing, leaning, wiggling, tail or nudge is drawn | **MISMATCH: reword to the emote** |
| **Mrs. Wilson petting, held back** (`avoid_curious|cautious|playful|default`) | "sniffs the air, then steps back", "shrinks back against your leg", "skips behind you", "steps back and stays close" | Only the `...` (uneasy) emote; no step, shrink or skip | **MISMATCH: reword to the emote** |
| Mrs. Wilson replies and the repeat lines (`reply_*`, `repeat_*`) | "Oh, what soft ears!", "I'll just wave from here." | Speech | no edit |

**Edit plan (strings only, nothing else):** the eight temperament narration lines in `data/npcs/dialogue/mrs_wilson.json` say what the emote shows (looks curious, happy, excited or
uneasy, and that the puppy stays by the player) and keep the outcome the rules already decided (it was petted, or it would rather not be touched). `tests/npc/test_mrs_wilson_dialogue.gd`
pins the old strings, so its expected text table changes with them (the one existing-test edit); every rule, outcome, tag, reward, memory and cooldown assertion in `tests/npc/` and
`tests/encounter/` stays untouched. A new test pins that the encounter, NPC and petting data files other than this one string file are byte-identical to `main` and that the
rest of this file (every node other than the eight lines, every choice, effect and `next`) is unchanged.

## home-actions (polish pass lane 4, spec 11 §4): the home actions visibly happen (2026-12-10, `feat/home-actions`, `planned` until the merge)

Design `docs/features/home-actions/design.md`, plan and gate times `progress.md`, test mapping `test-mapping.md`, stills and the "not clearly shown" list `evidence/README.md`.

**What changed for the player.** The first meeting, breakfast, the leash, toy play (bone tug or ball) and rest are short sequences (3 to 7 s, safety cap 8 s) made of real
grid steps, hops, bobs, poses, emotes, bubbles and prop swaps from **existing art only**. The ask dialogue only acknowledges ("You point {puppy} to its bed."), the
sequence runs, then the result dialogue narrates what was shown. Esc in an ask menu leaves with nothing recorded; the first-meeting menu is not cancellable. A blocked,
cancelled, capped or scene-changed run writes nothing, shows "Not right now." and can be retried. Rewards are paid once (the result node's flags and stats apply once).
The preparation path is an unordered, read-only checklist ("Before the walk (any order):" say hello, breakfast, the leash; "Ready: the front door" when nothing is missing).

**Ask, act, result (D-229).** The ask node records transient flag `home.request` (a sequence id from `data/opening/home_actions.json`); `HomeActions` (a child of `Main`, D-232)
pre-arms input lock `home_action` at the ask's `dialogue_started`, takes a hold lease on the puppy (owned, or borrowed from the opening's hold at a recorded generation),
runs the tick-driven `HomeSequence` through `HomeDriver` and `HomeProps`, then runs one synchronous commit block: **round 3** the completion effects (the done flag, the stat deltas and the
published facts, from `data/opening/home_actions.json`: `HomeSequences.effects_for`) are applied by `HomeActions` itself, one at a time through `DialogueRules`, with the run's game (session id, the
captured `GameState.puppy` and `flags` objects) checked **before each effect**: a `new_game()` fired from inside an effect (the old puppy's `stat_changed`) receives none of the remaining effects, no
rollback write and no result text. Only after every effect landed and was read back is the **text-only** result dialogue shown. The pre-armed `home_action` lock records the game it was pushed
in (the flags object) and its cleanup pops it only while that game is still current, so a same-named lock of a new game is never popped. A run ended from inside an effect while its game is still current rolls back what it applied (no partial commit, the action can be retried), and the result text a run opened is closed by id when the run is reset or cancelled (round 4), never a dialogue of another game. Phases: IDLE, ACTING, COMMITTING, COMMITTED, CLEANUP.

**Lifecycle (each row has a test, mainly `tests/opening/test_home_actions_lifecycle.gd`):**

| Event | Behaviour |
|---|---|
| Esc in a food, toy or bed ask | leaves, no request, lock popped at `dialogue_ended` |
| Esc in the first-meeting menu | not cancellable |
| Any key during a run | ignored (locks held, the pause menu cannot open) |
| `SceneTree.paused` | sequencing, nudges, preview and ball motion freeze and resume without skipping (all tick-driven) |
| Scene change | cancel: snapshot restored, lease released, pose and sprites cleared, lock popped; no result, no facts |
| `GameState.new_game()` or a second New Game | the run is dead and cleaned up; stale callbacks are inert; props re-derived from the new flags |
| `HomeActions`, the dog or Main freed | lease invalid, no call on a freed node, sprites freed in `_exit_tree` |
| Blocked (no path, refused step, lost lease, cap) | cancel cleanup, neutral toast, retry allowed, nothing written |
| Foreign `hold()`, release or takeover mid-run | lease invalid, run cancels, the hold is left to its new owner |
| Second E during a run | locked |

**Props.** Bowl full/empty and hook empty/hanging are art-layer swaps (`assets/tiles/art_tileset.gd`, two new cells from existing PNGs). A finished meal leaves the bowl empty; a
committed leash leaves the hook empty and every later house entry derives it from `day1.has_leash`. The ball and the bone are ephemeral `Sprite2D` nodes under `Actors`
(`HomeBall`, `HomeBone`), always freed; bone play nudges the sprite by 1 px (`nudge_sprite`).

**QUICK, debug and test paths.** `Main._install_home_actions()` runs before the mode branch, so QUICK and MENU both have an executor. QUICK commits the leash through the
static `LeashCommit`; MENU through `OpeningFlow.commit_leash_clip`, so the opening stays the only caller of `Leash.attach()` (spec 09). Test switches: `fixture_instant`,
`tick_scale` (it scales the sequence waits, `HomeProps.tick` and the facing timing, and the cap with them so the cap stays real seconds; a test above 1.0 is an accelerated integration test, not a normal-pace outing), `OpeningEnv` `home_instant` (default true) and `home_tick_scale`, `get_last_driver_kind()`.

**Published facts (written only inside the commit block, so only on completion; meanings for reflection T10, OQ-D144, D-233):**

| Fact | Values | Meaning |
|---|---|---|
| `home.first_meeting.choice` | `kneel`, `call`, `space` | `kneel` is a legacy id: the player turned toward the puppy and waited quietly ("Stay still"). `call`: the player called the puppy's name. `space`: the player turned aside and gave the puppy room. |
| `home.first_meeting.result` | `came_over`, `came_over_slowly`, `hesitated_then_came`, `came_over_with_hop`, `explored_then_came` | the movement the puppy actually showed (one id per distinct choreography; a data test pairs every sequence variant with its result node) |
| `home.fed.result` | `ate` | the puppy walked to the bowl and ate until it was empty |
| `home.toy.choice` / `home.toy.result` | `tug` or `ball` / `played` | the toy used and that the play happened |
| `home.rest.result` | `rested` | the puppy walked to the bed, turned, lay down and slept |
| `home.leash.result` | `clipped` | the leash was taken from its hook and attached (`leash.attached` true) |

The five `day1.*` flags are unchanged and mean what they did (`met_puppy`, `fed_puppy`, `has_leash`, `played_with_puppy`, `puppy_rested`). `scripts/day/home_facts.gd` is
reflection-owned and is not edited here.

**Contract changes (all additive; D-229 to D-236):**
1. `scripts/puppy/dog_controller.gd`: `get_hold_generation`, `acquire_hold_lease`, `hold_lease_valid`, `release_hold_lease`, `set_action_pose`, `clear_action_pose`, `play_hop`,
   `play_bob`, the internal hold owner `action`, and a generation bump on a `hold()` that arrives while held (`hold()` behaviour unchanged); the lease-owned leash-line preview goes
   through the controller. Notes in `docs/lanes/puppy.md`.
2. `assets/tiles/art_tileset.gd`: two prop cells (`food_bowl_full`, `leash_hook_empty`) from existing PNGs.
3. `data/dialogue/house.json`, `data/dialogue/puppy.json`: ask/result split, reworded narration, new result dialogue ids, transient flag `home.request`, the published `home.*` facts.
   `data/npcs/dialogue/mrs_wilson.json`: eight petting narration strings reworded to the emote shown (rules, outcomes, rewards and staging byte-identical, pinned by a test).
4. New data folder `data/opening/` (`home_actions.json`: sequences feed, leash, meet_kneel, meet_call, meet_space, toy_tug, toy_ball and rest, each with temperament variants).
5. `scripts/menus/`: new `home_actions.gd`, `home_driver.gd`, `home_props.gd`, `home_sequence.gd`, `home_sequences.gd`, `home_guide.gd`, `leash_commit.gd`; edits to `opening_flow.gd`
   (records the hold generation, the meeting's end retargeted to the result dialogue, the leash commit through `commit_leash_clip`, `is_home_dialogue` includes result ids, owns `HomeGuide`),
   `first_meeting.gd` and `home_progress.gd`.
6. `scripts/core/main.gd`: `_install_home_actions()` (one line in the opening-owned boot body) and `get_home_actions()`; `tests/core/test_main_boot.gd` pins the child. Approved in R9e2.
7. **Integrator contract change: the suite runs in 7 bounded groups** (was 5; D-236). Groups 1 to 3 as before, group 4 the pre-existing `tests/opening/` files as an explicit list,
   group 5 the `tests/opening/test_home_*` files, groups 6 and 7 the day tests as two explicit lists. Updated together in `docs/workflow/export-check.sh` (`GROUPS_LIST`), the CLAUDE.md
   Commands row and `README.md`; `--check-groups-only` enforces exactly one group per test file. Coordinator-approved (GROUP_SPLIT), its own commit (T7b).
   A new `tests/opening/test_home_*.gd` goes into group 5, a new day test into group 6 or 7.

**Known limits** (also in `evidence/README.md`): the hesitation of the default and playful first-meeting variants is not captured individually; tug nudges and jiggles are not visible in
stills; the ball is small; no player nudge is drawn; the outdoor `kneel()` toast is untouched (OQ-D145). Existing tests changed only where `test-mapping.md` lists them: no assertion was
deleted without a replacement.

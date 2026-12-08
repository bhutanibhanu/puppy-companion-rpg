# Design: day-flow (the day lane, queue #10)

Plan alignment: mvp-plan @ 275bf29 · serves AC-9, AC-10, AC-14 · beats 4, 5 · pending: none that blocks the build (PD-2, the fallback cut order, matters only if the schedule slips; OQ-D29, return to the title, was approved by the owner on 2026-12-08 and is built last, §10)

**Status: checkpoint 1 approved with amendments (owner, 2026-12-08).** The amendments are folded into the sections below and summarized in §13. The owner approved the return-to-title teardown (§10) and asked that it support a genuinely fresh second New Game. Branch `feat/day-flow`, worktree `../puppy-companion-rpg-day-flow`, branched from `main` at `275bf29` (nothing newer on `origin/main` when last checked, 2026-12-08).

Read before writing this: CLAUDE.md; mvp-plan (all); specs 06, 07, 08, 09, 10, 03 (§12, plus §4 to §5 for the memory model); lanes.md (§3 day row, §4, §6, §10, §11 S9 and the leash paragraph); GAME_DESIGN; `docs/lanes/opening.md` ("For day-flow" and "Status after merge"); `docs/lanes/puppy.md` ("For day-flow", `play_homecoming`, the leash); `docs/lanes/npc.md` (the memory API, `WorldPhase`); `docs/lanes/encounter.md` ("tags are neutral facts, not scores"); `docs/lanes/world.md` (`walk.discovered.*`, `walk.arrived_park`); and the code of `Main`, `OpeningFlow`, `HomeGates`, `HomeProgress`, `PauseMenu`, `MenuStyle`, `GameState`, `UI.choose`, `NpcMemory`, `DogController.play_homecoming`. I skipped an interactive `/grill`: the brief answers its questions, and what is still open is listed in §13 for you to answer here.

## 1. Goal

Beats 4 and 5 of the outing. When the player comes back into the house after the walk, ask "Done with the walk for today?". On yes, end the outing properly (leash off, the puppy's homecoming, the world phase to `RETURN_HOME`), then show an end card with four specific, handwritten lines about this walk, then "Thanks for playing".

Success is AC-9 (the homecoming matches the puppy's Stress and Energy), AC-10 (the four lines name what the player really did, and a peaceful or "leave" walk ends satisfyingly) and AC-14 (natural playtime measured and logged, whatever it is).

**Not in this lane:** any stat or reward change (day-flow only reads, §7), the homecoming poses themselves (puppy-m2), Emma's data, memory writes and dialogue (npc-m3), Mrs. Wilson (npc-m4), the menus (opening-flow), saving and Continue (07 §1), any number or meter on screen (08 §1, 02 §12).

## 2. What exists today (verified in the code, 2026-12-08)

| Piece | Today | Source |
|---|---|---|
| Returning | The neighborhood's `door:player_house` is a `step` door to `house/from_outside`. `Events.scene_changed("house")` fires during the swap, with the lock `scene_transition` held and `is_transitioning()` true, then the fade-in. Nothing asks anything. | `data/scenes.json`, `scene_router.gd` |
| Leash | `Leash.detach(state)` exists, is never called, and never touches `day1.has_leash`. `leash.attached` has one writer (a source scan test enforces it). | `scripts/puppy/leash.gd`, puppy.md |
| Homecoming | `DogController.play_homecoming() -> String` returns `"lie_down"`, `"sit"` or `""` at once and walks the puppy up to 8 steps (about 1.4 s). `""` means an NPC dog, an unplaced dog, an active encounter, or a hold someone else owns. Nobody calls it. `get_rest_toward()` is non-zero only while resting at the bed. | `dog_controller.gd:1747`, puppy.md |
| World phase | `GameState.world_phase` starts at `FIRST_EXIT`. `WorldPhase.set_phase(phase)` is the only writer and emits `world_phase_changed` once per change. Nothing calls it. | npc.md, `world_phase.gd` |
| Sources | `GameState.encounters`, the flag `encounter.emma_cooper.tags` (always present on a completed record), `walk.discovered.<id>` for `hedgehog cat duckling frog bunny`, `walk.arrived_park` (set even if its dialogue is interrupted), `NpcMemory` reads (`get_record`, `has_met`, `get_last_outcome`, `get_familiarity`, `has_tag`). | encounter.md, world.md, `npc_memory.gd` |
| Start modes | `game_started(ok)` means the player can act. The pause menu holds the lock `pause` and pauses the tree, and opens only when no lock is held. `begin_game` calls `GameState.new_game()`. | `main.gd`, `pause_menu.gd`, `opening_flow.gd` |
| Mrs. Wilson | No `data/npcs/mrs_wilson.json`. npc-m4 has not started (it needs npc-m3). | `data/npcs/` has `emma.json` only |
| npc-m3 | **Correction:** my first draft said it had no commits. It has a design commit, `6b1bd45` on `feat/npc-m3` (read with `git show feat/npc-m3:docs/features/npc-m3/design.md`). It makes Cooper Emma's `companion`, writes the encounter into her memory once (idempotent by encounter id; puppy familiarity for the subjects `emma` and `cooper`: `comfortable` after `POSITIVE_GREETING`, `met` after `CALM_OBSERVATION`, `SUCCESSFUL_INTERVENTION` and `OVERWHELMED`, unchanged after `DECLINED`), wires the dialogue DB and `met` from `NpcDirector` (no `main.gd` edit), and adds a "Hi again!" bubble. Its code is not merged, so I still build against fixtures that follow that table, read only the published API, and merge `main` at every phase boundary. It reads no world phase. | `git show feat/npc-m3:…/design.md` §3 to §5, §8 |

## 3. The flow

```
new game ─► at home (nothing of day-flow runs) ─► first step outside
                                                      │  scene_changed(non-house), first time
                                                      ▼
                                  walk_started = true, stats snapshot saved, phase tracking begins
                                                      │
                          player walks, meets, discovers … (phase advances on milestones, §6)
                                                      │
              scene_changed("house") while walk_started and not walk_finished
                                                      ▼
            wait until the swap is over and nothing else holds input
                                                      ▼
            "Done with the walk for today?"   Yes / Not yet   (Esc = Not yet)
                 │ Not yet: nothing changes, the player is free, the prompt returns on the next entry
                 ▼ Yes
   lock day_finish · walk_finished = true · world phase RETURN_HOME · Leash.detach()
   · pose = play_homecoming() · wait until the puppy settles (capped) · one line of narration
   · build the four lines · end card (lock day_end) · "Thanks for playing" · Quit
```

Rules that fall out of the brief:

- **Nothing runs before the first exit.** The prompt needs `day1.walk_started`, so entering the house at the start of the game, or after the opening's own scene changes, never asks.
- **The snapshot is taken once**, at the first exit, and never replaced (a second exit after "Not yet" does not re-save it). It is stored as the flag `day1.outing_snapshot`, a Dictionary of the five stats, so it travels with `GameState.to_dict()`.
- **Confirmed means one thing.** `day1.walk_finished` is set at the start of the confirmed sequence, so a second prompt can never appear and a half-run sequence can never replay the leash or the reflection. It is the one flag lanes.md already gives this lane.
- **Pause-safe.** The sequence is tick-driven from the node's own `_process`. It never uses `get_tree().create_timer` (that defaults to `process_always`) or a bare `process_frame` await for timing, because both keep running through a pause. While the pause menu is open nothing of this lane advances. The prompt and the card use the UI facade and `MenuList`, which only act on input.
- **`GameState.new_game()` is called only by the approved return to the title** (§10), and then with no dialogue and no pause menu open by construction (the end card holds the only lock). Nothing else in this lane calls it.
- **Things that stay set:** `day1.met_puppy`, `day1.fed_puppy`, `day1.has_leash`, `leash.attached` (until my one `detach()`), `opening.goal_given`. I clear none of them.

## 4. Pieces (the day lane's paths: `scripts/day/`, `data/day/`, `scenes/day/`, `tests/day/`)

| File | What | Kind |
|---|---|---|
| `scripts/day/day_flow.gd` | `DayFlow`, a Node child of `Main` (MENU mode, §9). Listens to `Events.scene_changed`, `dialogue_started/ended`, and the encounter director's `encounter_completed`. Runs the state machine from `_process`. Injectables, all optional: `router`, `ui`, `dog`, `state`, `memory`, `world_phase`, `encounter_director`, `data`, `quit`. Signals `walk_started`, `finish_prompted`, `walk_finished`, `end_card_shown`. | node |
| `scripts/day/outing.gd` | `Outing`, pure statics: the flag names, `should_prompt(scene_id, state)`, `take_snapshot(puppy)`, `deltas(snapshot, puppy)`, `milestone_phase(state)` (§6), `advances(current, target)`. | RefCounted |
| `scripts/day/day_data.gd` | `DayData`, the D-027 loader for `data/day/day.json`: validates before applying, `push_error` naming the file and the record, `get_errors()`, per-rule skip, built-in fallback lines so a bad file never leaves the card empty. | RefCounted |
| `scripts/day/reflection_sources.gd` | `ReflectionSources.collect(...)` builds one plain Dictionary from the published sources only (§5). Every reader tolerates a missing or wrong-typed source. It never touches encounter or NPC internals. | RefCounted |
| `scripts/day/reflection_rules.gd` | `ReflectionRules.build(sources, data) -> Array[String]`: exactly four lines, first matching rule per line, slot expansion. Pure and deterministic (D-014). | RefCounted, static |
| `scripts/day/end_card.gd` | `EndCard`, a code-built card on a `CanvasLayer` (reuses `MenuStyle.make_layer` / `panel_style` and `MenuList`; reads them, edits nothing of the opening lane's). Beat 1: the title and four lines, "Continue". Beat 2: "Thanks for playing", "Back to the menu" (approved, §10) and "Quit". Holds the lock `day_end` and pops it exactly once. | node |
| `scripts/day/playtime_clock.gd` | `PlaytimeClock`: pure accumulation of unpaused seconds, a formatter, and the line written to `user://playtime.log` (§8). | RefCounted |
| `data/day/day.json` | The prompt wording, the homecoming narration, the card text, thresholds, discovery names and hints, and every reflection rule (§5). Provisional, handwritten, for your review in the PR. | data |
| `tests/day/…` | §11. | tests |

`MenuStyle` and `MenuList` are opening-owned and merged. I depend on their public API as a consumer and change neither.

## 5. The reflection

### Sources (collected once, after the homecoming has settled)

```
puppy:     {name, temperament, has_snapshot, deltas {stat: float}, home}
encounter: {completed, outcome, tags}                 # GameState.encounters + the tags flag
walk:      {discovered [ids], arrived_park}           # walk.discovered.* and walk.arrived_park
npcs:      {id: {exists, met, relationship, tags, last_outcome {id, tone}, familiarity {subject: level}}}
```

**The rule that governs all of it (owner amendment): the card describes recorded facts only.** A line may say the puppy did something only when a recorded source shows it. A temperament alone never proves an action, so no rule reads the temperament (the `temperament` key is gone from the vocabulary). Nothing is claimed about discoveries when none were found, and nothing is claimed about the homecoming unless it was verified as complete.

- `puppy.deltas` is the current stat minus the saved snapshot. `has_snapshot` is false when the flag is missing or malformed (a debug jump, a test), and rules that need deltas then simply do not match.
- `puppy.home` is `bed`, `beside`, `sit` or `none`, and it is **verified, not assumed**. After `play_homecoming()` returns a pose, `DayFlow` waits (capped, tick-driven) and then checks what really happened: `bed` only if the pose is `lie_down`, the puppy is not moving, and `get_rest_toward()` is non-zero (the puppy lane's own evidence that it is resting at the bed); `beside` only if the pose is `lie_down`, it is not moving, there is no rest direction, and it is within 2 cells of the player; `sit` only if the pose is `sit`, it is not moving, and it is within 2 cells of the player. Anything else is `none`: the call returned `""`, the wait timed out, the dog was freed, the pose never arrived. A `none` homecoming gets a neutral line that claims no behavior ("{puppy} came home with you."), never a bed or a curl-up. The calls are on the seam lanes.md §10 lists. I do not recompute puppy thresholds and I do not call `PuppyNeeds` myself.
- `encounter.tags` come only from the flag, validated as Strings, never from the controller. An unknown tag is kept and simply matches no rule.
- `npcs`: the ids to read are listed in `day.json` (`emma`, and `mrs_wilson` as an **assumed id**, A-061, provisionally approved). `exists` comes from `NpcDB.has(id)`, `met`, `relationship`, `tags`, `last_outcome` and `familiarity` from `NpcMemory`. A missing record reads as not met. A missing NPC (Mrs. Wilson today) is `exists: false`, and no rule that mentions her can match, including the "try next time" tip, so the card never suggests someone who is not in the game.

### Rules

`day.json` holds four ordered lists, one per line: `did`, `responded`, `changed`, `next`. Each rule is `{ "when": {...}, "text": "..." }`. **The first rule whose `when` matches wins. Each list must end with a rule with an empty `when`** (the loader refuses a list that does not, and falls back to a built-in generic line, so there are always four lines). `when` keys, all ANDed:

`outcome` (one or a list) · `tags_all`, `tags_any`, `tags_none` · `encounter` (`completed` / `not_completed`) · `park` (bool) · `discoveries` (`none` / `some` / `all`) · `home` (one or a list of `bed`, `beside`, `sit`, `none`) · `delta` (`{stat: up | down | same}`, the threshold per stat is in `day.json`) · `familiarity` (`{subject: met | comfortable}`, read from Emma's record) · `npc` (`{id: {exists, met, tone, tags_any}}`).

Slots: `{puppy}`, `{found}` ("a hedgehog, a cat and a duckling"), `{missing_hint}` (the authored hint for the first undiscovered spot, in a fixed order). An unknown key or slot is a load error that names the file and the rule, and skips that rule.

Constraints enforced by tests, not by hope:
- a line is at most 140 characters after expansion (two rows in the 464-wide panel at Monogram 16), contains no digit, never contains a stat name or a temperament name, and never says the player "stepped back" (it is "gave them more room", per encounter.md);
- **fact guards:** every rule whose text uses `{found}` or names a discovery must require `discoveries: some` or `all`, every rule that mentions the park must require `park: true`, every rule that names the bed, a curl-up or a sit must require the matching verified `home`, every rule that says the puppy settled must require `recovered`, and every rule that says it knows Emma or Cooper must require the matching `familiarity`. A test reads the shipped file and fails on a rule that breaks one of these, and a second test feeds sources with no discoveries, a `none` homecoming and no familiarity and asserts that no output line contains a discovery, bed or familiarity claim;
- the two dogs are always "both dogs" or "the dogs", never "Emma's dogs" (Cooper is Emma's, the puppy is not).

### What each line draws on

| Line | First matching idea, most specific first |
|---|---|
| **What you did** | The encounter by its real tags: asked questions, watched first, noticed unease, gave more room, asked Emma to hold Cooper, declined politely, watched from a distance, greeted gradually, ended early, walked away; being overwhelmed and recovering (named kindly); then Mrs. Wilson (a hello, a polite "let it sniff first" via the published boundary tags, or a hello that was too much); then the walk (park, the things found); then a quiet walk. |
| **How the puppy responded** | The verified homecoming (`bed`, `beside`, `sit`), combined with how the encounter went where a recorded tag shows it (`pushed_past_discomfort` with `recovered`: shaken, then settled; `greeted` without `pushed_past_discomfort`: the dogs met and it went well). With no encounter and no verified homecoming, a plain neutral line that claims no behavior. No temperament-flavored line exists: temperament is not evidence (08 §3 keeps it a thing the player learns by watching, never a label). |
| **What changed or became familiar** | Recorded familiarity with Emma and Cooper (`met`, `comfortable`; none after `DECLINED`, so nothing is claimed then), the stat deltas in words (more at ease around other dogs, bolder about new things, closer to you), Mrs. Wilson becoming an acquaintance, the places found (only when some were). Nothing changed is said kindly ("a calm first walk is a fine start"), not as a failure. |
| **Something to try next time** | Only from something the player did **not** do, first match: never met Emma, never asked her questions, never watched with Q, pushed past unease (watch for the signs sooner), a discovery still unfound (its hint), never reached the park, someone on the street not met (only if that NPC exists), else a general invitation to walk again. |

**Tags are neutral facts, not scores** (encounter.md): declining, watching from a distance, ending early, giving room and asking Emma are written as good choices, and **peaceful walks, declining and giving space are written with the same warmth as a greeting** (AC-10; a test compares the register: no rule for those tags uses "only", "just", "didn't", "missed" or "failed"). Only `pushed_past_discomfort` is distress, and `recovered` is written as the player fixing it.

### Wording voice (samples, so you can judge the tone now; the full set goes in the PR)

| Line | Sample |
|---|---|
| did (`observed_first` + `noticed_discomfort` + `stepped_back`) | "You watched both dogs for a while before deciding, noticed when {puppy} got uneasy, and gave them more room." |
| did (`declined_politely`) | "You chatted with Emma and chose some space for {puppy}, which was a good call." |
| did (no encounter, park reached, some found) | "You took {puppy} to the park and found {found} along the way." |
| responded (verified `bed`) | "{puppy} came home and settled in at its bed to rest." |
| responded (`pushed_past_discomfort` + `recovered`) | "Cooper was a lot at first, but once you gave {puppy} room it settled." |
| responded (`none`) | "{puppy} came home with you." |
| changed (social comfort up, Emma `met`) | "{puppy} is a little easier around other dogs, and knows Emma and Cooper now." |
| next (never used Q) | "Next time, try Q to watch both dogs before you decide." |
| next (a spot unfound) | "Something small was tucked away by the pond." |

## 6. World phases (03 §12): the one writer is `WorldPhase.set_phase()`

Phases are organizational, not timers, and never lower during a game (`Outing.advances` refuses a step back). `DayFlow` re-checks on `dialogue_started`, `dialogue_ended`, `scene_changed` and `encounter_completed` (a flag read, no polling):

| Phase | Reached when |
|---|---|
| `FIRST_EXIT` | The default. It covers the start of the game and the walk until the first milestone. |
| `EXPLORING` | After the first exit, once the first milestone happens: any `walk.discovered.*`, or `walk.arrived_park`. |
| `LATER_WALK` | `emma_cooper` is completed (`GameState.is_encounter_completed`), straight from `FIRST_EXIT` if need be. Deliberately **not** on park arrival: Emma waits at the park, and a routine that changes before the encounter could pull her away from it. |
| `RETURN_HOME` | The player confirms "Yes". |

**Agreed by the owner (2026-12-08): `LATER_WALK` begins on encounter completion, not on park arrival.** This is published for npc-m3 in `docs/lanes/day.md` ("Published for other lanes"), which they can read with `git show feat/day-flow:docs/lanes/day.md`. npc-m3's design reads no world phase today, so the agreement is only a promise: if any lane later keys a routine on a phase, it can rely on this table. A-063 records it.

## 7. Reads only: no stat, memory or reward writes

day-flow changes no puppy stat, writes no NPC memory, records no encounter and writes no `GameState.world_phase` except through `WorldPhase`. The one stat-adjacent fact is that the snapshot is a copy. So day-flow cannot farm or double-apply anything (AC-7, 06 §3). Its writes are: the four day flags (`day1.walk_started`, `day1.outing_snapshot`, `day1.walk_finished`, and `day1.play_seconds` from §8), `leash.attached` through `Leash.detach()`, and the world phase through `WorldPhase`.

## 8. Playtime (AC-14, 06 §2.9)

`PlaytimeClock` counts unpaused seconds from `game_started(true)` to the confirmation, driven from `DayFlow._process`, so a pause costs nothing and a stuck dialogue counts. It also keeps the wall-clock span. At the end card it records the unpaused seconds in `day1.play_seconds`, `print`s one line, and appends one line to `user://playtime.log` (a local file, durations and the encounter outcome id only, no names, nothing leaves the machine).

What I **can** do is build this and prove it runs through a complete outing in a test. What I **cannot** do is produce the natural number: that needs 2 or 3 timed human players on the complete outing (the plan's "Complete outing" checkpoint, which also needs npc-m4 and audio). The owner accepted this (2026-12-08). So the DEV_STATUS row says "instrument built, natural measurement pending". **A scripted run's duration is never presented as natural playtime, in the PR, DEV_STATUS or the lane notes** (the instrument's own test asserts only that it counts, not any duration).

## 9. Contract changes (lanes.md §6), listed (approved with this design)

| File | Exact change | Why | Lanes affected |
|---|---|---|---|
| `scripts/core/main.gd` | Additive: `const DayFlow`, `var _day`, `get_day_flow()`, `_install_day()`, and in `_ready()` one call `if mode == StartMode.MENU: _install_day()` straight after `_install_encounters()`. `_install_day()` gives the node `router`, `ui`, `dog = _puppy`, the encounter director, and connects `game_started` to it. The install order `WindowFit.fit` → dialogue → npcs → encounters → first `go_to` is unchanged. No existing name or meaning changes. | The director has to live under `Main`. MENU only, like the gate and the pause menu (A-036), so the many QUICK tests that walk out and back in are untouched. | integrator (the owner of the file), opening (owns the `_ready()` body), audio-m1 (its own listed edit of the same function: whoever merges second keeps both) |
| `tests/core/test_main_boot.gd` | One assertion: `get_day_flow()` is null in QUICK. | Protocol step 3. | integrator |
| `docs/workflow/export-check.sh` | One token: `tests/day/` added to the last suite group of `GROUPS_LIST`. audio-m1 adds `tests/audio/` to the same line, so **I keep every existing entry on that line and add only mine; if the merge conflicts, whoever is second keeps both** (and `tests/core/test_export_presets.gd` is the check that neither is missing). | `tests/core/test_export_presets.gd` fails for a `tests/<dir>/` in no group; the same one-token change opening-flow made. | integrator, audio |
| `docs/workflow/lanes.md` §10, `docs/technical-design.md` §3 | The `Main` row, a `scripts/day/` row, and the §10 rows. | Protocol step 4. | integrator |

The return-to-title changes (approved) are in §10 and are listed there. Nothing else in `scripts/core/`, `project.godot`, `.tscn` files or data is touched, and no other lane's tests are touched except where §10 says.

**Coordination with audio-m1 on `main.gd`** (both edits are additive): mine adds `_install_day()`, `get_day_flow()`, `return_to_title()` and two signals, all in new functions, plus one call line in `_ready()`. I publish the signal semantics for audio in `docs/lanes/day.md`: `returning_to_title` is emitted once at the start of a return (the session is still intact, so audio may fade out), `returned_to_title` once at the end (the title is up, `GameState` is fresh, the world, the player's placement, the puppy and the directors' per-world state are gone). **Neither signal destroys or rebuilds any node audio installed under `Main`, and neither touches `AudioServer` or the volume settings**, so audio's own `Events` connections stay valid and it must connect each of them only once at its install (a second connect on return would double them). Settings are preserved by construction and by a test (§11).

## 10. Return to the title (OQ-D29): approved by the owner, as a fresh session and not a cleanup

The end card's "Back to the menu" needs a core teardown that has no API today. **The owner approved it (2026-12-08) as the last task, with this requirement: a genuinely fresh second New Game.** So the design is not "free the world and hope". Everything that belongs to one game is either **replaced** or **explicitly reset**, in code that runs during an ordinary return, with `Main` staying alive. Nothing relies on the cleanup that happens when `Main` is destroyed.

### Inventory: what is retained across a return, what could go stale, what resets it

| Retained object (verified in the code) | Stale on a second game | The explicit step |
|---|---|---|
| Router: world, doors, `_scene_id`, camera zoom and map rect, fade | The old world still in the tree, a stale scene id and framing | `SceneRouter.reset_session(while_black)` (below): refuses while transitioning; fades to black; takes the player (with its camera child) out of the world so it is not freed with it; frees the world and its doors; clears `_scene_id`; camera back to zoom 1, no map rect, refreshed; runs `while_black`; fades back. After it the router is in its never-used state, so the next `go_to` is a first `go_to` (the existing no-world path). |
| Router's persistent player | Facing, held keys, placement, grid | It stays alive (the router already owns it and frees it only if it is out of the tree). Leaving the tree runs `GridMover.release()` (vacates the grid). Its direction input is cleared. The next `go_to` runs the existing `player.setup(grid, spawn, facing)`. A test proves the second game starts at the spawn with the registry facing and no held direction. |
| The persistent puppy: brain, hold and hold owner, homecoming pose, kneel cooldown, recognition memory, discovery sequence, leash line, `PuppyState` | A great deal of per-game state in about 50 private fields | **Replaced, not reset.** `Main` calls `detach_from_player()`, takes the old dog out of the tree and frees it, builds a new one through the same code `_ready()` uses (a `_make_puppy()` helper extracted from `_ready()`, behavior identical, so no stale field can survive), and `attach_to_player(router)`s it, which re-registers it as the persistent actor and re-binds following. It then hands the new node to every holder of the old reference: `OpeningFlow.dog`, the debug overlay's `puppy`, and the directors, which I verify resolve `Main.get_puppy()` lazily (`EncounterDirector._puppy()` does). `DayFlow` never stores the dog: it asks `Main.get_puppy()` each time (an injected dog in tests). |
| `GameState` (flags, encounters, NPC memory, world phase, locks, player, puppy) | Everything | `GameState.new_game()`, called by `return_to_title` only after it has checked that no dialogue, choice or pause menu is open. It clears every lock, so my own lock is popped first. |
| `NpcDirector` (`_npcs`, forwarded DBs) and its spawned NPCs | Refs to freed NPCs | The NPCs are children of the world and go with it. `get_npcs()` already prunes freed ones. A test asserts none survive and that the second game spawns exactly one Emma. |
| `EncounterDirector` (`_controller`, `_retry_pending`) | A live controller for a freed world | The controller already tears down with reason `world_freed`. A test asserts `is_active()` is false and `get_controller()` is null straight after the reset, and that the second game builds a fresh encounter for its neighborhood. If the test shows a leak, the fix is an additive `reset_session()` on the director, listed then. |
| npc-m3's wiring (not merged yet) | Its own memory object and its once-only Events connections | It reads `GameState` at call time, so `new_game()` is enough. When npc-m3 has merged, the integration test also checks that `met` and the encounter record are not duplicated in the second game. |
| `UI` facade (queue, choice, bubbles, toast) and `DialogueDirector` | A queued line or an open choice | Precondition, not cleanup: `return_to_title` refuses (returns false, nothing changed) if a dialogue or choice is open. Bubbles hang from nodes that are freed. The dialogue DB is stateless. |
| `OpeningFlow` (`_beginning`, `_own_hold`, `_goal_running`, `_creation`, `_profile`, screens, Credits panel, locks it holds) | A flow that thinks a game is still starting, or still holds a puppy | An additive `OpeningFlow.reset_for_title(new_dog)`: clears every one of those fields, pops any lock it still holds, closes a Credits panel, disables the pause menu (`begin_game` re-enables it as today), calls `HomeGates.reset()`, takes the new dog, and `show_title()`. |
| `HomeGates` (`_armed`, `_active`, `_serial`, `_back_cell`) | A stale approach state and a coroutine that may resume | An additive `HomeGates.reset()`: bumps `_serial` (a resumed coroutine does nothing, the same trick it already uses on a scene change), releases its lock, re-arms. |
| `PauseMenu` (`enabled`, the `pause` lock) | A menu that opens over the title | `enabled = false` until `begin_game` sets it. It cannot be open (precondition). |
| `DayFlow` (state machine, clock, snapshot cache, the card, its locks, the end card's callbacks) | Everything of the first game, and late callbacks | `DayFlow.reset()`: frees the card, pops its locks, **bumps its session serial so any coroutine from the first game that resumes later finds a stale serial and does nothing**, clears the clock and cached sources. Every coroutine in this lane captures the serial when it starts and re-checks it after each await. |
| `Events` connections | A second game doubling a listener | No per-game connections are made outside long-lived nodes' `_enter_tree` (verified for the opening lane, `HomeGates`, `NpcDirector`, `EncounterDirector`, `DialogueDirector`). The puppy's connections go with the freed node. A test counts the connections of every `Events` signal before the first game and after a full cycle, and they are equal. |
| Audio (audio-m1's node under `Main`) and the volume settings | A teardown that silences the game or resets the sliders | **Untouched.** `return_to_title` never touches `AudioServer`, the buses, any setting or any node it does not own. A test sets non-default bus volumes before the cycle and asserts the same values after. The published semantics for audio are in §9. |

### The API, as it will be listed (lanes.md §6, all additive)

| File | Exact change |
|---|---|
| `scripts/core/scene_router.gd` | `await reset_session(while_black: Callable = Callable()) -> bool`, as in the inventory. Returns false, nothing changed, while transitioning or without a router in the tree. Never touches `GameState`. No existing name or meaning changes. |
| `scripts/core/main.gd` | `await return_to_title() -> bool` (MENU mode only), the signals `returning_to_title` and `returned_to_title`, `_make_puppy()` extracted from `_ready()` (behavior identical). The sequence: check preconditions (a game is running, no dialogue, choice or pause menu open, not already returning, router idle), emit `returning_to_title`, push the lock `returning`, `await router.reset_session(callable)`, where the callable (run while the screen is black, synchronously) resets `DayFlow`, replaces the puppy, pops `returning`, calls `GameState.new_game()`, runs `OpeningFlow.reset_for_title(new puppy)`, then `returned_to_title` is emitted after the fade-in. A second call while one runs returns false. |
| `scripts/menus/opening_flow.gd`, `scripts/menus/home_gates.gd` | `reset_for_title(new_dog)` and `reset()` (the opening lane's files, additive, listed in the PR and in `docs/lanes/opening.md` terms). |
| `tests/core/` | `test_session_reset.gd` for the router (idle refusal, transition refusal, the player survives, the world and doors are gone, a following `go_to` works as a first one), and the `Main` assertions that cannot live elsewhere. |
| `tests/day/` | The whole-cycle test of §11. |

This changes shared lifecycle code, so the **whole-lane, both-reviewer review** applies (CLAUDE.md QA rule), and the owner asked for it. It is the last task. A teardown that proves to need more than the table above (a private field that a test shows is stale and cannot be replaced) is a stop-and-ask, not a quiet extra edit.

## 11. Tests (matched to the change, mvp-plan §9)

All in `tests/day/` (a new group entry, §9). Fixtures for NPC memory and encounter tags live in `tests/fixtures/day/` and use only the published API shapes.

- **`Outing`, `DayData`, `ReflectionRules`, `PlaytimeClock` (pure logic): a unit test per branch.** Every rule is reached by a fixture sources dictionary (not only the fallback). Each list's fallback. First match wins and order matters. Every encounter outcome and all 13 tags map to a reading. A walk with no encounter, a walk that skipped the park, a walk with all five discoveries. Slot expansion. Bad-data cases (unknown key, unknown slot, no fallback, wrong types) report through `get_errors()`, skip only the bad part, never crash. The text constraints of §5 over the whole shipped file, and that every `neighborhood.discovery.<id>` in `data/dialogue/walk.json` has a name and a hint (a read-only drift check on world's data).
- **`ReflectionSources`: each source missing or malformed** (no snapshot, a String where a Bool belongs, no `encounter.emma_cooper.tags`, an unknown tag, no `mrs_wilson`, a record with a missing field) gives a clean sources dictionary and the four lines still come out.
- **`DayFlow` with fakes** (a stub router, UI, dog and a fresh `GameState`-shaped state): the prompt fires only after the first exit, once per entry, waits for the swap and for other locks, "Not yet" and Esc change nothing, "Yes" runs the sequence once in order (flag, phase, detach, homecoming, narration, reflection, card), a second entry after "Yes" asks nothing, the snapshot is written once, `play_homecoming()` returning `""` falls back to the generic line, an invalid or freed dog is survived, every lock pushed is popped exactly once (including when `Main` is freed mid-sequence), nothing advances while the tree is paused, and `WorldPhase` is the only phase writer (a source scan like the leash helper's).
- **Phases:** each milestone, the monotonic rule, a skipped encounter, an encounter completed before the park.
- **Integration on the real `Main` (MENU start via `tests/opening/opening_env.gd`, real movement and real key events):** a complete outing for each temperament and several routes (peaceful and leaving, full greeting, overwhelmed and recovered, decline, no encounter at all): from the first exit through the prompt, "Yes", the real `play_homecoming()` and the card. AC-9: the homecoming pose and place match the stress and energy the test set (high Stress beside you, low Energy at the bed, otherwise a sit). AC-10: the four lines name the real tags. `leash.attached` is false and `day1.has_leash` is still true afterwards. The five flags the brief lists are untouched. The pause menu cannot open during the prompt, the sequence or the card. **Fact checks on the real thing:** a walk with no discovery says nothing about discoveries, and a homecoming forced to fail (a puppy held by someone else, an unplaced puppy, the wait cut short) produces the neutral line and no bed or curl-up claim.
- **The whole cycle (owner amendment): complete outing → ending → title → a different new puppy.** On the real `Main` in MENU mode: play game 1 to the end card with puppy A (its own name, breed, fur, temperament), choose "Back to the menu", then run New Game through the real creation screens with puppy B (a different name, breed, fur and an injected, different temperament), and play to the first prompt and a second ending. Asserted after the return and again after game 2 starts: the title is up and no world, player placement or puppy is in the tree; `GameState` is fresh (no `day1.*`, `walk.*`, `puppy.discovered.*`, `leash.attached`, `opening.*` or `encounter.*` flag, no encounter record, no NPC memory, the phase is `FIRST_EXIT`); no stale input lock (only what the second game's own flow holds), no hold on the new puppy that the opening did not take, no `pause` lock, the pause menu works; exactly one Emma, one Cooper (once npc-m3 has merged) and a new, not-yet-completed encounter; the new puppy's name, breed, fur and temperament are B's and none of A's brain, kneel cooldown, recognition memory or homecoming pose carried over; the router's player starts at the spawn with the registry facing and no held key; the connection count of every `Events` signal equals the count before game 1 (no doubled listener); a fake audio node connected to `returning_to_title` and `returned_to_title` sees each exactly once per return and non-default bus volumes are the same after; stale coroutines of game 1 (a `DayFlow` token captured before the reset, a `HomeGates` hint) do nothing late; no `push_error` or `SCRIPT ERROR` in the log; and the second game's card is built from game 2's facts only (a game 2 with no encounter shows no encounter claim).
- **Router and `Main` unit tests (`tests/core/`)** for `reset_session` and `return_to_title`'s refusals: transition running, dialogue or choice open, pause open, no game running, QUICK mode, a second call while one runs. Each refusal changes nothing.
- **Boot smoke and a movie-mode capture of the normal, keyboard-driven ending** (the owner asked for it): a scripted probe that presses real keys from the first exit, through the prompt, the homecoming, the narration, both card beats and "Back to the menu", capturing frames of each. The probe is a scratch script, not committed, as in the opening lane; the findings go in `docs/features/day-flow/visual-check.md`. I read the frames myself for text fit, cut-off, the puppy being visible, and the title coming back. Exported-build behavior of the card font is not claimed.
- **Whole suite in bounded groups** before every commit, using `docs/features/opening-flow/verify_groups.py` (a count equal to the discovered `func test_` count, never "0 passed").

## 12. Decisions and assumptions I will record

**Ids (reservation, owner, 2026-12-08):** D-120 to D-139, A-060 to A-079, OQ-D60 to OQ-D79, and I take OQ-G40 onward for the gameplay questions (OQ-G22 onward is opening's range, OQ-G25 onward is npc-m3's). My first draft claimed D-110, A-050, OQ-D50 and OQ-G30, which collide with npc-m3's design. They are replaced everywhere. The reservation is published in `docs/lanes/day.md` ("Ids claimed") for npc-m3 and audio-m1. Whoever merges second still renumbers (lanes.md §7).

| Id | What |
|---|---|
| D-120 | `DayFlow` is installed by an additive `Main._install_day()`, MENU mode only (§9). |
| D-121 | Pause-safe by construction: tick-driven from `_process`, no `create_timer`, no `process_frame` timing awaits, every coroutine guarded by a session serial (§3, §10). |
| D-122 | Flags: `day1.walk_started`, `day1.outing_snapshot`, `day1.walk_finished`, `day1.play_seconds`. `day1.walk_finished` is the lanes.md-listed one. |
| D-123 | The reflection is pure rules over one sources dictionary, first match wins, authored in `data/day/day.json`, four lines, and describes recorded facts only: no temperament rule, discovery and homecoming claims guarded by tests (§5). |
| D-124 | day-flow reads and never writes stats, memory or encounters (§7). |
| D-125 | The world-phase mapping of §6, `WorldPhase` the only writer. |
| D-126 | The playtime clock and the local `user://playtime.log` (§8). |
| D-127 | The return to the title: `SceneRouter.reset_session`, `Main.return_to_title`, the signals `returning_to_title` and `returned_to_title`, the puppy **replaced** rather than reset, `OpeningFlow.reset_for_title`, `HomeGates.reset` (§10, owner-approved). |
| D-128 | The homecoming is verified before the card describes it (`home` is `bed`, `beside`, `sit` or `none`, §5). |
| A-060 | "Not yet" re-prompts on every later entry into the house (no cooldown, no flag). |
| A-061 | Mrs. Wilson's NPC id is `mrs_wilson`, **provisionally approved by the owner** until npc-m4 chooses. A one-line change in `day.json`. |
| A-062 | Familiarity is read from Emma's record for the subjects `emma` and `cooper`, as npc-m3's design writes them. |
| A-063 | The phase mapping (§6), `LATER_WALK` on encounter completion only, agreed by the owner. |
| A-064 | The stat-delta thresholds for the words in line 3 are provisional numbers in `day.json` (A-002 spirit). |
| A-065 | The card is two beats ("Continue", then "Thanks for playing" with "Back to the menu" and "Quit"), approved by the owner. |
| OQ-D60 | Natural playtime still needs timed human players (§8, AC-14). |

## 13. Decisions (owner, 2026-12-08) and how each is applied

1. **Design approved, including the return-to-title teardown (§10).** Applied: §10 is rewritten as a fresh-session design and is the last task. The whole-lane, both-reviewer review applies to it.
2. **`LATER_WALK` begins on encounter completion, not park arrival, and the agreement is published for npc-m3.** Applied: §6 and `docs/lanes/day.md`.
3. **Playtime instrumentation now, natural human timing marked pending, and no scripted duration claimed as natural.** Applied: §8.
4. **`mrs_wilson` approved provisionally and the two-beat ending, with "Back to the menu" and "Quit".** Applied: A-061, A-065, §4.
5. **Amendments.** Reflection from recorded facts only, no temperament proof, no discovery claim without a find, no bed claim without a verified bed (§5, D-123, D-128). "Both dogs" and equal warmth for peaceful, declining and giving space (§5). A genuinely fresh second New Game, rebound actors, cleared callbacks, preserved settings (§10). The whole-cycle test (§11). The audio semantics and the `main.gd` and `export-check.sh` coordination (§9). The npc-m3 correction (§2). The id ranges (§12).

No question is open at this checkpoint.

## 14. Risks

- **npc-m3 merges first and may change what I read** (Emma's tags, familiarity subjects, outcome tone). Mitigation: only the published memory API is read, fixtures follow its design's table, and I merge `main` at every phase boundary and rerun the integration tests. The whole-cycle test is rerun after the merge.
- **The following puppy can be hidden behind the player** (OQ-D31, a tracked dependency of puppy and art). `play_homecoming()` walks it to the bed or beside the player, but a hidden puppy would look like nothing happened. I do not change positioning (puppy's lane). The capture will show it, and I will report what I see. The `home` check does not depend on visibility.
- **Text that overflows the card at the real font.** The 140-character cap and a movie-mode capture at Monogram 16 cover it.
- **`main.gd` is a shared surface** (audio-m1 edits the same file, and §10 adds a refactor of `_ready()`'s puppy lines). The edits are additive or behavior-identical, listed, and merged by whoever is second. `tests/core/test_main_boot.gd` runs unchanged except one added assertion.
- **The return to the title touches shared lifecycle code** (router, `Main`, the opening flow's files). Mitigations: the explicit inventory, the whole-cycle test, the refusal preconditions, and the whole-lane, both-reviewer review. A stale field that cannot be replaced is a stop-and-ask.
- **Stuck waits.** The prompt gives up after 5 unpaused seconds of locks it cannot wait out, logs a warning and asks on the next entry. The homecoming wait is capped and a timeout reads as `none`.

## 15. Outline for the plan (`/plan` makes the real task list)

1. Lane notes, the id reservation and the audio and npc-m3 publications, the `tests/day/` group entry. 2. `Outing`, the flags and the snapshot. 3. `DayData` and the data skeleton. 4. `ReflectionSources`. 5. `ReflectionRules` and the authored wording, with the fact guards. 6. `PlaytimeClock`. 7. `DayFlow`: first exit, snapshot, phases. 8. `DayFlow`: the prompt. 9. `DayFlow`: the confirmed sequence (detach, homecoming, the verified `home`, narration). 10. `EndCard` (two beats). 11. `Main._install_day()`. 12. The complete-outing integration tests. 13. The movie-mode capture of the keyboard-driven ending and the wording pass. 14. Docs (DEV_STATUS, lane notes, DECISIONS, OPEN_QUESTIONS, lanes.md §10, technical-design). 15. **Return to the title (§10), approved, last:** the router reset, the `Main` return and signals, the opening and gate resets, the whole-cycle test, then the whole-lane review.

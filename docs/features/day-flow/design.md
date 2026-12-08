# Design: day-flow (the day lane, queue #10)

Plan alignment: mvp-plan @ 275bf29 · serves AC-9, AC-10, AC-14 · beats 4, 5 · pending: none that blocks the build (PD-2, the fallback cut order, matters only if the schedule slips; OQ-D29, return to the title, is proposed in §10 for your approval and is not built without it)

**Status: scoped, waiting for checkpoint 1 (owner approval of this design).** Branch `feat/day-flow`, worktree `../puppy-companion-rpg-day-flow`, branched from `main` at `275bf29` (nothing newer on `origin/main` at the time of writing).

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
| npc-m3 | Its worktree exists with no commits yet, so Emma's new data and memory writes are not visible. I build against fixtures and read only the published API. | `git log` in `../puppy-companion-rpg-npc-m3` |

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
- **No `GameState.new_game()` anywhere in this lane** (only the unapproved return to the title would, §10, and it would run with no dialogue and no pause open by construction).
- **Things that stay set:** `day1.met_puppy`, `day1.fed_puppy`, `day1.has_leash`, `leash.attached` (until my one `detach()`), `opening.goal_given`. I clear none of them.

## 4. Pieces (the day lane's paths: `scripts/day/`, `data/day/`, `scenes/day/`, `tests/day/`)

| File | What | Kind |
|---|---|---|
| `scripts/day/day_flow.gd` | `DayFlow`, a Node child of `Main` (MENU mode, §9). Listens to `Events.scene_changed`, `dialogue_started/ended`, and the encounter director's `encounter_completed`. Runs the state machine from `_process`. Injectables, all optional: `router`, `ui`, `dog`, `state`, `memory`, `world_phase`, `encounter_director`, `data`, `quit`. Signals `walk_started`, `finish_prompted`, `walk_finished`, `end_card_shown`. | node |
| `scripts/day/outing.gd` | `Outing`, pure statics: the flag names, `should_prompt(scene_id, state)`, `take_snapshot(puppy)`, `deltas(snapshot, puppy)`, `milestone_phase(state)` (§6), `advances(current, target)`. | RefCounted |
| `scripts/day/day_data.gd` | `DayData`, the D-027 loader for `data/day/day.json`: validates before applying, `push_error` naming the file and the record, `get_errors()`, per-rule skip, built-in fallback lines so a bad file never leaves the card empty. | RefCounted |
| `scripts/day/reflection_sources.gd` | `ReflectionSources.collect(...)` builds one plain Dictionary from the published sources only (§5). Every reader tolerates a missing or wrong-typed source. It never touches encounter or NPC internals. | RefCounted |
| `scripts/day/reflection_rules.gd` | `ReflectionRules.build(sources, data) -> Array[String]`: exactly four lines, first matching rule per line, slot expansion. Pure and deterministic (D-014). | RefCounted, static |
| `scripts/day/end_card.gd` | `EndCard`, a code-built card on a `CanvasLayer` (reuses `MenuStyle.make_layer` / `panel_style` and `MenuList`; reads them, edits nothing of the opening lane's). Beat 1: the title and four lines, "Continue". Beat 2: "Thanks for playing" and "Quit" (and "Back to the menu" only if §10 is approved). Holds the lock `day_end` and pops it exactly once. | node |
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

- `puppy.deltas` is the current stat minus the saved snapshot. `has_snapshot` is false when the flag is missing or malformed (a debug jump, a test), and rules that need deltas then simply do not match.
- `puppy.home` is `bed`, `beside`, `sit` or `none`, from `play_homecoming()`'s return value plus `get_rest_toward()` after the puppy has settled (`lie_down` with a rest direction is the bed, `lie_down` without one is beside the player, `sit` is a sit, `""` is `none`). Both calls are on the seam lanes.md §10 lists. I do not recompute puppy thresholds, and I do not call `PuppyNeeds` myself.
- `encounter.tags` come only from the flag, validated as Strings, never from the controller. An unknown tag is kept and simply matches no rule.
- `npcs`: the ids to read are listed in `day.json` (`emma`, and `mrs_wilson` as an **assumed id**, A-051). `exists` comes from `NpcDB.has(id)`, `met`, `relationship`, `tags`, `last_outcome` and `familiarity` from `NpcMemory`. A missing record reads as not met. A missing NPC (Mrs. Wilson today) is `exists: false`, and no rule that mentions her can match, including the "try next time" tip, so the card never suggests someone who is not in the game.

### Rules

`day.json` holds four ordered lists, one per line: `did`, `responded`, `changed`, `next`. Each rule is `{ "when": {...}, "text": "..." }`. **The first rule whose `when` matches wins. Each list must end with a rule with an empty `when`** (the loader refuses a list that does not, and falls back to a built-in generic line, so there are always four lines). `when` keys, all ANDed:

`outcome` (one or a list) · `tags_all`, `tags_any`, `tags_none` · `encounter` (`completed` / `not_completed`) · `park` (bool) · `discoveries` (`none` / `some` / `all`) · `home` (one or a list) · `delta` (`{stat: up | down | same}`, the threshold per stat is in `day.json`) · `temperament` (one or a list, for the quiet-walk wording only) · `npc` (`{id: {exists, met, tone, tags_any}}`).

Slots: `{puppy}`, `{found}` ("a hedgehog, a cat and a duckling"), `{missing_hint}` (the authored hint for the first undiscovered spot, in a fixed order). An unknown key or slot is a load error that names the file and the rule, and skips that rule.

Constraints enforced by tests, not by hope: a line is at most 140 characters after expansion (two rows in the 464-wide panel at Monogram 16), contains no digit, never contains a stat or temperament name, and never says the player "stepped back" (it is "gave them more room", per encounter.md).

### What each line draws on

| Line | First matching idea, most specific first |
|---|---|
| **What you did** | The encounter by its real tags: asked questions, watched first, noticed unease, gave more room, asked Emma to hold Cooper, declined politely, watched from a distance, greeted gradually, ended early, walked away; being overwhelmed and recovering (named kindly); then Mrs. Wilson (a hello, a polite "let it sniff first" via the published boundary tags, or a hello that was too much); then the walk (park, the things found); then a quiet walk. |
| **How the puppy responded** | The homecoming (`bed`, `beside`, `sit`), combined with how the encounter went where it matters (shaken then settled, relaxed throughout). With no encounter, a short temperament-flavored behavior line ("kept close and watched", "went off sniffing first"), never a label (08 §3). |
| **What changed or became familiar** | Familiarity with Emma and Cooper (`met`, `comfortable`), the stat deltas in words (more at ease around other dogs, bolder about new things, closer to you), Mrs. Wilson becoming an acquaintance, the places found. Nothing changed is said kindly ("a calm first walk is a fine start"), not as a failure. |
| **Something to try next time** | Only from something the player did **not** do, first match: never met Emma, never asked her questions, never watched with Q, pushed past unease (watch for the signs sooner), a discovery still unfound (its hint), never reached the park, someone on the street not met (only if that NPC exists), else a general invitation to walk again. |

**Tags are neutral facts, not scores** (encounter.md): declining, watching from a distance, ending early, giving room and asking Emma are written as good choices. Only `pushed_past_discomfort` is distress, and `recovered` is written as the player fixing it. A peaceful or "leave" walk gets the same warmth as a greeting (AC-10).

### Wording voice (samples, so you can judge the tone now; the full set goes in the PR)

| Line | Sample |
|---|---|
| did (`observed_first` + `noticed_discomfort` + `stepped_back`) | "You watched Emma's dogs for a while before deciding, noticed when {puppy} got uneasy, and gave them more room." |
| did (`declined_politely`) | "You chatted with Emma and chose some space for {puppy} over a greeting." |
| did (no encounter, park reached) | "You took {puppy} to the park and found {found} along the way." |
| responded (`bed`) | "{puppy} came home tired and went straight to its bed." |
| responded (overwhelmed, `recovered`) | "Cooper was a lot at first, but once you gave {puppy} room it settled." |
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

This is a reversible assumption (A-053). npc-m3 may want to key Emma's repeat routine on `LATER_WALK`, which would make this mapping an interface for it; it is question 2 in §13, and I publish the table in `docs/lanes/day.md` at design approval.

## 7. Reads only: no stat, memory or reward writes

day-flow changes no puppy stat, writes no NPC memory, records no encounter and writes no `GameState.world_phase` except through `WorldPhase`. The one stat-adjacent fact is that the snapshot is a copy. So day-flow cannot farm or double-apply anything (AC-7, 06 §3). Its writes are: the four day flags (`day1.walk_started`, `day1.outing_snapshot`, `day1.walk_finished`, and `day1.play_seconds` from §8), `leash.attached` through `Leash.detach()`, and the world phase through `WorldPhase`.

## 8. Playtime (AC-14, 06 §2.9)

`PlaytimeClock` counts unpaused seconds from `game_started(true)` to the confirmation, driven from `DayFlow._process`, so a pause costs nothing and a stuck dialogue counts. It also keeps the wall-clock span. At the end card it records the unpaused seconds in `day1.play_seconds`, `print`s one line, and appends one line to `user://playtime.log` (a local file, durations and the encounter outcome id only, no names, nothing leaves the machine).

What I **can** do is build this and prove it runs through a complete outing in a test. What I **cannot** do is produce the natural number: that needs 2 or 3 timed human players on the complete outing (the plan's "Complete outing" checkpoint, which also needs npc-m4 and audio). So the DEV_STATUS row will say "instrument built, natural measurement pending", with no scripted time presented as a natural one. Question 3 in §13.

## 9. Contract changes (lanes.md §6), listed for your approval

| File | Exact change | Why | Lanes affected |
|---|---|---|---|
| `scripts/core/main.gd` | Additive: `const DayFlow`, `var _day`, `get_day_flow()`, `_install_day()`, and in `_ready()` one call `if mode == StartMode.MENU: _install_day()` straight after `_install_encounters()`. `_install_day()` gives the node `router`, `ui`, `dog = _puppy`, the encounter director, and connects `game_started` to it. The install order `WindowFit.fit` → dialogue → npcs → encounters → first `go_to` is unchanged. No existing name or meaning changes. | The director has to live under `Main`. MENU only, like the gate and the pause menu (A-036), so the many QUICK tests that walk out and back in are untouched. | integrator (the owner of the file), opening (owns the `_ready()` body), audio-m1 (its own listed edit of the same function: whoever merges second keeps both) |
| `tests/core/test_main_boot.gd` | One assertion: `get_day_flow()` is null in QUICK. | Protocol step 3. | integrator |
| `docs/workflow/export-check.sh` | One token: `tests/day/` added to the last suite group of `GROUPS_LIST`. | `tests/core/test_export_presets.gd` fails for a `tests/<dir>/` in no group; the same one-token change opening-flow made. | integrator |
| `docs/workflow/lanes.md` §10, `docs/technical-design.md` §3 | The `Main` row and a `scripts/day/` row. | Protocol step 4. | integrator |

Nothing else in `scripts/core/`, `project.godot`, another lane's scripts, `.tscn` files or data is touched. The tests of other lanes are untouched.

## 10. Return to the title (OQ-D29): proposed, not built unless you approve it

The end card needs "back to the menu". That is a core teardown that has no API today. This is the proposal; **by default the end card offers Quit only.**

**What has to be torn down** (verified in the code): the router's persistent player and its `FollowCamera` child, the persistent puppy, the live world and its doors, `_scene_id`, the fade layer, the directors' per-world state (`NpcDirector._npcs`, `EncounterDirector._controller`), `GameState`, and the opening flow's own fields.

**Proposed contract changes**

| File | Exact change |
|---|---|
| `scripts/core/scene_router.gd` | New `reset_session() -> bool`. Refuses (false, nothing changed) while transitioning. Otherwise: detach the persistent actors without freeing them, free the current world and its doors, clear `_scene_id`, put the camera back to zoom 1 on the player with no map rect, clear the fade, and leave `_persistent` empty. Never touches `GameState`. |
| `scripts/core/main.gd` | New `return_to_title() -> bool` (a coroutine, MENU only). It takes a lock, fades out, calls `reset_session()`, detaches and releases the puppy and takes it out of the tree (the existing `_notification` already frees an unattached puppy), calls `GameState.new_game()` (safe: the end card holds the only lock, no dialogue and no pause menu can be open), asks the opening flow to reset, then shows the title and emits a new signal `returned_to_title`. |
| `scripts/menus/opening_flow.gd` (opening's file) | New `reset_for_title()`: clears `_beginning`, `_own_hold`, `_goal_running`, the gate's armed state, then `show_title()`. |
| `tests/core/` | Round-trip tests: play, finish, return, play again, and compare the second run against a fresh boot (no leftover lock, flag, NPC, controller, hold or stale `scene_changed` listener). |

The NPC and encounter directors should clean themselves when their world is freed (the controller already has a `world_freed` teardown). I would verify that first and add nothing to their files unless a test shows a leak. This change touches shared lifecycle code, so it would get the whole-lane re-review rule (CLAUDE.md QA rule), not a targeted one.

**The task is last in the plan.** If you do not approve it, the task is not built, the end card offers Quit only, and the proposal stays here and in the PR for a later lane. If you do, say so when you approve this design, because the build runs uninterrupted.

## 11. Tests (matched to the change, mvp-plan §9)

All in `tests/day/` (a new group entry, §9). Fixtures for NPC memory and encounter tags live in `tests/fixtures/day/` and use only the published API shapes.

- **`Outing`, `DayData`, `ReflectionRules`, `PlaytimeClock` (pure logic): a unit test per branch.** Every rule is reached by a fixture sources dictionary (not only the fallback). Each list's fallback. First match wins and order matters. Every encounter outcome and all 13 tags map to a reading. A walk with no encounter, a walk that skipped the park, a walk with all five discoveries. Slot expansion. Bad-data cases (unknown key, unknown slot, no fallback, wrong types) report through `get_errors()`, skip only the bad part, never crash. The text constraints of §5 over the whole shipped file, and that every `neighborhood.discovery.<id>` in `data/dialogue/walk.json` has a name and a hint (a read-only drift check on world's data).
- **`ReflectionSources`: each source missing or malformed** (no snapshot, a String where a Bool belongs, no `encounter.emma_cooper.tags`, an unknown tag, no `mrs_wilson`, a record with a missing field) gives a clean sources dictionary and the four lines still come out.
- **`DayFlow` with fakes** (a stub router, UI, dog and a fresh `GameState`-shaped state): the prompt fires only after the first exit, once per entry, waits for the swap and for other locks, "Not yet" and Esc change nothing, "Yes" runs the sequence once in order (flag, phase, detach, homecoming, narration, reflection, card), a second entry after "Yes" asks nothing, the snapshot is written once, `play_homecoming()` returning `""` falls back to the generic line, an invalid or freed dog is survived, every lock pushed is popped exactly once (including when `Main` is freed mid-sequence), nothing advances while the tree is paused, and `WorldPhase` is the only phase writer (a source scan like the leash helper's).
- **Phases:** each milestone, the monotonic rule, a skipped encounter, an encounter completed before the park.
- **Integration on the real `Main` (MENU start via `tests/opening/opening_env.gd`, real movement and real key events):** a complete outing for each temperament and several routes (peaceful and leaving, full greeting, overwhelmed and recovered, decline, no encounter at all): from the first exit through the prompt, "Yes", the real `play_homecoming()` and the card. AC-9: the homecoming pose and place match the stress and energy the test set (high Stress beside you, low Energy at the bed, otherwise a sit). AC-10: the four lines name the real tags. `leash.attached` is false and `day1.has_leash` is still true afterwards. The five flags the brief lists are untouched. The pause menu cannot open during the prompt, the sequence or the card.
- **Boot smoke and a short movie-mode capture of the prompt, the narration and the two card beats** (scenes and boot code change, so the capture is in the matrix). The capture is a scratch probe, not committed, as in the opening lane. I read the frames myself for text fit and cut-off.
- **Whole suite in bounded groups** before every commit, using `docs/features/opening-flow/verify_groups.py` (a count equal to the discovered `func test_` count, never "0 passed").

## 12. Decisions and assumptions I will record (ids claimed: D-110 to D-119, A-050 to A-059, OQ-D50 to OQ-D59, OQ-G30 on; they sit clear of the ranges the notes show others using, and whoever merges second renumbers)

| Id | What |
|---|---|
| D-110 | `DayFlow` is installed by an additive `Main._install_day()`, MENU mode only (§9). |
| D-111 | Pause-safe by construction: tick-driven from `_process`, no `create_timer`, no `process_frame` timing awaits (§3). |
| D-112 | Flags: `day1.walk_started`, `day1.outing_snapshot`, `day1.walk_finished`, `day1.play_seconds`. `day1.walk_finished` is the lanes.md-listed one. |
| D-113 | The reflection is pure rules over one sources dictionary, first match wins, authored in `data/day/day.json`, four lines, text constraints tested (§5). |
| D-114 | day-flow reads and never writes stats, memory or encounters (§7). |
| D-115 | The world-phase mapping of §6, `WorldPhase` the only writer. |
| D-116 | The playtime clock and the local `user://playtime.log` (§8). |
| A-050 | "Not yet" re-prompts on every later entry into the house (no cooldown, no flag). |
| A-051 | Mrs. Wilson's NPC id is assumed to be `mrs_wilson`. A one-line change in `day.json` if npc-m4 picks another. |
| A-052 | Familiarity is read from Emma's record for the subjects `emma` and `cooper` (npc.md gives these as examples; npc-m3 may write others). |
| A-053 | The phase mapping (§6), especially `LATER_WALK` on encounter completion only. |
| A-054 | The stat-delta thresholds for the words in line 3 are provisional numbers in `day.json` (A-002 spirit). |
| A-055 | The card is two beats ("Continue", then "Thanks for playing" with Quit). |
| OQ-D50 | Natural playtime still needs timed players (§8, AC-14). |

## 13. Questions for you at this checkpoint

1. **Return to the title (§10): approve the build, or Quit only?** Recommendation: approve it. "Back to the menu" is in beat 5, it is the last task, and it can be dropped without touching the rest. The cost is a core change with a whole-lane re-review. If you say nothing, I will treat it as **not approved**.
2. **`LATER_WALK` on encounter completion only (§6).** Is that the right trigger, and does npc-m3 plan to key Emma's repeat routine on it? Both lanes merge their own files and neither touches the other's, so this is a naming agreement, not a code conflict.
3. **Playtime (§8):** are you happy with an instrument now and the natural number measured later by timed players, with DEV_STATUS saying so?
4. **Mrs. Wilson's id** (`mrs_wilson`, A-051) and **the two-beat card** (A-055): any change?

## 14. Risks

- **npc-m3 merges first and may change what I read** (Emma's tags, familiarity subjects, outcome tone). Mitigation: only the published memory API is read, fixtures pin the shapes, and I merge `main` at every phase boundary and rerun the integration tests.
- **The following puppy can be hidden behind the player** (OQ-D31, a tracked dependency of puppy and art). `play_homecoming()` walks it to the bed or beside the player, but a hidden puppy would look like nothing happened. I do not change positioning (puppy's lane). The capture will show it, and I will report what I see.
- **Text that overflows the card at the real font.** The 140-character cap and a movie-mode capture at Monogram 16 cover it.
- **`main.gd` and the end card touch shared surfaces** (audio-m1 edits the same function). Additive edits, listed, merged by whoever is second.
- **Stuck waits.** The prompt gives up after 5 unpaused seconds of locks it cannot wait out, logs a warning and asks on the next entry. The homecoming wait is capped.

## 15. Outline for the plan (`/plan` makes the real task list)

1. Lane notes, ids, `tests/day/` group entry. 2. `Outing`, the flags and the snapshot. 3. `DayData` and the data skeleton. 4. `ReflectionSources`. 5. `ReflectionRules` and the authored wording. 6. `PlaytimeClock`. 7. `DayFlow`: first exit, snapshot, phases. 8. `DayFlow`: the prompt. 9. `DayFlow`: the confirmed sequence (detach, homecoming, narration). 10. `EndCard`. 11. `Main._install_day()`. 12. The complete-outing integration tests. 13. The movie-mode capture and the wording pass. 14. Docs (DEV_STATUS, lane notes, DECISIONS, OPEN_QUESTIONS, lanes.md §10, technical-design). 15. **Last, gated on your approval: return to the title (§10).**

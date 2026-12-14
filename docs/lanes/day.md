# Day lane notes (day-flow)

Running notes for the day lane (`scripts/day/`, `data/day/`, `scenes/day/`, `tests/day/`). Append, don't rewrite (lanes.md §7). Design: `docs/features/day-flow/design.md`. Plan and status: `docs/features/day-flow/progress.md`.

Other lanes can read this file from their own worktree with `git show feat/day-flow:docs/lanes/day.md`.

## Ids claimed (owner reservation, 2026-12-08)

| Kind | day-flow | Others (as read from their branches) |
|---|---|---|
| Decisions | **D-120 to D-139** | npc-m3 designs D-110 onward; `main` ends at D-098 |
| Assumptions | **A-060 to A-079** | npc-m3 designs A-050 onward; `main` ends at A-041 |
| Open questions (development) | **OQ-D60 to OQ-D79** | npc-m3 OQ-D50 onward; exports-e1 OQ-D40 onward |
| Open questions (gameplay) | **OQ-G40 onward** | opening OQ-G22 onward; npc-m3 OQ-G25 onward |

My first draft claimed D-110, A-050, OQ-D50 and OQ-G30, which collide with npc-m3's design. They are withdrawn. audio-m1 has no design yet: it should take a range clear of these (for example D-140 onward). Whoever merges second still renumbers (lanes.md §7).

## Published for other lanes

### For npc-m3 and any later lane: the world phase (spec 03 §12), agreed by the owner 2026-12-08

`GameState.world_phase` is written only by day-flow, through `WorldPhase.set_phase()`, and never lowers during a game.

| Phase | Reached when |
|---|---|
| `FIRST_EXIT` | The default. The start of the game and the walk until the first milestone. |
| `EXPLORING` | After the first exit, at the first milestone: any `walk.discovered.*` flag or `walk.arrived_park`. |
| `LATER_WALK` | **`emma_cooper` is completed** (`GameState.is_encounter_completed`), straight from `FIRST_EXIT` if need be. **Not** on park arrival: Emma waits at the park, and a routine that changed before the encounter could pull her away from it. |
| `RETURN_HOME` | The player confirms "Done with the walk for today? Yes". |

npc-m3's design reads no phase today. If any lane later keys a routine on a phase, it can rely on this table. A change to it is a contract change (lanes.md §6), listed here and in the other lane's notes.

### For audio-m1: `Main.return_to_title()` and its signals (design §9, §10)

- `Main.returning_to_title` is emitted once at the start of a return, while the session is still intact (audio may fade out).
- `Main.returned_to_title` is emitted once at the end: the title is up, `GameState` is fresh, and the world, the player's placement, the puppy and the directors' per-world state are gone.
- Neither touches `AudioServer`, the buses, any setting, or any node audio installed under `Main`. **Audio's `Events` connections stay valid across a return, so connect each only once, at install** (a second connect on return would double it). Volume settings are preserved, and a test in `tests/day/` asserts it.
- `return_to_title()` is MENU mode only, returns `false` and changes nothing if a dialogue, a choice or the pause menu is open, a scene transition runs, or no game is running. The title and the pause menu are the opening lane's; audio-m1's Settings work (OQ-D30) is unaffected.
- `main.gd` edits from both lanes are additive in new functions plus one call line in `_ready()`. Whoever merges second keeps both.
- `docs/workflow/export-check.sh`: day adds `tests/day/` and audio adds `tests/audio/` to the same `GROUPS_LIST` line. **Keep every entry that is already there.**

### For the opening lane (files it owns that day-flow edits, listed in the PR)

`OpeningFlow.reset_for_title(new_dog)` and `HomeGates.reset()`, both additive (design §10). No existing name or meaning changes.

## Contract changes

Listed at the end of the build (design §9 and §10 are the plan). Cross-lane test edits are listed here as they happen, so the PR and both reviewers see them.

| File | Exact change | Why | Approved, lanes affected |
|---|---|---|---|
| `tests/opening/test_home_gates.gd` | A new helper `_isolate_from_day_flow()` (sets `day1.walk_finished` true), called once in each of `test_with_everything_done_the_held_key_leaves_and_walking_back_in_and_out_works` (before the walk back in) and `test_the_gate_still_works_after_leaving_and_coming_back_if_something_is_missing_again` (before the re-entry). No assertion and no movement check changes. | These two tests walk out of the house and back in on the real `Main` in MENU mode. With `DayFlow` installed (T12), that re-entry correctly asks "Done with the walk for today?", which holds the `dialogue` and `choice` locks. The flag is a **test precondition that isolates `HomeGates`**: it changes nothing `HomeGates` reads. There is no production bypass, and `tests/opening/opening_env.gd` is unchanged. | owner, 2026-12-08 |
| `scripts/core/main.gd` (additive, D-120, D-127) | New: `get_day_flow()`, `_install_day()` (MENU mode only, one call line in `_ready()` before `_install_audio()`), `_show_end_card()`, `_make_puppy(quick, db)` (the old inline puppy build, extracted unchanged), signals `returning_to_title` and `returned_to_title`, `LOCK_RETURNING`, `can_return_to_title()`, `is_returning_to_title()`, `request_return_to_title()` (the synchronous front door the end card calls), `return_to_title()` (a coroutine inside `SceneRouter.reset_session`), `_reset_for_return()`. audio-m1's `_install_audio()` and `audio_settings_path` are kept as merged. | The end card and the return to the title (OQ-D29). | owner, 2026-12-08 (OQ-D29). Lanes affected: opening, audio, any lane that reads `Main`. |
| `scripts/core/scene_router.gd` (additive, D-127) | New: `reset_session(while_black: Callable = Callable()) -> bool` (fade to black, free the loaded world, reset the persistent player and camera, run `while_black`, fade back; refuses during a transition), `_clear_world()`, `_reset_camera()`. No existing function changes. | A fresh session needs the world and camera torn down, and only the router owns them. | owner, 2026-12-08. Lanes affected: none in behavior (`scene_changed` timing is unchanged). |
| `scripts/menus/opening_flow.gd` (additive, D-127) | New: `reset_for_title(new_dog)` (closes Credits, Settings and the pause menu through `_close_panel_for_reset`, drops the in-flight game, re-points at the new puppy, shows the title and emits `title_shown`), a `_session` counter, constants `LOCK_CREDITS` and `LOCK_SETTINGS`. **Three early-return session guards** in `begin_game` and `_check_goal`: a coroutine that was waiting when the session was reset returns instead of acting on the old game. | The title must be reachable again after a game, and a late callback must never touch the new game. | owner, 2026-12-08. Lanes affected: opening (owner of the file). |
| `scripts/menus/home_gates.gd` (additive, D-127) | New: `reset()` (stops watching and clears the held-key and gate state). | The gates belong to a session. | owner, 2026-12-08. Lanes affected: opening. |
| `tests/core/test_main_boot.gd` | One new assertion: `Main.get_day_flow()` is null in QUICK mode (`DayFlow` is installed in MENU mode only). | The install is part of the boot contract. | lane scope. Lanes affected: core. |
| `tests/core/test_session_reset.gd`, `tests/core/test_return_to_title.gd` (new files) | Tests of the new `SceneRouter.reset_session` and `Main.return_to_title()` / `request_return_to_title()` APIs. No existing test changes. | New core API needs core tests. | lane scope. Lanes affected: core. |
| `docs/workflow/export-check.sh`, `docs/workflow/suite_groups.py` (new), `tests/core/test_export_presets.gd`, `CLAUDE.md` (Commands row), `README.md`, `docs/workflow/exports.md` | The suite runs in **five bounded groups** instead of nine directory groups: (1) `tests/puppy/ tests/npc/ tests/art/ tests/audio/ tests/dialogue/ tests/world/ tests/integration/ tests/core/`, (2) three encounter files, (3) twenty encounter files, (4) `tests/opening/`, (5) `tests/day/`. `GROUPS_LIST` in `export-check.sh` is the source. `--check-groups-only` (seconds, no Godot) fails on an unassigned test file, a file matched twice or a listed file that no longer exists, and the verify step compares each group's PASS lines and the total with the discovered `func test_` count. The membership test in `test_export_presets.gd` is now `test_every_test_file_is_in_exactly_one_export_check_suite_group`. | With the day tests the whole suite no longer fits one 120 s alarm, and the encounter directory alone had grown to about 2 minutes. The planning chat's addendum in `docs/workflow/lane-prompts.md` assigned this split to day-flow as a listed integrator change. Measured 2026-12-08, idle machine, final run: 68 s, 64 s, 58 s, 67 s, 71 s. | planning chat addendum, 2026-12-08. Lanes affected: every lane (a new test file goes into a group, and the check names it). |

day-flow's own integration tests cover the re-entry with `day1.walk_finished` unset: the prompt appears, "Not yet" and Esc keep the outing, and "Yes" finishes it once (T13).

## Reads, never writes

day-flow reads `GameState.encounters`, the flag `encounter.emma_cooper.tags`, NPC memory through `NpcMemory`, `walk.discovered.*`, `walk.arrived_park`, and its own stats snapshot. It never reads encounter internals. Its writes are `day1.walk_started`, `day1.outing_snapshot`, `day1.walk_finished`, `day1.play_seconds`, `leash.attached` through `Leash.detach()`, and the world phase through `WorldPhase`.

## reflection-m2 (polish lane 5): published for home-actions (L4) and the coordinator

Branch `feat/reflection-m2`. Read from another worktree with `git show feat/reflection-m2:docs/lanes/day.md`. Ids reserved: D-220..D-229 and D-240..D-242, A-140..A-144 and A-148, OQ-D140..OQ-D144, OQ-G68..OQ-G70.

### home-actions' completed-action facts, consumed by T10 (D-233, D-240; the names below are L4's own)

The ending describes home preparation only from recorded facts and must not claim an action that was cancelled, blocked or only narrated. Today's flags (`day1.met_puppy`, `day1.fed_puppy`, `day1.has_leash`, `day1.played_with_puppy`, `day1.puppy_rested`) say the player took that action, not which option, and `day1.has_leash` means "collected" only (never "attached"). Please publish, written **only when the sequence completed** (a cancelled or blocked sequence writes nothing; a repeat writes nothing new; a flag with a value uses the existing `set_flag` + `value`):

| Fact (published name) | Values | The card says |
|---|---|---|
| `home.first_meeting.choice` | `kneel`, `call`, `space` | "stayed still and watched" (`kneel`), "called", "gave ... some room as it came over" (the player turned aside, so no watching is claimed) |
| `home.first_meeting.result` | `came_over`, `came_over_slowly`, `hesitated_then_came`, `came_over_with_hop`, `explored_then_came` | "come over" (kneel, call) or "came over" (space) plus "", "slowly", "after hesitating", "with a hop", "after exploring a little" |
| `home.fed.result` | `ate` | "fed it" |
| `home.toy.choice`, `home.toy.result` | `tug` / `ball`; `played` | "played tug with it" / "played ball with it" |
| `home.rest.result` | `rested` | "watched it lie down for a nap" |
| `home.leash.result` | `clipped` | "clipped the leash on it" (replaces "took the leash") |

reflection-m2 reads these through one file (`scripts/day/home_facts.gd`) and writes none of them. It consumes exactly the names L4 published. This integration is verified with cancelled, blocked and repeated actions (design §6); the lane's reflection acceptance stays OPEN until the normal-pace, non-headless MENU outing capture (R10c), run by the coordinator after merge.

### Contract changes (built, additive, all inside the day lane; none in `scripts/core/`; PARTIAL PR, T10 deferred)

- `EndCard`: `set_pages(pages, options)` (validates: at most four pages of at most four lines; false when closed, on beat 2, repeated or invalid), signals `page_changed(index, count)` and `thanks_ready`, `tick(delta)`, `get_page`, `get_page_count`, `is_paged`, `is_revealing`, `get_dots_label`, `is_thanks_ready`. An unpaged card (`show_card` only) behaves as before. `get_beat()` stays 1 on every page; no new lock, tween or `beat_changed`.
- `DayFlow`: new signal `end_card_pages_requested(title, pages)`, emitted once after `end_card_requested`. `show_card(title, lines)` and `end_card_requested` are unchanged: a title and exactly four bounded non-empty lines (the legacy summary). The flow calls `set_pages` on the returned card in the same frame, while `day_finish` is held.
- `ReflectionRules.build_pages(sources, data, explain)`; `ReflectionRules.build` kept as the bounded four-line summary.
- `DayData`: the twelve line ids (`LINES`, `PAGES`, `NEXT_LINES`), `get_page_title`, `get_next_max`, `get_home_items` (now `{id, phrase, first}`), `get_phrase`; the `data/day/day.json` schema (`pages`, `home_items`, `phrases`, the `reflection` rule lists). New `scripts/day/home_facts.gd` (reads the five flags, writes none).
- Integrator paths: none changed (`GROUPS_LIST` already lists `tests/day/` as a whole directory). Test files outside `tests/day/`: `tests/core/test_return_to_title.gd` (walks the pages before Back) and `tests/fixtures/day/*.json` (the new schema).
- T10 (second PR, PR #26; implementation complete, acceptance open until R10c): `HomeFacts.collect_details(facts, state)` (read-only) reads L4's published `home.*` facts (`home.first_meeting.choice` `kneel` (the legacy "Stay still" id) | `call` | `space`, `home.first_meeting.result`, `home.fed.result`, `home.toy.choice`, `home.toy.result`, `home.rest.result`, `home.leash.result`) and `ReflectionSources.collect` adds `home_details`; `DayData` `home_items` entries gain `variants` (`when` details, `phrase`, `first`); `ReflectionRules` picks the first fully matching variant, else the choice-level phrase. Additive, inside the day lane; no write, no `scripts/core/` change, no home-actions path touched. Test files joined `GROUPS_LIST` and CLAUDE.md (D-241). A detail counts only with its own action's `day1.*` flag, so an action that was cancelled, blocked, capped or never done makes no claim.

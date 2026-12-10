# home-actions: pinned-test migration mapping

Created at T4 and extended by every task that edits a pinned test (design §6, R9e condition 6; R9e2 item 6). Every pinned test **method** that fails
because of this lane or that this lane edits has a row here: its **original semantic assertion** (what it proved), and one of

- **kept**: unchanged (it still passes as written);
- **adapted**: the same assertion, now reached through the ask, then the real sequence (awaited with a budget) or the explicit `fixture_instant` switch;
- **replaced**: the assertion is re-proved by a named new test (the row names it).

Nothing is deleted without a row. A test that proves production behaviour through the real driver says so in its name or in the row
(`fixture` = the explicit test switch, `real` = the real driver).

## Rows

| Test file :: method | Original assertion | Change | Kept / adapted / replaced by |
|---|---|---|---|
| `tests/opening/test_leash_attach.gd::test_no_file_in_this_lane_writes_the_attached_flag_or_clears_collected` | No file under `scripts/menus` names the attached flag literal or `Leash.FLAG`, never clears `day1.has_leash`, and never calls `Leash.detach` ("detach is day-flow's"). | The three scans are unchanged. The `Leash.detach` scan skips `leash_commit.gd` only: R9e2 item 3 requires compensating a leash the commit itself attached through `Leash.detach()`, never a direct flag write. | **adapted**, and the exception is pinned by the new `test_leash_commit_detaches_only_a_leash_it_attached_itself` (exactly one call, guarded by `if attached_here:`). |
| New (not pinned): `tests/core/test_main_boot.gd::test_main_installs_one_home_actions_in_quick_mode_before_the_first_swap`, `tests/art/test_props.gd::test_the_runtime_states_of_the_bowl_and_hook_are_appended_cells_of_the_same_logical_ids` | | | added by T3/T4 |
| `tests/dialogue/test_content_house.gd::test_bowl_fill_sets_the_flag_and_stats` | Walking `house.food_bowl` with "Fill the bowl" sets `day1.fed_puppy` and gives energy +10, bond +2, the `{puppy}` substitution, the menu labels and Esc allowed. | The menu, labels, Esc and substitution are unchanged and still asserted. The reward moved from the `fill` node to the result `house.food_bowl_ate` (first node), because the ask must only record `home.request` (R8 6: claims match the performed action). The same flag and the same numbers are asserted on the result, and the ask is asserted to give no reward. | **adapted** (renamed `..._only_asks_and_the_result_sets_the_flag_and_stats`). |
| `tests/dialogue/test_content_house.gd::test_bowl_fill_on_fresh_stats_clamps_energy` | A fresh state: the fill sets the flag, bond +2, energy +10 clamped at the maximum. | Same assertions on the result dialogue after the ask (renamed `test_bowl_result_on_fresh_stats_clamps_energy`). | **adapted** |
| `tests/dialogue/test_content_house.gd::test_bowl_not_yet_changes_nothing` | "Not yet" changes no flag and no stat. | Only the id constant. | **kept** |
| `tests/dialogue/test_content_house.gd::test_bowl_second_run_takes_the_fed_variant` | After feeding, the bowl takes the `already_fed` variant and changes nothing. | Feeding is the ask plus the result. The text still contains "already had breakfast". | **adapted** |
| `tests/dialogue/test_content_house.gd::test_bowl_reaction_differs_by_temperament` | Three temperaments end on three different reaction lines, the default on its own. | The reaction lines now live in the result dialogue (`curious`, `cautious`, `playful`, default `ate`); they say only what the sprites show. Same 3-different-lines assertion. | **adapted** |
| `tests/dialogue/test_content_house.gd::test_no_repeated_rewards` | Every house dialogue run twice changes no stat the second time. | `house.food_bowl_ate` is skipped: only HomeActions plays it, once-only comes from the ask's `already_fed` variant and from `done_flag`, pinned by `tests/opening/test_home_feeding.gd` (second visit starts no run, no stat changes). | **adapted** |
| `tests/dialogue/test_content_house.gd::test_every_panel_fits_the_box`, `test_house_loads_with_every_id` | Every panel fits and every id loads. | `HOUSE_IDS` gains `house.food_bowl_ate`. | **kept** (wider) |
| `tests/dialogue/test_scene_dialogue.gd::test_house_bowl_with_dialogue_id_runs_the_data_dialogue` | The bowl runs the data dialogue through the director on the scene: intro, menu, the fill line, `day1.fed_puppy`, the temperament reaction, one dialogue, no placeholder lines, no locks, the autoload untouched. | After "Fill the bowl" the line is "You reach for the kibble." and `home.request` = `feed` is on the director's state; no reward before the sequence (no HomeActions in this scene). The reaction and the reward are asserted by `test_content_house.gd` and `test_home_feeding.gd`. The one-dialogue, busy, lock and autoload assertions are unchanged. | **adapted** |
| `tests/dialogue/test_scene_dialogue.gd::test_house_bowl_second_interaction_takes_the_fed_variant` | With the flag set the line is "The bowl is licked clean. Biscuit has already had breakfast." and no reward. | The wording no longer claims a licked bowl (no sprite shows it): "The bowl is empty. Biscuit has already had breakfast." Everything else unchanged. | **adapted** |
| `tests/puppy/test_dog_with_dialogue.gd::test_bowl_dialogue_plays_through_the_director_while_the_dog_notices_and_keeps_following` | The dog notices the interaction, the director plays the bowl dialogue, the fill effect sets `day1.fed_puppy`, locks released, the dog was never held and keeps following. | The effect assertion becomes "the ask recorded `home.request` = `feed`, the flag is not set" (the reward is the result's). Notice, director, locks, never held, follow: unchanged. | **adapted** |
| `tests/opening/test_opening_dialogue.gd::test_no_other_house_dialogue_changed` | Every house dialogue except `house.leash` is byte-equal to main's (the fixture). | Also excludes `house.food_bowl` (now the ask) and the new `house.food_bowl_ate`; the toy basket, bed and front-door entries stay byte-equal. | **adapted** |
| `tests/opening/test_opening_flow.gd::test_feeding_applies_once` | The first visit fills the bowl, the second visit takes the already-fed line and changes no stat. | The first visit now runs the sequence and its result (`env.talk` waits for the run). The already-fed line is matched on "already had breakfast". | **adapted** |
| `tests/day/test_opening_reset.gd::_return_to_title` (helper, used by `test_a_new_game_after_a_reset_with_a_new_puppy_behaves_exactly_as_a_first_game`) | The helper mirrors what `Main._reset_for_return` does between the fades, so game 2 plays the whole opening on the new puppy. | Also mirrors the one added line (`HomeActions.rebind_puppy(fresh)`). Without it the executor kept the freed puppy and every action blocked. The test body is unchanged. | **adapted** (helper only) |
| New (not pinned): `tests/opening/test_home_feeding.gd` (real driver, production data), `tests/opening/test_home_actions_wiring.gd` now sets `home_instant = false` | | | added by T5 |

## Known set still to be scanned (design §6), filled in by the task that touches each

`tests/dialogue/test_content_house.gd`, `test_content_puppy.gd`, `test_scene_dialogue.gd`, `test_dialogue_rules.gd`; `tests/opening/test_opening_flow.gd`,
`test_first_meeting.gd`, `test_leash_attach.gd`, `test_leash_reachability.gd`, `test_home_progress.gd`, `test_home_gates.gd`, `test_opening_dialogue.gd`,
`test_pause_menu.gd`, `test_cue_integration.gd`; `tests/puppy/test_dog_with_dialogue.gd`, `test_puppy_m2_boot.gd`, `test_leash.gd`, `test_dog_kneel.gd`,
`test_dog_discovery.gd`, `test_dog_encounter_suspension.gd`; `tests/day/day_env.gd`, `test_opening_reset.gd`, `test_day_flow_finish.gd`;
`tests/core/test_return_to_title.gd`, `test_interactable.gd`, `test_interact_cue.gd`; `tests/world/test_world_interactables.gd`;
`tests/fixtures/opening/house_other_entries.json`.

## Behaviour notes the mapping depends on

- `OpeningFlow` (T4) records the puppy's hold generation right after its own `hold()` and releases its hold only while that generation still matches. No existing
  test touches the hold between the opening's `hold()` and the end of the meeting, so every earlier test is **kept**.
- `scripts/core/main.gd` (approved edit) adds `HomeActions` in both modes; `tests/core/test_main_boot.gd` and `tests/opening/test_home_actions_wiring.gd` pin it.
  The executor is inert while no ask of its data is played, and the production data file is empty until T5, so no earlier flow changes.

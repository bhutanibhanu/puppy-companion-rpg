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

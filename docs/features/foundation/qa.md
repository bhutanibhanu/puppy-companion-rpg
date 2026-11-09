# QA: foundation

## Round 3 (2026-11-09, after T16 `1fb3e38`, reviewed at `f8aa03b`). Both SHIP.

_Review only: nothing was fixed._

### Codex (cross-model, `codex exec -m gpt-6-sol`)

#### Blockers
- None.

#### Non-blocking issues
- [dialogue_box.tscn](scenes/ui/dialogue_box.tscn:90) has no height limit or scrolling for choices. `UI.choose()` accepts enough options to extend beyond the viewport.
- [ui.gd](scripts/core/ui.gd:185) releases locks on teardown but does not resume callers awaiting `say()` or `choose()`.
- The handoff’s file count matches the diff, but its insertion count is stale: [handoff.md](docs/features/foundation/handoff.md:107) says 12,737; the diff reports 12,743.

#### Suggested tests
- Render a long choice list and complete the handoff’s manual readability, fade, and camera checks.
- Test UI teardown during an awaited line or choice, and a save round trip through JSON.
- Test held movement through a door transition using input events.

#### Verdict
SHIP

#### Reasoning
T16’s occupied-spawn test verifies that a failed setup restores the old world, actor occupancy, doors, camera, input state, and usable movement. I ran the suite (199 passed, 0 failed) and boot smoke (exit 0); the implementation substantially matches the design, the tests exercise behavior, and I found no ship-blocking data-handling or regression risk.

### Verifier subagent (Sonnet, isolated context)

#### Blockers
- None found. I ran the suite myself: `199 passed, 0 failed`, exit 0. The boot smoke exited 0 with 0 `ERROR` lines. No Godot processes were left running, `git status` is clean, and my probe is only in the scratchpad.

I checked T16's rollback (`scripts/core/scene_router.gd:_swap`, ~L300-355) against the areas you listed. I also ran a scratch probe with the real player, the real placeholder puppy (attached with `attach_to_player`), an NPC mover, and the `ready_occupied_spawn` fixture. It rolled back twice in a row.
- **Signals:**
  - Player and puppy `_ready` run only once, so their connections are not duplicated.
  - The puppy's `_exit_tree` and `_enter_tree` disconnect and reconnect `scene_changed` correctly. After two rollbacks `Events.scene_changed` had exactly 1 connection.
  - Old-world doors disconnect on detach and reconnect on reattach.
  - New-world doors are freed after `remove_child`.
- **Grid occupancy:** the player and the puppy are re-placed on the old grid at their saved cells and facings. The player is restored before the puppy. The probe showed `pgrid true`.
- **Puppy trail-follow:** `TrailFollow` stays bound to the same movers and the trail stays consistent. After rollback the puppy kept following correctly over the next steps.
- **Camera:** it is a child of the player, so it leaves and re-enters the tree with the player. `follow()` and `set_map_rect()` then re-snap it. The limits were unchanged in the test.
- **Child order and index:** `old_index` is restored with `move_child`.
- **Freed nodes:** the new world is detached and freed with the player removed from it first, so the player is never freed.
- **Router state and signals:**
  - The lock is popped and the fade is cleared.
  - `_transitioning` is reset.
  - `_world` and `_scene_id` are only assigned on success.
  - `scene_changed` is not emitted on failure.
- **First-call failure:** no world remains. The player is outside the tree and the router frees it on delete.

#### Non-blocking issues
- **Rollback does not restore other GridMover actors in the old world.**
  - Detaching `old` fires `GridMover._exit_tree` → `release()` on every mover under it. Rollback only re-calls `setup()` for the player and the persistent actors (`_placement_of` / `_restore_placement`, ~L358-372).
  - Any other mover, such as a future NPC dog or NPC under `Actors`, comes back off the grid. It has no grid, its occupancy is gone, its tween is killed, and `try_step` only warns "no grid".
  - Probe: after rollback, `npc grid <null>`, `get_occupant(npc_cell)` was null, and `try_step` returned false.
  - Today only the puppy and the player exist, so nothing visible breaks. The trigger needs a post-validation setup failure, which is a content bug, and it is logged loudly via `push_error`.
  - The world and NPC lanes will add NPCs. Either snapshot and restore every `GridMover` under `old` (walk the subtree before detach), or say in the header and `lanes.md` that rollback restores only the player and the persistent actors. The header does say that already, but it never says other movers are lost.
- **`docs/workflow/lanes.md` L298 still describes the old swap and says nothing about rollback.** It says "old world freed" and does not mention the transactional behaviour or the extra false-return case. The `scene_router.gd` header and `handoff.md` do describe it.
- **Fade after rollback ends with a hard cut.** `go_to` sets the overlay alpha to 0.0 instead of fading in. This is cosmetic and only on the failure path.
- **Child order changes after rollback.** The player is re-added as the last child of the old `Actors`, so tree order differs from before. `y_sort` hides this today. Nothing in the code relies on actor order.
- **`go_to` holds the instantiated `world` across the fade-out await.** If the router is freed mid-transition, that never-added world leaks. This is a very small edge case.
- Carried over from round 2 and not re-checked in depth:
  - `UI._exit_tree` does not resume waiting callers.
  - `PlayerProfile` colour validation is looser than ContentDB.
  - The doors claim in the handoff is overstated.
  - `new_game()` clears all lock reasons.
  - `placeholder_tiles.png.import` is not committed.
  - `state.json` contains an absolute local path.

#### Coverage gaps
- A rollback with the real `PlaceholderPuppy` and trail-follow. The current rollback tests use a bare actor. The probe shows it works, but no test pins it.
- A rollback with a non-persistent GridMover actor in the old world. This would pin or document the gap above.
- Two failed transitions in a row, then a successful one. This would show that rollback leaves no stale state, such as leftover doors, the lock, or duplicate signal connections.
- A rollback where the player was standing on a step-door cell. The door should not re-fire by itself.
- A failed `go_to` while the player is mid-step, or a persistent actor mid-step. The tween is killed and the cell is the step target.
- An out-of-bounds spawn cell. The bounds branch of `_spawn_cell_walkable` is untested.
- `scenes.json` with `spawns` or `doors` of the wrong type, and a non-object spawn entry.
- A save round trip through real JSON (`to_dict`, `JSON.stringify`, `parse`, `from_dict`) to catch int to float coercion.
- A freed UI instance during an awaited `say()` or `choose()`.
- A held move key through a door transition.
- An end-to-end synthesized-key test (`_input` then `_unhandled_input`).
- `new_game()` called while a dialogue is open.

#### Verdict
SHIP

ADR conformance (0001-0004): I found no violations. There is no `class_name` use, no physics bodies, and no RNG in core. The four autoloads are enforced by a test. Content is JSON with `get_errors()`. Security: file reads are `res://` only, there is no network I/O, and the diff has no secrets.
</agent-message>

## Round 2 (2026-11-09, after T15 `b9e3d6f`, reviewed at `ba30173`)

_Review only: nothing was fixed. The owner decides fix / ship / stop._

### Codex (cross-model, `codex exec -m gpt-6-sol`)

#### Blockers
- `scripts/core/scene_router.gd:292-296, 307-335`: T15 rejects solid spawn cells before the swap and returns `false` when player setup fails. In the setup failure path, however, `_swap()` has already removed the old world and moved the player into the new one. The player has no grid, so movement cannot recover. Preserve or restore the old world and player placement on this failure.

#### Non-blocking issues
- `scenes/ui/dialogue_box.tscn:90-118`: The choice panel has no height limit or scrolling, although `UI.choose()` accepts any number of options. Longer lists can extend beyond the viewport.
- `scripts/core/ui.gd:185-193`: Removing the UI while a line or choice is awaited releases input locks but never resumes the callers; an `Interactable` can remain busy.
- `docs/features/foundation/handoff.md:6`: The file list is stale: it claims 169 added lines for the handoff itself, while the branch diff shows 177. The listed 95 files otherwise match the diff.

#### Suggested tests
- Extend the failed-setup transition test to assert that the previous world, player grid occupancy, and movement remain usable.
- Render a choice with enough options to exceed the 270 px viewport, and complete the handoff’s manual readability and camera checks.
- Test UI teardown during `await say()` and `await choose()`.

#### Verdict
NO_SHIP

#### Reasoning
The 197 headless tests pass and the boot smoke exits cleanly; the tests largely exercise behavior. T15 fixes the reported solid-spawn and false-success cases, but its remaining setup failure path still strands the player after destroying the previous world.

### Verifier subagent (Sonnet, isolated context)

_Coordinator note: its "handoff overstates puppy never lands on a door" item is stale. ba30173 already corrected the wording._

#### Blockers
- None. I re-ran everything myself:
  - The suite gives `197 passed, 0 failed`, exit 0, and zero `SCRIPT ERROR` lines.
  - The boot smoke exits 0 with zero `ERROR` lines.
  - No Godot processes are left running.
  - The Codex blocker is fixed. `go_to` (scene_router.gd:284) now runs `_spawn_in` plus `_spawn_cell_walkable` (:426-438, bounds and `is_solid`) before it takes the lock, fades, or touches any world. A bad spawn frees the new world and returns false with no state change.
  - A failed player `setup` after the swap now returns false (:295-299). It records an error, does not emit `scene_changed`, resets the fade alpha to 0, pops the lock and clears `_transitioning`.
  - The non-string `facing` crash is fixed. `_normalize_entry` (:464-501) type-checks `facing` and every door field with `_type_label`, treats bad values as empty, and every scene is still validated afterwards.
  - I found no ADR violation (0001 to 0004): GDScript only, JSON content with `get_errors()` loaders, no physics, four autoloads, no `class_name`.
  - I saw nothing risky on input, secrets or file I/O. File reads are `res://` only and there is no network.

#### Non-blocking issues
- **Post-swap setup failure is still destructive (scene_router.gd:308-335).** `_spawn_cell_walkable` ignores occupancy because the new world isn't in the tree yet. A spawn cell claimed by the world's own nodes on `_ready` (an Interactable or NPC placed on a spawn marker) therefore still passes the pre-check and fails in `setup`.
  - `go_to` returns false, but the old world is already freed, `_scene_id` points at the new scene, and the player and puppy sit in the new world unplaced.
  - Input is unlocked, so `PlayerController._process` calls `try_step` with no grid and logs a warning every frame while a key is held.
  - It is documented, and today's shipped maps are test-checked, so this is not a blocker. Before lanes add NPCs near spawns, either check occupancy after `add_child` and roll back, or add a map or registry test for "no Interactable on a spawn cell".
- **`Door.open()` (door.gd:73-77) returns true even when `go_to` will fail validation.** The return value only means "not blocked by a lock or transition".
- **`UI._exit_tree` (ui.gd:185-193)** pops the locks but never emits `line_dismissed`, `choice_closed` or `dialogue_ended`. Awaiting callers hang and `Interactable._busy` stays true. It cannot happen with the autoload, but it can with injected UI instances or lane teardown. This was raised in the prior QA and is unchanged.
- **`GameState.new_game()` (game_state.gd:51-61)** clears every lock reason without telling the UI. If a dialogue or choice is open, the box stays visible with no lock, so the player can walk, and the later `pop_input_lock` warns. Worth a sentence in lanes.md for the opening lane.
- **`PlayerProfile._read_color` (player_profile.gd:46)** accepts `#rgb`, `#rrggbbaa` and hex with no `#` (`Color.html_is_valid`). ContentDB requires `^#[0-9a-fA-F]{6}$`, so a loaded save can hold colors the content layer rejects. Unchanged from round 1.
- **The handoff overstates "puppy never lands on a door".** Only placement and leash snaps skip doors; the trail itself can cross one.
- **`assets/tiles/placeholder_tiles.png` is committed without its `.import` sidecar.** Each lane worktree will generate an untracked one. Decide who commits it (D-022 / OQ-D6).
- **`docs/features/foundation/state.json` commits an absolute local path.**
- **The choice panel has no height cap or scroll** for more than about 4 options (Codex round 1). The owner's manual play checklist is still outstanding (DEV_STATUS).
- **A router freed mid-`go_to`** (during the fade await) leaks the instantiated but unattached `world`. Test-only in practice.

#### Coverage gaps
- A spawn cell claimed by a node in the new world's own `_ready`, such as an Interactable on a spawn marker. This would drive the post-swap failure path with real content, not the `RefusingPlayer` double. It would also pin the "player left unplaced" state, and whether the persistent puppy ends up consistent.
- An out-of-bounds spawn cell. The bounds branch of `_spawn_cell_walkable` has no test. Only the solid branch does.
- A spawn registered but marked in the map with multiple cells (`cells[0]` is silently used).
- A `scenes.json` with `spawns` or `doors` of the wrong type (a string where an object or array belongs) and a non-object spawn entry. The new fixture covers only string-field types.
- A save round trip through real JSON (`to_dict`, `JSON.stringify`, `parse`, `from_dict`), to catch int to float coercion in flags and encounters.
- A freed UI instance during an awaited `say` or `choose`.
- A held move key through a door transition, and the trail crossing a door cell.
- An end-to-end synthesized-key test (`_input` then `_unhandled_input`) for bowl open, advance, close, door. `test_main_boot` calls `try_move` and `try_interact` directly.
- `new_game()` called while a dialogue or choice is open.

#### Verdict
SHIP

## Round 1 (2026-11-06, reviewed at `78ebfd0`)

_2026-11-06 · Two independent reviews of `feat/foundation` (merge-base..HEAD at `78ebfd0`). Review only: nothing was fixed. The owner decides fix / ship / stop._

### Codex (cross-model, `codex exec -m gpt-6-sol`)

#### Blockers
- [SceneRouter.go_to](../../../scripts/core/scene_router.gd:261) accepts a spawn marker without checking whether its cell is walkable. After the old world is removed, [player setup can fail](../../../scripts/core/scene_router.gd:309), yet `go_to()` returns success and leaves the player unplaced. I reproduced this by making the start spawn solid in a temporary checkout: Godot logged “player setup failed” but exited 0. Validate the cell before swapping worlds and return failure.

#### Non-blocking issues
- The [handoff’s file list](../../../docs/features/foundation/handoff.md:6) omits the handoff itself: it claims 88 changed files; the actual diff has 89.
- The [choice panel](../../../scenes/ui/dialogue_box.tscn:90) has no height limit or scrolling, although `UI.choose()` accepts more than four options. A long list may extend above the viewport.

#### Suggested tests
- Add a transition test with a solid spawn that asserts the current world and player placement remain intact.
- Complete the handoff’s manual play checklist, especially dialogue readability, choice layout, camera edges, and fades; headless tests cannot verify rendering.

#### Verdict
NO_SHIP

#### Reasoning
The 194 headless tests pass in both the working tree and a fresh checkout, and the boot smoke passes; the tests cover substantial gameplay behavior. The unchecked spawn can break the shared scene transition contract and leave future map changes in an unplayable state.

### Verifier subagent (same-model, isolated context)

#### Blockers
- None found. I ran the suite myself and got `194 passed, 0 failed`, exit 0. The boot smoke (`--quit-after 300`) ran with no ERROR lines. No Godot processes were left running.

#### Non-blocking issues
- **scripts/core/scene_router.gd:438 breaks ADR-0003 and the CLAUDE.md "loaders never crash or half-apply" rule (D-027).** The line is `String(spawn.get("facing", ""))`. I ran a scratch probe in Godot 4.7.2: when `facing` is not a string (number, bool or null), it throws `SCRIPT ERROR: Invalid call. Nonexistent 'String' constructor.` That aborts `load_registry()` partway through. At that point `_registry_loaded` is already true, the registry is only partly filled, and `_validate_scene` never runs. Shipped data is fine. But `data/scenes.json` is a file the world lane will edit, so fix it before lanes start: use `str()`, or type-check the way the door fields do at :451.
- **scene_router.gd:309-310: a failed player `setup` doesn't stop the transition.** It logs `push_error`, but `go_to` still fades in and returns true, and the player is left off the grid with no way to move. Separately, `_spawn_in` (:395-401) and `_validate_scene` never check that a spawn cell is walkable. Today only the map tests enforce that, and only for the two shipped maps.
- **scripts/core/ui.gd:185-193: `_exit_tree` pops the locks but never resumes waiting callers.**
  - It doesn't emit `line_dismissed` or `choice_closed`, so any `await say()` or `await choose()` hangs forever.
  - It doesn't emit `dialogue_ended`.
  - `Interactable._busy` (scripts/core/interactable.gd:95-100) stays true for good.
  - This can't happen with the autoload in normal play. It can with injected UI instances and with future lane teardown.
- **scripts/core/player_profile.gd:46: color validation doesn't match ContentDB.** It uses `Color.html_is_valid`, which accepts `#rgb`, `#rrggbbaa` and hex without `#`. ContentDB enforces `^#[0-9a-fA-F]{6}$`. A loaded save can therefore hold colors the content layer would reject.
- **The handoff says the puppy "never lands on a door", which is overstated.** Only placement and leash snaps skip doors (`excluded_cells`, trail_follow.gd:27-28, 50). The trail itself can cross a door cell, for example after the player finishes a step onto a step door under a lock and then steps off. It's harmless because the swap lets the player pass, but the docs should say what actually happens.
- **game_state.gd:51-61: `new_game()` clears every lock reason.** If a dialogue or choice is open at that moment, the UI's later `pop_input_lock` warns. This is known (D-018). It's worth a sentence in lanes.md for the opening lane, which will call `new_game` from menus.
- **assets/tiles/placeholder_tiles.png is committed without its `.import` sidecar.** The first editor open in each lane worktree will create an untracked `placeholder_tiles.png.import`. Decide whether lanes commit it (D-022 / OQ-D6), or every lane will make its own call.
- **Housekeeping:**
  - `docs/features/foundation/qa.md` is untracked in the worktree. Commit it or remove it before shipping.
  - `docs/features/foundation/state.json:5` commits an absolute local path (`/Users/ray/...`). This is a nit.
- **The owner hasn't run the manual play checklist yet** (`docs/DEV_STATUS.md`). It covers walking feel, the puppy gap and swap look, 10 px / 8 px text readability, the fade, and scroll and clamp. Leaving feel to a manual check is intentional (design §4), but QA has to do it.

I checked conformance against ADR-0001 to 0004 and found no other violations:
- GDScript only, Compatibility renderer.
- No `class_name`, no physics bodies, no RNG in core.
- Exactly four autoloads, enforced by a test.
- Content is JSON with `get_errors()` loaders.

Security: there's no network I/O, file reads are `res://` only, and the diff has no secrets.

#### Coverage gaps
- A registry with non-string `facing` or door fields. This test would have caught the crash above.
- A spawn marker on a solid or occupied cell. What `go_to` returns, and whether the old world stays in place.
- A UI instance freed while `say()` or `choose()` is being awaited: whether awaiters resolve, the Interactable busy flag resets and `dialogue_ended` fires.
- A save round trip through real JSON: `to_dict()` → `JSON.stringify` → `parse` → `from_dict()`. That would surface int→float coercion in flags and encounters, and non-JSON values in `npcs`. Save is the stated hook (A-004), but the tests only round-trip in-memory dictionaries.
- The trail crossing a door cell, then the player swapping onto that door and the door firing.
- The sequential `await say(q); await choose(opts)` pattern, where the same E press dismisses the line and the choice opens on that frame. Current tests cover the concurrent question+choice case.
- Holding a move key through a door transition: the steps should stop under the `scene_transition` lock and resume cleanly on arrival, with no step on the first frame onto a cell next to the door.
- `test_main_boot.gd`'s walkthrough calls `try_move` and `try_interact` directly. Real key-event routing (`_input` → `_unhandled_input`) is only tested piecemeal in test_ui_queue and test_interactable. No end-to-end synthesized-key test covers bowl open, advance, close, door.

#### Verdict
SHIP

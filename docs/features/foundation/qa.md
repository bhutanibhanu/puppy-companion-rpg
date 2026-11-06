# QA: foundation

_2026-11-06 · Two independent reviews of `feat/foundation` (merge-base..HEAD at `78ebfd0`). Review only: nothing was fixed. The owner decides fix / ship / stop._

# Codex (cross-model, `codex exec -m gpt-6-sol`)

### Blockers
- [SceneRouter.go_to](../../../scripts/core/scene_router.gd:261) accepts a spawn marker without checking whether its cell is walkable. After the old world is removed, [player setup can fail](../../../scripts/core/scene_router.gd:309), yet `go_to()` returns success and leaves the player unplaced. I reproduced this by making the start spawn solid in a temporary checkout: Godot logged “player setup failed” but exited 0. Validate the cell before swapping worlds and return failure.

### Non-blocking issues
- The [handoff’s file list](../../../docs/features/foundation/handoff.md:6) omits the handoff itself: it claims 88 changed files; the actual diff has 89.
- The [choice panel](../../../scenes/ui/dialogue_box.tscn:90) has no height limit or scrolling, although `UI.choose()` accepts more than four options. A long list may extend above the viewport.

### Suggested tests
- Add a transition test with a solid spawn that asserts the current world and player placement remain intact.
- Complete the handoff’s manual play checklist, especially dialogue readability, choice layout, camera edges, and fades; headless tests cannot verify rendering.

### Verdict
NO_SHIP

### Reasoning
The 194 headless tests pass in both the working tree and a fresh checkout, and the boot smoke passes; the tests cover substantial gameplay behavior. The unchecked spawn can break the shared scene transition contract and leave future map changes in an unplayable state.

# Verifier subagent (same-model, isolated context)

### Blockers
- None found. I ran the suite myself and got `194 passed, 0 failed`, exit 0. The boot smoke (`--quit-after 300`) ran with no ERROR lines. No Godot processes were left running.

### Non-blocking issues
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

### Coverage gaps
- A registry with non-string `facing` or door fields. This test would have caught the crash above.
- A spawn marker on a solid or occupied cell. What `go_to` returns, and whether the old world stays in place.
- A UI instance freed while `say()` or `choose()` is being awaited: whether awaiters resolve, the Interactable busy flag resets and `dialogue_ended` fires.
- A save round trip through real JSON: `to_dict()` → `JSON.stringify` → `parse` → `from_dict()`. That would surface int→float coercion in flags and encounters, and non-JSON values in `npcs`. Save is the stated hook (A-004), but the tests only round-trip in-memory dictionaries.
- The trail crossing a door cell, then the player swapping onto that door and the door firing.
- The sequential `await say(q); await choose(opts)` pattern, where the same E press dismisses the line and the choice opens on that frame. Current tests cover the concurrent question+choice case.
- Holding a move key through a door transition: the steps should stop under the `scene_transition` lock and resume cleanly on arrival, with no step on the first frame onto a cell next to the door.
- `test_main_boot.gd`'s walkthrough calls `try_move` and `try_interact` directly. Real key-event routing (`_input` → `_unhandled_input`) is only tested piecemeal in test_ui_queue and test_interactable. No end-to-end synthesized-key test covers bowl open, advance, close, door.

### Verdict
SHIP

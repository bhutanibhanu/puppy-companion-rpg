# Progress: puppy-m2

_Plan generated 2026-12-03 from design.md (as amended at checkpoint 1) · 19 tasks · milestone mode_
_Status: **awaiting owner approval (checkpoint 2).** After approval the build runs uninterrupted
(CLAUDE.md "Milestone mode"): one commit per task after the coordinator reruns the suite (plus the
boot smoke when scenes or boot code change), then Verify + QA, then `/ship`._

Plan alignment: mvp-plan @ c22f169 · serves AC-2, AC-9 · beats 1, 2, 4 · pending: none for this lane (PD-4 = Option A,
answered at checkpoint 1. The planning chat records it in a new spec and updates mvp-plan §0.)

## Task list

- [x] T1 (1fac89a) — Baseline, `needs.json` and the `NeedsData` loader
- [x] T2 (0d39afb) — `PuppyNeeds`: the pure rules
- [x] T3 (774576e) — `BehaviorData`: `happy` / `sleepy` emotes, new describe keys, kneel texts
- [x] T4 (b0c42c3) — Brain: `stressed` / `tired` conditions and the `lie_down` activity
- [x] T5 (8e69025) — Controller: injectables and the encounter probe (suspension plumbing)
- [x] T6 (0c8aef6) — Controller: needs conditions, poses, `PoseCue` (published art interface)
- [x] T7 (1ca5ebf) — Controller: walking Energy drain
- [x] T8 (b04c061) — Controller: explicit hold ownership
- [x] T9 (42ac8c5) — Controller: kneel to reassure, with cooldown feedback
- [x] T10 (2a2f071) — Controller: discovery plan and the watch reaction
- [x] T11 (316a1ed) — Controller: the investigation sequence, reward and every interruption
- [x] T12 (c653f60) — Controller: recognition scan
- [x] T13 (faf8879) — Controller: `play_homecoming`, the bed cell and `get_rest_toward`
- [x] T14 (15f51ec) — `Leash` helper (Option A)
- [x] T15 (e2eedd6) — `LeashLine`: the outdoor line
- [x] T16 (db83287) — Encounter suspension coverage with the real director
- [x] T17 (82f4edb) — Integration with the real `Main`: boot smoke and a movie-mode capture
- [x] T18 (7ebbd31) — Sync docs: DECISIONS, OPEN_QUESTIONS, lane notes, technical-design, `lanes.md` §10 rows
- [x] T19 (this-commit) — DEV_STATUS and final verification (suite, boot smoke, ownership check)

- [x] F1 (QA round 1) — end a `lie_down` in progress when the encounter starts
- [x] F2 (QA round 1) — release the lane's own hold on detach and tree exit

Legend: `[ ]` todo · `[>]` in progress · `[x]` done (short sha) · `[!]` blocked

## Plan-level notes (read before approving)

1. **The suite is already close to its alarm.** Measured today in this worktree: **1293 passed, 0 failed, 110 s wall time against
   the 120 s `alarm`** (boot smoke: exit 0, zero `ERROR` lines). This lane adds about 150 tests. They are built to be cheap
   (pure rules, `auto_tick = false` plus `tick(dt)`, no real-time waits, small fixtures), and I'll record the wall time after
   every task. **If a full run gets within 10 s of the alarm or exits 142, I stop and ask** (CLAUDE.md "Stop and ask": a tool
   limit, not something I'll work around by touching the harness or raising the alarm). Per-task checks use the filtered form
   (`-- test_dog_` and so on), and the full suite runs before each commit as the rules require.
2. **No `scripts/core/`, `main.gd`, `project.godot`, dialogue, world, npc or encounter path is touched.** T19 proves it with
   `git diff --stat main...feat/puppy-m2`. The cross-lane edits are documentation only: `docs/lanes/art.md` and
   `docs/lanes/world.md` requests (already published in the design commit), and T18's additive `lanes.md` §10 rows (the same
   precedent as npc-m2 T16, listed in the PR).
3. **No `.tscn` is edited.** Every new node (`PoseCue`, `LeashLine`) is built in code, so art-pass-1b's `Visual` and hidden `Body`
   merge without conflict. `dog_controller.gd` is the one shared file both lanes may touch. art-pass-1b currently plans no
   script edit there (its design §5.2: "no puppy code needs a new call"). T5 and T8 are the large edits, so I re-check
   `origin/main` and the art worktree's `dog_controller.gd` before each of them (phase-boundary rule) and rebase if needed.
4. **Order is dependency order.** T1–T4 are pure and data. T5–T9 build the controller in layers, T10–T13 add the behaviors on top of
   T8's hold ownership, T14–T15 are the leash (independent of T5–T13, placed late so the outing behaviors land first), T16–T17 prove
   the seams, T18–T19 close out. The leash tasks T14 and T15 may move earlier if a task blocks.
5. **C1 to C4 are tests, not intentions.** Encounter suspension is T5 (plumbing), T7, T9, T10, T11, T12 and T13 (one guard and one
   test each) and T16 (the real director with the puppy unheld). Hold ownership is T8, with the interruption table in T11. The
   reward-after-completion rule is T11. The cooldown feedback is T9.
6. **Cut order if time slips (PD-2):** recognition (T12) first, then the kneel (T9). Both are isolated (one method, one data section).
   T5, T8, T11, T14 and T16 are never cut: they carry the owner's corrections.
7. **Tests follow project conventions:** `tests/puppy/test_*.gd` extending `res://tests/test_case.gd`, strict `assert_eq`, fresh
   `SceneRouter` / `UI` instances injected (never the autoloads' state), `GameState` restored after each test
   (`new_game()` + `from_dict(saved)`), no unbudgeted awaits. Every `push_error` a test provokes is expected output.
8. **Spec 08 and 06 guardrails:** no stat or temperament UI, no temperament draw, starting stats untouched, nothing shows a number.
   T19's ownership check includes `git diff main...feat/puppy-m2 -- data/balance/puppy.json` (must be empty) and a grep that no
   scene or UI script mentions a stat.
9. **Stop conditions** that would pause the lane (CLAUDE.md): a task is ambiguous or blocked, tests red after 2 fix attempts, a change
   outside this plan (another lane's paths, a `scripts/core/` edit), a gameplay decision reserved for the design team, the gitleaks
   hook, a tool failure.

## Tasks

### T1 — Baseline, `needs.json` and the `NeedsData` loader
- **Goal:** Record the baseline and add the one provisional data file with a loader that never crashes or half-applies.
- **Depends on:** none
- **Files (expected):** `data/puppy/needs.json` (new), `scripts/puppy/needs_data.gd` (new) and its `.uid`, `tests/puppy/test_needs_data.gd` (new)
- **Acceptance:**
  - The worktree baseline (suite count, wall time, boot smoke) is written in the commit message and matches the numbers in plan note 1.
  - `needs.json` carries every key in design §4.1 with the provisional values, marked `_provisional` with a note, and `_`-prefixed comment keys allowed anywhere.
  - `NeedsData.load_default()`, `load_file(path)`, `from_data(dict, source)` and `get_errors()` follow D-027: WHEN a file is missing, is not JSON, or its root is not an object, the system SHALL `push_error` naming the file, record it in `get_errors()` and return built-in defaults identical to the shipped values.
  - WHEN one key is missing, has the wrong type, or is out of range (a threshold outside 0..100, `stress_clear` above `stress_high`, `energy_clear` below `energy_low`, a non-positive cooldown, a non-snake_case temperament key), only that key SHALL fall back to its default, with an error naming the file and the dotted key. The other keys SHALL still load.
  - Unknown keys SHALL be reported and ignored. Accessors SHALL return copies of plain values.
  - `const Self := preload(...)`, no `class_name` (D-017). The header comment is the full contract.
- **Tests:** shipped file loads with zero errors and equals the defaults, each bad-file case, each out-of-range key alone, two bad keys at once, the hysteresis ordering rules, unknown key, copy independence.
- **Status:** done (1fac89a)

### T2 — `PuppyNeeds`: the pure rules
- **Goal:** Every decision in the design as a static, deterministic function over plain values and `NeedsData`.
- **Depends on:** T1
- **Files (expected):** `scripts/puppy/puppy_needs.gd` (new) and its `.uid`, `tests/puppy/test_puppy_needs.gd` (new)
- **Acceptance:**
  - `update_levels(prev, stress, energy, data) -> {stressed, tired}`: `stressed` turns on at `stress >= stress_high` and off at `stress <= stress_clear`, `tired` turns on at `energy <= energy_low` and off at `energy >= energy_clear`. A value strictly between holds the previous level. No flicker at the lines.
  - `walk_cost(scene_id, data) -> float`: `walk_cost_per_step` for a scene in `outdoor_scenes`, else 0.
  - `discovery_plan(confidence, stressed, temperament_id, data) -> {go: bool, watch_s: float, watch_emote, go_emote, hop: bool}`: `go` is true exactly when `confidence >= go_confidence_min` and not `stressed`, **the same for every temperament**. Temperament changes only `watch_s`, the emotes and `hop`. An unknown or empty temperament uses the curious style with a warning.
  - `kneel_relief(bond, data) -> float`: `stress_relief * (1 + bond/100 * bond_scale)`. Bond 50 gives 12, Bond 0 gives 8.
  - `recognition(level, data) -> String` returns `happy` for `comfortable`, `curious` for `met`, `""` otherwise. **No other row** (scope, design §4.6).
  - `homecoming(stress, energy, temperament_id, data) -> {pose, place, emote}` in the design §4.7 order, using the plain thresholds (no hysteresis). Stress at or above `stress_high` wins over low Energy, and low Energy wins over temperament.
  - No function reads `GameState`, a node or a random source.
- **Tests:** hysteresis both ways and on each line, walk cost indoors and outdoors and for an unknown scene, discovery plan for each temperament on both sides of the Confidence and stress lines (proving `go` does not depend on temperament), kneel relief at Bond 0, 50, 100, recognition rows, homecoming rows including the tie (stress and low energy) and every temperament in row 3, boundary values (49/50, 30/31), unknown temperament.
- **Status:** done (0d39afb)

### T3 — `BehaviorData`: `happy` / `sleepy` emotes, new describe keys, kneel texts
- **Goal:** Publish the two new emote kinds and the new observation lines through the existing, validated loader.
- **Depends on:** T1
- **Files (expected):** `scripts/puppy/behavior_data.gd`, `data/puppy/behavior.json`, `tests/puppy/test_behavior_data.gd`, `tests/puppy/test_puppy_brain.gd` (only if an existing count assertion needs the new kinds)
- **Acceptance:**
  - `EMOTE_KINDS` is `curious, excited, uneasy, happy, sleepy`. `emotes.happy` is `<3` and `emotes.sleepy` is `z` (graybox texts, flagged for the Monogram glyph check).
  - `DESCRIBE_KEYS` gains `idle_lie_down`, `react_happy`, `react_sleepy`, `pose_lie_down`, `pose_sit`, each a non-empty observation with `{name}` and no number, rating or safety label (spec 02 §7).
  - A new `kneel` section: `text` per temperament (curious, cautious, playful, plus a `default`) and `cooling` per temperament plus a `default`, each non-empty and containing `{name}`. Validated like the rest: a bad value falls back to its built-in default with a named error, others still load.
  - Existing keys, defaults and the shipped values for the three old emotes are unchanged. WHEN `react("happy")` or `react("sleepy")` is called on a brain, it SHALL be accepted, and an unknown kind SHALL still warn and change nothing.
  - **Published to art:** the interface text in `docs/lanes/puppy.md` and `art.md` already matches (this task adds a note to both only if a name changed).
- **As built (note):** `EMOTE_KINDS` / `is_emote_kind()` stay the original three because the encounter lane validates cue emotes through them (its test uses "happy" as an unknown kind). The dog's five kinds are `DOG_EMOTE_KINDS` / `is_dog_emote_kind()`. Published docs in `puppy.md` / `art.md` say "EMOTE_KINDS gains happy and sleepy": correct that wording in T18 (art reads `brain.get_emote_kind()`, so nothing breaks).
- **Tests:** shipped file has zero errors, the five kinds, each new describe key, the kneel section (valid, missing, empty, wrong type), the old kinds unchanged, flavor validation still accepts only the old three reaction emotes (a temperament's `reaction_emote` is unchanged by this task).
- **Status:** done (774576e)

### T4 — Brain: `stressed` / `tired` conditions and the `lie_down` activity
- **Goal:** The pure brain shows the two needs in IDLE only, deterministically.
- **Depends on:** T2, T3
- **Files (expected):** `scripts/puppy/puppy_brain.gd`, `tests/puppy/test_brain_conditions.gd` (new)
- **Acceptance:**
  - `set_conditions(stressed: bool, tired: bool)` stores the two flags, changes no state by itself and emits no action.
  - WHEN `stressed` is on in IDLE, the next idle action SHALL be `face_leader` (stay close) whatever the flavor's idle action, and the idle emote SHALL be `uneasy`. WHEN it is turned off, the temperament's own action and emote SHALL return from the next cycle.
  - WHEN `tired` is on in IDLE and no sniff is mid-flight, after `lie_down_after_s` of idle time the brain SHALL emit exactly one `{"type": "lie_down"}`, set the activity `lie_down`, show a `sleepy` idle emote for `react_s`, and emit no further idle action while tired. A pending `sniff_back` SHALL finish first.
  - `describe_key()` is `idle_lie_down` while the activity runs. Leaving IDLE (the leader moves) SHALL end it (the existing disturbance rule) so the next IDLE starts a fresh stretch.
  - A rested puppy (`tired` false) SHALL never emit `lie_down`. When both flags are on, `lie_down` wins (it is the stronger need) and stay-close is moot while lying.
  - HELD ignores both flags: no action, no state change. A running REACT overlay pauses the lie-down countdown like every other idle timer.
  - The brain stays a pure `RefCounted` (no node, no RNG, no `GameState`). Existing brain behavior with both flags false is byte-identical (the existing `test_puppy_brain.gd` passes unchanged).
- **Tests:** each temperament under `stressed` (action and emote), clearing it, `tired` before and after the delay (just under, exactly at, over), sniff finishing first, REACT pausing the countdown, HELD, leader move standing it up, both flags, flags off equals the old behavior, determinism (same ticks, same actions).
- **Status:** done (b0c42c3)

### T5 — Controller: injectables and the encounter probe (suspension plumbing)
- **Goal:** Make the controller testable and give it the one question every new behavior asks first: is the encounter active?
- **Depends on:** T2
- **Files (expected):** `scripts/puppy/dog_controller.gd`, `tests/puppy/test_dog_encounter_probe.gd` (new)
- **Acceptance:**
  - New injectables, all default-null/empty: `ui` (falls back to the `UI` autoload), `state` (`PuppyState`, falls back to `GameState.puppy`), `memory` (`NpcMemory`, built lazily on first use from `GameState`), `encounter_probe` (`Callable`).
  - `_encounter_active() -> bool`: WHEN `encounter_probe` is valid it SHALL return its result. Otherwise it SHALL walk the dog's ancestors for the first node with a `get_encounter_director` method, call it, and return `director.is_active()`. With no tree, no ancestor, no director, or a freed director it SHALL return false. A found director SHALL be cached only while valid.
  - It SHALL read **only** the published `Main.get_encounter_director()` and `EncounterDirector.is_active()`. No encounter script is preloaded or edited.
  - `_new_behavior_allowed() -> bool` is true only for the player's own puppy (not `npc_mode`), not suspended, and is the single guard the later tasks call. NPC dogs SHALL get false.
  - Nothing else changes: the existing puppy tests pass unchanged.
- **Tests:** probe true/false, probe wins over an ancestor, ancestor found through a fake `Main` node with `get_encounter_director`, no director, a freed director, caching, NPC dog false, the real `Main` returns its director (a small case, the full flow is T16), defaults when nothing is injected.
- **Status:** done (8e69025)

### T6 — Controller: needs conditions, poses, `PoseCue` (published art interface)
- **Goal:** The needs show on the puppy, and `get_pose()` / `pose_changed` / `PoseCue` match what was published to art.
- **Depends on:** T4, T5
- **Files (expected):** `scripts/puppy/dog_controller.gd`, `tests/puppy/test_dog_poses.gd` (new)
- **Acceptance:**
  - Each tick (player's puppy only, `_new_behavior_allowed()`), the controller feeds `PuppyNeeds.update_levels` from `state` and calls `brain.set_conditions`. **While the encounter is active it passes `false, false`** and the previous levels are reset, so nothing carries over.
  - The brain's `lie_down` action sets the pose. `DogController.POSES = ["stand", "sit", "lie_down"]`. `get_pose()` is `lie_down` while the idle activity runs, else `stand`. (`sit` arrives with T13.)
  - `signal pose_changed(pose: String)` fires once per real change and never for a repeat. It fires after `get_pose()` already returns the new value.
  - `PoseCue` is a code-built `ColorRect` child named `PoseCue`, covering the lower half of the body, created in `_ready`, **visible only while `get_pose() != "stand"` and `pose_cue_enabled`**. WHEN `pose_cue_enabled` is false it SHALL never be shown and never re-shown, even on a pose change. `Body`'s position, size and color are never touched by it.
  - Occupancy: a pose changes no grid cell and no `GridMover` state.
  - `describe()` returns the new `idle_lie_down` text while lying.
  - The exported name `pose_cue_enabled` (default true) matches `docs/lanes/puppy.md` and `art.md` exactly.
- **Tests:** stress crossing 50 and clearing at 40 changes the idle action and emote, tired puppy lies down after the delay and gets up when the player steps, `pose_changed` once per change, `PoseCue` visibility for each pose and with the switch off, `Body` unchanged, no grid change, NPC dog does none of this, encounter active forces the conditions off.
- **Status:** done (0c8aef6)

### T7 — Controller: walking Energy drain
- **Goal:** Energy falls on the outdoor walk, charged once per step, never during an encounter.
- **Depends on:** T5
- **Files (expected):** `scripts/puppy/dog_controller.gd`, `tests/puppy/test_dog_needs.gd` (new)
- **Acceptance:**
  - The dog connects `Events.player_moved` while in the tree and disconnects on exit (like `scene_changed`).
  - WHEN `player_moved` fires and **all** hold: the puppy is the player's (not `npc_mode`), attached to a router, placed, **not held**, **the encounter is not active**, and the router's `get_current_scene_id()` is in `outdoor_scenes`, the system SHALL apply `energy -= walk_cost_per_step` once through `state.apply`.
  - Otherwise nothing is applied: indoors, unattached, held, an NPC dog, or **during an active encounter with the puppy unheld** (the case the owner called out).
  - Two signals in a row charge two steps. A repeated identical cell does not matter. A swap step charges once per `player_moved`.
  - Energy clamps at its minimum through `PuppyState` (no negative, no error). Nothing is queued, so energy is **not** back-charged after the encounter.
  - No stat other than Energy changes. Nothing shows a number.
- **Tests:** an outdoor run of N steps equals N times the cost, indoor run is 0, held is 0, NPC dog 0, unattached 0, encounter active (probe) is 0 and resuming charges only the new steps, clamp at the floor, the signal is disconnected after leaving the tree, `GameState` restored.
- **Status:** done (1ca5ebf)

### T8 — Controller: explicit hold ownership
- **Goal:** One owner for every hold, so a sequence can only release what it holds.
- **Depends on:** T5
- **Files (expected):** `scripts/puppy/dog_controller.gd`, `tests/puppy/test_dog_hold_ownership.gd` (new)
- **Acceptance:**
  - New `_hold_owner` (`""`, `"discovery"`, `"homecoming"`, `"external"`) and a monotonically increasing `_seq_id`. Internal helpers `_hold_for(owner) -> bool` and `_release_own(owner) -> bool`.
  - The public `hold()` stays as published (a repeated `hold()` is a no-op that keeps the held action), **except**: WHEN an internal owner holds the puppy, `hold()` SHALL transfer ownership to `external`, bump `_seq_id` (cancelling the internal sequence's pending steps and timers), reset the held action to `hold`, and keep the hold. It SHALL emit no extra `behavior_changed`.
  - `_release_own(owner)` SHALL release **only if** the current owner equals `owner`, and otherwise do nothing and return false. It is the only call internal sequences use to release.
  - The public `release()` SHALL work as today (HELD only) and also clear the owner and bump `_seq_id`.
  - `setup_follow` / `follow_player` / `attach_to_player` (`_end_hold`), `detach_from_player()`, `_exit_tree` and a scene change SHALL clear the owner and bump `_seq_id`. The scene-change path for an **external** hold stays exactly as puppy-m1 built it (the puppy stays HELD in the new world).
  - Every pre-existing hold, release, approach, retreat and release-path test passes unchanged (`test_dog_hooks.gd`, `test_dog_release_path.gd`).
- **Tests:** transfer from each internal owner, `_release_own` with the wrong owner is a no-op, release by an external caller, a stale `_seq_id` step does nothing, re-bind clears, scene change with an external hold keeps HELD, repeated `hold()` unchanged.
- **Status:** done (b04c061)

### T9 — Controller: kneel to reassure, with cooldown feedback
- **Goal:** E within 2 cells lowers Stress once per cooldown, never beats another interaction, and never looks broken.
- **Depends on:** T2, T3, T5
- **Files (expected):** `scripts/puppy/dog_controller.gd`, `tests/puppy/test_dog_kneel.gd` (new)
- **Acceptance:**
  - The dog reads `interact` in `_unhandled_input`. It acts only on a non-echo, unhandled press, with input unlocked, the leader's mover idle, the puppy placed, following and not held, `_new_behavior_allowed()`, and the dog within `range_cells` (Manhattan, 2) of the player.
  - **Priority:** WHEN `Interactable.find_at(world_of(player), player_cell + player_facing)` returns anything (a prop, an NPC, an interact-trigger door), the kneel SHALL do nothing and SHALL NOT mark the event handled. Verified in both input orders.
  - **Gate:** WHEN `day1.met_puppy` is not true the press SHALL be silent (no stat, no text, no cooldown).
  - **Effect:** `state.apply({"stress": -kneel_relief(bond)})` only. **Bond and every other stat are unchanged.** The puppy turns to the player, shows `happy`, and `ui.toast` shows the temperament's `kneel.text`. The cooldown starts at once (`cooldown_s`), advances only through `tick(dt)`, and `get_kneel_cooldown()` reports the seconds left (0 when ready). At Stress 0 the puppy still reacts and the cooldown still starts, with no stat change.
  - **Cooldown feedback (owner correction C4):** WHEN E is pressed in range while cooling down, the system SHALL change **no stat**, **no Bond**, and SHALL NOT extend or restart the cooldown. It SHALL turn the puppy to the player and show the temperament's `kneel.cooling` line (a non-numeric sentence) through `ui.toast`, **at most once per `feedback_every_s` (4 s)**. Presses inside that window are silent. The line contains no digit.
  - During an active encounter the press is entirely silent (no feedback, no cooldown spent).
  - `kneel() -> bool` is the same entry point driven by E and public for tests: true only when a relief was applied.
- **Tests:** relief at Bond 0, 50, 100, stat snapshot proving only Stress moved, cooldown from `tick`, feedback shown once then rate-limited then shown again after 4 s, **a recorded stat snapshot before and after the feedback proving no change**, no digit in any shown text, cooldown not extended by presses, a prop, an NPC and an interact door in front each win and leave the event unhandled, locked input, echo, already-handled, out of range (3 cells), gate before and after `day1.met_puppy`, held puppy, NPC dog, encounter active, Stress 0.
- **Status:** done (42ac8c5)

### T10 — Controller: discovery plan and the watch reaction
- **Goal:** React to a discovery in the temperament's style. This task never moves the puppy and never awards anything.
- **Depends on:** T2, T5, T8
- **Files (expected):** `scripts/puppy/dog_controller.gd`, `tests/puppy/test_dog_discovery.gd` (new, grows in T11)
- **Acceptance:**
  - **One reaction path** (agreed with world-m2): the dog's existing `Events.interaction_requested` listener. There is no public `react_to_discovery` and no new `Events` signal. Internally the listener calls a private `_react_to_discovery(target)`, which tests reach by emitting `Events.interaction_requested(target)` on an injected-state dog. A target is a discovery only when it is a valid node in the group `discovery` with a non-empty `interaction_id` and a first cell (`target_cells`). Anything else is ignored (a warning for a discovery with no id or no cell), and the existing notice reaction still runs for non-discovery targets exactly as before.
  - It acts only when: `_new_behavior_allowed()`, the puppy is placed and following (not held), no sequence is running, and the first cell is within `follow.leash_max` of the dog. Otherwise it returns false and changes nothing.
  - It reads `PuppyNeeds.discovery_plan` from the live Confidence, stressed level and temperament. The dog turns toward the discovery and shows the plan's emote: curious `?`, playful `!` with a hop, cautious `...`. **Watch-only (`go` false)** ends here: no stat, no flag, no hold.
  - When `go` is true this task only starts the plan (T11 runs it). Until T11 lands, `go` shows the watch reaction, so the task is complete and green on its own.
  - The temperament styles differ visibly in emote and timing (AC-2), and `go` is identical across temperaments for equal stats.
- **Tests:** each temperament's turn and emote, a non-discovery target keeps the notice path, a discovery with no id, no cell, out of leash, held puppy, NPC dog, encounter active, a second call while a reaction runs, stressed puppy watches only, low Confidence watches only, equal stats give the same `go` for all three temperaments.
- **Status:** done (2a2f071)

### T11 — Controller: the investigation sequence, reward and every interruption
- **Goal:** When the plan says go, walk out, sniff, return, and award once only after a completed investigation, with every interruption handled.
- **Depends on:** T8, T10
- **Files (expected):** `scripts/puppy/dog_controller.gd`, `tests/puppy/test_dog_discovery.gd`
- **Acceptance:**
  - The sequence takes the hold through `_hold_for("discovery")`, waits the style delay, calls `approach(cell)` for **one** step onto a free cell within 2 of the player (`PuppyBrain.choose_sniff_cell` rules, so it can always walk back), sniffs for `sniff_s`, retreats to the rest cell, then `_release_own("discovery")`. Every scheduled step checks `_seq_id`.
  - **Reward:** at the end of the sniff, **in one synchronous block, only if the sequence is still live**, it writes `GameState.flags["puppy.discovered.<interaction_id>"] = true` and applies `confidence +confidence_gain` once. The flag is written **only here**. A repeat of an already flagged id plays the reaction and awards nothing. The player can retry a discovery whose attempt did not complete.
  - **No reward and no flag** for: a blocked first step (no free cell, step refused), `max_total_s` exceeded, a cancel before the sniff finished, a foreign `hold()`, a foreign `release()`, a re-bind, a scene change, the player leaving the leash, the encounter becoming active, the dog freed or leaving the tree.
  - **Ownership (owner correction C2):** WHEN another system calls `hold()` mid-sequence, the sequence SHALL stop, the hold SHALL be kept, and **nothing later SHALL release it**. WHEN another system calls `release()`, the puppy is released as asked and nothing later touches it. WHEN a **scene change** or the **encounter** interrupts, the sequence SHALL release **its own** hold first, so nothing stays HELD into the new world or the encounter.
  - **Failed movement:** a blocked or refused step ends the attempt as blocked: release, a short `curious` shrug, no error output.
  - A second E on a discovery while one sequence runs is ignored.
  - All timers and tweens are bound to the dog and die with it (`_exit_tree`). No `await` outlives the node.
- **Tests:** a full run for each temperament (the reward lands once at the sniff's end, flag and Confidence both, nothing before), the repeat, the blocked first step (nothing written, retry works), timeout, **every row of the design §4.4 interruption table** each asserting: the hold state, who releases, no reward unless completed, no stray timer after (advance the clock 10 s and check nothing moved), the foreign-`hold()` case asserting the puppy is still HELD and still held after a long tick, a scene change mid-sequence leaves nothing HELD, the sequence never leaves the leash, grid occupancy consistent after each, `GameState` restored.
- **Status:** done (316a1ed)

### T12 — Controller: recognition scan
- **Goal:** The recognition emote for familiar people and dogs, within its existing scope.
- **Depends on:** T2, T5
- **Files (expected):** `scripts/puppy/dog_controller.gd`, `tests/puppy/test_dog_recognition.gd` (new)
- **Acceptance:**
  - Every `scan_every_s` (0.5, driven by `tick`) and only for the player's puppy that is placed, following, not held and `_new_behavior_allowed()`, the dog scans the world's `Actors` for NPC people (`get_npc_id()`) and NPC dogs (`npc_mode` DogControllers) within `radius_cells` (3, Manhattan). Subjects: a person's NPC id, a dog's snake_cased name.
  - The level is the highest `NpcMemory.get_familiarity` across `state`'s records for that subject. The emote is `PuppyNeeds.recognition(level)`: `comfortable` → `happy`, `met` → `curious`, otherwise nothing.
  - Once per subject per sighting: it re-arms after the subject leaves the radius **and** `rearm_s` (30) passed. One recognition at a time, and a notice or discovery reaction already running takes priority.
  - **Read-only:** `GameState.npcs` and every flag are byte-identical before and after. No hesitation row, no stat change.
  - NPC dogs, held puppies, an unattached dog and an active encounter do nothing.
- **Tests:** each familiarity level for a person and a dog, subject naming, the highest level across two records, once per sighting, leaving and re-arming (before and after 30 s), a reaction already running wins, `GameState.to_dict()` equal before and after, NPC dog, held, encounter active, an NPC that frees mid-scan.
- **Status:** done (c653f60)

### T13 — Controller: `play_homecoming`, the bed cell and `get_rest_toward`
- **Goal:** The homecoming poses of AC-9, called by day-flow, with the bed as the temporary resting place.
- **Depends on:** T2, T6, T8
- **Files (expected):** `scripts/puppy/dog_controller.gd`, `tests/puppy/test_dog_homecoming.gd` (new)
- **Acceptance:**
  - `play_homecoming() -> String` reads `state`, calls `PuppyNeeds.homecoming`, and returns the pose id (`lie_down` or `sit`). It returns `""` and changes nothing when the puppy is an NPC dog, is unplaced, or the encounter is active.
  - It takes the hold as owner `homecoming` (no swap, no autonomous action), walks the puppy to its place one step per `step_time`, then sets the pose (`pose_changed` fires) and shows the plan's emote. A foreign `hold()` or `release()` mid-walk cancels it the way T8 defines. `release()` stands it up.
  - **Order (AC-9):** Stress ≥ 50 → `lie_down` beside the player, no emote. Else Energy ≤ 30 → `lie_down` at the bed with `sleepy`. Else curious → `sit` + `curious`, cautious or playful → `sit` + `happy`.
  - **The bed:** the resting cell is the free cell beside the world's `object:bed` marker (a path of at most `homecoming.max_steps` steps over free cells). With no marker, no free neighbor or no path, it falls back to beside the player and still returns the pose. The bed tile itself is never entered, and **no occupancy rule is bent**.
  - `get_rest_toward() -> Vector2i` is the unit direction to the bed while resting there, else `Vector2i.ZERO`.
  - `describe()` returns `pose_lie_down` / `pose_sit` text while posed. Nothing shows a number.
- **Tests:** each row and the tie-breaks (stress+tired → stress wins, tired + curious → tired wins), every temperament in row 3, the walk (cells, timing, arrival), fallbacks (no marker, blocked, too far), `get_rest_toward` values, interruption by a foreign `hold()`/`release()`/scene change, `release()` restores FOLLOW, the same puppy at stress 49/50 and energy 30/31, grid occupancy consistent, called twice, encounter active, NPC dog.
- **Status:** done (faf8879)

### T14 — `Leash` helper (Option A)
- **Goal:** The puppy-owned helper and the single-writer flag.
- **Depends on:** none (placed late so the outing behaviors land first)
- **Files (expected):** `scripts/puppy/leash.gd` (new) and its `.uid`, `tests/puppy/test_leash.gd` (new)
- **Acceptance:**
  - `Leash.FLAG = "leash.attached"`. `attach(state = GameState) -> bool`: true and writes `true` only if `day1.has_leash` is true and the flag is not already true. Otherwise false and nothing written (no error for the idempotent repeat, a `push_warning` for "never collected").
  - `detach(state) -> bool`: writes `false`, true if it changed, false (nothing written) if it was already off or unset. **It never touches `day1.has_leash`.**
  - `is_attached(state) -> bool`: true only for a Bool `true`. A String, an int 1, `null` or a missing flag is false.
  - `state` is injectable (a `GameState`-shaped object with `get_flag` / `set_flag`), defaulting to the autoload. Static functions, no node, no RNG, `const Self := preload(...)` and no `class_name`.
  - **Single writer:** a test scans every `.gd` file under `scripts/` and `tests/` helpers outside `leash.gd` and fails if one contains the literal `leash.attached` in a write position (`set_flag(`). Reads through `is_attached` are the only allowed use.
  - **`day1.has_leash` keeps meaning "collected":** a test attaches and detaches many times and asserts `day1.has_leash` is unchanged each time.
  - The flag round-trips through `GameState.to_dict()` / `from_dict()` and a JSON trip as a Bool, and `new_game()` clears it.
- **Tests:** each call, each guard, idempotence, junk values, `day1.has_leash` untouched, the source scan, save round trip, `new_game` clears.
- **Status:** done (15f51ec)

### T15 — `LeashLine`: the outdoor line
- **Goal:** Draw the leash outdoors without changing following.
- **Depends on:** T14
- **Files (expected):** `scripts/puppy/leash_line.gd` (new) and its `.uid`, `scripts/puppy/dog_controller.gd`, `tests/puppy/test_leash_line.gd` (new)
- **Acceptance:**
  - `LeashLine` is a code-built `Node2D` child of the player's puppy (not NPC dogs), named `LeashLine`, created in `_ready`. It draws a thin dark line from the puppy to the player's actor and redraws each frame. It reads `follow.get_leader()` and moves nothing.
  - It is visible **only when** `Leash.is_attached(state)`, the puppy is placed, and the router's current scene is in `outdoor_scenes`. WHEN `leash_line_enabled` is false it SHALL never be shown (art's switch, default true).
  - **Following is unchanged:** with the leash attached and detached, a scripted walk produces the identical trail, cells, swap behavior and `leash_max`. `TrailFollow` is untouched (`git diff` shows no change to `trail_follow.gd`).
  - No `.tscn` edit. Occupancy is untouched (the line has no collision and no grid presence).
- **Tests:** visibility matrix (attached x scene x placed x switch), the endpoints follow both actors, identical walk with and without the leash (cells and trail compared step by step), NPC dog has none, `trail_follow.gd` unchanged.
- **Status:** done (e2eedd6)

### T16 — Encounter suspension coverage with the real director
- **Goal:** Prove owner correction C1 against the real encounter, with the puppy unheld.
- **Depends on:** T6, T7, T9, T10, T11, T12, T13
- **Files (expected):** `tests/puppy/test_dog_encounter_suspension.gd` (new), reusing the encounter fixtures read-only (`tests/encounter/` helpers and `rollback_scenes.json`), no change to encounter code or tests
- **Acceptance:**
  - A real `Main` or director-bearing fixture with an **active** encounter controller whose **puppy is not held** (the observing or greeting phase, as the encounter really leaves it): `player_moved` charges **no** Energy, a stressed or tired puppy shows **no** stay-close override and does **not** lie down, E does **not** kneel and spends **no** cooldown or feedback, **no** recognition emote, **no** discovery reaction, `play_homecoming()` returns `""`.
  - An investigation in flight when the encounter starts is cancelled and released by this lane, so the encounter's own `hold()` then behaves as normal.
  - When the encounter ends (completed, cancelled, scene change), all behavior resumes **with no catch-up** (Energy charged only for the steps taken after it ended, no queued reaction).
  - The encounter's own outcome Energy and Stress effects apply exactly once and are not altered by this lane (an outcome's stat snapshot equals the encounter-only run).
  - The same cases pass through the injected `encounter_probe`, so the suite does not depend on the fixture alone.
- **Tests:** the cases above with both the real director and the probe, one per behavior, plus the resume case and the exactly-once stat check.
- **Status:** done (db83287)

### T17 — Integration with the real `Main`: boot smoke and a movie-mode capture
- **Goal:** Everything works in the booted game, and the visible parts read in the graybox.
- **Depends on:** T6–T16
- **Files (expected):** `tests/puppy/test_puppy_m2_boot.gd` (new), a capture script and frames kept in the session scratchpad, **not committed** (the findings go in `docs/features/puppy-m2/visual-check.md`, committed)
- **Acceptance:**
  - With the real `Main` (injected router and UI, `GameState` restored): the puppy is a `DogController` with all new members present, an outdoor walk lowers Energy and an indoor one does not, a scripted discovery with a fixture `discovery` Interactable runs to the reward, the kneel works after `day1.met_puppy`, `play_homecoming()` returns each pose for crafted stats, attach then a walk outdoors shows the line.
  - Boot smoke: exit 0, zero `ERROR` lines. Full suite green, wall time recorded.
  - Movie-mode capture (`--write-movie`, `--fixed-fps 30`, `--max-fps 30`, scripted input through an `extends SceneTree` probe) of: stress `...`, lying down, each temperament at a discovery, the kneel, each homecoming pose, the leash line. Frames are reviewed and `visual-check.md` lists what reads, what doesn't, and anything for the owner's play check.
- **Tests:** the integration file above.
- **Status:** done (82f4edb)

### T18 — Sync docs: DECISIONS, OPEN_QUESTIONS, lane notes, technical-design, `lanes.md` §10 rows
- **Goal:** Record what was decided and built, in the places the next lanes read.
- **Depends on:** T1–T17
- **Files (expected):** `docs/DECISIONS.md`, `docs/OPEN_QUESTIONS.md`, `docs/lanes/puppy.md`, `docs/lanes/art.md`, `docs/lanes/world.md` (only if a published name changed), `docs/technical-design.md` (puppy row), `docs/workflow/lanes.md` §10 (additive rows, listed)
- **Acceptance:**
  - `DECISIONS.md`: rows `planned (puppy-m2)` starting at D-061 / A-026 (next free ids, renumbered at merge if another branch took them): the needs data and thresholds (A), the encounter suspension through `EncounterDirector.is_active()` (D), hold ownership (D), the discovery contract and the reward rule (D), proximity kneel with feedback (D), recognition scope (A), poses and `PoseCue` (D), the bed (A), `Leash` and the flag with a single writer (D, citing owner decision PD-4 Option A, 2026-12-03). A-014 gets a pointer to the new leash row.
  - `OPEN_QUESTIONS.md`: OQ-G14 answered (pointer to the Option A decision), the **hesitation at a dog that upset the puppy** question (not built), the final bed anchor with art, the `happy`/`sleepy` glyph check.
  - `docs/lanes/puppy.md`: **Contract changes** (the `dog_controller.gd` additions, `BehaviorData.EMOTE_KINDS`, the `Leash` helper and `leash.attached`), the **handoff** section (already published, updated to "as built"), assumptions, deferred items, status.
  - `technical-design.md` puppy row and `lanes.md` §10 (the new `DogController` members, `Leash`, `PuppyNeeds`, the group `discovery` and flag contract) updated additively, listed in the PR.
  - Docs do not change `mvp-plan.md`, any spec, `GAME_DESIGN.md` or `CLAUDE.md`.
- **Tests:** none (docs). The suite is rerun.
- **Status:** done (7ebbd31)

### T19 — DEV_STATUS and final verification
- **Goal:** The milestone is recorded and the boundaries are proven.
- **Depends on:** T18
- **Files (expected):** `docs/DEV_STATUS.md`, `docs/features/puppy-m2/` (verification log)
- **Acceptance:**
  - DEV_STATUS row for puppy-m2: what works, tests, the open items (bed anchor, glyphs, hesitation), what each next lane must call.
  - **Ownership check:** `git diff --stat main...feat/puppy-m2` touches only `scripts/puppy/`, `data/puppy/`, `tests/puppy/`, `docs/`, plus nothing under `scripts/core/`, `scenes/`, `project.godot`, `data/balance/`, `scripts/npc/`, `scripts/encounter/`, `scripts/world/`, `scripts/dialogue/`, `scripts/menus/`.
  - `data/balance/puppy.json` is unchanged (balanced starting stats preserved, spec 08 §4). A grep over `scenes/` and `scripts/` outside `scripts/puppy/` finds no new stat or temperament UI.
  - Full suite green with wall time recorded (see plan note 1), boot smoke exit 0 with zero `ERROR` lines, no Godot process left running.
  - Phase set to `built` and committed.
- **Tests:** none new.
- **Status:** done (this-commit)

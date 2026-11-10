# Progress: puppy-m1

_Plan generated 2026-11-09 from design.md · 8 tasks · milestone mode (D-029): the owner approved
the design and the plan on 2026-11-09. Each verified task is committed without per-task approval._

## Task list
- [x] T1 (1d9f1b7): TrailFollow `bridge_lost_trail` (additive seam change)
- [x] T2 (8277cc0): Behavior data (`behavior.json`, loader, temperament flavor keys)
- [x] T3 (760b22d): PuppyBrain pure FSM
- [x] T4 (c8614d3): DogController + `dog.tscn`: follow wiring and idle execution
- [x] T5 (1470cb7): Hooks, NPC-dog mode and `describe()`
- [x] T6 (9d9a690): Context reactions (notice, arrival)
- [x] T7 (9edc4b5): Boot switch to the dog controller, retire the placeholder
- [x] T8 (c991e2e): Lane notes and sync docs

Legend: `[ ]` todo · `[>]` in progress · `[x]` done (short sha) · `[!]` blocked

Every task: suite green (`N passed, 0 failed`, exit 0). T4–T7 also run the boot smoke (exit 0,
zero `ERROR` lines).

## Tasks

### T1: TrailFollow `bridge_lost_trail` (additive seam change)
- **Goal:** let a follower that stepped off the trail (a sniff) walk back instead of snapping,
  opt-in only.
- **Depends on:** none
- **Files (expected):** `scripts/puppy/trail_follow.gd`, `tests/puppy/test_trail_follow.gd`,
  `docs/lanes/puppy.md` (new, "Contract changes"), `docs/DECISIONS.md` (D-030),
  `docs/workflow/lanes.md` §10, `docs/technical-design.md` §3 TrailFollow row.
- **Acceptance:**
  - WHEN `bridge_lost_trail` is false (default), the system SHALL behave exactly as before (all
    existing TrailFollow tests unchanged and green).
  - WHEN it is true, the trail is lost, the follower is within `leash_max`, and a free cell
    (not the leader's cell, not blocked) is adjacent to both the follower and the trail head,
    the system SHALL prepend that cell and step there (no `place()`).
  - WHEN no such bridge cell exists, or the follower is beyond the leash, the system SHALL snap
    as before.
  - Pure static `bridge_cell(grid, follower_cell, head, leader_cell, follower) -> Vector2i` is
    deterministic (neighbors4 order).
- **Tests:** static `bridge_cell` cases (free, blocked, leader cell, none). Integration: leader
  still, follower moved 1 tile off its adjacent cell, leader walks away → follower walks back
  (cell sequence, never placed) with the flag on, and snaps with the flag off.
- **Status:** todo

### T2: Behavior data (`behavior.json`, loader, temperament flavor keys)
- **Goal:** data-driven timings, emote text and describe text with a D-027 loader, plus
  `idle_action` / `reaction_emote` per temperament.
- **Depends on:** none
- **Files (expected):** `data/puppy/behavior.json` (new), `scripts/puppy/behavior_data.gd`
  (new), `data/puppy/temperaments.json`, `tests/puppy/test_behavior_data.gd` (new),
  `tests/fixtures/puppy/` (new bad-data fixtures), `docs/DECISIONS.md` (A-009).
- **Acceptance:**
  - WHEN the default file loads, the system SHALL expose `timing` (`idle_delay_s`, `react_s`,
    `sniff_s`, `hop_px`, all > 0), `emotes` (`curious`, `excited`, `uneasy`) and `describe`
    texts, with no errors.
  - WHEN a file is missing, isn't JSON, or has a wrong-typed or out-of-range field, the system
    SHALL `push_error` naming the file and key, keep it in `get_errors()`, and use the built-in
    default for only that key (never crash, never half-apply a section).
  - Each temperament's `flavor` has `idle_action` ∈ {`sniff`, `stay_close`, `hop`} and
    `reaction_emote` ∈ the emote kinds. The existing ContentDB flavor tests still pass.
- **Tests:** default load, each error path through fixtures, the temperament keys present and
  valid.
- **Status:** todo

### T3: PuppyBrain pure FSM
- **Goal:** a deterministic `RefCounted` FSM with base states FOLLOW / IDLE / HELD and a REACT
  overlay that emits action dictionaries.
- **Depends on:** T2
- **Files (expected):** `scripts/puppy/puppy_brain.gd` (new), `tests/puppy/test_puppy_brain.gd`
  (new), `docs/DECISIONS.md` (D-031).
- **Acceptance:**
  - WHEN not held, the leader is still and the dog settled for `idle_delay_s`, the system SHALL
    go FOLLOW→IDLE. WHEN the leader moves, any non-held state SHALL become FOLLOW at once.
  - WHILE IDLE, every flavor interval the system SHALL emit exactly one idle action per
    `idle_action` (`sniff_out` → then `sniff_back` after `sniff_s`; `face_leader`; `hop`), plus an
    emote on alternating cycles. An unknown or empty temperament falls back to `stay_close`.
  - WHEN `react(kind)` is called, `get_state()` SHALL be REACT for `react_s`, then the
    re-evaluated base state. Idle actions pause meanwhile, and the base state isn't lost.
  - WHEN `hold()` is called, the system SHALL be HELD, cancel any pending idle action (no
    `sniff_back`), and no tick, timer or reaction expiry SHALL leave HELD. Only `release()` does
    (→ FOLLOW).
  - WHEN a sniff can't move (the controller reports `sniff_blocked`), the system SHALL record
    the stationary variant so `describe` reports sniffing in place.
  - The brain reports a `describe_key()` matching the visible state (reaction kind, base state,
    idle variant, last hook).
- **Tests:** every transition above with explicit `dt`, no timers or nodes. Determinism: the
  same inputs give the same action sequence.
- **Status:** todo

### T4: DogController + `dog.tscn`: follow wiring and idle execution
- **Goal:** the thin node that runs the brain over a GridMover and TrailFollow, keeping the
  placeholder's public API.
- **Depends on:** T1, T2, T3
- **Files (expected):** `scripts/puppy/dog_controller.gd` (new), `scenes/actors/dog/dog.tscn`
  (new), `tests/puppy/test_dog_controller.gd` (new).
- **Acceptance:**
  - The controller keeps the placeholder API: `follow`, `attach_to_player(router)`,
    `detach_from_player`, `follow_player`, `setup_follow`, `refresh_color(db)` (also refreshes
    name and temperament from `GameState.puppy`), `get_mover`, statics `read_leash_max`,
    `fur_color`, `door_cells`. TrailFollow has `bridge_lost_trail = true`.
  - WHEN the leader stops, the dog SHALL reach IDLE. A curious dog SHALL step 1 tile to a free,
    non-door, in-bounds cell (never the leader's cell) and back. A cautious dog SHALL turn toward
    the leader and never change cell. A playful dog SHALL hop (Body offset returns to 0) and
    never change cell.
  - WHEN every sniff candidate is blocked, the dog SHALL stay on its cell (stationary sniff).
  - WHEN the leader walks off mid-sniff, the dog SHALL walk back along the bridge, never placed.
  - The `Emote` label shows the emote text while one is active and hides afterwards.
  - Ticking is injectable (`auto_tick`, `tick(dt)`), so tests drive time deterministically.
- **Tests:** ported placeholder tests (scene shape, fur color, leash from balance, setup_follow,
  scene changes), plus the idle flavor tests on a WorldGrid with a bare leader mover.
- **Status:** todo

### T5: Hooks, NPC-dog mode and `describe()`
- **Goal:** externally drivable dog (approach / hold / retreat / release / react) usable for an
  NPC dog, with an observation string.
- **Depends on:** T4
- **Files (expected):** `scripts/puppy/dog_controller.gd`, `tests/puppy/test_dog_hooks.gd` (new).
- **Acceptance:**
  - WHEN `hold()` is called, follow SHALL be unbound (the leader's `swap_partner` cleared), and
    the leader walking away SHALL NOT move the dog. Idle never acts while held.
  - WHEN held, `approach(cell)` / `retreat(cell)` SHALL take one deterministic step that
    reduces / increases the Manhattan distance to `cell` (blocked: turn only, return false).
    Not held: they return false and do nothing.
  - WHEN `release()` is called, the system SHALL rebind follow and return to FOLLOW. Within the
    leash it walks back, beyond the leash it snaps.
  - WHEN `react(kind)` is called in any state, the emote SHALL show for `react_s` and the base
    state SHALL be unchanged afterwards (HELD stays HELD). An unknown kind warns and does nothing.
  - WHEN `configure(name, temperament_id, color, db)` is used, the controller SHALL use those and
    never read or write `GameState` (snapshot equality). It follows a scripted NPC leader through
    `setup_follow`.
  - `describe()` SHALL return the behavior.json text for the visible state with `{name}` filled
    in, and no digits.
- **Tests:** each hook, NPC mode with a GameState snapshot, describe per state (follow, each idle
  variant including the stationary sniff, react kinds, held approach/retreat/hold).
- **Status:** todo

### T6: Context reactions (notice, arrival)
- **Goal:** two presentational reactions driven by existing signals.
- **Depends on:** T5
- **Files (expected):** `scripts/puppy/dog_controller.gd`, `tests/puppy/test_dog_reactions.gd`
  (new), `docs/DECISIONS.md` (A-010).
- **Acceptance:**
  - WHEN `Events.interaction_requested(target)` fires, the target has a cell within `leash_max`
    of the dog, and the dog isn't held, the dog SHALL face toward the target's cell (when not
    mid-step) and react with its temperament's `reaction_emote`. A held dog, or a target with no
    cell, gets no reaction.
  - WHEN the attached dog is placed after a router scene change, it SHALL react with its
    `reaction_emote`. An unattached or NPC-mode dog doesn't.
- **Tests:** emit the signal with a fake Interactable-like target (in range, out of range, held),
  and a scene change through a fresh SceneRouter (reaction present after arrival).
- **Status:** todo

### T7: Boot switch to the dog controller, retire the placeholder
- **Goal:** Main boots the new dog. The placeholder files are removed.
- **Depends on:** T6
- **Files (expected):** `scripts/core/main.gd` (const/type/path only, listed contract change),
  `tests/core/test_main_boot.gd`, delete `scripts/puppy/placeholder_puppy.gd` and
  `scenes/actors/dog/placeholder_puppy.tscn`, `tests/puppy/test_trail_follow.gd` (drop the
  placeholder-specific tests already ported in T4), `docs/lanes/puppy.md`.
- **Acceptance:**
  - WHEN the game boots, Main SHALL instance `dog.tscn`, call `refresh_color(db)` and
    `attach_to_player(router)`. The boot walkthrough passes house → neighborhood → house with the
    puppy beside the player after each door, its assertions tolerant of idle flavor.
  - No file references `placeholder_puppy` (grep). Suite green. Boot smoke exit 0 with zero
    `ERROR` lines.
- **Tests:** the updated `test_main_boot.gd` walkthrough, plus the ported scene-change test.
- **Status:** todo

### T8: Lane notes and sync docs
- **Goal:** document the milestone for the integrator and the design conversation.
- **Depends on:** T7
- **Files (expected):** `docs/lanes/puppy.md`, `docs/OPEN_QUESTIONS.md`, `docs/DECISIONS.md`
  (A-011), `docs/technical-design.md` §3 (puppy rows, scene and data rows),
  `docs/workflow/lanes.md` §10 (controller summary).
- **Acceptance:**
  - `OPEN_QUESTIONS.md` has the off-leash post-MVP idea (wander, chase, fright, run away, recall
    training: owner clarification 4), OQ-D9 notes the owner's "keep for now", OQ-D10 points at
    `hold()`, OQ-G14 cites A-011 (leash doesn't change following in puppy-m1).
  - `docs/lanes/puppy.md` lists the contract changes (TrailFollow `bridge_lost_trail`, main.gd
    switch, the `test_main_boot.gd` update), the hook API for the npc and encounter lanes, and the
    assumptions.
  - technical-design §3 and lanes.md §10 describe `dog_controller.gd`, `puppy_brain.gd`,
    `behavior_data.gd`, `dog.tscn` and `behavior.json`. No `placeholder_puppy` mentions remain
    outside history notes.
- **Tests:** none (docs only). Suite still green.
- **Status:** todo

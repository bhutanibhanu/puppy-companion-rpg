# Puppy lane notes

Running notes for the puppy lane (`scripts/puppy/`, `scenes/actors/dog/`, `data/puppy/`,
`tests/puppy/`). Append, don't rewrite (lanes.md §7). Decisions live in `docs/DECISIONS.md`;
this file points at them.

## Contract changes

### puppy-m1: TrailFollow `bridge_lost_trail` (additive, opt-in)

- **File:** `scripts/puppy/trail_follow.gd` (shared seam, lanes.md §10).
- **API added:**
  - `var bridge_lost_trail: bool = false`
  - `static func bridge_cell(grid: WorldGrid, follower_cell: Vector2i, head: Vector2i,
    leader_cell: Vector2i, follower: Object) -> Vector2i` (NO_CELL if none). Candidates are
    `WorldGrid.neighbors4(follower_cell)` in order, kept if next to `head`, not `leader_cell`,
    and not `grid.is_blocked(cell, follower)`. NO_CELL when `head` is not exactly two steps
    from the follower.
  - `static func bridge_path(grid, follower_cell, head, leader_cell, follower, max_steps,
    anchor := NO_CELL, leash := -1) -> Array[Vector2i]` (fix round 1, F1).
    - A deterministic BFS in `neighbors4` order from the follower to a cell next to `head`.
    - It avoids blocked cells, the leader's cell and `head` itself. With `anchor` / `leash`, it
      uses only cells within the leash.
    - It returns the cells to walk, excluding the follower's cell, or `[]`.
    - Its first cell equals `bridge_cell()` in the two-step case.
  - `update()`: when the flag is on, the trail is lost and the follower is within `leash_max`,
    TrailFollow puts `bridge_path(..., leash_max + 1, leader_anchor(), leash_max)` at the front of
    the trail, and the follower walks it (no `place()`). With no path, or beyond the leash, it
    snaps exactly as before.
- **Why:** an idle sniff steps the dog one tile off its spot beside the leader. If the leader
  then walks off, the trail head is two steps away and the old rule teleports the dog. With the
  flag on, the dog walks back instead (design.md item 8, owner clarification 1). QA round 1
  (Codex) found that a dog released 3 cells away within the leash still teleported, so the
  single bridge cell became a short path (F1).
- **Lanes affected:** npc: a bare `TrailFollow` pair keeps today's behavior (default false), but
  every `DogController` turns the flag on, NPC dogs included (their idle sniff needs it; see the
  npc notes below). No existing name or meaning changed; existing TrailFollow tests unchanged.
- **Tests:** `tests/puppy/test_trail_follow.gd` (`test_bridge_*`).

### puppy-m1: Main boots the dog controller (listed core change, no behavior change)

- **File:** `scripts/core/main.gd` (core contract, lanes.md §4).
- **Exact change:** `PUPPY_SCENE_PATH` `"res://scenes/actors/dog/placeholder_puppy.tscn"` →
  `"res://scenes/actors/dog/dog.tscn"`; `const PlaceholderPuppy := preload(".../placeholder_puppy.gd")`
  → `const DogController := preload("res://scripts/puppy/dog_controller.gd")`; the type hints
  follow (`var _puppy: DogController`, `get_puppy() -> DogController`, the `instantiate() as
  DogController` cast); header step 4 now names the DogController (D-024, D-033). The calls are
  unchanged: `refresh_color(db)`, `attach_to_player(r)`, `_overlay.puppy = _puppy`.
- **Why:** the dog controller (puppy-m1 T4-T6) replaces the foundation's placeholder puppy and
  keeps its API (design.md item 9). `scripts/puppy/placeholder_puppy.gd` and
  `scenes/actors/dog/placeholder_puppy.tscn` are deleted; their tests live on as the dog's in
  `tests/puppy/test_dog_controller.gd`.
- **Lanes affected:** opening (owns `main.gd` `_ready()` next): the two puppy calls it inherits
  are the same names and arguments, now on a DogController (which also reads the puppy's name
  and temperament in `refresh_color()`). Anyone holding `get_puppy()` gets a DogController; its
  `get_mover()`, `follow`, `attach_to_player()`, `detach_from_player()`, `setup_follow()`,
  `follow_player()`, `refresh_color()`, `door_cells()` and `Body` / `GridMover` nodes match the
  placeholder's.
- **Integration with dialogue-m1 (2026-11-10):** `main` now also installs the dialogue lane's
  `DialogueDirector` (D-031, `_install_dialogue()`, `get_dialogue_director()`). The merge keeps
  both: the DogController lines above and the director install, in `_ready()` order puppy,
  overlay, `_install_dialogue()`, then the first `go_to`. No line of either change was altered.
- **Tests:** `tests/core/test_main_boot.gd`, below.

### puppy-m1: `tests/core/test_main_boot.gd` follows the switch (integrator-owned test)

- **File:** `tests/core/test_main_boot.gd` (core test, integrator-owned).
- **Change:** preloads `DogController` (and `PuppyBrain`) instead of `PlaceholderPuppy`; every
  existing check kept. Added boot checks: Main instanced `dog.tscn`, the puppy is a
  DogController with `auto_tick` on (the real boot, no manual ticking), and `refresh_color(db)`
  set its name and the curious flavor. Each walk step still asserts the exact "puppy took the
  cell the player left". Only the two checks after a pause (the wall bump, and a new check after
  the dialogue) also accept a puppy whose brain went IDLE and sniffed one tile off its spot
  (curious idle flavor: needs 0.5 s + 2.0 s still, more after a reaction). A probe run showed
  the brain never reaches IDLE in the ~1.3 s walkthrough, so this only guards slow machines.
- **Why:** the boot test drove the placeholder by type; the dog has idle behavior the
  placeholder lacked.
- **Integration with dialogue-m1 (2026-11-10):** main's new
  `test_main_installs_the_dialogue_director_while_it_lives` (D-031) is kept unchanged next to the
  puppy checks; the header comment carries both notes. 9 tests in the file.

### puppy-m1: `docs/visual-direction.md` pointer

- The dog-size row now points at `scenes/actors/dog/dog.tscn` instead of the deleted
  `placeholder_puppy.tscn`. No content change for the art lane.

### puppy-m2: see "puppy-m2 as built" at the end of this file

- The additive changes to `dog_controller.gd`, `puppy_brain.gd` and `behavior_data.gd`, the new files, the `needs.json` shape, the
  `DOG_EMOTE_KINDS` split and the `Leash` helper with its single-writer flag are listed under "Contract changes (puppy-m2)" there.

## Assumptions

All in `docs/DECISIONS.md` (`active` since the PR #3 merge, 2026-11-10):

- **D-032:** TrailFollow `bridge_lost_trail` (contract change above).
- **D-033:** a pure brain plus a thin controller. HELD beats autonomous behavior, and REACT is an overlay.
- **A-012:** `behavior.json` timings, emotes and `describe` text, plus the `idle_action` and
  `reaction_emote` flavor, are provisional placeholders.
- **A-013:** the notice and arrival reactions are placeholders, for the player's puppy only.
- **A-014:** having collected the leash (`day1.has_leash`, which means "collected" only, A-008)
  doesn't change following in puppy-m1 (OQ-G14 stays open). A future attached or leashed state
  is separate state and must not reuse that flag.
- **Renumbered 2026-11-10:** dialogue-m1 merged first with D-030, D-031 and A-009 to A-011, so
  these rows were D-030, D-031 and A-009 to A-011 in commits before `183b11c`.
- **Owner, 2026-11-09:**
  - Follow feel stays one cell behind (OQ-D9) until playtesting.
  - Off-leash behavior (wander, chase, fright, run away, recall training) is post-MVP (OQ-G15).
    The brain has one handler per base state so it can be added later. None of it is built.

- **Constraint (QA round 3):** the idle sniff allows the dog to be up to 2 cells from the leader
  (`PuppyBrain.choose_sniff_cell`). That assumes `follow.leash_max >= 2`, which TrailFollow
  already requires ("keep it at 2 or more") and `data/balance/puppy.json` notes. A leash of 1 would
  let a sniff exceed it. If the design team ever wants a leash of 1, cap the sniff at `leash_max`.
- **Deferred (QA, non-blocking):**
  - The foundation's source-scan test in `test_trail_follow.gd`.
  - Caching `BehaviorData.load_default()` across dogs.
  - Controller-level tests for rarer interleavings (hold during an in-flight sniff, a leader swap
    into a sniffing dog, a held scene change with no free cell). Their behavior is covered at
    brain or TrailFollow level.

## Notes for other lanes

- **npc:** TrailFollow gained an opt-in `bridge_lost_trail` (see Contract changes).
  - A `DogController` turns it on for every dog, NPC dogs included, because its own idle sniff
    and the hooks need the walk-back.
  - A bare `TrailFollow.bind(owner_mover, dog_mover)` keeps it off unless you set it.
- **npc: NPC dogs (Cooper and others).**
  1. Instance `scenes/actors/dog/dog.tscn`.
  2. Call `configure(name, temperament_id, color, db)` before or after it enters the tree.
  3. Bind it to the owner with `setup_follow(owner_mover, grid, cell, facing)`. Its
     `follow.bridge_lost_trail` is already on.

  In NPC mode the dog never reads or writes `GameState`, never gets the notice or arrival
  reactions, and still idles with its temperament's flavor. Keep a reference to the node; the
  controller owns its TrailFollow.
- **encounter:** the hooks are mechanism only. You decide when to call them.
  - `hold()`: stops following and clears the leader's `swap_partner`, so the player can't walk
    into (swap with) the puppy. Use it to prevent accidental close contact (OQ-D10, 02 §5).
  - `approach(cell)` / `retreat(cell)`: one deterministic step toward or away from `cell`.
    They work only while held. If the step is blocked, the dog only turns, and they return
    false.
  - `release()`: rebinds and returns the dog to FOLLOW. A dog beyond the leash snaps at once.
    Within the leash it rejoins on the leader's next step.
  - `react(kind)`: shows a timed emote (`curious` `?`, `excited` `!`, `uneasy` `...`) in any
    state and never changes the base state. HELD stays HELD.
  - `describe()`: the observation text for Q, matching what the dog visibly does.
  - `get_state()` and the `behavior_changed(old, new)` signal report state.
  - A router scene change while held **keeps** HELD (owner clarification 2). The dog travels
    with the player, is placed beside them in the new world (not bound, no swap), and only
    `release()` rebinds it. An explicit `setup_follow()` / `follow_player()` call by code is a
    rebind and ends the hold. A repeated `hold()` is a no-op.
- **opening:** `main.gd` still calls `refresh_color(db)` then `attach_to_player(router)`.
  `refresh_color` now also reads `GameState.puppy.name` and `temperament_id`, so call it after
  `GameState.new_game(...)` sets the chosen puppy.
- **art:** `dog.tscn` keeps the `GridMover` and `Body` names. A new `Emote` Label sits above the
  body (offsets -12,-22..12,-10, font size 8) until a font is chosen (OQ-D8). Drive animation
  from GridMover signals and `behavior_changed`. The hop tweens `Body.position.y`.
- **dialogue / opening (after the dialogue-m1 integration, 2026-11-10):**
  - Pressing E on an Interactable with a `dialogue_id` both plays it through the DialogueDirector
    and gives the player's puppy its notice reaction (turn + emote). The dog takes no lock and
    never touches the UI handler (`tests/puppy/test_dog_with_dialogue.gd`).
  - The dog's idle sniff isn't gated on input locks, so it can sniff a tile and walk back while a
    dialogue panel is open. If the design team wants the dog still during dialogue,
    `GameState.is_input_locked()` is the hook (puppy lane).
  - Not tested yet (wired by opening-flow): the notice reaction when the target is the puppy
    itself (`puppy.first_meeting`; the turn is a no-op, it only emotes), and a door scene change
    while a dialogue lock is held.

## Status after merge (2026-11-10)

- puppy-m1 merged to `main` in PR #3 (`16fe0f0`). D-032 and D-033 are `active`. Suite 412 passed,
  boot smoke clean on the merged `main`.
- Open follow-ups for the next puppy milestone: the owner's play check (idle feel, hop, emote
  legibility at 3×, OQ-D8, OQ-D9); whether the dog should stay still while a dialogue is open
  (see the dialogue / opening note above); the first-meeting notice and door-under-lock cases
  (opening-flow); caching `BehaviorData.load_default()`; the pre-existing source-text test in
  `test_trail_follow.gd`; the controller-level coverage gaps in `docs/features/puppy-m1/qa.md`;
  capping the sniff at `leash_max` if a leash of 1 is ever wanted.

## puppy-m2 (merged, PR #11): published interface and cross-lane calls

_Published 2026-12-03, at design checkpoint 1, **before implementation**, so other lanes can build against it. The text is
final unless this section says otherwise. **Corrected to the built code on 2026-12-07** (the emote kinds, the private discovery
reaction, how long a pose lasts, when `play_homecoming()` returns). The section "puppy-m2 as built" below has the contract changes,
the handoff and the status. The design is `docs/features/puppy-m2/design.md`. Read it from any lane with
`git show feat/puppy-m2:docs/lanes/puppy.md`. All of it is on `main` since the merge (PR #11, `6b80934`). Provisional numbers stay in
`data/puppy/needs.json` and change nothing here._

### Owner decision recorded: PD-4 = Option A (2026-12-03)

- Collecting the leash **attaches** it through the puppy-owned helper `scripts/puppy/leash.gd`.
- **opening-flow calls `Leash.attach()`** after the leash is collected. **day-flow calls `Leash.detach()`** when the walk is
  confirmed finished. Nobody else writes the flag.
- `day1.has_leash` **keeps meaning "collected"** and is never cleared on Day 1. The flag `leash.attached` (Bool) is separate state.
- The leash line shows **outdoors only**. **Following is unchanged.**
- For the **planning chat**: record this in a new owner-decisions spec and update mvp-plan §0 (this lane never edits those).

| Call | Behavior |
|---|---|
| `Leash.attach(state = GameState) -> bool` | Sets `leash.attached`. False, nothing written, if `day1.has_leash` is not true or it is already attached. |
| `Leash.detach(state = GameState) -> bool` | Clears it. True if it changed. Never touches `day1.has_leash`. |
| `Leash.is_attached(state = GameState) -> bool` | Read. Anything but a Bool `true` is false. The encounter and visuals read this. |

### For art (`docs/lanes/art.md` has the same request): pose, emote and `PoseCue` interface

All on `DogController` (`scenes/actors/dog/dog.tscn`, `scripts/puppy/dog_controller.gd`). Additive. I keep `GridMover`, `Body`,
`FacingIndicator`, `Emote`, make **no `.tscn` edit**, and never change `Body`'s position or size, so `Visual` keeps working.

- `get_pose() -> String` and signal `pose_changed(pose: String)` (only on a real change). `DogController.POSES` =
  `["stand", "sit", "lie_down"]`. `stand`: you pick walk or idle from `GridMover` movement as you already planned. `sit` and
  `lie_down` are held until the dog is released (a homecoming pose, `release()` stands it up) or, for the idle `lie_down` of a tired puppy, until the
  leader moves.
- Excited and uneasy stay reactions: `behavior_changed` and `brain.get_emote_kind()` (`excited`, `uneasy`), unchanged.
- **Two new emote kinds**, `happy` and `sleepy`, join `curious`, `excited`, `uneasy` **in `BehaviorData.DOG_EMOTE_KINDS`** (checked with
  `is_dog_emote_kind()`). `BehaviorData.EMOTE_KINDS` and `is_emote_kind()` **stay the original three**, because the encounter lane validates
  its cue emotes through them. `brain.get_emote_kind()` returns the five and `get_emote_text()` returns the graybox text (`<3`, `z`). Map
  them in `EmoteIcon` (Kenney emotes: a heart or smile, and the sleep bubble).
- **`PoseCue`:** a code-built `ColorRect` child of the dog, a flat dark bar over the body's lower half, shown only while the pose is
  not `stand`. **To hide it, set `pose_cue_enabled = false` on the dog**. Do not set its `visible` yourself, because the dog drives it.
- **`leash_line_enabled`** does the same for the outdoor `LeashLine` (a code-built `Node2D` child, a thin line from the puppy to
  the player). Restyle or replace it as you like.
- **`get_rest_toward() -> Vector2i`:** the unit direction from the puppy's cell to the bed while it rests at the bed in the
  homecoming, else `Vector2i.ZERO`. The resting cell is the free cell beside `object:bed` for now (owner decision 3). **The final
  anchor (offset, facing, draw order) is decided with art** so the finished presentation convincingly shows it resting at the
  bed. Tell me what you need in `docs/lanes/art.md`.

### For world-m2 (`docs/lanes/world.md` has the same request): the discovery contract

- **Target:** an `Interactable` in the group **`discovery`** (`groups=["discovery"]` in the `.tscn`, no code).
- **Id:** its `interaction_id`, used verbatim, non-empty, unique among discoveries, never renamed after it ships. The dotted
  style (`neighborhood.bird_bath`) is fine. I treat it as an opaque string.
- **Trigger:** the player's E **only** (the dog hears `Events.interaction_requested`). There is no direct-call API (the reaction is the
  private `_react_to_discovery`) and no new `Events` signal. world-m2 removed its extra post-dialogue react call (agreed 2026-12-03). Repeat reactions are allowed, repeat rewards are not.
  The puppy must be placed and following, not held, not in an active encounter, within `follow.leash_max` of the target's first cell.
- **Flag:** `puppy.discovered.<interaction_id>`, a Bool, **written only by the puppy lane, only after a completed investigation**
  (a blocked or cancelled attempt writes nothing and can be retried). It is **not** your `walk.discovered.<id>`. I never read or
  write yours, and you never write mine.
- **Reward:** `confidence +2`, once per id, from the puppy lane. **Do not apply Confidence for a discovery yourself.**

### For day-flow

- Call **`Leash.detach()`** when the walk is confirmed finished.
- Call **`DogController.play_homecoming() -> String`** at the homecoming. It reads `GameState.puppy`, chooses in the plan's order
  (Stress ≥ 50 first: `lie_down` beside the player. Else Energy ≤ 30: `lie_down` at the bed, `sleepy`. Else `sit`, `curious` for a
  curious puppy and `happy` otherwise), walks the puppy there and poses it. It returns the pose id (`"lie_down"` / `"sit"`) **at once**, while
  the walk is still to come (up to 8 steps, about 1.4 s), so the reflection can quote it, or `""` if it could not run (an NPC dog, an unplaced
  dog, an active encounter, a hold someone else owns). A second call while the plan runs changes nothing and returns the same id. `release()`
  ends it. Day-flow chooses **when**.
- The same thresholds drive what the player saw on the walk (Stress 50 and Energy 30, provisional).

### For opening-flow

- Call **`Leash.attach()`** after the leash is collected (your last task). Do not write `leash.attached`.
- The kneel to reassure (E within 2 cells, nothing in front) is silent until `day1.met_puppy`, so it never collides with
  `puppy.first_meeting`. Existing prop, NPC and door interactions always win over it.
- The temperament draw stays yours. This lane adds no stat or temperament UI (spec 08).

### For the encounter lane (no change needed)

- The puppy is **not** held for the whole encounter, so this lane reads `EncounterDirector.is_active()` (through
  `Main.get_encounter_director()`, found from the dog's ancestors, with a fallback over the direct children of the tree root) and
  suspends its new behavior while it is true: no walking Energy, no kneel, no `lie_down`, no recognition or discovery reactions. The
  encounter keeps its holds, its Energy cost and its Q.

## puppy-m2 as built (2026-12-07, merged in PR #11, `6b80934`)

Design: `docs/features/puppy-m2/design.md` (its last section lists every difference from the design). Plan and status:
`docs/features/puppy-m2/progress.md`. Visual check: `docs/features/puppy-m2/visual-check.md`. It is all on `main` (PR #11, merged 2026-12-07). The code is the truth: each script's header comment is its full contract.

### Owner decision: PD-4 = Option A (2026-12-03), as built

- `Leash.attach()` is called by **opening-flow** after the leash is collected. `Leash.detach()` is called by **day-flow** when the
  walk is confirmed finished. **Nobody else writes `leash.attached`**: a test scans `res://scripts/` and fails if another file does.
- `day1.has_leash` still means "collected" and is never touched by the helper. `attach()` is refused (false, nothing written) while it
  is not Bool `true`, so attached always implies collected.
- The `LeashLine` shows outdoors only and **following is unchanged** (A-014 stays true for following).
- DECISIONS D-068 (`active`, merged in PR #11). The planning chat records the decision in a new owner-decisions spec and updates mvp-plan §0.

### Contract changes (puppy-m2)

All additive. No existing name or meaning changed. Nothing in `scripts/core/`, no `.tscn`, no `project.godot`, no `data/balance`, no other
lane's code or tests was edited. `dog_controller.gd` is a lanes.md §4 seam, so each addition is listed here, in lanes.md §10 and in the PR.

**`scripts/puppy/dog_controller.gd`**
- Constants: `POSES` (`["stand", "sit", "lie_down"]`), `POSE_STAND`, `POSE_LIE_DOWN`, `DISCOVERY_GROUP` (`&"discovery"`), `BED_MARKER`
  (`"object:bed"`), `MET_PUPPY_FLAG` (`"day1.met_puppy"`), `DISCOVERED_FLAG_PREFIX` (`"puppy.discovered."`), `OWNER_EXTERNAL`,
  `OWNER_DISCOVERY`, `OWNER_HOMECOMING`.
- Signal: `pose_changed(pose: String)`. Fires once per real change, after `get_pose()` already returns it.
- Exports: `pose_cue_enabled: bool = true`, `leash_line_enabled: bool = true` (art's switches; the dog drives each node's `visible`).
- Fields: `needs: NeedsData`, and the injectables `ui: Node`, `state: PuppyState` (default `GameState.puppy`), `memory: NpcMemory` (built on
  first use), `encounter_probe: Callable`, `leash_state: Object` (default the `GameState` autoload). All default null or empty.
- Methods:
  - `get_pose() -> String`
  - `get_rest_toward() -> Vector2i`
  - `play_homecoming() -> String`
  - `kneel() -> bool`
  - `get_kneel_cooldown() -> float`
  - `refresh_leash_line() -> void`
  - `get_leash_anchor() -> Node2D`
  - `is_leash_line_visible() -> bool`
  - static `recognition_subject(name_text: String) -> String`
- Private, but part of the lane's behavior: `_encounter_active()`, `_new_behavior_allowed()` (the one guard every new behavior asks first),
  `_react_to_discovery(target)` (private on purpose: there is no public discovery API).
- Code-built child nodes: `PoseCue` (`ColorRect`, 16 by 8 at (-8, 0)) and `LeashLine` (`Node2D`). `Body`, `GridMover`, `FacingIndicator`
  and `Emote` are untouched.
- New listeners: `Events.player_moved` (walking Energy), the player's `GridMover.step_started` (step-start sampling, D-063), the dog's own
  `_unhandled_input` for `interact` (kneel). The existing `Events.interaction_requested` listener now sends a node in group `discovery`
  down the discovery path, and every other target down the notice path exactly as before.
- Hold semantics: `hold()` while one of this lane's own sequences (discovery, homecoming) holds the puppy now **takes the hold over** (the
  sequence is cancelled and never releases it). A `hold()` while already held externally is still a full no-op. `release()` also
  clears sequence state and a homecoming pose. A scene change releases an internal hold and leaves an external one HELD, as before (D-064).

**`scripts/puppy/puppy_brain.gd`**
- `set_conditions(stressed: bool, tired: bool)`, `is_stressed()`, `is_tired()`, `set_lie_down_after(seconds) -> bool`,
  `get_lie_down_after() -> float`, `DEFAULT_LIE_DOWN_AFTER_S` (2.5).
- Action `{"type": "lie_down"}`, activity `lie_down`, describe key `idle_lie_down`. Stressed in IDLE: the idle action is `face_leader` whatever
  the flavor and the idle emote is `uneasy`. Tired in IDLE: one `lie_down` after the delay, after any sniff in flight finishes.
- static `choose_investigate_cell(grid, dog_cell, leader_cell, excluded, actor, target_cell) -> Vector2i`: the discovery's one step (a cell
  the idle sniff may use that is strictly closer to the target). `choose_sniff_cell` behaves as before.
- `react(kind)` now accepts `BehaviorData.DOG_EMOTE_KINDS`. With both flags false the brain behaves exactly as in puppy-m1.

**`scripts/puppy/behavior_data.gd` and `data/puppy/behavior.json`** (the DOG_EMOTE_KINDS split)
- `EMOTE_KINDS` and `is_emote_kind()` **stay `["curious", "excited", "uneasy"]`**. The encounter lane validates its cue emotes through them
  (its tests use `happy` as an unknown kind), so changing them would break its validation.
- New: `DOG_EMOTE_KINDS` (adds `happy` `<3` and `sleepy` `z`) with `is_dog_emote_kind()`, used by `get_emote()`, `react()` and the `emotes`
  section; `FLAVOR_EMOTE_KINDS` with `is_flavor_emote_kind()` (a temperament's `reaction_emote` is still one of the old three);
  `KNEEL_LISTS` (`text`, `cooling`), `KNEEL_KEYS` (`curious`, `cautious`, `playful`, `default`), `get_kneel_text(temperament_id, dog_name)`
  and `get_kneel_cooling(temperament_id, dog_name)`. `DESCRIBE_KEYS` gains `idle_lie_down`, `react_happy`, `react_sleepy`, `pose_lie_down`,
  `pose_sit`. `SECTIONS` gains `kneel`.
- `behavior.json` gains `emotes.happy`, `emotes.sleepy`, the five describe lines and a `kneel` section: `text` and `cooling`, each with the four
  keys, each line containing `{name}` and no number. A missing or wrong `kneel` section falls back to the built-in defaults with an error naming
  the file (D-027). Every old key and default is unchanged.

**New files** (each with its `.uid`, each header comment is the contract)
- `scripts/puppy/puppy_needs.gd` (`PuppyNeeds`, pure static rules): `update_levels(prev, stress, energy, data)`, `walk_cost(scene_id, data)`,
  `discovery_plan(confidence, stressed, temperament_id, data)`, `kneel_relief(bond, data)`, `recognition(level, data)`,
  `homecoming(stress, energy, temperament_id, data)`.
- `scripts/puppy/needs_data.gd` (`NeedsData`, a D-027 loader like `BehaviorData`): `load_default()`, `load_file(path)`, `from_data(dict, source)`,
  `get_errors()`, `get_threshold`, `get_energy`, `get_outdoor_scenes`, `get_discovery`, `get_watch_s`, `has_watch_s`, `get_watch_s_all`,
  `get_kneel`, `get_recognition`, `get_homecoming`, static `is_snake_case`. Accessors return copies.
- `scripts/puppy/dog_path.gd` (`DogPath`): `shortest_path(grid, from, goals, actor, avoid, max_steps)`, a deterministic breadth-first search.
- `scripts/puppy/leash.gd` (`Leash`): `attach(state)`, `detach(state)`, `is_attached(state)`, `FLAG` (`leash.attached`), `COLLECTED_FLAG`.
- `scripts/puppy/leash_line.gd` (`LeashLine`): the code-built child, `NODE_NAME` `"LeashLine"`, `refresh()`, `get_end()`.
- `data/puppy/needs.json`.

**`data/puppy/needs.json` shape** (all numbers provisional, A-026; keys starting with `_` are comments)

| Section | Keys (shipped value) |
|---|---|
| `thresholds` | `stress_high` 50, `stress_clear` 40, `energy_low` 30, `energy_clear` 40 |
| `energy` | `walk_cost_per_step` 0.15, `outdoor_scenes` `["neighborhood"]`, `lie_down_after_s` 2.5 |
| `discovery` | `go_confidence_min` 40, `confidence_gain` 2, `watch_s` `{curious 0, playful 0.4, cautious 1.5}`, `max_total_s` 6 |
| `kneel` | `stress_relief` 8, `bond_scale` 1.0, `cooldown_s` 20, `range_cells` 2, `feedback_every_s` 4 |
| `recognition` | `radius_cells` 3, `rearm_s` 30, `scan_every_s` 0.5 |
| `homecoming` | `max_steps` 8 |

A bad file or key reports through `push_error` and `get_errors()` and falls back per key. Hysteresis rules (`stress_clear` at most
`stress_high`, `energy_clear` at least `energy_low`) are checked across keys.

### Handoff, as built

**Planning chat**
- Record the PD-4 Option A decision in a new owner-decisions spec and update mvp-plan §0 (the plan table and OQ-G16 still list PD-4 as
  pending). `docs/workflow/lanes.md` §11 ends with "The leash's attached state (PD-4, pending) ..." and needs the same update. This lane
  did not edit either.
- Put the two leash calls in the opening-flow and day-flow prompts.
- Ids claimed: D-063 to D-068 and A-026 to A-029, now `active` on `main` (D-061 and D-062 are still on `feat/art-pass-1b`, D-070 to D-072 and A-030, A-031
  came from world-m2). OQ-G14 is resolved, and OQ-G21 and OQ-D18 to OQ-D21 are new. Whoever merges second renumbers (lanes.md §7).

**opening-flow**
- **Call `Leash.attach()` after the leash is collected** (your last task). It returns false and writes nothing if `day1.has_leash` is not true.
  Do not write `leash.attached` yourself, and do not clear `day1.has_leash`.
- The kneel is silent until `day1.met_puppy` is true, so it never collides with `puppy.first_meeting`. Props, NPCs and interact doors in
  front of the player always win over it.
- The temperament draw and the starting stats stay yours. This lane adds no stat or temperament UI (spec 08).
- Keep `Main.get_encounter_director()` when you replace `_ready()`. The dog finds the encounter through it (an ancestor `Main`, or a `Main`
  that is a direct child of the tree root).

**day-flow**
- **Call `Leash.detach()` when the walk is confirmed finished.**
- Call `DogController.play_homecoming()` at the homecoming. It returns the pose id at once (`"lie_down"` or `"sit"`) while the puppy walks to
  its place (at most 8 steps), and `""` when it cannot run, so keep a fallback line. Quote the pose id in the reflection. `release()` ends it.
- Where the player stands matters: a puppy directly behind or above the 16 by 32 player box is hidden in the graybox (visual-check, scenario 5).
  Call it when the puppy has a visible cell beside the player.
- Energy drains 0.15 per outdoor step, so a long walk ends tired. The same thresholds (Stress 50, Energy 30, provisional) drive what the
  player saw on the walk and what the homecoming shows.

**world-m2**
- The contract is unchanged from the published section: group `discovery`, `interaction_id` verbatim, the player's E only, the flag
  `puppy.discovered.<interaction_id>`, Confidence +2 once, from this lane only. world-m2's merged `Discovery` nodes (D-070,
  `neighborhood.discovery.<id>`) follow it, so the flag is `puppy.discovered.neighborhood.discovery.<id>`.
- The branch was cut before world-m2 merged, so the seam was first proven with a fixture `Interactable` in the group `discovery`. After merging
  `main` it was also proven against the real five nodes (first discovery, repeat, three interruptions) in `tests/puppy/test_puppy_m2_boot.gd`.

**art** (`docs/lanes/art.md` has the findings from the visual check)
- Interface as published: `get_pose()`, `pose_changed`, `POSES`, `get_rest_toward()`, `pose_cue_enabled`, `leash_line_enabled`, the `happy` and
  `sleepy` kinds in `DOG_EMOTE_KINDS`. Open item: the final bed anchor (A-028, OQ-D18).

**encounter** (no change needed)
- The puppy is not held for the whole encounter, so this lane reads `EncounterDirector.is_active()` and suspends its new behavior (D-063).
  The encounter keeps its holds, its Energy cost and its Q.
- A `hold()` that arrives while a discovery or the homecoming holds the puppy takes the hold over, and this lane never releases it (D-064).
- `scripts/encounter/encounter_controller.gd` `_style_emotes` backs the dog's emote outdoors during an encounter. Indoors nothing does.

### Assumptions (pointers)

All in `docs/DECISIONS.md`, `active` (merged in PR #11):
- **D-063:** suspension through `EncounterDirector.is_active()`, step-start sampling.
- **D-064:** hold ownership.
- **D-065:** the discovery contract and the once-only reward.
- **D-066:** proximity kneel with rate-limited feedback.
- **D-067:** poses, `PoseCue`, the `DOG_EMOTE_KINDS` split and the homecoming.
- **D-068:** the `Leash` helper and the single-writer flag (owner decision PD-4 Option A).
- **A-026:** the needs numbers are provisional.
- **A-027:** recognition scope and subordination.
- **A-028:** the homecoming bed is the free cell beside it.
- **A-029:** a tired curious puppy may sniff once first.
- **A-014** now points to D-068 for the leash (following is unchanged). **A-020** points to A-027.

### Deferred, not built

- Hesitation at a person or dog that upset the puppy (OQ-G21, A-020, spec 03 §10).
- The final bed anchor (OQ-D18), the `happy` and `sleepy` glyph check against Monogram (OQ-D19).
- Discovery polish (OQ-D20): the playful hop is 3 px, the dog may end facing away. The cautious `?` shows at the spot, not "as it goes"
  (about 0.3 s gap).
- Homecoming emotes read weakly indoors (OQ-D21). art's `EmoteIcon` should cover it. Not fixed here.
- `sit` and `lie_down` look the same in the graybox (one `PoseCue` bar). Real sprites replace it.
- The leash line is short (the dog follows one cell behind) and hidden when the dog is directly behind the player.
- `NeedsData.load_default()` runs once per dog, like `BehaviorData` (caching across dogs is still deferred).
- Off-leash behavior stays post-MVP (OQ-G15).

### Tests (`tests/puppy/`)

New files, with their test method counts:
- `test_needs_data.gd` 27, `test_puppy_needs.gd` 21, `test_brain_conditions.gd` 30, `test_dog_needs.gd` 19, `test_dog_encounter_probe.gd` 22,
  `test_dog_poses.gd` 19, `test_dog_hold_ownership.gd` 16, `test_dog_kneel.gd` 22, `test_dog_discovery.gd` 43, `test_dog_recognition.gd` 23,
  `test_dog_homecoming.gd` 34, `test_dog_path.gd` 10, `test_leash.gd` 17, `test_leash_line.gd` 30, `test_dog_encounter_suspension.gd` 5
  (includes the real director with the puppy unheld), `test_puppy_m2_boot.gd` 6 (the real `Main`, including the discovery contract against world-m2's real nodes: first, repeat and three interruptions).
- Changed (puppy-owned): `test_behavior_data.gd` (the dog kinds, the kneel section, the unchanged old kinds) and `test_puppy_brain.gd` (the
  describe-key reachability test loops `DOG_EMOTE_KINDS` and covers `idle_lie_down`; the two pose keys are a dog override, not a brain output).
- Fixtures: `tests/fixtures/puppy/behavior_bad_kneel.json`, `behavior_kneel_missing.json`, `behavior_kneel_wrong_type.json` (new),
  `behavior_bad_sections.json` and `behavior_bad_values.json` (edited).

### Status

- **Merged to `main`: PR #11, merge commit `6b80934`, 2026-12-07** (the owner approved the merge). T1 to T19 done, one commit each. D-063 to D-068 are `active`; A-026 to A-029 stand as recorded assumptions.
- QA: the Sonnet verifier said SHIP. Codex said NO_SHIP in round 1 and SHIP after one fix round (F1 `lie_down` ends when the encounter starts, F2 the lane's own hold is released on detach and tree exit). Record: `docs/features/puppy-m2/qa.md`.
- Verified on the merged `main` (main checkout, after the import step): **1750 passed, 0 failed.** A single process no longer fits the 120 s alarm (OQ-D16), so it ran as three bounded directory groups:
  `tests/puppy` 487 in 16 s, `tests/encounter` plus `tests/npc` 814 in 98 s, and `tests/core`, `tests/art`, `tests/dialogue`, `tests/world`, `tests/integration` 449 in 10 s (124 s summed).
  A timeout is not a pass. Boot smoke: exit 0, zero `ERROR` lines. Movie-mode visual check: six scenarios, no code bug (`visual-check.md`). Details: `docs/features/puppy-m2/verification.md`.
- **QA follow-ups (non-blocking, not done):**
  - The detach tests keep the dog on its cell and do not place it beyond the leash, so they would not catch a later switch to a different release path.
  - `_encounter_active()` scans the tree root each tick. Kept, because the encounter test fixture (an ancestor `Main` with no director) needs the scan.
  - `test_puppy_m2_boot.gd` mixes real tween time and synthetic tick time and asserts several private fields. It passed 22 of 22 runs (10 under parallel load) after the tick-rate fix.
  - Kneel has no dedicated tests for an interact-trigger door versus a step door, or for the player facing the puppy's own cell (the swap case).
  - Per-file test counts in this file are as of T18 (the directory total is 487).
- **Still open:** the final bed anchor with art (OQ-D18), the `happy` and `sleepy` glyph check (OQ-D19), discovery polish (OQ-D20), weak emotes indoors (OQ-D21), hesitation (OQ-G21), the suite and the alarm (OQ-D16).
- **Next calls:** opening-flow calls `Leash.attach()` and day-flow calls `Leash.detach()` and `DogController.play_homecoming()` (see "Handoff, as built"). Nothing calls them in play yet.

## home-actions (polish pass lane 4): hold lease and action seams in `DogController` (additive, `planned` until the merge)

Opening-owned `HomeActions` needs to know whose hold it is using, so `DogController` gained a small additive API (D-230). `hold()` behaves as before.

- `get_hold_generation() -> int`: bumped on every hold transition (free to held, held to released, owner transfer, scene-change release) and on every `hold()` that arrives while the puppy is already held.
- `acquire_hold_lease(borrow_generation := -1) -> int`: a token > 0 or 0. An unheld puppy is taken with the internal owner `action` (a scene change releases it, a foreign `hold()` transfers it and invalidates the lease). A held puppy is borrowable only when the caller passes the current generation, which the opening records right after its own `hold()`; the token is then borrowed and owns no hold. Any other held state (an encounter, a foreign hold, a touched generation) returns 0.
- `hold_lease_valid(token)`, `release_hold_lease(token)`: release clears the action pose, hop and bob, and releases the hold only if the lease owns it and is still valid; a stale or borrowed token releases nothing.
- `set_action_pose(pose)`, `clear_action_pose()`, `play_hop()`, `play_bob(count, px)`: held only, whole pixels restored exactly; all cleared by a generation bump, release, scene change and tree exit. The lease-owned leash preview shows the line indoors without asserting attachment (the persistent rule, attached and outdoors, is unchanged).
- Tests: `tests/puppy/test_dog_hold_lease.gd`, `tests/puppy/test_dog_action_seams.gd`; `test_dog_with_dialogue.gd` has a small adapted edit.
- The outdoor `kneel()` toast wording is not touched (OQ-D145).

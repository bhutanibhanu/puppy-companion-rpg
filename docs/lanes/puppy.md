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

## puppy-m2 (in progress on `feat/puppy-m2`): published interface and cross-lane calls

_Published 2026-12-03, at design checkpoint 1, **before implementation**, so other lanes can build against it. The text is
final unless this section says otherwise. The design is `docs/features/puppy-m2/design.md`. Read it from any lane with
`git show feat/puppy-m2:docs/lanes/puppy.md`. Nothing below is on `main` until the lane merges. Provisional numbers stay in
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
  `lie_down` are held until the dog is released or the leader moves (idle `lie_down`).
- Excited and uneasy stay reactions: `behavior_changed` and `brain.get_emote_kind()` (`excited`, `uneasy`), unchanged.
- **Two new emote kinds**, `happy` and `sleepy`, join `curious`, `excited`, `uneasy`. `brain.get_emote_kind()` returns them and
  `get_emote_text()` returns the graybox text (`<3`, `z`). Map them in `EmoteIcon` (Kenney emotes: a heart or smile, and the
  sleep bubble).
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
- **Trigger:** the player's E **only** (the dog hears `Events.interaction_requested`). There is no direct-call API and no new `Events` signal. world-m2 removed its extra post-dialogue react call (agreed 2026-12-03). Repeat reactions are allowed, repeat rewards are not.
  The puppy must be placed and following, not held, not in an active encounter, within `follow.leash_max` of the target's first cell.
- **Flag:** `puppy.discovered.<interaction_id>`, a Bool, **written only by the puppy lane, only after a completed investigation**
  (a blocked or cancelled attempt writes nothing and can be retried). It is **not** your `walk.discovered.<id>`. I never read or
  write yours, and you never write mine.
- **Reward:** `confidence +2`, once per id, from the puppy lane. **Do not apply Confidence for a discovery yourself.**

### For day-flow

- Call **`Leash.detach()`** when the walk is confirmed finished.
- Call **`DogController.play_homecoming() -> String`** at the homecoming. It reads `GameState.puppy`, chooses in the plan's order
  (Stress ≥ 50 first: `lie_down` beside the player. Else Energy ≤ 30: `lie_down` at the bed, `sleepy`. Else `sit`, `curious` for a
  curious puppy and `happy` otherwise), walks the puppy there and poses it. It returns the pose id (`"lie_down"` / `"sit"`) so the
  reflection can quote it, or `""` if it could not run. `release()` ends it. Day-flow chooses **when**.
- The same thresholds drive what the player saw on the walk (Stress 50 and Energy 30, provisional).

### For opening-flow

- Call **`Leash.attach()`** after the leash is collected (your last task). Do not write `leash.attached`.
- The kneel to reassure (E within 2 cells, nothing in front) is silent until `day1.met_puppy`, so it never collides with
  `puppy.first_meeting`. Existing prop, NPC and door interactions always win over it.
- The temperament draw stays yours. This lane adds no stat or temperament UI (spec 08).

### For the encounter lane (no change needed)

- The puppy is **not** held for the whole encounter, so this lane reads `EncounterDirector.is_active()` (through
  `Main.get_encounter_director()`) and suspends its new behavior while it is true: no walking Energy, no kneel, no `lie_down`,
  no recognition or discovery reactions. The encounter keeps its holds, its Energy cost and its Q.

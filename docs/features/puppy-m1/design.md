# puppy-m1: dog controller and behavior FSM

_Lane: puppy. Branch `feat/puppy-m1`. Written 2026-11-09 from the lane prompt
(`docs/workflow/lane-prompts.md` §2) and specs 01 §2B/§2C/§5, 02 §4/§5/§7/§9/§11, 03 §10/§14,
04 §5._

## Goal

Replace the foundation's placeholder follower with a reusable dog controller and a small,
deterministic behavior FSM (Follow, Idle with per-temperament flavor, short context reactions,
and an externally driven mode). It is driven by `GameState.puppy` for the player's puppy and by
code for an NPC dog such as Cooper.

## Owner clarifications (2026-11-09, design approved)

These override anything below that disagrees.

1. **Idle movement obeys the grid and the follow constraints.** A sniff step only goes to a cell
   that is in bounds, not solid, not occupied, not a door, not the leader's cell, and that keeps
   the dog within the leash and able to walk back (the bridge cell, item 8). If no such cell
   exists, the idle action becomes stationary (turn toward a neighbor cell and sniff in place).
   The same applies to the step back: if the rest cell was taken, the dog stays and trail-follow
   picks it up on the next leader step.
2. **HELD beats everything autonomous.** In HELD the brain issues no idle actions, and no timer
   or reaction expiry changes the state. A pending idle action (such as the sniff's step back) is
   cancelled on `hold()`. Only `release()` leaves HELD. Release rebinds trail-follow and returns
   to FOLLOW (then IDLE once settled). A dog within the leash walks back through the bridge, and
   only a dog beyond the leash snaps (TrailFollow's existing rule).
3. **React is an overlay, not a replacement.** The brain keeps a base state (FOLLOW, IDLE or
   HELD) and a temporary reaction (kind plus time left). While a reaction runs, `get_state()`
   reports `REACT`, idle actions pause, and following never pauses. When it ends, the dog is back
   in its base state, re-evaluated (FOLLOW if the leader moved meanwhile, still HELD if held).
   `describe()` reports what is visible: the reaction while it runs, else the base state, and for
   IDLE the idle action actually in progress (a sniff that fell back to stationary is described
   as sniffing in place).
4. **Off-leash behavior is a future mechanic and isn't built here.** That covers wandering,
   chasing, fright, running away, and recall training driven by temperament, threats, Bond,
   Confidence, Social Comfort and training. It's recorded in `OPEN_QUESTIONS.md` as a post-MVP
   design idea. The brain stays extensible: base states are an enum plus per-state tick handlers,
   so a later milestone can add states such as `ROAM` and `FLEE` without reworking FOLLOW, IDLE or
   HELD.
5. **Follow feel stays as is** (one cell behind, OQ-D9). Refine after playtesting.

## In scope

1. **Brain (pure FSM).** `scripts/puppy/puppy_brain.gd`, a `RefCounted` with no node, timing or
   global-state dependencies. States:
   - `FOLLOW`: the leader is moving or the trail isn't empty. Trail-follow does the moving.
   - `IDLE`: entered once the leader and dog have been still with an empty trail for
     `idle_delay_s`. Every `idle_look_around_interval_s` (temperament flavor) it asks for one
     idle action. What the action is comes from a new flavor key, `idle_action`:
     - `sniff` (curious): step 1 tile off its rest cell, sniff (emote `?`), then step back.
     - `stay_close` (cautious): no grid movement. Turns to face the leader, now and then `...`.
     - `hop` (playful): a visual hop on the Body (no grid movement), now and then `!`.
   - `REACT`: a timed emote overlay (`react_s`) on top of the base state (see owner
     clarification 3). It never delays following.
   - `HELD`: externally driven. Follow is suspended, and the dog moves only through the hooks.
   Inputs are explicit (`tick(dt, ctx)` with `leader_moving` / `settled`, plus events), and
   outputs are action dictionaries the controller carries out. Every transition is unit-tested
   with no timing.
2. **Controller (thin node).** `scripts/puppy/dog_controller.gd` on the root of the new
   `scenes/actors/dog/dog.tscn` (`GridMover`, `Body` 16×16 ColorRect, `FacingIndicator`, new
   `Emote` Label). It owns a `TrailFollow` and a brain, runs the brain in `_process`, and turns
   actions into `try_step` / facing / hop tween / emote. It keeps the placeholder's public API
   (`follow`, `attach_to_player(router)`, `detach_from_player`, `follow_player`,
   `setup_follow(...)`, `refresh_color(db)`, `get_mover`, statics `read_leash_max`, `fur_color`,
   `door_cells`). `refresh_color(db)` also re-reads the name and temperament from
   `GameState.puppy`.
3. **NPC-dog mode.** `configure(dog_name, temperament_id, color, db)` makes the controller ignore
   `GameState.puppy`. Bind it to any leader with `setup_follow(owner_mover, grid, cell)`. A test
   drives a scripted NPC leader and checks that `GameState` is untouched.
4. **Hooks (mechanism only, not built out).** `hold()` (enter HELD, unbind follow, so no swap
   with the leader), `approach(cell) -> bool` / `retreat(cell) -> bool` (one deterministic step
   toward or away from a cell, HELD only), `release()` (rebind, back to FOLLOW), and
   `react(kind)` (timed emote in any state; kinds `curious` `?`, `excited` `!`, `uneasy` `...`).
   When and why to call them is the encounter and npc lanes' call.
5. **Context reactions (two, presentational only).**
   - **Notice:** on `Events.interaction_requested(target)`, a non-held dog within leash range
     turns toward the target's cell and reacts with its temperament's `reaction_emote`.
   - **Arrival:** after a scene change places the dog, it reacts with the same emote.
6. **`describe() -> String`.** A short observation that matches the current state (FOLLOW,
   IDLE per `idle_action`, REACT per kind, HELD per last hook), with `{name}` filled in, for the
   encounter lane's Q observe. It never mentions numbers, success odds or safety labels (02 §7).
7. **Data.**
   - `data/puppy/temperaments.json`: add `flavor.idle_action` and `flavor.reaction_emote` per
     temperament. `flavor` is a free dictionary in ContentDB, so there's no contract change. The
     existing test against outcome words keeps passing.
   - New `data/puppy/behavior.json` (puppy lane, provisional): timings (`idle_delay_s`, `react_s`,
     `sniff_s`, `hop_px`), emote text per kind, and `describe` text per state. It has its own
     loader `scripts/puppy/behavior_data.gd` following D-027: validate first, built-in defaults,
     and `get_errors()`.
8. **Leash-friendly idle wander.** A 1-tile sniff leaves the dog two steps from the leader's
   cell, so if the player walks off right then, TrailFollow sees a "lost trail" and teleports
   the dog. Fix: an **additive, opt-in** TrailFollow property `bridge_lost_trail: bool = false`
   (plus a pure static `bridge_cell(...)`). When it's on and the trail is lost but within the
   leash, it prepends a free cell next to both the follower and the trail head, so the dog walks
   back instead of snapping. Default `false` keeps today's behavior for every other user. This is
   a cross-lane seam change and goes through the protocol (lanes.md §6).
9. **Boot wiring (listed contract change).** `scripts/core/main.gd`: `PUPPY_SCENE_PATH` → `dog.tscn`,
   and the `PlaceholderPuppy` const and type hints → `DogController`. Calls stay the same
   (`refresh_color(db)`, `attach_to_player(r)`). Update `tests/core/test_main_boot.gd` for it (and
   make its walk assertions tolerant of idle flavor). After that, remove `placeholder_puppy.gd`
   and `.tscn` and move their tests to `tests/puppy/`.
10. **Docs.** `docs/lanes/puppy.md` (assumptions, contract changes, notes for npc and encounter),
    `DECISIONS.md` rows (`planned (puppy-m1)`), `OPEN_QUESTIONS.md` updates,
    `technical-design.md` §3 puppy rows, the lanes.md §10 TrailFollow/controller summary, and
    `DEV_STATUS.md` before ship.

## Out of scope

- Investigating, Observing, Playing, Resting and Seeking-safety states beyond the idle flavors
  and hooks above (01 §5 "introduced incrementally").
- Stat-driven behavior. Reactions to Stress, Confidence or familiarity (02 §9, 03 §10) come
  through `react(kind)` and the HELD hooks from the encounter and npc lanes. No thresholds here.
- Any change to `PuppyState`, stat numbers (`data/balance/puppy.json` `stats`), or ContentDB.
- Leash pickup and visuals (OQ-G14), encounter zones (OQ-D1), real art and animation (art lane).
- Using `UI.bubble` for emotes. The dog has its own `Emote` label: `UI.BUBBLE_BOTTOM` floats
  too high over a 16×16 dog (OQ-D8), and a second `UI.bubble` on one node replaces the first.

## Constraints

- Deterministic: no RNG. The sniff direction cycles through `DIRECTIONS_4` with a per-dog
  counter and skips blocked cells, door cells and the leader's cell.
- Temperament changes only presentation, never success (01 §2C, 02 §11).
- Grid rules: blocked moves only turn, nothing pushes, and the dog never steps into the leader's
  cell (D-020, D-024).
- No `class_name`, no autoloads, no `project.godot` edits (D-004, D-017).

## Acceptance (done when)

- Brain FSM transitions unit-tested: FOLLOW↔IDLE, IDLE→REACT→IDLE, any→FOLLOW on leader
  movement, HELD in and out, the idle action per `idle_action`, and unknown or empty temperament
  falling back to a default flavor.
- Controller tests: the puppy idles when the leader stops, each idle flavor does what it should
  on a grid, the sniff-then-walk-away case walks back with no snap, the hooks work, NPC mode
  leaves `GameState` alone, and `describe()` matches the state.
- The puppy follows through both maps and the door both ways (the boot walkthrough and the
  puppy scene-change test).
- TrailFollow's existing tests are unchanged and green. `bridge_lost_trail` is tested both on
  and off.
- No `PuppyState` contract change. Suite green, boot smoke exit 0 with zero `ERROR` lines.

## Assumptions (reversible, to DECISIONS.md)

- The two context reactions (notice an interaction, arrive in a new scene) and all emote and
  describe text are placeholders (01 §8: personality content is the design team's).
- Idle timings and the hop height are presentational tuning in `behavior.json`, provisional
  (A-002 style).
- Holding the leash changes nothing about following in puppy-m1 (OQ-G14 stays open).
- Follow feel stays as is (trail one cell behind, OQ-D9). That waits for the owner's play check.
- OQ-D10 (swap during encounters): puppy-m1 gives the mechanism (`hold()` unbinds, so there's no
  swap). The encounter lane decides when to use it.

## Risks

- Idle actions add timing to `test_main_boot.gd` walks: a still player for over 2 s lets a
  curious puppy sniff. Mitigation: the walk assertions check "next to the player or on the
  cell it left", or the test sets a temperament with a long interval.
- A parallel lane (dialogue-m1) may also claim D-032+. The second to merge renumbers (lanes.md §7).

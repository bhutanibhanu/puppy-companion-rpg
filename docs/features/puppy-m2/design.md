# puppy-m2: puppy needs, reassurance, recognition, homecoming poses and the leash helper

Plan alignment: mvp-plan @ c22f169 · serves AC-2, AC-9 · beats 1, 2, 4 · pending: none for this lane (PD-4 was answered at checkpoint 1, Option A; the plan table still lists it as pending until the planning chat records it in a new owner-decisions spec)

_Lane: puppy. Branch `feat/puppy-m2`, worktree `../puppy-companion-rpg-puppy-m2`. Status: **approved by the owner with amendments (checkpoint 1, 2026-12-03), amendments applied below. Waiting for checkpoint 2 (progress.md).** Built in T1 to T17: see "As built (differences from this design)" at the end._
_Sources read: CLAUDE.md, `mvp-plan.md` (all), specs 01 (§2C, §5, §7, §8), 02 (§7, §11), 03 (§5, §10), 05 (§2, §5, §6),
06, 07, 08, `lanes.md` (§3, §4, §6, §10, §11), `GAME_DESIGN.md`, `docs/lanes/puppy.md`, `art.md`, `npc.md`, `encounter.md`, the
puppy-m1 design, `docs/features/art-pass-1/design.md` (§5.2, §5.3), DECISIONS A-008, A-014, A-020, D-053, D-058, and the code in
`scripts/puppy/`, `scripts/core/grid_mover.gd`, `interactable.gd`, `player_controller.gd`, `scripts/npc/npc_memory.gd`,
`scripts/encounter/encounter_controller.gd` (lock, hold and release points)._

## 0. Owner decisions at checkpoint 1 (2026-12-03) and where they are applied

| # | Decision | Applied in |
|---|---|---|
| 1 | **PD-4 = Option A.** Collecting the leash attaches it through the puppy-owned helper. opening-flow calls `attach()`. day-flow calls `detach()` when the walk is confirmed finished. `day1.has_leash` keeps meaning "collected". The line shows outdoors. Following is unchanged. | §3, §4.9, §6 |
| 2 | Kneel = **E with the puppy within 2 cells, after `day1.met_puppy`**. Existing prop, NPC and door interactions always take priority. | §4.5 |
| 3 | "Sleeps in its bed" = the free cell beside the bed for now. The final visual anchor is coordinated with art so the finished art convincingly shows resting at the bed. | §4.7, §6 |
| C1 | The puppy is **not** held for the whole encounter. It follows normally while observing and greeting. The new autonomous needs actions, reassurance input, recognition and discovery reactions are explicitly **suspended while the encounter is active**, and walking Energy is not charged then. Tested with the puppy unheld. | §4.1a, §8 |
| C2 | Discovery sequences have **explicit ownership and cancellation**: a foreign `hold()` stops the sequence without it ever releasing that hold. Interruptions, scene changes and failed movement are covered. | §4.4 |
| C3 | Discovery Confidence is awarded **once, after a completed investigation**. A blocked or cancelled attempt earns nothing. The **target-id, trigger and flag contract for world-m2 is published before implementation.** | §4.4, §6 |
| C4 | Pressing E during the kneel cooldown gives **brief, rate-limited, non-numeric feedback**, and changes no stat and no Bond. | §4.5 |
| C5 | **Publish `get_pose()` / `pose_changed`, the `happy` / `sleepy` emotes and `PoseCue` handling for art now.** | §6, `docs/lanes/puppy.md`, `docs/lanes/art.md` |
| C6 | Thresholds and costs stay provisional. Balanced starting stats preserved. No normal-game stat or temperament UI. **Recognition stays within its existing scope.** | §2, §4.1, §4.6 |
| C7 | Record the leash decision and the cross-lane calls in the handoff for planning, opening-flow and day-flow. | §6, `docs/lanes/puppy.md` |

## 1. Goal

Make the puppy's condition and relationships **visible in how it behaves**, for the moments the outing needs and no more
(06 §1, mvp-plan §4 "Puppy behavior, only what the outing needs"):

1. **Stress** outside encounters: a stressed puppy stays close, shows `...` and explores less while idle.
2. **Energy** outside encounters: it drains on the walk. A tired puppy lies down when idle.
3. **Confidence** at discoveries: how willingly it goes to investigate (a curious puppy goes out to sniff, a cautious one
   watches before going).
4. **Kneel to reassure:** E near your puppy lowers Stress, with a cooldown and no Bond (PD-2 cut item 3).
5. **Recognition emote** for familiar people and dogs, from npc-m2's familiarity (PD-2 cut item 1).
6. **Homecoming poses** that follow Stress, then Energy, then temperament (AC-9).
7. **The leash helper** `attach()` / `detach()` / `is_attached()` and the outdoor leash line (PD-4, Option A).

Success: AC-2 (each temperament responds visibly differently at discoveries) and AC-9 (the homecoming matches the puppy's
current Stress and Energy), both checkable in play and by tests.

## 2. Scope

### In scope

| # | Item | Where |
|---|---|---|
| 1 | Pure rules: need levels with hysteresis, walk energy cost, discovery plan, kneel relief, recognition mapping, homecoming choice. All thresholds in data. | `scripts/puppy/puppy_needs.gd`, `needs_data.gd`, `data/puppy/needs.json` (new) |
| 2 | Brain additions: `stressed` and `tired` conditions, the `lie_down` idle activity, the `happy` and `sleepy` emote kinds (in `DOG_EMOTE_KINDS`, not `EMOTE_KINDS`). | `puppy_brain.gd`, `behavior_data.gd`, `behavior.json` |
| 3 | Controller additions: walk energy drain, discovery investigation, kneel, recognition scan, poses, homecoming, encounter suspension. | `dog_controller.gd` |
| 4 | Leash helper and the outdoor leash line. | `scripts/puppy/leash.gd`, `leash_line.gd` (new) |
| 5 | Lane docs, DECISIONS rows (`planned (puppy-m2)`), OPEN_QUESTIONS, DEV_STATUS. | `docs/` |

### Out of scope (and who owns it)

| Not here | Owner / reason |
|---|---|
| Stat, meter or temperament UI of any kind | Spec 08 §1: raw stats and temperament controls are debug-only. This lane adds **none** to the normal game. The F3 overlay and Q's `describe()` are the existing channels. |
| Drawing the temperament, or changing starting stats | opening-flow draws it once at creation (08 §2, mvp-plan §5). `data/balance/puppy.json` `stats` stays as is (bond 50, confidence 50, social comfort 50, energy 100, stress 0 = the provisional balanced start, 08 §4). |
| Stress and Energy inside the encounter, tier cues, the encounter's Energy cost | encounter lane (D-058). This lane stays out of the way while it is active (§4.1a). |
| Discovery content (props, dialogue, `walk.discovered.<id>`) | world-m2. This lane only reacts to a discovery the player interacts with (§4.4, §6). |
| The reflection text, the end-of-walk prompt, saving stats, deciding when to call the homecoming | day-flow. This lane supplies the **choice** and the poses (§4.7). |
| Dog sprites and pose artwork | art-pass-1 (`Visual`, spec 05 §5). This lane supplies the pose interface (§6). |
| Hesitation at a dog or person that upset the puppy (03 §10, A-020's open concern) | Not built. Recognition only shows recognition (§4.6). Revisit after the playtest, tracked as an open question. |
| Off-leash behavior, wandering, training | Future (OQ-G15). |
| Sniff variants, stressed-dog animations, richer bonding looks | Optional or later (spec 05 §5). |

## 3. PD-4: leash attachment (decided, Option A)

**Decision (owner, 2026-12-03, checkpoint 1):** Option A.
- Collecting the leash **attaches** it, through a **puppy-owned helper**: `Leash.attach()` / `detach()` / `is_attached()`. The
  stored flag **`leash.attached`** is written **only** by the helper.
- **opening-flow calls `attach()`** after the leash is collected (its last task, mvp-plan §7). **day-flow calls `detach()`** when
  the walk is confirmed finished.
- `day1.has_leash` **keeps meaning "collected"** and is never cleared on Day 1 (06 §2.4, A-008).
- The leash line shows **outdoors**. **Following is unchanged** (A-014 stays true for following: the leash adds a line, not a rule).

The other options (B: clip on at the door, C: derived with no flag, D: the leash changes following) are not built. They stay
recorded here only as rejected alternatives. The planning chat records the decision in a new owner-decisions spec and updates
mvp-plan §0 (this lane never edits those, `CLAUDE.md`).

Helper contract (details in §4.9): `attach(state) -> bool` is refused (false, nothing written) if the leash was never
collected (`day1.has_leash` not true), so "attached" always implies "collected". `detach(state) -> bool` is idempotent.
`is_attached(state) -> bool` is a read. The flag is a Bool.

## 4. Design

### 4.1 Rules live in one pure class, data in one file

`scripts/puppy/puppy_needs.gd` is a `RefCounted` with static, deterministic functions (no RNG, no node, D-014).
`scripts/puppy/needs_data.gd` loads `data/puppy/needs.json` the way `BehaviorData` does (validate before use, `push_error`
naming file and key, keep messages in `get_errors()`, a bad key keeps its built-in default, D-027). Every number is
**provisional** (A-002, 04 §5) and marked so in the file. Nothing is shown to the player as a number.

| Section | Keys (provisional values) |
|---|---|
| `thresholds` | `stress_high` 50, `stress_clear` 40, `energy_low` 30, `energy_clear` 40 (hysteresis, so a value on the line doesn't flicker). 50 and 30 are the lines the encounter's tier cues use (D-058). |
| `energy` | `walk_cost_per_step` 0.15 (outdoors only), `outdoor_scenes` `["neighborhood"]`, `lie_down_after_s` 2.5 |
| `discovery` | `go_confidence_min` 40, `confidence_gain` 2, `watch_s` per temperament (curious 0, playful 0.4, cautious 1.5), `max_total_s` 6 (a safety cap) |
| `kneel` | `stress_relief` 8, `bond_scale` 1.0 (relief = `stress_relief × (1 + bond/100 × bond_scale)`, so Bond 50 gives 12, Bond 0 gives 8), `cooldown_s` 20, `range_cells` 2, `feedback_every_s` 4 |
| `recognition` | `radius_cells` 3, `rearm_s` 30, `scan_every_s` 0.5 |
| `homecoming` | `max_steps` 8 (the longest walk to the bed cell), the order and the poses (§4.7) |

### 4.1a Encounter suspension (C1)

The puppy is **not** held for the whole encounter. `encounter_controller.gd` holds it only during staging and a few
checkpoints, and takes the `encounter` input lock only for staging. While observing and greeting the puppy follows normally and
the player walks (`Events.player_moved` keeps firing), so "held" and "locked" are **not** a safe test for "the encounter owns
this". The test is the encounter's own published `EncounterDirector.is_active()` (a controller exists and is live, from the
conversation to teardown; `docs/lanes/encounter.md`).

How the dog asks, without importing encounter code or changing it: `DogController._encounter_active()` calls an injectable
`encounter_probe: Callable`. By default it finds `Main` by walking the dog's ancestors (the first node with a
`get_encounter_director` method), caches it while valid, and returns `director.is_active()`. No director means "not active".

**While `_encounter_active()` is true, this lane's new behavior is entirely suspended** (one guard at the top of each entry
point, one test each):
- `PuppyNeeds` conditions are fed `stressed = false, tired = false`, so no `lie_down` and no stay-close override. The puppy
  shows only its existing temperament idle and the encounter's own cues.
- **No walking Energy drain.** The encounter applies its own Energy through its outcome (`tuning.json`), exactly once.
- **No kneel** (E is silent: the encounter owns E, and no cooldown or feedback is spent).
- **No recognition scan, no discovery reaction.** An investigation already under way is cancelled, and since this lane owns
  that hold, it releases it (§4.4).
- `play_homecoming()` returns `""` and does nothing.

When the encounter ends, everything resumes with no catch-up (no back-charged Energy, nothing queued).

### 4.2 Stress: stays close, shows `...`, explores less (beat 2, AC-9)

`PuppyNeeds.update_levels(prev, stress, energy, data) -> {stressed, tired}` with the hysteresis above. The controller feeds it
`GameState.puppy` each tick (cheap) and passes the result to the brain with `brain.set_conditions(stressed, tired)`.

While `stressed` the brain, in IDLE only:
- uses `stay_close` whatever the temperament's idle action (no sniff wandering, no hop): "explores less while idle",
- shows the **`uneasy` (`...`) idle emote** instead of the temperament's own, on the existing "every second action" cadence.

Following is untouched (it is already one cell behind), so "stays close" is the idle posture and the emote. Temperament still
chooses the **style** at normal stress (08 §3, 01 §2C). `describe()` says what is visible. Nothing shows a number.

### 4.3 Energy: drains on the walk, lies down when idle (beat 2, AC-9)

- **Drain:** each `Events.player_moved` applies `energy −0.15` through `GameState.puppy.apply`, **only when** the puppy is
  attached to the player, is not an NPC dog, is not held, the router's current scene is in `outdoor_scenes`, and the encounter
  is not active (§4.1a). A 200-step walk costs about 30. Indoors nothing drains.
- **Tired:** on at Energy ≤ 30, off at ≥ 40.
- **Lie down when idle:** while `tired`, the IDLE handler replaces idle actions with one `lie_down` action after
  `lie_down_after_s` (2.5 s). The puppy lies down in place (no grid move), shows a `sleepy` emote ("yawns") for `react_s`,
  and stays down **until the leader moves** (the existing disturbance rule returns it to FOLLOW). An unfinished sniff finishes
  first. A rested puppy never lies down.
- Recovery at home is **not** new: the existing bed and food dialogue effects already move Energy (A-009).

### 4.4 Confidence at discoveries (beat 2, AC-2, C2, C3)

#### Published contract for world-m2 (written before implementation, in `docs/lanes/puppy.md` and requested in `docs/lanes/world.md`)

| Part | Contract |
|---|---|
| **Target** | A discovery is an `Interactable` node (scripts/core/interactable.gd) that world-m2 puts in the group **`discovery`** (`groups=["discovery"]` in its `.tscn`, no code). |
| **Target id** | Its **`interaction_id`**, used verbatim. It must be non-empty and unique among discoveries. The existing dotted style (`neighborhood.bird_bath`) is fine. The puppy lane treats it as an opaque string and never parses it. |
| **Trigger** | **One path only: the player's E on it.** The dog hears `Events.interaction_requested(target)` (as for the notice reaction today). There is **no public direct-call API** and no new `Events` signal. world-m2 makes no extra call after its dialogue (agreed with world-m2, 2026-12-03). The puppy must be placed and following (not held, not an NPC dog), the encounter must not be active, and the target's first cell must be within `follow.leash_max` of the dog. |
| **Reaction** | The reaction starts (watching, or going) or nothing happens and nothing is recorded. A discovery with no valid cell or id is ignored with a warning. **Repeat reactions are allowed** (every E on a discovery may react again), **but a repeat never repeats the reward** (the flag below). |
| **Who owns what** | **world-m2 owns the visit flags (`walk.discovered.<id>`) and the dialogue. The puppy lane owns the investigation behavior and the once-only Confidence reward** (`puppy.discovered.<id>`). Neither reads or writes the other's flag. |
| **Flag** | **`puppy.discovered.<interaction_id>`**, a Bool `true` in `GameState.flags`, **written only by the puppy lane**, **only once the investigation has completed** (below). Read it to know the puppy has investigated. world-m2's own `walk.discovered.<id>` is a different flag that world-m2 writes (through its dialogue effects) and the puppy lane **never reads or writes** it. The two never block each other. |
| **Reward** | `confidence +2` through `GameState.puppy.apply`, once per id, at the moment the flag is written. |
| **What world-m2 must not do** | Apply Confidence for a discovery itself. Rename an id after it ships. |

#### Decision (pure, `PuppyNeeds.discovery_plan(confidence, stressed, temperament_id, data)`)

- **Stats decide how readily** (08 §3, mvp-plan §5): it **goes** when `confidence ≥ 40` and it is **not stressed**, else it
  **only watches**. The same line for every temperament.
- **Temperament decides the style:**

| Temperament | Watching | Then (when it goes) |
|---|---|---|
| curious | turns to the discovery, `?` | goes at once (0 s) |
| playful | turns, `!`, a hop | goes after 0.4 s |
| cautious | turns, `...`, stays at your feet | goes after 1.5 s, `?` as it goes |

This is the visible AC-2 difference, and no temperament can fail: a cautious puppy at normal Confidence still goes, a bold puppy
that is stressed only watches. A watch-only reaction does nothing else (no stat, no flag, no sequence).

#### The sequence, its owner, and how it ends

The existing HELD machinery does the moving (`approach`, `retreat`), so there is no new movement code, but the hold is
**owned**. The controller tracks `_hold_owner` (`""`, `"discovery"`, `"homecoming"`, `"external"`) and a monotonically increasing
`_seq_id` that every scheduled step checks, so a stale timer or step can never act after the sequence ended.

Steps: owner = `discovery` → turn toward the discovery and show the emote → wait the style delay → `approach(cell)` (one step,
onto a free cell within 2 of the player, the same rule as the idle sniff, so it can always walk back) → on `step_finished`, sniff
for `sniff_s` → **completed: write the flag and apply the Confidence (once)** → `retreat` to the rest cell → `release()` (only if
the owner is still `discovery`).

**Every way the sequence can end, and what it does** (each is a test in `test_dog_discovery.gd`):

| Interruption | Result |
|---|---|
| Another system calls **`hold()`** while discovery holds the puppy | Ownership moves to `external`, the sequence is cancelled (`_seq_id` bumped), **the hold is kept**, and discovery never releases it. The held action is reset to `hold`. No reward if not yet completed. |
| Another system calls **`release()`** | The sequence is cancelled and the puppy is released as that caller asked. Nothing later touches it. |
| `setup_follow()` / `follow_player()` (an explicit re-bind) | Ends the hold as today (`_end_hold`), and the sequence is cancelled. |
| **Scene change** (router `scene_changed`) while the sequence runs | Cancelled, and since discovery owns the hold it **releases** it before the normal scene-change placement, so nothing stays HELD into the next world. No reward. |
| **Failed movement:** `approach` finds no free cell or the step is refused, or the dog never reaches the cell within `max_total_s` | The attempt ends as **blocked**: no reward, no flag, the puppy is released, and the player can try again (the flag is not set). It shows a short `curious` shrug, never an error. |
| The player leaves the leash, or the leader is freed | Cancelled, released, no reward unless the sniff had already completed. |
| The encounter becomes active (§4.1a) | Cancelled, released (this lane's own hold), no reward unless completed. |
| The dog leaves the tree or is freed | Cancelled with the tween and timers; nothing fires afterward. |
| A second E on a discovery while one sequence runs | Ignored. |
| A repeat of an already-flagged discovery | The reaction plays, the Confidence is **not** awarded again. |

**Reward timing (C3):** the Confidence and the flag are written in **one synchronous block**, at the end of the sniff, and only
if the sequence is still the live one. A cancel after that point still keeps the reward. A cancel before it gives nothing.

### 4.5 Kneel to reassure (beat 2/4, PD-2 cut item 3, C4)

**Input (owner decision 2):** **E, with the puppy within 2 cells of the player, after `day1.met_puppy`**. Facing the puppy and
pressing E can't work as written because walking into the idle puppy swaps places (D-024, `GridMover._try_swap`). Read in
the dog's own `_unhandled_input`, only when **all** of these hold: the `interact` press is not an echo and not yet handled,
input is unlocked, the player's mover is idle, the puppy is placed, following and not held, it is the player's puppy (not an NPC
dog), and the encounter is not active.

**Priority:** the kneel acts **only if** `Interactable.find_at(world, player_cell + facing)` finds **nothing**. A prop, an NPC or
an interact-trigger door in front of the player **always wins** and the kneel does nothing. Either input order is safe: if the
player's controller handles the press first, it is already marked handled; if the dog sees it first, it declines.

**Effect:** `PuppyNeeds.kneel_relief(bond, data)`: `stress −8 × (1 + bond/100)`, clamped by `PuppyState`. **No Bond and no
other stat.** One cooldown of 20 s per puppy, advanced by `tick(dt)` (deterministic in tests). At Stress 0 the puppy still
wags and the cooldown still starts.

**Cooldown feedback (C4):** E during the cooldown does **not** look broken:
- the puppy turns to the player and the toast shows one short, non-numeric line (data, `behavior.json` `kneel.cooling`):
  *"Biscuit is calm and content for now."* (variants by temperament),
- at most **one such line every `feedback_every_s` (4 s)**, so repeated presses are silent, not a spam,
- **no stat changes, no Bond, no cooldown extension** (the cooldown timer is not reset by a press), no `happy` emote.

**Gate:** before `day1.met_puppy` the press is silent (it is opening-flow's first-meeting moment, A-011).

**What the player sees** (all placeholder text, owner-reviewed in the PR, 01 §8): the puppy turns to you and shows a `happy`
emote, and a one-line toast by temperament (`behavior.json` `kneel.text`): curious *"Biscuit sniffs your hand, then leans in."*,
cautious *"Biscuit settles against your knee."*, playful *"Biscuit wiggles all over and licks your chin."* The player's kneel
pose is **text-only** (spec 05 §5 fallback). The toast is non-blocking and takes no lock.

### 4.6 Recognition emote (beat 2, PD-2 cut item 1, C6)

**Scope, unchanged from the plan: "a recognition emote for familiar people and dogs (npc-m2 familiarity)". Nothing else.**
Every 0.5 s (while attached, placed, not held, not an NPC dog, encounter not active) the dog scans the world's `Actors` for NPC
people (`get_npc_id()`) and NPC dogs (`npc_mode` DogControllers) within **3 cells** (Manhattan). A person's subject is its NPC id,
a dog's is its snake_cased name (`emma`, `cooper`, as npc-m2 publishes). The level is the highest
`NpcMemory.get_familiarity(record, subject)` across `GameState.npcs`. **Read-only:** this lane never writes memory.

| Familiarity | Shows |
|---|---|
| `comfortable` | `happy` |
| `met` | `curious` (`?`) |
| `unfamiliar` or no record | nothing |

Once per subject per sighting: it re-arms only after the subject has been out of range, plus `rearm_s` 30. The notice and
discovery reactions take priority. **Not built:** any hesitation or avoidance toward a person or dog that upset the puppy
(the earlier draft's `...` row for an open concern is removed). Cut first under PD-2 if the schedule slips: one controller
method and one data section.

### 4.7 Poses and the homecoming (beat 4, AC-9, owner decision 3, C5)

**Three pose ids**, the vocabulary the art lane's `Visual` maps to sprites: `stand` (art picks walk or idle by movement),
`sit`, `lie_down`. Excited and uneasy stay the emotes and reactions that already exist, and the new `happy` and `sleepy` emotes
cover the rest, so **no sprites beyond the required six poses** (spec 05 §5) are needed.
- `get_pose() -> String` and the signal `pose_changed(pose)` publish it. `pose_changed` fires only on a real change.
- `lie_down` while the idle `lie_down` activity runs (§4.3) or while a homecoming plan says so. `sit` only from a homecoming plan.
- **`PoseCue`:** a code-built `ColorRect` child (no `.tscn` edit, `Body` untouched) that draws a flat dark bar over the lower half
  of the body in the graybox, **visible only while the pose is not `stand`**. **Handling for art:** set the exported
  `pose_cue_enabled` to `false` on the dog (for example in `Visual._ready`) and `PoseCue` is never shown and never re-shown.
  Do not hide it with `visible` yourself, because the dog drives `visible`. The node name `PoseCue` stays.

**Homecoming choice (pure, `PuppyNeeds.homecoming(stress, energy, temperament_id, data)`), in the plan's order (mvp-plan §3 beat 4):**

| Order | When | Pose and place | Emote |
|---|---|---|---|
| 1 | Stress ≥ 50 | `lie_down`, beside the player ("curls up near you") | none |
| 2 | else Energy ≤ 30 | `lie_down`, **at the bed** ("sleeps in its bed") | `sleepy` |
| 3 | else curious | `sit`, beside the player | `curious` |
| 3 | else cautious or playful | `sit`, beside the player | `happy` |

The thresholds are the same as §4.2 and §4.3 with no hysteresis (a fresh decision), so what the player sees on the walk and at
home agree. Temperament only chooses within row 3 (the style) and never overrides rows 1 and 2.

**The call (day-flow's):** `DogController.play_homecoming() -> String` reads `GameState.puppy`, chooses, then holds the puppy
(owner `homecoming`: no swap, no autonomous action), walks it to its place one step per `step_time`, then poses it and shows the
emote. It returns the pose id so day-flow can quote it in the reflection. Returns `""` and does nothing when the puppy is
unplaced, an NPC dog, or the encounter is active. `release()` stands it up. day-flow chooses **when** to call it.

**The bed (owner decision 3):** the temporary resting place is the **free cell beside the `object:bed` marker** (the bed tile
is solid, so standing on it would break the grid contract). With no bed marker or no path it falls back to beside the player.
**For art to anchor the finished presentation at the bed:** `get_rest_toward() -> Vector2i` returns the unit direction from the
puppy's cell to the bed while it rests there, else `Vector2i.ZERO`. art's `Visual` can use it to nudge or overlap the sprite
onto the bed, face it, and sort it correctly. The **final anchor (offset, facing, draw order) is decided with art**, tracked as an
open coordination item in `docs/lanes/art.md` and DEV_STATUS. This lane changes nothing about the grid cell it uses.

### 4.8 `describe()` (Q on your own puppy)

New keys, all observations with no numbers (spec 02 §7): `idle_lie_down`, `react_happy`, `react_sleepy`, `pose_lie_down`,
`pose_sit`. A homecoming pose describes itself, so Q at home reads what the puppy is doing. Q outside an encounter on the player's
puppy stays the existing observe path (the encounter owns Q while it is active, `docs/lanes/encounter.md`); this lane adds no new
Q handling.

### 4.9 The leash helper and the line (Option A)

**Helper:** `scripts/puppy/leash.gd`, a `RefCounted` with static functions, `FLAG := "leash.attached"`.

| Call | Behavior |
|---|---|
| `Leash.attach(state = GameState) -> bool` | Writes `leash.attached = true`. **False and nothing written** if `day1.has_leash` is not true (never collected), or the flag is already true (idempotent, no error). |
| `Leash.detach(state = GameState) -> bool` | Writes `leash.attached = false`. True if it changed, false if it already was off. **Never touches `day1.has_leash`.** |
| `Leash.is_attached(state = GameState) -> bool` | Read. Anything but a Bool `true` is "not attached". |

`leash.attached` is a Bool in `GameState.flags`, so it is saved with the flags (07 §1) and cleared by `new_game()`. **Only
`leash.gd` writes it**: a test scans `scripts/` for the literal and fails if any other file writes it. This lane's own code
(controller, line) only reads it through `is_attached`.

**The line:** `scripts/puppy/leash_line.gd`, a code-built `Node2D` child named `LeashLine` on the player's puppy (no `.tscn` edit).
It draws a thin dark line from the puppy to the player's actor each frame, **only when** `Leash.is_attached()`, the puppy is
placed and not an NPC dog, and the router's current scene is in `outdoor_scenes`. It reads `follow.get_leader()`, never moves
anything, and never touches occupancy. **Following is unchanged** (no `leash_max`, trail or swap change). art can restyle or hide
it later (`pose_cue_enabled`-style switch `leash_line_enabled`, §6).

## 5. Public API added (all additive, `dog_controller.gd` is a lanes.md §4 seam)

| Where | Addition |
|---|---|
| `DogController` | `POSES`, `get_pose()`, signal `pose_changed(pose)`, `pose_cue_enabled`, `leash_line_enabled`, `get_rest_toward()`, `kneel() -> bool` (also driven by E), `get_kneel_cooldown() -> float`, `play_homecoming() -> String`, injectable `ui`, `state` (`PuppyState`, default `GameState.puppy`), `memory` (`NpcMemory`), `encounter_probe` (`Callable`) |
| `PuppyBrain` | `set_conditions(stressed, tired)`, action type `lie_down`, activity `lie_down`, the new describe keys |
| `BehaviorData` | **`DOG_EMOTE_KINDS`** (the original three plus `happy` and `sleepy`) with `is_dog_emote_kind()`. `EMOTE_KINDS` stays the original three (the encounter lane validates through it). `DESCRIBE_KEYS` gain the keys in §4.8, and a `kneel` section is added |
| New | `PuppyNeeds`, `NeedsData`, `data/puppy/needs.json`, `Leash`, `LeashLine` |

NPC dogs (`npc_mode`) never run any of this (no drain, kneel, recognition, discovery reaction or leash line), exactly like the
notice reaction today. Nothing in `scripts/core/` changes. `project.godot` is untouched. No autoload is added. No `.tscn` is
edited (every new node is built in code), so art-pass-1b's `Visual` and hidden `Body` merge cleanly.

## 6. Cross-lane requests, published interface and the handoff (C5, C7)

**Published now** in `docs/lanes/puppy.md` (the canonical text, readable from any lane with
`git show feat/puppy-m2:docs/lanes/puppy.md`) and requested in `docs/lanes/art.md` and `docs/lanes/world.md`.

| To | What | Contract change? |
|---|---|---|
| **art** (`docs/lanes/art.md`) | `get_pose()` / `pose_changed` and the three pose ids, `get_rest_toward()`, the `happy` and `sleepy` emote kinds (graybox text `<3` and `z`, map them in `EmoteIcon`), `pose_cue_enabled` and `leash_line_enabled`. Open coordination item: **the final bed anchor**. I keep every node name, make no `.tscn` edit, and never change `Body`'s position or size. | Additive emote kinds in `behavior.json` (puppy-owned). Listed in `puppy.md` and `art.md`. |
| **world-m2** (`docs/lanes/world.md`) | The discovery contract in §4.4: group `discovery`, `interaction_id` as the id, trigger, flag `puppy.discovered.<id>`, no Confidence from world. | No. |
| **opening-flow** | **Call `Leash.attach()` after the leash is collected** (its last task, mvp-plan §7). Do not write `leash.attached` yourself. `day1.has_leash` stays "collected". The kneel is off until `day1.met_puppy`. | No (a call, not a change). |
| **day-flow** | **Call `Leash.detach()` when the walk is confirmed finished.** Call `DogController.play_homecoming()` at the homecoming, use its returned pose id in the reflection, `release()` to end it. | No. |
| **encounter** | Nothing to change. This lane reads only `EncounterDirector.is_active()` through `Main.get_encounter_director()`. The encounter keeps its holds and its Energy cost. | No. |
| **planning chat** | Record the PD-4 decision in a new owner-decisions spec and update mvp-plan §0. Put the two calls above in the opening-flow and day-flow prompts. | n/a |

Listed contract changes (lanes.md §6), each under **Contract changes** in `docs/lanes/puppy.md` and in the PR:
the `dog_controller.gd` additions, `BehaviorData.DOG_EMOTE_KINDS` (with `EMOTE_KINDS` left unchanged), and the new `Leash` helper (the `leash.attached` flag, with its
single writer).

## 7. Assumptions (reversible, recorded in DECISIONS as `planned (puppy-m2)`)

1. All numbers in `needs.json` are provisional (A-002). The thresholds copy D-058 (stress 50, energy 30).
2. Kneel is proximity E (owner decision 2). Making it "face the puppy" would need a core change to the swap rule.
3. "Sleeps in its bed" = the free cell beside the bed, with the final anchor decided with art (owner decision 3).
4. The encounter is detected through `EncounterDirector.is_active()`, found through `Main`. It is the encounter lane's published
   interface, so no encounter change is needed.
5. Recognition reads the highest level across all NPC records for a subject (npc-m3 will place Cooper on Emma's record).
6. `happy` and `sleepy` graybox texts (`<3`, `z`) need a check against the Monogram glyphs.
7. Starting stats unchanged (08 §4).
8. `attach()` refuses when the leash was never collected, so attached implies collected.

## 8. Tests (new files under `tests/puppy/`, suite stays green at every commit)

| File | Covers |
|---|---|
| `test_needs_data.gd` | Loader: defaults, every bad-key and bad-file case, no half-apply. |
| `test_puppy_needs.gd` | Pure: hysteresis both ways, walk cost, discovery plan for each temperament across the Confidence and stress lines, kneel relief by Bond, recognition table, homecoming order (stress beats energy beats temperament), boundary values. |
| `test_brain_conditions.gd` | Stressed overrides idle action and emote, tired lies down after the delay and not before, an unfinished sniff finishes first, leader movement stands it up, HELD ignores both, clearing conditions restores the temperament idle. |
| `test_dog_needs.gd` | Drain only outdoors, attached, not held, not NPC. No drain indoors. No double charge. The `lie_down` pose and `pose_changed` firing once per change. |
| `test_dog_encounter_suspension.gd` | **An active encounter with the puppy unheld** (C1): no drain on `player_moved`, no `lie_down`, no stay-close override, no kneel and no cooldown spent, no recognition, no discovery reaction, an in-flight investigation cancelled and released, `play_homecoming()` returns `""`. Resumes after the encounter ends with no catch-up charge. Includes one case with the **real** `EncounterDirector` and controller from the encounter fixtures, plus the injected probe for the rest. |
| `test_dog_kneel.gd` | Relief and the Bond scaling, cooldown, **no Bond and no other stat**, the gate on `day1.met_puppy`, range 2, a prop, an NPC and an interact door in front each win, locked input, echo and handled events, **the cooldown feedback line is non-numeric, rate-limited, changes no stat, does not extend the cooldown** (C4). |
| `test_dog_discovery.gd` | Each temperament's style, watching vs going by Confidence and stress, the one step stays within the leash, reward once, **no reward for a blocked or cancelled attempt**, the flag only after completion, **a foreign `hold()` mid-sequence keeps that hold and discovery never releases it**, foreign `release()`, `setup_follow`, **a scene change mid-sequence leaves nothing HELD**, failed movement and timeout, the player leaving the leash, the dog freed mid-sequence, a second E ignored, a repeat gives nothing (C2, C3). |
| `test_dog_recognition.gd` | Each familiarity row, once per sighting and the re-arm, no write to memory, NPC dogs and held puppies do nothing. |
| `test_dog_homecoming.gd` | Each row of the table, the walk to the bed and the fallbacks, `get_rest_toward()`, `release()` stands it up, no grid change during a pose. |
| `test_leash.gd` | `attach` refused without `day1.has_leash`, idempotent, `detach` never touches `day1.has_leash`, `is_attached` on junk values, **only `leash.gd` writes the flag** (source scan), the line shows only outdoors and only while attached, following distance and trail unchanged with and without it. |
| `test_puppy_m2_boot.gd` | Integration with the real Main: boot smoke plus a scripted outdoor walk draining Energy, then a homecoming. |

Strict `assert_eq`, every `await` budgeted, injected `UI`/`SceneRouter`, `GameState` restored after each test (CLAUDE.md). Boot
smoke after any scene or boot-adjacent change. A movie-mode capture for the visible parts (stress `...`, lying down, discovery
styles, kneel, homecoming poses, the leash line) before QA.

## 9. Task order

See `progress.md` (the plan for checkpoint 2). Cut order if time slips (PD-2): recognition first, then the kneel. The leash and
the encounter suspension are not cuttable.

## 10. Open items (none block the build)

- The final bed anchor with art (§4.7, owner decision 3).
- `happy` and `sleepy` glyph check (§7.6).
- Hesitation toward a person or dog that upset the puppy is not built (§2). Raise it after the playtest if wanted.

## 11. As built (differences from this design)

Written 2026-12-07 after T1 to T17. Everything else in this document was built as written (every behavior, number and public name above
matches the code unless listed here). The code and `docs/lanes/puppy.md` "puppy-m2 as built" are the truth.

1. **`DOG_EMOTE_KINDS`, not `EMOTE_KINDS` (§2 row 2, §5, §6).** `BehaviorData.EMOTE_KINDS` and `is_emote_kind()` stay the original three
   (`curious`, `excited`, `uneasy`), because the encounter lane validates its cue emotes through them and its test uses `happy` as an unknown
   kind. The dog's five kinds are `DOG_EMOTE_KINDS` with `is_dog_emote_kind()`. A third list, `FLAVOR_EMOTE_KINDS`, keeps a temperament's
   `reaction_emote` to the old three. The published text said "`EMOTE_KINDS` gains `happy` and `sleepy`" and is corrected in `puppy.md` and
   `art.md`. Art reads `brain.get_emote_kind()`, so nothing broke.
2. **Encounter detection has a third source (§4.1a).** Besides the injectable `encounter_probe` and the ancestor `Main`, `_encounter_active()`
   falls back to the **direct children of the tree root** only: a `Main` that is not an ancestor, or an `EncounterController` (a node with
   `is_active()` and `get_session()`). The encounter test fixtures build controllers outside `Main`, so no ancestor has a director there.
   Still no encounter script is loaded and no encounter file changed.
3. **Walking Energy is charged by step start (§4.3, §4.1a).** The dog also samples `_encounter_active()` on every player `step_started`, and a
   step that started while the encounter was active is never charged, even if `player_moved` fires after teardown. The design only checked
   "active now".
4. **Sniff in place (§4.4).** A discovery next to the dog (Manhattan 1 or less) has no closer cell to step to. The design would have ended it as
   blocked. As built, the dog turns toward it and sniffs where it stands (same `sniff_s`, same reward block, no step back). A dog that is not
   adjacent and has no closer allowed cell still ends blocked.
5. **Recognition is subordinate to more than the notice and discovery reactions (§4.6).** A scan runs only while the puppy is not stressed, not
   tired, standing, not in a reaction and showing no idle emote, and nothing is marked recognized while it is blocked, so the emote can show later.
6. **`play_homecoming()` returns at once and is idempotent (§4.7).** It returns the pose id before the walk ends, and a second call while its
   own plan runs changes nothing and returns the same id. A foreign `hold()` takes either sequence's hold over, as designed (§4.4).
7. **Extra public helpers on `DogController`:** `get_leash_anchor()`, `is_leash_line_visible()`, `refresh_leash_line()`, the `leash_state` injectable
   and static `recognition_subject()`. `PuppyBrain` gained `is_stressed()`, `is_tired()`, `set_lie_down_after()`, `get_lie_down_after()` and the
   static `choose_investigate_cell()`. A new pure helper, `DogPath.shortest_path`, serves the homecoming walk. None changes an existing name.
8. **Existing tests changed (puppy-owned).** `tests/puppy/test_behavior_data.gd` and `tests/puppy/test_puppy_brain.gd` loop `DOG_EMOTE_KINDS`
   where they looped `EMOTE_KINDS`, and the brain's describe-key reachability test covers `idle_lie_down` and excludes the two `pose_*` keys (a dog
   override, not a brain output). No other lane's test changed.
9. **Fixtures (§8).** `tests/fixtures/puppy/` gained three JSON fixtures (`behavior_bad_kneel.json`, `behavior_kneel_missing.json`,
    `behavior_kneel_wrong_type.json`) and two were edited (`behavior_bad_sections.json`, `behavior_bad_values.json`), all in T3.
10. **Extra test files (§8).** `test_dog_encounter_probe.gd`, `test_dog_hold_ownership.gd`, `test_dog_path.gd`, `test_dog_poses.gd`,
    `test_leash_line.gd`, `test_brain_conditions.gd` and `test_needs_data.gd` split the design's list further. `test_dog_encounter_suspension.gd` and
    `test_puppy_m2_boot.gd` are as designed.
11. **Test grouping (§8).** The suite is 1640 tests. A full run takes about 115 s of the 120 s alarm, so it was verified as three directory groups
    (owner-authorized for this lane): `tests/puppy` about 12 s, `tests/encounter` plus `tests/npc` about 99 s, and `tests/core`, `tests/art`,
    `tests/dialogue`, `tests/world`, `tests/integration` about 6 s. The counts sum to the full count. A timeout is not a pass.
12. **Visual check (§8, T17).** Six scenarios in movie mode, no code bug (`visual-check.md`). Graybox findings left open: `sit` and `lie_down`
    look the same, the playful hop is 3 px, the dog may end facing away during a discovery, the cautious `?` shows at the spot and not "as it
    goes", and indoor emotes have no dark backing (OQ-D18 to OQ-D21).

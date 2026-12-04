# puppy-m2: puppy needs, reassurance, recognition, homecoming poses and the leash helper

Plan alignment: mvp-plan @ c22f169 · serves AC-2, AC-9 · beats 1, 2, 4 · pending: PD-4 (leash attachment, **not decided; nothing leash-related is built or planned as built until the owner answers, section 3**)

_Lane: puppy. Branch `feat/puppy-m2`, worktree `../puppy-companion-rpg-puppy-m2`. Status: **draft for owner checkpoint 1.**_
_Sources read: CLAUDE.md, `mvp-plan.md` (all), specs 01 (§2C, §5, §7, §8), 02 (§7, §11), 03 (§5, §10), 05 (§2, §5, §6),
06, 07, 08, `lanes.md` (§3, §4, §6, §10, §11), `GAME_DESIGN.md`, `docs/lanes/puppy.md`, `art.md`, `npc.md`, the puppy-m1 design,
`docs/features/art-pass-1/design.md` (§5.2, §5.3), DECISIONS A-008, A-014, A-020, D-058, and the code in `scripts/puppy/`,
`scripts/core/grid_mover.gd`, `interactable.gd`, `player_controller.gd`, `scripts/npc/npc_memory.gd`._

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
7. **The leash helper** `attach()` / `detach()` / `is_attached()` (PD-4, **pending**).

Success: AC-2 (each temperament responds visibly differently at discoveries) and AC-9 (the homecoming matches the puppy's
current Stress and Energy), both checkable in play and by tests.

## 2. Scope

### In scope

| # | Item | Where |
|---|---|---|
| 1 | Pure rules: need levels with hysteresis, walk energy cost, discovery decision, kneel relief, recognition mapping, homecoming choice. All thresholds in data. | `scripts/puppy/puppy_needs.gd`, `needs_data.gd`, `data/puppy/needs.json` (new) |
| 2 | Brain additions: `stressed` and `tired` conditions, the `lie_down` idle activity, the `happy` and `sleepy` emote kinds. | `puppy_brain.gd`, `behavior_data.gd`, `behavior.json` |
| 3 | Controller additions: walk energy drain, discovery investigation, kneel, recognition scan, poses, homecoming. | `dog_controller.gd` |
| 4 | Leash helper. **Blocked on PD-4.** | `scripts/puppy/leash.gd` (not started) |
| 5 | Lane docs, DECISIONS rows (`planned (puppy-m2)`), OPEN_QUESTIONS, DEV_STATUS. | `docs/` |

### Out of scope (and who owns it)

| Not here | Owner / reason |
|---|---|
| Stat, meter or temperament UI of any kind | Spec 08 §1: raw stats and temperament controls are debug-only. This lane adds **none** to the normal game. The F3 overlay and Q's `describe()` are the existing channels. |
| Drawing the temperament, or changing the puppy's starting stats | opening-flow draws it once at creation (08 §2, mvp-plan §5). `data/balance/puppy.json` `stats` stays as is (bond 50, confidence 50, social comfort 50, energy 100, stress 0 = the provisional balanced start, 08 §4). |
| Stress and Energy inside the encounter, tier cues | encounter lane (D-058). This lane **stays out of the way** while the encounter holds the puppy. |
| Discovery content (props, dialogue, `walk.discovered.<id>` flags) | world-m2. This lane only reacts to a discovery the player interacts with (section 4.4). |
| The reflection text, the end-of-walk prompt, saving stats, calling the homecoming | day-flow. This lane supplies the **choice** and the poses (section 4.7). |
| The dog sprites and the pose artwork | art-pass-1 (`Visual`, spec 05 §5). This lane supplies the pose mapping (section 6). |
| Off-leash behavior, wandering, training | Future (OQ-G15). |
| Sniff variants, stressed-dog animations, richer bonding looks | Optional or later (spec 05 §5). |

## 3. PD-4: leash attachment (open decision, for the owner)

**Status: PENDING. I'm building nothing leash-related, and `progress.md` will carry the leash tasks only after the owner answers.**
What exists today: `day1.has_leash` means "collected" and nothing else (06 §2.4, A-008). The house leash dialogue sets it.
There is no leash visual and following ignores it (A-014, OQ-G14). The shared interface already reserves the helper's job
(lanes.md §11 end): opening-flow calls `attach()`, day-flow calls `detach()`, the encounter and visuals read `is_attached()`.

### The plan's recommendation: Option A (clips on when collected)

- The leash **clips on when collected**. A separate stored flag `leash.attached`, **written only by a puppy-lane helper**
  (`Leash.attach()` / `detach()` / `is_attached()`).
- opening-flow calls `attach()` right after the leash is collected (its last task, per mvp-plan §7). day-flow calls
  `detach()` when the walk ends.
- A **leash line** is drawn between you and the puppy **outdoors**. Following is **unchanged**.
- `day1.has_leash` keeps meaning "collected" and is never cleared on Day 1.

### Alternatives and what each costs

| | What it is | Cost | Risk |
|---|---|---|---|
| **A (recommended)** | As above. | One flag and a small helper (about 3 methods) plus tests. The line is a code-built node on the dog (no `.tscn` edit, so no conflict with art-pass-1). opening-flow and day-flow each add **one call** in their own lane. | Two other lanes must remember their call (the helper's tests prove the flag has one writer, but not that the calls are made). If opening-flow forgets `attach()`, there is no leash line outdoors. |
| **B: clip on at the door** | The leash attaches when you step outside with `day1.has_leash` set, and detaches when you re-enter the house. The helper still exists and still owns the flag, but the puppy lane flips it from the scene change itself. | No calls from opening-flow or day-flow, so nothing to forget. One new rule (which scenes count as outdoors, as data). The clipped-on moment is the door, which fits the story ("you clip it on as you leave"). | The state change is implicit, so a later lane that wants the leash on indoors (a house walk) must override it. The "walk ended" moment is "entered the house", which may not match day-flow's end-of-walk confirmation if that prompt comes first. |
| **C: derived, no stored flag** | `is_attached()` is computed: collected and outdoors. No `leash.attached` flag, no `attach()` / `detach()` writers. | Least code, nothing to serialize or keep in step. | Spec 06 §2.4 asks for "separate state with a defined owner". Derived state can't express "unclipped outdoors", which off-leash play (OQ-G15) will need, so the flag would come back later as a change to a shared seam. |
| **D: the leash changes following** | A (or B) plus a tighter leash: a shorter `leash_max` while attached, or visible tension when the puppy falls behind. | Touches `trail_follow.gd`'s tuning (a shared seam, so the contract-change protocol) and reopens OQ-G14 and OQ-D9 (follow feel). Encounter and world tests that rely on the current distances need re-checking, and the encounter's staging uses the same leash distance. | A gameplay-feel decision that the plan chose **not** to make ("following is unchanged"). I'd rather not build it without a design call. |

**My recommendation:** A. It is what the plan, 06 §2.4 and lanes.md §11 already assume, so opening-flow and day-flow need no
new design work. B is the better choice if you would rather not depend on two other lanes making a call, and costs about the
same here.

**Please answer one of A, B, C, D (or describe another).** If A or B, I'll add the helper and the line to `progress.md` as the
last tasks, behind everything else, and I'll write the contract change in `docs/lanes/puppy.md` and in the PR.

Everything in section 4 is independent of this decision. The leash line never affects the other items.

## 4. Design

### 4.1 Rules live in one pure class, data in one file

`scripts/puppy/puppy_needs.gd` is a `RefCounted` with static, deterministic functions (no RNG, no node, D-014).
`scripts/puppy/needs_data.gd` loads `data/puppy/needs.json` the way `BehaviorData` does (validate before use, `push_error`
naming file and key, keep messages in `get_errors()`, a bad key keeps its built-in default, D-027). Every number is
**provisional** (A-002, 04 §5) and marked so in the file.

| Section | Keys (provisional values) |
|---|---|
| `thresholds` | `stress_high` 50, `stress_clear` 40, `energy_low` 30, `energy_clear` 40 (hysteresis, so a value on the line doesn't flicker). 50 and 30 are the same lines the encounter's tier cues use (D-058), so a puppy that looks stressed on the street is the one the encounter treats as stressed. |
| `energy` | `walk_cost_per_step` 0.15 (outdoors only), `outdoor_scenes` `["neighborhood"]`, `lie_down_after_s` 2.5 |
| `discovery` | `go_confidence_min` 40, `confidence_gain` 2, `watch_s` per temperament (curious 0, playful 0.4, cautious 1.5), `sniff_s` (from `behavior.json`) |
| `kneel` | `stress_relief` 8, `bond_scale` 1.0 (relief = `stress_relief × (1 + bond/100 × bond_scale)`, so Bond 50 gives 12, Bond 0 gives 8), `cooldown_s` 20, `range_cells` 2 |
| `recognition` | `radius_cells` 3, `rearm_s` 30, `scan_every_s` 0.5 |
| `homecoming` | the order and the poses (4.7) |

### 4.2 Stress: stays close, shows `...`, explores less (beat 2, AC-9)

`PuppyNeeds.update_levels(prev, stress, energy, data) -> {stressed, tired}` with the hysteresis above. The controller feeds it
`GameState.puppy` each tick (cheap) and passes the result to the brain with `brain.set_conditions(stressed, tired)`.

While `stressed` the brain, in IDLE only:
- uses `stay_close` whatever the temperament's idle action (no sniff wandering, no hop): "explores less while idle",
- shows the **`uneasy` (`...`) idle emote** instead of the temperament's own, on the existing "every second action" cadence.

Following is untouched (it is already one cell behind), so "stays close" is the idle posture and the emote. Temperament still
chooses the **style** at normal stress (08 §3, 01 §2C): the override only applies above the stress line.
`describe()` says what is visible (a new key `idle_stay_close` already exists, plus `react_uneasy`). Nothing shows a number.

### 4.3 Energy: drains on the walk, lies down when idle (beat 2, AC-9)

- **Drain:** while the puppy is attached to the player, not an NPC dog, not held (the encounter owns its own Energy cost) and
  the router's current scene is in `outdoor_scenes`, each `Events.player_moved` applies `energy −0.15` through
  `GameState.puppy.apply`. A 200-step walk costs about 30. Indoors nothing drains.
- **Tired:** `tired` goes on at Energy ≤ 30 and off at ≥ 40.
- **Lie down when idle:** while `tired`, the IDLE handler replaces idle actions with one `lie_down` action after
  `lie_down_after_s` (2.5 s). The puppy lies down in place (no grid move), shows a `sleepy` emote ("yawns") for `react_s`,
  and stays down **until the leader moves** (the existing disturbance rule returns it to FOLLOW and it gets up). An
  unfinished sniff finishes first. A rested puppy never lies down.
- Recovery at home is **not** new: the existing bed and food dialogue effects already move Energy (A-009).

### 4.4 Confidence at discoveries (beat 2, AC-2)

**The seam with world-m2 (a request, not a dependency):** a discovery is an `Interactable` in the group **`discovery`**
(world-m2 adds `groups=["discovery"]` in its `.tscn`, no code). The dog already hears `Events.interaction_requested`
(puppy-m1's notice reaction). If the target is in that group, within the leash, and the puppy is placed and not held, the
dog runs the discovery reaction **instead of** the generic notice. A direct call `react_to_discovery(target)` does the same,
so world-m2 can choose either. Until world-m2 merges, tests use fixture Interactables.

**Decision (pure, `PuppyNeeds.discovery_plan(confidence, levels, temperament_id, data)`):**
- **Stats decide how readily** (08 §3, mvp-plan §5): it **goes** when `confidence ≥ 40` and it is **not stressed**, else it
  **only watches**. The same line for every temperament.
- **Temperament decides the style:**

| Temperament | Watching | Then (when it goes) |
|---|---|---|
| curious | turns to the discovery, `?` | goes at once (0 s) |
| playful | turns, `!`, a hop | goes after 0.4 s |
| cautious | turns, `...`, stays at your feet | goes after 1.5 s, `?` as it goes |

This is the visible AC-2 difference, and no temperament can fail: a cautious puppy at normal Confidence still goes, a bold
puppy that is stressed only watches.

**What "goes" looks like:** the existing HELD machinery, no new movement code. The controller `hold()`s the puppy, turns it,
shows the emote, waits the style delay, `approach(discovery_cell)` takes **one** step (only onto a free cell within 2 of the
player, the same rule as the idle sniff, so it can always walk back), waits `sniff_s`, `retreat`s to its rest cell, and
`release()`s. It aborts and releases if the player moves out of the leash, and **cancels itself if anything else calls
`hold()` or `release()`** (the encounter), so it can never release a hold it doesn't own.

**Reward, once:** when it goes, `confidence +2` is applied once per discovery id. The guard is its own flag
`puppy.discovered.<interaction_id>` in `GameState.flags` (world-m2's `walk.discovered.<id>` is not reused, so the two lanes
can't double-count or block each other). Repeat interactions play the reaction but give nothing. A puppy that only watched
gets nothing and may go next time.

### 4.5 Kneel to reassure (beat 2/4, PD-2 cut item 3)

**Input:** the owner wrote "E on your puppy". That can't mean *face the puppy, press E*: when the player walks into the
idle puppy the two **swap places** (D-024, `GridMover._try_swap`), so the player can never end up facing it. So the kneel is
**E with the puppy within 2 cells and nothing in front of the player**. Two safeguards keep it from stealing other
interactions: it only acts when `Interactable.find_at(world, player_cell + facing)` finds nothing (a prop or NPC in front
always wins), and it only acts when input is unlocked, the player is idle and the puppy is placed and following (so it is
silent during dialogue, the encounter, and a scene change). It is read in the dog's own `_unhandled_input`.

**Effect:** `PuppyNeeds.kneel_relief(bond, data)`: `stress −8 × (1 + bond/100)`, clamped by `PuppyState`. **No Bond, no
other stat.** One cooldown of 20 s per puppy (tick-driven, so tests are deterministic). While cooling down E does nothing
(no stat, no text), so it can't be farmed. At Stress 0 the puppy still wags and the cooldown still starts.
**Gate:** available only after the first meeting (`day1.met_puppy`, A-011), so it never collides with opening-flow's
`puppy.first_meeting` kneel/call/give-space moment.

**What the player sees** (all placeholder, owner-reviewed in the PR, 01 §8): the puppy turns to you and shows a `happy`
emote, and a one-line toast by temperament (data, `behavior.json` `kneel`): curious *"Biscuit sniffs your hand, then leans in."*,
cautious *"Biscuit settles against your knee."*, playful *"Biscuit wiggles all over and licks your chin."* The player kneel
pose is **text-only** (spec 05 §5 fallback). The toast is non-blocking.

### 4.6 Recognition emote (beat 2, PD-2 cut item 1)

Every 0.5 s (while attached, placed, not held, not an NPC dog) the dog scans the world's `Actors` for NPC people
(`get_npc_id()`) and NPC dogs (`npc_mode` DogControllers) within **3 cells** (Manhattan). For each, the subject's level is the
highest `NpcMemory.get_familiarity(record, subject)` across `GameState.npcs` (a person's subject is its NPC id, a dog's is its
snake_cased name: `emma`, `cooper`, as npc-m2 publishes). Read-only: this lane never writes memory.

| Familiarity | Shows | Because |
|---|---|---|
| `comfortable` | `happy` | it knows and likes them |
| `met`, and the record holds an **open concern** | `uneasy` (`...`) | hesitation at a dog or person that upset it (03 §10, A-020) |
| `met` otherwise | `curious` (`?`) | it remembers them |
| `unfamiliar` or no record | nothing | |

Once per subject per sighting: it re-arms only after the subject has been out of range, plus `rearm_s` 30. The notice and
discovery reactions take priority over it. Cut first under PD-2 if the schedule slips: it is one controller method and one
data section, so removing it leaves no loose ends.

### 4.7 Poses and the homecoming (beat 4, AC-9)

**Three pose ids**, the vocabulary the art lane's `Visual` maps to sprites: `stand` (today's behavior, art picks walk or
idle), `sit`, `lie_down`. `get_pose() -> String` and the signal `pose_changed(pose)` publish it. Excited and uneasy are the
emotes and reactions that already exist, and the new `happy` and `sleepy` emotes cover the rest, so **no new sprites beyond
the required six poses** (spec 05 §5) are asked for.
- `lie_down` while the idle `lie_down` activity runs (4.3), or while a homecoming pose says so.
- In the graybox, a **code-built `PoseCue` child** (a flat dark bar over the lower half of the body, shown when the pose is
  not `stand`) makes poses visible before art lands. No `.tscn` edit and `Body` is untouched, so art-pass-1's `Visual` keeps
  working. art hides `PoseCue` when its sprites show the pose (request in `docs/lanes/art.md`).

**Homecoming choice (pure, `PuppyNeeds.homecoming(stress, energy, temperament_id, data)`), in the plan's order (mvp-plan §3 beat 4):**

| Order | When | Pose and place | Emote |
|---|---|---|---|
| 1 | Stress ≥ 50 | `lie_down`, beside the player ("curls up near you") | none |
| 2 | else Energy ≤ 30 | `lie_down`, at the bed ("sleeps in its bed") | `sleepy` |
| 3 | else curious | `sit`, beside the player | `curious` |
| 3 | else cautious or playful | `sit`, beside the player | `happy` |

The check uses the **same** thresholds as 4.2 and 4.3, with no hysteresis (a fresh decision), so what the player sees on the
walk and at home agree. Temperament only chooses within row 3 (the style), never overrides rows 1 and 2.

**The call (day-flow's):** `DogController.play_homecoming() -> String` reads `GameState.puppy`, chooses, then `hold()`s the
puppy (no swap, no autonomous action) and walks it to its place with one step per `step_time` along a short path, then poses
and shows the emote. It returns the pose id so day-flow can quote it in the reflection. "The bed" is the free cell next to
the `object:bed` marker (the bed tile is solid, A-assumption below). With no bed marker or no path it falls back to beside the
player. `release()` stands it up again. day-flow chooses **when** to call it and what the reflection says.

### 4.8 `describe()` (Q on your own puppy)

New keys, all observations with no numbers (spec 02 §7): `idle_lie_down`, `react_happy`, `react_sleepy`, `pose_lie_down`,
`pose_sit`. A homecoming pose describes itself, so Q at home reads what the puppy is doing.

### 4.9 Leash helper (blocked, see section 3)

Nothing designed beyond section 3 until the owner answers. The two-line interface is already fixed (lanes.md §11): the helper
is the only writer of `leash.attached`, and tests will scan the source for that.

## 5. Public API added (all additive, `dog_controller.gd` is a lanes.md §4 seam)

| Where | Addition |
|---|---|
| `DogController` | `get_pose()`, signal `pose_changed(pose)`, `react_to_discovery(target) -> bool`, `kneel() -> bool` (also driven by E), `get_kneel_cooldown() -> float`, `play_homecoming() -> String`, `ui` (injectable, default the `UI` autoload), `state` (injectable `PuppyState`, default `GameState.puppy`), `memory` (injectable `NpcMemory`) |
| `PuppyBrain` | `set_conditions(stressed, tired)`, action type `lie_down`, activity `lie_down`, describe keys above |
| `BehaviorData` | `EMOTE_KINDS` gains `happy` and `sleepy`, `DESCRIBE_KEYS` gain the keys in 4.8 |
| New | `PuppyNeeds`, `NeedsData`, `data/puppy/needs.json`; after PD-4: `Leash` |

NPC dogs (`npc_mode`) never run any of this (no drain, kneel, recognition or discovery reaction), exactly like the notice
reaction today. Nothing in `scripts/core/` changes. `project.godot` is untouched. No autoload is added.

## 6. Cross-lane requests and contract changes

| To | Request | Contract change? |
|---|---|---|
| **art** (`docs/lanes/art.md`) | The pose vocabulary and `PoseCue` in 4.7. Map `sit` and `lie_down` from `get_pose()`/`pose_changed`. Map the emote kinds `happy` and `sleepy` in `EmoteIcon` (Kenney emotes). I keep every node name (`GridMover`, `Body`, `FacingIndicator`, `Emote`), **make no `.tscn` edit**, and do not touch `Body`'s position or size. art-pass-1b's `Visual` and hidden `Body` are therefore untouched. | Additive emote kinds in `behavior.json` (puppy-owned). Listed in `puppy.md` and `art.md`. |
| **world-m2** (`docs/lanes/world.md`) | Put discovery Interactables in the group `discovery`. Optional: call `react_to_discovery` directly. | No. |
| **day-flow** | Call `play_homecoming()` when the player confirms the end of the walk. It returns the pose id. `release()` to end it. (It also calls `detach()` if A or B is chosen.) | No. |
| **opening-flow** | Nothing for items 1 to 6. If A is chosen: `attach()` after collecting. The kneel stays off until `day1.met_puppy`. | No. |
| **encounter** | None. The puppy is HELD during the encounter, so nothing here runs. | No. |

Listed contract changes (lanes.md §6) will be: the `dog_controller.gd` additions, `BehaviorData.EMOTE_KINDS`, and (after
PD-4) the leash helper. Each goes under **Contract changes** in `docs/lanes/puppy.md` and in the PR.

## 7. Assumptions (reversible, recorded in DECISIONS as `planned (puppy-m2)`)

1. All numbers in `needs.json` are provisional (A-002). The thresholds copy D-058 (stress 50, energy 30).
2. Kneel is **proximity E** (within 2 cells, nothing in front, after the first meeting), because walking into the puppy swaps
   places. Changing it to "face the puppy" needs a core change to the swap rule.
3. "Sleeps in its bed" is the free cell next to the bed (the bed tile is solid, and standing on a solid cell would break the
   grid contract).
4. Discovery reaction trigger is the group `discovery` plus E, and the Confidence reward is guarded by the puppy lane's own
   flag.
5. Recognition reads the highest level across all NPC records for a subject (npc-m3 will place Cooper on Emma's record).
6. `met` plus an open concern on the same record means hesitation. A concern is per record, not per subject, so a concern
   about Cooper also makes Emma's `met` show `...`. Fine with one NPC, revisit with more.
7. `happy` and `sleepy` placeholder texts in the graybox (`<3` and `z`) need checking against the Monogram glyphs.
8. Starting stats unchanged (08 §4).

## 8. Tests (new files under `tests/puppy/`, suite stays green at every commit)

| File | Covers |
|---|---|
| `test_needs_data.gd` | Loader: defaults, every bad-key and bad-file case, no half-apply. |
| `test_puppy_needs.gd` | Pure: hysteresis both ways, walk cost, discovery plan for each temperament across the Confidence and stress lines, kneel relief by Bond, recognition table, homecoming order (stress beats energy beats temperament), boundary values. |
| `test_brain_conditions.gd` | Stressed overrides idle action and emote, tired lies down after the delay and not before, an unfinished sniff finishes first, leader movement stands it up, HELD ignores both. |
| `test_dog_needs.gd` | Drain only outdoors and only when attached, not held, not NPC. No drain indoors. Kneel: relief, cooldown, no Bond, gate on `day1.met_puppy`, other target in front wins, locked input, out of range. |
| `test_dog_discovery.gd` | Each temperament's style, watching vs going by Confidence and stress, the one step stays within the leash, reward once per id (repeat gives nothing), the sequence cancels when the encounter holds or releases, aborts when the player leaves. |
| `test_dog_recognition.gd` | Each familiarity row, once per sighting and the re-arm, no write to memory, NPC dogs and held puppies do nothing. |
| `test_dog_poses.gd` | `get_pose`, `pose_changed`, `play_homecoming` for each row, the walk to the bed and the fallbacks, `release()` stands it up, no grid change during a pose. |
| `test_puppy_m2_boot.gd` | Integration with the real Main: boot smoke plus a scripted outdoor walk draining Energy and a homecoming. |

Strict `assert_eq`, every `await` budgeted, injected `UI`/`SceneRouter`, `GameState` restored after each test (CLAUDE.md).
Boot smoke after any scene or boot-adjacent change. A movie-mode capture for the visible parts (stress `...`, lying down,
discovery styles, kneel, homecoming poses) before QA, to confirm they read in the graybox.

## 9. Proposed task order (becomes `progress.md` after approval, leash tasks added per your PD-4 answer)

1. `needs.json` + `NeedsData` loader and tests.
2. `PuppyNeeds` pure rules and tests.
3. `BehaviorData` kinds and keys, `behavior.json`, and tests.
4. Brain conditions, `lie_down`, tests.
5. Controller: need levels into the brain, walk drain, poses and `PoseCue`, tests.
6. Controller: kneel (E, cooldown, gate, toast), tests.
7. Controller: discovery reaction, tests.
8. Controller: recognition scan, tests.
9. Controller: `play_homecoming`, tests.
10. Integration test, boot smoke, movie-mode capture.
11. Leash helper, line and tests (**only after PD-4**).
12. Docs: DECISIONS, OPEN_QUESTIONS, DEV_STATUS, `puppy.md`, `art.md`/`world.md` requests, technical-design row.

Cut order if time slips (PD-2): item 8 (recognition) first, then item 6 (kneel). Items 2 to 5, 7 and 9 are the outing.

## 10. Questions for the owner at this checkpoint

1. **PD-4 (section 3): A, B, C, D or other?** (Blocking only the leash tasks.)
2. Approve section 4.5's "E near your puppy" instead of "face and press E" (it can't be done as written, because of the swap)?
3. OK to leave "sleeps in its bed" as "beside its bed" until the bed art exists (assumption 3)?

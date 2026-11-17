# npc-m2: NPC memory, world phase, Emma's pace, cooldown check

Plan alignment: mvp-plan @ bd592c8 · serves AC-8, AC-11 · beats 3 · pending: none (PD-5 was chosen by the owner at checkpoint 1, 2026-11-16; mvp-plan §0 still lists it until the planning chat records it)

_Lane: npc. Branch `feat/npc-m2`. Status: **approved by the owner with amendments (checkpoint 1,
2026-11-16), amendments applied.** The owner's answers are in section 10. The memory API this lane
publishes for the encounter and npc-m3 lanes is in section 11 and `docs/lanes/npc.md`._
_Sources read: CLAUDE.md, `mvp-plan.md` (all), specs 03 (§4, §5, §8, §10, §12, §14), 06, 07,
`lanes.md` (§3, §4, §6, §10, §11), `GAME_DESIGN.md`, `docs/lanes/npc.md`, `docs/lanes/dialogue.md`
and the npc-m1 code._

## 1. Goal

Give each NPC a persistent, deterministic memory that later lanes can build on. Slow Emma to a
comfortable pace. Make the greeting cooldown count eight seconds from the greeting bubble (PD-5,
option (a), chosen by the owner).

Delivered, per mvp-plan §4 "NPC memory" and §7 row 2:

1. **The memory record and its API.** One record per NPC in `GameState.npcs`. The first-meeting
   and repeat-meeting variants are chosen by one fixed priority (plan, from 06 §2.5).
2. **Relationship** Stranger → Acquaintance only, never down. Familiar and Friendly are reserved
   names with no rules.
3. **Puppy familiarity** per person or dog: `unfamiliar` / `met` / `comfortable`.
4. **The world-phase setter** (A-001), which emits `Events.world_phase_changed`.
5. **Per-NPC walking speed** as data. Emma gets a slower one. `notice_radius` stays 2.
6. **The greeting cooldown**, verified against the running routine, explained, and changed to
   count from the bubble (section 8).
7. **Serialization round-trip tests** (07 §1): NPC memory, flags and the world phase through
   `to_dict()` / `from_dict()`, including first-meeting, repeat-meeting and remembered-outcome
   cases. Encounter records are covered through the existing core calls (S2).

Everything is built and tested against **fixture outcomes only**. No encounter code is imported.

## 2. Scope boundaries

**Out of scope** (and who owns it):

| Not here | Why / owner |
|---|---|
| Mapping the real `emma_cooper` outcomes and S9 tags into memory | npc-m3 (S7). npc-m2 only exposes the API. |
| Cooper, Emma's repeat-meeting dialogue content, her routine changing after the encounter | npc-m3 |
| Mrs. Wilson | npc-m4 |
| Player-facing save/load, Continue | Deferred (07 §1, D-042). The serialization **tests** stay. |
| Relationships beyond Acquaintance, Familiar/Friendly rules, multi-day anything | Future (mvp-plan §2) |
| Any change to `scripts/core/` | None planned. `GameState.npcs`, `world_phase` and both `Events` signals already exist. |
| The `npc_actor.gd` functions the encounter lane adds for S3 (pause route, face and step Emma, resume) | Encounter lane. I don't touch them (S3). |
| Production wiring of the memory-aware dialogue conditions into `Main`'s dialogue director, and Emma's first real memory-aware lines | npc-m3 (owner decision 4). npc-m2 proves the extension with **fixture dialogue** only. |
| Recording `met` when an ordinary production conversation ends | npc-m3, together with that wiring (owner decision 5). npc-m2 keeps `record_met` and its tests, and **does not edit `npc_actor.gd` for it**. |
| The four extra npc-m1 cleanup items (the facing-name map duplicated in three files, the `NpcDB._is_int` range clamp, requiring the `waypoint:` prefix on marker-contract routes, `NpcDirector.get_errors()` carrying route errors) | They stay in the backlog in `docs/lanes/npc.md` (owner decision 6). |

**No `[pending]` item is built as if decided.** PD-5 is settled by the owner (section 8), so its
fix is built. The planning chat still has to record that in `mvp-plan.md` §0 (lanes never edit it).

## 3. Memory record

`GameState.npcs[npc_id]` is a Dictionary the npc lane owns (lanes.md §3). **An absent record means
"never met"** and is never auto-created by a read. Only a write creates it.

```
npcs["emma"] = {
  "met": true,
  "interactions": 2,                        # distinct recorded interactions
  "completed": ["emma_cooper", "chat_2"],   # event ids already recorded (the dedupe guard)
  "relationship": "acquaintance",           # stranger | acquaintance  (familiar | friendly: reserved)
  "tags": ["met_player", "puppy_became_overwhelmed"],   # unique, in first-seen order
  "last_outcome": {"id": "overwhelmed", "tone": "stressful"},   # {} before any outcome
  "concerns": {"puppy_overwhelmed": {"status": "open", "acknowledged": false}},
  "familiarity": {"emma": "met", "cooper": "unfamiliar"}        # the PUPPY's, per person or dog
}
```

- **Tones** are `positive`, `calm`, `stressful`. The caller (npc-m3, or a test fixture) chooses
  the tone. npc-m2 never reads an encounter outcome id: it stores the id as an opaque string.
- **Tags** are free snake_case strings, validated by pattern only, so S9's vocabulary (defined by
  the encounter lane) needs no change here. Spec 03 §4's examples (`met_player`,
  `greeting_declined_politely`, ...) are just tags.
- **Learned names are knowledge, not data (owner decision 3).** Memory records only **whether the
  NPC learned a name**, as the tags `learned_puppy_name` and `learned_player_name`. The names
  themselves are never copied into memory. Dialogue resolves the real name from `GameState` at
  play time (`{puppy}` / `{player}`), and a line that uses the name is **gated on the tag**, so an
  NPC who never asked can't say it. Who records the tag is the caller's call (the encounter's intro
  question "What's his name?" is the natural source, via npc-m3's mapping).
- **Shape-safe.** Every read normalizes the raw dictionary: wrong types are ignored, integral
  floats become ints (JSON turns every number into a float), and unknown keys are kept untouched
  for forward compatibility. `from_dict` in core stays dumb and unchanged.

## 4. The API: `scripts/npc/npc_memory.gd`

A `RefCounted` with injectable `state` and `events` (default: the `GameState` and `Events`
autoloads), so tests use fresh instances. No RNG, no nodes (D-014).

| Call | Behavior |
|---|---|
| `get_record(id) -> Dictionary` | Normalized deep copy. Defaults for an unknown NPC (not stored). |
| `has_met(id)`, `get_relationship(id)`, `has_tag(id, tag)`, `knows_puppy_name(id)`, `knows_player_name(id)`, `get_last_outcome(id)`, `get_concerns(id)`, `get_familiarity(id, subject) -> String` | Reads. Unknown means `false` / `stranger` / `unfamiliar`. The two `knows_*` calls are `has_tag` on `learned_puppy_name` / `learned_player_name`. |
| `select_variant(id) -> Dictionary` | The fixed priority, section 5. Returns `{variant, concern?, outcome?, tone?}`. |
| `record_met(id) -> bool` | Sets `met`, tag `met_player`, relationship `acquaintance`. A repeat call changes nothing and returns false. |
| `record_interaction(id, interaction) -> bool` | **The S7 entry point.** `interaction = {event_id, outcome, tone, tags?, concern?, familiarity?}`. All-or-nothing (D-027). Sections 5 and 6. |
| `acknowledge(id, concern_id) -> bool` | Marks the check-in (open concern) or recovery (resolved concern) line as delivered. |
| `raise_familiarity(id, subject, level) -> bool` | Raise-only. Also reachable from `record_interaction`. |
| `get_errors()` | Messages for rejected writes, each also `push_error`ed naming the NPC and field. |

**Idempotent.** `record_interaction` with an already-completed `event_id` returns false and changes
nothing: no second count, no second signal. That is the "memory event recorded twice" blocker
(mvp-plan §9) closed at the source, whichever lane calls it. npc-m3 will pass the encounter id as
the `event_id`, so a re-run can't duplicate memory (S2: it never writes `GameState.encounters`).

**Signals.** `Events.npc_event_recorded(npc_id, tag)` fires once per **newly added** tag, after the
whole record is written, never for a rejected call and never for a duplicate tag.

**Validation (rejected whole, nothing written):** missing or empty `event_id` or `outcome`, a tone
outside the three, a malformed tag or id, an unknown familiarity level, and the two concern rules
below.

**Boundaries are never a concern, and never a penalty (03 §5; owner decision 2).** A concern comes
only from an **explicit `concern` id** that the caller sends with tone `stressful`, meaning genuine
puppy distress. Tags never open a concern: `greeting_declined_politely` and
`requested_more_space` (the boundary tags) have no effect on concerns, and no code path lowers a
relationship. Two rejections enforce it:

1. a `concern` with a tone other than `stressful`;
2. a `concern` whose id is itself a boundary tag (a boundary can't be filed as a concern).

**A record may hold both facts.** Genuine distress and the player's request for space are
independent, so one event can carry both, and both are preserved. For example
`{tone: "stressful", concern: "puppy_overwhelmed", tags: ["puppy_became_overwhelmed",
"requested_more_space"]}` is valid: the concern is open and both tags are stored (each emitting its
own `npc_event_recorded`). A decline alone (`{tone: "calm", tags: ["greeting_declined_politely"]}`)
opens nothing and costs nothing.

## 5. Variant priority and concerns

One deterministic order (the plan's priority, from 06 §2.5). `select_variant` returns the first
that applies:

| # | Variant | When |
|---|---|---|
| 1 | `concern_open` | a concern is `open` and not yet acknowledged → the **check-in** line |
| 2 | `concern_resolved` | a concern is `resolved` and its recovery not yet acknowledged → the **recovery** line, once |
| 3 | `outcome` | there is a latest meaningful outcome (id and tone returned) |
| 4 | `met` | met before, no outcome recorded |
| 5 | `first_meeting` | never met |

Concern life cycle (a concern is `{status, acknowledged}`):

| Event | Result |
|---|---|
| `record_interaction` with tone `stressful` + `concern: X` | X becomes `open`, unacknowledged. Reopening an old one resets it, so a new check-in is due. |
| `acknowledge(id, X)` while X is `open` | Check-in delivered. X stays open, so variant 1 stops, and variant 3 (the stressful outcome) takes over. |
| `record_interaction` with tone `positive` or `calm` | **Every open concern resolves**, unacknowledged: variant 2 is due once. A later calm or positive interaction supersedes an earlier stressful one (06 §2.5). |
| `acknowledge(id, X)` while X is `resolved` | Recovery delivered. Done: variant 2 never plays again. |
| A stressful interaction with no `concern` | Records the outcome and tags only. It resolves nothing. |

Worked example (the fixture timeline, all strings):

1. first meeting → variant `first_meeting`.
2. `record_interaction(tone: stressful, concern: puppy_overwhelmed)` → `concern_open`, relationship
   `acquaintance`.
3. Emma says the check-in, `acknowledge` → `outcome` (stressful).
4. Next meeting is calm → concern resolves → `concern_resolved`, once.
5. `acknowledge` → `outcome` (calm). It stays that way until something newer happens.

**Relationship.** `record_met` and the first `record_interaction` move `stranger` → `acquaintance`.
Nothing writes anything lower, and nothing writes Familiar or Friendly. If a record carries one of
those names (a forward-compatible load), it is kept and never lowered.

**Puppy familiarity** is stored on the NPC record, keyed by subject, because Cooper lives in Emma's
data (S6). So `familiarity: {"emma": ..., "cooper": ...}`. It is **raise-only**: a stressful
dog meeting records `met` for that dog, never `comfortable`, and a later comfortable one raises it.
No rule lowers it (reversible assumption A-020; the hesitation at a dog that upset the puppy comes
from its open concern plus the `met` level, 03 §10). puppy-m2 reads `get_familiarity` for the
recognition emote.

## 6. Dialogue seam (memory-aware conditions)

`DialogueRules.register_condition` / `register_effect` is the extension point the dialogue lane left
for us (`docs/lanes/dialogue.md`). `scripts/npc/npc_dialogue_rules.gd` registers, on a rules object
bound to an `NpcMemory`:

- condition `npc`: `{"npc": "emma", "variant": "concern_open"}`, plus optional `outcome` or `tone`
  for the `outcome` variant, and `{"npc": "emma", "tag": "..."}`, `{"npc": "emma",
  "relationship": "..."}`. Because each NPC matches exactly **one** variant, authored order in
  the dialogue data no longer decides priority (it resolves OQ-G9 as the plan describes it).
- effect `npc_event`, with three bodies, validated like every other form (an invalid one is a load
  error, D-027): `{"npc_event": {"npc": "emma", "acknowledge": "puppy_overwhelmed"}}`,
  `{"npc_event": {"npc": "emma", "met": true}}`, and `{"npc_event": {"npc": "emma",
  "interaction": {...}}}`, which runs `record_interaction` with an authored dictionary (so a
  dialogue can record a tag-bearing event). _Plan note: the first draft said "a tag-recording form";
  the published API has no bare tag write, so this is built as the `interaction` body instead._

**npc-m2 proves this seam with fixture dialogue only.** npc-m3 owns the production wiring (handing
`Main`'s dialogue director a DB built with these rules) and Emma's first real memory-aware lines
(owner decision 4). Nothing in npc-m2 touches `Main`, the director or `data/dialogue/`.

Tested end to end with a **fixture dialogue** through the UI-free `DialogueRunner`: first meeting →
repeat meeting → each remembered outcome → concern check-in → recovery → **learned-name gating**
(a line that says `{puppy}` plays only when `learned_puppy_name` is set, and the plain line plays
otherwise; the name comes from `GameState.puppy` at play time, not from memory). This is also the
**repeatable test method** spec 03 §14 and OQ-D2 ask for. Authors can't forget `acknowledge` on a
check-in node: the plan notes the dialogue lane's "effects apply on entering a node" hazard and
puts `acknowledge` on the node that speaks the line.

## 7. World phase and Emma's pace

**World phase.** `scripts/npc/world_phase.gd`: `set_phase(phase) -> bool` (injectable state and
events). It validates against `GameState.WORLD_PHASES`. An unknown phase is an error, nothing
changes, false. The same phase again is a silent no-op, false (no duplicate signal). Otherwise it
sets `GameState.world_phase` and emits `Events.world_phase_changed(phase)` once. Any valid phase may
follow any other: phases are organizational (03 §12), and the day-flow lane decides when to move.
Nothing in npc-m2 reads the phase to change a routine (that is npc-m3).

**Per-NPC speed.**

- New optional key at the top level of an NPC def: **`step_time_s`**, a number > 0 and at most 2.0
  (a sanity cap), in seconds per tile. Default `0.15`, the same as `GridMover`'s, so any NPC without
  the key walks exactly as today.
- `NpcActor.configure()` sets its `GridMover.step_time` from the def. One small additive line plus
  the data key; it is nowhere near the S3 functions.
- `data/npcs/emma.json`: `"step_time_s": 0.30` as the **provisional starting pace** (0.30 s per
  tile is half the player's 0.15 s; owner decision 7). The final pace is judged in play, and
  changing it is a one-number edit.
- `notice_radius` stays **2** (owner-confirmed). Only the step time changes.
- Slower steps affect nothing else in the routine: waits, retries and the cooldown are in seconds,
  not in steps. The encounter lane's scripted steps on Emma also use her mover, so they follow her
  pace too. I'll note that in `docs/lanes/npc.md` for them.

## 8. The greeting cooldown (PD-5, option (a) chosen by the owner)

### Before: what the routine did (measured)

I drove the real `NpcRoutine` with Emma's shipped numbers (notice radius 2, notice cap 6 s,
cooldown 8 s) headless. Emma stood still, and the player was either beside her or far away. Times
are seconds from the first "Oh, hello!". **The code did what the backlog said**: the 8 s started
**when her watching ended** (up to 6 s after the bubble), so a second greeting came 8 to 14 s after
the first, and only if the player had stepped out of her radius. That is why it didn't feel like 8 s.

| Case (old behavior) | Measured |
|---|---|
| Staying nearby | Watching ends at 6, timer 6 → 14, never a second greeting. |
| Leave at 3, back at 6 | Timer 3 → 11. Nothing at 6, nothing at 11 if you stay. Leave at 12 and return at 13: bubble at 13.1. |
| Leave at 3, back at 12 | Timer ended at 11, bubble at 12.1. |
| Talk 1–4 | Timer 4 → 12, and the talk used up the greeting. Standing there: nothing. |
| Leave at 0.2, back at 9 | Timer 0.2 → 8.2, bubble at 9.1. |

### Now: the rule the owner chose

1. **The 8-second cooldown starts at the greeting bubble**, the moment she begins noticing you
   (also when a notice has no bubble text).
2. **Ending the notice does not restart it.** Her watching stops when you leave her radius or after
   6 s, and the timer keeps running from the bubble. A 6 s notice leaves 2 s of cooldown.
3. **A conversation starts a fresh 8 s when it closes.** The timer is reset to the full value, so
   a greeting can't come right after a talk.
4. **One greeting per approach.** After a greeting or a talk she is disarmed. She is armed again
   only when **both** the cooldown has run out **and** the player is outside the radius. A player
   who stays nearby never gets a repeat greeting. (Unchanged from today.)

**Expected timeline after the change** (the same scripted cases, and the test numbers):

| Case | Expected |
|---|---|
| **Staying nearby** | Bubble at 0, watching ends at 6, cooldown ends at **8**, no second greeting while the player stays. |
| **Early return** (leave at 3, back at 6) | No bubble at 6 (cooldown runs to 8). Staying: no bubble when it ends at 8. Leave and return later: a bubble. |
| **Late return** (leave at 3, back at 12) | Armed at 8, so the bubble comes the moment you re-enter, at about **12**. |
| **Talking** (bubble 0, talk 1–4) | Fresh cooldown 4 → **12**. Staying: nothing. Back before 12 after leaving: nothing. Back after 12: a bubble. |
| Earliest repeat (leave at 0.2, come back the moment it ends) | Cooldown ends at **8.0**, so a bubble about 8 s after the first, which is what "8 s" says. |

### How it is built

- `NpcRoutine` gets one public helper, `start_cooldown()`: it sets the cooldown to a **fresh**
  `cooldown_s` and disarms the greeting. Entering NOTICING calls it. Closing a conversation calls
  it. Ending a notice no longer starts the cooldown.
- The same helper is **published** so the encounter lane's S3 "resume" can call it after an
  encounter (so Emma doesn't greet at once). It is additive, in `npc_routine.gd`, and is not one
  of the S3 actor functions.
- The routine's header comment, `NpcDB.ROUTINE_DEFAULTS` notes and A-016 are reworded to say
  "8 s from the greeting bubble". The existing routine tests that pin the old start time are
  updated in the same task.

## 9. Tests

All through `tests/npc/` with strict `assert_eq`, fresh `NpcMemory` / state instances, and every
`GameState` change restored. No awaits are needed beyond the existing patterns.

| Area | Cases |
|---|---|
| Record shape | Defaults for an unknown NPC (and no write on read). Normalization of wrong types, missing keys, unknown extra keys kept, integral floats to ints. |
| `record_met` / `record_interaction` | First meeting → acquaintance. Relationship never lowers (including a stored `friendly`). Tags unique and ordered. Signal once per new tag, none for a duplicate or rejected call. |
| Idempotence | The same `event_id` twice changes nothing and emits nothing (the duplicate-reward blocker). |
| Validation | Every rejection leaves the record byte-identical and names the field in `get_errors()`. |
| Boundaries (owner decision 2) | A decline alone: no concern, relationship not lowered. A space request alone (calm, or stressful with no `concern`): no concern. **The mixed case is valid**: `stressful` + `concern: puppy_overwhelmed` + tags `puppy_became_overwhelmed` and `requested_more_space` stores the open concern and both tags, emits both signals, and keeps the relationship. Rejected whole: a `concern` with tone `calm` or `positive`, and a `concern` id that is a boundary tag. |
| Learned names (owner decision 3) | `learned_puppy_name` / `learned_player_name` are stored as tags only: no name string appears anywhere in the record. `knows_*` reads them. |
| Priority | All five variants, and each transition in section 5's table: open → acknowledged → resolved → recovered, a later positive superseding a stressful one, a stressful one with no concern. |
| Familiarity | Raise-only, level validation, per-subject (a person and a dog on the same record). |
| World phase | Valid change emits once. Same phase: no signal. Unknown phase: error, no change. |
| Speed | The def key validates (bad, zero, negative, > 2.0 rejected, whole NPC skipped as D-027 says). The actor's mover takes it. A **timed** run proves a 0.30 s step takes 0.30 s a tile and that an NPC without the key still takes 0.15 s. |
| Cooldown (owner decision 1) | **Early return, late return, staying nearby and talking**, plus the earliest-repeat case, with the section 8 timeline. Also: ending the notice does not restart the timer, a conversation resets it to a full `cooldown_s`, one greeting per approach, no repeat while the player stays near, and `start_cooldown()` itself. Driven through the real `NpcRoutine`. |
| Dialogue seam | A fixture dialogue through `DialogueRunner`: first meeting, repeat meeting, remembered outcomes, concern check-in, recovery, and the learned-name gate (the name resolved from `GameState` at play time, used only when the tag is set). An invalid `npc` form is a load error. |
| **Serialization (07 §1)** | `GameState.to_dict()` → `from_dict()`, and also a trip through `JSON.stringify` / `JSON.parse_string`, restore equal records, variants, concerns, familiarity, world phase and flags. Cases: first meeting, repeat meeting, each remembered outcome, an open concern surviving the trip and then resolving, an acknowledged one staying acknowledged, a record with junk fields. |

Boot smoke is run because `npc_actor.gd` and a data file change. A movie-mode look at Emma's pace is
only a sanity check (frames can't judge comfort). The real judge is the owner's play check.

## 10. Owner decisions at checkpoint 1 (2026-11-16)

| # | Decision | Where applied |
|---|---|---|
| 1 | **PD-5: option (a).** Eight seconds from the greeting bubble. Ending the notice doesn't restart it. A conversation starts a fresh 8 s when it closes. One greeting per approach, none while the player stays nearby. Test early return, late return, staying nearby and talking. | Section 8, tests |
| 2 | **Boundary guard corrected.** A decline or a request for space never causes a concern or a relationship penalty by itself, yet one record may hold genuine puppy distress **and** a space request (`puppy_became_overwhelmed` + `requested_more_space`). Both facts are preserved and the mixed case is tested. | Section 4, tests |
| 3 | **Learned-name knowledge lives in memory as tags** (`learned_puppy_name`). The real name is resolved from `GameState` at dialogue time, and its use is gated on the tag. | Sections 3, 4, 6, tests |
| 4 | **npc-m3 owns the production wiring** of the memory-aware dialogue conditions and the first real memory-aware lines. npc-m2 proves the extension with fixture dialogue. | Sections 2, 6 |
| 5 | **Recording `met` from ordinary production conversations is deferred to npc-m3**, with that wiring. `record_met` and its tests stay here. | Section 2, 13 |
| 6 | The four extra npc-m1 cleanup items stay **out** of this milestone, retained in the backlog. | Section 2 |
| 7 | **Emma's pace: 0.30 s per tile, provisional. `notice_radius` stays 2.** Judged in play. | Section 7 |
| — | **Publish** the memory API and the assumptions the encounter and npc-m3 lanes need, and **preserve the encounter lane's S3 ownership.** | Section 11, `docs/lanes/npc.md` |

## 11. Published for the encounter and npc-m3 lanes (lanes.md §11)

Published at design approval so the parallel lanes can code against it. Every worktree shares this
repository, so they can read it with `git show feat/npc-m2:docs/lanes/npc.md` before the branch is
pushed. After this point a change to a name below is a contract change (lanes.md §6), listed in
both lanes' notes. The full text is in `docs/lanes/npc.md` ("npc-m2: published API").

### The memory API (`scripts/npc/npc_memory.gd`, section 4)

`NpcMemory.new(state = GameState, events = Events)`, then:

| Call | Returns |
|---|---|
| `record_interaction(npc_id: String, interaction: Dictionary) -> bool` | **The S7 call.** `interaction = {event_id: String, outcome: String, tone: "positive"\|"calm"\|"stressful", tags: Array[String] = [], concern: String = "", familiarity: Dictionary = {}}` (`familiarity` is `{subject: "unfamiliar"\|"met"\|"comfortable"}`). False with nothing written on a repeat `event_id` or any invalid input. |
| `record_met(npc_id) -> bool` | First call true, repeats false. |
| `acknowledge(npc_id, concern_id) -> bool` | Marks the check-in or recovery line delivered. |
| `raise_familiarity(npc_id, subject, level) -> bool` | Raise-only. |
| `select_variant(npc_id) -> Dictionary` | `{variant: "concern_open"\|"concern_resolved"\|"outcome"\|"met"\|"first_meeting", concern?, outcome?, tone?}` |
| `get_record`, `has_met`, `get_relationship`, `has_tag`, `knows_puppy_name`, `knows_player_name`, `get_last_outcome`, `get_concerns`, `get_familiarity(npc_id, subject)`, `get_errors` | Reads. |

Also: `WorldPhase.set_phase(phase) -> bool` (`scripts/npc/world_phase.gd`), the NPC def key
`step_time_s`, and `NpcRoutine.start_cooldown()`.

### Assumptions the other lanes can rely on

**For npc-m3** (S6–S7, the real wiring):

1. **Tone is yours to choose.** Map each `emma_cooper` outcome id to `positive` / `calm` /
   `stressful`. Only genuine puppy distress is `stressful` with a `concern` (suggested id
   `puppy_overwhelmed`). A decline or a space request is a **tag**, never a concern, and may sit in
   the same record as distress.
2. **`event_id` is the idempotency key.** Pass the encounter id (`emma_cooper`) so a replay can't
   record it twice. A different event needs a different id.
3. **Subjects for familiarity** are free ids. Use `emma` and `cooper` on Emma's record (Cooper has no
   record of his own).
4. **Learned names:** add `learned_puppy_name` (and `learned_player_name`) to the interaction's
   `tags` when Emma actually learned them. Gate the lines that use `{puppy}` / `{player}` with the
   `tag` condition.
5. **Dialogue wiring is yours:** register the rules (`npc_dialogue_rules.gd`), load the DB with them,
   and assign it to `Main.get_dialogue_director().db` before the first conversation. Put
   `acknowledge` on the node that speaks the check-in or recovery line (effects apply on node
   entry, `docs/lanes/dialogue.md`).
6. **`met` from ordinary conversations is yours** (owner decision 5). npc-m2 ships `record_met`
   only.
7. **World phase:** `WorldPhase.set_phase` only sets and announces. Nothing in npc-m2 reads the phase
   to change a routine.

**For the encounter lane** (S1–S4, S9):

1. **Don't import or call `NpcMemory`**, and never write `GameState.npcs` (S2). Deliver the outcome
   id and the behavior tags with completion, and npc-m3 does the mapping (S7).
2. **Tags** may be any snake_case string (`^[a-z][a-z0-9_]*$`). npc-m2 hard-codes no vocabulary.
   If the intro asks the puppy's name, include `learned_puppy_name` in the delivered tags.
3. **S3 is yours, untouched.** npc-m2 changes only `NpcActor.configure()` in `npc_actor.gd` (the
   speed line) and `npc_db.gd`. Emma's scripted steps use her mover, so they run at her
   `step_time_s` (0.30 s per tile).
4. **After an encounter,** call `routine.start_cooldown()` in S3's resume if you want Emma to wait
   a fresh eight seconds before greeting again (optional, additive, in `npc_routine.gd`).

## 12. Decisions and assumptions to record (`planned (npc-m2)`)

- **D-043** (next free id; the second branch to merge renumbers, lanes.md §7): memory record shape,
  the `NpcMemory` API, idempotent events by `event_id`, learned names as tags, the boundary rules
  (a concern needs explicit genuine distress, and a record may hold both) and the variant priority.
- **D-044**: the world-phase setter (resolves A-001 for the setter half).
- **D-045**: the cooldown starts at the greeting bubble (PD-5 (a), amends A-016's wording), a
  conversation starts a fresh one when it closes, plus the public `start_cooldown()`.
- **A-019**: concern life cycle, and "a later positive or calm interaction resolves every open
  concern". Reversible.
- **A-020**: familiarity is raise-only, and a stressful meeting gives `met` at most. Reversible.
- **A-021**: Emma's starting pace of 0.30 s a tile, pending play.
- **OQ-D2 resolved**: the repeatable memory test method is the fixture dialogue and the round-trip
  tests. OQ-G9 stays the design team's, with the plan's priority as the working assumption.
- Docs touched alongside: `DECISIONS.md`, `OPEN_QUESTIONS.md`, `DEV_STATUS.md` (before `/ship`),
  `docs/lanes/npc.md`, `technical-design.md` §3 row, and **additive rows in `lanes.md` §10's NPC
  table** (the API summary, as npc-m1 did). That last one sits in the integrator's folder, so the PR
  lists it. `GAME_DESIGN.md` and `mvp-plan.md` are not touched. The planning chat records PD-5 in
  `mvp-plan.md` §0.

## 13. Files

| New | Changed |
|---|---|
| `scripts/npc/npc_memory.gd`, `scripts/npc/world_phase.gd`, `scripts/npc/npc_dialogue_rules.gd`, `tests/npc/test_npc_memory.gd`, `tests/npc/test_npc_world_phase.gd`, `tests/npc/test_npc_cooldown.gd`, `tests/npc/test_npc_dialogue_rules.gd`, `tests/npc/test_npc_serialization.gd`, fixtures under `tests/fixtures/npc/` | `scripts/npc/npc_routine.gd` (the cooldown start, `start_cooldown()`, header), `scripts/npc/npc_db.gd` (the `step_time_s` key), `scripts/npc/npc_actor.gd` (**the one `configure()` speed line only**), `data/npcs/emma.json`, `tests/npc/test_npc_routine.gd` (old cooldown pins), `tests/npc/test_npc_db.gd`, `tests/npc/test_npc_actor.gd`, the docs listed above |

All within the npc lane's paths (`scripts/npc/`, `data/npcs/`, `tests/npc/`) plus its own docs and
the one additive `lanes.md` §10 edit. **No `scripts/core/`, `scripts/dialogue/`, `data/dialogue/`,
`main.gd`, `project.godot` or other lane's paths.**

## 14. Risks

- **Merge conflict in `npc_actor.gd`** with the encounter lane's S3 additions. Mine is now **one
  line in `configure()`**, far from S3's functions. Whoever merges second resolves it (lanes.md S3).
- **Existing routine tests pin the old cooldown start.** They are changed in the same task as the
  behavior, and the routine suite plus the new cooldown tests must be green together.
- **Numbers through JSON.** Every number becomes a float, which would silently break strict-typed
  comparisons later when saving arrives. Normalization on read plus the JSON round-trip test cover it.
- **Priority is a plan assumption** (OQ-G9 is the design team's). It's data-independent code, so a
  change is one function, not a content rewrite.

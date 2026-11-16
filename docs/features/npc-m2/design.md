# npc-m2: NPC memory, world phase, Emma's pace, cooldown check

Plan alignment: mvp-plan @ bd592c8 · serves AC-8, AC-11 · beats 3 · pending: PD-5

_Lane: npc. Branch `feat/npc-m2`. Status: design, awaiting owner approval (checkpoint 1)._
_Sources read: CLAUDE.md, `mvp-plan.md` (all), specs 03 (§4, §5, §8, §10, §12, §14), 06, 07,
`lanes.md` (§3, §4, §6, §10, §11), `GAME_DESIGN.md`, `docs/lanes/npc.md`, `docs/lanes/dialogue.md`
and the npc-m1 code._

## 1. Goal

Give each NPC a persistent, deterministic memory that later lanes can build on. Slow Emma to a
comfortable pace. Explain the greeting cooldown so the owner can settle PD-5.

Delivered, per mvp-plan §4 "NPC memory" and §7 row 2:

1. **The memory record and its API.** One record per NPC in `GameState.npcs`. The first-meeting
   and repeat-meeting variants are chosen by one fixed priority (plan, from 06 §2.5).
2. **Relationship** Stranger → Acquaintance only, never down. Familiar and Friendly are reserved
   names with no rules.
3. **Puppy familiarity** per person or dog: `unfamiliar` / `met` / `comfortable`.
4. **The world-phase setter** (A-001), which emits `Events.world_phase_changed`.
5. **Per-NPC walking speed** as data. Emma gets a slower one. `notice_radius` stays 2.
6. **The greeting cooldown**, verified against the running routine and explained (section 8).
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
| Production wiring of the memory-aware dialogue conditions into `Main`'s dialogue director | npc-m3, which has the first content that needs it. Question 2 in section 10. |

**No `[pending]` item is built as if decided.** PD-5 (cooldown timer start) is the only one that
touches this lane. Its fix task stays blocked until the owner chooses (section 8).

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
- **Names** (the puppy's and the player's) aren't stored. Dialogue substitutes `{puppy}` and
  `{player}` from `GameState` at play time.
- **Shape-safe.** Every read normalizes the raw dictionary: wrong types are ignored, integral
  floats become ints (JSON turns every number into a float), and unknown keys are kept untouched
  for forward compatibility. `from_dict` in core stays dumb and unchanged.

## 4. The API: `scripts/npc/npc_memory.gd`

A `RefCounted` with injectable `state` and `events` (default: the `GameState` and `Events`
autoloads), so tests use fresh instances. No RNG, no nodes (D-014).

| Call | Behavior |
|---|---|
| `get_record(id) -> Dictionary` | Normalized deep copy. Defaults for an unknown NPC (not stored). |
| `has_met(id)`, `get_relationship(id)`, `has_tag(id, tag)`, `get_last_outcome(id)`, `get_concerns(id)`, `get_familiarity(id, subject) -> String` | Reads. Unknown means `false` / `stranger` / `unfamiliar`. |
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
outside the three, a malformed tag or id, an unknown familiarity level, and the boundary guard
below.

**Boundary guard (03 §5).** A concern may only come with tone `stressful`, and never together with
a boundary tag (`greeting_declined_politely`, `requested_more_space`). A polite decline or a
request for space is therefore **never** a concern, by construction, not by convention.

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
- effect `npc_event`: `{"npc_event": {"npc": "emma", "acknowledge": "puppy_overwhelmed"}}` and a
  tag-recording form, validated like every other form (an invalid one is a load error, D-027).

Tested end to end with a **fixture dialogue** through the UI-free `DialogueRunner`: first meeting →
repeat meeting → each remembered outcome → concern check-in → recovery. This is also the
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
- `data/npcs/emma.json`: `"step_time_s": 0.30` as the **starting value** (0.30 s per tile is half
  the player's 0.15 s). The backlog suggested trying 0.25–0.30. This is provisional tuning for the
  owner's play check, and changing it is a one-number edit.
- `notice_radius` stays **2** (owner-confirmed). Only the step time changes.
- Slower steps affect nothing else in the routine: waits, retries and the cooldown are in seconds,
  not in steps. The encounter lane's scripted steps on Emma also use her mover, so they follow her
  pace too. I'll note that in `docs/lanes/npc.md` for them.

## 8. The greeting cooldown, verified (PD-5)

I drove the real `NpcRoutine` with Emma's shipped numbers (notice radius 2, notice cap 6 s,
cooldown 8 s) through each case from the backlog, headless, and read off the times. Emma stands
still the whole time, and the player is either beside her or far away. **The code does what the
backlog said it did.** Times are seconds from the first "Oh, hello!".

**In plain words.** When you walk up, Emma stops, turns toward you and says "Oh, hello!". She keeps
watching you for up to **6 seconds**, or until you leave her radius, whichever is first. **Only
then does the 8-second timer start.** After that she won't greet you again until two things are
both true: the 8 seconds are up, **and** you have stepped out of her 2-tile radius at some point.
Walking up to her while the timer is still running does nothing, and she doesn't catch up
afterwards if you stayed.

| Case | What happens (measured) |
|---|---|
| **Staying nearby** | Bubble at 0. Her watching ends at 6, timer runs 6 → 14. You never left, so **no second greeting, ever**. |
| **Leave and return before the timer ends** (leave at 3, back at 6) | The timer runs 3 → 11. Coming back at 6 gets nothing. If you stay, **still nothing** when it ends at 11, because you never left again afterwards. Leave at 12 and return at 13, and the bubble comes at 13.1. |
| **Return after the timer ends** (leave at 3, back at 12) | The timer ends at 11 and she is ready again. The bubble fires at **12.1**, as you re-enter the radius. |
| **Talk with E** | The talk uses up the greeting, and the timer starts **when the dialogue closes** (talk 1–4 → timer 4 → 12). If you stand there afterwards: nothing. Leave and return after 12: a bubble at once. |
| Fastest possible repeat (step away right after the bubble) | Step out at 0.2: the timer runs 0.2 → 8.2, so the earliest second bubble is about **8.2** (in the probe I came back at 9, and the bubble came at 9.1). That is the only way to see "8 s", and only by leaving at once. |

**Why it felt wrong.** The docs say "8 s cooldown", which reads as 8 s from the greeting. It's really
**8 s from the end of her watching**, and her watching can last 6 s, so you wait 8 to 14 s from the
bubble, and you also have to walk away first. Nothing is broken: this is a mismatch between the
wording and what you expected.

**PD-5, the choice:**

- **(a) 8 s from the bubble** (my recommendation). Counting starts the moment she greets. A notice
  that runs its full 6 s leaves 2 s of cooldown. A talk still restarts the timer when it closes (a
  new greeting right after a conversation would be odd). Keep the rule that you must step away
  before she greets again, because Emma shouldn't nag someone standing beside her (03 §7).
- **(b) 8 s from the end of her watching** (today). Reword the docs and A-016 to say so.

Either way, the **four-case tests are added now** and pin whichever behavior is chosen. Under (a),
the fix is a small change in `NpcRoutine` (start the timer when noticing begins) with the tests
adjusted. Under (b), no code changes. **Until the owner decides, the fix task stays blocked.**

## 9. Tests

All through `tests/npc/` with strict `assert_eq`, fresh `NpcMemory` / state instances, and every
`GameState` change restored. No awaits are needed beyond the existing patterns.

| Area | Cases |
|---|---|
| Record shape | Defaults for an unknown NPC (and no write on read). Normalization of wrong types, missing keys, unknown extra keys kept, integral floats to ints. |
| `record_met` / `record_interaction` | First meeting → acquaintance. Relationship never lowers (including a stored `friendly`). Tags unique and ordered. Signal once per new tag, none for a duplicate or rejected call. |
| Idempotence | The same `event_id` twice changes nothing and emits nothing (the duplicate-reward blocker). |
| Validation | Every rejection leaves the record byte-identical and names the field in `get_errors()`. |
| Boundary guard | A decline or a space request can't carry a concern. A calm decline leaves the relationship unharmed. |
| Priority | All five variants, and each transition in section 5's table: open → acknowledged → resolved → recovered, a later positive superseding a stressful one, a stressful one with no concern. |
| Familiarity | Raise-only, level validation, per-subject (a person and a dog on the same record). |
| World phase | Valid change emits once. Same phase: no signal. Unknown phase: error, no change. |
| Speed | The def key validates (bad, zero, negative, > 2.0 rejected, whole NPC skipped as D-027 says). The actor's mover takes it. A **timed** run proves a 0.30 s step takes 0.30 s a tile and that an NPC without the key still takes 0.15 s. |
| Cooldown | The four cases and the fastest-repeat case from section 8, with the numbers above. |
| Dialogue seam | A fixture dialogue through `DialogueRunner`: first meeting, repeat meeting, remembered outcomes, concern check-in, recovery. An invalid `npc` form is a load error. |
| **Serialization (07 §1)** | `GameState.to_dict()` → `from_dict()`, and also a trip through `JSON.stringify` / `JSON.parse_string`, restore equal records, variants, concerns, familiarity, world phase and flags. Cases: first meeting, repeat meeting, each remembered outcome, an open concern surviving the trip and then resolving, an acknowledged one staying acknowledged, a record with junk fields. |

Boot smoke is run because `npc_actor.gd` and a data file change. A movie-mode look at Emma's pace is
only a sanity check (frames can't judge comfort). The real judge is the owner's play check.

## 10. Questions for the owner at this checkpoint

1. **PD-5.** Pick (a) or (b) from section 8, or tell me to leave it blocked.
2. **Production wiring of the memory-aware dialogue conditions** (`Main`'s dialogue director must be
   handed a DB built with them). I propose npc-m3 does it, alongside Emma's first real
   memory-aware lines, so npc-m2 stays out of cross-lane wiring. Is that right?
3. **Small npc-m1 follow-ups** the QA rounds parked "for npc-m2" (`docs/lanes/npc.md`): the facing
   name map duplicated in three files, a range clamp in `NpcDB._is_int`, requiring the `waypoint:`
   prefix on marker-contract routes, and `NpcDirector.get_errors()` carrying route errors. They are
   in this lane's paths but **not in the plan row**. I'll leave them out unless you say to add them
   as last-priority tasks (the first things cut if the lane runs long).
4. Not a question, just flagging: recording `met` when a normal (non-encounter) talk ends needs an
   edit to `npc_actor.gd`, and `lanes.md` S3 warned that this file may conflict with the
   encounter lane. I plan it as a small cut-first task, kept apart from their functions. Say so if
   you'd rather npc-m3 do it with Emma's integration. While `emma_cooper` isn't completed, E on Emma
   starts the encounter (S4), so Emma's own memory isn't affected before npc-m3.

## 11. Seams confirmed (lanes.md §11)

| # | Confirmed |
|---|---|
| S1 | Outcome ids are the encounter lane's. npc-m2 treats them as opaque strings, only in fixtures. |
| S2 | npc code never writes `GameState.encounters`. The tests only read it. |
| S3 | npc-m2 doesn't touch the functions the encounter lane adds. Its own `npc_actor.gd` edits are the `configure()` speed line, and possibly the `met` hook (cut-first, question 4). |
| S7 | npc-m3 calls `NpcMemory.record_interaction(npc_id, {event_id, outcome, tone, tags, concern, familiarity})`, section 4. **These are the exact names.** |
| S9 | Tags arrive as the interaction's `tags` and are stored as is (any snake_case string). npc-m2 hard-codes no vocabulary. day-flow reads them through `get_record` / `has_tag`. |

## 12. Decisions and assumptions to record (`planned (npc-m2)`)

- **D-043** (next free id; the second branch to merge renumbers, lanes.md §7): memory record shape,
  the `NpcMemory` API, idempotent events by `event_id`, the boundary guard and the variant priority.
- **D-044**: the world-phase setter (resolves A-001 for the setter half).
- **A-019**: concern life cycle and "a later positive or calm interaction resolves every open
  concern". Reversible.
- **A-020**: familiarity is raise-only, and a stressful meeting gives `met` at most. Reversible.
- **A-021**: Emma's starting pace of 0.30 s a tile, pending the owner's play check.
- **A-016 amended** (or a new A-id) once PD-5 is settled.
- **OQ-D2 resolved**: the repeatable memory test method is the fixture dialogue and the round-trip
  tests above. OQ-G9 stays the design team's, with the plan's priority as the working assumption.
- Docs touched alongside: `DECISIONS.md`, `OPEN_QUESTIONS.md`, `DEV_STATUS.md` (before `/ship`),
  `docs/lanes/npc.md`, `technical-design.md` §3 row, and **additive rows in `lanes.md` §10's NPC
  table** (the API summary, as npc-m1 did). That last one sits in the integrator's folder, so the PR
  lists it. `GAME_DESIGN.md` and `mvp-plan.md` are not touched.

## 13. Files

| New | Changed |
|---|---|
| `scripts/npc/npc_memory.gd`, `scripts/npc/world_phase.gd`, `scripts/npc/npc_dialogue_rules.gd`, `tests/npc/test_npc_memory.gd`, `tests/npc/test_npc_world_phase.gd`, `tests/npc/test_npc_cooldown.gd`, `tests/npc/test_npc_dialogue_rules.gd`, `tests/npc/test_npc_serialization.gd`, fixtures under `tests/fixtures/npc/` | `scripts/npc/npc_db.gd` (the `step_time_s` key), `scripts/npc/npc_actor.gd` (configure line, maybe the `met` hook), `data/npcs/emma.json`, `tests/npc/test_npc_db.gd`, `tests/npc/test_npc_actor.gd`, the docs listed above |

All within the npc lane's paths (`scripts/npc/`, `data/npcs/`, `tests/npc/`) plus its own docs and
the one additive `lanes.md` §10 edit. **No `scripts/core/`, `project.godot` or other lane's paths.**

## 14. Risks

- **Merge conflict in `npc_actor.gd`** with the encounter lane's S3 additions. Mine are two small,
  separate hunks. Whoever merges second resolves it (lanes.md S3).
- **Numbers through JSON.** Every number becomes a float, which would silently break strict-typed
  comparisons later when saving arrives. Normalization on read plus the JSON round-trip test cover it.
- **Priority is a plan assumption** (OQ-G9 is the design team's). It's data-independent code, so a
  change is one function, not a content rewrite.

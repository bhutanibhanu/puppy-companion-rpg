# Feature Handoff: npc-m2

Plan alignment: mvp-plan @ d2f5aac · serves AC-8, AC-11 · beats 3 · pending: none (PD-5 was chosen by the owner, option (a); the planning chat records it in `mvp-plan.md` §0)

## Goal

Give each NPC a persistent, deterministic memory (record, relationship, puppy familiarity, concerns, a fixed variant priority), add the world-phase setter, make Emma's walking pace per-NPC data (0.30 s per tile, provisional, notice radius stays 2), and make the greeting cooldown count eight seconds from the greeting bubble (PD-5 (a)).

## Files changed

Review against **`origin/main`** (the branch already contains it): `git diff origin/main...HEAD`. A diff against the local `main` also shows the planning-doc changes merged from `origin/main`, which are not this lane's.

```
 data/npcs/emma.json                     |    3 +-
 docs/DECISIONS.md                       |    8 +-
 docs/DEV_STATUS.md                      |    7 +-
 docs/OPEN_QUESTIONS.md                  |    4 +-
 docs/features/npc-m2/design.md          |  415 ++++++++++++++
 docs/features/npc-m2/handoff.md         |   81 +++
 docs/features/npc-m2/progress.md        |  348 ++++++++++++
 docs/features/npc-m2/qa.md              |   72 +++
 docs/features/npc-m2/state.json         |    7 +
 docs/lanes/npc.md                       |  141 +++++
 docs/technical-design.md                |   11 +-
 docs/workflow/lanes.md                  |   13 +-
 scripts/npc/npc_actor.gd                |    8 +-
 scripts/npc/npc_db.gd                   |   19 +-
 scripts/npc/npc_dialogue_rules.gd       |  229 ++++++++
 scripts/npc/npc_memory.gd               |  662 ++++++++++++++++++++++
 scripts/npc/npc_routine.gd              |   55 +-
 scripts/npc/world_phase.gd              |   70 +++
 tests/fixtures/npc/memory_dialogue.json |   56 ++
 tests/npc/test_npc_actor.gd             |   88 ++-
 tests/npc/test_npc_cooldown.gd          |  281 +++++++++
 tests/npc/test_npc_db.gd                |   66 +++
 tests/npc/test_npc_dialogue_rules.gd    |  549 ++++++++++++++++++
 tests/npc/test_npc_memory.gd            | 1879 +++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++
 tests/npc/test_npc_memory_dialogue.gd   |  403 +++++++++++++
 tests/npc/test_npc_routine.gd           |  124 +++-
 tests/npc/test_npc_serialization.gd     |  601 ++++++++++++++++++++
 tests/npc/test_npc_world_phase.gd       |  170 ++++++
 28 files changed, 6330 insertions(+), 40 deletions(-)
```

## How to run

```
# Suite (expect: 868 passed, 0 failed, and no "ObjectDB ... leaked" / "resources still in use" lines)
perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . -s tests/run_tests.gd
# Only this lane's tests
... -s tests/run_tests.gd -- test_npc_memory test_npc_world_phase test_npc_cooldown test_npc_dialogue_rules test_npc_memory_dialogue test_npc_serialization
# Boot smoke (expect exit 0, zero ERROR lines)
perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . --quit-after 300
# Play
/Applications/Godot.app/Contents/MacOS/Godot --path .
```

## Expected behavior

- **Memory** (`scripts/npc/npc_memory.gd`): an absent `GameState.npcs[id]` means "never met" and reads never create it. `record_met`, `record_interaction`, `acknowledge`, `raise_familiarity` write all-or-nothing on a normalized copy, one assignment, then emit `npc_event_recorded` once per newly added tag. `record_interaction` is idempotent by `event_id` (a replay changes nothing, emits nothing). An omitted or `""` concern means no concern. Unknown interaction keys are rejected.
- **Concerns and boundaries:** a concern needs tone `stressful` and may not be named for a boundary tag. A decline or a space request never opens a concern or lowers a relationship, and one record may hold genuine distress and `requested_more_space` together. A later calm or positive interaction resolves every open concern.
- **Variant priority** (`select_variant`): open unacknowledged concern, resolved unacknowledged concern, latest outcome, met, first meeting.
- **Relationship:** Stranger to Acquaintance only, never lowered. `familiar` / `friendly` are reserved names (readable, never written).
- **Puppy familiarity:** `unfamiliar` < `met` < `comfortable`, raise-only, per subject id (`emma`, `cooper`).
- **Learned names** are the tags `learned_puppy_name` / `learned_player_name`; no name string is stored.
- **World phase** (`world_phase.gd`): `set_phase` sets `GameState.world_phase` and emits `world_phase_changed` once; same phase is a silent no-op, an invalid phase an error.
- **Pace:** `step_time_s` is an optional per-NPC key (default 0.15, max 2.0); Emma is 0.30. Measured in the real game: 0.304 s per step.
- **Cooldown** (`npc_routine.gd`): the 8 s starts when the routine starts noticing (the bubble). Ending the notice does not restart it. A closed conversation starts a fresh full cooldown. One greeting per approach; none while the player stays nearby. `start_cooldown()` is public.
- **Dialogue seam** (`npc_dialogue_rules.gd`): `register(rules, memory)` adds the `npc` condition and `npc_event` effect (`acknowledge` / `met` / `interaction` bodies). Fixture-proven only; production wiring is npc-m3's.

## Test plan

Automated (275 new tests, suite 593 to 868): the whole memory API per branch (T1–T6), the world phase, `step_time_s` validation and a timed real step, the cooldown cases (early, late, staying, talking, earliest repeat) through the real routine, the dialogue forms, a fixture dialogue run through the UI-free `DialogueRunner` (first and repeat meeting, remembered outcomes, check-in, recovery, learned-name gate), and `to_dict()` / `from_dict()` plus JSON round trips of memory, flags, encounter records and world phase (spec 07 §1).

Manual (owner): Emma's pace and the cooldown feel in play. See the play checklist in the PR.

## Known risks

- `npc_actor.gd` is also edited by the encounter lane (S3). Mine is the speed lines in `configure()` only; whoever merges second resolves any conflict.
- **Decision ids:** this branch renumbered to D-044 to D-046 because `main` took D-043. If another branch merges first, renumber again (lanes.md §7).
- Existing routine tests that pinned the old cooldown start were updated (one test changed) and six added.
- A JSON round trip turns every number into a float. `NpcMemory` re-ints its known fields, but any future **numeric flag** in `GameState.flags` would come back as a float when player-facing save returns (deferred, 07 §1). Noted for the integrator in `docs/lanes/npc.md`.
- The variant priority and the concern life cycle are plan assumptions (OQ-G9 is the design team's): A-019.

## Open questions

- Emma's final pace (A-021) and the cooldown feel, judged by the owner in play.
- PD-5 is chosen but still listed as pending in `mvp-plan.md` §0 until the planning chat records it.
- Deferred to npc-m3 (owner decisions 4 and 5): the production dialogue wiring, Emma's first real memory-aware lines, and recording `met` from ordinary conversations. The four npc-m1 cleanup items stay in the backlog (owner decision 6).

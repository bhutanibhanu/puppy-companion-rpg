# Open questions

_Last updated: 2026-11-09_

Unresolved questions. **Gameplay** questions belong to the design team (01 §8 "do not
finalize without gameplay input"). Development works around them with reversible assumptions
logged in [`DECISIONS.md`](DECISIONS.md). **Development** questions are ones the dev side
will answer itself. When something is answered, move it to **Resolved** with a pointer to
where the answer now lives (a spec, `GAME_DESIGN.md`, or a `DECISIONS.md` entry).

## Gameplay (design team)

| ID | Question | Source | Blocks | Raised |
|----|----------|--------|--------|--------|
| OQ-G1 | Stat progression: starting values, bounds, and how much each outcome changes Bond / Confidence / Social Comfort / Energy / Stress. | 01 §2C, §8; 02 §10–11 | Final balance (placeholders until then, A-002). Owner confirmed 2026-11-09 that exact balancing stays provisional (spec 04 §5). | 2026-11-05 |
| OQ-G3 | Injury mechanics: what causes INJURED, its effects, and recovery. | 01 §2C, §8 | Health beyond a flag | 2026-11-05 |
| OQ-G4 | End of day: win/loss conditions (if any), endings, and how the puppy's "reaction to the day" is chosen. | 01 §3 step 9, §8 | opening-flow / day-flow integration | 2026-11-05 |
| OQ-G5 | Full encounter designs for Daniel & Bruno and Maya & Luna, plus Mrs. Wilson's and Alex's interaction details. | 02 §Status; 03 §2, §9 | Encounters after Emma & Cooper | 2026-11-05 |
| OQ-G6 | When is save/load (and the main menu's "Continue") in scope? Spec 03 §14 requires memories to persist across saves. | 01 §3 step 1; 03 §4, §14 | Spec 03 milestone 2 | 2026-11-05 |
| OQ-G7 | Relationship progression formula (Stranger → Acquaintance → Familiar → Friendly). | 03 §5 | npc lane memory work | 2026-11-05 |
| OQ-G8 | Puppy familiarity rules: how familiarity with a person/dog is gained or lost, and how it changes reactions. | 03 §5, §10 | npc lane; puppy reactions | 2026-11-05 |
| OQ-G9 | Deterministic priority order for memory-aware dialogue variants (e.g. stressful > declined > positive > first meeting > fallback?). | 03 §8 | Memory-aware dialogue | 2026-11-05 |
| OQ-G10 | How many encounters must or can happen in the first day, and does any NPC routine change depend on world phase vs specific encounter outcomes? | 01 §3 step 8; 03 §12 | day-flow integration | 2026-11-05 |
| OQ-G11 | Long-term progression and care mechanics beyond the MVP (feeding and play depth). | 01 §2E, §8 | Post-MVP | 2026-11-05 |
| OQ-G13 | Front-door hints for the Day 1 soft gate (spec 04 §3): exact wording, and whether the hint differs by what's missing (food, leash or both), by temperament, or comes with a puppy reaction. Dev drafts placeholder lines (dialogue data) for the design team to review. Draft variants (both / food / leash missing, plus an all-set fallback) are in data/dialogue/house.json `house.front_door.hint` (dialogue-m1). | 04 §3; 01 §3 steps 6–7 | Final hint content (not implementation) | 2026-11-09 |
| OQ-G14 | "Collecting the leash": is it picked up and carried, or attached to the puppy at once? Is it visible, and does it change follow behavior before the encounters' leash constraints (02 §4) apply? _Dev note (2026-11-10): whatever the answer, `day1.has_leash` (A-008) stays the "collected" flag. An attached or leashed state is separate state._ Until answered, collecting the leash changes nothing about following (A-014, puppy-m1). | 04 §3; 01 §3 step 7; 02 §4 | opening-flow; puppy and encounter lanes | 2026-11-09 |
| OQ-G15 | **Post-MVP idea (owner, 2026-11-09): off-leash behavior.** A puppy off the leash might wander, chase distractions, get frightened, or run away, depending on temperament, threats, Bond, Confidence, Social Comfort and, later, recall training. What triggers each behavior, how recall works and is trained, what the risks and consequences are, and where off-leash play is allowed? Not built in puppy-m1. The behavior FSM has one handler per base state so states like ROAM and FLEE can be added (D-033). | owner clarification 4 (puppy-m1 design); 01 §2C, §5 | Post-MVP | 2026-11-09 |

## Development (dev side decides)

| ID | Question | Source | Owner | Raised |
|----|----------|--------|-------|--------|
| OQ-D1 | Distance metric for spec 02 zones: Manhattan or Chebyshev? | 02 §5; A-003 | encounter lane | 2026-11-05 |
| OQ-D2 | Who resets/inspects NPC memory for testing (debug overlay command, test scene, or a debug save)? Spec 03 §14 asks for a repeatable testing method. | 03 §14 | npc lane | 2026-11-05 |
| OQ-D3 | Export presets (web single-threaded + macOS/Windows) and when to add them (before the first playtest). | foundation design §4 | integrator | 2026-11-05 |
| OQ-D4 | Godot install for other chats/machines (`brew install --cask godot`, 4.7.2). | foundation design §5 | owner | 2026-11-05 |
| OQ-D5 | CI on GitHub Actions (headless tests + boot smoke) now that a remote exists? | foundation design §4 | integrator | 2026-11-05 |
| OQ-D6 | Headless `--import` hangs in this environment (D-017, D-022). How will imported real art work for fresh-clone tests, the boot smoke, CI (OQ-D5) and exports (OQ-D3)? Options: find the cause of the hang, commit `.import` files and run one editor import per clone, or keep tested code paths free of texture loads. | foundation T3, T8 | art lane + integrator (before art-pass-1 lands) | 2026-11-06 |
| OQ-D7 | Encounter camera zoom (02 §2 "optionally zoom slightly") vs integer pixel scaling: no zoom, integer 2× (a big jump at 480×270), or a non-integer zoom with uneven pixels? `FollowCamera.refresh()` must be called after any zoom change. | 02 §2; D-023 | encounter + world lanes, art | 2026-11-06 |
| OQ-D8 | Dialogue readability: Godot's default font at 10 px on a 480×270 base (1440×810 window) is unconfirmed. Pick a free pixel font sized to the grid. Also, the speech-bubble anchor (`UI.BUBBLE_BOTTOM` = -27) assumes a 16×32 actor and floats high over a 16×16 dog. **dialogue-m1 (2026-11-09):** left to the art lane. A font is an asset (headless import hangs, D-022). The dialogue box API is unchanged, so a font swap is a theme or font override in `scenes/ui/dialogue_box.tscn`. Dialogue panels are written at 110 characters or less (about 3 lines at 10 px). | D-025; visual-direction §6 | art (dialogue lane reviews) | 2026-11-06 |
| OQ-D9 | Follow and walking feel: the trail-following puppy steps after its leader finishes a step, so it trails one cell behind a walking player and closes up when the player stops (D-024). Is that right, or should it follow tighter (start on the leader's `step_started`)? Held-key walking at `step_time` 0.15 s (D-021) also awaits the manual play check. **Owner 2026-11-09:** keep the one-cell-behind follow for now and refine after playtesting (puppy-m1 kept it unchanged). | D-021, D-024 | puppy lane; owner (manual play) | 2026-11-06 |
| OQ-D10 | Player/puppy swap: walking into the idle puppy swaps the two (D-024, A-007), so the puppy never traps the player. Keep it everywhere, or disable it during encounter greetings, where spec 02 §5 wants no accidental close contact? This may need design-team input. **puppy-m1:** the mechanism exists. `DogController.hold()` unbinds trail-follow and clears the leader's swap partner (no swap while held), and `release()` restores it. The encounter lane decides when to hold. | D-024; 02 §4–§5 | puppy + encounter lanes | 2026-11-06 |
| OQ-D11 | Sprite frame counts and animation set for the art lane. `visual-direction.md` §3 proposes walk 4 frames, idle 1–2 (human) / 2 (dog), rows down/left/right/up, all provisional. | 01 §6 Task C; visual-direction §3 | art lane | 2026-11-06 |
| OQ-D12 | Fur data for palette-swapped dog sprites: a per-fur color ramp needs a `breeds.json` shape change. Fur keys are allow-listed to `id`/`label`/`color` (D-019). Which shape, and is it a contract change through lanes.md? | D-019; visual-direction §8 | art + puppy lanes | 2026-11-06 |

## Resolved

| ID | Question | Answer | Resolved |
|----|----------|--------|----------|
| OQ-R1 | GitHub remote vs local-only merges? | GitHub private repo. See DECISIONS D-009. | 2026-11-05 |
| OQ-G2 | Will final NPC conversations be entirely handcrafted, or include AI-driven dialogue? | Handcrafted, branching, personality-driven dialogue for the MVP. No LLM dialogue (spec 04 §1, `GAME_DESIGN.md` §9). Use of AI after the MVP hasn't been decided. | 2026-11-09 |
| OQ-G12 | Leaving home on the first day: must feeding and the leash gate the front door, and what happens on an early try? | Yes, soft story gating: both are required before leaving home on Day 1, and the door gives natural hints if either is missing. Other home activities stay optional (spec 04 §3–4, `GAME_DESIGN.md` §7). Built in opening-flow, with hint content in dialogue data (A-006, A-008). Hint wording: OQ-G13. | 2026-11-09 |
| OQ-D13 | Scene-swap rollback restores only the player and the persistent actors (T16), so an NPC in the old world came back off the grid when a transition rolled back. Snapshot every `GridMover`, or have NPCs re-place themselves on re-entering the tree? | NPCs re-place themselves when they re-enter the tree (npc-m1 T6, `scripts/npc/npc_actor.gd`), with no core change: synchronously at the last cell when it is free, so the NPC is back on the grid before a failed `go_to()` returns (fix round 1); only if that cell was taken while detached, deferred to the nearest free cell (BFS in `neighbors4` order) after the router has re-placed the player. The routine is kept. Tested with a real fresh-router rollback (`tests/npc/test_npc_reentry.gd`). See DECISIONS D-038. | 2026-11-10 |

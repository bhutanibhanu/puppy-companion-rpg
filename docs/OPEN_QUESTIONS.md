# Open questions

_Last updated: 2026-11-05_

Unresolved questions. **Gameplay** questions belong to the design team (01 §8 "do not
finalize without gameplay input"). Development works around them with reversible assumptions
logged in [`DECISIONS.md`](DECISIONS.md). **Development** questions are ones the dev side
will answer itself. When something is answered, move it to **Resolved** with a pointer to
where the answer now lives (a spec, `GAME_DESIGN.md`, or a `DECISIONS.md` entry).

## Gameplay (design team)

| ID | Question | Source | Blocks | Raised |
|----|----------|--------|--------|--------|
| OQ-G1 | Stat progression: starting values, bounds, and how much each outcome changes Bond / Confidence / Social Comfort / Energy / Stress. | 01 §2C, §8; 02 §10–11 | Final balance (placeholders until then, A-002) | 2026-11-05 |
| OQ-G2 | Will final NPC conversations be entirely handcrafted, or include AI-driven dialogue? | 01 §4, §8 | Dialogue architecture beyond placeholders | 2026-11-05 |
| OQ-G3 | Injury mechanics: what causes INJURED, its effects, and recovery. | 01 §2C, §8 | Health beyond a flag | 2026-11-05 |
| OQ-G4 | End of day: win/loss conditions (if any), endings, and how the puppy's "reaction to the day" is chosen. | 01 §3 step 9, §8 | opening-flow / day-flow integration | 2026-11-05 |
| OQ-G5 | Full encounter designs for Daniel & Bruno and Maya & Luna, plus Mrs. Wilson's and Alex's interaction details. | 02 §Status; 03 §2, §9 | Encounters after Emma & Cooper | 2026-11-05 |
| OQ-G6 | When is save/load (and the main menu's "Continue") in scope? Spec 03 §14 requires memories to persist across saves. | 01 §3 step 1; 03 §4, §14 | Spec 03 milestone 2 | 2026-11-05 |
| OQ-G7 | Relationship progression formula (Stranger → Acquaintance → Familiar → Friendly). | 03 §5 | npc lane memory work | 2026-11-05 |
| OQ-G8 | Puppy familiarity rules: how familiarity with a person/dog is gained or lost, and how it changes reactions. | 03 §5, §10 | npc lane; puppy reactions | 2026-11-05 |
| OQ-G9 | Deterministic priority order for memory-aware dialogue variants (e.g. stressful > declined > positive > first meeting > fallback?). | 03 §8 | Memory-aware dialogue | 2026-11-05 |
| OQ-G10 | How many encounters must or can happen in the first day, and does any NPC routine change depend on world phase vs specific encounter outcomes? | 01 §3 step 8; 03 §12 | day-flow integration | 2026-11-05 |
| OQ-G11 | Long-term progression and care mechanics beyond the MVP (feeding and play depth). | 01 §2E, §8 | Post-MVP | 2026-11-05 |

## Development (dev side decides)

| ID | Question | Source | Owner | Raised |
|----|----------|--------|-------|--------|
| OQ-D1 | Distance metric for spec 02 zones: Manhattan or Chebyshev? | 02 §5; A-003 | encounter lane | 2026-11-05 |
| OQ-D2 | Who resets/inspects NPC memory for testing (debug overlay command, test scene, or a debug save)? Spec 03 §14 asks for a repeatable testing method. | 03 §14 | npc lane | 2026-11-05 |
| OQ-D3 | Export presets (web single-threaded + macOS/Windows) and when to add them (before the first playtest). | foundation design §4 | integrator | 2026-11-05 |
| OQ-D4 | Godot install for other chats/machines (`brew install --cask godot`, 4.7.2). | foundation design §5 | owner | 2026-11-05 |
| OQ-D5 | CI on GitHub Actions (headless tests + boot smoke) now that a remote exists? | foundation design §4 | integrator | 2026-11-05 |

## Resolved

| ID | Question | Answer | Resolved |
|----|----------|--------|----------|
| OQ-R1 | GitHub remote vs local-only merges? | GitHub private repo. See DECISIONS D-009. | 2026-11-05 |

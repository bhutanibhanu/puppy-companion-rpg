# Puppy Companion RPG: Owner Decisions, First-Outing Follow-up (2026-11-16)

> Source of truth from the project owner (approved 2026-11-16 in the planning chat, after
> spec 06 was saved). Extends `06-owner-decisions-2026-11-16.md` and settles some of the pending
> decisions in `docs/mvp-plan.md` §0. Do not edit. Record deviations in `docs/DECISIONS.md` and
> open points in `docs/OPEN_QUESTIONS.md`. Summarized in `docs/GAME_DESIGN.md`. Spec number 05
> stays reserved for the art-direction spec.

## Decisions

1. **Saving (settles PD-3).** Player-facing save/load and Continue are deferred for this build.
   This is an explicit scope reduction against `03-npc-memory-routines.md` §14 ("memories
   persisting across scene transitions and saves") and uses the option `01-technical-handoff.md`
   §3 leaves open ("Continue (when supported)"). Kept: memory persists across scene changes in
   play, and the serialization tests stay (NPC memory, encounter records, flags and the world
   phase round-tripped through `to_dict()` / `from_dict()`, including first-meeting,
   repeat-meeting and remembered-outcome cases).
2. **camera-fix is deferred.** The southern camera-shake reminder (REMINDERS R3) stays open.
   Revisit it if the issue happens again during playtesting.
3. **House framing (PD-1) stays pending** until the art chat's visual comparisons are ready.
4. **Encounter development proceeds on the current graybox.** art-pass-1 stays queued for
   review of the art package (PD-6).

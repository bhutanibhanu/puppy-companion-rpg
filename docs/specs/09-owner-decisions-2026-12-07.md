# Puppy Companion RPG: Owner Decisions, Leash Attachment (PD-4) (2026-12-07)

> Source of truth from the project owner (the decision was given 2026-12-03 and confirmed with the puppy-m2 merge on
> 2026-12-07; recorded here by the planning chat). Settles PD-4 in `docs/mvp-plan.md` §0 and extends
> `06-owner-decisions-2026-11-16.md` §2.4. It does not override unrelated requirements. Do not edit. Record deviations in
> `docs/DECISIONS.md` and open points in `docs/OPEN_QUESTIONS.md`. Summarized in `docs/GAME_DESIGN.md`.

## Decisions

1. **PD-4 is settled, Option A: the leash clips on when it is collected.** Collecting the leash attaches it to the puppy at once.
   It is visible outdoors as a short leash line, and the puppy follows exactly as before (the leash never changes following).
2. **One stored flag, one writer.** The attached state is the flag `leash.attached`, written only by the puppy lane's leash
   helper (`Leash.attach()`, `Leash.detach()`, `Leash.is_attached()`). `day1.has_leash` keeps meaning "collected" and is never
   cleared on Day 1.
3. **Who calls it.** opening-flow calls `Leash.attach()` after the leash is collected (its last task). day-flow calls
   `Leash.detach()` when the outing is confirmed finished, and calls the puppy's `play_homecoming()`. Other lanes only read
   `Leash.is_attached()`.
4. **Resolves OQ-G14** (is the leash picked up and carried, or attached at once, is it visible, does it change following).

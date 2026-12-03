# Puppy Companion RPG: Owner Decisions, Puppy Temperament and Stats (2026-12-03)

> Source of truth from the project owner (given 2026-12-03 in the planning chat, while the first-outing
> lanes were in review). Extends `06-owner-decisions-2026-11-16.md` and `01-technical-handoff.md` §2C and §5.
> It does not override unrelated requirements. Do not edit. Record deviations in `docs/DECISIONS.md` and
> open points in `docs/OPEN_QUESTIONS.md`. Summarized in `docs/GAME_DESIGN.md`.

## Decisions

1. **Raw stats and temperament controls are debug-only.** The player never sees numeric stats and never
   picks a temperament. Any control that sets or shows them (for example the encounter test scene's
   temperament and stat keys, or a debug overlay) exists only in debug tooling and is never part of the
   normal game.
2. **Temperament is assigned randomly, once per puppy, independent of breed.** It is drawn when the puppy
   is created at the start of a new game, kept for the life of that puppy and never re-drawn. It does not
   depend on breed, fur or name, and it never decides success or failure by itself (01 §2C, 02 §11).
3. **The player discovers temperament through behavior.** The puppy's reactions, its first interaction,
   what it investigates, avoids or gets excited about, and the player's own observation show it. The game
   does not announce a temperament label as a fact.
4. **Balanced starting stats that evolve through play.** The puppy starts from balanced values, and play
   moves them (small, visible changes from what the player does). The exact values, formulas and rates stay
   provisional (04 §5, OQ-G1).

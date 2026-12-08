# Puppy Companion RPG: Owner Decisions, House Framing Accepted (PD-1) (2026-12-07)

> Source of truth from the project owner (given 2026-12-07 after a normal-game playtest of art PR 2 / PR #12; recorded by the
> planning chat). Settles PD-1 in `docs/mvp-plan.md` §0 and completes `05-art-direction.md` §4.4 and §8.8. It does not override
> unrelated requirements. Do not edit. Record deviations in `docs/DECISIONS.md` and open points in `docs/OPEN_QUESTIONS.md`.
> Summarized in `docs/GAME_DESIGN.md`.

## Decisions

1. **The 2× integer indoor framing is accepted** (the trial of 05 §4.4: a 2× zoom in the house, the designed backdrop and wall frame,
   and dialogue anchored to the top when the target is in the lower half of the view). The owner accepted it from the in-game playtest
   of 2026-12-07. It stays on (`house.zoom` in `data/scenes.json`).
2. **Real 16:10 and fullscreen verification remains pending.** The owner did not try 16:10, and no real 16:10 frame exists (the 16:10
   behavior is covered by the camera math and the dialogue anchor rule in tests only). This is a check still to do, not an open
   framing decision. If it fails, fix it within the accepted framing (05 §8.8's fallback to 1× applies only if the owner says so).

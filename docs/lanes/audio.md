# Audio lane notes

Running notes for the audio lane (`assets/audio/`, `scripts/audio/`, `data/audio/`, `tests/audio/`, `default_bus_layout.tres`, and the audio rows of `CREDITS.md`). Append, don't rewrite (lanes.md §7). Decisions live in `docs/DECISIONS.md`; this file points at them. Milestone: `audio-m1` (`docs/features/audio-m1/`).

## Reserved ids (owner, 2026-12-08)

DECISIONS **D-100 to D-109**, assumptions **A-042 to A-049**, open questions **OQ-D41 to OQ-D49**. This lane takes the next free id in each range when it records a row. Unused ids stay unused.

## Rules this lane follows

- No fifth autoload (D-004): the `AudioDirector` node is installed under Main (a listed `main.gd` change).
- Free assets only, a `CREDITS.md` row for every file, and the Credits panel text (`assets/credits/credits.txt`) must stay true (tests in `tests/audio/` and art's `tests/art/`).
- No gameplay reward, distress or failure sound from initialization, loading, a session reset, a decline, an end, a request for space or any encounter outcome (design 3.7).
- Listening quality is unverified: every audio check in this lane is a measurement of files, state or levels, not listening.

## For day-flow (return to the title, OQ-D29)

- The audio side needs nothing from day-flow beyond showing the title through `OpeningFlow.show_title()`: that emits the additive signal `OpeningFlow.title_shown`, and the `AudioDirector` then disarms gameplay sounds, goes back to the home loop and re-arms on the next `Main.game_started`.
- `AudioDirector.reset_session()` is public and idempotent. Calling it from a teardown is allowed and optional.
- A second New Game adds **no** connection (every connection is made once, guarded with `is_connected`).
- `main.gd`: the audio lines (`_install_audio()` between `_install_encounters()` and `_install_opening()`, and one hand-over line in `_install_opening()`) sit beside day-flow's `_install_day()`. Whoever merges second keeps both. `export-check.sh`'s `GROUPS_LIST` must keep both `tests/day/` and `tests/audio/`.

## Follow-ups (not in audio-m1)

- **Delete `<repo>/.playwright-mcp/`** in the `puppy-companion-rpg-audio-m1` worktree after the lane. The browser downloads and snapshots from the sourcing session are there, untracked and never staged. The deletion command was refused by the auto-mode rules and the owner said to leave it; no other deletion route was tried. The verified downloads were also kept in a scratch directory outside the repo.
- An owner listening pass (loudness balance, the two loops together, whether footsteps are tiring).
- Dog barks (omitted by the owner's decision), a separate title theme, ducking music under dialogue, a lower-bitrate re-encode for the Web build.

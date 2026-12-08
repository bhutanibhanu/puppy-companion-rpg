# Puppy Companion RPG (working title)

2D top-down, grid-based companion RPG — university game dev class project.

- Specs from the design team: [`docs/specs/`](docs/specs/)
- Feature work runs through `/pipeline`: `docs/features/<slug>/`

Engine: Godot 4.7.2 (stable), GDScript only.

## Run the game

1. Install Godot 4.7.2, for example `brew install --cask godot`. The binary is then
   `/Applications/Godot.app/Contents/MacOS/Godot`.
2. From the repo root: `/Applications/Godot.app/Contents/MacOS/Godot --path .`. Or open the
   folder in the Godot editor and press Play (F5).

After cloning, and after pulling new art, import the art once (a few seconds, no editor needed):
`perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . --import`
Do this in every clone or worktree: tests and the boot smoke that load real art need it. The game
boots straight into the house (a debug quick-start until the opening menus exist).

**Controls (as built):**

| Key | Action |
|---|---|
| WASD / arrow keys | Move (hold to keep walking) |
| E | Interact, advance dialogue |
| Enter | Confirm |
| 1–4 | Pick a choice |
| Esc | Cancel a cancellable choice |
| F3 | Toggle the debug overlay |
| Q, Space | Mapped (observe, actions) but not used yet |

## Tests

Headless runs are wrapped in `perl -e 'alarm 120; exec @ARGV'` because headless Godot runs have
hung in this environment, and macOS has no `timeout` (exit 142 = timed out).

```sh
# The whole suite is about 4 minutes in one process, over the 120 s alarm, so run it in 4 bounded groups of about 60 to 70 s each
# (exit 0 = all passed in each; 142 = timeout). The groups are GROUPS_LIST in docs/workflow/export-check.sh, repeated in CLAUDE.md Commands:
# whole directories ending in '/' or full .gd paths after `--`, never a bare prefix (run_tests.gd matches by substring).
# Check that every test file is in exactly one group (seconds, no Godot): docs/workflow/export-check.sh --check-groups-only
# Example for one group (replace the filters with another group's from CLAUDE.md):
perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . -s tests/run_tests.gd -- tests/opening/
# Boot smoke: exit 0 and no ERROR lines
perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . --quit-after 300
```

## Build (development builds)

`export_presets.cfg` has two presets, `macOS` (unsigned, not notarized) and `Web` (single-threaded). Export needs the Godot 4.7.2 export templates, which are installed once outside the repo.
Setup, the export commands, what an export needs, and the scripted check (`docs/workflow/export-check.sh`) are in [`docs/workflow/exports.md`](docs/workflow/exports.md).
These builds are for development and playtests, not releases.

## Project docs (synced via GitHub `main`)

- [`docs/GAME_DESIGN.md`](docs/GAME_DESIGN.md): confirmed gameplay requirements
- [`docs/DEV_STATUS.md`](docs/DEV_STATUS.md): implementation progress, architecture, tests
- [`docs/OPEN_QUESTIONS.md`](docs/OPEN_QUESTIONS.md): unresolved design questions
- [`docs/DECISIONS.md`](docs/DECISIONS.md): technical decisions and rationale

## Technical docs

- [`docs/technical-design.md`](docs/technical-design.md): engine choice, module map, scenes, data flow
- [`docs/visual-direction.md`](docs/visual-direction.md): resolution, sprite-sheet contract, UI style
- [`docs/mvp-plan.md`](docs/mvp-plan.md): milestones and their order
- [`docs/adr/`](docs/adr/): architecture decision records
- [`docs/workflow/lanes.md`](docs/workflow/lanes.md): lane ownership, merge rules, contracts, core API
- [`docs/workflow/lane-prompts.md`](docs/workflow/lane-prompts.md): openers for parallel lane chats

## First-time setup after cloning

```sh
git config core.hooksPath .githooks   # gitleaks secret scan on every commit (needs: brew install gitleaks)
```

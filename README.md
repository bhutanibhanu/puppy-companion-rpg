# Puppy Companion RPG (working title)

2D top-down, grid-based companion RPG — university game dev class project.

- Specs from the design team: [`docs/specs/`](docs/specs/)
- Feature work runs through `/pipeline`: `docs/features/<slug>/`

Engine: Godot 4.7.2 (stable). Setup instructions land with the foundation feature.

## Project docs (synced via GitHub `main`)

- [`docs/GAME_DESIGN.md`](docs/GAME_DESIGN.md): confirmed gameplay requirements
- [`docs/DEV_STATUS.md`](docs/DEV_STATUS.md): implementation progress, architecture, tests
- [`docs/OPEN_QUESTIONS.md`](docs/OPEN_QUESTIONS.md): unresolved design questions
- [`docs/DECISIONS.md`](docs/DECISIONS.md): technical decisions and rationale

## First-time setup after cloning

```sh
git config core.hooksPath .githooks   # gitleaks secret scan on every commit (needs: brew install gitleaks)
```

# CLAUDE.md — Puppy Companion RPG

Project-wide rules for every Claude session, in every worktree. This file lives on `main`,
so every new worktree branched from `main` gets it.

## Project basics

- Godot 4.7.2, GDScript only. Binary: `/Applications/Godot.app/Contents/MacOS/Godot`.
- Specs from the design team: `docs/specs/` (source of truth, never edit).
- Feature work runs through `/pipeline` in a worktree per milestone (`feat/<slug>`).
- Test, smoke, and code-convention details are added by the foundation milestone.

## Sync docs (GitHub ↔ design conversation)

The owner syncs a separate game-design conversation through these files on GitHub `main`.
Keep them accurate. Update them **on the same branch as the work** so merges carry them.

| File | Holds | Update when |
|------|-------|-------------|
| `docs/GAME_DESIGN.md` | Confirmed gameplay requirements, summarized with spec § citations | Only when the design team confirms new gameplay (a new spec, or an explicit owner instruction). **Never change a confirmed gameplay decision on your own.** |
| `docs/DECISIONS.md` | Technical decisions, deviations from specs, reversible assumptions | In the same commit or task as the decision. Mark `planned` on a feature branch and flip to `active` when it merges. |
| `docs/OPEN_QUESTIONS.md` | Unresolved gameplay (design team) and development questions | When a question arises. Move it to Resolved, with a pointer, when answered. |
| `docs/DEV_STATUS.md` | Progress, what works, architecture, tests | At every milestone boundary: before `/ship` opens the PR, and whenever a milestone's status changes. |

Rules:
- **New design spec pasted?** Save it verbatim as `docs/specs/NN-<slug>.md` with the
  standard "source of truth, do not edit" header. Then update `GAME_DESIGN.md`, and add its
  open questions and any foundation/lane impacts.
- **Gameplay vs technical:** spec 01 §8 lists what dev may decide alone. Anything else goes to
  `OPEN_QUESTIONS.md` with a reversible assumption in `DECISIONS.md`, not a decision.
- **Before `/ship`:** confirm all four docs reflect the milestone, then commit them with it.
- `docs/decision-log.md` is only a pointer (the specs cite it). Don't write entries there.

## Git and GitHub

- Remote: `origin` = `https://github.com/bhutanibhanu/puppy-companion-rpg` (private). Shared
  by all worktrees.
- Push completed milestones: the feature branch is pushed when `/ship` opens its PR, and the
  owner merges to `main`. Push `main` after any direct commit to it. Never force-push `main`.
- **Secrets:** never commit `.env*`, keys, keystores, export credentials, or
  `.claude/settings.local.json`. The `.githooks/pre-commit` gitleaks scan blocks secrets. If it
  fires, stop and tell the owner. **Never bypass it with `--no-verify`.**
- New clone? Run `git config core.hooksPath .githooks` once. It covers all its worktrees.

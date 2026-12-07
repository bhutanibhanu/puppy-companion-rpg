# exports-e1: export templates, export presets and a runnable build from a fresh clone

Plan alignment: mvp-plan @ c1d6593 · serves AC-13 (and prepares AC-12's "release build", E2) · beats none (integrator lane, no player-facing change) · pending: none for this lane (PD-1 final acceptance is unrelated to the build; the `PD-6` art gate for release builds is the owner's call at E2, not here)

_Lane: integrator. Branch `feat/exports-e1`, worktree `../puppy-companion-rpg-exports-e1`. Status: **design, waiting for owner checkpoint 1 (approve `design.md`).**_
_Sources read: CLAUDE.md, `mvp-plan.md` (all; row §7 #4, §0, §4 "Builds", §9, §10 AC-13, §7 checkpoints E1 and E2), specs 05 §2, §8.1, §8.6 and 06 §2.2, §2.7, §2.8,
`lanes.md` (§3, §5, §6, §9), `OPEN_QUESTIONS.md` (OQ-D3, OQ-D5, OQ-D6, OQ-D16), `docs/lanes/art.md` (the import step), `.gitignore`, `project.godot`,
`DEV_STATUS.md`, `DECISIONS.md` ids, the runtime file reads in `scripts/`, and the diff of PR #12 (`feat/art-pass-1b`, still open) against `main`._

## 1. Goal

A runnable exported build of what is on `main` today (Slice A plus the merged lanes, boot into the quick-start graybox), made from a **fresh clone**
by a documented, timed chain: clone, import, suite, boot smoke, export, run the build and see it boot. Also: `export_presets.cfg` for **macOS** and
**single-threaded web** (OQ-D3), the export templates installed, and a record of what an export needs so the E2 repeat after art PR 2 (#12) is
mechanical. The chain is the AC-13 evidence ("the release build runs from a fresh clone, suite and boot smoke pass").

**Not in this lane:** any game code, scene or data change (`project.godot`, `scripts/`, `data/`, `scenes/`, `assets/` stay untouched), signing or notarization,
Windows or Linux builds, hosting the web build, CI (proposed in §7 only), the E2 check itself (planned as a follow-up task, §8).

## 2. What I found (verified in this worktree, 2026-12-07)

| Fact | How I checked |
|---|---|
| Godot is `4.7.2.stable.official.ed1daf0bf`. `~/Library/Application Support/Godot/export_templates/` exists and is **empty**. | `Godot --version`, `ls`. |
| No `export_presets.cfg` in the repo. `.gitignore` already ignores `builds/`, `export.cfg`, `export_credentials.cfg`, signing keys and `*.mobileprovision`, and says `export_presets.cfg` itself is safe to commit. | `ls`, `.gitignore`. |
| The 4.7.2 templates are one file, `Godot_v4.7.2-stable_export_templates.tpz`, **1,281,349,702 bytes (about 1.19 GiB)**, at `github.com/godotengine/godot-builds/releases/download/4.7.2-stable/`. I did **not** download it (HTTP HEAD only: 302, then 200). Disk: 756 GiB free. | `curl -I`, `df`. |
| The game reads **non-resource files at runtime**: 13 JSON paths by constant (`data/puppy/*`, `data/player/presets.json`, `data/balance/puppy.json`, `data/scenes.json`, `data/maps/*.json` via the world scenes, `data/encounters/emma_cooper/*.json`) and whole folders by `DirAccess` (`dialogue_db.gd`, `npc_db.gd`). Godot's default "export all resources" does **not** include non-resource files such as `.json` and `.txt`; the Resources tab's include filter is what adds them (Godot docs, "Export filters"). Unverified here until the first export: whether the JSON files in this project are picked up another way. **The first export is run without an include filter on purpose, to measure this** (T4). | `grep FileAccess`/`res://…json` on `main`; Godot docs via context7; the PCK listing in T4 settles it. |
| **PR #12 (art-pass-1b) adds more runtime reads of that kind:** `assets/dogs/sheets.json`, `assets/emotes/emotes.json`, `assets/characters/npcs.json`, `assets/characters/players.json`, `assets/credits/credits.txt` (a `.txt`, so `*.json` alone is not enough), and a changed `data/scenes.json`. It is **open**, so I did not build against it. | `git grep` on the fetched `feat/art-pass-1b`. |
| `scripts/` and `scenes/` reference no `res://tests/`, `res://docs/` or `res://tools/` path. (Re-checked in T3 with a scan test.) | `git grep`. |
| **The suite no longer fits one 120 s alarm.** OQ-D16: after puppy-m2, `main` has 1750 tests and the three directory groups sum to about 124 s (`tests/puppy` 16 s, `tests/encounter` plus `tests/npc` 98 s, the rest 10 s). A single `run_tests.gd` run can exit 142. | OQ-D16 text; I will measure it in T5 rather than trust it. |
| Fresh worktree import: `--import` ran clean here. | I ran it. |

## 3. Decisions to take (all reversible, all in `docs/DECISIONS.md` as `planned (exports-e1)`)

| # | Decision | Why |
|---|---|---|
| **E-1** | **Install the 4.7.2 templates by hand**, not through the editor GUI: download the `.tpz` and `SHA512-SUMS.txt` from the official `godot-builds` release into a fresh scratch directory, verify the SHA-512, unzip it in that directory, copy the `templates/` contents to `~/Library/Application Support/Godot/export_templates/4.7.2.stable/` (the folder name Godot expects for this build), and delete the download. Nothing enters the repo. | Scriptable, repeatable on the owner's other machine (OQ-D4), no GUI. **Needs your OK first** (it is a 1.19 GiB download and writes outside the repo). |
| **E-2** | **Two presets: `macOS` and `Web`.** Both `runnable=true`, release builds by default; the chain exports **debug first** (errors print) and release second. Paths `builds/macos/PuppyCompanionRPG.zip` and `builds/web/index.html`. `builds/` is already ignored. | OQ-D3, mvp-plan §7 row 4. |
| **E-3** | **Web is single-threaded:** `variant/thread_support=false`. Plays on any HTTPS or localhost server with no COOP/COEP headers. Trade-off (Godot docs): more exposed to performance and audio problems. Audio does not exist yet (audio-m1). | OQ-D3 names it; threaded web needs "cross-origin isolated" hosting, which we do not have. |
| **E-4** | **macOS is unsigned and not notarized**, `codesign/codesign=0`, no team id, no passwords, bundle id `com.example.puppycompanion` (placeholder; the owner picks the real one before any public release), architecture `universal`, format zip. The owner opens it with right-click → Open, or `xattr -dr com.apple.quarantine`, on another Mac. | The owner has no Apple developer credentials in play; credentials must not enter the repo. Notarization is a release task, not E1. |
| **E-5** | **Export filters:** mode all resources; `include_filter` = the file extensions the game reads at runtime (`*.json, *.txt`, finalized from T4's measurement and a scan of `data/` and `assets/`); `exclude_filter` = `tests/*, docs/*, tools/*, builds/*, *.md, HANDOFF.md, REMINDERS.md` (so the shipped PCK carries no tests, fixtures or docs). | Smaller, and fewer ways to leak local notes. A **config test** pins it (see E-6). |
| **E-6** | **A test guards the presets** (`tests/core/test_export_presets.gd`, integrator-owned path). It parses `export_presets.cfg` and asserts: both presets exist and are named as documented; `variant/thread_support` is false; every non-resource extension that appears under `data/` and `assets/` and is read at runtime is covered by `include_filter` (it scans for `.json`, `.txt`, `.csv`, `.cfg`, `.md`... and fails with a message naming the file, so a new lane that adds a data file type breaks the test, not the build); the exclude filter covers `tests/`, `docs/`, `tools/`; no credential-looking key holds a value (`codesign/*password*`, `apple_team_id`, `api_key*`, `identity`, etc. are empty). | AC-13 and the QA rule: "broken import or build paths" are blockers, and new logic without tests is a blocker. This makes E2 a one-liner instead of a rediscovery. |
| **E-7** | **The chain is run from a clone of the committed branch** (`git clone --branch feat/exports-e1 <worktree path> <scratch>/clone`), in the session scratchpad (not `/tmp`), so it uses only tracked content. After the PR merges, the E2 repeat clones `origin/main`. | The presets are not on `main` until the PR merges, so cloning the remote `main` now would not contain them. |
| **E-8** | **How "the build boots" is checked (E1):** (a) macOS: run the exported binary headless with `--headless --quit-after 300`, require exit 0 and zero `ERROR`/`SCRIPT ERROR` lines, the same bar as the editor boot smoke; then (b) one visible launch with a short `--write-movie` capture if the template supports it (if not, I say so and fall back to a screenshot of the running window). Web: serve `builds/web` with `python3 -m http.server` on localhost, load it with the Playwright browser tool, require no console errors and a non-blank canvas screenshot, and press one movement key and re-screenshot. | Same evidence level as the plan's "boot smoke and a short movie-mode capture" for scene/boot changes (§9). Each check's outcome is recorded as passed, failed or unverified. |
| **E-9** | **The suite is run in the OQ-D16 groups for the chain** (`-- tests/puppy`, `-- tests/encounter tests/npc`, and the rest by negative grouping through explicit directory filters), because one process can hit the 120 s alarm; I record each group's time and count, and the total must equal the full suite's `N passed, 0 failed`. I will **not** edit CLAUDE.md's alarm (the planning chat's call): I raise it in the PR as an option (raise to 240 s, or ship a grouped-run helper). | OQ-D16 says a timeout is not a pass. |

## 4. Deliverables (integrator-owned paths only)

| Path | What |
|---|---|
| `export_presets.cfg` | The two presets (new, the lanes.md §3 integrator row already names it). |
| `tests/core/test_export_presets.gd` (+ `.uid`) | E-6. |
| `docs/workflow/exports.md` | How to install the templates, export, run and check; the filter rules; "what an export needs" (the list for any lane adding a data file type); timings table; known limits (unsigned macOS, single-threaded web). |
| `docs/workflow/export-check.sh` (+ executable bit) | The chain as one script (clone, import, grouped suite, boot smoke, export both, boot check on macOS), printing step times. It stops at the first failure and never touches credentials. **Optional, tell me if you would rather have docs only** (the script is not on the lanes.md ownership list; `docs/workflow/` is the integrator's). |
| `docs/workflow/lanes.md` §9 | Two rows: Export and Run-the-build commands (the integrator's file). |
| `README.md` | A short "Build" paragraph pointing to `exports.md`. |
| `docs/DECISIONS.md` | E-1 to E-9 as the next free ids after D-073 (art-pass-1b holds D-069 to D-073, so I claim **D-074 onward**), `planned (exports-e1)`, flipped to `active` at merge. |
| `docs/OPEN_QUESTIONS.md` | OQ-D3 to Resolved (presets and a measured export), OQ-D6 updated with the export evidence ("still open: CI, E2 after art"), OQ-D5 pointer to §7, a new OQ-D22 (exact bundle id and signing for any public release). |
| `docs/DEV_STATUS.md` | The exports-e1 row and the E1 line; the build timings. Updated before `/ship`. |
| `docs/lanes/integrator.md` (new) | Lane notes: what E2 needs, the CLAUDE.md lines I suggest the planning chat apply (an Export row in the Commands table; the grouped-suite note), and a "contract changes: none". |
| `docs/features/exports-e1/` | `design.md`, `progress.md`, `state.json`, `handoff.md`, `qa.md`. |

**Contract changes: none.** No `scripts/core/`, `project.godot` or lane-path edit. If an export needs a game-side fix (a file the build cannot find, a path
that fails in a PCK), I **stop and report it** rather than patch another lane's code (CLAUDE.md "Stop and ask").

## 5. The chain and what gets timed

Each step is timed with `date +%s` around it; results go into `exports.md` and `DEV_STATUS.md`.

| Step | Command (inside the fresh clone, each under `perl -e 'alarm 120; exec @ARGV'` except the template install and the export, whose alarm I size from the first run) | Expect |
|---|---|---|
| 1 clone | `git clone --branch feat/exports-e1 <worktree> <scratch>/clone` | no `.godot/` |
| 2 import | `Godot --headless --path . --import` | exit 0, 2 to 3 s (art.md) |
| 3 suite | the grouped runs (E-9) | `N passed, 0 failed` summed, exit 0 each |
| 4 boot smoke | `Godot --headless --path . --quit-after 300` | exit 0, zero `ERROR` |
| 5 export | `Godot --headless --path . --export-debug "macOS" builds/macos/...` then `--export-release`, same for `"Web"` | exit 0, files exist, sizes recorded |
| 6 run the build | E-8 | boots, no errors |

One-time, outside the chain: the template download and install (E-1), timed once, with the SHA-512 result.

## 6. Credentials and secrets

- Nothing signed, so no keys, identities, passwords or API tokens exist to commit. The macOS preset holds an empty `codesign/identity`, empty
  team id and empty notarization fields. Godot keeps preset passwords in `.godot/export_credentials.cfg`, which is gitignored.
- `export_credentials.cfg`, `builds/` and the downloaded `.tpz` are never staged. The `.githooks/pre-commit` gitleaks scan stays on, and I never use
  `--no-verify`. If the hook fires I stop and tell you.
- E-6's test fails if a credential-like key holds a value, so a future edit that pastes one in is caught before a commit.

## 7. CI proposal (OQ-D5, **not built**, for you to accept or decline)

- **Shape:** one GitHub Actions workflow on pull requests and pushes to `main`: check out, download the Godot 4.7.2 Linux editor binary (and, only for
  the export job, the templates, cached), run the import, the grouped suite, the boot smoke, and a web export plus a headless boot check of the exported
  files. macOS export stays a local or on-demand job.
- **Why a Linux runner:** cheaper and faster than macOS minutes on a private repo. The cost multiplier and free-minute allowance for private repos are
  **unverified** (I did not look them up); check before accepting.
- **Open issues I would settle first:** the suite is about 124 s grouped (OQ-D16) and must be split across parallel jobs; the OQ-D6 camera-service hang
  was macOS-specific, so Linux CI should not hit it, but that is unproven; the Godot binary and template downloads must be pinned by SHA-512.
- **Decision for you:** build it as a follow-up lane after E2, or leave OQ-D5 open. I recommend deferring until the checkpoints through Slice B and E2 are done.

## 8. Follow-up task: E2 (planned here, run after art PR 2 (#12) merges)

E2 is the same chain, from a clone of `origin/main`, with real art, plus these extra checks. It is **a task in `progress.md` marked blocked until #12
merges**, and I run it in this chat if the lane is still open then; otherwise it becomes a short lane (`exports-e2`) for a later chat.

1. Merge `origin/main` into the branch (phase-boundary rule), re-run the import (new PNGs and `.import` files, fonts).
2. Run E-6's test: it should already fail if #12's `.txt` or `.json` files are not covered by the include filter.
3. The full chain, timed again; compare sizes against E1 (the PNG and font import adds to the PCK).
4. In the exported build, check that real art, the Monogram font, the credits panel text (`credits.txt`) and `sheets.json`-driven sprites load. The headless
   boot smoke catches missing files as `ERROR` lines; a visible run or movie capture confirms the pixels are right, not blank.
5. Confirm the **placeholder-art rule**: any release with placeholder art needs the owner's approval (05 §2, 06 §2.8). #12 contains files named
   `PLACEHOLDER` (beagle, corgi, Cooper, NPC), so the E2 build is a **development** build, not a release candidate, and I label it that way.
6. Then OQ-D6 can be marked resolved for fresh clones and exports (CI stays under OQ-D5).

## 9. Risks

| Risk | Plan |
|---|---|
| The 1.19 GiB download fails or the hash differs | Stop and report. Never install an unverified archive. |
| Export succeeds but the build misses JSON or text files | E-5 and E-6 (include filter, a test), and the boot check in E-8 fails loudly. |
| `DirAccess` folder listings behave differently inside a PCK (dialogue and NPC folders) | The boot smoke of the exported build exercises both loaders. If it fails it is a game-side issue: stop and report (not mine to patch). |
| The exported macOS app is blocked by Gatekeeper on another machine | Documented workaround in `exports.md` (E-4); local runs from the terminal are unaffected. |
| The web build is slow or stutters (single-threaded) | Recorded, not fixed here. It is the OQ-D3 trade-off. |
| `--write-movie` or `--quit-after` is unsupported in an export template | Detected in T8; I report it as unverified and use the fallbacks in E-8. |
| The suite hits the alarm | E-9: grouped runs, and the alarm change is raised, not made. |

## 10. Acceptance (for the PR)

1. A fresh clone of the branch goes through all six steps in §5 with exit 0 and the expected output, with times and sizes recorded.
2. `export_presets.cfg` has the two presets; `git status` after the chain is clean (no `builds/`, no credentials, no generated files tracked).
3. `tests/core/test_export_presets.gd` passes and fails when I deliberately remove `*.json` from the include filter (shown once).
4. The exported macOS build and the web build each boot with no error lines.
5. `exports.md` lists what an export needs, the timings, the known limits and the E2 steps.
6. OQ-D3 is resolved, OQ-D6 and OQ-D5 are updated honestly, and the DECISIONS rows exist.
7. No path outside the integrator's list is touched: `git diff --stat main...feat/exports-e1` shows only §4.

## 11. Decisions I need from you now

1. **OK to download and install the 4.7.2 export templates** (1.19 GiB, SHA-512 verified, into `~/Library/Application Support/Godot/export_templates/4.7.2.stable/`)? I will not run it until you say yes.
2. **Approve this `design.md`**, including E-4 (unsigned, placeholder bundle id), E-5 (the exclude list) and E-9 (grouped suite runs, no change to CLAUDE.md).
3. **`export-check.sh`: keep it or docs only?** (default: keep it).
4. **CI:** defer (recommended) or schedule after E2?

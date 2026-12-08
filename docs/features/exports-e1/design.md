# exports-e1: export templates, export presets and a runnable build from a fresh clone

Plan alignment: mvp-plan @ 5efcb7c · serves AC-13 (and prepares AC-12's "release build", E2) · beats none (integrator lane, no player-facing change) · pending: none for this lane (PD-1 final acceptance is unrelated to the build; the `PD-6` art gate for release builds is the owner's call at E2, not here)

_Lane: integrator. Branch `feat/exports-e1`, worktree `../puppy-companion-rpg-exports-e1`. Status: **built and verified (E1 on `main` before art PR #12; E2 on the tree integrated with #12), in QA / PR, not merged.** Checkpoint 1 (eight clarifications, §0) and checkpoint 2 (the plan) were approved by the owner on 2026-12-07; this text was written before the build and is kept as designed, with what changed recorded in `measurements.md` and `docs/lanes/integrator.md`.**_
_Sources read: CLAUDE.md, `mvp-plan.md` (all; row §7 #4, §0, §4 "Builds", §9, §10 AC-13, §7 checkpoints E1 and E2), specs 05 §2, §8.1, §8.6 and 06 §2.2, §2.7, §2.8,
`lanes.md` (§3, §5, §6, §9), `OPEN_QUESTIONS.md` (OQ-D3, OQ-D5, OQ-D6, OQ-D16), `docs/lanes/art.md` (the import step), `.gitignore`, `project.godot`,
`DEV_STATUS.md`, `DECISIONS.md` ids, the runtime file reads in `scripts/`, and the diff of PR #12 (`feat/art-pass-1b`, still open) against `main`._

## 0. Owner decisions at checkpoint 1 (2026-12-07) and where they are applied

| # | Decision | Applied in |
|---|---|---|
| 1 | Download and install the matching **official 4.7.2 templates**. Verify the official SHA-512 before unpacking; **stop on a mismatch.** | E-1, §9 |
| 2 | Unsigned macOS **development** builds, the placeholder bundle id, single-threaded Web and the proposed exclusions are approved. **No publishing, no signing.** | E-2 to E-5 |
| 3 | Keep `export-check.sh`. Run the suite in **bounded directory groups under the existing 120 s alarm**. **No alarm increase.** | E-9, §4, §5 |
| 4 | **Defer CI.** Keep its open question (OQ-D5) recorded; schedule no lane. | §7 |
| 5 | **Verify the packaged runtime files and the successful loading of the dialogue and NPC folders**, not only the filter strings. Report the **measured** JSON behavior, don't assume it is omitted. | E-5, E-8 (PCK probe), §5 |
| 6 | **Confirm keyboard movement and one interaction work in the exported builds.** A non-blank canvas alone is not enough. | E-8, §5, §10 |
| 7 | **E2 stays blocked until art #12 merges.** Its result is a development-build check, not final release approval. | §8 |
| 8 | **Reconcile decision and question ids with the other active lanes.** opening-flow first proposed D-074 onward; **its current plan (re-read 2026-12-07) claimed D-083 to D-087, A-032 to A-035, OQ-D27 onward and OQ-G22 onward when first re-read, and by T11 uses D-083 to D-089, A-032 to A-039 and OQ-D29 to OQ-D39**, so the earlier D-074 notes in this lane were stale and are corrected here. art-pass-1b uses D-069 to D-073 and OQ-D22 to OQ-D26. I keep **D-090 onward, A-040 onward and OQ-D40 onward** (clear of both, with room for opening's open-ended OQ-D27 onward, as world-m2 did), and whoever merges second renumbers (lanes.md §7). | §4, E-10 |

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
| The game reads **non-resource files at runtime**: 13 JSON paths by constant (`data/puppy/*`, `data/player/presets.json`, `data/balance/puppy.json`, `data/scenes.json`, `data/maps/*.json` via the world scenes, `data/encounters/emma_cooper/*.json`) and whole folders by `DirAccess` (`dialogue_db.gd`, `npc_db.gd`). Godot's default "export all resources" does **not** include non-resource files such as `.json` and `.txt`; the Resources tab's include filter is what adds them (Godot docs, "Export filters"). **Not verified here, so I do not assume it:** whether this project's JSON files are omitted, included or imported some other way. **The first export is run without an include filter on purpose, and the packed file list is measured** (PCK probe, E-8 layer 1), then again with the filter, and both results are reported as measured. | `grep FileAccess`/`res://…json` on `main`; Godot docs via context7; the PCK listing in T4 settles it. |
| **PR #12 (art-pass-1b) adds more runtime reads of that kind:** `assets/dogs/sheets.json`, `assets/emotes/emotes.json`, `assets/characters/npcs.json`, `assets/characters/players.json`, `assets/credits/credits.txt` (a `.txt`, so `*.json` alone is not enough), and a changed `data/scenes.json`. It is **open**, so I did not build against it. | `git grep` on the fetched `feat/art-pass-1b`. |
| `scripts/` and `scenes/` reference no `res://tests/`, `res://docs/` or `res://tools/` path. (Re-checked in T6 with a scan test.) | `git grep`. |
| **The suite no longer fits one 120 s alarm.** OQ-D16: after puppy-m2, `main` has 1750 tests and the three directory groups sum to about 124 s (`tests/puppy` 16 s, `tests/encounter` plus `tests/npc` 98 s, the rest 10 s). A single `run_tests.gd` run can exit 142. The owner's answer: bounded directory groups, same alarm (E-9). | OQ-D16 text; I will measure each group in the chain rather than trust it. |
| Fresh worktree import: `--import` ran clean here. | I ran it. |

## 3. Decisions to take (all reversible, all in `docs/DECISIONS.md` as `planned (exports-e1)`)

| # | Decision | Why |
|---|---|---|
| **E-1** | **Install the 4.7.2 templates by hand**, not through the editor GUI: download the `.tpz` and `SHA512-SUMS.txt` from the official `godot-builds` release into a fresh scratch directory, verify the SHA-512, unzip it in that directory, copy the `templates/` contents to `~/Library/Application Support/Godot/export_templates/4.7.2.stable/` (the folder name Godot expects for this build), and delete the download. Nothing enters the repo. | Scriptable, repeatable on the owner's other machine (OQ-D4), no GUI. **Approved (checkpoint 1, item 1), to run only after checkpoint 2.** A hash mismatch, a failed download or an unexpected archive layout stops the lane and I report it; nothing is installed from an unverified archive. The expected hash is read from the release's own `SHA512-SUMS.txt` (fetched over HTTPS from the same `godot-builds` release); if the file is missing or has no entry for the `.tpz`, I stop rather than guess. |
| **E-2** | **Two presets: `macOS` and `Web`.** Both `runnable=true`, release builds by default; the chain exports **debug first** (errors print) and release second. Paths `builds/macos/PuppyCompanionRPG.zip` and `builds/web/index.html`. `builds/` is already ignored. | OQ-D3, mvp-plan §7 row 4. |
| **E-3** | **Web is single-threaded:** `variant/thread_support=false`. Plays on any HTTPS or localhost server with no COOP/COEP headers. Trade-off (Godot docs): more exposed to performance and audio problems. Audio does not exist yet (audio-m1). | OQ-D3 names it; threaded web needs "cross-origin isolated" hosting, which we do not have. |
| **E-4** | **macOS is an unsigned, not-notarized development build**, `codesign/codesign=0`, no team id, no passwords, bundle id `com.example.puppycompanion` (placeholder; the owner picks the real one before any public release), architecture `universal`, format zip. The owner opens it with right-click → Open, or `xattr -dr com.apple.quarantine`, on another Mac. **Nothing is published or signed** (checkpoint 1, item 2), and every build, file name and doc line says "development build". | The owner has no Apple developer credentials in play; credentials must not enter the repo. Signing and notarization are release tasks, not E1. |
| **E-5** | **Export filters:** mode all resources; `include_filter` = the file extensions the game reads at runtime (`*.json, *.txt`, finalized from T4's measurement and a scan of `data/` and `assets/`); `exclude_filter` = `tests/*, docs/*, tools/*, builds/*, *.md, HANDOFF.md, REMINDERS.md` (so the shipped PCK carries no tests, fixtures or docs). | Smaller, and fewer ways to leak local notes. A **config test** pins it (see E-6). |
| **E-6** | **A test guards the presets** (`tests/core/test_export_presets.gd`, integrator-owned path). It parses `export_presets.cfg` and asserts: both presets exist and are named as documented; `variant/thread_support` is false; every non-resource extension that appears under `data/` and `assets/` and is read at runtime is covered by `include_filter` (it scans for `.json`, `.txt`, `.csv`, `.cfg`, `.md`... and fails with a message naming the file, so a new lane that adds a data file type breaks the test, not the build); the exclude filter covers `tests/`, `docs/`, `tools/`; no credential-looking key holds a value (`codesign/*password*`, `apple_team_id`, `api_key*`, `identity`, etc. are empty). | AC-13 and the QA rule: "broken import or build paths" are blockers, and new logic without tests is a blocker. This makes E2 a one-liner instead of a rediscovery. |
| **E-7** | **The chain is run from a clone of the committed branch** (`git clone --branch feat/exports-e1 <worktree path> <scratch>/clone`), in the session scratchpad (not `/tmp`), so it uses only tracked content. After the PR merges, the E2 repeat clones `origin/main`. | The presets are not on `main` until the PR merges, so cloning the remote `main` now would not contain them. |
| **E-8** | **How "the build works" is checked (E1), three layers, each recorded as passed, failed or unverified:** (1) **Packaged files (PCK probe, checkpoint 1 item 5).** Run the editor binary against the exported pack from an empty directory (`Godot --headless --main-pack <pck> -s <probe.gd>`, so `res://` is exactly what was packaged), with a probe script that is **not shipped** (it lives next to `export-check.sh`). It (a) lists every file in the pack and diffs it against the source files the game reads (the 13 JSON paths, the `data/` folders, later #12's `.json` and `.txt`), (b) runs the real loaders on the packaged data: `ContentDB.load_default()`, `DialogueDB.load_default()` (the **folder** `data/dialogue/`), `NpcDB.load_default()` (the **folder** `data/npcs/`), `EncounterDB`, `NeedsData`, `BehaviorData`, the scene registry and both world maps, and (c) requires `get_errors()` empty and the **same counts as the same probe run from the source tree** (dialogue ids, NPC ids, scene ids). This reports what the packager actually did to JSON with and without the include filter. (2) **Exported binary boot.** macOS: the exported app's binary, `--headless --quit-after 300`, exit 0 and zero `ERROR` / `SCRIPT ERROR` lines. Web: served from `builds/web` with `python3 -m http.server` on localhost and loaded in the Playwright browser, with zero console errors. (3) **Play check in each exported build (checkpoint 1 item 6):** with F3's debug overlay on (it shows the player's cell), press a movement key and see the cell change in the screenshot, walk to an interactable and press E and see the dialogue box open and advance. Web: Playwright key presses plus screenshots. macOS: the cmux-cua computer-use tools on the exported `.app` (keys sent without stealing focus) plus screenshots; if they are not permitted or fail, I report it as **unverified** and ask you for a one-minute manual check instead of calling it passed. A blank-canvas screenshot never counts. | A non-blank frame proves almost nothing: a build can draw and still have empty data or dead input. The probe verifies the packaged data with the real loaders, and the play check proves input reaches the exported game. I did not assume the editor binary honors `--main-pack` this way; T3 verifies it before relying on it (fallback: a throwaway `.pck`-loading scene in scratch). |
| **E-9** | **The suite is run in bounded directory groups, each under the existing 120 s alarm** (checkpoint 1, item 3; **no alarm increase, no CLAUDE.md change**). Groups, one process each: `tests/puppy`; `tests/encounter`; `tests/npc`; and one more group per remaining `tests/<dir>/` that exists on the branch (`core`, `art`, `dialogue`, `world`, ...), merged into a "rest" group only while the rest stays well under the alarm. `export-check.sh` **enumerates `tests/*/` and fails if any directory is in no group**, so a new lane's test folder cannot be skipped silently. Each group prints `N passed, 0 failed` and its seconds; the chain sums them. `tests/encounter` is the large one (OQ-D16: `encounter` plus `npc` took about 98 s together), so it runs alone; **if any single group alarms (exit 142), that is a failure, not a pass**: I split that group further (by file filter) and record it. | The owner's rule, and OQ-D16 ("a timeout is not a pass"). Splitting beats raising the limit because the limit is a hang guard (CLAUDE.md). |
| **E-10** | **Ids claimed on this branch:** decisions **D-090 onward**, assumptions **A-040 onward**, questions **OQ-D40 onward** (see §0 item 8), `planned (exports-e1)`. | Collision avoidance with opening-flow (D-083 to D-089, A-032 to A-039, OQ-D29 to OQ-D39, re-read 2026-12-07 at T11) and art-pass-1b (D-069 to D-073, OQ-D22 to OQ-D26). |

## 4. Deliverables (integrator-owned paths only)

| Path | What |
|---|---|
| `export_presets.cfg` | The two presets (new, the lanes.md §3 integrator row already names it). |
| `tests/core/test_export_presets.gd` (+ `.uid`) | E-6. |
| `docs/workflow/exports.md` | How to install the templates, export, run and check; the filter rules; "what an export needs" (the list for any lane adding a data file type); timings table; known limits (unsigned macOS, single-threaded web). |
| `docs/workflow/export-check.sh` (+ executable bit), `docs/workflow/export_probe.gd` (+ `.uid`) | **Kept (checkpoint 1, item 3).** The scripted part of the chain: clone, import, bounded-group suite (E-9, with the unassigned-directory check), boot smoke, export both presets, the PCK probe (E-8 layer 1) and the exported-binary boot (layer 2), printing step times. The interactive play check (E-8 layer 3) stays manual or tool-driven and is not in the script. It stops at the first failure, never touches credentials, and leaves no Godot process running. `docs/workflow/` is the integrator's path; the probe never ships (excluded by E-5). |
| `docs/workflow/lanes.md` §9 | Two rows: Export and Run-the-build commands (the integrator's file). |
| `README.md` | A short "Build" paragraph pointing to `exports.md`. |
| `docs/DECISIONS.md` | E-1 to E-10 as **D-090 onward** (E-10), `planned (exports-e1)`, flipped to `active` at merge; any assumption as A-040 onward. |
| `docs/OPEN_QUESTIONS.md` | OQ-D3 to Resolved (presets and a measured export), OQ-D6 updated with the export evidence ("still open: CI, E2 after art"), OQ-D5 kept open with a pointer to §7 (deferred by the owner, no lane), a new **OQ-D40** (real bundle id, signing and notarization for any public release). |
| `docs/DEV_STATUS.md` | The exports-e1 row and the E1 line; the build timings. Updated before `/ship`. |
| `docs/lanes/integrator.md` (new) | Lane notes: what E2 needs, the CLAUDE.md lines I suggest the planning chat apply (an Export row in the Commands table; the grouped-suite note), and a "contract changes: none". |
| `docs/features/exports-e1/` | `design.md`, `progress.md`, `state.json`, `measurements.md` (raw timings, hashes, sizes and probe output, written task by task and summarized into `exports.md`), `handoff.md`, `qa.md`. |

**Contract changes: none.** No `scripts/core/`, `project.godot` or lane-path edit. If an export needs a game-side fix (a file the build cannot find, a path
that fails in a PCK), I **stop and report it** rather than patch another lane's code (CLAUDE.md "Stop and ask").

## 5. The chain and what gets timed

Each step is timed with `date +%s` around it; results go into `exports.md` and `DEV_STATUS.md`.

| Step | Command (inside the fresh clone). Every Godot run is wrapped in `perl -e 'alarm 120; exec @ARGV'`. If an export needs longer than 120 s I record that and ask before raising it for that one step. | Expect |
|---|---|---|
| 1 clone | `git clone --branch feat/exports-e1 <worktree> <scratch>/clone` | no `.godot/` |
| 2 import | `Godot --headless --path . --import` | exit 0, 2 to 3 s (art.md) |
| 3 suite | one run per bounded group (E-9), each under the same 120 s alarm | each `N passed, 0 failed`, exit 0; no unassigned test directory; counts summed and recorded |
| 4 boot smoke | `Godot --headless --path . --quit-after 300` | exit 0, zero `ERROR` |
| 5 export | `Godot --headless --path . --export-debug "macOS" builds/macos/...` then `--export-release`, same for `"Web"`; first without, then with the include filter (E-5) | exit 0, files exist, sizes recorded, measured pack contents for both filter settings |
| 6 packaged files | the PCK probe (E-8 layer 1) against each exported pack | pack list equals the files the game reads; dialogue and NPC folders load with empty `get_errors()` and the same counts as from source |
| 7 run the build | E-8 layers 2 and 3, macOS and Web | boots with no error lines; a movement key changes the player's cell; E opens and advances a dialogue |

One-time, outside the chain: the template download and install (E-1), timed once, with the SHA-512 result (expected value, actual value, match or stop).

## 6. Credentials and secrets

- Nothing signed, so no keys, identities, passwords or API tokens exist to commit. The macOS preset holds an empty `codesign/identity`, empty
  team id and empty notarization fields. Godot keeps preset passwords in `.godot/export_credentials.cfg`, which is gitignored.
- `export_credentials.cfg`, `builds/` and the downloaded `.tpz` are never staged. The `.githooks/pre-commit` gitleaks scan stays on, and I never use
  `--no-verify`. If the hook fires I stop and tell you.
- E-6's test fails if a credential-like key holds a value, so a future edit that pastes one in is caught before a commit.

## 7. CI proposal (OQ-D5): **deferred by the owner (checkpoint 1, item 4); not built, no lane scheduled**

OQ-D5 stays open in `OPEN_QUESTIONS.md` with a pointer to this section. The proposal is kept here so a later planning chat can pick it up:

- **Shape:** one GitHub Actions workflow on pull requests and pushes to `main`: check out, download the Godot 4.7.2 Linux editor binary (and, only for
  the export job, the templates, cached), run the import, the grouped suite, the boot smoke, and a web export plus a headless boot check of the exported
  files. macOS export stays a local or on-demand job.
- **Why a Linux runner:** cheaper and faster than macOS minutes on a private repo. The cost multiplier and free-minute allowance for private repos are
  **unverified** (I did not look them up); check before accepting.
- **Open issues I would settle first:** the suite is about 124 s grouped (OQ-D16) and must be split across parallel jobs; the OQ-D6 camera-service hang
  was macOS-specific, so Linux CI should not hit it, but that is unproven; the Godot binary and template downloads must be pinned by SHA-512.
- **Decision (owner, 2026-12-07):** defer. `export-check.sh` (§4) is written so a CI job could call it, but that is a side effect, not a commitment.

## 8. Follow-up task: E2 (planned here; **blocked until art #12 merges**, checkpoint 1 item 7)

E2 is the same chain, from a clone of `origin/main`, with real art, plus these extra checks. It is **a task in `progress.md` marked blocked until #12
merges**, and I run it in this chat if the lane is still open then; otherwise it becomes a short lane (`exports-e2`) for a later chat. I do not start it
earlier, and I do not build against the open branch. **Its result is a development-build check, not final release approval** (the placeholder-art rule below
still needs the owner).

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
| Export succeeds but the build misses JSON or text files | E-5 and E-6 (include filter, a test) and the PCK probe's file list (E-8 layer 1) fail loudly, with the file named. |
| `DirAccess` folder listings behave differently inside a PCK (dialogue and NPC folders) | The PCK probe runs the real folder loaders on the packaged data and compares ids and counts to the source tree; the exported-binary boot exercises them again. If either fails it is a game-side issue: stop and report (not mine to patch). |
| The editor binary does not honor `--main-pack` the way E-8 assumes | T3 checks this first with a trivial probe; fallback is a throwaway scene in scratch that loads the pack with `ProjectSettings.load_resource_pack`. |
| The macOS play check (computer-use keys) is not permitted or fails | Reported as unverified, with a request for a one-minute manual check from the owner; never reported as passed. |
| The exported macOS app is blocked by Gatekeeper on another machine | Documented workaround in `exports.md` (E-4); local runs from the terminal are unaffected. |
| The web build is slow or stutters (single-threaded) | Recorded, not fixed here. It is the OQ-D3 trade-off. |
| `--write-movie` or `--quit-after` is unsupported in an export template | Detected in T8; I report it as unverified and use the fallbacks in E-8. |
| A suite group hits the alarm | E-9: that is a failure; split the group further, never raise the alarm. |

## 10. Acceptance (for the PR)

1. A fresh clone of the branch goes through all seven steps in §5 with exit 0 and the expected output, with times and sizes recorded.
2. `export_presets.cfg` has the two presets; `git status` after the chain is clean (no `builds/`, no credentials, no generated files tracked).
3. `tests/core/test_export_presets.gd` passes and fails when I deliberately remove `*.json` from the include filter (shown once).
4. The exported macOS build and the web build each boot with no error lines, **a movement key changes the player's cell and E opens a dialogue in each** (or the macOS result is reported unverified, with the reason). The PCK probe's measured JSON behavior (omitted or included, with and without the filter) and the dialogue/NPC folder loads are in `exports.md`.
5. `exports.md` lists what an export needs, the timings, the known limits and the E2 steps.
6. OQ-D3 is resolved, OQ-D6 and OQ-D5 are updated honestly, and the DECISIONS rows exist.
7. No path outside the integrator's list is touched: `git diff --stat main...feat/exports-e1` shows only §4.

## 11. Questions

None open. The four questions from the first draft were answered at checkpoint 1 (§0 items 1 to 4). The template download is approved but **waits for checkpoint 2** (the plan), and nothing is installed or implemented before it.

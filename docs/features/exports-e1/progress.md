# Progress: exports-e1

_Plan generated 2026-12-07 from design.md (checkpoint 1 approved, §0) · 12 tasks (11 build, 1 blocked) · supervised build, milestone mode_

Plan alignment: mvp-plan @ 5efcb7c · serves AC-13 · beats none · pending: none

## Task list
- [x] T1 — Install the official 4.7.2 export templates (SHA-512 verified)
- [x] T2 — `export_presets.cfg`: macOS and Web presets, no include filter yet, and trial exports
- [x] T3 — PCK probe script, and proof that `--main-pack` works with the editor binary
- [x] T4 — Measure what the packer does to JSON and text, without the include filter
- [x] T5 — Set the include filter from the measurement, re-export, re-probe
- [x] T6 — `tests/core/test_export_presets.gd` (preset guard, runtime-file coverage, no credentials)
- [x] T7 — `docs/workflow/export-check.sh`: the scripted chain with bounded suite groups
- [x] T8 — Play check in the exported builds: boot, keyboard movement, one interaction (macOS and Web)
- [x] T9 — The timed fresh-clone chain, end to end
- [x] T10 — `docs/workflow/exports.md`, `lanes.md` §9, `README.md`, `docs/lanes/integrator.md`
- [x] T11 — Sync docs: DECISIONS (D-090+), OPEN_QUESTIONS (OQ-D3, D5, D6, D40), DEV_STATUS
- [x] T12 — E2: the same chain with real art (art PR #12 merged 2026-12-07; ran on the integrated tree)

Legend: `[ ]` todo · `[>]` in progress · `[x]` done (short sha) · `[!]` blocked

## Rules for every task (from CLAUDE.md and design.md)

- **Paths:** only the integrator paths in design §4. If a task needs a game-side change (a script, scene, data file, `project.godot`, `assets/`), **stop and report**; don't patch it.
- **Per-task commit:** one commit once verified, `git add` of named paths only (never `-A`; `builds/`, `.godot/`, scratch and credentials are never staged), message ends with the attribution line. The gitleaks hook runs; if it fires, stop. Never `--no-verify`.
- **Suite before every commit:** the grouped runs of E-9, each under `perl -e 'alarm 120; exec @ARGV'` (exit 142 is a failure). Until T7 exists the groups are run by hand: `tests/puppy`, `tests/encounter`, `tests/npc`, and every other `tests/<dir>/` together or alone, whichever stays under the alarm. **Approved at checkpoint 2 (2026-12-07):** a documentation-only commit (docs and `progress.md`) runs the `tests/core` group only, **provided nothing that the suite tests has changed since the last full green run** (any change to `export_presets.cfg`, `tests/`, `scripts/`, `data/`, `scenes/` or `assets/` since then forces a full grouped run). Full grouped runs happen at T2, T5, T6, T7, T9, before QA and before `/ship`. The 120 s alarm stays.
- **Owner's other checkpoint-2 rulings (2026-12-07):** (a) the PCK probe must be **proven unable to fall back to source files** (T3); the exported builds themselves are the primary check (T8, T9) and the editor-based probe only supplements them. (b) If #12 is still unmerged after T11, I **may run QA and open an E1-only PR**, with E2 clearly marked pending and **no claim that art/export integration passed**; E2 then continues after #12 merges through the normal branch workflow. (c) Build, verify, QA and open the PR with no further planning checkpoint. **Do not merge.** (d) Ids: D-090 onward, A-040 onward, **OQ-D40 onward** (moved from OQ-D30 to stay clear of opening-flow's open-ended OQ-D27 onward); opening's current plan is D-083 to D-087, A-032 to A-035.
- **Boot smoke** (`--quit-after 300`) after any task that changes the presets or the filter (T2, T5), and in T9.
- **Evidence file:** raw timings, sizes, hashes and probe output go into `docs/features/exports-e1/measurements.md` (created in T1, appended per task); T10 summarizes it into `exports.md`. Nothing outside the repo is cited without its command.
- **No Godot process is left running** after any task (`pgrep -fl Godot` shows none belonging to this lane).
- **Scratch:** downloads, clones, extracted archives and exports live under the session scratchpad, each in its own new empty directory. Scripts I write live in a different directory. Python that reads downloaded data runs with `-I`.
- **Blockers that stop the lane and ask:** a hash mismatch, a missing `SHA512-SUMS.txt` entry, an export that fails for a game-side reason, tests red after 2 fix attempts, a path outside the integrator list.

## Tasks

### T1 — Install the official 4.7.2 export templates (SHA-512 verified)
- **Goal:** the templates for Godot `4.7.2.stable` are installed from the official release with a verified hash, and nothing from the download is left behind. (Design E-1, §0 item 1.)
- **Depends on:** checkpoint 2 approval (the owner's download OK is on record, but no installation happens before the plan is approved).
- **Files (expected):** `docs/features/exports-e1/measurements.md` (new). Outside the repo: `~/Library/Application Support/Godot/export_templates/4.7.2.stable/`.
- **Acceptance:**
  - WHEN the `.tpz` and `SHA512-SUMS.txt` are downloaded over HTTPS from `github.com/godotengine/godot-builds/releases/download/4.7.2-stable/` into a new empty scratch directory, the system SHALL compute the SHA-512 of the `.tpz`, compare it to the entry for `Godot_v4.7.2-stable_export_templates.tpz` in `SHA512-SUMS.txt`, and record expected value, actual value, byte size and the match result.
  - IF the entry is missing, the sizes differ from 1,281,349,702 bytes unexpectedly, or the hashes differ, the system SHALL stop, install nothing and report it.
  - WHEN the hash matches, the system SHALL unpack in the scratch directory (no `-d` into the support folder), check the layout (a `templates/` folder holding `version.txt` and the macOS and Web template files), copy it to `~/Library/Application Support/Godot/export_templates/4.7.2.stable/`, and confirm `version.txt` reads `4.7.2.stable`.
  - WHEN the install is done, the scratch download and extraction SHALL be deleted, the repo SHALL contain no `.tpz` and no templates, and the download and install durations SHALL be recorded.
  - A throwaway check that Godot sees the templates (an export attempt is T2; here, the folder contents and `version.txt`) SHALL be recorded.
- **Tests:** none, an environment step. The evidence is the recorded hash comparison and the folder listing.
- **Status:** done 2026-12-07 (commit below in the log). Hash matched, templates installed, evidence in `measurements.md`. **One criterion not met:** the scratch download and extraction were **not deleted**, because the `rm -rf` was denied by the permission system (the owner can remove them; they are outside the repo). Recorded in `measurements.md`.

### T2 — `export_presets.cfg`: macOS and Web presets, no include filter yet, and trial exports
- **Goal:** both presets exist, are unsigned development presets, and produce exports from the worktree. (E-2, E-3, E-4.)
- **Depends on:** T1
- **Files (expected):** `export_presets.cfg` (new), `docs/features/exports-e1/measurements.md`.
- **Acceptance:**
  - WHEN `export_presets.cfg` is read, the system SHALL show exactly two presets named `macOS` and `Web`, in that order, with `runnable=true`, the export paths `builds/macos/PuppyCompanionRPG-dev.zip` and `builds/web/index.html`, and a path relative to the project.
  - The `macOS` preset SHALL have `codesign/codesign=0`, empty identity, empty team id, empty notarization and password fields, bundle id `com.example.puppycompanion`, architecture `universal`, zip format, and no signing or notarization step enabled.
  - The `Web` preset SHALL have `variant/thread_support=false` and no extension or progressive-web-app option that needs hosting headers.
  - Both presets SHALL set `export_filter` to all resources, an **empty** `include_filter` (deliberately, for T4), and `exclude_filter` covering `tests/*, docs/*, tools/*, builds/*, *.md, HANDOFF.md, REMINDERS.md` (a Godot-valid glob list, confirmed by the exported file list in T4).
  - WHEN `Godot --headless --path . --export-debug "macOS" <path>` and `--export-debug "Web" <path>` are run (each under the 120 s alarm; if an export needs longer, record it and ask), the system SHALL exit 0 and produce the expected files; sizes and durations SHALL be recorded.
  - WHEN `git status` is run after the exports, `builds/`, `.godot/` and any generated credentials file SHALL be untracked and ignored, and `export_presets.cfg` SHALL be the only new tracked file from this task (plus `measurements.md`).
  - The boot smoke SHALL still exit 0 with zero `ERROR` lines.
- **Tests:** the preset guard test is T6; here the check is the trial exports and `git status`. The exact option key names for 4.7.2 are verified against what Godot itself writes or accepts (a failed or ignored key is recorded); no key is invented.
- **Status:** done 2026-12-07 (commit below in the log). Presets and all four trial exports pass; evidence in `measurements.md`. **Two additions outside the original file list, both recorded there:** (1) the macOS arm64/universal export needs `textures/vram_compression/import_etc2_astc=true` in `project.godot`, a one-line **contract change the owner approved** when asked (the lane could not otherwise export for this Apple Silicon Mac); (2) `builds/.gdignore` plus `.gitignore` (`builds/*`, `!builds/.gdignore`) so exports inside the project folder are not imported. Full grouped suite 1750 passed, boot smoke clean.

### T3 — PCK probe script, and proof that `--main-pack` works with the editor binary
- **Goal:** a reusable probe that checks the contents of an exported pack with the real loaders. (E-8 layer 1, §0 item 5.)
- **Depends on:** T2
- **Files (expected):** `docs/workflow/export_probe.gd` and its `.uid`, `docs/features/exports-e1/measurements.md`.
- **Acceptance:**
  - WHEN the editor binary is run from an empty scratch directory as `Godot --headless --main-pack <pck> -s <probe>`, the system SHALL resolve `res://` against the pack only; a trivial first probe SHALL prove it by listing a file that exists only in the pack and failing to see one that exists only in the source tree. IF the editor binary does not honor `--main-pack` that way, the system SHALL record that and switch to the fallback in design §9 (a throwaway scene in scratch that calls `ProjectSettings.load_resource_pack`), with the reason recorded.
  - The probe SHALL print one line per packed file under `res://data/` and `res://assets/` (path and byte size) plus a count by extension.
  - The probe SHALL run `ContentDB.load_default()`, `DialogueDB.load_default()` (the folder `data/dialogue/`), `NpcDB.load_default()` (the folder `data/npcs/`), `EncounterDB`, `NeedsData`, `BehaviorData`, `SceneRouter.load_registry()` and the two world maps, and print for each: loaded id counts and `get_errors()` (empty or the list).
  - WHEN run from the **source tree** (`--path .`), the probe SHALL print the same counts, so the two outputs can be diffed; the diff command SHALL be recorded.
  - The probe SHALL exit non-zero if any loader reports errors or if the requested count check fails, and zero otherwise; it SHALL never write inside the project.
  - **No source fallback (owner ruling).** The probe SHALL be proven unable to read source files: (1) it runs from an empty scratch directory with no `project.godot` and no path to the repo, and its first action SHALL assert that a marker file which exists only in the source tree (for example `res://docs/features/exports-e1/design.md`, excluded from the pack) is **absent**, and that `ProjectSettings.globalize_path("res://")` does not point into the repo; (2) a negative demonstration SHALL be recorded: with one data file deleted from a copy of the pack's source (a deliberately broken export), the probe reports that file missing even though the file still exists in the repo; (3) the probe SHALL print the resolved root and the pack path it loaded, and fail if the pack path does not exist.
  - The probe SHALL reference loaders by `preload` of their paths (no `class_name`, D-017) and touch no file outside `res://` and stdout.
- **Tests:** none under `tests/` (a tooling script, run as part of T4, T5, T7, T9); its own correctness is shown by the source-tree run, by one run against a pack with a deliberately missing `data/dialogue/` file (the loader error appears and the exit is non-zero), and by the `--main-pack` proof.
- **Status:** done 2026-12-07 (commit below in the log). `--main-pack` works with the editor binary; the no-source-fallback proof and the negative demonstration are in `measurements.md` (the broken pack lacked `data/npcs/emma.json` rather than a dialogue file, which fails the same loader check harder: zero NPC ids). Two probe bugs found and fixed on the way (compile-time autoload reference; false `PROBE OK` after a script error).

### T4 — Measure what the packer does to JSON and text, without the include filter
- **Goal:** report the actual packaged contents instead of assuming them. (§0 item 5, design §2 row 4.)
- **Depends on:** T3
- **Files (expected):** `docs/features/exports-e1/measurements.md`.
- **Acceptance:**
  - WHEN both presets are exported with the empty include filter, the system SHALL run the probe on each pack and record, per file the game reads (the 13 JSON paths, the `data/` folders, both world maps), whether it is **present, absent or altered** (for example remapped or converted), with the probe's output attached.
  - The record SHALL say which source files are absent from each pack and which loaders failed (counts and `get_errors()` text), and SHALL state the result as measured, in one sentence per preset.
  - The record SHALL include the packed totals (file count, bytes) for each preset, and SHALL confirm that nothing under `tests/`, `docs/` or `tools/` is in either pack.
- **Tests:** none, a measurement. The probe from T3 is the instrument; the output is the evidence.
- **Status:** done 2026-12-07 (commit below in the log). **Measured, not assumed:** with no include filter both packs contain all 22 `.json` files unchanged and the dialogue/NPC folder loaders succeed on them; `.txt` (and `.cfg`, `.dat`) are absent without a pattern. Table in `measurements.md`.

### T5 — Set the include filter from the measurement, re-export, re-probe
- **Goal:** the shipped packs contain every file the game reads, as measured. (E-5.)
- **Depends on:** T4
- **Files (expected):** `export_presets.cfg`, `docs/features/exports-e1/measurements.md`.
- **Acceptance:**
  - WHEN T4 shows runtime files missing, the system SHALL set `include_filter` on both presets to the smallest glob list that covers them (the design expects `*.json, *.txt`; the measurement decides, and a measured "nothing missing" result SHALL leave the filter minimal but still listing both extensions, with the reason recorded, because #12 adds `.json` and `.txt` files that are read at runtime).
  - WHEN both presets are re-exported, the probe SHALL report every file the game reads as present, each loader with empty `get_errors()`, and dialogue and NPC folder counts equal to the source-tree run.
  - The pack size change from T4 SHALL be recorded.
  - The suite groups and the boot smoke SHALL pass unchanged.
- **Tests:** covered by T6 (the filter guard) and the probe runs here.
- **Status:** done 2026-12-07 (commit below in the log). Filter `*.json, *.txt` on both presets; packs unchanged in size today (the filter is for `credits.txt` from #12 and as a guard); both packs probe clean; boot smoke clean; suite 1750 passed.

### T6 — `tests/core/test_export_presets.gd` (preset guard, runtime-file coverage, no credentials)
- **Goal:** a broken preset, an uncovered data file type, or a pasted credential fails a test before it fails a build. (E-6.)
- **Depends on:** T5
- **Files (expected):** `tests/core/test_export_presets.gd` and its `.uid`.
- **Acceptance:**
  - WHEN the test parses `export_presets.cfg` (with `ConfigFile`), it SHALL assert: exactly the presets `macOS` and `Web` exist; `Web` has `variant/thread_support` false; both have the documented export paths under `builds/`; `exclude_filter` covers `tests/`, `docs/` and `tools/`.
  - WHEN `res://data/` and `res://assets/` are scanned, every file whose extension is not a Godot resource (not `png`, `tscn`, `tres`, `gd`, `ttf`, `import`, `uid`, `svg`, and so on, an explicit allow-list) SHALL be matched by a pattern in `include_filter` of both presets; otherwise the test SHALL fail naming the file and the missing pattern.
  - WHEN every `res://` path constant in `scripts/` is read, none SHALL point into `tests/`, `docs/` or `tools/`.
  - WHEN credential-like keys in `export_presets.cfg` are checked (`codesign/identity`, `codesign/apple_team_id`, any key containing `password`, `secret`, `token`, `api_key`, `private_key`, `notarization/*`), each SHALL be empty, false or zero, and the failure message SHALL name the key without printing its value.
  - WHEN `include_filter` is temporarily emptied (shown once, then reverted, never committed), the test SHALL fail with the file name in the message; the demonstration SHALL be recorded.
  - The test SHALL use a fresh `ConfigFile` and restore nothing in `GameState` (it touches none). Each of its checks SHALL be a named `test_*` method with strict `assert_eq`.
- **Tests:** this task is the tests. They run in the `tests/core` group and the grouped suite stays green.
- **Status:** done 2026-12-07 (commit below in the log). 11 tests; both failure demonstrations (emptied include filter, a pasted team id) shown and reverted; suite 1761 passed.

### T7 — `docs/workflow/export-check.sh`: the scripted chain with bounded suite groups
- **Goal:** the whole scripted part of the chain runs from one command and prints step times. (§0 item 3, E-9.)
- **Depends on:** T6
- **Files (expected):** `docs/workflow/export-check.sh` (executable), `docs/features/exports-e1/measurements.md`.
- **Acceptance:**
  - WHEN the script is run with a repo path or branch and a scratch directory, it SHALL clone, run the import, run the suite as bounded groups (`tests/puppy`, `tests/encounter`, `tests/npc`, then each remaining `tests/<dir>/` or a rest group that stays well under 120 s), run the boot smoke, export both presets, run the probe on both packs, and run the exported macOS binary's headless boot, printing each step's seconds and result.
  - WHEN a `tests/<dir>/` exists that is in no group, the script SHALL fail before running anything, naming the directory (shown with a temporary empty directory containing a `test_x.gd` in the scratch clone only).
  - WHEN any Godot run exits 142 (the alarm), the script SHALL report a failure, not a pass.
  - The script SHALL stop at the first failure, SHALL print a one-line summary (`PASS` or `FAIL <step>`), SHALL use `perl -e 'alarm 120; exec @ARGV'` for every Godot run, and SHALL leave no Godot process running (a trap kills only processes it started).
  - The script SHALL never read, write or print any credentials file, SHALL write only inside the given scratch directory, and SHALL not stage or commit anything.
  - `bash -n` SHALL pass, and the script SHALL be run end to end once here against the current branch, with the result recorded (the timed run for the record is T9).
- **Tests:** none under `tests/` (a shell script); verified by the end-to-end run, the unassigned-directory failure demonstration and the alarm-as-failure check (by running a group with a deliberately low alarm in scratch, shown once).
- **Status:** done 2026-12-07 (commit below in the log). End-to-end PASS in 153 s from a fresh clone (1761 passed in 4 groups, both packs probed, exported macOS app boots). The three demonstrations (unassigned directory, alarm as failure, alarm above 120 refused) are in `measurements.md`.

### T8 — Play check in the exported builds: boot, keyboard movement, one interaction (macOS and Web)
- **Goal:** the exported builds respond to input; a non-blank canvas is not accepted as evidence. (E-8 layers 2 and 3, §0 item 6.)
- **Depends on:** T5 (needs packs with the filter); T7 helps but is not required.
- **Files (expected):** `docs/features/exports-e1/measurements.md` (plus screenshots in scratch, cited by path, not committed).
- **Acceptance:**
  - WHEN the exported macOS app binary is run with `--headless --quit-after 300`, the system SHALL exit 0 with zero `ERROR` or `SCRIPT ERROR` lines; the same SHALL be shown for the release export.
  - WHEN the Web export is served from `builds/web` with `python3 -m http.server` on localhost and loaded in the Playwright browser, the console SHALL show zero errors, and the server SHALL be stopped afterward.
  - WHEN, in each exported build, F3 turns the debug overlay on and a movement key is pressed, a screenshot before and after SHALL show the player's cell changed (the overlay text read, not the picture compared by eye alone).
  - WHEN the player is walked to a world interactable and E is pressed, the screenshot SHALL show the dialogue box open and a further key press SHALL advance or close it; which interactable, the key sequence and the cell values SHALL be recorded.
  - IF the macOS key-driving tools are not permitted or fail, the system SHALL record macOS layer 3 as **unverified** with the reason and ask the owner for a one-minute manual check; it SHALL NOT report it passed.
  - WHEN the checks are done, no Godot or Python server process from this task SHALL remain running.
- **Tests:** none, an interactive check; screenshots stay in scratch, and the recorded cells and dialogue text are the evidence.
- **Status:** done with one item **unverified** (2026-12-07, commit below in the log). **Web: passed** with a real browser keyboard (movement, E, Enter, overlay readings, 0 console errors). **macOS: the scripted play check passed in the exported release and debug binaries** (real key events through a scratch harness build, route and dialogue text identical to the source tree), but **OS-level keystrokes into the macOS GUI window are unverified**: the computer-use daemon has no Accessibility or Screen Recording permission, and I did not raise prompts. Owner's one-minute manual check requested in the PR. Added `export_play_probe.gd`, `export_play_build.py` and a play-check step in `export-check.sh` (outside the original file list, same integrator path).

### T9 — The timed fresh-clone chain, end to end
- **Goal:** the AC-13 evidence: clone, import, suite, boot smoke, export, run, with times and sizes, from a clone of the committed branch. (E-7, §5.)
- **Depends on:** T7, T8
- **Files (expected):** `docs/features/exports-e1/measurements.md`.
- **Acceptance:**
  - WHEN `export-check.sh` is run against the committed `feat/exports-e1` into a new scratch directory, the system SHALL report `PASS` and the seconds for clone, import, each suite group (with passed counts summed and equal to the full suite's total), boot smoke, each export, each probe, and the exported-binary boot.
  - The summed suite count SHALL be compared with the count on the worktree and any difference explained.
  - WHEN the chain finishes, `git status` in the worktree SHALL be clean (no stray `.uid`, no `builds/`), and the pack sizes and export durations SHALL be recorded.
  - The result SHALL be labelled a **development-build** check.
- **Tests:** none, an end-to-end verification.
- **Status:** done 2026-12-07 (commit below in the log). `PASS` in 173 s from a fresh clone of the committed branch: 1761 passed (equal to the worktree), boot smoke clean, both presets exported, both packs probed, exported macOS app boots, scripted play check passes. Development-build check. Worktree clean afterward.

### T10 — `docs/workflow/exports.md`, `lanes.md` §9, `README.md`, `docs/lanes/integrator.md`
- **Goal:** anyone (and the E2 repeat) can install, export and check a build from the docs. (§4.)
- **Depends on:** T9
- **Files (expected):** `docs/workflow/exports.md` (new), `docs/workflow/lanes.md` (§9 only), `README.md` (a Build paragraph), `docs/lanes/integrator.md` (new).
- **Acceptance:**
  - `exports.md` SHALL contain: the template install steps and the SHA-512 check; the export and run commands for both presets; the filter rules and **what an export needs** (every runtime-read file type must be in `include_filter`, with the T4 measured behavior, one sentence); the step timings and sizes from T9; the known limits (unsigned macOS, single-threaded web, placeholder bundle id, development builds only); how to open the unsigned app on another Mac; and the E2 steps.
  - `lanes.md` §9 SHALL gain an Export row and a Run-the-build row; no other section SHALL change.
  - `README.md` SHALL gain a short Build paragraph that points to `exports.md`.
  - `docs/lanes/integrator.md` SHALL list: contract changes (none), the E2 prerequisites, and the exact lines I suggest the planning chat consider for `CLAUDE.md` (an Export row in the Commands table), marked as a suggestion, since this lane does not edit `CLAUDE.md`.
  - Every command and number in the docs SHALL appear in `measurements.md` or be marked unverified.
- **Tests:** none, docs; a link check by `grep` that every `docs/…` path cited exists.
- **Status:** done 2026-12-07 (commit below in the log). `exports.md`, `lanes.md` §9 (two rows only), a README Build paragraph and `docs/lanes/integrator.md` written; link check found no missing path; `tests/core` 181 passed. CLAUDE.md untouched (suggestions are in `integrator.md`).

### T11 — Sync docs: DECISIONS (D-090+), OPEN_QUESTIONS (OQ-D3, D5, D6, D40), DEV_STATUS
- **Goal:** the four sync docs reflect the milestone before `/ship`. (CLAUDE.md "Sync docs", §0 item 8.)
- **Depends on:** T10
- **Files (expected):** `docs/DECISIONS.md`, `docs/OPEN_QUESTIONS.md`, `docs/DEV_STATUS.md`. (`GAME_DESIGN.md` is untouched: no gameplay change.)
- **Acceptance:**
  - `DECISIONS.md` SHALL gain rows **D-090 onward** for E-1 to E-9 (and A-040 onward for any assumption), status `planned (exports-e1)`, each with a reason and source; no row in the D-069 to D-087 or A-031 to A-035 range SHALL be added or edited.
  - `OPEN_QUESTIONS.md` SHALL move OQ-D3 to Resolved with the measured evidence and a pointer, update OQ-D6 to say what the export check showed and that CI and E2 remain, keep OQ-D5 open with a pointer to design §7 ("deferred by the owner, 2026-12-07"), and add **OQ-D40** (real bundle id, signing and notarization for any public release); the update note SHALL give the date.
  - `DEV_STATUS.md` SHALL update the exports-e1 row and add an E1 line with the T9 timings, and SHALL say that E2 is blocked on #12.
  - WHEN the ids are compared with `origin/main` and with the opening-flow and art-pass-1b branches at this point, no id SHALL collide; any collision SHALL be renumbered and noted.
  - The phase-boundary check (`git fetch`, the diff of planning docs against the alignment sha) SHALL be run and its result recorded before this task is marked done.
- **Tests:** none, docs; the suite stays green.
- **Status:** done 2026-12-07 (commit below in the log). DECISIONS D-090 to D-098 and A-040, A-041 (all `planned (exports-e1)`); OPEN_QUESTIONS: OQ-D3 resolved, OQ-D5 deferred note, OQ-D6 and OQ-D16 updated, OQ-D40 added; DEV_STATUS row and environment line. Phase-boundary check at T11: `git fetch` and the planning-docs diff against `c1d6593` showed no change on `origin/main`; PR #12 still open. Id check against `origin/main` and the opening-flow and art-pass-1b worktrees: no collision (opening-flow now uses D-083 to D-089, A-032 to A-039, OQ-D29 to OQ-D39, and honors D-090 onward; stale notes here corrected).

### T12 — E2: the same chain with real art (blocked until art PR #12 merges)
- **Goal:** repeat the chain with real art, as a development-build check. (design §8, §0 item 7.)
- **Depends on:** T11 **and art PR #12 merged to `main`.**
- **Files (expected):** `docs/features/exports-e1/measurements.md`, `docs/workflow/exports.md` (E2 section), `docs/DEV_STATUS.md`; `export_presets.cfg` only if the new files need a filter change.
- **Acceptance:**
  - WHEN #12 has merged, the system SHALL merge `origin/main` into the lane, run the import step, and run `tests/core/test_export_presets.gd`; IF it fails on #12's `.json` or `.txt` files, the system SHALL fix the filter in `export_presets.cfg` (an integrator path) and record it.
  - The full chain SHALL be run from a clone of `origin/main` plus this lane (E-7), with times and sizes compared with E1.
  - The probe SHALL show `assets/dogs/sheets.json`, `assets/emotes/emotes.json`, `assets/characters/*.json` and `assets/credits/credits.txt` present and loaded, and a play check (movement plus one interaction) SHALL be repeated in the exported builds, with a check that sprites, the Monogram font and the credits text are visible, not blank.
  - The result SHALL be labelled a **development-build check** and SHALL say that the `PLACEHOLDER` art in #12 still needs the owner's approval for any release (05 §2, 06 §2.8); it SHALL NOT be described as release approval.
  - IF #12 has not merged after T11, this task SHALL stay `[!]` and the lane SHALL run QA and open an **E1-only PR** (authorized by the owner at checkpoint 2). The PR, `DEV_STATUS.md` and `exports.md` SHALL say **E2 is pending** and SHALL NOT claim that art or export integration passed. E2 continues after #12 merges through the normal branch workflow (merge `origin/main` into `feat/exports-e1` if it is still open, otherwise a follow-up branch the owner approves).
- **Tests:** the guard in T6 is the automated part; the chain and play check are the verification.
- **Status:** done 2026-12-07, **a development-build check, not release approval.** Art PR #12 merged; `origin/main` (`f50dba1`) merged into the lane (conflicts only in the three sync docs, kept both sides), import re-run (exit 0), the `import_etc2_astc` line preserved, the guard test passing on the real art. The chain from a fresh clone of the committed branch (`dba18ec`): `PASS` in 185 s, 1931 tests (every group above zero), all 226 source runtime files in both packs, `ART textures=120/120 json=9/9 font=true credits_txt=true credits_panel=true` for the source tree and both packs, the real art visible in the exported macOS app (movie capture) and in the Web build in a browser, the dialogue in the Monogram font, keys and interaction working in the Web build and in the scripted macOS play check. `*.txt` shown necessary on the real `credits.txt`. Still unverified: OS-level keystrokes into the macOS window, 16:10 and fullscreen. The final playable build needs this chain again after opening-flow and the other gameplay lanes merge.

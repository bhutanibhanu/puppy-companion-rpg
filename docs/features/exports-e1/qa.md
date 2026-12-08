# QA: exports-e1

Newest round first. Two reviewers: the **Verifier** (an isolated Sonnet subagent, review only) and **Codex** (`codex exec -m gpt-6-sol`). One initial review of the whole lane diff, then targeted verification of the fixes (CLAUDE.md QA rule).
Their output is reproduced as returned; my replies are marked "Coordinator".

## Result

**SHIP from both reviewers, no blockers, after two fix rounds.** The lane is E1 plus E2 on the tree integrated with art PR #12, **development-build checks, not release approval**; OS-level keystrokes into the macOS window remain unverified (owner check requested in the PR).

## Round 3: Codex, targeted check of fix round 2 (commit b6b5a55)

## Earlier blocker
- FIXED — the probe prints SHA-256 for packed `.json` and `.txt` files, and the script compares each source hash with that output. A missing packed file, wrong hash, or same-length content change fails the check; the post-fix E2 rerun reports 27/27 matches ([export_probe.gd](/Users/ray/dev/puppy-companion-rpg-exports-e1/docs/workflow/export_probe.gd:134), [export-check.sh](/Users/ray/dev/puppy-companion-rpg-exports-e1/docs/workflow/export-check.sh:189), [measurements.md](/Users/ray/dev/puppy-companion-rpg-exports-e1/docs/features/exports-e1/measurements.md:381)).

## Blockers
- None found.

## Non-blocking issues
- `kill -0` confirms the server process is alive, but a startup race could still let `curl` reach another process already bound to the port. The curl timeouts are present ([export-check.sh](/Users/ray/dev/puppy-companion-rpg-exports-e1/docs/workflow/export-check.sh:222)).
- The handoff pairs the earlier 185-second E2 run with the SHA-256 claim; the SHA-enabled rerun took 186 seconds ([handoff.md](/Users/ray/dev/puppy-companion-rpg-exports-e1/docs/features/exports-e1/handoff.md:34), [measurements.md](/Users/ray/dev/puppy-companion-rpg-exports-e1/docs/features/exports-e1/measurements.md:381)).

## Verdict
SHIP

## Reasoning
The post-fix rerun supports the content claim, and the earlier size-only measurement is explicitly identified as an earlier run. The stale test and E2 wording and the art coverage line are corrected; the remaining server race and timing wording do not block this targeted verification.


Coordinator: Codex's only remaining notes are non-blocking (a start-up race window on the Web server's port, which fails closed because the per-file status and size checks follow; the handoff paired "185 s" with the SHA-256 text, fixed to 186 s).

## Round 2: targeted verification of fix round 1 and the E2 additions (diff `ae37338..HEAD`, the lane's own paths)

### Verifier (Sonnet), round 2: SHIP

Earlier items: alarm 0 FIXED; project.godot wording PARTLY FIXED (two stale "contract change" phrases in `exports.md` and DEV_STATUS, fixed afterward); lost play exit code FIXED; trap / CHILD_PIDS claim FIXED; "writes only inside scratch" FIXED; step 7 ran from the clone FIXED; csv whitelist FIXED; credential scan sections FIXED; export ERROR lines FIXED; debug play check not scripted FIXED; group-list test FIXED; docs PARTLY FIXED (stale "11 tests" and an old "E2 pending" sentence in DEV_STATUS, fixed afterward).
Blockers: None found.
Non-blocking: stale test count; stale E2 wording; the Web fetch port check could use `kill -0` (done afterward); the REQUIRED list had no size floor and is word-split (floor added afterward); BSD `stat -f %z` is macOS only (the handoff says macOS arm64 only); the `art` stage ties the probe to the art content (a wording change gives a false failure, not a false pass); the E2 claims in the docs are consistent with the scripts.

### Codex, round 2: NO_SHIP (one blocker, then fixed)

## Earlier findings
- 1: FIXED (`docs/workflow/export-check.sh:214-234` serves and fetches the Web files; it correctly says this is not a browser run).
- 2: FIXED (`docs/workflow/export-check.sh:164-170,172-183` builds the required paths from the source tree and checks both packs).
- 3: FIXED (`tests/core/test_export_presets.gd:10-22,136-146` removes CSV from the self-packed list and fails on excluded plain-data files).
- 4: FIXED (`docs/workflow/export-check.sh:275-279` checks the exported play process’s saved exit code before the source probe runs).
- NB (trap): FIXED (`docs/workflow/export-check.sh:56-60,216-217,233` tracks and stops the background server).
- NB (clone log): FIXED (`docs/workflow/export-check.sh:90-94` no longer prints the clone log).
- NB (handoff count and design status): FIXED (`docs/features/exports-e1/handoff.md:9`; `docs/features/exports-e1/design.md:5`).

## Blockers
- The claimed byte comparison is only a size comparison: `export_probe.gd:131-134` prints file lengths, and `export-check.sh:184-193` compares those lengths. A changed `.json` or `.txt` file with the same length can pass. The “byte-identical” verification claims in `measurements.md:307,352`, `handoff.md:34`, and `exports.md:77` are therefore unsupported.

## Non-blocking issues
- `export-check.sh:295` still says E2 real art is not covered, despite its new art probe stage (`export_probe.gd:33,51,225-282`).
- `DEV_STATUS.md:100-101` says E2 is both pending and done, and calls the preset test 11 tests where `handoff.md:14` says 12. These are stale status and count wording.
- The Web server startup check does not confirm that its own process bound the chosen port, and the `curl` calls have no timeout (`export-check.sh:215-229`).

## Verdict
NO_SHIP

## Reasoning
The dynamic file presence checks, Web fetch, art probe, group-list test, and play exit-code fix address the earlier runtime gaps. E2 is correctly framed as a development-build check, with browser testing recorded separately and macOS window keystrokes marked unverified, but the repeated byte-identity claim is a false verification claim.


Coordinator: the blocker was correct. The "byte-identical" claim was a size comparison. Fixed in commit b6b5a55: the probe prints a SHA-256 for packed `.json` and `.txt` files and `export-check.sh` compares it with the source file's `shasum -a 256` (27 of 27 match on the E2 pack; a same-length edit changes the hash). The chain was re-run on the committed tree: `PASS`, 186 s. The non-blocking items (art line in the closing message, stale counts, the Web server start check and curl timeouts) were fixed in the same commit.

## Round 1: initial review of the whole lane diff (E1, commit ae37338)

### Verifier (Sonnet), round 1: SHIP

Blockers: none found. Non-blocking items (all addressed in fix round 1, see `measurements.md` "QA fix round 1"): `ALARM_SECONDS=0` disables the alarm; the project.godot edit was called a "contract change under lanes.md §6" although §6 and ADR-0004 say that file is never part of one (reworded as an owner exception); the play check's exit code was lost; the trap claimed to kill children but killed none; "writes only inside scratch" too strong; the exported-app boot ran from the clone; `csv` whitelisted as packed; the credential test scanned only `.options` sections; export `ERROR` lines did not fail the step; the debug play check is not scripted; no test pinned the suite group list. Honesty check: claims consistent with the code; unverified items labelled.

### Codex, round 1: NO_SHIP (four blockers, then fixed)

## Blockers
- [export-check.sh](/Users/ray/dev/puppy-companion-rpg-exports-e1/docs/workflow/export-check.sh:151) exports Web but never launches the fresh-clone Web build. It can print `PASS` with a broken Web runtime, contrary to the design’s exported-build check. The separately recorded browser check does not cover the build produced by this chain.
- [export-check.sh](/Users/ray/dev/puppy-companion-rpg-exports-e1/docs/workflow/export-check.sh:183) compares loader and scene summaries, but never compares the source and pack file lists required by design E-8. [export_probe.gd](/Users/ray/dev/puppy-companion-rpg-exports-e1/docs/workflow/export_probe.gd:120) only prints that list. A missing runtime file outside the fixed presence checks can therefore yield `PROBE OK` and `PASS`; [exports.md](/Users/ray/dev/puppy-companion-rpg-exports-e1/docs/workflow/exports.md:84) overstates what the check proves.
- [test_export_presets.gd](/Users/ray/dev/puppy-companion-rpg-exports-e1/tests/core/test_export_presets.gd:13) treats `.csv` as safely packed, although [measurements.md](/Users/ray/dev/puppy-companion-rpg-exports-e1/docs/features/exports-e1/measurements.md:148) says the raw CSV is omitted. It also skips files matched by `exclude_filter` at [line 133](/Users/ray/dev/puppy-companion-rpg-exports-e1/tests/core/test_export_presets.gd:133). The guard can pass when a newly read raw CSV or excluded data file would be missing from the export, contrary to design E-6.
- [export-check.sh](/Users/ray/dev/puppy-companion-rpg-exports-e1/docs/workflow/export-check.sh:230) overwrites the exported play process’s exit code with the subsequent source-probe run and never checks the exported process’s code. A process that prints `PLAY OK` but exits unsuccessfully can be reported as a passing play check.

## Non-blocking issues
- [export-check.sh](/Users/ray/dev/puppy-companion-rpg-exports-e1/docs/workflow/export-check.sh:52) says its trap kills child processes, but `CHILD_PIDS` is never populated. The claim is unsupported; the synchronous alarm-wrapped runs are still bounded.
- A failed clone echoes [clone.log](/Users/ray/dev/puppy-companion-rpg-exports-e1/docs/workflow/export-check.sh:88), which can disclose a private repository path and may disclose credentials embedded in a supplied URL. No credential or signing value is present in the reviewed diff.
- [handoff.md](/Users/ray/dev/puppy-companion-rpg-exports-e1/docs/features/exports-e1/handoff.md:9) gives a stale diff count: the reviewed diff has 24 files, +1893/−8. The design’s opening status also remains stale. E2 and the macOS GUI check are otherwise marked unverified.

## Suggested tests
- Serve and exercise the Web build produced by the fresh-clone chain; fail on load errors, console errors, failed movement, or failed interaction.
- Remove a runtime file that is outside `REQUIRED` from a scratch export and confirm the pack check fails.
- Add a raw CSV read or an excluded data-file read in a scratch copy and confirm the preset guard catches it.
- Make the exported play process print `PLAY OK` and exit nonzero; confirm the chain fails.

## Verdict
NO_SHIP

## Reasoning
The recorded E1 runs support the measured builds, and the diff respects the game-code boundary and marks E2 pending. The chain and guard still have false-pass paths for broken exports, so their verification contract is not met.


Coordinator: all four blockers were inside the lane and needed no design decision. Fixed in commit 94ab5d8 (the play check keeps the exported process's exit code; the pack is checked against the whole source tree; the Web files are fetched from a local server and the script says it does not run them in a browser; `csv` and excluded plain-data files fail the guard; groups must run more than zero tests), then verified in round 2.

## What was not reviewed

The merge of `origin/main` (art PR #12 and the post-merge docs) brought in other lanes' already-reviewed code; reviewers were told to ignore it. `git diff --stat origin/main...HEAD` shows only this lane's paths and the one owner-approved `project.godot` line.

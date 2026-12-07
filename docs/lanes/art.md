# Art lane notes

Running notes for the art lane (`assets/`, `tests/art/`, `CREDITS.md`, the visual child nodes of actor
scenes). Append, don't rewrite (lanes.md §7). Decisions live in `docs/DECISIONS.md`; this file points at them.

## Importing real art: one scripted step per clone or worktree (D-060)

Real PNGs and fonts need Godot's import step before any scene that references them can load. A clone or
worktree has the source files and the committed `.import` files, but not `.godot/imported/` (gitignored).

**The step** (run once after creating a clone or worktree, and again after pulling new art):

```
perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . --import
```

**Measured 2026-11-17, Godot 4.7.2, macOS Darwin 27.2** (`feat/art-pass-1` at `443a012`, a fresh clone with no `.godot/`):

| Step | Exit | Wall time |
|---|---|---|
| `--import` | 0 | 3 s outside the tool sandbox (first fresh clone); 2 s inside it (two more fresh clones); 2 s in the worktree |
| Test suite | 0, `601 passed, 0 failed` | 17 s |
| Boot smoke (`--quit-after 300`) | 0, zero `ERROR` lines | 2 s |

- **Manual work:** none. It is one command, fully scriptable, and needs no editor window. Whoever creates the clone or worktree runs it
  (a lane's Claude session, the owner, or CI). It is idempotent and safe to repeat.
- **Skipped?** Tests that need art fail with **one** message naming the files and this document
  (`tests/art/import_check.gd`). The rest of the suite is unaffected. Verified: a fresh clone with no import gives
  `600 passed, 1 failed`, no script errors, and the boot smoke still passes because no scene references art yet.
  (Once PR 2 puts art in actor scenes, the boot smoke from a clone without the import is expected to log errors for the
  un-imported textures. That is first exercised in PR 2.)
- **Files the import creates:** `.godot/` (ignored), a `.uid` file next to every script, `icon.svg.import`, `assets/tiles/placeholder_tiles.png.import`.
  As of 2026-12-03 all of them except `.godot/` are **tracked** (two baseline commits in this PR, see "Open points"), so an imported worktree stays clean.

### If `--import` ever hangs again (exit 142)

On this machine `--import` and the GUI editor both hung from 2026-11-05 to 2026-11-16 (D-022, OQ-D6). Stack sample of the stalled
process (diagnostic, 2026-11-16): 0% CPU, the main thread blocked in `AVCaptureDeviceDiscoverySession` → CoreMediaIO →
`CMIOExtensionProviderHostContext pluginStates:`, a synchronous XPC call to the macOS camera service that never returned. It is a
machine-level fault in the camera subsystem, observed on `--import` and on the GUI editor (`--editor`); other editor-mode launches are inferred, not tried. It is not Godot's import code. The last log line
(`Class 'AnchorPresetPicker' is not exposed, skipping.`) is only where the output stopped. It cleared after the owner restarted and
updated macOS (Darwin 25.3 → 27.2); which of the two fixed it is not known.

Check and first fix:
1. Run the import under the alarm and `sample <pid> 3` after 20 s. If the stack shows `pluginStates`, it is this fault.
2. Restart the camera services (`sudo killall cameracaptured VDCAssistant`; launchd is expected to restart them), or reboot, then retry. Unverified as
   a fix, because the machine was restarted instead.
3. The test suite and the boot smoke are not editor launches and ran normally throughout.

## For the integrator and planning chat: paste-ready lines (request, PR 1)

PR 1 must not merge until the owner confirms these reached the planning chat. The integrator owns `CLAUDE.md`, `README.md`,
`docs/workflow/lanes.md` and `docs/mvp-plan.md`.

**Status 2026-12-03: they reached the planning chat and are applied in this PR (commit "onboarding updates"), with three corrections to the text below:**
(1) `.uid` files are committed and never ignored; (2) the import step is required in **every** lane, including lanes that do not edit art, before
texture-dependent tests or the boot smoke (there is no "skip it" case); (3) OQ-D6 stays open for CI and exports. The blocks below are the original
request. Where they differ from `CLAUDE.md`, `README.md`, `lanes.md` and `technical-design.md` in this PR, those files are current.

**`CLAUDE.md`, Commands table**, add a row after "Boot smoke":

```
| Import art | `perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . --import` | Exit 0 in a few seconds. Run once per new clone or worktree, and after pulling new art. Needed before the suite and the boot smoke once any scene references a real PNG or font (D-060, `docs/lanes/art.md`). |
```

**`CLAUDE.md`, Code conventions, "Art" bullet**, replace with:

```
- **Art:** strictly free. Real PNGs and fonts need one scripted import per clone or worktree (see Commands, D-060), because
  `.godot/imported/` is gitignored. Commit each `.import` file. Never set a node's `texture_filter` to Linear. A fur palette-ramp change to
  `breeds.json` is a contract change (OQ-D12).
```

**`CLAUDE.md`, "Pipeline in this project", worktree bullet**, add after the `EnterWorktree` step:

```
- After the worktree exists, run the import step once there (Commands table). Skip it only for a lane that never touches art.
```

**`README.md`**, replace "No import step is needed: the graybox tiles are built in code." with:

```
After cloning (and after pulling new art), import the art once:
`perl -e 'alarm 120; exec @ARGV' /Applications/Godot.app/Contents/MacOS/Godot --headless --path . --import`
(a few seconds, no editor needed). Until real art lands, the graybox tiles are built in code and the game also runs without it.
```

**`docs/technical-design.md` §8**, replace the "Headless `--import` hangs here" bullet with: "Real art needs one scripted headless `--import` per clone or worktree (D-060, `docs/lanes/art.md`). The earlier hang was a blocked macOS camera-service call." (the integrator owns this file).

**`docs/workflow/lanes.md`**, replace lines 107–108 ("Commit `.uid` and `.import` files ... hangs here") with:

```
- **Commit `.import` files.** `.godot/` is gitignored. Real PNGs and fonts need one scripted headless import per
  clone or worktree (D-060, `docs/lanes/art.md`). `.uid` files: see the open point in `docs/lanes/art.md` (the repo tracks none yet).
```

and the "Art" row of the conventions table in §8 (line 165) with:

```
| Art | Strictly free (CC0 preferred, CC-BY credited). Real PNGs and fonts need one scripted import per clone or worktree (D-060). A fur palette-ramp change is a contract change. | OQ-D6, OQ-D12, D-060 |
```

**Message for the other lanes** (encounter, npc-m2, world-m2, and the lanes after them): "From art-pass-1 on, `main` contains real art. After
cloning or creating a worktree, run the import command in the Commands table once (2–3 s, no editor), **in every lane, including lanes that do not edit art**.
Without it, tests that load textures fail (today only the art tests, with one message that names the missing files) and, once scenes reference art,
the boot smoke does too. Delete untracked `.uid` files before merging `main` (see Open points)."

## Open points for the integrator

- **`.uid` files (decided 2026-12-03, planning chat):** track them, never ignore `*.uid`. This PR carries one separate integrator commit with the 84 missing
  baseline `.uid` files for every script on `main`. The two already tracked (`tests/art/*.gd.uid`) were left untouched, so their IDs are preserved.
  A lane that adds a script commits its `.uid` with it (the import or the editor generates it; a plain headless test run does not).
  **Hazard for every other worktree:** a worktree that already generated its own untracked `.uid` for a script on `main` (npc-m2 and encounter-emma-cooper do)
  makes Git refuse the merge of `main`. Run `git clean -n -- '*.uid'` to list them, then `git clean -f -- '*.uid'`, before merging `main`.
  New scripts from npc-m2 and the encounter have no `.uid` yet; each lane commits its own after the merge.
- **`.import` files for `icon.svg` and `placeholder_tiles.png`:** committed in a second small commit so an imported worktree is not dirty. The game still does
  not load `placeholder_tiles.png` (D-022).

## For world-m2: the nine discovery animals (not imported by art-pass-1)

Owner decision 2026-11-17: art-pass-1 does not import or place these. world-m2 owns the discoveries.

- **Package path (read-only, outside the repo):** `~/dev/puppy-companion-art-work/package/source/frakassets/critters/`
  (manifest item N16, status "ready"). One `<animal>-<colour>_16px_scroller*.png` set per animal, plus a `.json` frame description each:
  cat (orange), fox, bunny (white), hamster, hedgehog, piglet, duckling (yellow), frog, turtle. Unmodified 16 px sheets, scroller angle,
  idle, walk, happy and sleep in four directions.
- **Licence and attribution:** CC BY 4.0, **credit required**: title "Free Pets Pack", author "Frakassets",
  source https://frakassets.itch.io/free-pets-pack, licence link https://creativecommons.org/licenses/by/4.0/, and a changes statement
  (these nine are unmodified; the puppy sheets are recoloured). The in-game credits panel (art-pass-1 PR 2, T17) already carries the
  Frakassets credit for the puppy sprites, so importing these adds files to `CREDITS.md` and the "unmodified" line, not a new credit.
- **When world-m2 imports them:** copy only the files used into `assets/` (art owns the folder, so request it through this file), list each in `CREDITS.md`,
  and run the import step. The credits cross-check test (PR 2, T6) fails if a file is missing from `CREDITS.md`.

## Contract changes

None in PR 1. PR 2 lists each shared-file change here (the `Visual` sibling in actor scenes, the tile resolver call in `world_map.gd`, the 2× framing keys).

## Requests from world-m2 (2026-12-03, published from `feat/world-m2`; the owner approved the design)

Source: `docs/features/world-m2/design.md` §7. world-m2 owns the discoveries (see "For world-m2" above) and asks art for one
tile-resolver behaviour, plus a bounded shared-path addition that world-m2 makes itself.

**Status (2026-12-06, on `feat/world-m2`, not on `main` until that PR merges):** the markers, the import, the checks and the
credits rows are **DONE**. **R1 is still OPEN** (art's code, not on that branch). Details: `docs/lanes/world.md`, "world-m2 as built".

**Markers (names are fixed; cells are pinned by tests in `tests/world/`).** Each is one cell on the neighborhood map. The
logical tile stays `object` (the park sign stays `sign`), so **tile ids and collision do not change**.

| Marker | Cell | Ground around it | Animal |
|---|---|---|---|
| `object:discovery_hedgehog` | (3,8) | grass, front yard | hedgehog-brown |
| `object:discovery_cat` | (11,8) | grass, north end of the crosswalk | cat-orange |
| `object:discovery_duckling` | (12,18) | grass, pond's east edge | duckling-yellow |
| `object:discovery_frog` | (7,19) | grass, pond's west edge | frog-green |
| `object:discovery_bunny` | (17,18) | grass, beside the flower bed | bunny-white |
| `object:park_sign` | (9,8) | grass, tile `sign` | none |

**R1 (OPEN): a request to the tile resolver (art-owned code, `assets/tiles/`; world-m2 does not edit it).** A cell that carries an
`object:discovery_*` marker should draw the ground of its surroundings (grass at all five cells today: resolve it from the
neighbours as if the cell were `grass`) and **not** the generic `object` piece, which art-pass-1b draws as a round table.
Keep the logical id `object` and its solidity (the cell must stay blocked). The finished discoveries show the animal
standing on suitable ground with no table under it. `TileVariants.apply(layer, _map)` already has the map, so the markers
are readable there. Until R1 lands, world-m2's graybox shows the bright `object` block under the sprite, which the owner
accepted as temporary.

**What world-m2 itself adds (a bounded change in art's tree, as the owner allowed). DONE on `feat/world-m2`:** the 15 files are
in `assets/discoveries/`, byte-identical to the package (all 15 sha256 matched `checksums.sha256` before and after copying and
are pinned in `tests/world/test_discovery_assets.gd`); the import ran once with exit 0, wrote 10 `.import` files (PNGs only, none
for the `.json`), and each PNG loads as a 192×256 `Texture2D`; `CREDITS.md` has 15 new rows; the markers exist on the map.
- `assets/discoveries/`: for each of the five animals, `<animal>_16px_scroller_outline_lit.png`,
  `<animal>_16px_scroller_shadow.png` and `<animal>_16px_scroller.json`, copied byte for byte from
  `~/dev/puppy-companion-art-work/package/source/frakassets/critters/` and checked against the package's
  `checksums.sha256`. 192×256, 16 px frames, `Idle_South` at y=64 (8 frames, about 83 ms). No other animal is imported.
- `CREDITS.md`: one row per file (CC BY 4.0, "Frakassets", https://frakassets.itch.io/free-pets-pack, unmodified). The
  credits panel already carries the Frakassets credit, so the rows extend it and add no new credit.
- The sprites are drawn by world-m2's `scripts/world/discovery.gd` as children of the world's `Actors`. Nothing in
  `assets/tiles/`, `assets/actors/` or `scripts/world/world_map.gd` changes.

**Merge notes:** both lanes append to this file and to `CREDITS.md`, so whoever merges second keeps both. After the
import, run the import step once (D-060). The credits cross-check test (PR 2, T6) passes once the rows are in (the rows are in;
that test lives on art-pass-1b and was not run against this branch).

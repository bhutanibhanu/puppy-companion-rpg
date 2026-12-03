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
- **Files the import creates** (all untracked; none were added by PR 1 except the art lane's own, see "Open points for the integrator"):
  `.godot/` (ignored), a `.uid` file next to every script, `icon.svg.import`, `assets/tiles/placeholder_tiles.png.import`.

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

**Message for the other lanes** (encounter, npc-m2, world-m2, and the lanes after them): "From art-pass-1 on, `main` will contain real art. After
cloning or creating a worktree, run the import command in the Commands table once (2–3 s, no editor). Without it only the art tests fail, with one
message that names the missing files."

## Open points for the integrator

- **`.uid` files:** `lanes.md` §5 (Merge hygiene) says "commit `.uid` and `.import` files", but `main` tracks no `.uid`. Godot creates one per script on import
  (about 80 here), and the import adds `icon.svg.import` and `assets/tiles/placeholder_tiles.png.import`. PR 1 commits the `.uid` files of the art lane's own
  new scripts (`tests/art/`) and leaves the rest. Decide once: track all of them in one integrator commit, or gitignore `*.uid`. Either works
  because each clone regenerates them on import. Until then, lanes should `git add` explicit paths, not `git add -A`.
- **`placeholder_tiles.png`** is generated and not loaded by the game (D-022); its `.import` file does not need committing.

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

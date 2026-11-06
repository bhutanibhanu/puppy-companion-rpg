# ADR-0001: Godot 4.7.2 with GDScript and the Compatibility renderer
- **Status:** Accepted
- **Date:** 2026-11-05
- **Deciders:** Ray (owner), Claude (dev)
- **Related:** ADR-0002, ADR-0003, D-001, D-007, D-017, D-022
## Context
Spec 01 §6 Task A asked for a comparison of Godot 4, Phaser + TypeScript and Unity 2D on
2D pixel-art suitability, grid movement and tilemaps, scene management, dialogue, animation
workflows, iteration speed, student-project complexity, export/distribution and
maintainability. It stated a preference for Godot 4 unless there was a strong reason against it.

Constraints: one student developer, an MVP of one 15–20 minute day due early December 2026,
web plus desktop builds, strictly free art, and several parallel AI-assisted lane chats whose
work must merge cleanly. A 2D top-down grid game of this size needs no physics, 3D, or
networking.

The language choice follows from export. The Godot 4.7 docs state that C# projects in
Godot 4 cannot export to the web, and that Godot 4 web builds target WebGL 2 through the
Compatibility rendering method only (Forward+ and Mobile are unsupported on web).
## Decision
We chose Godot 4.7.2 stable with GDScript only (static typing where practical) and the GL
Compatibility renderer (`rendering_method` and `rendering_method.mobile` =
`gl_compatibility`).
## Alternatives considered
- **Phaser 3 + TypeScript** — rejected because it has no scene editor, so tilemaps (via
  Tiled), animation setup and UI layout would all be hand-rolled. Desktop builds need a
  wrapper (Electron/Tauri). Web export is its main strength, and Godot covers that too.
- **Unity 2D (C#)** — rejected because the editor is heavy and iteration slower (compile
  and domain reloads), WebGL builds are large, and YAML scene/prefab files merge poorly
  across parallel lanes. That is too much overhead for this scope.
- **Godot 4 with C#** — rejected because Godot 4 C# projects can't export to the web, which
  is a stated target.
- **Godot 4 with the Forward+ renderer** — rejected because web export requires
  Compatibility, and a 2D game gains nothing from Forward+.
## Consequences
**Positive:**
- TileMapLayer with per-tile custom data gives solidity for free (ADR-0002), and text
  `.tscn` scenes diff and review well.
- One small binary runs the editor, the game, the headless test runner and the boot smoke.
- A one-click web/desktop export path, with no second toolchain.

**Negative / costs:**
- GDScript has no compile-time checks across files without `class_name`, and `class_name`
  is unusable here (see below). Mistakes in `preload` paths surface at load time, which the
  suite catches.
- The Compatibility renderer limits shader features. Fine for pixel art, but no Forward+
  effects.

**Neutral / things to watch:**
- In this environment headless `--import` hangs, so `.godot/` (global class cache, imported
  assets) never exists in a fresh clone. That led to D-017 (preload paths, no `class_name`)
  and D-022 (runtime-built TileSet). Real art must be imported through the editor (OQ-D6).
- Export templates are not installed yet. They are needed before the exports milestone (OQ-D3).
- Version pinned to 4.7.2. Upgrades are their own decision.
## References
- docs/specs/01-technical-handoff.md §6 Task A, §8
- docs/technical-design.md §1 (comparison table)
- Godot 4.7 docs, "Exporting for the Web" (C# limitation, WebGL 2 / Compatibility only)
- docs/DECISIONS.md D-001, D-007, D-017, D-022

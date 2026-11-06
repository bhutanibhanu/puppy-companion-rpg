# ADR-0003: Content, maps and the scene registry as validated JSON in data/
- **Status:** Accepted
- **Date:** 2026-11-05
- **Deciders:** Ray (owner), Claude (dev)
- **Related:** ADR-0001, ADR-0004, D-003, D-019, D-022, D-023
## Context
Spec 01 §6 Task E requires data-driven content: new breeds, fur colors, temperaments and
player presets without logic changes. 01 §2D requires modular maps so more environments can
be added. Spec 02 §13 and spec 03 §8 ask for encounter and dialogue definitions, conditions
and effects as data, separate from the logic that runs them.

Content is written by several lanes in parallel and reviewed in diffs. It may later be fed to
other tools (01 §4 leaves AI dialogue open). In this environment Godot resources that depend on
imports can't load from a fresh clone, because headless `--import` hangs and `.godot/` is
gitignored (ADR-0001).

The scene graph also needs a registry: which scene an id names, where each spawn is, and
which doors link scenes.
## Decision
We chose plain JSON files in `data/`, each read by a small validating loader that never
crashes: `ContentDB` (breeds, furs, temperaments, presets), `AsciiMap` (maps as legend + row
strings with named markers), and `SceneRouter`'s registry (`data/scenes.json`). Problems are
`push_error`'ed, kept in `get_errors()`, and the invalid records are skipped.
## Alternatives considered
- **Godot Resources (`.tres` / custom Resource scripts)** — rejected because custom Resource
  scripts are awkward without `class_name` (unusable here, D-017: no named type for typed
  exports or the editor's "New Resource" list), `.tres` files that reference textures fail
  to load without an import (D-022), and resource text is harder for writers to edit. Spec 03
  §11 suggests Resources for Godot, and this deviation is recorded in D-003.
- **Maps painted in the TileMap editor (stored in `.tscn`)** — rejected because tile data in
  scene files is unreadable in diffs, merges badly, and needs the editor. ASCII rows keep
  layout reviewable and testable without a scene tree. The cost is no visual painting until
  real art arrives.
- **Tiled (`.tmx`/JSON) maps** — rejected because it adds an external tool and an importer
  plugin for two small maps. Can be revisited by the world lane if maps grow.
- **Hard-coded GDScript tables** — rejected because content changes would become code
  changes, which contradicts 01 §6 Task E.
## Consequences
**Positive:**
- Adding a breed, preset, map, area or door is a data change. A new environment is a scene +
  map + registry entry, with no code (01 §2D).
- Validation is testable: shipped data and invalid fixtures (`tests/fixtures/`) are checked
  by the suite through `get_errors()`.
- One tile-id table (`placeholder_tileset.gd`) is shared by maps, solidity, the runtime
  TileSet and the reference PNG, so they can't disagree.
- The registry is validated before any side effect, so an unknown scene or spawn leaves the
  current scene in place.

**Negative / costs:**
- No schema tooling. Each loader hand-codes its checks, and the allow-lists (e.g. breed and
  fur keys, D-019) need a code change to extend.
- JSON has no comments. Files use `_note` / `_provisional` keys, which loaders skip.
- ASCII maps limit a cell to one tile, so layered detail needs a format extension (world/art
  lane).

**Neutral / things to watch:**
- Every number in `data/balance/*.json` and temperament `flavor` is provisional (A-002).
- Encounter (`data/encounters/`), NPC (`data/npcs/`) and dialogue (`data/dialogue/`) formats
  are lane-owned and should follow the same "loader + `get_errors()`" pattern (D-027).
## References
- docs/specs/01-technical-handoff.md §2B, §2D, §6 Task E; 02 §13; 03 §8, §11
- scripts/core/content_db.gd, scripts/world/ascii_map.gd, scripts/core/scene_router.gd
- data/puppy/, data/player/, data/maps/, data/scenes.json
- docs/DECISIONS.md D-003, D-019, D-022, D-023

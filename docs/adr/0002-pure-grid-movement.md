# ADR-0002: Pure grid movement with a WorldGrid occupancy authority, no physics
- **Status:** Accepted
- **Date:** 2026-11-05
- **Deciders:** Ray (owner), Claude (dev)
- **Related:** ADR-0001, D-002, D-012, D-020, D-021, D-024
## Context
The confirmed feel is classic Pokémon-style four-direction tile movement (01 §1, §2D). Spec
02 measures encounter zones in tiles between two dogs (02 §5) and asks for no accidental close
contact from collision or following. Spec 03 asks for NPCs that walk routes on the same
movement and collision, pause or retry when blocked, never push the player, and never overlap
(03 §6, §14).

Several kinds of actors share the map: the player, the following puppy, NPCs and their dogs
on a leash. Their movement must be deterministic and testable headless (02 §11, §14; D-014).
NPC movers must keep moving while the player's input is locked by a dialogue panel.

A follower walking behind its leader in a one-tile corridor can trap the leader if nothing
can ever pass: when the player turns back, the puppy is in the only free cell.
## Decision
We chose pure grid movement with no physics: actors are `Node2D`s moved by a `GridMover`
component that reserves the target cell in the scene's one `WorldGrid` (`move_occupant`, which
frees the old cell at once) and then tweens one cell over `step_time` (0.15 s). Blocked means
turn to face only, never push. The only exception is a leader trading cells with its own idle
follower (`swap_partner` + `WorldGrid.swap_occupants`).
## Alternatives considered
- **CharacterBody2D + physics collision, snapped to the grid** — rejected because physics
  adds sliding, tunneling and timing edge cases for no gain. Occupancy between actors would
  still need custom code, and distance zones would come from float positions instead of
  exact cells.
- **Free (pixel) movement with grid-aligned collision** — rejected because it contradicts the
  confirmed tile-based feel (01 §2D), and spec 02 zones become fuzzy.
- **Grid movement without an occupancy registry (tile solidity only)** — rejected because
  actors could overlap, which spec 03 §14 forbids. Followers and NPCs would each need their
  own avoidance logic.
- **No swap (strict "never pass")** — rejected because a player could be permanently blocked
  by their own puppy in a corridor or doorway. Allowing displacement of any occupant was also
  rejected, because it breaks "never push".
## Consequences
**Positive:**
- One collision authority (`WorldGrid.is_blocked`: out of bounds, solid tile, or occupied)
  that runs without a scene tree. Movement decisions (`GridMover.decide_step`) are pure and
  unit-tested.
- `try_step(dir)` is the whole movement API, and it reads no input and no locks, so the same
  mover drives the player, the puppy and future NPCs (D-012).
- Reserving before tweening means two actors can never claim one cell. Freeing the old cell
  at once lets a trail-follower step into the cell its leader just left.
- Distances are exact integers (`manhattan` / `chebyshev`), which spec 02 zones need.

**Negative / costs:**
- A trail-follower that steps after its leader finishes trails by one cell while walking
  (closes when the leader stops, D-024). This is a feel question (OQ-D9).
- Movement looks stepwise by design. Any later "smooth" behavior (a dog sprinting) has to be
  expressed as faster steps.
- Actors must `vacate()` before being freed (GridMover does it on leaving the tree), because
  GDScript rejects freed objects as typed arguments.

**Neutral / things to watch:**
- Spec 02 zone metric is still open (Manhattan vs Chebyshev, OQ-D1). The trail leash uses
  Manhattan (D-024).
- Whether the player-puppy swap is wanted gameplay-wise during encounters is open (OQ-D10).
- Held-key feel (0.15 s step, same-frame chaining) is pending the manual play check.
## References
- docs/specs/01-technical-handoff.md §2D; 02-encounter-spec-v1.md §5, §14;
  03-npc-memory-routines.md §6, §14
- scripts/core/world_grid.gd, grid_mover.gd, player_controller.gd, scripts/puppy/trail_follow.gd
- docs/DECISIONS.md D-002, D-012, D-020, D-021, D-024

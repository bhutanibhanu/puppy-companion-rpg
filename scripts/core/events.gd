## Events autoload: the cross-lane signal bus. Declares signals only, no state or logic.
## Emitters and listeners refer to it by its autoload name, `Events`.
extends Node

## The player pressed `interact` while facing an Interactable. `target` is that Interactable (T11).
signal interaction_requested(target: Node)
signal dialogue_started(id: String)
signal dialogue_ended(id: String)
## Forwarded by GameState from the current puppy's PuppyState.stat_changed.
signal puppy_stat_changed(stat: String, old_value: float, new_value: float)
## The player finished a step onto `cell` (T7).
signal player_moved(cell: Vector2i)
signal observe_requested
signal scene_changed(scene_id: String)
## Emitted by GameState only when the input lock turns on or off, not on every push/pop.
signal input_lock_changed(locked: bool)
## Spec 03 §12 (D-012). Declared for the npc lane. The foundation never emits it (A-001).
signal world_phase_changed(phase: String)
## Spec 03 §4 (D-012). Declared for the npc lane. The foundation never emits it (A-001).
signal npc_event_recorded(npc_id: String, tag: String)

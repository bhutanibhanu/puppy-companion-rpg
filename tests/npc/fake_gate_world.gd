## A helper, NOT a test (the runner only loads tests/**/test_*.gd): the doubles for the conversation gate's unit tests (npc-m5 T2).
## FakeNpc answers greeting_snapshot() like NpcActor does; FakeUi answers the two UI queries the gate reads; FakeLocks is the lock
## reader. `world()` builds a gate wired to them with no autoload state used.
extends RefCounted

const NpcConversationGate := preload("res://scripts/npc/npc_conversation_gate.gd")


class FakeNpc extends RefCounted:
	var id: String
	var near: bool = false
	var dist: int = 99
	var candidate: bool = false
	var busy: bool = false
	## false = the actor does not exist for the gate (freed, off-grid, not in a tree): its snapshot is {}.
	var present: bool = true

	func _init(npc_id: String) -> void:
		id = npc_id

	## Puts the NPC near the player at `d` and makes it eligible.
	func approach(d: int, eligible: bool = true) -> void:
		near = true
		dist = d
		candidate = eligible

	func leave() -> void:
		near = false
		dist = 99
		candidate = false

	func greeting_snapshot() -> Dictionary:
		if not present:
			return {}
		return {"id": id, "near": near, "dist": dist, "candidate": candidate, "busy": busy}


class FakeUi extends RefCounted:
	var dialogue: bool = false
	var choice: bool = false

	func is_dialogue_open() -> bool:
		return dialogue

	func is_choice_open() -> bool:
		return choice


class FakeLocks extends RefCounted:
	var reasons: PackedStringArray = PackedStringArray()

	func read() -> PackedStringArray:
		return reasons


## {gate, ui, locks, npcs: Array}; the gate reads exactly these.
static func world(npc_ids: Array[String] = [], grace_s: float = 1.5, spacing_s: float = 3.0) -> Dictionary:
	var ui := FakeUi.new()
	var locks := FakeLocks.new()
	var npcs: Array = []
	for npc_id: String in npc_ids:
		npcs.append(FakeNpc.new(npc_id))
	var gate := NpcConversationGate.new()
	gate.setup(ui, func() -> Array: return npcs, Callable(locks, "read"), grace_s, spacing_s)
	return {"gate": gate, "ui": ui, "locks": locks, "npcs": npcs}

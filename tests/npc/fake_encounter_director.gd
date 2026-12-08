## A stand-in for EncounterDirector in the NpcMemoryWiring tests (npc-m3 T7): the same small surface the wiring uses
## (the `encounter_completed` signal and get_db() with get_encounter_id() / get_npc_id()), nothing else.
## When `silence_on_scene_change` is set it does what the real director does on a scene change after the NpcDirector
## ran: it silences the NPC's notice bubble when the encounter is completed in `state` (D-074), so a test can pin
## that the wiring's "Hi again!" bubble wins over it. Not a test file (no test_ prefix).
extends Node

signal encounter_completed(encounter_id: String, outcome: String, tags: PackedStringArray)

class FakeDb extends RefCounted:
	var encounter_id: String = "emma_cooper"
	var npc_id: String = "emma"

	func get_encounter_id() -> String:
		return encounter_id

	func get_npc_id() -> String:
		return npc_id

var fake_db: FakeDb = FakeDb.new()
var silence_on_scene_change: bool = false
var state: Object = null
var npc_director: Node = null


func _enter_tree() -> void:
	Events.scene_changed.connect(_on_scene_changed)


func _exit_tree() -> void:
	if Events.scene_changed.is_connected(_on_scene_changed):
		Events.scene_changed.disconnect(_on_scene_changed)


func get_db() -> FakeDb:
	return fake_db


func _on_scene_changed(_scene_id: String) -> void:
	if not silence_on_scene_change or state == null or npc_director == null:
		return
	if state.call("is_encounter_completed", fake_db.encounter_id):
		var npc: Variant = npc_director.call("get_npc", fake_db.npc_id)
		if is_instance_valid(npc):
			(npc as Node).call("set_notice_bubble", "")

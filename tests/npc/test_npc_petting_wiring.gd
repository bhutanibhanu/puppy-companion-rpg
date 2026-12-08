## npc-m4 T4 (design §3, D-160, D-161): NpcMemoryWiring registers `npc_petting` on its dialogue rules, its presenter makes
## the player's puppy react once with the scene's emote, and Mrs. Wilson's notice bubble becomes her repeat bubble once
## her petting event is completed (at once, and for a freshly spawned Mrs. Wilson on the next scene). Emma's bubble is
## untouched. Real neighborhood world, a real NpcDirector (so a real wiring), fresh GameState / Events / UI, a fake dog.
extends "res://tests/test_case.gd"

const NpcDirector := preload("res://scripts/npc/npc_director.gd")
const NpcMemory := preload("res://scripts/npc/npc_memory.gd")
const NpcMemoryWiring := preload("res://scripts/npc/npc_memory_wiring.gd")
const NpcPetting := preload("res://scripts/npc/npc_petting.gd")
const UIScript := preload("res://scripts/core/ui.gd")
const GameStateScript := preload("res://scripts/core/game_state.gd")
const EventsScript := preload("res://scripts/core/events.gd")
const FakeDog := preload("res://tests/npc/fake_react_dog.gd")

const HOOD_PATH: String = "res://scenes/world/neighborhood.tscn"
const ID: String = "mrs_wilson"

var _nodes: Array = []


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for n: Variant in _nodes:
			if is_instance_valid(n):
				(n as Node).free()


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


## {world, director, wiring, state, dog}: Mrs. Wilson and Emma spawned in a real neighborhood.
func _build(temperament: String, stress: float = 0.0) -> Dictionary:
	var world: Node = (load(HOOD_PATH) as PackedScene).instantiate()
	_tree().root.add_child(world)
	var ui: UIScript = UIScript.new()
	_tree().root.add_child(ui)
	var director: NpcDirector = NpcDirector.new()
	director.ui = ui
	_tree().root.add_child(director)
	var wiring: Node = director.get_node_or_null(NpcMemoryWiring.NODE_NAME)
	var state: Node = GameStateScript.new()
	var events: Node = EventsScript.new()
	state.puppy.set_stat("stress", stress)
	state.puppy.temperament_id = temperament
	var dog: Node = FakeDog.new()
	_nodes.append_array([world, ui, director, state, events, dog])
	wiring.state = state
	wiring.memory = NpcMemory.new(state, events)
	wiring.puppy = dog
	director.spawn_for("neighborhood", world)
	return {"world": world, "director": director, "wiring": wiring, "state": state, "dog": dog}


func _bubble(director: Node, npc_id: String) -> String:
	return str(director.get_npc(npc_id).get_routine().get_notice_bubble())


func test_the_wiring_registers_the_effect_and_loads_cleanly() -> void:
	var f: Dictionary = _build("curious")
	var wiring: Node = f["wiring"]
	var db: Object = wiring.get_db()
	assert_true(db.get_rules().has_effect(NpcPetting.EFFECT_KEY), "npc_petting is registered on the DB's rules")
	assert_true(db.get_rules().has_condition("npc"), "and the npc condition still is")
	assert_eq(wiring.get_errors(), PackedStringArray(), "no dialogue or petting load error")
	assert_eq(wiring.get_petting().list_ids(), PackedStringArray([ID]))


func test_a_new_petting_record_makes_the_puppy_react_once_and_sets_her_repeat_bubble() -> void:
	for c: Array in [["curious", 0.0, "approach_slowly", ["curious"]], ["cautious", 0.0, "sniff_first", ["happy"]],
			["playful", 0.0, "approach_slowly", ["excited"]], ["playful", 70.0, "sniff_first", ["uneasy"]],
			["cautious", 0.0, "decline", []]]:
		var f: Dictionary = _build(c[0], c[1])
		var director: Node = f["director"]
		var rules: Object = f["wiring"].get_db().get_rules()
		assert_eq(_bubble(director, ID), "Oh! Hello there, little one.", "before: her first-meeting notice bubble")
		var emma_before: String = _bubble(director, "emma")
		var out: Dictionary = rules.apply({"npc_petting": {"npc": ID, "choice": c[2]}}, f["state"])
		assert_true(out["applied"], "%s %s recorded" % [c[0], c[2]])
		assert_eq(f["dog"].reacted, c[3], "%s %s: the puppy's reaction" % [c[0], c[2]])
		assert_eq(_bubble(director, ID), "Hello again, you two!", "%s: her repeat bubble at once" % c[2])
		assert_eq(_bubble(director, "emma"), emma_before, "Emma's bubble untouched")
		var again: Dictionary = rules.apply({"npc_petting": {"npc": ID, "choice": c[2]}}, f["state"])
		assert_false(again["applied"], "a replay records nothing")
		assert_eq(f["dog"].reacted, c[3], "and shows nothing more")


func test_a_freshly_spawned_mrs_wilson_gets_the_repeat_bubble_only_once_completed() -> void:
	var f: Dictionary = _build("curious")
	var wiring: Node = f["wiring"]
	wiring.call("_apply_petting_bubbles")
	assert_eq(_bubble(f["director"], ID), "Oh! Hello there, little one.", "not completed: unchanged")
	wiring.get_db().get_rules().apply({"npc_petting": {"npc": ID, "choice": "decline"}}, f["state"])
	# The next visit: a new world, a new Mrs. Wilson with her def's first bubble, then the post-scene-change pass.
	var world2: Node = (load(HOOD_PATH) as PackedScene).instantiate()
	_tree().root.add_child(world2)
	_nodes.append(world2)
	(f["world"] as Node).free()
	f["director"].spawn_for("neighborhood", world2)
	assert_eq(_bubble(f["director"], ID), "Oh! Hello there, little one.", "a fresh actor starts from her def")
	wiring.call("_apply_petting_bubbles")
	assert_eq(_bubble(f["director"], ID), "Hello again, you two!", "then the remembered bubble")
	assert_eq(f["dog"].reacted, [], "a decline shows no puppy emote")


func test_no_puppy_is_safe() -> void:
	var f: Dictionary = _build("curious")
	f["wiring"].puppy = null
	var out: Dictionary = f["wiring"].get_db().get_rules().apply({"npc_petting": {"npc": ID, "choice": "approach_slowly"}},
			f["state"])
	assert_true(out["applied"], "recorded without a puppy node (no Main)")
	assert_eq(f["state"].puppy.get_stat("bond"), 51.0, "the reward still applies once")

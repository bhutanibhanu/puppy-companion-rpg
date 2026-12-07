## puppy-m2 T5: the DogController injectables (ui, state, memory, encounter_probe), the encounter
## probe `_encounter_active()` and the single guard `_new_behavior_allowed()` (design.md §4.1a).
## The "Main" here is a fake node with get_encounter_director(), so no encounter script is loaded;
## the real Main case is covered by T16. Dogs are instantiated from dog.tscn with auto_tick off.
extends "res://tests/test_case.gd"

const DogController := preload("res://scripts/puppy/dog_controller.gd")
const DogScene := preload("res://scenes/actors/dog/dog.tscn")
const PuppyState := preload("res://scripts/core/puppy_state.gd")
const NpcMemory := preload("res://scripts/npc/npc_memory.gd")
const UIScript := preload("res://scripts/core/ui.gd")


## Stands in for the EncounterDirector: only is_active().
class FakeDirector extends Node:
	var active: bool = false
	var calls: int = 0

	func is_active() -> bool:
		calls += 1
		return active


## Stands in for Main: only get_encounter_director().
class FakeMain extends Node:
	var director: Variant = null
	var asked: int = 0

	func get_encounter_director() -> Variant:
		asked += 1
		return director


func _root() -> Node:
	return (Engine.get_main_loop() as SceneTree).root


func _new_dog(parent: Node = null) -> DogController:
	var dog: DogController = DogScene.instantiate()
	dog.auto_tick = false
	(parent if parent != null else _root()).add_child(dog)
	return dog


## A fake Main (with `director` as its director) in the tree and a dog under Main/World/Actors.
## Returns [main, dog].
func _under_main(director: Variant) -> Array:
	var main := FakeMain.new()
	main.director = director
	_root().add_child(main)
	var world := Node.new()
	main.add_child(world)
	var actors := Node.new()
	world.add_child(actors)
	return [main, _new_dog(actors)]


func _free(nodes: Array) -> void:
	for n: Variant in nodes:
		if is_instance_valid(n):
			(n as Node).free()


func test_defaults_when_nothing_is_injected() -> void:
	var dog: DogController = _new_dog()
	assert_eq(dog.ui, null, "ui defaults to null")
	assert_eq(dog.state, null, "state defaults to null")
	assert_eq(dog.memory, null, "memory defaults to null")
	assert_false(dog.encounter_probe.is_valid(), "no probe")
	assert_false(dog._encounter_active(), "no ancestor, no director: not active")
	assert_true(dog._new_behavior_allowed(), "the player's puppy may act")
	dog.free()


func test_probe_true_and_false() -> void:
	var dog: DogController = _new_dog()
	dog.encounter_probe = func() -> bool: return true
	assert_true(dog._encounter_active(), "probe true")
	assert_false(dog._new_behavior_allowed(), "suspended while active")
	dog.encounter_probe = func() -> bool: return false
	assert_false(dog._encounter_active(), "probe false")
	assert_true(dog._new_behavior_allowed(), "allowed again")
	dog.free()


func test_probe_wins_over_an_ancestor() -> void:
	var director := FakeDirector.new()
	director.active = true
	var parts: Array = _under_main(director)
	var dog: DogController = parts[1]
	dog.encounter_probe = func() -> bool: return false
	assert_false(dog._encounter_active(), "the probe's false beats an active director")
	assert_eq(director.calls, 0, "the director was never asked")
	assert_eq((parts[0] as FakeMain).asked, 0, "nor was Main")
	dog.encounter_probe = func() -> bool: return true
	director.active = false
	assert_true(dog._encounter_active(), "the probe's true beats an idle director")
	_free([parts[0], director])


func test_ancestor_main_is_found_and_asked() -> void:
	var director := FakeDirector.new()
	var parts: Array = _under_main(director)
	var main: FakeMain = parts[0]
	var dog: DogController = parts[1]
	assert_false(dog._encounter_active(), "idle director")
	assert_true(dog._new_behavior_allowed(), "allowed")
	director.active = true
	assert_true(dog._encounter_active(), "active director")
	assert_false(dog._new_behavior_allowed(), "suspended")
	director.active = false
	assert_false(dog._encounter_active(), "idle again")
	_free([main, director])


func test_no_director_is_not_active() -> void:
	var parts: Array = _under_main(null)
	var dog: DogController = parts[1]
	assert_false(dog._encounter_active(), "Main has no director yet")
	assert_true(dog._new_behavior_allowed(), "allowed")
	# A node chain without any get_encounter_director method.
	var plain := Node.new()
	_root().add_child(plain)
	var dog2: DogController = _new_dog(plain)
	assert_false(dog2._encounter_active(), "no ancestor with the method")
	assert_true(dog2._new_behavior_allowed(), "allowed")
	_free([parts[0], plain])


func test_freed_director_is_not_active() -> void:
	var director := FakeDirector.new()
	director.active = true
	var parts: Array = _under_main(director)
	var dog: DogController = parts[1]
	assert_true(dog._encounter_active(), "active while alive")
	director.free()  # Main still holds the dead reference
	assert_false(dog._encounter_active(), "a freed director is not active")
	assert_true(dog._new_behavior_allowed(), "allowed")
	_free([parts[0]])


func test_host_is_cached_only_while_valid() -> void:
	var director := FakeDirector.new()
	var parts: Array = _under_main(director)
	var main: FakeMain = parts[0]
	var dog: DogController = parts[1]
	assert_eq(dog._encounter_host, null, "nothing cached yet")
	dog._encounter_active()
	assert_eq(dog._encounter_host, main, "Main cached after the first walk")
	# The director is asked fresh each time, so a late director is seen through the cached host.
	main.director = null
	assert_false(dog._encounter_active(), "director gone")
	var late := FakeDirector.new()
	late.active = true
	main.director = late
	assert_true(dog._encounter_active(), "a director that appears later is seen")
	assert_eq(dog._encounter_host, main, "still the same host")
	# A host that is freed is dropped, and nothing stale is used.
	var dog_parent: Node = dog.get_parent()
	dog_parent.remove_child(dog)
	main.free()
	assert_false(is_instance_valid(dog._encounter_host), "the cached host is gone")
	_root().add_child(dog)
	assert_false(dog._encounter_active(), "no ancestor now")
	assert_eq(dog._encounter_host, null, "cache cleared")
	_free([dog_parent, director, late])
	dog.free()


func test_cache_drops_a_host_that_is_no_longer_an_ancestor() -> void:
	var director := FakeDirector.new()
	director.active = true
	var parts: Array = _under_main(director)
	var main: FakeMain = parts[0]
	var dog: DogController = parts[1]
	assert_true(dog._encounter_active(), "active under Main")
	dog.get_parent().remove_child(dog)
	_root().add_child(dog)  # moved out from under Main, which stays alive
	assert_false(dog._encounter_active(), "Main is no longer an ancestor")
	assert_eq(dog._encounter_host, null, "cache cleared")
	_free([main, director, dog])


func test_dog_outside_a_tree_is_not_active() -> void:
	var dog: DogController = DogScene.instantiate()
	dog.auto_tick = false
	assert_false(dog._encounter_active(), "no tree")
	assert_true(dog._new_behavior_allowed(), "allowed")
	dog.free()


func test_npc_dog_is_never_allowed() -> void:
	var dog: DogController = _new_dog()
	dog.configure("Cooper", "playful", Color.WHITE)
	assert_false(dog._new_behavior_allowed(), "npc_mode: false")
	dog.encounter_probe = func() -> bool: return false
	assert_false(dog._new_behavior_allowed(), "still false with an idle probe")
	dog.free()


func test_npc_dog_does_not_ask_the_encounter() -> void:
	var director := FakeDirector.new()
	var parts: Array = _under_main(director)
	var dog: DogController = parts[1]
	dog.npc_mode = true
	assert_false(dog._new_behavior_allowed(), "npc dog")
	assert_eq(director.calls, 0, "short-circuited before the probe")
	_free([parts[0], director])


func test_state_fallback_and_injection() -> void:
	var dog: DogController = _new_dog()
	assert_eq(dog._puppy_state(), GameState.puppy, "falls back to GameState.puppy")
	var mine := PuppyState.new()
	dog.state = mine
	assert_eq(dog._puppy_state(), mine, "an injected state wins")
	assert_true(dog._puppy_state() != GameState.puppy, "and it is not GameState's")
	dog.free()


func test_ui_fallback_and_injection() -> void:
	var dog: DogController = _new_dog()
	assert_eq(dog._ui_node(), UI, "falls back to the UI autoload")
	var mine: Node = UIScript.new()
	dog.ui = mine
	assert_eq(dog._ui_node(), mine, "an injected UI wins")
	dog.ui = null
	assert_eq(dog._ui_node(), UI, "back to the autoload")
	mine.free()
	dog.free()


func test_memory_is_built_lazily_and_kept() -> void:
	var dog: DogController = _new_dog()
	assert_eq(dog.memory, null, "not built yet")
	var built: NpcMemory = dog._memory()
	assert_true(built != null, "built on first use")
	assert_eq(dog.memory, built, "kept")
	assert_eq(dog._memory(), built, "the same instance next time")
	assert_eq(built.get_errors().size(), 0, "no errors on a read-only default build")
	assert_false(built.has_met("nobody"), "reads GameState without writing")
	var mine := NpcMemory.new()
	var dog2: DogController = _new_dog()
	dog2.memory = mine
	assert_eq(dog2._memory(), mine, "an injected memory wins")
	dog.free()
	dog2.free()

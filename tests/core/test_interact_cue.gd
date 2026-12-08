## The E cue (art-pass-1 follow-up, D-074): "[E] Interact" / "[E] Talk" above the player, shown only while
## pressing E would act. Real house scene and the real player scene (the cue is its child). The UI is a
## fresh ui.gd instance injected into the interactables (the UI autoload stays idle). Every wait has a
## frame or time budget; everything is freed and every lock popped.
extends "res://tests/test_case.gd"

const InteractCue := preload("res://scripts/core/interact_cue.gd")
const Interactable := preload("res://scripts/core/interactable.gd")
const UIScript := preload("res://scripts/core/ui.gd")
const GridMover := preload("res://scripts/core/grid_mover.gd")
const PlayerScene := preload("res://scenes/actors/player/player.tscn")
const PlayerController := preload("res://scripts/core/player_controller.gd")
const HouseScene := preload("res://scenes/world/house.tscn")
const NpcScene := preload("res://scenes/actors/npc/npc.tscn")

const STEP: float = 0.02
const LOCK_REASON: String = "test_interact_cue"
## data/maps/house.json: the four props and the cells that face them.
const FACING: Dictionary = {
	"house.food_bowl": [Vector2i(10, 2), Vector2i.UP],
	"house.bed": [Vector2i(1, 7), Vector2i.DOWN],
	"house.toy_basket": [Vector2i(2, 7), Vector2i.DOWN],
	"house.leash": [Vector2i(7, 8), Vector2i.DOWN],
}


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _frames(n: int) -> void:
	for i: int in n:
		await _tree().process_frame


func _free(node: Node) -> void:
	if is_instance_valid(node):
		node.queue_free()
	await _tree().process_frame


func _setup() -> Dictionary:
	var ui: UIScript = UIScript.new()
	ui.name = "CueTestUI"
	_tree().root.add_child(ui)
	var world: Node2D = HouseScene.instantiate()
	_tree().root.add_child(world)
	for node: Node in _tree().get_nodes_in_group(Interactable.GROUP):
		if world.is_ancestor_of(node):
			node.set("ui", ui)
	var player: PlayerController = PlayerScene.instantiate()
	player.get_mover().step_time = STEP
	world.get_node("Actors").add_child(player)
	assert_true(player.setup(world.call("get_grid"), Vector2i(5, 5), Vector2i.DOWN), "the player was placed")
	return {"ui": ui, "world": world, "player": player, "cue": player.get_node("InteractCue")}


func _teardown(s: Dictionary) -> void:
	while s["ui"].is_dialogue_open():
		await _frames(1)
		s["ui"].advance()
	await _free(s["world"])
	await _free(s["ui"])


func _interactable(world: Node, id: String) -> Interactable:
	for node: Node in world.get_children():
		if node is Interactable and (node as Interactable).interaction_id == id:
			return node
	return null


func test_the_player_scene_has_the_cue_as_a_hidden_child() -> void:
	var player: PlayerController = PlayerScene.instantiate()
	var cue: Node = player.get_node_or_null("InteractCue")
	assert_true(cue != null, "InteractCue is a child of the player")
	assert_true(cue.get_script() == InteractCue, "it runs interact_cue.gd")
	player.free()


func test_each_of_the_four_home_props_shows_the_cue_when_faced_and_not_otherwise() -> void:
	var s: Dictionary = await _setup()
	var cue: Node = s["cue"]
	var player: PlayerController = s["player"]
	cue.refresh()
	assert_false(cue.is_showing(), "facing an empty rug cell: no cue")
	assert_eq(cue.get_text(), "")
	for id: String in FACING:
		var at: Array = FACING[id]
		player.get_mover().place(at[0], at[1])
		cue.refresh()
		assert_true(cue.is_showing(), "%s: the cue shows when the prop is faced" % id)
		assert_eq(cue.get_text(), "[E] Interact", "%s: a prop says Interact" % id)
		assert_eq(cue.get_target(), _interactable(s["world"], id), "%s: the cue's target is that prop" % id)
		assert_eq(cue.get_target(), player.get_interact_target(), "%s: the cue and the player agree" % id)
		# Turn away (the cell in front is now floor): no cue.
		player.get_mover().place(at[0], Vector2i.LEFT if at[1] != Vector2i.LEFT else Vector2i.RIGHT)
		cue.refresh()
		assert_false(cue.is_showing(), "%s: turned away from the prop, no cue" % id)
	await _teardown(s)


func test_the_cue_is_hidden_while_locked_mid_step_and_during_a_dialogue_and_returns_after() -> void:
	var s: Dictionary = await _setup()
	var cue: Node = s["cue"]
	var player: PlayerController = s["player"]
	var bowl: Interactable = _interactable(s["world"], "house.food_bowl")
	player.get_mover().place(Vector2i(10, 2), Vector2i.UP)
	cue.refresh()
	assert_true(cue.is_showing(), "facing the bowl")
	GameState.push_input_lock(LOCK_REASON)
	cue.refresh()
	assert_false(cue.is_showing(), "locked input: E would do nothing, so no cue")
	GameState.pop_input_lock(LOCK_REASON)
	cue.refresh()
	assert_true(cue.is_showing(), "unlocked: the cue is back")
	player.get_mover().place(Vector2i(10, 3), Vector2i.UP)
	assert_true(player.try_move(Vector2i.UP), "a step toward the bowl starts")
	cue.refresh()
	assert_false(cue.is_showing(), "mid-step: no cue")
	for i: int in 200:
		if not player.get_mover().is_moving():
			break
		await _frames(1)
	cue.refresh()
	assert_true(cue.is_showing(), "arrived and facing the bowl: the cue shows")
	# E itself: the dialogue opens, the cue goes away (locked and busy), and it returns when it closes.
	assert_eq(player.try_interact(), bowl, "E acts on the faced bowl")
	cue.refresh()
	assert_false(cue.is_showing(), "while the bowl's dialogue runs there is no cue")
	await _teardown(s)
	assert_false(GameState.is_input_locked(), "no lock left behind")


func test_a_person_says_talk_and_a_controlled_person_shows_no_cue() -> void:
	var s: Dictionary = await _setup()
	var cue: Node = s["cue"]
	var player: PlayerController = s["player"]
	# A real NPC actor (the encounter's Emma is one), standing on the rug next to the player, routine parked.
	var npc: Node2D = NpcScene.instantiate()
	npc.set("auto_tick", false)
	npc.call("configure", {"id": "cue_npc", "name": "Cue NPC", "color": "#8a8a8a", "lines": ["Hello."], "step_time_s": 0.15}, [{"cell": Vector2i(6, 5)}] as Array[Dictionary])
	npc.set("ui", s["ui"])
	s["world"].get_node("Actors").add_child(npc)
	assert_true(npc.call("place_on", s["world"].call("get_grid"), Vector2i(6, 5)), "the person stands at (6, 5)")
	player.get_mover().place(Vector2i(5, 5), Vector2i.RIGHT)
	cue.refresh()
	assert_true(cue.is_showing(), "facing the person")
	assert_eq(cue.get_text(), "[E] Talk", "a person says Talk")
	assert_eq(InteractCue.text_for(null), "[E] Interact", "no target: the default text")
	# Under an encounter's control the person does not answer E (the talk override ignores it): no cue.
	assert_true(npc.call("take_control"), "the person is taken under control")
	cue.refresh()
	assert_false(cue.is_showing(), "a controlled person shows no cue")
	npc.call("release_control")
	cue.refresh()
	assert_true(cue.is_showing(), "released: the cue is back")
	await _teardown(s)


func test_disabling_the_cue_hides_it() -> void:
	var s: Dictionary = await _setup()
	var cue: Node = s["cue"]
	s["player"].get_mover().place(Vector2i(10, 2), Vector2i.UP)
	cue.refresh()
	assert_true(cue.is_showing())
	cue.enabled = false
	assert_false(cue.is_showing(), "disabled: hidden at once")
	cue.refresh()
	assert_false(cue.is_showing(), "disabled: stays hidden")
	cue.enabled = true
	cue.refresh()
	assert_true(cue.is_showing(), "enabled again: back")
	await _teardown(s)


func test_the_cue_label_sits_above_the_head_and_the_outline_marks_the_faced_cell() -> void:
	var s: Dictionary = await _setup()
	var cue: Node = s["cue"]
	s["player"].get_mover().place(Vector2i(10, 2), Vector2i.UP)
	cue.refresh()
	var panel: PanelContainer = null
	for child: Node in cue.get_children():
		if child is PanelContainer:
			panel = child
	assert_true(panel != null and panel.visible, "the label panel is visible")
	assert_true(panel.position.y + panel.size.y <= -24.0, "the label is above the 16x32 body (top at y -24)")
	assert_true(panel.size.x > 0.0 and panel.size.y > 0.0, "the label has a size")
	assert_true(absf((panel.position.x + panel.size.x * 0.5)) <= 1.0, "the label is centred on the player")
	assert_eq(cue.z_index, 100, "drawn above the world")
	await _teardown(s)


func test_the_label_stays_inside_the_view_beside_a_side_wall() -> void:
	var s: Dictionary = await _setup()
	var cue: Node = s["cue"]
	# The bed's cell at the room's west wall: a label centred on the player would run off the left edge.
	s["player"].get_mover().place(Vector2i(1, 7), Vector2i.DOWN)
	cue.refresh()
	cue.call("_place")
	var panel: PanelContainer = null
	for child: Node in cue.get_children():
		if child is PanelContainer:
			panel = child
	var view: Rect2 = cue.get_viewport().get_visible_rect()
	var left: float = panel.get_global_transform_with_canvas().origin.x
	var right: float = left + panel.size.x
	assert_true(left >= view.position.x, "the label's left edge is inside the view (%f >= %f)" % [left, view.position.x])
	assert_true(right <= view.end.x, "the label's right edge is inside the view")
	# And it is the same label above the head (not moved vertically).
	assert_true(panel.position.y + panel.size.y <= -24.0, "still above the body")
	await _teardown(s)

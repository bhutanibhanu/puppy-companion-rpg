## world-m2 T9: the real neighborhood scene carries the park sign, the five discoveries and one
## ParkArrival. Static checks on a scene instance (never added to the tree, so no flag, UI or
## autoload is touched): the `discovery` group, discovery ids and sheets, the one ParkArrival, and
## that the house scene gained none of them.
extends "res://tests/test_case.gd"

const Interactable := preload("res://scripts/core/interactable.gd")
const Discovery := preload("res://scripts/world/discovery.gd")
const ParkArrival := preload("res://scripts/world/park_arrival.gd")
const HouseScene := preload("res://scenes/world/house.tscn")
const NeighborhoodScene := preload("res://scenes/world/neighborhood.tscn")

const IDS: PackedStringArray = ["hedgehog", "cat", "duckling", "frog", "bunny"]
const SHEETS: PackedStringArray = [
	"hedgehog-brown", "cat-orange", "duckling-yellow", "frog-green", "bunny-white"]


func _members(world: Node, group: String) -> Array[String]:
	var out: Array[String] = []
	for node: Node in world.find_children("*", "", true, false):
		if node.is_in_group(group):
			out.append(String(node.name))
	return out


func test_exactly_the_five_discoveries_are_in_the_discovery_group() -> void:
	var world: Node = NeighborhoodScene.instantiate()
	assert_eq(_members(world, "discovery"), [
		"DiscoveryHedgehog", "DiscoveryCat", "DiscoveryDuckling", "DiscoveryFrog", "DiscoveryBunny"],
			"the discovery group, in tree order")
	assert_false(world.get_node("Sign").is_in_group("discovery"), "Sign is not a discovery")
	assert_false(world.get_node("ParkSign").is_in_group("discovery"), "ParkSign is not a discovery")
	assert_eq(world.get_node("ParkSign").get_script(), Interactable, "ParkSign is a core Interactable")
	assert_false(world.get_node("ParkArrival").is_in_group("discovery"), "ParkArrival is not a discovery")
	world.free()


func test_each_discovery_has_its_id_and_an_existing_sheet() -> void:
	var world: Node = NeighborhoodScene.instantiate()
	var found: Array[Node] = []
	for node: Node in world.get_children():
		if node.is_in_group("discovery"):
			found.append(node)
	assert_eq(found.size(), IDS.size(), "five discoveries")
	for i: int in mini(found.size(), IDS.size()):
		var d: Node = found[i]
		assert_eq(d.get_script(), Discovery, "%s uses discovery.gd" % d.name)
		var id: String = IDS[i]
		var last: String = String(d.get("interaction_id")).get_slice(".", String(d.get("interaction_id")).count("."))
		assert_eq(d.get("discovery_id"), last, "%s: discovery_id is the last part of its interaction_id" % d.name)
		assert_eq(d.get("discovery_id"), id, "%s: the expected id" % d.name)
		assert_eq(d.get("sheet_name"), SHEETS[i], "%s: its sheet" % d.name)
		assert_true(SHEETS.has(String(d.get("sheet_name"))), "%s: a known sheet stem" % d.name)
		for suffix: String in [Discovery.BODY_SUFFIX, Discovery.SHADOW_SUFFIX]:
			var path: String = Discovery.SHEET_DIR + String(d.get("sheet_name")) + suffix
			assert_true(ResourceLoader.exists(path), "%s exists" % path)
	world.free()


func test_the_scene_has_exactly_one_park_arrival() -> void:
	var world: Node = NeighborhoodScene.instantiate()
	var count: int = 0
	for node: Node in world.find_children("*", "", true, false):
		if node.get_script() == ParkArrival:
			count += 1
	assert_eq(count, 1, "one ParkArrival")
	assert_eq(world.get_children().back().name, &"ParkArrival", "ParkArrival is the last child")
	world.free()


func test_the_house_scene_has_no_discovery_or_park_arrival() -> void:
	var world: Node = HouseScene.instantiate()
	assert_eq(_members(world, "discovery"), [] as Array[String], "no discovery group member")
	for node: Node in world.find_children("*", "", true, false):
		var script: Script = node.get_script() as Script
		assert_true(script != Discovery and script != ParkArrival, "%s is not a walk node" % node.name)
	world.free()

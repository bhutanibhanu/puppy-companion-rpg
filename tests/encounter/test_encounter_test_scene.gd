## encounter-emma-cooper T21: the encounter test scene (scenes/debug/encounter_test.tscn, script
## scripts/encounter/encounter_test.gd) with its debug keys and tuning reload. Self-contained, like
## tests/core/test_main_boot.gd: the scene gets a FRESH SceneRouter (tiny fade and step times) and a
## FRESH UI facade injected, so the SceneRouter and UI autoloads stay idle. The scene boots the real
## Main (its own EncounterDirector builds the encounter in the neighborhood). Covered: the scene file
## loads with auto_boot off; the boot reaches the neighborhood with Emma, Cooper, the director's
## controller and the player beside Emma; F6 to F9 as methods (every temperament id, every stat preset
## and its tier, a restart after a completed DECLINED encounter that lets E start it again, a reload of
## a changed tuning copy that takes effect and restarts, a reload of a broken file that keeps the old
## db and the running controller and reports errors) and as InputEventKey presses through
## _unhandled_input. GameState is restored by EncounterFixture.dispose. Every await has a time budget.
## The push_error/push_warning lines of the broken-tuning tests are expected.
extends "res://tests/test_case.gd"

const TestScene := preload("res://scenes/debug/encounter_test.tscn")
const EncounterTestScript := preload("res://scripts/encounter/encounter_test.gd")
const EncounterDB := preload("res://scripts/encounter/encounter_db.gd")
const EncounterRules := preload("res://scripts/encounter/encounter_rules.gd")
const EncounterFixture := preload("res://tests/encounter/encounter_fixture.gd")
const SceneRouterScript := preload("res://scripts/core/scene_router.gd")
const UIScript := preload("res://scripts/core/ui.gd")
const PlayerScene := preload("res://scenes/actors/player/player.tscn")
const WorldGrid := preload("res://scripts/core/world_grid.gd")
const NpcCompanion := preload("res://scripts/npc/npc_companion.gd")

const ID: String = "emma_cooper"
const FLAG: String = "encounter.emma_cooper.tags"
const DECLINE: String = "No thanks, let's give them space"
const BOOT_BUDGET_S: float = 12.0
const COPY_PATH: String = "user://t21_tuning_copy.json"


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


func _key(keycode: Key, pressed: bool = true, echo: bool = false) -> InputEventKey:
	var ev: InputEventKey = InputEventKey.new()
	ev.physical_keycode = keycode
	ev.pressed = pressed
	ev.echo = echo
	return ev


## Builds the scene with a fresh router and UI, boots it and waits for ready_to_play. Returns
## {scene, router, ui, saved_state, ok}. Emma and the dogs stop ticking their own routine so nothing
## wanders off during a test.
func _build(boot: bool = true) -> Dictionary:
	var f: Dictionary = {"saved_state": GameState.to_dict(), "ok": false}
	var tree: SceneTree = _tree()
	var router: SceneRouterScript = SceneRouterScript.new()
	router.name = "T21Router"
	router.fade_time = 0.01
	tree.root.add_child(router)
	var player: Node = PlayerScene.instantiate()
	player.get_mover().step_time = 0.02
	router.set_player(player)
	var ui: UIScript = UIScript.new()
	ui.name = "T21UI"
	tree.root.add_child(ui)
	var scene: Node = TestScene.instantiate()
	scene.auto_boot = boot
	scene.router = router
	scene.ui = ui
	f["router"] = router
	f["ui"] = ui
	f["scene"] = scene
	f["main"] = scene  # EncounterFixture.dispose frees the "main" key
	tree.root.add_child(scene)
	if not boot:
		return f
	var up: bool = await EncounterFixture.wait_until(self, func() -> bool: return scene.is_ready_to_play(), BOOT_BUDGET_S)
	assert_true(up, "the scene finished booting")
	var main: Node = scene.get_main()
	if main == null or scene.get_director() == null:
		return f
	var puppy: Node = main.get_puppy()
	puppy.auto_tick = false
	puppy.get_mover().step_time = 0.02
	var emma: Node = main.get_npc_director().get_npc("emma")
	if emma != null:
		emma.auto_tick = false
		emma.get_mover().step_time = 0.02
	f["main_node"] = main
	f["director"] = scene.get_director()
	f["emma"] = emma
	f["player"] = player
	f["puppy"] = puppy
	f["ok"] = up and emma != null
	return f


func _end(f: Dictionary) -> void:
	await EncounterFixture.dispose(f)
	if FileAccess.file_exists(COPY_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(COPY_PATH))


## A copy of the shipped tuning.json with `changes` {key: value} applied at the top level, written to COPY_PATH.
func _write_tuning_copy(changes: Dictionary) -> String:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(EncounterDB.DEFAULT_TUNING))
	assert_true(data is Dictionary, "the shipped tuning parses")
	for key: String in changes:
		data[key] = changes[key]
	var file: FileAccess = FileAccess.open(COPY_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	return COPY_PATH


func _write_text(text: String) -> String:
	var file: FileAccess = FileAccess.open(COPY_PATH, FileAccess.WRITE)
	file.store_string(text)
	file.close()
	return COPY_PATH


func _cooper_count(world: Node) -> int:
	var n: int = 0
	for child: Node in world.get_node("Actors").get_children():
		if child.name.begins_with("Cooper") and not child.is_queued_for_deletion():
			n += 1
	return n


# --- The scene file ----------------------------------------------------------------------------

func test_scene_file_instantiates_headless_without_booting() -> void:
	var f: Dictionary = await _build(false)
	var scene: Node = f["scene"]
	assert_eq(scene.name, &"EncounterTest")
	assert_eq(scene.get_script(), EncounterTestScript)
	assert_true(scene.get_main() == null, "nothing booted with auto_boot off")
	assert_true(scene.get_director() == null, "no director yet")
	assert_false(scene.is_ready_to_play())
	var layer: CanvasLayer = scene.get_node("KeyList") as CanvasLayer
	assert_eq(layer.layer, 60, "the key list layer")
	assert_true(layer.layer > UIScript.UI_LAYER and layer.layer < SceneRouterScript.FADE_LAYER, "between the UI and the fade")
	assert_has(scene.get_label().text, "F6 temperament")
	assert_has(scene.get_label().text, "F9 reload tuning")
	assert_has(scene.get_label().text, "not booted")
	assert_eq(ProjectSettings.get_setting("application/run/main_scene"), "res://scenes/main/main.tscn",
			"the game's main scene is unchanged")
	# the methods that need a booted scene fail safe
	assert_false(await scene.restart_encounter())
	assert_false(await scene.reload_tuning())
	await _end(f)


func test_key_list_is_readable_on_a_dark_panel_without_an_outline() -> void:
	# Owner playtest 1: a heavy outline on the bare label made the key list hard to read.
	var f: Dictionary = await _build(false)
	var scene: Node = f["scene"]
	var label: Label = scene.get_label()
	assert_true(label.get_parent() is PanelContainer, "the label sits on a panel")
	var box: StyleBoxFlat = (label.get_parent() as PanelContainer).get_theme_stylebox("panel") as StyleBoxFlat
	assert_true(box != null, "the panel has a flat background")
	if box != null:
		assert_true(box.bg_color.a >= 0.85, "the background is nearly opaque")
		assert_true(box.bg_color.get_luminance() < 0.15, "the background is dark")
	assert_eq(label.get_theme_constant("outline_size"), 0, "no outline on the text")
	assert_true(label.get_theme_font_size("font_size") >= 10, "the text is at least the UI's own size")
	assert_true(label.get_theme_color("font_color").get_luminance() > 0.9, "plain light text")
	for line: String in scene.get_text().split("\n"):
		assert_true(line.length() <= 48, "short lines keep the panel narrow: '%s'" % line)
	await _end(f)


func test_text_is_pure_and_names_every_field() -> void:
	var text: String = EncounterTestScript.build_text({
		"temperament": "cautious", "preset": "wary", "tier": 1, "phase": "AVAILABLE", "reload": "OK, new tuning in use",
	})
	assert_has(text, "F7 stats")
	assert_has(text, "F8 restart")
	assert_has(text, "temperament: cautious")
	assert_has(text, "stats: wary (tier 1)")
	assert_has(text, "encounter: AVAILABLE")
	assert_has(text, "tuning reload: OK, new tuning in use")
	assert_has(EncounterTestScript.build_text({}), "tier -")


# --- Boot --------------------------------------------------------------------------------------

func test_boot_reaches_the_neighborhood_with_the_party_beside_emma() -> void:
	var f: Dictionary = await _build()
	assert_true(f["ok"], "booted with Emma")
	if not f["ok"]:
		await _end(f)
		return
	var scene: Node = f["scene"]
	var router: Node = f["router"]
	assert_eq(router.get_current_scene_id(), "neighborhood")
	var world: Node = router.get_world()
	var emma: Node = f["emma"]
	var director: Node = f["director"]
	assert_true(director.get_controller() != null, "Main's director built the encounter")
	assert_eq(_cooper_count(world), 1, "one Cooper")
	var cooper: Node = NpcCompanion.find(world, "Cooper")
	var emma_cell: Vector2i = emma.get_mover().cell
	var player_cell: Vector2i = f["player"].get_mover().cell
	assert_eq(WorldGrid.manhattan(player_cell, emma_cell), 1, "the player stands beside Emma")
	assert_eq(f["player"].get_mover().facing, Vector2i(emma_cell - player_cell), "facing her")
	assert_eq(WorldGrid.manhattan(cooper.get_mover().cell, emma_cell), 1, "Cooper beside Emma")
	assert_true(player_cell != cooper.get_mover().cell)
	assert_true(WorldGrid.manhattan(f["puppy"].get_mover().cell, player_cell) <= 2, "the puppy is with the player")
	assert_true(scene.get_label().text.contains("encounter: AVAILABLE"), "the key list shows the encounter state: %s" % scene.get_label().text)
	assert_has(scene.get_label().text, "temperament: curious")
	assert_eq(director.get_errors(), PackedStringArray(), "no director errors")
	assert_true(emma.has_talk_override(), "Emma's talk override is set")
	await _end(f)


# --- F6 temperament ----------------------------------------------------------------------------

func test_cycle_temperament_visits_all_three_and_wraps() -> void:
	var f: Dictionary = await _build()
	assert_true(f["ok"])
	var scene: Node = f["scene"]
	assert_eq(GameState.puppy.temperament_id, "curious", "the boot default")
	var seen: Array[String] = []
	for i: int in 4:
		seen.append(scene.cycle_temperament())
		assert_eq(GameState.puppy.temperament_id, seen[i], "GameState follows")
	assert_eq(seen, ["cautious", "playful", "curious", "cautious"] as Array[String])
	assert_has(scene.get_text(), "temperament: cautious")
	# the puppy's flavor follows (refresh_color applies the temperament to the brain)
	var puppy: Node = f["puppy"]
	assert_true(puppy.get_body().color != Color(), "the puppy still has a color")
	await _end(f)


func test_cycle_temperament_rebuilds_an_unstarted_controller_only() -> void:
	var f: Dictionary = await _build()
	assert_true(f["ok"])
	var scene: Node = f["scene"]
	var director: Node = f["director"]
	var first: Node = director.get_controller()
	scene.cycle_temperament()
	var second: Node = director.get_controller()
	assert_true(second != null and second != first, "a fresh controller reads the new temperament")
	assert_eq(second._temperament, "cautious")
	assert_true(director.get_children().size() == 1, "one controller child")
	assert_eq(_cooper_count(f["router"].get_world()), 1, "still one Cooper")
	assert_true(f["emma"].has_talk_override(), "Emma's override is back")
	await _end(f)


# --- F7 stats ----------------------------------------------------------------------------------

func test_cycle_stats_sets_exact_stats_and_tiers() -> void:
	var f: Dictionary = await _build()
	assert_true(f["ok"])
	var scene: Node = f["scene"]
	var tiers: Dictionary = f["director"].get_db().get_tuning("tiers")
	var expect: Array[Dictionary] = [
		{"id": "calm", "bond": 50.0, "confidence": 60.0, "social_comfort": 60.0, "energy": 100.0, "stress": 0.0, "tier": 0},
		{"id": "wary", "bond": 50.0, "confidence": 60.0, "social_comfort": 60.0, "energy": 100.0, "stress": 60.0, "tier": 1},
		{"id": "uneasy", "bond": 50.0, "confidence": 30.0, "social_comfort": 60.0, "energy": 100.0, "stress": 70.0, "tier": 2},
		{"id": "tired", "bond": 50.0, "confidence": 60.0, "social_comfort": 60.0, "energy": 20.0, "stress": 55.0, "tier": -1},
	]
	for round: int in 2:  # the second round proves the wrap
		for want: Dictionary in expect:
			assert_eq(scene.cycle_stats(), want["id"])
			var stats: Dictionary = {}
			for stat: String in ["bond", "confidence", "social_comfort", "energy", "stress"]:
				assert_eq(GameState.puppy.get_stat(stat), want[stat], "%s: %s" % [want["id"], stat])
				stats[stat] = GameState.puppy.get_stat(stat)
			var tier: int = EncounterRules.tier_of(stats, tiers)
			if int(want["tier"]) >= 0:
				assert_eq(tier, int(want["tier"]), "%s: tier" % want["id"])
			else:
				assert_true(tier >= 1, "%s: tier >= 1, got %d" % [want["id"], tier])
			assert_has(scene.get_text(), "stats: %s (tier %d)" % [want["id"], tier])
	await _end(f)


# --- F8 restart --------------------------------------------------------------------------------

func test_restart_after_a_declined_encounter_lets_e_start_it_again() -> void:
	var f: Dictionary = await _build()
	assert_true(f["ok"])
	var scene: Node = f["scene"]
	var director: Node = f["director"]
	var ui: Node = f["ui"]
	var first: Node = director.get_controller()
	EncounterFixture.press_e(f)
	assert_true(director.is_active(), "E on Emma started the encounter")
	var left: Array[String] = await EncounterFixture.drive_ui(self, ui, [DECLINE] as Array[String],
			func() -> bool: return first.is_torn_down())
	assert_eq(left, [] as Array[String], "the decline was used")
	assert_eq(GameState.get_encounter(ID).get("outcome"), "DECLINED", "recorded")
	assert_true(GameState.get_flag(FLAG) != null, "the tags flag is set")
	assert_true(await EncounterFixture.wait_until(self, func() -> bool: return not f["main_node"].get_encounter_director().is_active(), 3.0))
	assert_has(scene.get_text(), "done: DECLINED")
	var cooper_before: Node = NpcCompanion.find(f["router"].get_world(), "Cooper")
	# F8
	assert_true(await scene.restart_encounter(), "restarted")
	assert_false(GameState.is_encounter_completed(ID), "the record is gone")
	assert_false(GameState.flags.has(FLAG), "the flag is gone")
	var second: Node = director.get_controller()
	assert_true(second != null and second != first, "a fresh controller")
	assert_false(second.is_torn_down())
	assert_eq(director.get_children().size(), 1, "the old controller was freed")
	assert_eq(_cooper_count(f["router"].get_world()), 1, "one Cooper")
	assert_eq(NpcCompanion.find(f["router"].get_world(), "Cooper"), cooper_before, "the same Cooper")
	assert_false(f["emma"].is_controlled(), "Emma is free")
	assert_true(f["emma"].has_talk_override(), "Emma's override is back")
	var emma_cell: Vector2i = f["emma"].get_mover().cell
	assert_eq(WorldGrid.manhattan(f["player"].get_mover().cell, emma_cell), 1, "the player is beside Emma again")
	# a new E starts it again, end to end
	EncounterFixture.press_e(f)
	assert_true(director.is_active(), "the new E started the encounter again")
	left = await EncounterFixture.drive_ui(self, ui, [DECLINE] as Array[String],
			func() -> bool: return second.is_torn_down())
	assert_eq(left, [] as Array[String], "decline used again")
	assert_eq(GameState.get_encounter(ID).get("outcome"), "DECLINED", "completed a second time")
	await _end(f)


func test_restart_replaces_the_controller_and_leaves_no_lock() -> void:
	var f: Dictionary = await _build()
	assert_true(f["ok"])
	var scene: Node = f["scene"]
	var director: Node = f["director"]
	var first: Node = director.get_controller()
	assert_true(await scene.restart_encounter(), "restarted")
	var second: Node = director.get_controller()
	assert_true(second != null and second != first, "a fresh controller")
	assert_true(first == null or not is_instance_valid(first) or first.is_torn_down(), "the old one is gone")
	assert_false(GameState.is_input_locked(), "no lock left behind")
	assert_eq(director.get_errors(), PackedStringArray(), "the director reported nothing")
	await _end(f)


# --- F9 tuning reload --------------------------------------------------------------------------

func test_reload_tuning_picks_up_a_changed_value_and_restarts() -> void:
	var f: Dictionary = await _build()
	assert_true(f["ok"])
	var scene: Node = f["scene"]
	var director: Node = f["director"]
	var old_db: EncounterDB = director.get_db()
	var old_range: Variant = old_db.get_tuning("observe_range")
	assert_eq(old_range, 8, "the shipped value")
	var first: Node = director.get_controller()
	GameState.record_encounter(ID, "DECLINED")  # a stale record: the reload restarts, so it goes
	var path: String = _write_tuning_copy({"observe_range": 6})
	assert_true(await scene.reload_tuning(path), "the changed copy was accepted")
	assert_true(director.db != old_db, "the director holds the new db")
	assert_eq(director.get_db().get_tuning("observe_range"), 6, "the new value is in use")
	assert_eq(old_db.get_tuning("observe_range"), 8, "the old db object is untouched")
	var second: Node = director.get_controller()
	assert_true(second != null and second != first, "the encounter restarted")
	assert_eq(second._db, director.get_db(), "the new controller uses the new db")
	assert_false(GameState.is_encounter_completed(ID), "the restart cleared the record")
	assert_has(scene.get_text(), "tuning reload: OK")
	# reloading the shipped files puts the shipped value back
	assert_true(await scene.reload_tuning(), "the shipped files reload")
	assert_eq(director.get_db().get_tuning("observe_range"), 8)
	await _end(f)


func test_reload_tuning_rejects_a_broken_file_without_half_applying() -> void:
	var f: Dictionary = await _build()
	assert_true(f["ok"])
	var scene: Node = f["scene"]
	var director: Node = f["director"]
	var old_db: EncounterDB = director.get_db()
	var running: Node = director.get_controller()
	GameState.record_encounter(ID, "WATCHED")  # must survive a rejected reload
	var writers: Array[Callable] = [
		func() -> String: return _write_text("{ this is not json"),
		func() -> String: return _write_tuning_copy({"observe_range": "far"}),
		func() -> String: return _write_tuning_copy({"tiers": {"stress_gte": 50}}),
		func() -> String: return "user://t21_no_such_file.json",
	]
	for write: Callable in writers:
		var path: String = write.call()
		assert_false(await scene.reload_tuning(path), "rejected: %s" % path)
		assert_true(director.db == old_db, "the old db is still in use")
		assert_eq(director.get_db().get_tuning("observe_range"), 8, "the old value is still in use")
		assert_true(director.get_controller() == running, "the running encounter is untouched")
		assert_false(running.is_torn_down(), "...and was not torn down")
		assert_true(GameState.is_encounter_completed(ID), "the record was not erased")
		assert_has(scene.get_text(), "tuning reload: FAILED, old tuning kept")
	assert_true(f["emma"].has_talk_override(), "Emma's override is still set")
	await _end(f)


# --- Keys --------------------------------------------------------------------------------------

func test_function_keys_call_the_methods() -> void:
	var f: Dictionary = await _build()
	assert_true(f["ok"])
	var scene: Node = f["scene"]
	var director: Node = f["director"]
	# F6
	scene._unhandled_input(_key(KEY_F6))
	assert_eq(GameState.puppy.temperament_id, "cautious", "F6")
	# F7
	scene._unhandled_input(_key(KEY_F7))
	assert_eq(GameState.puppy.get_stat("stress"), 0.0, "F7 = calm")
	scene._unhandled_input(_key(KEY_F7))
	assert_eq(GameState.puppy.get_stat("stress"), 60.0, "F7 again = wary")
	# release and echo events do nothing
	scene._unhandled_input(_key(KEY_F6, false))
	scene._unhandled_input(_key(KEY_F6, true, true))
	assert_eq(GameState.puppy.temperament_id, "cautious", "release and echo are ignored")
	# a game key does nothing here
	scene._unhandled_input(_key(KEY_Q))
	assert_eq(GameState.puppy.temperament_id, "cautious")
	# F8
	GameState.record_encounter(ID, "DECLINED")
	var before: Node = director.get_controller()
	scene._unhandled_input(_key(KEY_F8))
	assert_true(await EncounterFixture.wait_until(self, func() -> bool:
			return not GameState.is_encounter_completed(ID) and director.get_controller() != before, 3.0), "F8 restarted")
	# F9 (the shipped files)
	var other: EncounterDB = EncounterDB.from_data({}, {}, "x")
	director.db = other  # a stand-in: F9 must replace it with the shipped data
	scene._unhandled_input(_key(KEY_F9))
	assert_true(await EncounterFixture.wait_until(self, func() -> bool: return director.db != other, 3.0), "F9 reloaded")
	assert_true(director.db.is_valid())
	assert_has(scene.get_text(), "tuning reload: OK")
	await _end(f)

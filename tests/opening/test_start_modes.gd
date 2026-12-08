## T3: Main's start modes (D-083). QUICK is the debug quick-start (unchanged), MENU is the real game
## (title first, no world), AUTO resolves between them. `booted` and `game_started` mean different
## things in MENU (docs/lanes/opening.md).
extends "res://tests/test_case.gd"

const Env := preload("res://tests/opening/opening_env.gd")
const Main := preload("res://scripts/core/main.gd")
const NO_ARGS: PackedStringArray = []


func test_auto_resolves_to_menu_only_for_the_current_scene_without_quick_start() -> void:
	assert_eq(Main.resolve_mode(Main.StartMode.AUTO, true, NO_ARGS), Main.StartMode.MENU, "real run")
	assert_eq(Main.resolve_mode(Main.StartMode.AUTO, false, NO_ARGS), Main.StartMode.QUICK, "not the current scene (tests)")
	assert_eq(Main.resolve_mode(Main.StartMode.AUTO, true, PackedStringArray(["--quick-start"])), Main.StartMode.QUICK,
			"--quick-start forces QUICK in a real run")
	assert_eq(Main.resolve_mode(Main.StartMode.AUTO, true, PackedStringArray(["--other", "--debug-overlay"])),
			Main.StartMode.MENU, "an unrelated arg does not change it")


func test_explicit_modes_are_never_changed_by_the_environment() -> void:
	for current: bool in [true, false]:
		for args: PackedStringArray in [NO_ARGS, PackedStringArray(["--quick-start"])]:
			assert_eq(Main.resolve_mode(Main.StartMode.MENU, current, args), Main.StartMode.MENU)
			assert_eq(Main.resolve_mode(Main.StartMode.QUICK, current, args), Main.StartMode.QUICK)


func test_the_overlay_is_for_quick_or_an_explicit_debug_arg() -> void:
	assert_true(Main.wants_overlay(Main.StartMode.QUICK, NO_ARGS))
	assert_false(Main.wants_overlay(Main.StartMode.MENU, NO_ARGS), "the normal game never shows temperament and stats (spec 08)")
	assert_true(Main.wants_overlay(Main.StartMode.MENU, PackedStringArray(["--debug-overlay"])))


func test_under_the_runner_auto_boots_quick_without_any_edit() -> void:
	var env := Env.new()
	var fired: Array = []
	assert_true(await env.boot(func(m: Main) -> void:
		m.game_started.connect(func(ok: bool) -> void: fired.append(ok))), "booted")
	assert_eq(env.main.start_mode, Main.StartMode.AUTO, "the default is AUTO")
	assert_eq(env.scene_id(), "house", "AUTO resolved to QUICK: straight into the house")
	assert_true(env.main.get_overlay() != null, "QUICK installs the overlay")
	await env.frames(2)
	assert_eq(fired, [true], "game_started fired once, right after booted")
	await env.free_all()


func test_quick_keeps_the_install_order_and_the_injected_ui() -> void:
	var env := Env.new()
	assert_true(await env.boot(func(m: Main) -> void: m.start_mode = Main.StartMode.QUICK), "booted")
	var names: Array[String] = []
	for child: Node in env.main.get_children():
		names.append(String(child.name))
	var dialogue_at: int = names.find("DialogueDirector")
	var npc_at: int = names.find("NpcDirector")
	var encounter_at: int = names.find("EncounterDirector")
	assert_true(dialogue_at >= 0 and dialogue_at < npc_at and npc_at < encounter_at,
			"order DialogueDirector, NpcDirector, EncounterDirector: %s" % [names])
	assert_true(env.ui.has_dialogue_handler(), "the dialogue director registered on the injected UI")
	assert_false(UI.has_dialogue_handler(), "the UI autoload stayed idle")
	assert_true(env.main.get_npc_director().ui == env.ui, "npc director got the injected UI")
	assert_true(env.main.get_encounter_director().ui == env.ui, "encounter director got the injected UI")
	await env.free_all()


func test_menu_boots_to_the_title_wiring_without_a_world_a_puppy_in_the_tree_or_an_overlay() -> void:
	var env := Env.new()
	var before: Dictionary = GameState.to_dict()
	var started: Array = []
	assert_true(await env.boot(func(m: Main) -> void:
		m.start_mode = Main.StartMode.MENU
		m.game_started.connect(func(ok: bool) -> void: started.append(ok))), "booted(true) in MENU")
	await env.frames(3)
	assert_true(env.main.is_booted())
	assert_true(env.router.get_world() == null, "no world is loaded")
	assert_eq(env.scene_id(), "", "no scene id")
	assert_true(env.main.get_overlay() == null, "no debug overlay in the normal game")
	assert_true(env.main.get_puppy() != null and not env.main.get_puppy().is_inside_tree(), "the puppy exists outside the tree")
	assert_false(env.player.is_inside_tree(), "the player is not in the tree")
	assert_eq(started, [], "game_started has not fired")
	assert_eq(GameState.to_dict(), before, "MENU never touches GameState (no new_game)")
	assert_true(env.main.get_dialogue_director() != null and env.main.get_npc_director() != null \
			and env.main.get_encounter_director() != null, "the three directors are installed")
	assert_eq(GameState.get_input_lock_reasons(), PackedStringArray(), "no lock")
	await env.free_all()


func test_menu_with_the_debug_overlay_arg_installs_it() -> void:
	var env := Env.new()
	assert_true(await env.boot(func(m: Main) -> void:
		m.start_mode = Main.StartMode.MENU
		m.user_args = PackedStringArray(["--debug-overlay"])), "booted")
	assert_true(env.main.get_overlay() != null, "--debug-overlay installs it")
	await env.free_all()

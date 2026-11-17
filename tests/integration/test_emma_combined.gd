## Playtest integration (npc-m2 + encounter-emma-cooper + art-pass-1): checks that only make sense
## with the lanes merged together. The REAL data/npcs/emma.json goes through the real Main,
## NpcDirector and neighborhood (tests/encounter/encounter_fixture.gd), nothing is mocked.
## Covered: Emma's shipped data (pace 0.30 s per tile, notice radius 2, cooldown 8 s, and the
## encounter's greeting text), and that releasing the encounter's control of her gives the real
## routine a fresh full cooldown with the greeting disarmed (npc-m2 D-046 + encounter D-050).
## GameState is restored by EncounterFixture.dispose. Every await has a time budget.
extends "res://tests/test_case.gd"

const EncounterFixture := preload("res://tests/encounter/encounter_fixture.gd")
const NpcDB := preload("res://scripts/npc/npc_db.gd")

const GREETING: String = "Aww, is that your puppy? He's adorable!"


func test_shipped_emma_data_keeps_both_lanes_values() -> void:
	var db: NpcDB = NpcDB.load_default()
	assert_eq(db.get_errors(), PackedStringArray(), "the shipped NPC data loads")
	var def: Dictionary = db.get_def("emma")
	assert_false(def.is_empty(), "Emma is in the shipped data")
	assert_eq(float(def["step_time_s"]), 0.30, "npc-m2: half the player's 0.15 s pace")
	assert_eq(int(def["routine"]["notice_radius"]), 2, "npc-m2: notice radius stays 2")
	assert_eq(float(def["routine"]["cooldown_s"]), 8.0, "the 8 s cooldown")
	assert_eq(str(def["notice_bubble"]), GREETING, "the encounter's greeting text")


func test_release_after_encounter_control_gives_a_fresh_full_cooldown() -> void:
	var f: Dictionary = await EncounterFixture.build(self, {"emma_ticks": false})
	assert_true(f["ok"], "fixture built")
	if not f["ok"]:
		await EncounterFixture.dispose(f)
		return
	var emma: Node = f["emma"]
	assert_eq(float(emma.get_def()["step_time_s"]), 0.30, "the director configured her from the shipped data")
	var routine: Object = emma.get_routine()
	assert_true(routine.has_method("start_cooldown"), "npc-m2's routine has start_cooldown()")
	assert_true(emma.take_control(), "the encounter takes control")
	assert_false(routine.is_on_cooldown(), "taking control starts no cooldown")
	emma.release_control()
	assert_false(emma.is_controlled(), "control ended")
	assert_true(routine.is_on_cooldown(), "a cooldown runs after control ends")
	assert_true(absf(routine.get_cooldown_left() - 8.0) < 0.001, "a fresh full 8 s cooldown: %s" % [routine.get_cooldown_left()])
	assert_false(routine.is_greeting_armed(), "she does not greet at once")
	await EncounterFixture.dispose(f)
